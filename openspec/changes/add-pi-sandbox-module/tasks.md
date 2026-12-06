# Tasks

## 1. Fact-finding (before writing the module)

- [x] 1.1 In a scratch HOME, `pi install npm:@erichll/pi-sandbox` and record: the directory created under `~/.pi/agent/extensions/`, the exact `settings.json` `packages` entry shape, and the path the extension resolves its global `config.json` from (resolves D5's collision check).
- [x] 1.2 Same for `pi-subagents`: install layout, its `extensions/subagent/config.json` schema (agent definitions, `scheduledRuns`), and confirm protected-mode compatibility floor (`pi-subagents` ≥ 0.83; latest is 0.90).
- [x] 1.3 Determine config paths/schemas for `pi-mcp-adapter` and `pi-web-access` (README/source inspection only — both default off), and pi's uninstall command (`pi remove`/equivalent) for toggle-off semantics (D4 fallback).
- [x] 1.4 Confirm nixpkgs `nodejs_22` ≥ 22.19 (`nix eval nixpkgs#nodejs_22.version`) and `pkgs.formats.json` output validity against each extension's strict parser.

## 2. Module skeleton

- [x] 2.1 Create `modules/home-manager/pi.nix`: `sm.pi.enable`; `sm.pi.provider`/`sm.pi.model` (defaults `zai`/`glm-5.3`); `sm.pi.manageSettings`; `sm.pi.sandbox.{enable (default true), manageConfig, version, network.{strict, allowlist, denylist}}`; `sm.pi.extensions.{subagents (default on), mcpAdapter, webAccess} each {enable, version, config?}`; `sm.pi.extensions.extra`; `sm.pi.subagents.allowedAgents` — with assertions (non-empty whitelist when subagents+sandbox on; strict-mode incompatibilities rejected; only known config fields).
- [x] 2.2 Register the module in the `homeModules` attrset (same wiring as `zsh.nix`); parse-check with `nix-instantiate --parse`.

## 3. Settings + extension provisioning

- [x] 3.1 Implement the settings.json merge activation step (D3): parse existing file (loud failure if unparseable), enforce `defaultProvider`/`defaultModel`/`packages` (computed from enabled extensions + extras), preserve all other keys, atomic write 0644; no-op cleanly when `manageSettings = false`.
- [x] 3.2 Implement the guarded installer activation step (D4): for each desired extension missing from `packages`, run `pi install <spec[@pin]>`; for undesired installed ones, run pi's uninstall path (per 1.3) or the documented fallback; skip cleanly in steady state.
- [x] 3.3 Add `bubblewrap`, `socat`, `nodejs_22` to `home.packages` under `sm.pi.sandbox.enable` (ripgrep intentionally omitted — already on profile).

## 4. Per-extension config generation

- [x] 4.1 Generate `extensions/pi-sandbox/config.json` when sandbox on (D6): ported seven-domain allowlist, `deniedDomains = [ "*:22" ]`, `strictAllowlist` from option, `hostIPC.mode = "off"`, `subagents` block per subagents toggle; per-config `manageConfig` opt-out removes the `home.file` entry cleanly.
- [x] 4.2 Generate `extensions/subagent/config.json` when subagents on: config from option, forcing `scheduledRuns.enabled = false` when sandbox-protected mode is active.
- [x] 4.3 Generate `pi-mcp-adapter`/`pi-web-access` config files only when their toggles are on (schemas per 1.3); `extra` extensions take freeform config attrsets.

## 5. Machine enablement

- [x] 5.1 Enable in `machines/xps_laptop/default.nix`: `sm.pi.enable` (sandbox + subagents defaults cascade) with the ported allowlist and an initial `allowedAgents` whitelist (e.g. `["worker", "reviewer"]`) — surgical edits only.
- [x] 5.2 Host-level platform fixes (D9, discovered in verification): tmpfiles rule `L+ /bin/bash → /run/current-system/sw/bin/bash` in `machines/xps_laptop/configuration.nix`, and `bubblewrap`/`ripgrep`/`socat` added to `environment.systemPackages` in `machines/xps_laptop/packages.nix` (home-profile binaries are masked inside the sandbox). Requires one `sudo nixos-rebuild switch` to take effect.

## 6. Verification

- [x] 6.1 `nix build .#homeConfigurations."sam@xps-laptop".activationPackage` green; activation restores a deleted config file, re-enforces provider/model after simulated drift, preserves `lastChangelogVersion` across a re-run, and re-installs after a simulated missing-packages state.
- [x] 6.2 Toggle semantics: flipping `mcpAdapter`/`webAccess` on installs + generates config; flipping off uninstalls + removes config; default state installs exactly sandbox + subagents.
- [x] 6.3 Live sandbox test in a scratch dir: pi launches with no config errors, `bwrap`/`socat`/`node` resolve from the new profile, a sandboxed bash call runs under the wrapper, and a non-allowlisted domain is denied.
- [x] 6.4 Sub-agent smoke test: whitelisted agent launch inherits the sandbox; a non-whitelisted agent name is rejected.
- [x] 6.5 Negative tests: `sm.pi.enable = false` builds with no pi artifacts; `manageSettings`/`manageConfig` opt-outs leave their files untouched.
