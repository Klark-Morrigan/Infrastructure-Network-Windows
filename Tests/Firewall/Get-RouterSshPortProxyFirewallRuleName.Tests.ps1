BeforeAll {

    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Firewall\Get-RouterSshPortProxyFirewallRuleName.ps1"
}

Describe 'Get-RouterSshPortProxyFirewallRuleName' {

    # Pinned because the name is the rule's identity on hosts that already carry it:
    # a renamed rule would leave the old one unfindable by the remover and invisible to the check.
    It 'names the rule for the listen port' {

        # ARRANGE
        $expectedName = 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/2222)'

        # ACT
        $actualName = Get-RouterSshPortProxyFirewallRuleName -ListenPort 2222

        # ASSERT
        $actualName | Should -Be $expectedName
    }

    It 'carries an operator-supplied port in the name' {

        # ARRANGE
        $expectedName = 'Vm-Provisioner: WSL -> router SSH portproxy (TCP/8222)'

        # ACT
        $actualName = Get-RouterSshPortProxyFirewallRuleName -ListenPort 8222

        # ASSERT
        $actualName | Should -Be $expectedName
    }
}
