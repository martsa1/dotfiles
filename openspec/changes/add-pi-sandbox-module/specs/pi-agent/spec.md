# Spec Delta

## Purpose

Provides pi's overall configuration as a declarative, home-manager-owned capability: provider/model defaults, extension provisioning with per-extension toggles, and per-extension configuration files, all restored on rebuild across machines.

## ADDED Requirements

### Requirement: Declarative provider and model settings

The module SHALL enforce the configured default provider and model into `~/.pi/agent/settings.json` at activation, merging with (not replacing) keys pi owns — a rebuild SHALL NOT revert pi-managed bookkeeping keys such as `lastChangelogVersion`.

#### Scenario: Provider and model enforced
- **WHEN** the module is enabled with `provider = "zai"` and `model = "glm-5.3"` and activation runs
- **THEN** `~/.pi/agent/settings.json` contains those values while keys pi wrote itself (e.g. `lastChangelogVersion`) are preserved unchanged

#### Scenario: Invalid settings file fails loudly
- **WHEN** `~/.pi/agent/settings.json` contains unparseable JSON at activation
- **THEN** activation fails with a clear error rather than silently overwriting or skipping the merge

### Requirement: Extension provisioning with toggles and defaults

The module SHALL provision pi extensions declaratively: `pi-subagents` (default enabled), `pi-mcp-adapter` (default disabled), `pi-web-access` (default disabled), plus an extra-list escape hatch — each installable only when its toggle is on, with an optional version pin per extension, and the set of installed extensions restored to match the configuration on every activation.

#### Scenario: Default install enables only subagents
- **WHEN** the module is enabled with default options
- **THEN** exactly `pi-subagents` is installed, and neither `pi-mcp-adapter` nor `pi-web-access` is installed or configured

#### Scenario: Toggle-on installs, toggle-off removes
- **WHEN** an extension toggle is flipped on and activation runs, then flipped off and activation runs again
- **THEN** the extension is installed (per its pin if given) and then removed/unregistered, without touching unrelated extensions

#### Scenario: Enabling extensions requires no manual steps beyond activation
- **WHEN** a fresh machine activates with the module enabled and network available
- **THEN** all enabled extensions are present under `~/.pi/agent/extensions/` and registered in `settings.json` with no manual `pi install` invocation

### Requirement: Declarative per-extension configuration

For each enabled extension that reads a config file under the pi agent directory, the module SHALL generate that file from module options; disabled extensions SHALL have their config omitted. Users SHALL be able to opt out of management per config file to hand-edit or use in-pi wizards.

#### Scenario: Enabled extension gets its config
- **WHEN** an extension with a config option set is enabled and activation runs
- **THEN** its config file exists with the generated content and is restored if deleted or drifted

#### Scenario: Disabled extension leaves no config
- **WHEN** an extension toggle is off
- **THEN** no config file for that extension is generated (an existing unmanaged file is left untouched)

#### Scenario: Hand-editing escape hatch
- **WHEN** the user disables management for a given config file
- **THEN** home-manager stops writing it and any existing file is left for manual editing
