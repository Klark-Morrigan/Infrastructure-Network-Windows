BeforeAll {

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Wsl\Get-WslNatNetwork.ps1"
}

Describe 'Get-WslNatNetwork' {

    It 'returns the saved subnet and gateway address' {

        # ARRANGE
        $expectedNetwork = '172.29.96.0/20'
        $expectedGatewayAddress = '172.29.96.1'

        Mock Get-ItemProperty { [PSCustomObject] @{
            NatNetwork = '172.29.96.0/20'
            NatGatewayIpAddress = '172.29.96.1' } }

        # ACT
        $actualNetwork = Get-WslNatNetwork

        # ASSERT
        $actualNetwork.Network | Should -Be $expectedNetwork
        $actualNetwork.GatewayAddress | Should -Be $expectedGatewayAddress
    }

    It 'reads the machine-wide Lxss key' {

        # ARRANGE
        $expectedPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss'

        Mock Get-ItemProperty { }

        # ACT
        Get-WslNatNetwork | Out-Null

        # ASSERT
        Should -Invoke Get-ItemProperty `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Path -eq $expectedPath
            }
    }

    # WSL was never installed, or never started in NAT mode.
    It 'returns nothing when the key is absent' {

        # ARRANGE
        Mock Get-ItemProperty { }

        # ACT
        $actualNetwork = Get-WslNatNetwork

        # ASSERT
        $actualNetwork | Should -BeNullOrEmpty
    }

    # Half a network cannot scope a rule: both sides are needed.
    It 'returns nothing when the gateway address is missing' {

        # ARRANGE
        Mock Get-ItemProperty { [PSCustomObject] @{
            NatNetwork = '172.29.96.0/20' } }

        # ACT
        $actualNetwork = Get-WslNatNetwork

        # ASSERT
        $actualNetwork | Should -BeNullOrEmpty
    }

    It 'returns nothing when the subnet is empty' {

        # ARRANGE
        Mock Get-ItemProperty { [PSCustomObject] @{
            NatNetwork = ''
            NatGatewayIpAddress = '172.29.96.1' } }

        # ACT
        $actualNetwork = Get-WslNatNetwork

        # ASSERT
        $actualNetwork | Should -BeNullOrEmpty
    }
}
