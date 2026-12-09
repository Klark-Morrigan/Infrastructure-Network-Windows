<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.

    Internal: not exported.
#>

# ---------------------------------------------------------------------------
# Test-FirewallAddressFilterScope
#
#   Whether a firewall rule's address filter carries exactly the expected scope.
#
#   Windows Firewall reads an IPv4 subnet back in mask form (172.29.96.0/255.255.240.0)
#   whichever form the rule was created with,
#   so the expected remote subnet is accepted in either spelling.
#
#   A filter listing several addresses on a side does not match a single expected one:
#   a wider rule is not the expected rule.
# ---------------------------------------------------------------------------

function Test-FirewallAddressFilterScope {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        # The rule's address filter, as Get-NetFirewallAddressFilter returns it.
        [Parameter(Mandatory)]
        [object] $AddressFilter,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $RemoteAddress,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $LocalAddress
    )

    $acceptedRemoteAddresses = @(
        $RemoteAddress
        ConvertTo-Ipv4MaskNotation -Subnet $RemoteAddress
    )

    $actualRemoteAddress = @($AddressFilter.RemoteAddress) -join ','
    $actualLocalAddress = @($AddressFilter.LocalAddress) -join ','

    ($actualRemoteAddress -in $acceptedRemoteAddresses) `
        -and ($actualLocalAddress -eq $LocalAddress)
}
