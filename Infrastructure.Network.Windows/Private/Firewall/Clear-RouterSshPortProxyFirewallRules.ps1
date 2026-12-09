<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.

    Internal: not exported.
#>

# ---------------------------------------------------------------------------
# Clear-RouterSshPortProxyFirewallRules
#
#   Removes every inbound allow the router SSH portproxy has on a listen port:
#   the rule under its current name and any left under the legacy name.
#
#   Returns the display names it removed, empty when there was none.
#
#   The setter clears before it lays, so a refresh can never leave an older,
#   broader rule admitting traffic beside the new one.
#
#   The remover clears and stops.
# ---------------------------------------------------------------------------

function Clear-RouterSshPortProxyFirewallRules {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [ValidateRange(1, 65535)]
        [int] $ListenPort
    )

    $ruleNames = @(
        Get-RouterSshPortProxyFirewallRuleName -ListenPort $ListenPort
        Get-RouterSshPortProxyFirewallLegacyRuleName -ListenPort $ListenPort
    )

    $removedNames = @()

    foreach ($ruleName in $ruleNames) {

        $existing = Get-NetFirewallRule `
            -DisplayName $ruleName `
            -ErrorAction SilentlyContinue

        if (-not $existing) {
            continue
        }

        Remove-NetFirewallRule -DisplayName $ruleName
        $removedNames += $ruleName
    }

    , [string[]] $removedNames
}
