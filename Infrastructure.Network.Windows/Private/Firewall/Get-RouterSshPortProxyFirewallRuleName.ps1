<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.

    Internal: not exported,
    so the rule's name can change without a contract change.
#>

# ---------------------------------------------------------------------------
# Get-RouterSshPortProxyFirewallRuleName
#
#   The display name of the inbound allow that pairs with the router SSH portproxy.
#
#   The name is the rule's identity:
#   the setter creates it under this name,
#   and the remover and the check find it by the same name.
#
#   One source keeps the three from drifting apart,
#   which would strand a rule nothing can find or remove.
#
#   Keyed on the listen port alone,
#   so one rule serves every portproxy that listens on that port.
# ---------------------------------------------------------------------------

function Get-RouterSshPortProxyFirewallRuleName {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateRange(1, 65535)]
        [int] $ListenPort
    )

    "Vm-Provisioner: WSL -> router SSH portproxy (TCP/$ListenPort)"
}
