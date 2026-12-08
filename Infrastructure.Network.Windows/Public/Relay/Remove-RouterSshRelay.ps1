<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.
#>

# ---------------------------------------------------------------------------
# Remove-RouterSshRelay
#
#   Teardown counterpart to Set-RouterSshRelay:
#   removes the host-side netsh portproxy (Remove-RouterSshPortProxy)
#   AND its Windows Firewall companion (Remove-RouterSshPortProxyFirewall) for a router being torn down,
#   so the relay surface comes down symmetrically with the way it went up.
#
#   Pairing both behind one call mirrors Set-RouterSshRelay
#   and stops a caller from sweeping the portproxy
#   while leaving the firewall rule (or vice versa) lingering after the router is gone.
#
#   Both inner removers are idempotent (absent rule -> log + return)
#   and best-effort (a stuck netsh delete is warned, not thrown),
#   so a half-present relay or a re-run is handled cleanly.
#
#   The portproxy is keyed on the CONNECT target (router IP), the firewall on the listen port -
#   see each inner remover for why.
#
#   WHY THE FIREWALL RULE CAN OUTLIVE THE TEARDOWN.
#
#   The two keys do not match.
#
#   One firewall rule serves every portproxy on its listen port,
#   but only the portproxies forwarding to this router are removed.
#
#   A teardown for one router IP would otherwise delete the rule
#   that another router's relay on the same port still needs,
#   leaving it answering on the host and dead from WSL.
#
#   So the rule goes only once no portproxy listens on its port.
#
#   A portproxy whose delete failed also keeps the rule, which is right: it still needs it.
# ---------------------------------------------------------------------------

function Remove-RouterSshRelay {
    [CmdletBinding()]
    param(
        # Router VM's reachable IP whose relays are removed -
        # the same value the provision side passed to Set-RouterSshRelay's -ConnectAddress.
        #
        # Forwarded to Remove-RouterSshPortProxy.
        #
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $ConnectAddress,

        # Router SSH port the portproxy forwards to.
        #
        # Matches Set-RouterSshPortProxy's default.
        #
        [int] $ConnectPort = 22,

        # Listen port whose firewall rule is removed.
        #
        # Matches Set-RouterSshPortProxyFirewall's default.
        #
        [int] $ListenPort = 2222
    )

    Remove-RouterSshPortProxy `
        -ConnectAddress $ConnectAddress `
        -ConnectPort $ConnectPort

    $remainingRelays = @(Get-NetshPortProxyRules |
        Where-Object { $_.ListenPort -eq $ListenPort })

    if ($remainingRelays.Count -gt 0) {

        foreach ($relay in $remainingRelays) {

            Write-Host (
                "  [firewall] keeping the TCP/{0} rule: {1}:{0} -> {2}:{3} still listens on it." -f
                $ListenPort,
                $relay.ListenAddress,
                $relay.ConnectAddress,
                $relay.ConnectPort)
        }

        return
    }

    Remove-RouterSshPortProxyFirewall -ListenPort $ListenPort
}
