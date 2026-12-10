BeforeAll {

    . (Join-Path `
        $PSScriptRoot `
        '..\..\Infrastructure.Network.Windows\Private\Firewall\Get-RouterSshPortProxyFirewallLegacyRuleName.ps1')
}

Describe 'Get-RouterSshPortProxyFirewallLegacyRuleName' {

    # Pinned because it is the name already on hosts provisioned by earlier versions:
    # a wrong character here and their rule is never found, so it keeps admitting traffic.
    It 'returns the name rules carried up to module 1.6.0' {

        # ARRANGE
        $expectedName = 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)'

        # ACT
        $actualName = Get-RouterSshPortProxyFirewallLegacyRuleName -ListenPort 2222

        # ASSERT
        $actualName | Should -Be $expectedName
    }

    It 'carries an operator-supplied port in the name' {

        # ARRANGE
        $expectedName = 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/8222)'

        # ACT
        $actualName = Get-RouterSshPortProxyFirewallLegacyRuleName -ListenPort 8222

        # ASSERT
        $actualName | Should -Be $expectedName
    }
}
