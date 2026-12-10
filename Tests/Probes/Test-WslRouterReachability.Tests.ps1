BeforeAll {

    # Invoke-WslShell ships in Infrastructure.Wsl (PSGallery).
    #
    # Production imports the module;
    # tests stub it at file scope so Pester's Mock can bind without pulling in the real wsl.exe dependency.
    #
    function Invoke-WslShell {
        param([string] $Distro, [string] $Command)

        $global:LASTEXITCODE = 0
    }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Probes\Test-WslRouterReachability.ps1"

    $script:_TmpDir = Join-Path `
        ([IO.Path]::GetTempPath()) `
        "wsl-probe-tests"

    if (-not (Test-Path -LiteralPath $script:_TmpDir)) {

        New-Item `
            -ItemType Directory `
            -Path $script:_TmpDir `
            -Force |
            Out-Null
    }
}

AfterAll {

    Remove-Item `
        -LiteralPath $script:_TmpDir `
        -Recurse `
        -Force `
        -ErrorAction SilentlyContinue
}

Describe 'Test-WslRouterReachability' {

    BeforeEach {

        $script:_LogPath = Join-Path $script:_TmpDir "probe-$([guid]::NewGuid()).log"

        # Default mock: every probe succeeds.
        #
        # Mock fires in the source file's scope,
        # which `function global:` cannot reach when the source has its own local Invoke-WslShell.
        #
        Mock Invoke-WslShell {
            param([string] $Distro, [string] $Command)

            if ($Command -match '^true$') {
                $global:LASTEXITCODE = 0
                return ''
            }

            if ($Command -match '^ping ') {
                $global:LASTEXITCODE = 0
                return '3 packets transmitted, 3 received, 0% packet loss'
            }

            if ($Command -match '^nc ') {
                $global:LASTEXITCODE = 0
                return 'Connection to 127.0.0.1 2222 port [tcp/*] succeeded!'
            }

            if ($Command -match '^ssh ') {

                # ssh succeeded TCP+banner, failed auth -
                # that is a SUCCESSFUL banner exchange for this probe's purpose.
                $global:LASTEXITCODE = 255
                return 'sshprobe@127.0.0.1: Permission denied (publickey,password).'
            }

            $global:LASTEXITCODE = 0
            return ''
        }
    }

    Context 'happy path' {

        It 'returns IcmpOk + TcpOk + SshBannerOk all true' {

            # ARRANGE

            # ACT
            $actualResult = Test-WslRouterReachability `
                -WslDistro 'Ubuntu-24.04' `
                -TargetAddress '127.0.0.1' `
                -TargetPort 2222 `
                -LogPath $script:_LogPath

            # ASSERT
            $actualResult.IcmpOk | Should -Be $true
            $actualResult.TcpOk | Should -Be $true
            $actualResult.SshBannerOk | Should -Be $true
        }

        It 'writes a transcript containing each probe section' {

            # ARRANGE

            # ACT
            Test-WslRouterReachability `
                -WslDistro 'Ubuntu-24.04' `
                -TargetAddress '127.0.0.1' `
                -LogPath $script:_LogPath |
                Out-Null

            $actualLog = Get-Content `
                -LiteralPath $script:_LogPath `
                -Raw

            # ASSERT
            $actualLog | Should -Match '=== Test-WslRouterReachability ==='
            $actualLog | Should -Match '--- ping -c 3'
            $actualLog | Should -Match '--- nc '
            $actualLog | Should -Match '--- ssh banner probe'
            $actualLog | Should -Match 'IcmpOk=True; TcpOk=True; SshBannerOk=True'
        }
    }

    Context 'TCP failure' {

        It 'reports TcpOk=$false when nc exits non-zero' {

            # ARRANGE
            Mock Invoke-WslShell {
                param([string] $Distro, [string] $Command)

                if ($Command -match '^true$') {
                    $global:LASTEXITCODE = 0
                    return ''
                }

                if ($Command -match '^nc ') {
                    $global:LASTEXITCODE = 1
                    return 'nc: connect failed'
                }

                $global:LASTEXITCODE = 0
                return ''
            }

            # ACT
            $actualResult = Test-WslRouterReachability `
                -WslDistro 'Ubuntu-24.04' `
                -TargetAddress '127.0.0.1' `
                -LogPath $script:_LogPath

            # ASSERT
            $actualResult.TcpOk | Should -Be $false
        }
    }

    Context 'SSH banner exchange interpretation' {

        It 'treats "Permission denied" as banner OK (sshd was talking)' {

            # ARRANGE
            # default mock returns Permission denied

            # ACT
            $actualResult = Test-WslRouterReachability `
                -WslDistro 'Ubuntu-24.04' `
                -TargetAddress '127.0.0.1' `
                -LogPath $script:_LogPath

            # ASSERT
            $actualResult.SshBannerOk | Should -Be $true
        }

        It 'treats "Connection refused" as banner NOT OK' {

            # ARRANGE
            Mock Invoke-WslShell {
                param([string] $Distro, [string] $Command)

                if ($Command -match '^true$') {
                    $global:LASTEXITCODE = 0
                    return ''
                }

                if ($Command -match '^ssh ') {
                    $global:LASTEXITCODE = 255
                    return 'ssh: connect to host 127.0.0.1 port 2222: Connection refused'
                }

                $global:LASTEXITCODE = 0
                return 'OK'
            }

            # ACT
            $actualResult = Test-WslRouterReachability `
                -WslDistro 'Ubuntu-24.04' `
                -TargetAddress '127.0.0.1' `
                -LogPath $script:_LogPath

            # ASSERT
            $actualResult.SshBannerOk | Should -Be $false
        }

        # The classic Ansible failure mode -
        # banner exchange never completed.
        #
        # Probe must report SshBannerOk=$false.
        #
        It 'treats "banner exchange" timeout as banner NOT OK' {

            # ARRANGE
            Mock Invoke-WslShell {
                param([string] $Distro, [string] $Command)

                if ($Command -match '^true$') {
                    $global:LASTEXITCODE = 0
                    return ''
                }

                if ($Command -match '^ssh ') {
                    $global:LASTEXITCODE = 255
                    return 'kex_exchange_identification: Connection closed by remote host (banner exchange timeout)'
                }

                $global:LASTEXITCODE = 0
                return 'OK'
            }

            # ACT
            $actualResult = Test-WslRouterReachability `
                -WslDistro 'Ubuntu-24.04' `
                -TargetAddress '127.0.0.1' `
                -LogPath $script:_LogPath

            # ASSERT
            $actualResult.SshBannerOk | Should -Be $false
        }
    }

    Context 'WSL distro reachability preflight' {

        It 'throws when the WSL distro is not reachable' {

            # ARRANGE
            Mock Invoke-WslShell {
                param([string] $Distro, [string] $Command)

                $global:LASTEXITCODE = 1
                return 'There is no distribution with the supplied name.'
            }

            # ACT
            $actualCall = { Test-WslRouterReachability `
                -WslDistro 'Nonexistent' `
                -TargetAddress '127.0.0.1' `
                -LogPath $script:_LogPath }

            # ASSERT
            $actualCall | Should -Throw -ExpectedMessage "*WSL distro 'Nonexistent' is not reachable*"
        }
    }
}
