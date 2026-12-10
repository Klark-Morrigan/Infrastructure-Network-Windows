BeforeAll {

    # Reading WSL's saved network has its own suite;
    # stubbed here so each test decides it.
    function Get-WslNatNetwork { }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Get-RouterSshFirewallScope.ps1"

    function New-WslNatNetwork {
        [PSCustomObject] @{
            Network = '172.29.96.0/20'
            GatewayAddress = '172.29.96.1' }
    }
}

Describe 'Get-RouterSshFirewallScope' {

    # Scoped to WSL's own network on both sides,
    # so a client on the host's LAN never matches the rule.
    It 'scopes from the saved WSL subnet to its gateway address' {

        # ARRANGE
        $expectedRemoteAddress = '172.29.96.0/20'
        $expectedLocalAddress = '172.29.96.1'

        Mock Get-WslNatNetwork { New-WslNatNetwork }

        # ACT
        $actualScope = Get-RouterSshFirewallScope

        # ASSERT
        $actualScope.RemoteAddress | Should -Be $expectedRemoteAddress
        $actualScope.LocalAddress | Should -Be $expectedLocalAddress
    }

    It 'takes the remote side from a supplied range and keeps the gateway as the local side' {

        # ARRANGE
        $expectedRemoteAddress = '172.29.112.0/20'
        $expectedLocalAddress = '172.29.96.1'

        Mock Get-WslNatNetwork { New-WslNatNetwork }

        # ACT
        $actualScope = Get-RouterSshFirewallScope -WslNatRange '172.29.112.0/20'

        # ASSERT
        $actualScope.RemoteAddress | Should -Be $expectedRemoteAddress
        $actualScope.LocalAddress | Should -Be $expectedLocalAddress
    }

    # Without a saved network there is no gateway to pin to,
    # so only the supplied remote range narrows the rule.
    It 'leaves the local side open when only a supplied range is known' {

        # ARRANGE
        $expectedRemoteAddress = '172.29.112.0/20'
        $expectedLocalAddress = 'Any'

        Mock Get-WslNatNetwork { $null }

        # ACT
        $actualScope = Get-RouterSshFirewallScope -WslNatRange '172.29.112.0/20'

        # ASSERT
        $actualScope.RemoteAddress | Should -Be $expectedRemoteAddress
        $actualScope.LocalAddress | Should -Be $expectedLocalAddress
    }

    # No WSL network and no supplied range: there is no client to admit.
    It 'returns nothing when there is no saved network and no supplied range' {

        # ARRANGE
        Mock Get-WslNatNetwork { $null }

        # ACT
        $actualScope = Get-RouterSshFirewallScope

        # ASSERT
        $actualScope | Should -BeNullOrEmpty
    }
}
