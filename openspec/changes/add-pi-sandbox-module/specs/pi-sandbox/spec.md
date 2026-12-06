# Spec Delta

## Purpose

Provides the pi coding agent with a declaratively-provisioned, kernel-enforced sandbox: the system binaries the enforcement layer needs are always on `PATH`, the sandbox extension and its security policy are owned by home-manager, and delegated sub-agents can run inside the same boundary.

## ADDED Requirements

### Requirement: Sandbox enforcement binaries on PATH

Enabling the pi sandbox SHALL place `bubblewrap`, `socat`, `ripgrep`, and a `node` interpreter ≥ 22.19 on the user's `PATH` via home-manager packages, so the sandbox broker and per-command wrappers can spawn on any enabled machine.

#### Scenario: Enabled machine has all enforcement binaries
- **WHEN** `sm.pi.sandbox.enable = true` is evaluated on a machine and the user opens a fresh shell
- **THEN** `bwrap --version`, `socat -V`, `rg --version`, and `node --version` (≥ 22.19) all resolve from the profile without manual installation

#### Scenario: Disabling the module removes nothing else
- **WHEN** `sm.pi.sandbox.enable = false` (or the whole `sm.pi` module is disabled)
- **THEN** no sandbox-specific binaries are force-added by the module, and previously installed system packages are unaffected

### Requirement: Declarative sandbox policy config

Enabling the sandbox SHALL generate the extension's global policy file (`~/.pi/agent/extensions/pi-sandbox/config.json`) from module options, containing at minimum: the network domain allowlist, SSH egress denial, strict-allowlist behaviour, and secrets write-protection defaults, in the schema the extension validates (unknown or malformed values SHALL fail the build rather than weaken the policy silently).

#### Scenario: Claude-equivalent network allowlist is applied
- **WHEN** the sandbox is enabled with the default policy
- **THEN** the generated config allow-lists `pypi.org`, `files.pythonhosted.org`, `api.github.com`, `github.com`, `codeload.github.com`, `objects.githubusercontent.com`, `raw.githubusercontent.com`, denies `*:22`, and denies all other proxied destinations absent an explicit per-connection approval

#### Scenario: Policy survives rebuild
- **WHEN** `home-manager` switch runs on an enabled machine after the policy file was deleted or drifted
- **THEN** the file is restored to the generated content at activation

#### Scenario: Hand-editing escape hatch
- **WHEN** the user sets the module's "manage config" option to false
- **THEN** home-manager stops writing the policy file and any existing file is left for manual `/sandbox`-style or hand editing

### Requirement: Fail-closed sandbox behaviour

The sandbox SHALL fail closed: a tool call that cannot be executed inside the sandbox MUST NOT fall back to unsandboxed execution, matching the security posture of the user's Claude Code configuration (`failIfUnavailable`, no unsandboxed escape hatch).

#### Scenario: Enforcement unavailable blocks execution
- **WHEN** a sandboxed pi session starts on a host where `bubblewrap` or unprivileged user namespaces are unavailable
- **THEN** sandboxed tool calls fail with an explicit error instead of running outside the sandbox

### Requirement: Sandboxed sub-agent support

When the sandbox and the subagents extension are both enabled, the sandbox SHALL protect native-background sub-agent tool calls, restricted to an explicitly configured agent whitelist.

#### Scenario: Sub-agent inherits the sandbox boundary
- **WHEN** a sub-agent named in the whitelist is launched while the sandbox and sub-agent support are both enabled
- **THEN** the child process's bash execution runs under the same network/filesystem policy, and its capability set is limited to the read-only tool ceiling

#### Scenario: Unlisted agent names are rejected
- **WHEN** a launch requests an agent name not present in the configured whitelist
- **THEN** the launch is rejected rather than run unprotected
