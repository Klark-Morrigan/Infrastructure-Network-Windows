BeforeAll {

    # Stub the two inner relay primitives so the composition can be dot-sourced and asserted in isolation.
    #
    # Their own behaviour is covered in Tests/Portproxy and Tests/Firewall.
    #
    function Set-RouterSshPortProxy { param([string] $ConnectAddress) }
    function Set-RouterSshPortProxyFirewall { param([int] $ListenPort, [string] $WslNatRange) }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Relay\Set-RouterSshRelay.ps1"
}

Describe 'Set-RouterSshRelay' {

    BeforeEach {
        Mock Set-RouterSshPortProxy { }
        Mock Set-RouterSshPortProxyFirewall { }
    }

    Context 'Full set (portproxy + firewall)' {

        It 'lays the portproxy with the connect address and the firewall' {

            # ARRANGE

            # ACT
            Set-RouterSshRelay -ConnectAddress '192.168.137.11'

            # ASSERT
            Should -Invoke Set-RouterSshPortProxy `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $ConnectAddress -eq '192.168.137.11'
                }

            Should -Invoke Set-RouterSshPortProxyFirewall `
                -Times 1 `
                -Exactly
        }
    }

    Context 'FirewallOnly set' {

        It 'lays only the firewall and skips the portproxy' {

            # ARRANGE

            # ACT
            Set-RouterSshRelay -FirewallOnly

            # ASSERT
            Should -Invoke Set-RouterSshPortProxy `
                -Times 0

            Should -Invoke Set-RouterSshPortProxyFirewall `
                -Times 1 `
                -Exactly
        }
    }

    Context 'firewall source range' {

        # An empty range is what makes the firewall setter fall back to WSL's saved subnet.
        It 'leaves the range empty when none is given' {

            # ARRANGE

            # ACT
            Set-RouterSshRelay -ConnectAddress '192.168.137.11'

            # ASSERT
            Should -Invoke Set-RouterSshPortProxyFirewall `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    -not $WslNatRange
                }
        }

        It 'passes a supplied range to the firewall in the full set' {

            # ARRANGE
            $expectedRange = '10.20.30.0/24'

            # ACT
            Set-RouterSshRelay `
                -ConnectAddress '192.168.137.11' `
                -WslNatRange $expectedRange

            # ASSERT
            Should -Invoke Set-RouterSshPortProxyFirewall `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $WslNatRange -eq $expectedRange
                }
        }

        # The pre-laid rule must carry the same scope as the one the full set lays later.
        It 'passes a supplied range to the firewall in the firewall-only set' {

            # ARRANGE
            $expectedRange = '10.20.30.0/24'

            # ACT
            Set-RouterSshRelay `
                -FirewallOnly `
                -WslNatRange $expectedRange

            # ASSERT
            Should -Invoke Set-RouterSshPortProxyFirewall `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $WslNatRange -eq $expectedRange
                }
        }
    }

    Context 'mutually exclusive parameter sets' {

        It 'rejects passing both -ConnectAddress and -FirewallOnly' {

            # ARRANGE

            # ACT
            $actualCall = { Set-RouterSshRelay `
                -ConnectAddress '192.168.137.11' `
                -FirewallOnly }

            # ASSERT
            $actualCall | Should -Throw
        }
    }
}
