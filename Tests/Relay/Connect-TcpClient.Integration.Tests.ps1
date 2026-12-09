BeforeAll {

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Relay\Connect-TcpClient.ps1"
    . "$PSScriptRoot\TcpTestPeers.ps1"
}

Describe 'Connect-TcpClient' {

    It 'reports a connection, and no fault, when something listens' {

        # ARRANGE
        $listener = New-SilentListener
        $client = [System.Net.Sockets.TcpClient]::new()

        try {

            # ACT
            $actualConnection = Connect-TcpClient `
                -Client $client `
                -Address '127.0.0.1' `
                -Port $listener.LocalEndpoint.Port `
                -TimeoutMilliseconds 5000

            # ASSERT
            $actualConnection.Connected | Should -BeTrue
            $actualConnection.Fault | Should -BeNullOrEmpty
        }
        finally {

            $client.Dispose()
            $listener.Stop()
        }
    }

    # A refusal faults the connect task,
    # and Task.Wait rethrows that instead of returning false.
    #
    # Reported as a result,
    # the caller can give its own advice and still quote the socket error.
    #
    It 'reports no connection and quotes the socket error when the port refuses' {

        # ARRANGE
        $unusedPort = Get-UnusedPort
        $client = [System.Net.Sockets.TcpClient]::new()

        try {

            # ACT
            $actualConnection = Connect-TcpClient `
                -Client $client `
                -Address '127.0.0.1' `
                -Port $unusedPort `
                -TimeoutMilliseconds 5000

            # ASSERT
            $actualConnection.Connected | Should -BeFalse
            $actualConnection.Fault | Should -BeLike '*refused*'
        }
        finally {

            $client.Dispose()
        }
    }

    It 'does not throw on a refused connect' {

        # ARRANGE
        $unusedPort = Get-UnusedPort
        $client = [System.Net.Sockets.TcpClient]::new()

        try {

            # ACT
            $actualCall = { Connect-TcpClient `
                -Client $client `
                -Address '127.0.0.1' `
                -Port $unusedPort `
                -TimeoutMilliseconds 1000 }

            # ASSERT
            $actualCall | Should -Not -Throw
        }
        finally {

            $client.Dispose()
        }
    }
}
