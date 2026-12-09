<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.

    Internal: not exported.
#>

# ---------------------------------------------------------------------------
# Get-RouterSshFirewallScope
#
#   The address scope the router SSH relay's inbound allow must carry:
#   which remote addresses it admits, and to which local address.
#
#   Returns $null when there is nothing to scope to:
#   WSL has never created its NAT network and no range was supplied.
#
#   WHY ONE FUNCTION.
#
#   The setter lays the rule with this scope and the check compares the live rule against it.
#
#   Were each to work the scope out for itself, a rule laid with an operator-supplied range
#   would be reported as stale by a check that knew only WSL's saved network.
#
#   THE SCOPE.
#
#   Remote: the operator-supplied range when given, otherwise WSL's saved NAT subnet.
#
#   Local: the host's gateway address on WSL's network.
#   Without a saved network there is no gateway to pin to,
#   so a supplied range alone leaves the local side open ('Any').
# ---------------------------------------------------------------------------

function Get-RouterSshFirewallScope {
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        # Overrides WSL's saved NAT subnet as the remote side.
        [string] $WslNatRange
    )

    $wslNetwork = Get-WslNatNetwork

    $remoteAddress = $WslNatRange `
        ? $WslNatRange `
        : ($wslNetwork ? $wslNetwork.Network : $null)

    if (-not $remoteAddress) {
        return $null
    }

    $localAddress = $wslNetwork `
        ? $wslNetwork.GatewayAddress `
        : 'Any'

    [PSCustomObject] @{
        RemoteAddress = [string] $remoteAddress
        LocalAddress = [string] $localAddress
    }
}
