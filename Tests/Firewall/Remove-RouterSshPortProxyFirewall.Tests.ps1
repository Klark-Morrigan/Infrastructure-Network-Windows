BeforeAll {

    # Finding and deleting the rules has its own suite;
    # stubbed here so no test touches real firewall state.
    function Clear-RouterSshPortProxyFirewallRules { param([int] $ListenPort) }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Firewall\Remove-RouterSshPortProxyFirewall.ps1"
}

Describe 'Remove-RouterSshPortProxyFirewall' {

    # Not gated on WSL: a rule left behind after WSL is gone still admits traffic.
    It 'clears the rules of the default listen port' {

        # ARRANGE
        Mock Clear-RouterSshPortProxyFirewallRules {
            , [string[]] @('Router SSH relay: WSL to host portproxy (TCP/2222)') }

        # ACT
        Remove-RouterSshPortProxyFirewall

        # ASSERT
        Should -Invoke Clear-RouterSshPortProxyFirewallRules `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $ListenPort -eq 2222
            }
    }

    It 'returns without erroring when there was no rule (idempotent)' {

        # ARRANGE
        Mock Clear-RouterSshPortProxyFirewallRules { , [string[]] @() }

        # ACT
        $actualCall = { Remove-RouterSshPortProxyFirewall }

        # ASSERT
        $actualCall | Should -Not -Throw
    }

    It 'clears the rules of an operator-supplied listen port' {

        # ARRANGE
        Mock Clear-RouterSshPortProxyFirewallRules { , [string[]] @() }

        # ACT
        Remove-RouterSshPortProxyFirewall -ListenPort 8222

        # ASSERT
        Should -Invoke Clear-RouterSshPortProxyFirewallRules `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $ListenPort -eq 8222
            }
    }

    # The function reports on the console only;
    # a stray return value would leak into a caller's pipeline.
    It 'emits nothing' {

        # ARRANGE
        Mock Clear-RouterSshPortProxyFirewallRules {
            , [string[]] @('Router SSH relay: WSL to host portproxy (TCP/2222)') }

        # ACT
        $actualOutput = Remove-RouterSshPortProxyFirewall

        # ASSERT
        $actualOutput | Should -BeNullOrEmpty
    }
}
