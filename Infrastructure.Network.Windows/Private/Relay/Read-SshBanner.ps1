<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.

    Internal: not exported.
#>

# ---------------------------------------------------------------------------
# Read-SshBanner
#
#   Reads the first bytes a connected peer sends, within a time budget,
#   and reports which of three things happened:
#
#     Received - the peer sent something; Text holds it, trimmed.
#     TimedOut - nothing arrived before the budget ran out.
#     Closed   - the peer closed the connection without sending anything.
#
#   Whether the text is an SSH banner is the caller's judgement:
#   this only reads,
#   so "something else answered" stays distinguishable from "nothing answered".
#
#   One read is enough;
#   an SSH server sends its identification string first and unprompted (RFC 4253 s4.2),
#   and it fits well inside the buffer.
#
#   A read timeout surfaces as IOException,
#   which is why that is the exception caught.
# ---------------------------------------------------------------------------

function Read-SshBanner {
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        # A client that is already connected.
        #
        # The caller owns and disposes it.
        #
        [Parameter(Mandatory)]
        [System.Net.Sockets.TcpClient] $Client,

        [Parameter(Mandatory)]
        [ValidateRange(1, [int]::MaxValue)]
        [int] $TimeoutMilliseconds
    )

    $bannerBufferSize = 255

    $stream = $Client.GetStream()
    $stream.ReadTimeout = $TimeoutMilliseconds
    $buffer = [byte[]]::new($bannerBufferSize)

    try {

        $read = $stream.Read(
            $buffer,
            0,
            $buffer.Length)
    }
    catch [System.IO.IOException] {

        return [PSCustomObject] @{
            Outcome = 'TimedOut'
            Text = ''
        }
    }

    if ($read -le 0) {

        return [PSCustomObject] @{
            Outcome = 'Closed'
            Text = ''
        }
    }

    $text = [System.Text.Encoding]::ASCII.GetString(
            $buffer,
            0,
            $read).
        Trim()

    [PSCustomObject] @{
        Outcome = 'Received'
        Text = $text
    }
}
