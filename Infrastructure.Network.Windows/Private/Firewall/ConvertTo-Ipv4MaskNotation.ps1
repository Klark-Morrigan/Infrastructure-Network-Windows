<#
.NOTES
    Do not run this file directly;
    it is dot-sourced by the module psm1.

    Internal: not exported.
#>

# ---------------------------------------------------------------------------
# ConvertTo-Ipv4MaskNotation
#
#   Rewrites an IPv4 subnet from prefix form (172.29.96.0/20)
#   to the mask form Windows Firewall reads back (172.29.96.0/255.255.240.0).
#
#   A rule created with the prefix form is stored and returned in mask form,
#   so comparing a rule's scope with the expected subnet needs this to agree.
#
#   Anything without a /<prefix> suffix, such as a single address, is returned unchanged.
# ---------------------------------------------------------------------------

function ConvertTo-Ipv4MaskNotation {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Subnet
    )

    if ($Subnet -notmatch '^(?<address>\d{1,3}(\.\d{1,3}){3})/(?<prefix>\d{1,2})$') {
        return $Subnet
    }

    $prefixLength = [int] $Matches['prefix']
    if ($prefixLength -gt 32) {
        return $Subnet
    }

    # The top $prefixLength bits set, as an unsigned 32-bit mask.
    $mask = if ($prefixLength -eq 0) {
        [uint32] 0
    }
    else {
        [uint32] ([uint32]::MaxValue -shl (32 - $prefixLength))
    }

    $maskOctets = @(
        ($mask -shr 24) -band 0xFF
        ($mask -shr 16) -band 0xFF
        ($mask -shr 8) -band 0xFF
        $mask -band 0xFF
    )

    "$($Matches['address'])/$($maskOctets -join '.')"
}
