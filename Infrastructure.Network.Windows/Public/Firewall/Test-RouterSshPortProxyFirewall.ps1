<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.
#>

# ---------------------------------------------------------------------------
# Test-RouterSshPortProxyFirewall
#
#   Checks that the inbound allow Set-RouterSshPortProxyFirewall lays is present, enabled,
#   and scoped to WSL's current NAT network.
#
#   The read counterpart to that setter and its remover.
#
#   WHY A CONFIGURATION READ.
#
#   A host-side probe of the relay connects over loopback,
#   and loopback skips Windows Firewall.
#
#   So a probe from the host reports a healthy relay
#   while every WSL client is dropped at the host's listener.
#
#   The rule can still go missing:
#   anything that deletes it, a teardown or a firewall reset,
#   leaves the portproxy answering locally and dead from WSL.
#
#   Reading the rule is the only host-side way to see that.
#
#   It proves the rule exists, not that WSL traffic passes it.
#
#   A WSL-side probe remains the stronger check where one can run.
#
#   WHY THE SCOPE IS COMPARED.
#
#   WSL can move to another NAT network, such as when its saved one clashes with a network the host joins.
#   A rule scoped to the old one is present and enabled but admits nothing from WSL.
#
#   Passes when WSL has never created its NAT network: there is no WSL client to admit.
#   WSL's saved network holds while its VM is stopped,
#   so the verdict does not depend on whether the VM happens to be running.
#
#   Returns a result object rather than throwing,
#   matching the Test-* verb contract in this module.
#
#   Reason is written to be shown to an operator verbatim.
# ---------------------------------------------------------------------------

function Test-RouterSshPortProxyFirewall {
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        # Must match the listen port Set-RouterSshRelay laid.
        #
        # Both default to 2222.
        #
        [Parameter()]
        [ValidateRange(1, 65535)]
        [int] $ListenPort = 2222
    )

    $ruleName = Get-RouterSshPortProxyFirewallRuleName -ListenPort $ListenPort

    $result = [PSCustomObject] @{
        Ok = $false
        RuleName = $ruleName
        Reason = ''
    }

    $wslNetwork = Get-WslNatNetwork
    if (-not $wslNetwork) {

        $result.Ok = $true
        $result.Reason =
            "WSL has not created its NAT network on this host, " +
            "so no firewall rule is needed for port $ListenPort."

        return $result
    }

    $repairAdvice =
        "Re-lay the relay from an elevated prompt with " +
        "Set-RouterSshRelay -ConnectAddress <router-ip>, or run the " +
        "provisioner's network preflight with -AutoRepair."

    $rules = @(Get-NetFirewallRule `
        -DisplayName $ruleName `
        -ErrorAction SilentlyContinue)

    if ($rules.Count -eq 0) {

        $result.Reason =
            "No inbound firewall rule '$ruleName'. Windows Firewall drops " +
            "WSL's connections to port $ListenPort before they reach the " +
            "portproxy, although the relay answers on the host itself. " +
            $repairAdvice

        return $result
    }

    # Enabled is an enum on the real rule object;
    # its string form is 'True' or 'False'.
    $enabledRules = @($rules | Where-Object { "$($_.Enabled)" -eq 'True' })
    if ($enabledRules.Count -eq 0) {

        $result.Reason =
            "The inbound firewall rule '$ruleName' exists but is disabled, " +
            "so Windows Firewall drops WSL's connections to port " +
            "$ListenPort. " + $repairAdvice

        return $result
    }

    # Windows Firewall reads an IPv4 subnet back in mask form,
    # whichever form the rule was created with.
    $expectedRemoteAddresses = @(
        $wslNetwork.Network
        ConvertTo-Ipv4MaskNotation -Subnet $wslNetwork.Network
    )
    $expectedScope = "from $($wslNetwork.Network) to $($wslNetwork.GatewayAddress)"

    try {
        $filters = @($enabledRules | Get-NetFirewallAddressFilter -ErrorAction Stop)
    }
    catch {

        $result.Reason =
            "Could not read the scope of the inbound firewall rule '$ruleName': " +
            "$($_.Exception.Message) It must admit WSL $expectedScope."

        return $result
    }

    $matchingFilters = @($filters | Where-Object {
        (@($_.RemoteAddress) -join ',') -in $expectedRemoteAddresses -and
        (@($_.LocalAddress) -join ',') -eq $wslNetwork.GatewayAddress
    })

    if ($matchingFilters.Count -eq 0) {

        $actualScopes = @($filters | ForEach-Object {
            "from $(@($_.RemoteAddress) -join ',') to $(@($_.LocalAddress) -join ',')"
        })

        $result.Reason =
            "The inbound firewall rule '$ruleName' admits $($actualScopes -join '; '), " +
            "but WSL's NAT network is now $expectedScope, " +
            "so Windows Firewall drops WSL's connections to port $ListenPort. " +
            $repairAdvice

        return $result
    }

    $result.Ok = $true
    $result.Reason = "Inbound firewall rule '$ruleName' is present, enabled and admits WSL $expectedScope."
    return $result
}
