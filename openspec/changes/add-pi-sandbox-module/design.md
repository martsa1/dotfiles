# Design

## Context

pi 1.7.0 (nixpkgs `pi-coding-agent`) is installed but unmanaged: `~/.pi/agent/settings.json` holds only `defaultProvider: zai`, `defaultModel: glm-5.3`, and pi's own `lastChangelogVersion`; no extensions are installed (`extensions/` and `packages` don't exist yet). Enforcement binaries are partially missing: `ripgrep` resolves via the profile, but `bubblewrap`, `socat`, and `node` do not (`~/.node/bin` is an empty dir on `PATH`). Unprivileged user namespaces work on xps-laptop (verified: `unshare --user --map-root-user true`). Target extensions: `@erichll/pi-sandbox` (see proposal for selection rationale), `pi-subagents` ≥ 0.83 (latest 0.90; protected mode partner of the sandbox), `pi-mcp-adapter`, `pi-web-access` — the last two opt-in. Extension contract highlights: pi installs npm extensions itself (`pi install` → `~/.pi/agent/extensions/` + a `packages` entry in `settings.json`); per-extension config is read once at registration from well-known paths (`extensions/pi-sandbox/config.json`, `extensions/subagent/config.json` — the latter must set `scheduledRuns.enabled = false` for sandbox-protected mode); strict parsers reject unknown fields. Repo precedents that bind this design: `sm.zsh` module pattern + `homeModules` registration; the zsh change's priority lesson (no `mkDefault`/plain mixing); fswbsk088's `lib`-arg lesson; the claude-settings lesson (agents rewrite their own state files — HM must not naïvely own them).

## Goals / Non-Goals

**Goals:**
- One place in the dotfiles repo fully describes pi on a machine: provider/model, extensions, per-extension config, sandbox policy.
- Extensions are toggles with sensible defaults (subagents on; mcp-adapter and web-access off), pinnable per-extension, install/uninstall via activation.
- The sandbox is fail-closed with the ported Claude posture; delegated sub-agents inherit the boundary.
- Rebuild-stable: drift or deletion of HM-managed files is restored at activation; pi-owned settings keys are never clobbered.

**Non-Goals:**
- Managing `~/.pi/agent/auth.json` (provider tokens stay out of the repo/store entirely).
- Managing pi's themes, skills, session state, or project-local `.pi/` dirs (agent-dir scope only).
- Sandboxing machines that don't opt in (xps-laptop first; servers stay out).
- Porting Claude's `excludedCommands` list (no pi-sandbox equivalent; documented known gap).
- A `/sandbox`-wizard workflow for HM-managed configs (store symlinks are read-only by design; escape hatches exist).

## Decisions

### D1: Module shape — one `sm.pi.*` namespace
`modules/home-manager/pi.nix` defines: `sm.pi.enable`; `sm.pi.provider`/`sm.pi.model` (defaults `zai`/`glm-5.3`); `sm.pi.sandbox.{enable (default true), manageConfig, version, network.{strict, allowlist, denylist}}`; `sm.pi.extensions.{subagents, mcpAdapter, webAccess}` each `{enable, version, config?}` with defaults `true`/`false`/`false`; `sm.pi.extensions.extra` (free-form `{spec, config}` list); `sm.pi.subagents.{allowedAgents, ...}` folded into `extensions.subagents`. Assertions: non-empty `allowedAgents` when subagents + sandbox both on; `strictAllowlist`-incompatible options rejected; only known fields emitted. Registered in `homeModules` like `zsh.nix`; machines opt in per-machine. *Alternative:* generic extension attrset only — rejected; named toggles give the three known extensions typed options and correct defaults, `extra` covers the tail.

### D2: Binaries via `home.packages`
`sm.pi.sandbox.enable` adds `bubblewrap`, `socat`, `nodejs_22` (nixpkgs 22.x ≥ 22.19 for the sandbox broker) to `home.packages`. `ripgrep` is not re-added (already on profile). *Alternative:* nix-profile one-offs — rejected; undeclared and not rebuild-stable.

### D3: settings.json — merge at activation, not a store symlink
Activation merges HM-declared keys (`defaultProvider`, `defaultModel`, `packages`) into the existing `~/.pi/agent/settings.json`: parse existing JSON (fail loudly if unparseable), write HM's values for declared keys, preserve all other keys pi owns (`lastChangelogVersion` et al.). Rationale: pi rewrites its own bookkeeping and `pi install` appends `packages` — a read-only symlink would churn every pi update (the claude-settings lesson). The merge runs before the extension installer so the computed `packages` list and the installer agree. `sm.pi.manageSettings = false` disables the merge. The file itself stays mutable (0644, never a store symlink). *Alternatives:* full symlink ownership (rejected — churn war with pi); leave settings.json imperative (rejected — provider/model are exactly the kind of config this change exists to declare).

### D4: Extension provisioning — generalized guarded activation installer
One `home.activation` step iterates the enabled extension set (sandbox + toggles + extras): for each desired extension absent from `settings.json.packages`, run `pi install <spec>` (spec includes the pin if set); for each installed extension no longer desired, run pi's uninstall path (`pi remove`/equivalent — exact command verified in fact-finding) and fail loudly if the CLI lacks one (fallback: remove the `packages` entry + extension dir with a documented activation snippet). Idempotent after first run; needs network only when something must actually install. Rationale: `pi install` is the tool's own resolution flow (npm dep trees, layout, registration) — vendoring by hand would fight it. *Alternatives:* flake-input vendoring (rejected for npm semantics; revisit if installs prove flaky), pure-manual docs (rejected — violates rebuild-stability).

