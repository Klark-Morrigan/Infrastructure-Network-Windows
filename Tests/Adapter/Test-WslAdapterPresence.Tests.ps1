BeforeAll {

    # Stubbed so the source can be dot-sourced on a host without the cmdlet
    # and every call mocked per test.
    function Get-NetAdapter { param($ErrorAction) }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Adapter\Test-WslAdapterPresence.ps1"
}

Describe 'Test-WslAdapterPresence' {

    It 'is true when a vEthernet (WSL*) adapter exists' {

        # ARRANGE
        Mock Get-NetAdapter {
            [PSCustomObject] @{
                Name = 'Ethernet' }
            [PSCustomObject] @{
                Name = 'vEthernet (WSL (Hyper-V firewall))' } }

        # ACT
        $actualPresence = Test-WslAdapterPresence

        # ASSERT
        $actualPresence | Should -BeTrue
    }

    # Real Get-NetAdapter emits nothing (an empty pipeline, not $null) on a host without the adapter.
    It 'is false when no adapter is a WSL one' {

        # ARRANGE
        Mock Get-NetAdapter { [PSCustomObject] @{
            Name = 'vEthernet (Default Switch)' } }

        # ACT
        $actualPresence = Test-WslAdapterPresence

        # ASSERT
        $actualPresence | Should -BeFalse
    }

    It 'is false when there are no adapters at all' {

        # ARRANGE
        Mock Get-NetAdapter { }

        # ACT
        $actualPresence = Test-WslAdapterPresence

        # ASSERT
        $actualPresence | Should -BeFalse
    }

    # Callers branch on the value with -not;
    # a non-bool would still work but the declared output type would lie.
    It 'returns a bool' {

        # ARRANGE
        Mock Get-NetAdapter { [PSCustomObject] @{
            Name = 'vEthernet (WSL)' } }

        # ACT
        $actualPresence = Test-WslAdapterPresence

        # ASSERT
        $actualPresence | Should -BeOfType [bool]
    }
}
