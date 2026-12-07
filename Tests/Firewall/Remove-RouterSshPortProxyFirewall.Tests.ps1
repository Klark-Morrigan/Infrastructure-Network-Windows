BeforeAll {

    # Stub the Windows Firewall cmdlets so the source can be dot-sourced and every call Mocked per test.
    #
    # Stubbing them as functions also lets the source run on Linux/Mac CI where the real cmdlets do not exist,
    # and shields a Windows dev box from a unit test mutating real firewall state.
    #
    # WSL detection has its own suite.
    #
    function Test-WslAdapterPresence { }

    function Get-NetFirewallRule { param(
        [string] $DisplayName,
        $ErrorAction) }

    function Remove-NetFirewallRule { param([string] $DisplayName) }

    # The rule name is a pure format; it runs for real.
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Get-RouterSshPortProxyFirewallRuleName.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Firewall\Remove-RouterSshPortProxyFirewall.ps1"
}

Describe 'Remove-RouterSshPortProxyFirewall' {

    Context 'no WSL adapter present' {

        It 'skips removal without erroring' {

            # ARRANGE
            Mock Test-WslAdapterPresence { $false }
            Mock Get-NetFirewallRule { }
            Mock Remove-NetFirewallRule { }

            # ACT
            Remove-RouterSshPortProxyFirewall

            # ASSERT
            Should -Invoke Get-NetFirewallRule `
                -Times 0

            Should -Invoke Remove-NetFirewallRule `
                -Times 0
        }
    }

    Context 'WSL adapter present, matching rule exists' {

        It 'removes the rule by its port-keyed DisplayName' {

            # ARRANGE
            $expectedRuleName = 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)'

            Mock Test-WslAdapterPresence {
                $true }

            Mock Get-NetFirewallRule { [PSCustomObject] @{
                DisplayName = $expectedRuleName } }

            Mock Remove-NetFirewallRule { }

            # ACT
            Remove-RouterSshPortProxyFirewall

            # ASSERT
            Should -Invoke Remove-NetFirewallRule `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $DisplayName -eq $expectedRuleName
                }
        }
    }

    Context 'WSL adapter present, no matching rule' {

        It 'does not call Remove-NetFirewallRule (idempotent)' {

            # ARRANGE
            Mock Test-WslAdapterPresence { $true }
            Mock Get-NetFirewallRule { $null }
            Mock Remove-NetFirewallRule { }

            # ACT
            Remove-RouterSshPortProxyFirewall

            # ASSERT
            Should -Invoke Remove-NetFirewallRule `
                -Times 0
        }
    }

    Context 'operator-supplied ListenPort' {

        It 'targets the rule named for that port' {

            # ARRANGE
            $expectedRuleName = 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/8222)'

            Mock Test-WslAdapterPresence {
                $true }

            Mock Get-NetFirewallRule { [PSCustomObject] @{
                DisplayName = $expectedRuleName } }

            Mock Remove-NetFirewallRule { }

            # ACT
            Remove-RouterSshPortProxyFirewall -ListenPort 8222

            # ASSERT
            Should -Invoke Get-NetFirewallRule `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $DisplayName -eq $expectedRuleName
                }

            Should -Invoke Remove-NetFirewallRule `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $DisplayName -eq $expectedRuleName
                }
        }
    }
}
