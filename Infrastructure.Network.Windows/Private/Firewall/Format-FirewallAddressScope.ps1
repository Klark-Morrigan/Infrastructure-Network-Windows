<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.

    Internal: not exported.
#>

# ---------------------------------------------------------------------------
# Format-FirewallAddressScope
#
#   Words a firewall rule's address scope for an operator:
#   "from <remote> to <local>".
#
#   The setter logs the scope it lays and the check quotes the scope it found beside the one it expected.
#   One wording keeps those lines comparable at a glance.
#
#   A rule can hold several addresses on either side;
#   they are joined with commas.
# ---------------------------------------------------------------------------

function Format-FirewallAddressScope {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $RemoteAddress,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $LocalAddress
    )

    "from $($RemoteAddress -join ',') to $($LocalAddress -join ',')"
}
