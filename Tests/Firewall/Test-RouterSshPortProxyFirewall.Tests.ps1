BeforeAll {

    # WSL detection has its own suite; stubbed here so each test decides it.
    #
    # Get-NetFirewallRule is stubbed so the source runs on a host without the cmdlet
    # and never reads real firewall state.
    #
    function Test-WslAdapterPresence { }

    function Get-NetFirewallRule { param(
        [string] $DisplayName,
        $ErrorAction) }

    # The rule name is a pure format; it runs for real.
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Get-RouterSshPortProxyFirewallRuleName.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Firewall\Test-RouterSshPortProxyFirewall.ps1"
}

Describe 'Test-RouterSshPortProxyFirewall' {

    # No WSL client, so nothing needs the rule.
    #
    # Failing here would send an operator to repair a rule that has no reader.
    #
    It 'passes without reading the firewall when WSL is not installed' {

        # ARRANGE
        Mock Test-WslAdapterPresence { $false }
        Mock Get-NetFirewallRule { }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        $actualResult.Ok | Should -BeTrue

        Should -Invoke Get-NetFirewallRule `
            -Times 0 `
            -Exactly
    }

    It 'passes when the rule is present and enabled' {

        # ARRANGE
        $expectedReason =
            "Inbound firewall rule 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)' " +
            "is present and enabled."

        Mock Test-WslAdapterPresence {
            $true }

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            Enabled = 'True' } }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        $actualResult.Ok | Should -BeTrue
        $actualResult.Reason | Should -Be $expectedReason
    }

    # The failure this exists for: the portproxy still answers on the host,
    # so only the rule's absence explains why WSL cannot connect.
    It 'fails with the re-lay advice when the rule is missing' {

        # ARRANGE
        Mock Test-WslAdapterPresence { $true }
        Mock Get-NetFirewallRule { }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        $actualResult.Ok |
            Should -BeFalse

        $actualResult.Reason |
            Should -BeLike "No inbound firewall rule 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)'*"

        $actualResult.Reason |
            Should -BeLike '*Set-RouterSshRelay -ConnectAddress <router-ip>*'
    }

    It 'fails when the rule exists but is disabled' {

        # ARRANGE
        Mock Test-WslAdapterPresence {
            $true }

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
        Mock Test-WslAdapterPresence {
            $true }

        Mock Get-NetFirewallRule {
            [PSCustomObject] @{
                Enabled = 'False' }
            [PSCustomObject] @{
                Enabled = 'True' } }

        # ACT
        $actualResult = Test-RouterSshPortProxyFirewall

        # ASSERT
        $actualResult.Ok | Should -BeTrue
    }

    It 'looks the rule up under the name for an operator-supplied port' {

        # ARRANGE
        $expectedRuleName = 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/8222)'

        Mock Test-WslAdapterPresence {
            $true }

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            Enabled = 'True' } }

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
    It 'returns the same shape when WSL presence is <WslPresent>' -ForEach @(
        @{ WslPresent = $true }
        @{ WslPresent = $false }
    ) {

        # ARRANGE
        $expectedFields = @('Ok', 'RuleName', 'Reason')

        Mock Test-WslAdapterPresence { $WslPresent }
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
