BeforeAll {

    function Test-IcsDnsReachable { param([string] $Server) }

    function Reset-IcsSharing { param(
        [string] $WanInterfaceName,
        [string] $LanInterfaceName) }

    # Stubbed so the terminal-FAIL path is tested in isolation from the diagnostics internals
    # (those have their own dedicated suite).
    function Get-IcsDnsFailureDiagnostics { param(
        [string] $DnsProbeTarget,
        [string] $WanAdapterName,
        [string] $LanAdapterName) }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Ics\Test-IcsDnsProxyReachable.ps1"
}

Describe 'Test-IcsDnsProxyReachable' {

    Context 'happy path' {

        It 'returns PASS without auto-repair when the first probe succeeds' {

            # ARRANGE
            $expectedStatus = 'PASS'

            Mock Test-IcsDnsReachable { $true }
            Mock Reset-IcsSharing { }

            # ACT
            $actualResult = Test-IcsDnsProxyReachable `
                -DnsProbeTarget '192.168.137.1' `
                -LanAdapterName 'vEthernet (Shared)' `
                -WanAdapterName 'Wi-Fi'

            # ASSERT
            $actualResult.Status | Should -Be $expectedStatus

            Should -Invoke Reset-IcsSharing `
                -Times 0
        }
    }

    Context 'one-shot auto-repair' {

        It 'kicks Reset-IcsSharing then re-probes when the first call fails' {

            # ARRANGE
            $expectedStatus = 'PASS'
            $expectedProbeCalls = 2

            $script:probeCalls = 0

            Mock Test-IcsDnsReachable {
                $script:probeCalls++
                $script:probeCalls -gt 1 # fail first call, succeed second
            }

            Mock Reset-IcsSharing { }

            # ACT
            $actualResult = Test-IcsDnsProxyReachable `
                -DnsProbeTarget '192.168.137.1' `
                -LanAdapterName 'vEthernet (Shared)' `
                -WanAdapterName 'Wi-Fi'

            # ASSERT
            $actualResult.Status | Should -Be $expectedStatus
            $actualResult.Label | Should -Match 'auto-repaired'

            Should -Invoke Reset-IcsSharing `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $WanInterfaceName -eq 'Wi-Fi' `
                        -and $LanInterfaceName -eq 'vEthernet (Shared)'
                }

            $script:probeCalls | Should -Be $expectedProbeCalls
        }

        It 'reports FAIL when the re-probe also fails - no retry loop' {

            # ARRANGE
            $expectedStatus = 'FAIL'

            Mock Test-IcsDnsReachable { $false }
            Mock Reset-IcsSharing { }
            Mock Get-IcsDnsFailureDiagnostics { 'DIAGNOSTIC-VERDICT' }

            # ACT
            $actualResult = Test-IcsDnsProxyReachable `
                -DnsProbeTarget '192.168.137.1' `
                -LanAdapterName 'vEthernet (Shared)' `
                -WanAdapterName 'Wi-Fi'

            # ASSERT
            $actualResult.Status | Should -Be $expectedStatus

            Should -Invoke Reset-IcsSharing `
                -Times 1
        }

        It 'folds the failure diagnostics into the terminal FAIL detail' {

            # ARRANGE
            Mock Test-IcsDnsReachable { $false }
            Mock Reset-IcsSharing { }
            Mock Get-IcsDnsFailureDiagnostics { 'DIAGNOSTIC-VERDICT' }

            # ACT
            $actualResult = Test-IcsDnsProxyReachable `
                -DnsProbeTarget '192.168.137.1' `
                -LanAdapterName 'vEthernet (Shared)' `
                -WanAdapterName 'Wi-Fi'

            # ASSERT
            $actualResult.Detail | Should -Match 'DIAGNOSTIC-VERDICT'

            Should -Invoke Get-IcsDnsFailureDiagnostics `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $DnsProbeTarget -eq '192.168.137.1' `
                        -and $WanAdapterName -eq 'Wi-Fi' `
                        -and $LanAdapterName -eq 'vEthernet (Shared)'
                }
        }

        It 'reports FAIL when Reset-IcsSharing itself throws' {

            # ARRANGE
            $expectedStatus = 'FAIL'

            Mock Test-IcsDnsReachable { $false }
            Mock Reset-IcsSharing { throw 'HNetCfg COM error' }

            # ACT
            $actualResult = Test-IcsDnsProxyReachable `
                -DnsProbeTarget '192.168.137.1' `
                -LanAdapterName 'vEthernet (Shared)' `
                -WanAdapterName 'Wi-Fi'

            # ASSERT
            $actualResult.Status | Should -Be $expectedStatus
            $actualResult.Detail | Should -Match 'HNetCfg COM error'
        }
    }

    Context '-NoAutoRepair / missing WAN' {

        It 'reports FAIL without invoking Reset-IcsSharing when -NoAutoRepair is set' {

            # ARRANGE
            $expectedStatus = 'FAIL'

            Mock Test-IcsDnsReachable { $false }
            Mock Reset-IcsSharing { }
            Mock Get-IcsDnsFailureDiagnostics { 'DIAGNOSTIC-VERDICT' }

            # ACT
            $actualResult = Test-IcsDnsProxyReachable `
                -DnsProbeTarget '192.168.137.1' `
                -LanAdapterName 'vEthernet (Shared)' `
                -WanAdapterName 'Wi-Fi' `
                -NoAutoRepair

            # ASSERT
            $actualResult.Status | Should -Be $expectedStatus

            Should -Invoke Reset-IcsSharing `
                -Times 0
        }

        It 'folds the same diagnostics into the skipped-repair FAIL detail' {

            # ARRANGE
            Mock Test-IcsDnsReachable { $false }
            Mock Reset-IcsSharing { }
            Mock Get-IcsDnsFailureDiagnostics { 'DIAGNOSTIC-VERDICT' }

            # ACT
            $actualResult = Test-IcsDnsProxyReachable `
                -DnsProbeTarget '192.168.137.1' `
                -LanAdapterName 'vEthernet (Shared)' `
                -WanAdapterName 'Wi-Fi' `
                -NoAutoRepair

            # ASSERT
            $actualResult.Detail | Should -Match 'NoAutoRepair'
            $actualResult.Detail | Should -Match 'DIAGNOSTIC-VERDICT'

            Should -Invoke Get-IcsDnsFailureDiagnostics `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $WanAdapterName -eq 'Wi-Fi'
                }
        }

        It 'reports FAIL without auto-repair when WanAdapterName is unset' {

            # ARRANGE
            $expectedStatus = 'FAIL'

            Mock Test-IcsDnsReachable { $false }
            Mock Reset-IcsSharing { }
            Mock Get-IcsDnsFailureDiagnostics { 'DIAGNOSTIC-VERDICT' }

            # ACT
            $actualResult = Test-IcsDnsProxyReachable `
                -DnsProbeTarget '192.168.137.1' `
                -LanAdapterName 'vEthernet (Shared)'

            # ASSERT
            $actualResult.Status | Should -Be $expectedStatus

            Should -Invoke Reset-IcsSharing `
                -Times 0
        }
    }
}
