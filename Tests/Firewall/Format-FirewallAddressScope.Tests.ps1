BeforeAll {

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Format-FirewallAddressScope.ps1"
}

Describe 'Format-FirewallAddressScope' {

    It 'words a single remote and local address' {

        # ARRANGE
        $expectedText = 'from 172.29.96.0/20 to 172.29.96.1'

        # ACT
        $actualText = Format-FirewallAddressScope `
            -RemoteAddress '172.29.96.0/20' `
            -LocalAddress '172.29.96.1'

        # ASSERT
        $actualText | Should -Be $expectedText
    }

    # A rule can hold several addresses on a side;
    # the wording shows all of them, so a wider rule reads as wider.
    It 'joins several addresses on a side with commas' {

        # ARRANGE
        $expectedText = 'from 10.0.0.0/255.0.0.0,172.16.0.0/255.240.0.0 to Any'

        # ACT
        $actualText = Format-FirewallAddressScope `
            -RemoteAddress '10.0.0.0/255.0.0.0', '172.16.0.0/255.240.0.0' `
            -LocalAddress 'Any'

        # ASSERT
        $actualText | Should -Be $expectedText
    }
}
