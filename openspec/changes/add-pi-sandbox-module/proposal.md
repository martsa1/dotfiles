# Proposal

## Why

Sam's daily coding agent is pi (driven by t3code), but pi's configuration lives entirely in imperative state under `~/.pi/agent/` — provider/model defaults, extension installs, per-extension config — none of which survives a fresh machine or is reviewable in the dotfiles repo. At the same time, Sam depends on kernel-enforced sandboxing (as proven out in Claude Code) to stop an LLM exfiltrating secrets, and pi deliberately ships no sandbox. Research (session `01a24c4c` + popularity/maintenance audit) selected **`@erichll/pi-sandbox`** — the actively maintained extension wrapping the same `@anthropic-ai/sandbox-runtime` enforcement Claude Code uses (bubblewrap + seccomp on Linux) — which additionally needs system binaries pi cannot self-install (`bubblewrap`, `socat`, `ripgrep`, `node` ≥ 22.19). This change brings pi's overall configuration **and** its sandbox under home-manager, the same way `sm.zsh` brought zsh under it.

## What Changes

- New `sm.pi` home-manager module (`modules/home-manager/pi.nix`), registered in `homeModules` like the existing `sm.zsh` module, managing pi's overall configuration:
  - `sm.pi.provider` / `sm.pi.model` — enforced into `~/.pi/agent/settings.json` (`zai` / `glm-5.3` today), merged at activation so pi-owned keys (e.g. `lastChangelogVersion`) survive without churn.
  - Extension management with per-extension toggles and configs:
    - `sm.pi.extensions.subagents` — **default on**: `pi-subagents` (v ≥ 0.83; latest 0.90) for single-agent delegation and scripted multi-agent workflows.
    - `sm.pi.extensions.mcpAdapter` — **default off**: `pi-mcp-adapter` (MCP servers in pi; relevant for t3code-driven MCP-heavy workflows).
    - `sm.pi.extensions.webAccess` — **default off**: `pi-web-access` (web search/fetch/PDF; needs external provider keys, hence opt-in).
    - `sm.pi.extensions.extra` — escape-hatch list for future extensions.
  - Declarative per-extension config files (e.g. `pi-sandbox/config.json`, `subagent/config.json`) generated from options.
- `sm.pi.sandbox.enable` (default on with pi): enforcement binaries (`bubblewrap`, `socat`, `nodejs_22`; `ripgrep` already on profile) and the `@erichll/pi-sandbox` extension with policy config porting the network allowlist proven in `~/.claude/settings.json` (`pypi.org`, `files.pythonhosted.org`, `api.github.com`, `github.com`, `codeload.github.com`, `objects.githubusercontent.com`, `raw.githubusercontent.com`), `strictAllowlist`, `*:22` deny, and the extension's built-in secrets write-protection (`.env*`, `secrets/`, `*.pem|key|p12|pfx` — mirroring the rules hand-fixed in the Claude config).
- Sandboxed sub-agents: when both the sandbox and subagents extensions are on, the sandbox's `pi-subagents` protected provider mode confines delegated agents to the same network/filesystem boundary with an explicit whitelist.
- Machine enablement: xps-laptop first; other machines flip the same toggles later.

## Capabilities

### New Capabilities
- `pi-agent`: declarative management of pi's overall configuration — provider/model settings, extension provisioning with toggles and pinned versions, per-extension config files, all rebuild-stable.
- `pi-sandbox`: the kernel-enforced sandbox boundary for pi — enforcement binaries, network/filesystem policy, fail-closed behaviour, and sandboxed sub-agent protection.

### Modified Capabilities

## Impact

- **Code**: new `modules/home-manager/pi.nix`; registration in the `homeModules` attrset (same pattern as `zsh.nix`); enablement in `machines/xps_laptop/default.nix`.
- **Runtime dependencies**: `bubblewrap`, `socat`, `nodejs_22` newly enter the home profile; pi itself (nixpkgs `pi-coding-agent` 1.7.0) is already installed.
- **User-level state**: `~/.pi/agent/settings.json` becomes activation-merged (HM-declared keys enforced; pi-owned keys preserved); `~/.pi/agent/extensions/*/config.json` for enabled extensions become HM-managed read-only store symlinks (each extension only reads config at registration; `manageConfig`-style escape hatch provided). `~/.pi/agent/auth.json` (provider tokens) is explicitly **not** managed.
- **Behaviour change**: pi bash/read/write/edit calls become sandboxed (fail-closed); SSH-based `git push` from inside pi fails by design (seccomp blocks unix sockets to `ssh-agent`) — same known gap as the Claude Code sandbox, same mitigations (HTTPS remotes / unsandboxed terminal).
- **First activation on a machine needs network** (guarded `pi install` of enabled extensions).
- **No interaction** with the in-flight `migrate-zsh-into-home-manager-module` change (different files; both follow the `sm.*` pattern).
