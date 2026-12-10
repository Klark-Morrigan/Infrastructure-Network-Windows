<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.

    Internal: not exported.
#>

# ---------------------------------------------------------------------------
# Connect-TcpClient
#
#   Connects a TcpClient within a time budget and reports how it went,
#   without throwing for the ordinary ways a connect fails.
#
#   Returns Connected, and Fault:
#   the socket error when the connect was refused or failed outright,
#   empty when the budget simply ran out.
#
#   The caller owns the client and disposes it.
#
#   WHY NOT THE SYNCHRONOUS CONNECT.
#
#   The sync overload ignores any timeout and can hang on SYN retries for the OS default (~20s+),
#   which is far too long for a gate.
#
#   WHY THE FAULT IS CAUGHT HERE.
#
#   Task.Wait reports the two ways a connect can fail differently:
#   an expired budget returns false,
#   while a refusal FAULTS the task and is rethrown.
#
#   Both mean nothing usable answered.
#   Catching the fault lets the caller give one verdict for both
#   and still quote the socket error,
#   which tells a refusal from a silently black-holed port.
# ---------------------------------------------------------------------------

function Connect-TcpClient {
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [System.Net.Sockets.TcpClient] $Client,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Address,

        [Parameter(Mandatory)]
        [ValidateRange(1, 65535)]
        [int] $Port,

        [Parameter(Mandatory)]
        [ValidateRange(1, [int]::MaxValue)]
        [int] $TimeoutMilliseconds
    )

    $connectTask = $Client.ConnectAsync($Address, $Port)
    $fault = ''

    try {

        $connected = $connectTask.Wait($TimeoutMilliseconds) `
            -and $Client.Connected
    }
    catch {

        $connected = $false

        # Unwrap to the socket error:
        # Wait raises AggregateException and PowerShell wraps that again,
        # so the outer messages say only that something went wrong, not what.
        $inner = $_.Exception

        while ($inner.InnerException) {
            $inner = $inner.InnerException
        }

        $fault = $inner.Message
    }

    [PSCustomObject] @{
        Connected = [bool] $connected
        Fault = [string] $fault
    }
}
