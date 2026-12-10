BeforeAll {

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\ConvertTo-Ipv4MaskNotation.ps1"
}

Describe 'ConvertTo-Ipv4MaskNotation' {

    It 'rewrites <Subnet> as <ExpectedSubnet>' -ForEach @(
        @{ Subnet = '172.29.96.0/20'; ExpectedSubnet = '172.29.96.0/255.255.240.0' }
        @{ Subnet = '172.16.0.0/12'; ExpectedSubnet = '172.16.0.0/255.240.0.0' }
        @{ Subnet = '10.0.0.0/8'; ExpectedSubnet = '10.0.0.0/255.0.0.0' }
        @{ Subnet = '192.168.1.5/32'; ExpectedSubnet = '192.168.1.5/255.255.255.255' }
        @{ Subnet = '0.0.0.0/0'; ExpectedSubnet = '0.0.0.0/0.0.0.0' }
    ) {

        # ARRANGE

        # ACT
        $actualSubnet = ConvertTo-Ipv4MaskNotation -Subnet $Subnet

        # ASSERT
        $actualSubnet | Should -Be $ExpectedSubnet
    }

    # Only a /<prefix> suffix is rewritten;
    # anything else is compared as it stands.
    It 'returns <Subnet> unchanged' -ForEach @(
        @{ Subnet = '172.29.96.1' }
        @{ Subnet = '172.29.96.0/255.255.240.0' }
        @{ Subnet = '172.29.96.0/33' }
        @{ Subnet = 'Any' }
    ) {

        # ARRANGE

        # ACT
        $actualSubnet = ConvertTo-Ipv4MaskNotation -Subnet $Subnet

        # ASSERT
        $actualSubnet | Should -Be $Subnet
    }
}
