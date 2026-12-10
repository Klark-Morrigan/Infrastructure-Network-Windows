BeforeAll {

    # The mask conversion is a pure format; it runs for real.
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\ConvertTo-Ipv4MaskNotation.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Test-FirewallAddressFilterScope.ps1"

    function Test-FilterAgainstWslScope {
        param(
            [object] $RemoteAddress,
            [object] $LocalAddress)

        $filter = [PSCustomObject] @{
            RemoteAddress = $RemoteAddress
            LocalAddress = $LocalAddress
        }

        Test-FirewallAddressFilterScope `
            -AddressFilter $filter `
            -RemoteAddress '172.29.96.0/20' `
            -LocalAddress '172.29.96.1'
    }
}

Describe 'Test-FirewallAddressFilterScope' {

    # Windows Firewall reads an IPv4 subnet back in mask form.
    It 'matches a remote subnet read back in mask form' {

        # ARRANGE

        # ACT
        $actualMatch = Test-FilterAgainstWslScope `
            -RemoteAddress '172.29.96.0/255.255.240.0' `
            -LocalAddress '172.29.96.1'

        # ASSERT
        $actualMatch | Should -BeTrue
    }

    # The prefix form is what the setter passes,
    # so a rule read back that way is just as correct.
    It 'matches a remote subnet in prefix form' {

        # ARRANGE

        # ACT
        $actualMatch = Test-FilterAgainstWslScope `
            -RemoteAddress '172.29.96.0/20' `
            -LocalAddress '172.29.96.1'

        # ASSERT
        $actualMatch | Should -BeTrue
    }

    # The scope rules laid up to module 1.6.0 carried.
    It 'does not match another remote subnet' {

        # ARRANGE

        # ACT
        $actualMatch = Test-FilterAgainstWslScope `
            -RemoteAddress '172.16.0.0/255.240.0.0' `
            -LocalAddress '172.29.96.1'

        # ASSERT
        $actualMatch | Should -BeFalse
    }

    It 'does not match another local address' {

        # ARRANGE

        # ACT
        $actualMatch = Test-FilterAgainstWslScope `
            -RemoteAddress '172.29.96.0/255.255.240.0' `
            -LocalAddress 'Any'

        # ASSERT
        $actualMatch | Should -BeFalse
    }

    # A wider rule is not the expected rule, even when it includes it.
    It 'does not match a filter listing a second remote subnet' {

        # ARRANGE

        # ACT
        $actualMatch = Test-FilterAgainstWslScope `
            -RemoteAddress @('172.29.96.0/255.255.240.0', '10.0.0.0/255.0.0.0') `
            -LocalAddress '172.29.96.1'

        # ASSERT
        $actualMatch | Should -BeFalse
    }
}