### D5: Per-extension config — `pkgs.formats.json` files with escape hatches
HM generates, per enabled extension: `extensions/pi-sandbox/config.json` (policy from D6), `extensions/subagent/config.json` (agent definitions + forced `scheduledRuns.enabled = false` when sandbox-protected mode is on), `extensions/mcp-adapter/…` and `extensions/web-access/…` (paths and schemas verified in fact-finding; `extra` extensions take a freeform config attrset). Written via `home.file` as read-only store symlinks — safe because every one of these extensions reads config only at registration. Per-config `manageConfig`-style opt-outs for hand-editing/wizard flows. web-access provider keys stay in the environment/auth, never in the generated file. Fact-finding must confirm each config's exact path (and that it doesn't collide with the install dir) before the module emits it.

### D6: Sandbox policy — the Claude posture, ported
Defaults: `strictAllowlist = true`; `allowedDomains` = the seven domains proven in `~/.claude/settings.json`; `deniedDomains = [ "*:22" ]`; `hostIPC.mode = "off"` (required alongside strict mode); secrets write-protection relies on the extension's built-in deny list (`.env*`, `secrets/`, `*.pem|key|p12|pfx`) — documented, not re-encoded. `strictAllowlist = false` remains available (per-connection review flow). With subagents on, `subagents.provider = "pi-subagents"` + `protection = "native-background-tools"` + non-empty `allowedNativeAgents` (asserted at module level); with subagents off, provider falls back to `off` (bash-only protection).

### D7: Version pinning via per-extension option
Each extension takes an optional `version`; unpinned by default. The sandbox's own loader fails closed on upstream seam drift, and config parsers reject unknown fields — soft pins + fail-closed loading are acceptable. *Alternative:* flake-input pins — rejected for npm-package semantics (D4); revisit if activation installs prove flaky.

### D8: Machine enablement — xps-laptop only
`sm.pi.enable = true` (sandbox + subagents defaults cascade) plus the ported allowlist in `machines/xps_laptop/default.nix`. Servers and the work machine stay out. *Alternative:* `machines/common/` — rejected; headless servers don't need pi, and common/ is mid-migration by the zsh change.

### D9: `/bin/bash` on the host + sandbox-visible enforcement tools (discovered during verification)

Two NixOS-specific platform gaps surfaced when the sandbox first ran:

1. pi-sandbox's broker hardcodes the shell as `/bin/bash` (`src/srt-broker.mjs`) and resolves it on the host *before* entering the bubblewrap namespace — every sandboxed bash call fails with `Shell '/bin/bash' not found in PATH` on NixOS, which only ships `/bin/sh` there. The xps NixOS configuration gains a tmpfiles rule (`L+ /bin/bash → /run/current-system/sw/bin/bash`); inside the sandbox the same path resolves because bwrap bind-mounts `/`.
2. The sandbox masks `$HOME` for sandboxed commands (by design — that masking *is* the exfiltration boundary, and it makes `~/.pi/agent/auth.json` appear nonexistent inside), so enforcement tools installed in the home profile are invisible to sandboxed commands. The broker's `socat` relay (plus `rg` for mandatory-deny searches and any nested `bwrap`) must resolve from system paths. Upstream assumes distro packages (`apt-get install bubblewrap socat ripgrep` land in `/usr/bin`); here they join `environment.systemPackages` in `machines/xps_laptop/packages.nix` → `/run/current-system/sw/bin`.

Both take effect at the next `nixos-rebuild switch`. *Alternatives:* patching the extension's npm-managed source (rejected — clobbered on every `pi install`), providing these paths via home-manager (impossible — masked by the very boundary being enforced), reporting upstream (worth doing alongside: the hardcoded `/bin/bash` breaks every NixOS user).

## Risks / Trade-offs

- **First activation needs network** (D4). Guarded and loud-on-failure; steady state is offline no-ops.
- **Extension velocity** (weekly releases on pi-sandbox): soft pins + fail-closed loaders (D7); drift surfaces at pi start, not silently.
- **settings.json merge** (D3) is custom logic — kept tiny (parse, merge three keys, write) with a loud failure mode on unparseable JSON; risk of pi changing its settings shape is low (flat JSON, stable keys).
- **SSH `git push` fails inside pi** — seccomp blocks `ssh-agent` unix sockets. Same gap as the user's Claude sandbox today; mitigations unchanged (HTTPS remotes / unsandboxed terminal). Documented in module docs.
- **Config-path collisions** (D5): each extension's config path must be confirmed distinct from its install dir in fact-finding; the module emits `home.file` targets only for verified paths.
- **web-access without keys** (if enabled with no provider keys): extension loads but search tools fail at call time — acceptable for an opt-in extension; keys deliberately stay out of HM.
- **t3code-driven pi sessions**: t3code spawns pi as its agent harness; sandbox + merge apply regardless of launcher. Session logs under `~/.pi` are covered by the extension's built-in `~/.pi` read allowance and workspace write rules; watch on first live run.
- **Closure growth**: `nodejs_22` (~100 MB) for the broker — accepted for a security boundary.
- **Priority hygiene**: `mkOption` defaults only, no `mkDefault`/plain mixing; every touched file declares the args it uses (`lib` included).
