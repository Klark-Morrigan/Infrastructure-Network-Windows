BeforeAll {

    # Working out the expected scope, and judging a filter against it, each have their own suite;
    # stubbed here so each test decides them.
    #
    # The firewall cmdlets are stubbed so the source runs on a host without them
    # and never reads real firewall state.
    #
    function Get-RouterSshFirewallScope { param([string] $WslNatRange) }

    function Test-FirewallAddressFilterScope { param(
        $AddressFilter,
        [string] $RemoteAddress,
        [string] $LocalAddress) }

    function Get-NetFirewallRule { param(
        [string] $DisplayName,
        $ErrorAction) }

    function Get-NetFirewallAddressFilter { param(
        [Parameter(ValueFromPipeline)] $AssociatedNetFirewallRule,
        $ErrorAction) process { } }

    # The rule name and the scope wording are pure formats; they run for real.
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Format-FirewallAddressScope.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Get-RouterSshPortProxyFirewallRuleName.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Firewall\Test-RouterSshPortProxyFirewall.ps1"

    function New-WslScope {
        [PSCustomObject] @{
            RemoteAddress = '172.29.96.0/20'
            LocalAddress = '172.29.96.1' }
    }

    # Windows Firewall reads an IPv4 subnet back in mask form.
    function New-WslScopedAddressFilter {
        [PSCustomObject] @{
            RemoteAddress = '172.29.96.0/255.255.240.0'
            LocalAddress = '172.29.96.1' }
    }
}

