BeforeAll {

    # The resolve itself belongs to Test-DnsProbeName and is tested there;
    # what this wrapper owns is that the caller's resolver reaches it.
    function Test-DnsProbeName { param([string] $Server) }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Ics\Test-IcsDnsReachable.ps1"
}

Describe 'Test-IcsDnsReachable' {

    It 'probes the caller''s resolver verbatim' {

        # ARRANGE
        Mock Test-DnsProbeName { $true }

        # ACT
        $actualResult = Test-IcsDnsReachable -Server '10.20.30.40'

        # ASSERT
        $actualResult | Should -BeTrue

        Should -Invoke Test-DnsProbeName `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Server -eq '10.20.30.40'
            }
    }

    It 'passes the probe result through unchanged' {

        # ARRANGE
        Mock Test-DnsProbeName { $false }

        # ACT
        $actualResult = Test-IcsDnsReachable -Server '192.168.137.1'

        # ASSERT
        $actualResult | Should -BeFalse
    }

    It 'requires a resolver - the host-side question has its own function' {

        # ARRANGE

        # ACT
        $actualCall = { Test-IcsDnsReachable -Server '' }

        # ASSERT
        $actualCall | Should -Throw
    }
}
