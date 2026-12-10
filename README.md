# Infrastructure.Network.Windows

Windows host network utilities for infrastructure repos.

Everything here is Windows-only — the underlying primitives (`netsh`,
`HNetCfg`, `Get-NetFirewallRule`, `Get-NetConnectionProfile`,
`Resolve-DnsName`) do not exist on other platforms.

## Contents

- [Functions](#functions)
  - [Adapter](#adapter)
  - [ICS](#ics)
  - [Portproxy](#portproxy)
  - [Firewall](#firewall)
  - [Relay](#relay)
  - [Profile](#profile)
  - [Probes](#probes)
- [Repository layout](#repository-layout)
- [Installation](#installation)
- [Local tests](#local-tests)
- [CI and linting](#ci-and-linting)
- [Release](#release)

## Functions

### Adapter

| Function | What it does |
|---|---|
| `Get-WirelessNetAdapter` | Single source of truth for "which physical adapters are Wi-Fi". Matches `Get-NetAdapter -Physical` on the driver `InterfaceDescription` (`Wi-Fi` / `Wireless`), not the host-varying connection name. Returns the matching adapter objects so callers can compare MACs, resolve a connection name to feed `Reset-IcsSharing`'s WAN parameter, or check link state. Empty result (not an error) when no wireless NIC is present. |

### ICS

| Function | What it does |
|---|---|
| `Get-IcsDnsFailureDiagnostics` | On a dead ICS DNS proxy, probes `SharedAccess` service status + host upstream DNS and returns the single applicable fix (start service / fix host network / restart + reboot) as a string, followed by the commands that carry it out, one per line, ending with the re-probe. Pass `-WanAdapterName` / `-LanAdapterName` to get a ready-to-paste `Reset-IcsSharing` line instead of placeholders. Folded into both of `Test-IcsDnsProxyReachable`'s FAIL `Detail`s. |
| `Reset-IcsSharing` | Programmatic equivalent of toggling the WiFi adapter's Sharing tab off + on, via `HNetCfg.HNetShare` COM. Use when ICS's DNS proxy enters its known broken state (answers UDP/53 queries with TCP RSTs) where a `Restart-Service SharedAccess` does not recover. |
| `Test-HostDnsReachable` | Upstream-side counterpart to `Test-IcsDnsReachable`: resolves via the host's OWN configured resolver (no `-Server`). Used to tell a wedged ICS proxy (host DNS works, proxy does not) from a dead host upstream (neither works). |
| `Test-IcsDnsProxyReachable` | Layered probe + one-shot auto-repair: tests ICS DNS proxy reachability; on FAIL invokes `Reset-IcsSharing` once and re-probes. If still dead - or if repair was skipped (`-NoAutoRepair`, or no `-WanAdapterName`) - enriches the finding `Detail` via `Get-IcsDnsFailureDiagnostics`, so both FAIL paths carry the same verdict and commands. Returns a finding object `{Status; Label; Detail}` for callers to route into their own preflight surface. |
| `Test-IcsDnsReachable` | Asks whether a specified `-Server` answers. Returns `$true` if that resolver answered cleanly, `$false` for any error (timeout, RST, NXDOMAIN). |

Both probes are wrappers over the private `Test-DnsProbeName`, which owns the resolve and the any-error-is-`$false` contract;
the probe host comes from the private `Get-DnsProbeName`, so an operator-facing message can only print the name the probe actually used.
The wrappers stay because the name at a call site is what says which of the two questions is being asked.

### Portproxy

| Function | What it does |
|---|---|
| `Get-NetshPortProxyRules` | Pure parser over `netsh interface portproxy show v4tov4`. Returns `[PSCustomObject]@{ ListenAddress; ListenPort; ConnectAddress; ConnectPort }` per rule. |
| `Remove-RouterSshPortProxy` | Teardown counterpart: removes every portproxy rule that forwards to a router's `<connect>:22`, whatever listen address each binds. Keyed on the connect target because netsh portproxy state survives VM and switch teardown, so rules would otherwise pile up per router IP. Idempotent; a failed delete is warned, not thrown. |
| `Set-RouterSshPortProxy` | Lays the `<listen>:<port> -> <connect>:22` portproxy rule. Always deletes and re-adds a rule already on the listen target, even an identical one: the rule text survives a router or switch rebuild while the forwarding behind it goes stale, and only a re-add rebinds it. Adds fresh when absent. Default listen `0.0.0.0:2222` so WSL2 NAT-mode guests can reach it on the host's WSL-side address. |

### Firewall

| Function | What it does |
|---|---|
| `Set-RouterSshPortProxyFirewall` | Windows Defender Firewall companion for `Set-RouterSshPortProxy`. Inbound TCP allow from WSL's NAT subnet to the host's gateway address on it (for example `172.29.96.0/20` to `172.29.96.1`), read from the network WSL saves in the registry; `-WslNatRange` overrides the subnet. The portproxy listens on every host address, so this scope is what keeps the router's password SSH off the host's LAN: a LAN client connects to the LAN address and never matches. A broad range such as `172.16.0.0/12` is not used because public networks hand out addresses from it. Not interface-pinned, since WSL regenerates its adapter's GUID. Refreshed (delete + re-add) each run, which also migrates older, broader rules. Skipped when WSL has never created its NAT network. |
| `Test-RouterSshPortProxyFirewall` | Checks the inbound allow is present, enabled and scoped to WSL's current NAT network; returns `{Ok, RuleName, Reason}`. A configuration read because a host-side probe connects over loopback, which skips Windows Firewall: a missing or stale rule leaves the relay answering on the host and dead from WSL. Proves the rule's configuration, not that WSL traffic passes it. Passes when WSL has never created its NAT network. Takes the same `-WslNatRange` as the setter, for a rule laid with one. |
| `Remove-RouterSshPortProxyFirewall` | Teardown counterpart: removes the rule if it exists, whatever WSL's state, along with any rule left under the name earlier versions used. |

Four private functions keep the setter, the remover and the check in agreement:

- `Get-RouterSshFirewallScope` works out the scope once (a supplied range, else WSL's saved network),
  so the check compares the rule against exactly what the setter lays.
  Pass the same `-WslNatRange` to both when a rule was laid with one;
  `Set-RouterSshRelay` and `Test-RouterSshRelay` take it too and pass it on.
- `Get-RouterSshPortProxyFirewallRuleName` is the rule's name,
  and `Get-RouterSshPortProxyFirewallLegacyRuleName` the one rules carried up to 1.6.0.
- `Clear-RouterSshPortProxyFirewallRules` removes the rule under either name.
  The setter clears before it lays, so a host provisioned by an earlier version heals on the next re-lay.
- `Get-WslNatNetwork` reads what WSL saves under `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss`.
  That holds while the WSL VM is stopped, where its vEthernet adapter does not exist,
  so whether the rule is laid or passes does not depend on whether the VM happens to be running.

### Relay

| Function | What it does |
|---|---|
| `Remove-RouterSshRelay` | Teardown counterpart: removes the portproxy (keyed on the router connect IP), then its firewall companion (keyed on the listen port) once no portproxy listens on that port. The rule serves every relay on its port, so tearing down one router must not cut off another. Both inner removers are idempotent and best-effort. |
| `Set-RouterSshRelay` | Composes `Set-RouterSshPortProxy` + `Set-RouterSshPortProxyFirewall` as one inseparable pair, so a caller cannot lay the portproxy and forget the firewall (the silent "banner exchange timeout" footgun). `-FirewallOnly` lays just the firewall half for the pre-VM phase, where the inbound allow is pre-laid before the router IP is known. `-WslNatRange` is passed on to the firewall setter in both sets. |
| `Test-RouterSshRelay` | Actively probes the relay and returns `{Ok, Stage, Banner, Reason}`. An active probe rather than a `netsh` read because the failure it catches is invisible to configuration inspection: an ICS toggle regenerates the Internal vSwitch and strands iphlpsvc on the old network generation, so the portproxy entry still reads back perfectly while its onward hop is dead. `Stage` separates *nothing listening* (`Connect`) from *listening but not forwarding* (`Banner`) from *forwarding but the firewall rule is missing, disabled or scoped to another network* (`Firewall`, via `Test-RouterSshPortProxyFirewall`). Probes the listener, not the router's IP - connecting straight to the router bypasses the relay and would report healthy while every WSL-side consumer is broken. Takes the same `-WslNatRange` as `Set-RouterSshRelay`, for a relay laid with one. **Prefer the bash sibling where it applies** - see the note below. |

> **`Test-RouterSshRelay` is the host-side half of a pair.** Common-Ansible
> ships [`ops/virtual-machines/_assert-router-reachable.sh`](https://github.com/Klark-Morrigan/Common-Ansible/blob/master/ops/virtual-machines/_assert-router-reachable.sh),
> which probes the same hop with the same `nc` + `ssh` the Ansible
> ProxyCommand uses. Running WSL-side, it *also* traverses the Windows
> Firewall that a host-side loopback probe cannot,
> where the cmdlet only reads the rule's configuration.
> So it is the stronger
> check, and it already gates every Ansible flow through
> `_run-playbook.sh` → `resolve_router`. Code already executing in bash
> under WSL should use that one.
>
> This cmdlet serves the host-side callers that run no playbook and
> therefore cannot reach it: an operator at a PowerShell prompt, a
> fleet-readiness script, a staging pre-check. The two sit on opposite
> sides of the WSL boundary, so neither is worth expressing in terms of
> the other.
>
> The reference is documentation only. This module does not consume
> Common-Ansible and should not start — nothing here imports or shells out
> to it.

### Profile

| Function | What it does |
|---|---|
| `Test-HostNetworkProfileSetting` | Reads `Get-NetConnectionProfile` for a given `-InterfaceAlias`; reports PASS when category is Private/Domain. On Public, either auto-repairs to Private (default) or reports FAIL when `-NoAutoRepair` is set. Returns a finding object `{Status; Label; Detail}`. |

### Probes

| Function | What it does |
|---|---|
| `Test-WslRouterReachability` | Runs ICMP / TCP / SSH-banner probes from inside the named WSL distro and writes a structured transcript to a log path. Returns `{IcmpOk; TcpOk; SshBannerOk; LogPath}`. **Depends on `Infrastructure.Wsl`** for `Invoke-WslShell` (the WSL execution boundary). |

## Repository layout

```
Infrastructure.Network.Windows/
  Infrastructure.Network.Windows.psd1
  Infrastructure.Network.Windows.psm1
  Private/                      # Shared internals: dot-sourced, never exported
    Dns/
      Get-DnsProbeName.ps1
      Test-DnsProbeName.ps1
    Firewall/
      Clear-RouterSshPortProxyFirewallRules.ps1
      ConvertTo-Ipv4MaskNotation.ps1
      Format-FirewallAddressScope.ps1
      Get-RouterSshFirewallScope.ps1
      Get-RouterSshPortProxyFirewallLegacyRuleName.ps1
      Get-RouterSshPortProxyFirewallRuleName.ps1
      Test-FirewallAddressFilterScope.ps1
    Relay/
      Connect-TcpClient.ps1
      Read-SshBanner.ps1
    Wsl/
      Get-WslNatNetwork.ps1
  Public/
    Adapter/
      Get-WirelessNetAdapter.ps1
    Ics/
      Get-IcsDnsFailureDiagnostics.ps1
      Reset-IcsSharing.ps1
      Test-HostDnsReachable.ps1
      Test-IcsDnsProxyReachable.ps1
      Test-IcsDnsReachable.ps1
    Portproxy/
      Get-NetshPortProxyRules.ps1
      Remove-RouterSshPortProxy.ps1
      Set-RouterSshPortProxy.ps1
    Firewall/
      Remove-RouterSshPortProxyFirewall.ps1
      Set-RouterSshPortProxyFirewall.ps1
      Test-RouterSshPortProxyFirewall.ps1
    Relay/
      Remove-RouterSshRelay.ps1
      Set-RouterSshRelay.ps1
      Test-RouterSshRelay.ps1
    Profile/
      Test-HostNetworkProfileSetting.ps1
    Probes/
      Test-WslRouterReachability.ps1
Tests/
  Adapter/, Ics/, Portproxy/, Firewall/, Relay/, Profile/, Probes/   # mirror of Public/
  Dns/, Firewall/, Relay/, Wsl/                                      # mirror of Private/
  Relay/TcpTestPeers.ps1                                             # loopback peers shared by the Relay suites
.github/workflows/
  ci-yaml.yml                 # Delegates to Common-Automation reusable ci-yaml.yml
  ci-bash.yml                 # Delegates to Common-Automation reusable ci-bash.yml
scripts/
  run-ci-yaml-and-bash.sh / .bat            # MAIN local runner: full lint suite + bats tests (shared engine)
  run-lint-yaml-and-bash.sh / .bat          # Lint half only (shellcheck, actionlint, action-validator, yamllint, ansible-lint)
  run-tests-bash.sh / .bat                  # Bats test half only
  fix-permissions.sh / .bat   # Re-stage +x on tracked *.sh via the shared engine
.gitattributes                # Pins *.sh to LF and *.bat to CRLF
```

## Installation

```powershell
Install-Module Infrastructure.Network.Windows
Import-Module Infrastructure.Network.Windows
```

`Infrastructure.Wsl >= 1.0.0` and `Common.PowerShell >= 9.0.0` are listed in `RequiredModules`,
so `Install-Module` installs them and `Import-Module` imports them.
The manifest is the source for those versions.

## Local tests

Requires the shared CI scaffolding from `Common-PowerShell`:

```powershell
git clone https://github.com/Klark-Morrigan/Common-PowerShell .ci-common
.\scripts\Run-Tests.ps1
```

## CI and linting

The PowerShell module is tested with Pester via `scripts\Run-Tests.ps1`. The
YAML and Bash surfaces (workflows, the `*.sh` runners) are linted by a
separate suite that delegates to **Common-Automation**, so every repo lints
against one shared engine with no per-repo config to drift.

| Workflow | Runs |
|---|---|
| `.github/workflows/ci-yaml.yml` | actionlint, action-validator, yamllint, ansible-lint |
| `.github/workflows/ci-bash.yml` | shellcheck, check-sh-executable, bats |

Each linter auto-skips when its surface is absent. To reproduce CI locally
(Git Bash + Docker), use the main runner. It runs the full lint suite AND the
bats tests - the local equivalent of this repo's `ci-yaml.yml` + `ci-bash.yml`:

```bash
# MAIN entry: full lint suite + bats tests (local ci-yaml.yml + ci-bash.yml).
scripts/run-ci-yaml-and-bash.sh              # or double-click scripts\run-ci-yaml-and-bash.bat
```

To run just one half:

```bash
# Lint half only (shellcheck, actionlint, action-validator, yamllint,
# ansible-lint). Distinct from the Pester runner Run-Tests.ps1; runs no
# PowerShell tests.
scripts/run-lint-yaml-and-bash.sh            # or double-click scripts\run-lint-yaml-and-bash.bat

# Bats test half only.
scripts/run-tests-bash.sh                    # or double-click scripts\run-tests-bash.bat

# Re-stage the +x bit on tracked *.sh files (Windows checkouts drop it,
# tripping the check-sh-executable gate).
scripts/fix-permissions.sh     # or scripts\fix-permissions.bat
```

All three runners are thin shims over Common-Automation's engine, pointed at
this repo via the `CONSUMER_REPO_PATH` env var, so a sibling
checkout at `..\Common-Automation` is required. `.gitattributes` pins `*.sh`
to LF and `*.bat` to CRLF - Linux CI runners reject CRLF shebangs.

## Release

Releases are CHANGELOG.md-driven. To ship a version: promote the
`[Unreleased]` section in [CHANGELOG.md](CHANGELOG.md) to the new version +
date, bump `ModuleVersion` in
`Infrastructure.Network.Windows/Infrastructure.Network.Windows.psd1` to
match, and merge to `master`. The manifest change triggers
[`release.yml`](.github/workflows/release.yml), which checks the version is
new, asserts it matches the top CHANGELOG.md section (so notes can never lag
the release), runs the Pester unit suite and the Docker integration job
gated behind it (which scans, finds no integration tests, and no-ops for
this module), then tags, publishes to PSGallery, and cuts a GitHub Release
from CHANGELOG.md via Common-PowerShell's `release-tail.yml`.
