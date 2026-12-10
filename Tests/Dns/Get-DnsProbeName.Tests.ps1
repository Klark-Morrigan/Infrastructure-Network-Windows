BeforeAll {
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Dns\Get-DnsProbeName.ps1"
}

Describe 'Get-DnsProbeName' {

    # Pinned because the value is not free:
    # operator-facing messages print it as a command to run,
    # and a VM's first real DNS need is the Ubuntu archive.
    #
    # Changing it is a decision, not a detail.
    #
    It 'returns the Ubuntu archive host' {

        # ARRANGE
        $expectedProbeName = 'archive.ubuntu.com'

        # ACT
        $actualProbeName = Get-DnsProbeName

        # ASSERT
        $actualProbeName | Should -Be $expectedProbeName
    }

    # Callers interpolate the result straight into commands;
    # an array would render as a space-joined mess rather than failing loudly.
    It 'returns a single string, not a collection' {

        # ARRANGE
        $expectedValueCount = 1

        # ACT
        $actualProbeName = Get-DnsProbeName

        # ASSERT
        @($actualProbeName).Count | Should -Be $expectedValueCount
        $actualProbeName | Should -BeOfType [string]
    }
}
