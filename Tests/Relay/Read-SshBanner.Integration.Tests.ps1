BeforeAll {

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Relay\Read-SshBanner.ps1"
    . "$PSScriptRoot\TcpTestPeers.ps1"

    # Connects to a one-shot responder that sends $Payload, reads its reply, and tears both down.
    function Read-ReplyFromResponder {
        param([string] $Payload)

        $responder = Start-OneShotResponder -Payload $Payload
        $client = [System.Net.Sockets.TcpClient]::new()

        try {

            $client.Connect('127.0.0.1', $responder.Port)

            return Read-SshBanner `
                -Client $client `
                -TimeoutMilliseconds 5000
        }
        finally {

            $client.Dispose()
            Stop-OneShotResponder -Responder $responder
        }
    }
}

Describe 'Read-SshBanner' {

    It 'returns what the peer sent, trimmed' {

        # ARRANGE
        $expectedOutcome = 'Received'
        $expectedText = 'SSH-2.0-OpenSSH_9.6p1 Ubuntu'

        # ACT
        $actualReply = Read-ReplyFromResponder -Payload "SSH-2.0-OpenSSH_9.6p1 Ubuntu`r`n"

        # ASSERT
        $actualReply.Outcome | Should -Be $expectedOutcome
        $actualReply.Text | Should -Be $expectedText
    }

    # Judging the text is the caller's job:
    # a reply that is not SSH must stay distinguishable from no reply at all.
    It 'returns a non-SSH reply as received rather than judging it' {

        # ARRANGE
        $expectedOutcome = 'Received'
        $expectedText = 'HTTP/1.1 200 OK'

        # ACT
        $actualReply = Read-ReplyFromResponder -Payload "HTTP/1.1 200 OK`r`n"

        # ASSERT
        $actualReply.Outcome | Should -Be $expectedOutcome
        $actualReply.Text | Should -Be $expectedText
    }

    It 'reports a peer that closes without sending anything' {

        # ARRANGE
        $expectedOutcome = 'Closed'

        # ACT
        $actualReply = Read-ReplyFromResponder -Payload ''

        # ASSERT
        $actualReply.Outcome | Should -Be $expectedOutcome
        $actualReply.Text | Should -BeNullOrEmpty
    }

    # The stale-forwarding signature: the connect succeeds and nothing ever arrives.
    It 'reports a timeout when the peer accepts and stays silent' {

        # ARRANGE
        $expectedOutcome = 'TimedOut'

        $listener = New-SilentListener
        $client = [System.Net.Sockets.TcpClient]::new()

        try {

            $client.Connect('127.0.0.1', $listener.LocalEndpoint.Port)

            # ACT
            $actualReply = Read-SshBanner `
                -Client $client `
                -TimeoutMilliseconds 1000

            # ASSERT
            $actualReply.Outcome | Should -Be $expectedOutcome
            $actualReply.Text | Should -BeNullOrEmpty
        }
        finally {

            $client.Dispose()
            $listener.Stop()
        }
    }
}
