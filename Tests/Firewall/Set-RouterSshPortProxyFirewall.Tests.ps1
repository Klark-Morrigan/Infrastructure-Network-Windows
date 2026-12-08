BeforeAll {

    # Stub the Windows Firewall cmdlets so the source can be dot-sourced and every call Mocked per test.
    #
    # Stubbing them as functions also lets the source run on Linux/Mac CI where the real cmdlets do not exist,
    # and shields a Windows dev box that DOES have them from a unit test mutating real firewall state.
    #
    # WSL detection has its own suite.
    #
    function Test-WslAdapterPresence { }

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
        [string] $RemoteAddress) }

    # The rule name is a pure format; it runs for real.
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Get-RouterSshPortProxyFirewallRuleName.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Firewall\Set-RouterSshPortProxyFirewall.ps1"
}

Describe 'Set-RouterSshPortProxyFirewall' {

    Context 'no WSL adapter present' {

        It 'skips the rule add without erroring' {

            # ARRANGE
            Mock Test-WslAdapterPresence { $false }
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

    Context 'WSL adapter present, no existing rule' {

        It 'creates an inbound TCP allow scoped to the WSL NAT range, not an interface' {

            # ARRANGE
            $expectedRuleName = 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)'

            Mock Test-WslAdapterPresence { $true }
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
                        -and $RemoteAddress -eq '172.16.0.0/12'
                }
        }

        It 'does not attempt a delete when there is nothing to refresh' {

            # ARRANGE
            Mock Test-WslAdapterPresence { $true }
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
            Mock Test-WslAdapterPresence { $true }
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

        It 'passes an operator-supplied WslNatRange through' {

            # ARRANGE
            Mock Test-WslAdapterPresence { $true }
            Mock Get-NetFirewallRule { $null }
            Mock New-NetFirewallRule { }
            Mock Remove-NetFirewallRule { }

            # ACT
            Set-RouterSshPortProxyFirewall -WslNatRange '172.29.96.0/20'

            # ASSERT
            Should -Invoke New-NetFirewallRule `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $RemoteAddress -eq '172.29.96.0/20'
                }
        }
    }

    Context 'WSL adapter present, matching rule already exists' {

        # A same-named rule from a previous version may be pinned to an interface;
        # deleting and re-adding migrates it to the range-scoped form.
        #
        # Both calls must fire.
        #
        It 'refreshes the rule (delete + re-add) so it carries the current range scope' {

            # ARRANGE
            $expectedRuleName = 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)'

            Mock Test-WslAdapterPresence {
                $true }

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
                    $RemoteAddress -eq '172.16.0.0/12'
                }
        }
    }
}
