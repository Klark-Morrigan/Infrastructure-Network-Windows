BeforeAll {

    # The firewall check reads host firewall state, which differs per machine and has its own suite,
    # so it is stubbed and mocked per scenario.
    function Test-RouterSshPortProxyFirewall { param([int] $ListenPort, [string] $WslNatRange) }

    # The connect and the banner read run for real: they are the wire behaviour under test.
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Relay\Connect-TcpClient.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Private\Relay\Read-SshBanner.ps1"
    . "$PSScriptRoot\..\..\Infrastructure.Network.Windows\Public\Relay\Test-RouterSshRelay.ps1"

    # Hence the Integration name:
    # these suites need no Docker and run in the normal suite,
    # but they are not unit tests and their cost is real socket time, not CPU.
    . "$PSScriptRoot\TcpTestPeers.ps1"

    # Probes a listener that accepts one connection and writes $Payload
    # (or closes immediately when $Payload is empty),
    # and returns the probe result alongside the port it ran against.
    #
    # Setup, probe and teardown are one call because the listener is single-shot:
    # it serves exactly one probe,
    # so every caller repeated the same create / try / finally around a single Test-RouterSshRelay.
    #
    function Invoke-ProbeAgainstResponder {
        param([string] $Payload, [string] $WslNatRange)

        $responder = Start-OneShotResponder -Payload $Payload

        try {

            return [PSCustomObject] @{
                Port = $responder.Port
                Result = Test-RouterSshRelay `
                    -ListenPort $responder.Port `
                    -TimeoutSeconds 5 `
                    -WslNatRange $WslNatRange
            }
        }
        finally {

            Stop-OneShotResponder -Responder $responder
        }
    }
}

Describe 'Test-RouterSshRelay' {

    BeforeAll {

        Mock Test-RouterSshPortProxyFirewall { [PSCustomObject] @{
            Ok = $true
            RuleName = 'rule'
            Reason = 'Firewall rule present.' } }

        # Every scenario is probed ONCE here and the tests below only assert on the result.
        #
        # Each probe costs real socket time (a refusal or an unread banner is seconds, not microseconds),
        # so probing per assertion made the suite spend most of its runtime repeating identical waits.
        #
        $script:healthy = Invoke-ProbeAgainstResponder -Payload "SSH-2.0-OpenSSH_9.6p1 Ubuntu`r`n"
        $script:nonSsh = Invoke-ProbeAgainstResponder -Payload "HTTP/1.1 200 OK`r`n"
        $script:closed = Invoke-ProbeAgainstResponder -Payload ''

        # Probed at the DEFAULT budget because that is what every real caller uses,
        # and because a refusal that lands inside the budget faults the connect task -
        # a different code path from the budget expiring.
        #
        # A short budget can expire at the same instant the refusal arrives
        # and mask the fault path entirely.
        #
        $script:refused = Test-RouterSshRelay `
            -ListenPort (Get-UnusedPort)

        # Kept open for the whole Describe:
        # unlike the responder it serves any number of probes,
        # and the timeout test below needs a second one.
        $script:silentListener = New-SilentListener

        $script:noBanner = Test-RouterSshRelay `
            -ListenPort $script:silentListener.LocalEndpoint.Port `
            -TimeoutSeconds 1
    }

    AfterAll {
        $script:silentListener.Stop()
    }

    Context 'healthy relay' {

        It 'reports Ok with the banner when an SSH server answers' {

            # ARRANGE
            $expectedStage = 'Firewall'

            # ACT
            $actualResult = $script:healthy.Result

            # ASSERT
            $actualResult.Ok | Should -BeTrue
            $actualResult.Stage | Should -Be $expectedStage
            $actualResult.Banner | Should -BeLike 'SSH-2.0-OpenSSH*'
            $actualResult.Reason | Should -BeLike '*healthy*'
        }

        # The firewall verdict rides along on success,
        # so an operator sees both halves of the relay were checked.
        It 'carries the firewall verdict in the reason' {

            # ARRANGE
            $expectedFragment = '*Firewall rule present.*'

            # ACT
            $actualResult = $script:healthy.Result

            # ASSERT
            $actualResult.Reason | Should -BeLike $expectedFragment
        }

        It 'echoes the probed endpoint back in the result' {

            # ARRANGE
            $expectedAddress = '127.0.0.1'
            $expectedPort = $script:healthy.Port

            # ACT
            $actualResult = $script:healthy.Result

            # ASSERT
            $actualResult.ListenAddress | Should -Be $expectedAddress
            $actualResult.ListenPort | Should -Be $expectedPort
        }
    }

    Context 'nothing listening (portproxy absent)' {

        It 'reports Stage Connect and points at re-laying the relay' {

            # ARRANGE
            $expectedStage = 'Connect'

            # ACT
            $actualResult = $script:refused

            # ASSERT
            $actualResult.Ok | Should -BeFalse
            $actualResult.Stage | Should -Be $expectedStage
            $actualResult.Reason | Should -BeLike '*No SSH relay listening*'
            $actualResult.Reason | Should -BeLike '*Set-RouterSshRelay*'
        }

        It 'leaves the banner empty when it never connected' {

            # ARRANGE

            # ACT
            $actualResult = $script:refused

            # ASSERT
            $actualResult.Banner | Should -BeNullOrEmpty
        }

        # The socket error is the operator's evidence for WHICH failure this was;
        # reporting only the advice would make a refusal and a silently black-holed port read identically.
        It 'quotes the underlying socket error when the connect faults' {

            # ARRANGE

            # ACT
            $actualResult = $script:refused

            # ASSERT
            $actualResult.Reason | Should -BeLike '*The connect failed:*'
            $actualResult.Reason | Should -BeLike '*refused*'
        }
    }

    Context 'listening but not forwarding (the stale-generation signature)' {

        # The case that motivated the whole function:
        # the portproxy accepts on the host and the onward hop to the router never delivers.
        #
        # A netsh read cannot see this - the entry looks perfect.
        #
        It 'reports Stage Banner when the connect succeeds but no banner arrives' {

            # ARRANGE
            $expectedStage = 'Banner'

            # ACT
            $actualResult = $script:noBanner

            # ASSERT
            $actualResult.Ok | Should -BeFalse
            $actualResult.Stage | Should -Be $expectedStage
        }

        # The two causes are indistinguishable on the wire,
        # so the message must name both rather than assert one -
        # an operator chasing the wrong one wastes the time this probe was meant to save.
        It 'names both stale forwarding and a down router as causes' {

            # ARRANGE

            # ACT
            $actualResult = $script:noBanner

            # ASSERT
            $actualResult.Reason | Should -BeLike '*no SSH banner*'
            $actualResult.Reason | Should -BeLike '*stale*'
            $actualResult.Reason | Should -BeLike '*router VM is down*'
        }

        # Generous upper bound -
        # the point is that it returns at all rather than blocking on the OS default socket timeout.
        It 'honours the timeout budget rather than hanging' {

            # ARRANGE
            $expectedMaximumSeconds = 15

            # ACT
            $actualElapsed = Measure-Command { Test-RouterSshRelay `
                -ListenPort $script:silentListener.LocalEndpoint.Port `
                -TimeoutSeconds 1 |
                Out-Null }

            # ASSERT
            $actualElapsed.TotalSeconds | Should -BeLessThan $expectedMaximumSeconds
        }
    }

    Context 'forwarding but the firewall rule is missing' {

        BeforeAll {

            Mock Test-RouterSshPortProxyFirewall { [PSCustomObject] @{
                Ok = $false
                RuleName = 'rule'
                Reason = 'No inbound firewall rule.' } }

            $script:firewallMissing = Invoke-ProbeAgainstResponder -Payload "SSH-2.0-OpenSSH_9.6p1 Ubuntu`r`n"
        }

        # The loopback probe passes here while every WSL client is dropped,
        # which is why the rule is read at all.
        It 'reports Stage Firewall rather than a healthy relay' {

            # ARRANGE
            $expectedStage = 'Firewall'

            # ACT
            $actualResult = $script:firewallMissing.Result

            # ASSERT
            $actualResult.Ok | Should -BeFalse
            $actualResult.Stage | Should -Be $expectedStage
        }

        It 'says the relay forwards and quotes the firewall reason' {

            # ARRANGE

            # ACT
            $actualResult = $script:firewallMissing.Result

            # ASSERT
            $actualResult.Reason | Should -BeLike '*forwards*but WSL cannot reach it*'
            $actualResult.Reason | Should -BeLike '*No inbound firewall rule.*'
        }

        It 'checks the rule for the probed listen port' {

            # ARRANGE
            $expectedPort = $script:firewallMissing.Port

            # ACT
            $actualResult = $script:firewallMissing.Result

            # ASSERT
            $actualResult.ListenPort | Should -Be $expectedPort

            Should -Invoke Test-RouterSshPortProxyFirewall `
                -Scope Context `
                -ParameterFilter {
                    $ListenPort -eq $expectedPort
                }
        }
    }

    Context 'rule laid with a supplied source range' {

        BeforeAll {

            Mock Test-RouterSshPortProxyFirewall { [PSCustomObject] @{
                Ok = $true
                RuleName = 'rule'
                Reason = 'Firewall rule present.' } }

            $script:suppliedRange = '10.20.30.0/24'

            $script:rangeSupplied = Invoke-ProbeAgainstResponder `
                -Payload "SSH-2.0-OpenSSH_9.6p1 Ubuntu`r`n" `
                -WslNatRange $script:suppliedRange

            $script:rangeOmitted = Invoke-ProbeAgainstResponder -Payload "SSH-2.0-OpenSSH_9.6p1 Ubuntu`r`n"
        }

        # Judged against the default subnet instead, such a rule fails the scope check on a working relay.
        It 'checks the rule against the supplied range' {

            # ARRANGE
            $expectedPort = $script:rangeSupplied.Port
            $expectedRange = $script:suppliedRange

            # ACT
            $actualResult = $script:rangeSupplied.Result

            # ASSERT
            $actualResult.Ok | Should -BeTrue

            Should -Invoke Test-RouterSshPortProxyFirewall `
                -Scope Context `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $ListenPort -eq $expectedPort -and $WslNatRange -eq $expectedRange
                }
        }

        # An empty range is what makes the check fall back to WSL's saved subnet.
        It 'leaves the range empty when none is given' {

            # ARRANGE
            $expectedPort = $script:rangeOmitted.Port

            # ACT
            $actualResult = $script:rangeOmitted.Result

            # ASSERT
            $actualResult.Ok | Should -BeTrue

            Should -Invoke Test-RouterSshPortProxyFirewall `
                -Scope Context `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $ListenPort -eq $expectedPort -and -not $WslNatRange
                }
        }
    }

    Context 'wrong service on the port' {

        It 'rejects a non-SSH banner and quotes what answered' {

            # ARRANGE

            # ACT
            $actualResult = $script:nonSsh.Result

            # ASSERT
            $actualResult.Ok | Should -BeFalse
            $actualResult.Reason | Should -BeLike '*not an SSH server*'
            $actualResult.Reason | Should -BeLike '*HTTP/1.1 200 OK*'
        }
    }

    Context 'connection closed without a banner' {

        It 'reports the close rather than treating it as healthy' {

            # ARRANGE

            # ACT
            $actualResult = $script:closed.Result

            # ASSERT
            $actualResult.Ok | Should -BeFalse
            $actualResult.Reason | Should -BeLike '*without*banner*'
        }
    }

    Context 'result contract' {

        # Callers gate on .Ok and display .Reason,
        # so every exit path must populate the same fields -
        # a caller should never have to test for a property's existence.
        It 'returns the same shape on success and failure' {

            # ARRANGE
            $expectedFields = @(
                'Ok',
                'ListenAddress',
                'ListenPort',
                'Stage',
                'Banner',
                'Reason')

            # ACT
            $actualFieldSets = @($script:healthy.Result, $script:refused, $script:noBanner) |
                ForEach-Object { , @($_.
                    PSObject.
                    Properties.
                    Name) }

            # ASSERT
            foreach ($actualFields in $actualFieldSets) {
                $actualFields | Should -Be $expectedFields
            }
        }

        It 'never throws on an unreachable endpoint' {

            # ARRANGE
            $unusedPort = Get-UnusedPort

            # ACT
            $actualProbe = { Test-RouterSshRelay `
                -ListenPort $unusedPort `
                -TimeoutSeconds 1 }

            # ASSERT
            $actualProbe | Should -Not -Throw
        }
    }
}
