BeforeAll {

    # Stub the Windows Firewall cmdlets so the source can be dot-sourced and every call Mocked per test.
    #
    # Stubbing them as functions also lets the source run on Linux/Mac CI where the real cmdlets do not exist,
    # and shields a Windows dev box that DOES have them from a unit test mutating real firewall state.
    #
    # Reading WSL's saved network has its own suite.
    #
    function Get-WslNatNetwork { }

    function Get-NetFirewallRule { param(
        [string] $DisplayName,
        $ErrorAction) }

    function Remove-NetFirewallRule { param([string] $DisplayName) }

    function New-NetFirewallRule { param(
        [string] $DisplayName,
        [string] $Direction,
        [int] $LocalPort,
        [string] $Protocol,
        [string] $Action,
        [string] $RemoteAddress,
        [string] $LocalAddress) }

    # The rule name is a pure format; it runs for real.
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Get-RouterSshPortProxyFirewallRuleName.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Firewall\Set-RouterSshPortProxyFirewall.ps1"

    function New-WslNatNetwork {
        [PSCustomObject] @{
            Network = '172.29.96.0/20'
            GatewayAddress = '172.29.96.1' }
    }
}

Describe 'Set-RouterSshPortProxyFirewall' {

    Context 'WSL has no saved NAT network' {

        It 'skips the rule add without erroring' {

            # ARRANGE
            Mock Get-WslNatNetwork { $null }
            Mock New-NetFirewallRule { }
            Mock Remove-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall

            # ASSERT
            Should -Invoke New-NetFirewallRule `
                -Times 0

            Should -Invoke Remove-NetFirewallRule `
                -Times 0
        }
    }

    Context 'WSL NAT network saved, no existing rule' {

        # Scoped to WSL's own network on both sides,
        # so a client on the host's LAN never matches it.
        It 'creates an inbound TCP allow from the WSL subnet to the WSL gateway' {

            # ARRANGE
            $expectedRuleName = 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)'

            Mock Get-WslNatNetwork { New-WslNatNetwork }
            Mock Get-NetFirewallRule { $null }
            Mock New-NetFirewallRule { }
            Mock Remove-NetFirewallRule { }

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

        It 'does not attempt a delete when there is nothing to refresh' {

            # ARRANGE
            Mock Get-WslNatNetwork { New-WslNatNetwork }
            Mock Get-NetFirewallRule { $null }
            Mock New-NetFirewallRule { }
            Mock Remove-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall

            # ASSERT
            Should -Invoke Remove-NetFirewallRule `
                -Times 0
        }

        It 'passes the operator-supplied ListenPort through' {

            # ARRANGE
            Mock Get-WslNatNetwork { New-WslNatNetwork }
            Mock Get-NetFirewallRule { $null }
            Mock New-NetFirewallRule { }
            Mock Remove-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall -ListenPort 8222

            # ASSERT
            Should -Invoke New-NetFirewallRule `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $LocalPort -eq 8222
                }
        }

        It 'scopes the remote side to an operator-supplied WslNatRange' {

            # ARRANGE
            Mock Get-WslNatNetwork { New-WslNatNetwork }
            Mock Get-NetFirewallRule { $null }
            Mock New-NetFirewallRule { }
            Mock Remove-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall -WslNatRange '172.29.112.0/20'

            # ASSERT
            Should -Invoke New-NetFirewallRule `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $RemoteAddress -eq '172.29.112.0/20' `
                        -and $LocalAddress -eq '172.29.96.1'
                }
        }
    }

    Context 'WSL has no saved NAT network, operator supplies a range' {

        # Without a saved network there is no gateway to pin to,
        # so only the supplied remote range narrows the rule.
        It 'lays the rule with the supplied range and any local address' {

            # ARRANGE
            Mock Get-WslNatNetwork { $null }
            Mock Get-NetFirewallRule { $null }
            Mock New-NetFirewallRule { }
            Mock Remove-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall -WslNatRange '172.29.112.0/20'

            # ASSERT
            Should -Invoke New-NetFirewallRule `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $RemoteAddress -eq '172.29.112.0/20' `
                        -and $LocalAddress -eq 'Any'
                }
        }
    }

    Context 'WSL NAT network saved, matching rule already exists' {

        # A same-named rule laid with an older, broader scope
        # is migrated by deleting and re-adding it.
        #
        # Both calls must fire.
        #
        It 'refreshes the rule (delete + re-add) so it carries the current scope' {

            # ARRANGE
            $expectedRuleName = 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)'

            Mock Get-WslNatNetwork {
                New-WslNatNetwork }

            Mock Get-NetFirewallRule { [PSCustomObject] @{
                DisplayName = $expectedRuleName } }

            Mock New-NetFirewallRule { }
            Mock Remove-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall

            # ASSERT
            Should -Invoke Remove-NetFirewallRule `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $DisplayName -eq $expectedRuleName
                }

            Should -Invoke New-NetFirewallRule `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $RemoteAddress -eq '172.29.96.0/20' `
                        -and $LocalAddress -eq '172.29.96.1'
                }
        }
    }
}
