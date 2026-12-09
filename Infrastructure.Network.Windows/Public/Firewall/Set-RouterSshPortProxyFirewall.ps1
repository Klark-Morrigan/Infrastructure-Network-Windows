<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by provision.ps1.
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

    $wslNetwork = Get-WslNatNetwork

    $remoteAddress = if ($WslNatRange) {
        $WslNatRange
    }
    elseif ($wslNetwork) {
        $wslNetwork.Network
    }

    if (-not $remoteAddress) {

        Write-Host (
            "  [firewall] WSL has not created its NAT network on this host; " +
            "skipping the firewall rule. Start WSL once and re-lay the relay.")

        return
    }

    # Without a saved network there is no gateway to pin the local side to,
    # so an explicit range alone leaves the local address open.
    $localAddress = if ($wslNetwork) {
        $wslNetwork.GatewayAddress
    }
    else {
        'Any'
    }

    $ruleName = Get-RouterSshPortProxyFirewallRuleName -ListenPort $ListenPort

    $scope = "from $remoteAddress to $localAddress (WSL NAT network)"

    # Delete any existing same-named rule before re-adding,
    # so the rule always carries the current scope.
    $existing = Get-NetFirewallRule `
        -DisplayName $ruleName `
        -ErrorAction SilentlyContinue

    if ($existing) {

        Write-Host "  [firewall] inbound rule '$ruleName' present; refreshing to scope it $scope."
        Remove-NetFirewallRule -DisplayName $ruleName
    }
    else {

        Write-Host "  [firewall] adding inbound TCP/$ListenPort allow $scope"
    }

    New-NetFirewallRule `
        -DisplayName $ruleName `
        -Direction Inbound `
        -LocalPort $ListenPort `
        -Protocol TCP `
        -Action Allow `
        -RemoteAddress $remoteAddress `
        -LocalAddress $localAddress |
        Out-Null
}
