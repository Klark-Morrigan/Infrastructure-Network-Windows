BeforeAll {

    # Stub the Windows Firewall cmdlets so the source can be dot-sourced and every call Mocked per test.
    #
    # Stubbing them as functions also lets the source run on Linux/Mac CI where the real cmdlets do not exist,
    # and shields a Windows dev box from a unit test mutating real firewall state.
    #
    function Get-NetFirewallRule { param(
        [string] $DisplayName,
        $ErrorAction) }

    function Remove-NetFirewallRule { param([string] $DisplayName) }

    # The rule names are pure formats; they run for real.
    . (Join-Path `
        $PSScriptRoot `
        '..\..\Infrastructure.Network.Windows\Private\Firewall\Get-RouterSshPortProxyFirewallLegacyRuleName.ps1')

    . (Join-Path `
        $PSScriptRoot `
        '..\..\Infrastructure.Network.Windows\Private\Firewall\Get-RouterSshPortProxyFirewallRuleName.ps1')

    . (Join-Path `
        $PSScriptRoot `
        '..\..\Infrastructure.Network.Windows\Private\Firewall\Clear-RouterSshPortProxyFirewallRules.ps1')
}

Describe 'Clear-RouterSshPortProxyFirewallRules' {

    It 'removes the rule under its current name and reports it' {

        # ARRANGE
        $expectedRemovedNames = @('Router SSH relay: WSL to host portproxy (TCP/2222)')

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            DisplayName = $DisplayName } } `
            -ParameterFilter { $DisplayName -like 'Router SSH relay:*' }

        Mock Get-NetFirewallRule { } `
            -ParameterFilter { $DisplayName -like 'Vm-Provisioner:*' }

        Mock Remove-NetFirewallRule { }

        # ACT
        $actualRemovedNames = Clear-RouterSshPortProxyFirewallRules -ListenPort 2222

        # ASSERT
        $actualRemovedNames | Should -Be $expectedRemovedNames

        Should -Invoke Remove-NetFirewallRule `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $DisplayName -eq 'Router SSH relay: WSL to host portproxy (TCP/2222)'
            }
    }

    # A host provisioned by an earlier version holds its rule under the old name;
    # left behind, it would keep admitting the older, broader scope.
    It 'removes a rule left under the legacy name' {

        # ARRANGE
        $expectedRemovedNames = @('Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)')

        Mock Get-NetFirewallRule { } `
            -ParameterFilter { $DisplayName -like 'Router SSH relay:*' }

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            DisplayName = $DisplayName } } `
            -ParameterFilter { $DisplayName -like 'Vm-Provisioner:*' }

        Mock Remove-NetFirewallRule { }

        # ACT
        $actualRemovedNames = Clear-RouterSshPortProxyFirewallRules -ListenPort 2222

        # ASSERT
        $actualRemovedNames | Should -Be $expectedRemovedNames
    }

    It 'removes both when both exist' {

        # ARRANGE
        $expectedRemovedNames = @(
            'Router SSH relay: WSL to host portproxy (TCP/2222)'
            'Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)'
        )

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            DisplayName = $DisplayName } }

        Mock Remove-NetFirewallRule { }

        # ACT
        $actualRemovedNames = Clear-RouterSshPortProxyFirewallRules -ListenPort 2222

        # ASSERT
        $actualRemovedNames | Should -Be $expectedRemovedNames
    }

    It 'removes nothing and reports an empty list when no rule exists (idempotent)' {

        # ARRANGE
        Mock Get-NetFirewallRule { }
        Mock Remove-NetFirewallRule { }

        # ACT
        $actualRemovedNames = Clear-RouterSshPortProxyFirewallRules -ListenPort 2222

        # ASSERT
        $actualRemovedNames.Count | Should -Be 0

        Should -Invoke Remove-NetFirewallRule `
            -Times 0 `
            -Exactly
    }

    It 'looks under the names for an operator-supplied port' {

        # ARRANGE
        $expectedRemovedNames = @(
            'Router SSH relay: WSL to host portproxy (TCP/8222)'
            'Vm-Provisioner: WSL -> router SSH portproxy (TCP/8222)'
        )

        Mock Get-NetFirewallRule { [PSCustomObject] @{
            DisplayName = $DisplayName } }

        Mock Remove-NetFirewallRule { }

        # ACT
        $actualRemovedNames = Clear-RouterSshPortProxyFirewallRules -ListenPort 8222

        # ASSERT
        $actualRemovedNames | Should -Be $expectedRemovedNames
    }
}
