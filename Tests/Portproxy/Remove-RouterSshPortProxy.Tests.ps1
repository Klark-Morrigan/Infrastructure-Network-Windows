BeforeAll {

    # Stub netsh so the source dot-sources cleanly and every call is recorded.
    #
    # $LASTEXITCODE is set explicitly because PowerShell does not propagate it across a function boundary
    # when the body invokes no real native process.
    #
    function global:netsh {

        $script:_NetshCalls += @{ Args = $args }
        $output = $script:_NetshOutput
        $global:LASTEXITCODE = $script:_NetshExitCode
        return $output
    }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Portproxy\Get-NetshPortProxyRules.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Portproxy\Remove-RouterSshPortProxy.ps1"

    function Initialize-NetshState {

        $script:_NetshCalls = @()
        $script:_NetshOutput = @()
        $script:_NetshExitCode = 0
    }

    # Mimic `netsh interface portproxy show v4tov4` text shape.
    function New-NetshShowOutput {
        param([object[]] $Rules)

        $lines = @(
            'Listen on ipv4:             Connect to ipv4:',
            '',
            'Address         Port        Address         Port',
            '--------------- ----------  --------------- ----------'
        )

        foreach ($r in $Rules) {

            $lines += (
                "{0,-15} {1,-11} {2,-15} {3}" -f
                $r.ListenAddress,
                $r.ListenPort,
                $r.ConnectAddress,
                $r.ConnectPort)
        }

        $lines
    }
}

Describe 'Remove-RouterSshPortProxy' {

    BeforeEach { Initialize-NetshState }

    Context 'a relay forwarding to the router exists' {

        It 'deletes it by its listen target' {

            # ARRANGE
            $expectedDeleteCount = 1

            $script:_NetshOutput = New-NetshShowOutput @(
                [PSCustomObject] @{
                    ListenAddress = '0.0.0.0'
                    ListenPort = 2222
                    ConnectAddress = '192.168.137.11'
                    ConnectPort = 22
                }
            )

            # ACT
            Remove-RouterSshPortProxy -ConnectAddress '192.168.137.11'

            $actualDeleteCalls = @($script:_NetshCalls | Where-Object { $_.Args -contains 'delete' })

            # ASSERT
            $actualDeleteCalls.Count | Should -Be $expectedDeleteCount
            $actualDeleteCalls[0].Args | Should -Contain 'listenaddress=0.0.0.0'
            $actualDeleteCalls[0].Args | Should -Contain 'listenport=2222'
        }
    }

    Context 'multiple relays point at the same router' {

        # The exact drift that broke production:
        # a router IP with both a 0.0.0.0 and a leftover 127.0.0.1 relay.
        #
        # Keying on the connect target removes both.
        #
        It 'sweeps every one (0.0.0.0 AND a pinned 127.0.0.1)' {

            # ARRANGE
            $expectedDeleteCount = 2

            $script:_NetshOutput = New-NetshShowOutput @(
                [PSCustomObject] @{
                    ListenAddress = '0.0.0.0'
                    ListenPort = 2222
                    ConnectAddress = '192.168.137.11'
                    ConnectPort = 22
                }
                [PSCustomObject] @{
                    ListenAddress = '127.0.0.1'
                    ListenPort = 2222
                    ConnectAddress = '192.168.137.11'
                    ConnectPort = 22
                }
            )

            # ACT
            Remove-RouterSshPortProxy -ConnectAddress '192.168.137.11'

            $actualDeleteCalls = @($script:_NetshCalls | Where-Object { $_.Args -contains 'delete' })

            # ASSERT
            $actualDeleteCalls.Count | Should -Be $expectedDeleteCount
        }
    }

    Context 'no relay forwards to the router' {

        It 'does not call netsh delete (idempotent)' {

            # ARRANGE
            $expectedDeleteCount = 0

            $script:_NetshOutput = New-NetshShowOutput @(
                [PSCustomObject] @{
                    ListenAddress = '0.0.0.0'
                    ListenPort = 2222
                    ConnectAddress = '10.0.0.99'
                    ConnectPort = 22
                }
            )

            # ACT
            Remove-RouterSshPortProxy -ConnectAddress '192.168.137.11'

            $actualDeleteCalls = @($script:_NetshCalls | Where-Object { $_.Args -contains 'delete' })

            # ASSERT
            $actualDeleteCalls.Count | Should -Be $expectedDeleteCount
        }
    }

    Context 'a relay to a different router IP coexists' {

        It 'removes only the matching router IP, leaving the other in place' {

            # ARRANGE
            $expectedDeleteCount = 1

            $script:_NetshOutput = New-NetshShowOutput @(
                [PSCustomObject] @{
                    ListenAddress = '0.0.0.0'
                    ListenPort = 2222
                    ConnectAddress = '192.168.137.10' # E2E's - keep
                    ConnectPort = 22
                }
                [PSCustomObject] @{
                    ListenAddress = '0.0.0.0'
                    ListenPort = 3333
                    ConnectAddress = '192.168.137.11' # target - remove
                    ConnectPort = 22
                }
            )

            # ACT
            Remove-RouterSshPortProxy -ConnectAddress '192.168.137.11'

            $actualDeleteCalls = @($script:_NetshCalls | Where-Object { $_.Args -contains 'delete' })

            # ASSERT
            $actualDeleteCalls.Count | Should -Be $expectedDeleteCount
            $actualDeleteCalls[0].Args | Should -Contain 'listenport=3333'
        }
    }

    Context 'netsh delete fails transiently' {

        It 'warns and does not throw (teardown must stay resilient)' {

            # ARRANGE
            $script:_NetshOutput = New-NetshShowOutput @(
                [PSCustomObject] @{
                    ListenAddress = '0.0.0.0'
                    ListenPort = 2222
                    ConnectAddress = '192.168.137.11'
                    ConnectPort = 22
                }
            )

            $script:_NetshExitCode = 1

            # ACT
            $actualCall = { Remove-RouterSshPortProxy `
                -ConnectAddress '192.168.137.11' `
                -WarningAction SilentlyContinue }

            # ASSERT
            $actualCall | Should -Not -Throw
        }
    }
}