Describe 'Test-RouterSshPortProxyFirewall' {

    # No WSL client, so nothing needs the rule.
    #
    # Failing here would send an operator to repair a rule that has no reader.
    #
    It 'passes without reading the firewall when there is nothing to scope a rule to' {

        # ARRANGE
        Mock Get-RouterSshFirewallScope { $null }
        Mock Get-NetFirewallRule { }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        $actualResult.Ok | Should -BeTrue

        Should -Invoke Get-NetFirewallRule `
            -Times 0 `
            -Exactly
    }

    It 'passes when the rule is present, enabled and scoped to the WSL network' {

        # ARRANGE
        $expectedReason =
            "Inbound firewall rule 'Router SSH relay: WSL to host portproxy (TCP/2222)' " +
            "is present, enabled and admits WSL from 172.29.96.0/20 to 172.29.96.1."

        Mock Get-RouterSshFirewallScope {
            New-WslScope }

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            Enabled = 'True' } }

        Mock Get-NetFirewallAddressFilter {
            New-WslScopedAddressFilter }

        Mock Test-FirewallAddressFilterScope {
            $true }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        $actualResult.Ok | Should -BeTrue
        $actualResult.Reason | Should -Be $expectedReason
    }

    # The filter is judged against the same scope the setter lays,
    # so a rule laid with a supplied range is not reported as stale.
    It 'judges the rule against the scope for an operator-supplied WslNatRange' {

        # ARRANGE
        Mock Get-RouterSshFirewallScope { [PSCustomObject] @{
            RemoteAddress = '172.29.112.0/20'
            LocalAddress = '172.29.96.1' } }

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            Enabled = 'True' } }

        Mock Get-NetFirewallAddressFilter {
            New-WslScopedAddressFilter }

        Mock Test-FirewallAddressFilterScope {
            $true }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall -WslNatRange '172.29.112.0/20'

        # ASSERT
        $actualResult.Ok | Should -BeTrue

        Should -Invoke Get-RouterSshFirewallScope `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $WslNatRange -eq '172.29.112.0/20'
            }

        Should -Invoke Test-FirewallAddressFilterScope `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $RemoteAddress -eq '172.29.112.0/20' `
                    -and $LocalAddress -eq '172.29.96.1'
            }
    }

    # WSL moved to another network, or the rule predates WSL-scoped rules:
    # present and enabled, yet it admits nothing from WSL.
    It 'fails and names both scopes when the rule is scoped to another network' {

        # ARRANGE
        Mock Get-RouterSshFirewallScope {
            New-WslScope }

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            Enabled = 'True' } }

        Mock Get-NetFirewallAddressFilter { [PSCustomObject] @{
            RemoteAddress = '172.16.0.0/255.240.0.0'
            LocalAddress = 'Any' } }

        Mock Test-FirewallAddressFilterScope {
            $false }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        $actualResult.Ok | Should -BeFalse
        $actualResult.Reason | Should -BeLike '*admits from 172.16.0.0/255.240.0.0 to Any*'
        $actualResult.Reason | Should -BeLike '*now from 172.29.96.0/20 to 172.29.96.1*'
        $actualResult.Reason | Should -BeLike '*Set-RouterSshRelay -ConnectAddress <router-ip>*'
    }

    # A scope that cannot be read is not a scope that is right.
    It 'fails and quotes the error when the scope cannot be read' {

        # ARRANGE
        Mock Get-RouterSshFirewallScope {
            New-WslScope }

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            Enabled = 'True' } }

        Mock Get-NetFirewallAddressFilter {
            throw 'Access is denied.' }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        $actualResult.Ok | Should -BeFalse
        $actualResult.Reason | Should -BeLike '*Could not read the scope*Access is denied.*'
    }

    # The failure this exists for: the portproxy still answers on the host,
    # so only the rule's absence explains why WSL cannot connect.
    It 'fails with the re-lay advice when the rule is missing' {

        # ARRANGE
        Mock Get-RouterSshFirewallScope { New-WslScope }
        Mock Get-NetFirewallRule { }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        $actualResult.Ok |
            Should -BeFalse

        $actualResult.Reason |
            Should -BeLike "No inbound firewall rule 'Router SSH relay: WSL to host portproxy (TCP/2222)'*"

        $actualResult.Reason |
            Should -BeLike '*Set-RouterSshRelay -ConnectAddress <router-ip>*'
    }

    It 'fails when the rule exists but is disabled' {

        # ARRANGE
        Mock Get-RouterSshFirewallScope {
            New-WslScope }

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            Enabled = 'False' } }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        $actualResult.Ok | Should -BeFalse
        $actualResult.Reason | Should -BeLike '*exists but is disabled*'
    }

    # Duplicate display names are legal in Windows Firewall;
    # one enabled copy is enough to let WSL in.
    It 'passes when any one of several same-named rules is enabled' {

        # ARRANGE
        Mock Get-RouterSshFirewallScope {
            New-WslScope }

        Mock Get-NetFirewallRule {
            [PSCustomObject] @{
                Enabled = 'False' }
            [PSCustomObject] @{
                Enabled = 'True' } }

        Mock Get-NetFirewallAddressFilter {
            New-WslScopedAddressFilter }

        Mock Test-FirewallAddressFilterScope {
            $true }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        $actualResult.Ok | Should -BeTrue
    }

    It 'looks the rule up under the name for an operator-supplied port' {

        # ARRANGE
        $expectedRuleName = 'Router SSH relay: WSL to host portproxy (TCP/8222)'

        Mock Get-RouterSshFirewallScope {
            New-WslScope }

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            Enabled = 'True' } }

        Mock Get-NetFirewallAddressFilter {
            New-WslScopedAddressFilter }

        Mock Test-FirewallAddressFilterScope {
            $true }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall -ListenPort 8222

        # ASSERT
        $actualResult.RuleName | Should -Be $expectedRuleName

        Should -Invoke Get-NetFirewallRule `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $DisplayName -eq $expectedRuleName
            }
    }

    # Callers gate on .Ok and display .Reason,
    # so every exit path carries the same fields.
    It 'returns the same shape when a scope is known: <ScopeKnown>' -ForEach @(
        @{ ScopeKnown = $true }
        @{ ScopeKnown = $false }
    ) {

        # ARRANGE
        $expectedFields = @('Ok', 'RuleName', 'Reason')

        Mock Get-RouterSshFirewallScope { if ($ScopeKnown) { New-WslScope } }
        Mock Get-NetFirewallRule { }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        @($actualResult.
            PSObject.
            Properties.
            Name) |
            Should -Be $expectedFields
    }
}
