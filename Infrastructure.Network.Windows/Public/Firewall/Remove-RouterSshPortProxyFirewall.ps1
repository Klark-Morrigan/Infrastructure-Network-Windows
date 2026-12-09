<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by deprovision.ps1.
#>

# ---------------------------------------------------------------------------
# Remove-RouterSshPortProxyFirewall
#
#   Teardown counterpart to Set-RouterSshPortProxyFirewall.
#
#   Removes the inbound allow rule that companion creates for the WSL -> router SSH portproxy,
#   so the firewall surface is torn down symmetrically with the portproxy itself
#   rather than lingering after the router is gone.
#
#   The rule is found by the same port-keyed name the setter gives it.
#
#   ListenPort defaults to 2222, the same default the setter uses.
#
#   The rule serves every portproxy on its listen port,
#   so removing it unconditionally would cut off a relay that is still in use.
#
#   Remove-RouterSshRelay owns that decision;
#   this function removes the rule when asked.
#
#   Not gated on WSL: a rule left behind after WSL is gone still admits traffic,
#   so whatever exists is removed.
#
#   Idempotent: absent rule -> logs and returns.
# ---------------------------------------------------------------------------

function Remove-RouterSshPortProxyFirewall {
    [CmdletBinding()]
    param(
        # Listen port whose rule is removed.
        #
        # Must match the Set-RouterSshPortProxyFirewall listen port - same default.
        #
        [int] $ListenPort = 2222
    )

    $ruleName = Get-RouterSshPortProxyFirewallRuleName `
        -ListenPort $ListenPort

    $existing = Get-NetFirewallRule `
        -DisplayName $ruleName `
        -ErrorAction SilentlyContinue

    if (-not $existing) {

        Write-Host "  [firewall] no inbound rule '$ruleName' - nothing to remove."
        return
    }

    Write-Host "  [firewall] removing inbound rule '$ruleName'."
    Remove-NetFirewallRule -DisplayName $ruleName
}
