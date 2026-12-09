BeforeAll {

    # Stub Get-NetAdapter so the function can be dot-sourced
    # and the adapter inventory driven per-test on non-Windows CI agents too.
    function Get-NetAdapter { param(
        [switch]$Physical,
        $ErrorAction) }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Adapter\Get-WirelessNetAdapter.ps1"

    function New-Adapter {
        param([string] $Name, [string] $Description)

        [PSCustomObject] @{
            Name = $Name
            InterfaceDescription = $Description
            Status = 'Up' }
    }
}

Describe 'Get-WirelessNetAdapter' {

    It 'returns only adapters whose description identifies them as wireless' {

        # ARRANGE
        $expectedAdapterCount = 2

        Mock Get-NetAdapter { @(
            New-Adapter `
                -Name 'Wi-Fi' `
                -Description 'Killer Wi-Fi 7'

            New-Adapter `
                -Name 'Ethernet' `
                -Description 'Intel I225-V'

            New-Adapter `
                -Name 'WLAN' `
                -Description 'Broadcom 802.11ac Wireless Adapter') }

        # ACT
        $actualAdapters = Get-WirelessNetAdapter

        # ASSERT
        @($actualAdapters).Count | Should -Be $expectedAdapterCount
        $actualAdapters.Name | Should -Contain 'Wi-Fi'
        $actualAdapters.Name | Should -Contain 'WLAN'
        $actualAdapters.Name | Should -Not -Contain 'Ethernet'
    }

    It 'matches both the WiFi and Wireless spellings' {

        # ARRANGE
        $expectedAdapterCount = 2

        Mock Get-NetAdapter { @(
            New-Adapter `
                -Name 'A' `
                -Description 'Some WiFi Card'

            New-Adapter `
                -Name 'B' `
                -Description 'Generic Wireless LAN') }

        # ACT
        $actualAdapters = @(Get-WirelessNetAdapter)

        # ASSERT
        $actualAdapters.Count | Should -Be $expectedAdapterCount
    }

    It 'returns nothing when no wireless adapter is present' {

        # ARRANGE
        Mock Get-NetAdapter { @(
            New-Adapter `
                -Name 'Ethernet' `
                -Description 'Intel I225-V') }

        # ACT
        $actualAdapters = Get-WirelessNetAdapter

        # ASSERT
        $actualAdapters | Should -BeNullOrEmpty
    }

    It 'queries only physical adapters' {

        # ARRANGE
        Mock Get-NetAdapter { }

        # ACT
        Get-WirelessNetAdapter

        # ASSERT
        Should -Invoke Get-NetAdapter `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Physical.IsPresent
            }
    }
}
