BeforeAll {

    function Get-NetConnectionProfile { param(
        [string] $InterfaceAlias,
        $ErrorAction) }

    function Set-NetConnectionProfile { param(
        [string] $InterfaceAlias,
        [string] $NetworkCategory) }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Profile\Test-HostNetworkProfileSetting.ps1"
}

Describe 'Test-HostNetworkProfileSetting' {

    It 'returns $null when no profile can be retrieved' {

        # ARRANGE
        Mock Get-NetConnectionProfile { $null }
        Mock Set-NetConnectionProfile { }

        # ACT
        $actualResult = Test-HostNetworkProfileSetting -InterfaceAlias 'vEthernet (Missing)'

        # ASSERT
        $actualResult | Should -BeNullOrEmpty

        Should -Invoke Set-NetConnectionProfile `
            -Times 0
    }

    It 'returns PASS without mutation when profile is already Private' {

        # ARRANGE
        $expectedStatus = 'PASS'

        Mock Get-NetConnectionProfile { [PSCustomObject] @{
            InterfaceAlias = 'vEthernet (Shared)'
            NetworkCategory = 'Private' } }

        Mock Set-NetConnectionProfile { }

        # ACT
        $actualResult = Test-HostNetworkProfileSetting -InterfaceAlias 'vEthernet (Shared)'

        # ASSERT
        $actualResult.Status | Should -Be $expectedStatus

        Should -Invoke Set-NetConnectionProfile `
            -Times 0
    }

    # Domain is just as good as Private for ICS DNS-In;
    # only Public is the broken case.
    #
    # Pinned so a regression that tightens the predicate to Private-only does not break domain-joined hosts.
    #
    It 'returns PASS without mutation when profile is Domain' {

        # ARRANGE
        $expectedStatus = 'PASS'

        Mock Get-NetConnectionProfile { [PSCustomObject] @{
            InterfaceAlias = 'vEthernet (Shared)'
            NetworkCategory = 'Domain' } }

        Mock Set-NetConnectionProfile { }

        # ACT
        $actualResult = Test-HostNetworkProfileSetting -InterfaceAlias 'vEthernet (Shared)'

        # ASSERT
        $actualResult.Status | Should -Be $expectedStatus

        Should -Invoke Set-NetConnectionProfile `
            -Times 0
    }

    It 'auto-repairs Public profile to Private and returns PASS' {

        # ARRANGE
        $expectedStatus = 'PASS'

        Mock Get-NetConnectionProfile { [PSCustomObject] @{
            InterfaceAlias = 'vEthernet (Shared)'
            NetworkCategory = 'Public' } }

        Mock Set-NetConnectionProfile { }

        # ACT
        $actualResult = Test-HostNetworkProfileSetting -InterfaceAlias 'vEthernet (Shared)'

        # ASSERT
        $actualResult.Status | Should -Be $expectedStatus
        $actualResult.Label | Should -Match 'auto-repaired'

        Should -Invoke Set-NetConnectionProfile `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $InterfaceAlias -eq 'vEthernet (Shared)' `
                    -and $NetworkCategory -eq 'Private'
            }
    }

    It 'reports FAIL without mutation when Public AND -NoAutoRepair is set' {

        # ARRANGE
        $expectedStatus = 'FAIL'

        Mock Get-NetConnectionProfile { [PSCustomObject] @{
            InterfaceAlias = 'vEthernet (Shared)'
            NetworkCategory = 'Public' } }

        Mock Set-NetConnectionProfile { }

        # ACT
        $actualResult = Test-HostNetworkProfileSetting `
            -InterfaceAlias 'vEthernet (Shared)' `
            -NoAutoRepair

        # ASSERT
        $actualResult.Status | Should -Be $expectedStatus

        Should -Invoke Set-NetConnectionProfile `
            -Times 0
    }
}
