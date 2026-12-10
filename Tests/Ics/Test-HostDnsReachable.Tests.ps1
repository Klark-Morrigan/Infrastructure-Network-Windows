BeforeAll {

    # The resolve itself belongs to Test-DnsProbeName and is tested there.
    #
    # What this wrapper owns is WHICH question it asks -
    # and the whole point of the host-side probe is that it asks without pinning a resolver.
    #
    function Test-DnsProbeName { param([string] $Server) }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Ics\Test-HostDnsReachable.ps1"
}

Describe 'Test-HostDnsReachable' {

    # A regression that pinned a -Server would silently turn this into a second copy of Test-IcsDnsReachable,
    # and the diagnosis that depends on the two answering different questions would collapse.
    It 'resolves via the host''s own resolver - no -Server is passed' {

        # ARRANGE
        Mock Test-DnsProbeName { $true }

        # ACT
        $actualResult = Test-HostDnsReachable

        # ASSERT
        $actualResult | Should -BeTrue

        Should -Invoke Test-DnsProbeName `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                -not $Server
            }
    }

    It 'passes the probe result through unchanged' {

        # ARRANGE
        Mock Test-DnsProbeName { $false }

        # ACT
        $actualResult = Test-HostDnsReachable

        # ASSERT
        $actualResult | Should -BeFalse
    }
}
