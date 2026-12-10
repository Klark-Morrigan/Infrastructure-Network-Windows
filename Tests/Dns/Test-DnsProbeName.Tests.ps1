BeforeAll {

    # Stub Resolve-DnsName so the wrapper can be loaded and the underlying cmdlet mocked per test;
    # the real cmdlet hits the network, and tests must be deterministic.
    function Resolve-DnsName { param(
        [string] $Name,
        [string] $Server,
        [switch] $DnsOnly,
        $ErrorAction) }

    function Get-DnsProbeName { }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Dns\Test-DnsProbeName.ps1"
}

Describe 'Test-DnsProbeName' {

    BeforeEach {
        Mock Get-DnsProbeName { 'probe.example.test' }
    }

    It 'returns $true when Resolve-DnsName returns an answer' {

        # ARRANGE
        Mock Resolve-DnsName { [PSCustomObject] @{
            IPAddress = '185.125.190.21' } }

        # ACT
        $actualResult = Test-DnsProbeName -Server '192.168.137.1'

        # ASSERT
        $actualResult | Should -BeTrue
    }

    It 'returns $false when Resolve-DnsName throws (timeout / RST / NXDOMAIN)' {

        # ARRANGE
        Mock Resolve-DnsName { throw 'connection forcibly closed' }

        # ACT
        $actualResult = Test-DnsProbeName -Server '192.168.137.1'

        # ASSERT
        $actualResult | Should -BeFalse
    }

    It 'passes -Server through verbatim' {

        # ARRANGE
        Mock Resolve-DnsName { [PSCustomObject] @{
            IPAddress = '1.1.1.1' } }

        # ACT
        $actualResult = Test-DnsProbeName -Server '10.20.30.40'

        # ASSERT
        $actualResult | Should -BeTrue

        Should -Invoke Resolve-DnsName `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Server -eq '10.20.30.40'
            }
    }

    # Passing an empty -Server instead of omitting it would make Resolve-DnsName throw,
    # silently turning "ask the host's own resolver" into an unconditional $false.
    It 'omits -Server entirely when none is supplied' {

        # ARRANGE
        Mock Resolve-DnsName { [PSCustomObject] @{
            IPAddress = '1.1.1.1' } }

        # ACT
        $actualResult = Test-DnsProbeName

        # ASSERT
        $actualResult | Should -BeTrue

        Should -Invoke Resolve-DnsName `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                -not $Server
            }
    }

    It 'resolves the name Get-DnsProbeName owns rather than one of its own' {

        # ARRANGE
        Mock Resolve-DnsName { [PSCustomObject] @{
            IPAddress = '1.1.1.1' } }

        # ACT
        $actualResult = Test-DnsProbeName -Server '192.168.137.1'

        # ASSERT
        $actualResult | Should -BeTrue

        Should -Invoke Resolve-DnsName `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Name -eq 'probe.example.test'
            }
    }
}
