BeforeAll {

    # Stub netsh at file scope so per-test Mocks can shape the output without invoking the real binary.
    function global:netsh {

        $output = $script:_NetshOutput
        $global:LASTEXITCODE = 0
        return $output
    }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Portproxy\Get-NetshPortProxyRules.ps1"

    # Mimic the textual shape `netsh interface portproxy show v4tov4` emits,
    # including the locale-stable rule rows.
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

Describe 'Get-NetshPortProxyRules' {

    It 'returns an empty array when no rules are configured' {

        # ARRANGE
        $expectedRuleCount = 0

        $script:_NetshOutput = New-NetshShowOutput @()

        # ACT
        $actualRules = @(Get-NetshPortProxyRules)

        # ASSERT
        $actualRules.Count | Should -Be $expectedRuleCount
    }

    It 'returns an empty array when netsh produces no output at all' {

        # ARRANGE
        $expectedRuleCount = 0

        $script:_NetshOutput = $null

        # ACT
        $actualRules = @(Get-NetshPortProxyRules)

        # ASSERT
        $actualRules.Count | Should -Be $expectedRuleCount
    }

    It 'parses a single rule into the expected shape' {

        # ARRANGE
        $expectedRuleCount = 1
        $expectedListenAddress = '127.0.0.1'
        $expectedListenPort = 2222
        $expectedConnectAddress = '192.168.137.10'
        $expectedConnectPort = 22

        $script:_NetshOutput = New-NetshShowOutput @(
            [PSCustomObject] @{
                ListenAddress = '127.0.0.1'
                ListenPort = 2222
                ConnectAddress = '192.168.137.10'
                ConnectPort = 22
            }
        )

        # ACT
        $actualRules = @(Get-NetshPortProxyRules)

        # ASSERT
        $actualRules.Count | Should -Be $expectedRuleCount
        $actualRules[0].ListenAddress | Should -Be $expectedListenAddress
        $actualRules[0].ListenPort | Should -Be $expectedListenPort
        $actualRules[0].ConnectAddress | Should -Be $expectedConnectAddress
        $actualRules[0].ConnectPort | Should -Be $expectedConnectPort
    }

    It 'parses multiple rules' {

        # ARRANGE
        $expectedRuleCount = 2
        $expectedSecondListenPort = 2223

        $script:_NetshOutput = New-NetshShowOutput @(
            [PSCustomObject] @{
                ListenAddress = '127.0.0.1'
                ListenPort = 2222
                ConnectAddress = '192.168.137.10'
                ConnectPort = 22
            }
            [PSCustomObject] @{
                ListenAddress = '127.0.0.1'
                ListenPort = 2223
                ConnectAddress = '192.168.137.11'
                ConnectPort = 22
            }
        )

        # ACT
        $actualRules = @(Get-NetshPortProxyRules)

        # ASSERT
        $actualRules.Count | Should -Be $expectedRuleCount
        $actualRules[1].ListenPort | Should -Be $expectedSecondListenPort
    }

    # Downstream callers compare ports with -eq <int>;
    # if parsed as string the comparison silently fails under PowerShell's type coercion rules.
    #
    # Explicit type assertion guards against a regression that would re-introduce the silent miss.
    #
    It 'returns ports as integers (not strings)' {

        # ARRANGE
        $script:_NetshOutput = New-NetshShowOutput @(
            [PSCustomObject] @{
                ListenAddress = '127.0.0.1'
                ListenPort = 2222
                ConnectAddress = '192.168.137.10'
                ConnectPort = 22
            }
        )

        # ACT
        $actualRules = @(Get-NetshPortProxyRules)

        # ASSERT
        $actualRules[0].ListenPort | Should -BeOfType [int]
        $actualRules[0].ConnectPort | Should -BeOfType [int]
    }

    # The regex anchors on "<ipv4> <port> <ipv4> <port>"
    # so cosmetic header changes (e.g. a locale-translated label, an extra blank line) do not produce a phantom rule.
    It 'ignores header rows even when the layout shifts' {

        # ARRANGE
        $expectedRuleCount = 1
        $expectedListenPort = 2222

        $script:_NetshOutput = @(
            'Some translated header text here',
            '',
            'Another line',
            'Address         Port        Address         Port',
            '--------------- ----------  --------------- ----------',
            '127.0.0.1       2222        192.168.137.10  22'
        )

        # ACT
        $actualRules = @(Get-NetshPortProxyRules)

        # ASSERT
        $actualRules.Count | Should -Be $expectedRuleCount
        $actualRules[0].ListenPort | Should -Be $expectedListenPort
    }
}
