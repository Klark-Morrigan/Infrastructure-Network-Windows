<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.

    Internal: not exported,
    so callers outside the module cannot pin themselves to how WSL is detected.
#>

# ---------------------------------------------------------------------------
# Test-WslAdapterPresence
#
#   Whether WSL is installed on this host, judged by its vEthernet (WSL*) adapter.
#
#   The router SSH portproxy firewall rule exists only for WSL clients,
#   so the functions that set, remove and check it all skip their work when this is false.
#
#   The adapter serves only as a presence signal.
#
#   Nothing binds to it: WSL regenerates its interface GUID across `wsl --shutdown` and reboots.
# ---------------------------------------------------------------------------

function Test-WslAdapterPresence {
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    $wslAdapter = `
        Get-NetAdapter -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like 'vEthernet (WSL*' } |
        Select-Object -First 1

    [bool] $wslAdapter
}
