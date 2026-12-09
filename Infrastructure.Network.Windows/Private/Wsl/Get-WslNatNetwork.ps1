<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.

    Internal: not exported,
    so callers outside the module cannot pin themselves to where WSL keeps its network.
#>

# ---------------------------------------------------------------------------
# Get-WslNatNetwork
#
#   The NAT network WSL2 gives its VM: the subnet and the host's gateway address on it.
#   Returns $null when WSL has never created one on this host.
#
#   WHY THE REGISTRY, NOT THE ADAPTER.
#
#   The vEthernet (WSL*) adapter exists only while the WSL VM runs,
#   and the VM stops on its idle timeout.
#
#   A check of the adapter therefore answers "is WSL running right now",
#   which made the relay's firewall rule depend on timing.
#
#   WSL saves the network it chose under HKLM, and asks for the same one on its next start,
#   so this answer holds while WSL is stopped.
#
#   The saved network is a preference, not a pin:
#   WSL picks another when the saved one clashes with a network the host has joined,
#   and saves that one instead.
#   Whatever reads this must expect it to change.
# ---------------------------------------------------------------------------

function Get-WslNatNetwork {
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()

    $lxssKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss'

    $saved = Get-ItemProperty `
        -Path $lxssKey `
        -ErrorAction SilentlyContinue

    $network = if ($saved) {
        $saved.PSObject.Properties['NatNetwork']
    }

    $gatewayAddress = if ($saved) {
        $saved.PSObject.Properties['NatGatewayIpAddress']
    }

    if (-not $network `
            -or -not $gatewayAddress `
            -or -not $network.Value `
            -or -not $gatewayAddress.Value) {

        return $null
    }

    [PSCustomObject] @{
        Network = [string] $network.Value
        GatewayAddress = [string] $gatewayAddress.Value
    }
}
