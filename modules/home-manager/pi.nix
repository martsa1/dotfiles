# Sam's pi coding agent configuration: provider/model defaults, the extension
# suite, and the kernel-enforced sandbox (@erichll/pi-sandbox). Off by default;
# machines opt in with `sm.pi.enable = true;`.
#
# Facts verified against pi 1.7.0 + @erichll/pi-sandbox 0.29.5 (fact-finding,
# openspec change add-pi-sandbox-module):
# - pi installs extensions into the npm project ~/.pi/agent/npm/ and records
#   the exact spec (e.g. "npm:@erichll/pi-sandbox") in settings.json
#   `packages`. `pi remove <spec>` uninstalls.
# - pi shells out to `npm` for installs, so node must be on PATH (also needed
#   by the sandbox broker: node >= 22.19, and by the sandboxed bash wrapper).
# - The sandbox reads ~/.pi/agent/extensions/pi-sandbox/config.json and
#   pi-subagents reads ~/.pi/agent/extensions/subagent/config.json — both
#   disjoint from the npm project dir, so HM can own them as read-only links.
# - pi rewrites settings.json itself (lastChangelogVersion, install entries),
#   so we merge our declared keys at activation instead of owning the file.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.sm.pi;
  jsonFormat = pkgs.formats.json {};

  # Exact specs handed to `pi install` and enforced into settings.json.
  sandboxSpec = "npm:@erichll/pi-sandbox" + lib.optionalString (cfg.sandbox.version != null) "@${cfg.sandbox.version}";
  subagentsSpec = "npm:pi-subagents" + lib.optionalString (cfg.extensions.subagents.version != null) "@${cfg.extensions.subagents.version}";
  mcpAdapterSpec = "npm:pi-mcp-adapter" + lib.optionalString (cfg.extensions.mcpAdapter.version != null) "@${cfg.extensions.mcpAdapter.version}";
  webAccessSpec = "npm:pi-web-access" + lib.optionalString (cfg.extensions.webAccess.version != null) "@${cfg.extensions.webAccess.version}";
  permissionsSpec = "npm:@gotgenes/pi-permission-system" + lib.optionalString (cfg.permissions.version != null) "@${cfg.permissions.version}";

  desiredPackages =
    lib.optional cfg.sandbox.enable sandboxSpec
    ++ lib.optional cfg.extensions.subagents.enable subagentsSpec
    ++ lib.optional cfg.extensions.mcpAdapter.enable mcpAdapterSpec
    ++ lib.optional cfg.extensions.webAccess.enable webAccessSpec
    ++ lib.optional cfg.permissions.enable permissionsSpec
    ++ map (e: e.spec) cfg.extensions.extra;

  needNode =
    cfg.sandbox.enable
    || cfg.permissions.enable
    || cfg.extensions.subagents.enable
    || cfg.extensions.mcpAdapter.enable
    || cfg.extensions.webAccess.enable
    || cfg.extensions.extra != [];

  # True when the sandbox extension's subagent tool is delegated to
  # pi-subagents protected mode (erichll/pi-sandbox: provider "pi-subagents"
  # requires the extension + a non-empty whitelist; provider "off" protects
  # bash only; the upstream default "builtin" is deliberately unused).
  protectedSubagents = cfg.sandbox.enable && cfg.extensions.subagents.enable;

  # ~/.pi/agent/extensions/pi-sandbox/config.json — the exact schema accepted
  # by PiSandboxConfig (src/config.ts); unknown keys are rejected by the
  # extension, so only these fields (plus extraConfig) are ever emitted.
  sandboxConfig =
    {
      subagents =
        { provider = if protectedSubagents then "pi-subagents" else "off"; }
        // lib.optionalAttrs protectedSubagents {
          protection = "native-background-tools";
          allowedNativeAgents = cfg.extensions.subagents.allowedNativeAgents;
        };
      filesystem.additionalAllowRead = cfg.sandbox.filesystem.additionalAllowRead;
      network = {
        allowedDomains = cfg.sandbox.network.allowedDomains;
        deniedDomains = cfg.sandbox.network.deniedDomains;
        strictAllowlist = cfg.sandbox.network.strictAllowlist;
      };
      hostIPC = {
        # Strict allowlist + host IPC "ask" is rejected upstream, and host
        # execution would escape the network sandbox; keep it off.
        mode = "off";
        preflightCommandPrefixes = [];
        retryOnUnixSocketError = false;
      };
    }
    // cfg.sandbox.extraConfig;

  # ~/.pi/agent/extensions/subagent/config.json — pi-subagents is optional
  # config ({} default) with strict validation. Schedules default to off
  # (fail-closed; erichll's protected mode additionally requires it).
  subagentConfig = let
    user = cfg.extensions.subagents.extraConfig;
    sched = user.scheduledRuns or {};
  in
    user
    // {
      scheduledRuns =
        sched
        // {
          enabled =
            if protectedSubagents
            then false
            else (sched.enabled or false);
        };
    };

  # ~/.pi/agent/extensions/pi-permission-system/config.json — the port of
  # Sam's Claude permission deny list (settings.json permissions.deny) plus the
  # workflow guards from CLAUDE.md made mechanical. builtins.toJSON emits keys
  # alphabetically; for these sets alphabetical order happens to place broad
  # catch-alls ("git push *", "*.env.*") before their specific overrides
  # ("git push origin main", "*.env.example"), which the extension needs since
  # the LAST matching pattern wins. Verified per-set in task 4.2.
  permissionConfig = {
    "$schema" = "https://raw.githubusercontent.com/gotgenes/pi-packages/main/packages/pi-permission-system/schemas/permissions.schema.json";
    permission = {
      "*" = "allow";
      path = {
        "*.env" = "deny";
        "*.env.*" = "deny";
        "*.env.example" = "allow";
        "*.key" = "deny";
        "*.p12" = "deny";
        "*.pem" = "deny";
        "*.pfx" = "deny";
        ".secrets" = "deny";
        "secrets.json" = "deny";
        "secrets.yaml" = "deny";
      };
      bash = {
        "curl *| bash*" = "deny";
        "curl *|bash*" = "deny";
        "curl *| sh*" = "deny";
        "curl *|sh*" = "deny";
        "dd *" = "deny";
        "git add *" = "ask";
        "git commit *" = "ask";
        "git push *" = "ask";
        "git push origin main" = "deny";
        "mkfs *" = "deny";
        "rm -fr *" = "deny";
        "rm -rf *" = "deny";
        "sudo *" = "deny";
        "tofu *" = "deny";
        "wget *| bash*" = "deny";
        "wget *|bash*" = "deny";
        "wget *| sh*" = "deny";
        "wget *|sh*" = "deny";
      };
      external_directory."*" = "ask";
    };
  } // cfg.permissions.rules;

  # Domain-syntax gate: domains/patterns are validated again (fail-closed) by
  # the extension at load; this catches typos at build time.
  # Accepts: example.com, *.example.com, host:port, and bare * (denied only).
  domainOk = d:
    if d == "*"
    then true
    else if builtins.match ''\*:[1-9][0-9]{0,4}'' d != null
    then true
    else
      builtins.match ''(\*\.)?[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+(:[1-9][0-9]{0,4})?'' d
      != null;

  # settings.json keys we enforce (merged over pi-owned keys at activation).
  declaredSettings = {
    defaultProvider = cfg.provider;
    defaultModel = cfg.model;
    packages = desiredPackages;
  };
in {
  options.sm.pi = {
    enable = lib.mkEnableOption "Sam's pi coding agent configuration";

    provider = lib.mkOption {
      type = lib.types.str;
      default = "zai";
      description = "Enforced into settings.json as defaultProvider.";
    };

    model = lib.mkOption {
      type = lib.types.str;
      default = "glm-5.3";
      description = "Enforced into settings.json as defaultModel.";
    };

    manageSettings = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Merge provider/model/packages into ~/.pi/agent/settings.json at
        activation (pi-owned keys are preserved). When false, settings.json is
        left entirely alone — and unmanaged extensions are never removed.
      '';
    };

    sandbox = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Provision the @erichll/pi-sandbox extension and its enforcement binaries.";
      };
      version = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "0.29.5";
        description = "Pin the sandbox extension version (unpinned tracks latest at install time).";
      };
      manageConfig = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Generate the sandbox policy config file; disable to hand-edit.";
      };
      network = {
        strictAllowlist = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Deny every proxied destination not in allowedDomains without
            invoking per-connection review — the Claude Code posture.
          '';
        };
        # The seven domains ported verbatim from ~/.claude/settings.json
        # (sandbox.network.allowedDomains) when the same policy was proven out.
        allowedDomains = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "pypi.org"
            "files.pythonhosted.org"
            "api.github.com"
            "github.com"
            "codeload.github.com"
            "objects.githubusercontent.com"
            "raw.githubusercontent.com"
          ];
        };
        deniedDomains = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = ["*:22"];
          description = "SSH egress is denied (deny rules take priority over allow rules).";
        };
      };
      filesystem.additionalAllowRead = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = ''
          Extra read paths re-allowed on top of the extension's defaults
          (workspace + ~/.pi; /home is denied). ~ and $HOME expand.
        '';
      };
      extraConfig = lib.mkOption {
        type = jsonFormat.type;
        default = {};
        description = ''
          Merged last into the generated sandbox config (advanced fields like
          enableWeakerNestedSandbox). Keys here must be in the extension's
          accepted schema — unknown keys fail pi at startup.
        '';
      };
    };

    extensions = {
      subagents = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Install pi-subagents (>= 0.83 required for sandbox-protected mode).";
        };
        version = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Pin the pi-subagents version.";
        };
        manageConfig = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Generate extensions/subagent/config.json; disable to hand-edit.";
        };
        allowedNativeAgents = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [];
          description = ''
            Agent-name whitelist for sandbox-protected launches (must be
            non-empty then). Builtin names include: worker, reviewer, scout,
            researcher, oracle, delegate, evidence-auditor.
          '';
        };
        extraConfig = lib.mkOption {
          type = jsonFormat.type;
          default = {};
          description = ''
            Merged into extensions/subagent/config.json. Useful fields:
            worktreeProvider ("worktrunk" is supported natively),
            artifactDir, defaultSubagentContext. scheduledRuns.enabled is
            forced false when the sandbox protects sub-agents.
          '';
        };
      };
      mcpAdapter = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Install pi-mcp-adapter. It has no config file in the pi agent dir:
            servers come from the standard locations it already scans
            (~/.config/mcp/mcp.json, ~/.agents/mcp.json, project .mcp.json).
          '';
        };
        version = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Pin the pi-mcp-adapter version.";
        };
      };
      webAccess = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Install pi-web-access (search/fetch; provider API keys belong in PI_WEB_ACCESS_* env vars, never in the config).";
        };
        version = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Pin the pi-web-access version.";
        };
        manageConfig = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Generate ~/.pi/agent/web-search.json when config is non-empty; disable to hand-edit.";
        };
        config = lib.mkOption {
          type = jsonFormat.type;
          default = {};
          description = ''
            Content of ~/.pi/agent/web-search.json. Keep API keys out of here
            (the generated file is a read-only store link, readable by
            everything in your session); configure keys via environment
            variables, which also take precedence over this file.
          '';
        };
      };
      extra = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule {
          options = {
            spec = lib.mkOption {
              type = lib.types.str;
              description = "pi install spec, e.g. \"npm:pi-lens\" or \"npm:pi-lens@4.5.3\".";
            };
            configPath = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Home-relative path for a generated config file (e.g. \".pi/agent/extensions/pi-lens/config.json\").";
            };
            config = lib.mkOption {
              type = jsonFormat.type;
              default = {};
              description = "Content of the generated config file (requires configPath).";
            };
          };
        });
        default = [];
        description = "Additional extensions provisioned with the same install/remove contract.";
      };
    };

    permissions = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Provision @gotgenes/pi-permission-system — tool-call allow/ask/deny
          enforcement with the ported Claude permission rules (secret-file
          path denies, destructive-command denies, git workflow asks).
        '';
      };
      version = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "55.0.0";
        description = "Pin the permission extension version (recommended: it is fast-moving).";
      };
      manageConfig = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Generate the permission config file; disable to hand-edit. The extension's self-protection asks a human if the agent tries to edit it either way.";
      };
      rules = lib.mkOption {
        type = jsonFormat.type;
        default = {};
        description = ''
          Extra permission rules merged over the generated defaults (last
          matching pattern wins; maps merge recursively, passthrough entries
          take precedence). Only schema-known fields are emitted — unknown
          root keys are silently stripped by the extension's zod loader.
        '';
      };
    };

    instructions = {
      importClaudeMemory = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Provide ~/.pi/agent/CLAUDE.md as an out-of-store symlink to the live
          ~/.claude/CLAUDE.md, so pi's native context-file discovery loads Sam's
          global development standards in every working directory and Claude-side
          edits flow through without rebuilds.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !protectedSubagents || cfg.extensions.subagents.allowedNativeAgents != [];
        message = "sm.pi: extensions.subagents.allowedNativeAgents must be non-empty when the sandbox protects sub-agents (provider pi-subagents)";
      }
      {
        assertion = builtins.all (d: domainOk d && d != "*") cfg.sandbox.network.allowedDomains;
        message = "sm.pi: sandbox.network.allowedDomains entries must be domains or *.domains with an optional :port (bare * is only valid in deniedDomains)";
      }
      {
        assertion = builtins.all domainOk cfg.sandbox.network.deniedDomains;
        message = "sm.pi: sandbox.network.deniedDomains entries must be domains, *.domains, bare *, with an optional :port";
      }
    ];

    # nodejs_22: npm for `pi install` (pi spawns npm) + the sandbox broker's
    # runtime (>= 22.19; nixpkgs 22.x satisfies). bubblewrap/socat: the
    # sandbox's Linux enforcement tools (ripgrep is already on the profile).
    home.packages =
      lib.optional (cfg.enable && needNode) pkgs.nodejs_22
      ++ lib.optionals (cfg.enable && cfg.sandbox.enable) [
        pkgs.bubblewrap
        pkgs.socat
      ];

    # Per-extension config files. Read-only store links are safe: every one of
    # these extensions reads its config only at registration.
    home.file =
      lib.optionalAttrs (cfg.sandbox.enable && cfg.sandbox.manageConfig) {
        ".pi/agent/extensions/pi-sandbox/config.json".source =
          jsonFormat.generate "pi-sandbox-config.json" sandboxConfig;
      }
      // lib.optionalAttrs (cfg.extensions.subagents.enable && cfg.extensions.subagents.manageConfig) {
        ".pi/agent/extensions/subagent/config.json".source =
          jsonFormat.generate "pi-subagent-config.json" subagentConfig;
      }
      // lib.optionalAttrs (cfg.extensions.webAccess.enable && cfg.extensions.webAccess.manageConfig && cfg.extensions.webAccess.config != {}) {
        ".pi/agent/web-search.json".source =
          jsonFormat.generate "pi-web-search.json" cfg.extensions.webAccess.config;
      }
      // lib.optionalAttrs (cfg.permissions.enable && cfg.permissions.manageConfig) {
        ".pi/agent/extensions/pi-permission-system/config.json".source =
          jsonFormat.generate "pi-permission-config.json" permissionConfig;
      }
      // lib.optionalAttrs cfg.instructions.importClaudeMemory {
        ".pi/agent/CLAUDE.md".source =
          config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.claude/CLAUDE.md";
      }
      // builtins.foldl'
      (acc: e:
        if e.configPath != null && e.config != {}
        then acc // {"${e.configPath}".source = jsonFormat.generate "pi-extension-config.json" e.config;}
        else acc)
      {}
      cfg.extensions.extra;

    # Enforce provider/model/packages into pi's settings.json without owning
    # the file (pi mutates lastChangelogVersion etc.). Deep-merges declared
    # keys over whatever is there; refuses to touch unparseable JSON. Runs
    # after the installer so the packages list it pruned first is normalized
    # back to exactly the declared set.
    home.activation.piMergeSettings =
      lib.hm.dag.entryAfter ["piInstallExtensions"]
      (lib.optionalString cfg.manageSettings ''
        settings="$HOME/.pi/agent/settings.json"
        declared='${builtins.toJSON declaredSettings}'
        mkdir -p "$(dirname "$settings")"
        if [ ! -f "$settings" ]; then
          printf '%s\n' "$declared" > "$settings"
        else
          if ! ${pkgs.jq}/bin/jq -e . "$settings" >/dev/null 2>&1; then
            printf 'sm.pi: %s is not valid JSON; refusing to merge declared settings — fix or remove the file\n' "$settings" >&2
            exit 1
          fi
          merged="$(${pkgs.jq}/bin/jq --argjson d "$declared" '. * $d' "$settings")" || exit 1
          printf '%s\n' "$merged" > "$settings.tmp" && chmod 644 "$settings.tmp" && mv "$settings.tmp" "$settings"
        fi
      '');

    # Install desired-but-missing extensions; remove pi-managed extensions no
    # longer enabled (only when we also enforce the packages list — with
    # manageSettings off, manual installs are never touched). Runs BEFORE
    # piMergeSettings so it sees the full pre-merge packages list — that is
    # what makes toggle-off uninstall actually happen.
    home.activation.piInstallExtensions = lib.hm.dag.entryAfter ["writeBoundary"] ''
      settings="$HOME/.pi/agent/settings.json"
      specs='${toString desiredPackages}'
      piBin="$(command -v pi || true)"
      if [ -z "$piBin" ]; then
        if [ -n "$specs" ]; then
          printf 'sm.pi: pi executable not found on PATH; cannot provision extensions\n' >&2
          exit 1
        fi
      else
        export PATH="${pkgs.nodejs_22}/bin:$PATH"
        for spec in $specs; do
          if ${pkgs.jq}/bin/jq -e --arg s "$spec" "any(.packages[]?; . == \$s)" "$settings" >/dev/null 2>&1; then
            continue
          fi
          printf 'sm.pi: installing %s\n' "$spec"
          "$piBin" install "$spec" || exit 1
        done
        ${
          if cfg.manageSettings
          then ''
            installed="$(${pkgs.jq}/bin/jq -r '.packages[]?' "$settings" 2>/dev/null || true)"
            for pkg in $installed; do
              case " $specs " in
                *" $pkg "*) continue ;;
              esac
              printf 'sm.pi: removing %s (not enabled in home-manager)\n' "$pkg"
              "$piBin" remove "$pkg" || exit 1
            done
          ''
          else ""
        }
      fi
    '';
  };
}
