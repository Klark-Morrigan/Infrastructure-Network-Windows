BeforeAll {

    # Get-Service is Windows-only and Test-HostDnsReachable hits the network;
    # stub both so the verdict logic is tested deterministically on any runner.
    function Get-Service {

        # Suppressed inline (not fleet-wide)
        # so the rule still guards production code against clobbering a built-in.
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
            'PSAvoidOverwritingBuiltInCmdlets',
            '',
            Justification = 'Intentional in-scope test double for Get-Service.')]
        param(
            [string] $Name,
            $ErrorAction)
    }

    function Test-HostDnsReachable { }
    function Get-DnsProbeName { }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Ics\Get-IcsDnsFailureDiagnostics.ps1"
}

Describe 'Get-IcsDnsFailureDiagnostics' {

    BeforeEach {

        # Deliberately NOT the real probe host:
        # the printed commands must come from whatever Get-DnsProbeName owns,
        # so a hardcoded name here would pass either way.
        Mock Get-DnsProbeName { 'probe.example.test' }
    }

    Context 'SharedAccess service is not Running' {

        It 'names Start-Service as the fix and skips the proxy-wedged verdict' {

            # ARRANGE
            Mock Get-Service { [PSCustomObject] @{
                Status = 'Stopped' } }

            Mock Test-HostDnsReachable {
                $true } # irrelevant - service wins

            # ACT
            $actualDetail = Get-IcsDnsFailureDiagnostics -DnsProbeTarget '192.168.137.1'

            # ASSERT
            $actualDetail | Should -Match 'SharedAccess=Stopped'
            $actualDetail | Should -Match 'Start-Service SharedAccess'
            $actualDetail | Should -Not -Match 'proxy is wedged'
        }

        It 'ends the command list with the re-probe against the target' {

            # ARRANGE
            $expectedLastLine = 'Resolve-DnsName probe.example.test -Server 192.168.137.1 -DnsOnly'

            Mock Get-Service { [PSCustomObject] @{
                Status = 'Stopped' } }

            Mock Test-HostDnsReachable {
                $true }

            # ACT
            $actualLines = (Get-IcsDnsFailureDiagnostics -DnsProbeTarget '192.168.137.1') -split "`n"

            # ASSERT
            $actualLines[-1].Trim() | Should -Be $expectedLastLine
        }

        It 'reports ''not found'' when the service is absent' {

            # ARRANGE
            Mock Get-Service { $null }
            Mock Test-HostDnsReachable { $true }

            # ACT
            $actualDetail = Get-IcsDnsFailureDiagnostics -DnsProbeTarget '192.168.137.1'

            # ASSERT
            $actualDetail | Should -Match 'SharedAccess=not found'
            $actualDetail | Should -Match 'Start-Service SharedAccess'
        }
    }

    Context 'service Running but host upstream DNS is also dead' {

        It 'blames the host network, not ICS' {

            # ARRANGE
            Mock Get-Service { [PSCustomObject] @{
                Status = 'Running' } }

            Mock Test-HostDnsReachable {
                $false }

            # ACT
            $actualDetail = Get-IcsDnsFailureDiagnostics -DnsProbeTarget '192.168.137.1'

            # ASSERT
            $actualDetail | Should -Match 'host upstream DNS=FAIL'
            $actualDetail | Should -Match 'not ICS'
            $actualDetail | Should -Not -Match 'Start-Service'
        }

        It 'lists host-side probes and never the ICS toggle' {

            # ARRANGE
            Mock Get-Service { [PSCustomObject] @{
                Status = 'Running' } }

            Mock Test-HostDnsReachable {
                $false }

            # ACT
            $actualDetail = Get-IcsDnsFailureDiagnostics `
                -DnsProbeTarget '192.168.137.1' `
                -WanAdapterName 'Wi-Fi' `
                -LanAdapterName 'vEthernet (Shared)'

            # ASSERT
            $actualDetail | Should -Match 'Get-NetConnectionProfile'
            $actualDetail | Should -Match 'Get-DnsClientServerAddress'
            $actualDetail | Should -Not -Match 'Reset-IcsSharing'
        }
    }

    Context 'service Running and host DNS fine - proxy itself wedged' {

        It 'points at restart + reboot and echoes the probe target' {

            # ARRANGE
            Mock Get-Service { [PSCustomObject] @{
                Status = 'Running' } }

            Mock Test-HostDnsReachable {
                $true }

            # ACT
            $actualDetail = Get-IcsDnsFailureDiagnostics -DnsProbeTarget '10.20.30.40'

            # ASSERT
            $actualDetail | Should -Match 'SharedAccess=Running'
            $actualDetail | Should -Match 'host upstream DNS=OK'
            $actualDetail | Should -Match 'proxy at 10\.20\.30\.40 does not answer'
            $actualDetail | Should -Match 'Restart-Service SharedAccess'
            $actualDetail | Should -Match 'Restart-Computer'
        }

        It 'builds the Reset-IcsSharing example from the supplied adapter names' {

            # ARRANGE
            $expectedResetCommandPattern = [regex]::Escape(
                "Reset-IcsSharing -WanInterfaceName 'Wi-Fi' -LanInterfaceName 'vEthernet (Shared)'")

            Mock Get-Service { [PSCustomObject] @{
                Status = 'Running' } }

            Mock Test-HostDnsReachable {
                $true }

            # ACT
            $actualDetail = Get-IcsDnsFailureDiagnostics `
                -DnsProbeTarget '192.168.137.1' `
                -WanAdapterName 'Wi-Fi' `
                -LanAdapterName 'vEthernet (Shared)'

            # ASSERT
            $actualDetail | Should -Match $expectedResetCommandPattern
            $actualDetail | Should -Not -Match 'Get-NetAdapter'
        }

        It 'falls back to placeholders plus a Get-NetAdapter hint without adapter names' {

            # ARRANGE
            Mock Get-Service { [PSCustomObject] @{
                Status = 'Running' } }

            Mock Test-HostDnsReachable {
                $true }

            # ACT
            $actualDetail = Get-IcsDnsFailureDiagnostics -DnsProbeTarget '192.168.137.1'

            # ASSERT
            $actualDetail | Should -Match 'Reset-IcsSharing -WanInterfaceName'
            $actualDetail | Should -Match 'Get-NetAdapter'
        }

        It 'puts every command on its own line' {

            # ARRANGE
            # Verdict prose, then one line each for restart / reset / probe / reboot.
            $expectedLineCount = 5

            Mock Get-Service { [PSCustomObject] @{
                Status = 'Running' } }

            Mock Test-HostDnsReachable {
                $true }

            # ACT
            $actualLines = (Get-IcsDnsFailureDiagnostics -DnsProbeTarget '192.168.137.1') -split "`n"

            # ASSERT
            $actualLines.Count | Should -Be $expectedLineCount

            @($actualLines | Select-Object -Skip 1) |
                ForEach-Object { $_ | Should -Match '^\s{4,}\S' }
        }
    }
}
