<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.
#>

# ---------------------------------------------------------------------------
# Set-RouterSshPortProxyFirewall
#
#   Windows Defender Firewall companion to Set-RouterSshPortProxy.
#
#   Without an inbound allow the portproxy listens on 0.0.0.0:<port>
#   but the firewall silently drops inbound TCP from WSL,
#   surfacing later as the "Connection timed out during banner exchange" Ansible UNREACHABLE.
#
#   WHY THE SCOPE IS WSL'S OWN NETWORK.
#
#   The portproxy listens on every host address, including the WiFi one,
#   and the router behind it takes password logins.
#
#   So the allow admits only connections from WSL's NAT subnet (remote address)
#   to the host's gateway address on it (local address).
#
#   A client on the host's LAN connects to the host's LAN address, so it never matches.
#
#   One that spoofs a WSL source address cannot finish the TCP handshake:
#   the host's reply goes to the WSL adapter, not back to it.
#
#   A broad private range such as 172.16.0.0/12 is not safe:
#   public networks hand out addresses from it.
#
#   Both addresses come from WSL's saved network (Get-WslNatNetwork),
#   which holds while WSL is stopped,
#   so the rule is laid whether or not the WSL VM happens to be running.
#
#   Not scoped by interface:
#   WSL regenerates its adapter's GUID across `wsl --shutdown` and reboots,
#   which would strand an interface-pinned rule.
#
#   When WSL moves to another network, the rule goes stale;
#   Test-RouterSshPortProxyFirewall reports that, and re-laying the relay fixes it.
#
#   Refreshed (delete + re-add) on every run, so the rule always carries the current scope;
#   this also migrates rules laid with an older, broader scope.
#
#   Skipped when WSL has never created its NAT network:
#   there is no WSL client to admit and no network to scope to.
# ---------------------------------------------------------------------------

function Set-RouterSshPortProxyFirewall {
    [CmdletBinding()]
    param(
        # Listen port the inbound rule covers.
        #
        # Must match the Set-RouterSshPortProxy listen port - same default.
        #
        [int] $ListenPort = 2222,

        # Source subnet the allow is scoped to.
        #
        # Defaults to WSL's saved NAT subnet;
        # pass one only to override it.
        #
        [string] $WslNatRange
    )

    $scope = Get-RouterSshFirewallScope -WslNatRange $WslNatRange

    if (-not $scope) {

        Write-Host (
            "  [firewall] WSL has not created its NAT network on this host; " +
            "skipping the firewall rule. Start WSL once and re-lay the relay.")

        return
    }

    $ruleName = Get-RouterSshPortProxyFirewallRuleName -ListenPort $ListenPort

    $scopeText = Format-FirewallAddressScope `
        -RemoteAddress $scope.RemoteAddress `
        -LocalAddress $scope.LocalAddress

    # Clear before laying, so the rule always carries the current scope
    # and no rule under the earlier name keeps admitting a broader one.
    $removedNames = Clear-RouterSshPortProxyFirewallRules -ListenPort $ListenPort

    if ($removedNames.Count -gt 0) {

        Write-Host (
            "  [firewall] removed '$($removedNames -join "', '")'; " +
            "laying '$ruleName' $scopeText (WSL NAT network).")
    }
    else {

        Write-Host "  [firewall] adding inbound TCP/$ListenPort allow $scopeText (WSL NAT network)"
    }

    New-NetFirewallRule `
        -DisplayName $ruleName `
        -Direction Inbound `
        -LocalPort $ListenPort `
        -Protocol TCP `
        -Action Allow `
        -RemoteAddress $scope.RemoteAddress `
        -LocalAddress $scope.LocalAddress |
        Out-Null
}
