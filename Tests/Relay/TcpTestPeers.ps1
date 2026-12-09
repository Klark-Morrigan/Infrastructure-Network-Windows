<#
.NOTES
    Loopback TCP peers for the Relay integration suites.

    Dot-source it from a suite's BeforeAll.

    The suites drive REAL loopback sockets rather than mocking TcpClient.

    Everything they verify is what happens on the wire:
    a mocked socket would assert the test's own fiction
    and prove nothing about the failure modes the probe exists to catch.
#>

# A listener that is Start()ed but never Accept()s.
#
# The OS completes the TCP handshake from the backlog,
# so a client connects successfully and then waits forever for data -
# which is EXACTLY the stale-forwarding signature:
# iphlpsvc accepts on the host and never delivers the onward hop.
#
# No background thread needed for this one.
#
function New-SilentListener {

    $listener = [System.Net.Sockets.TcpListener]::new(
        [System.Net.IPAddress]::Loopback,
        0)

    $listener.Start()
    return $listener
}

# A port nothing is listening on.
#
# Bind an ephemeral port, note it, then release it -
# far more reliable than hoping a hardcoded port is free.
#
function Get-UnusedPort {

    $probe = [System.Net.Sockets.TcpListener]::new(
        [System.Net.IPAddress]::Loopback,
        0)

    $probe.Start()

    $port = $probe.LocalEndpoint.Port

    $probe.Stop()
    return $port
}

# Starts a listener that accepts ONE connection and writes $Payload,
# or closes at once when $Payload is empty.
#
# Returns the listener, its port and the job serving it;
# hand the object to Stop-OneShotResponder when the probe is done.
#
function Start-OneShotResponder {
    param([string] $Payload)

    $listener = [System.Net.Sockets.TcpListener]::new(
        [System.Net.IPAddress]::Loopback,
        0)

    $listener.Start()

    # $using: rather than -ArgumentList:
    # a thread job runs in-process,
    # so the listener object crosses by reference with no serialization,
    # and it keeps PSScriptAnalyzer's new-runspace scope rule satisfied without a suppression.
    $job = Start-ThreadJob -ScriptBlock {

        $client = ($using:listener).AcceptTcpClient()
        $stream = $client.GetStream()
        $payloadIn = $using:Payload

        if ($payloadIn) {

            $bytes = [System.Text.Encoding]::ASCII.GetBytes($payloadIn)

            $stream.Write(
                $bytes,
                0,
                $bytes.Length)

            $stream.Flush()
        }

        # Closing without writing is the "connection closed without a banner" case;
        # closing after writing is harmless (the probe has already read what it needs).
        $client.Close()
    }

    [PSCustomObject] @{
        Listener = $listener
        Port = $listener.LocalEndpoint.Port
        Job = $job
    }
}

function Stop-OneShotResponder {
    param([object] $Responder)

    $Responder.Job |
        Remove-Job `
            -Force `
            -ErrorAction SilentlyContinue

    $Responder.Listener.Stop()
}
