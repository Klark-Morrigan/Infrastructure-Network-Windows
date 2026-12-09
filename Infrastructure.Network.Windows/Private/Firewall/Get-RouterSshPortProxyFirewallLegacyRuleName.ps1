<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.

    Internal: not exported.
#>

# ---------------------------------------------------------------------------
# Get-RouterSshPortProxyFirewallLegacyRuleName
#
#   The display name the router SSH portproxy's inbound allow carried up to module 1.6.0.
#
#   Hosts provisioned by those versions still hold a rule under it.
#
#   Nothing looks a rule up by this name to use it;
#   it exists so the setter and the remover can delete that rule
#   instead of leaving it admitting traffic beside the current one.
# ---------------------------------------------------------------------------

function Get-RouterSshPortProxyFirewallLegacyRuleName {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateRange(1, 65535)]
        [int] $ListenPort
    )

    "Vm-Provisioner: WSL -> router SSH portproxy (TCP/$ListenPort)"
}
