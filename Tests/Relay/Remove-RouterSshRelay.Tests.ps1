BeforeAll {

    # Stub the two inner removers and the portproxy reader
    # so the composition can be dot-sourced and asserted in isolation.
    #
    # Their own behaviour is covered in Tests/Portproxy and Tests/Firewall.
    #
    function Remove-RouterSshPortProxy { param(
        [string] $ConnectAddress,
        [int] $ConnectPort) }

    function Remove-RouterSshPortProxyFirewall { param([int] $ListenPort) }
    function Get-NetshPortProxyRules { }

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Relay\Remove-RouterSshRelay.ps1"

    function New-PortProxyRule {
        param(
            [int] $ListenPort,
            [string] $ConnectAddress
        )

        [PSCustomObject] @{
            ListenAddress = '0.0.0.0'
            ListenPort = $ListenPort
            ConnectAddress = $ConnectAddress
            ConnectPort = 22
        }
    }
}

Describe 'Remove-RouterSshRelay' {

    BeforeEach {

        Mock Remove-RouterSshPortProxy { }
        Mock Remove-RouterSshPortProxyFirewall { }
    }

    It 'removes the portproxy for the connect address and the firewall' {

        # ARRANGE
        Mock Get-NetshPortProxyRules { }

        # ACT
        Remove-RouterSshRelay -ConnectAddress '192.168.137.11'

        # ASSERT
        Should -Invoke Remove-RouterSshPortProxy `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $ConnectAddress -eq '192.168.137.11'
            }

        Should -Invoke Remove-RouterSshPortProxyFirewall `
            -Times 1 `
            -Exactly
    }

    It 'forwards a custom listen port to the firewall remover' {

        # ARRANGE
        Mock Get-NetshPortProxyRules { }

        # ACT
        Remove-RouterSshRelay `
            -ConnectAddress '192.168.137.11' `
            -ListenPort 8222

        # ASSERT
        Should -Invoke Remove-RouterSshPortProxyFirewall `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $ListenPort -eq 8222
            }
    }

    It 'forwards a custom connect port to the portproxy remover' {

        # ARRANGE
        Mock Get-NetshPortProxyRules { }

        # ACT
        Remove-RouterSshRelay `
            -ConnectAddress '192.168.137.11' `
            -ConnectPort 2200

        # ASSERT
        Should -Invoke Remove-RouterSshPortProxy `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $ConnectPort -eq 2200
            }
    }

    # The rule is keyed on the listen port alone.
    #
    # Tearing down one router must not take the rule from another router's relay on the same port,
    # or that relay answers on the host and is dead from WSL.
    #
    It 'keeps the firewall rule while another relay still listens on its port' {

        # ARRANGE
        Mock Get-NetshPortProxyRules { New-PortProxyRule `
            -ListenPort 2222 `
            -ConnectAddress '192.168.137.11' }

        # ACT
        Remove-RouterSshRelay -ConnectAddress '192.168.137.10'

        # ASSERT
        Should -Invoke Remove-RouterSshPortProxyFirewall `
            -Times 0 `
            -Exactly
    }

    It 'removes the firewall rule when the remaining relays listen on other ports' {

        # ARRANGE
        Mock Get-NetshPortProxyRules { New-PortProxyRule `
            -ListenPort 8222 `
            -ConnectAddress '192.168.137.11' }

        # ACT
        Remove-RouterSshRelay -ConnectAddress '192.168.137.10'

        # ASSERT
        Should -Invoke Remove-RouterSshPortProxyFirewall `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $ListenPort -eq 2222
            }
    }
}
