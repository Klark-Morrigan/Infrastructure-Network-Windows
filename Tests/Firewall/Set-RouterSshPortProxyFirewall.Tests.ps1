BeforeAll {

    # Stub the Windows Firewall cmdlets so the source can be dot-sourced and every call Mocked per test.
    #
    # Stubbing them as functions also lets the source run on Linux/Mac CI where the real cmdlets do not exist,
    # and shields a Windows dev box that DOES have them from a unit test mutating real firewall state.
    #
    # Working out the scope and clearing older rules each have their own suite.
    #
    function Get-RouterSshFirewallScope { param([string] $WslNatRange) }

    function Clear-RouterSshPortProxyFirewallRules { param([int] $ListenPort) }

    function New-NetFirewallRule { param(
        [string] $DisplayName,
        [string] $Direction,
        [int] $LocalPort,
        [string] $Protocol,
        [string] $Action,
        [string] $RemoteAddress,
        [string] $LocalAddress) }

    # The rule name and the scope wording are pure formats; they run for real.
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Format-FirewallAddressScope.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Get-RouterSshPortProxyFirewallRuleName.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Firewall\Set-RouterSshPortProxyFirewall.ps1"

    function New-WslScope {
        [PSCustomObject] @{
            RemoteAddress = '172.29.96.0/20'
            LocalAddress = '172.29.96.1' }
    }

    function New-NoRemovedRules {
        , [string[]] @()
    }
}

Describe 'Set-RouterSshPortProxyFirewall' {

    Context 'nothing to scope the rule to' {

        # No WSL network and no supplied range: there is no client to admit.
        It 'lays no rule and clears none' {

            # ARRANGE
            Mock Get-RouterSshFirewallScope { $null }
            Mock Clear-RouterSshPortProxyFirewallRules { New-NoRemovedRules }
            Mock New-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall

            # ASSERT
            Should -Invoke New-NetFirewallRule `
                -Times 0

            Should -Invoke Clear-RouterSshPortProxyFirewallRules `
                -Times 0
        }
    }

    Context 'a scope is known' {

        # Scoped to WSL's own network on both sides,
        # so a client on the host's LAN never matches it.
        It 'creates an inbound TCP allow carrying the scope' {

            # ARRANGE
            $expectedRuleName = 'Router SSH relay: WSL to host portproxy (TCP/2222)'

            Mock Get-RouterSshFirewallScope { New-WslScope }
            Mock Clear-RouterSshPortProxyFirewallRules { New-NoRemovedRules }
            Mock New-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall

            # ASSERT
            Should -Invoke New-NetFirewallRule `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $DisplayName -eq $expectedRuleName `
                        -and $Direction -eq 'Inbound' `
                        -and $LocalPort -eq 2222 `
                        -and $Protocol -eq 'TCP' `
                        -and $Action -eq 'Allow' `
                        -and $RemoteAddress -eq '172.29.96.0/20' `
                        -and $LocalAddress -eq '172.29.96.1'
                }
        }

        # Clearing first means a refresh can never leave an older,
        # broader rule admitting traffic beside the new one.
        It 'clears the port''s existing rules, then lays the rule' {

            # ARRANGE
            Mock Get-RouterSshFirewallScope {
                New-WslScope }

            Mock Clear-RouterSshPortProxyFirewallRules {
                , [string[]] @('Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)') }

            Mock New-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall

            # ASSERT
            Should -Invoke Clear-RouterSshPortProxyFirewallRules `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $ListenPort -eq 2222
                }

            Should -Invoke New-NetFirewallRule `
                -Times 1 `
                -Exactly
        }

        It 'passes the operator-supplied ListenPort to the rule and to the clearing' {

            # ARRANGE
            Mock Get-RouterSshFirewallScope { New-WslScope }
            Mock Clear-RouterSshPortProxyFirewallRules { New-NoRemovedRules }
            Mock New-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall -ListenPort 8222

            # ASSERT
            Should -Invoke New-NetFirewallRule `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $LocalPort -eq 8222 `
                        -and $DisplayName -eq 'Router SSH relay: WSL to host portproxy (TCP/8222)'
                }

            Should -Invoke Clear-RouterSshPortProxyFirewallRules `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $ListenPort -eq 8222
                }
        }

        It 'asks for the scope with the operator-supplied WslNatRange' {

            # ARRANGE
            Mock Get-RouterSshFirewallScope { New-WslScope }
            Mock Clear-RouterSshPortProxyFirewallRules { New-NoRemovedRules }
            Mock New-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall -WslNatRange '172.29.112.0/20'

            # ASSERT
            Should -Invoke Get-RouterSshFirewallScope `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $WslNatRange -eq '172.29.112.0/20'
                }
        }
    }
}
