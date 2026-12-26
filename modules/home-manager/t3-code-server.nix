/*
vim: set filetype=nix ts=2 sw=2 tw=0 et :
*/
# T3 Code remote server — always-on agent environment as a systemd user
# service. Joins from any device at http://<host>.home:3773 over LAN or
# tailscale; pairing tokens are the only lock. Off by default; a machine
# opts in with `sm.t3-code-server.enable = true;`. The matching TCP port
# must also be opened on the NixOS side (networking.firewall.allowedTCPPorts).
#
# Harnesses (opt-in per machine via `harnesses`): LLM CLIs preconfigured for
# z.ai/GLM that the T3 server spawns. Config (endpoints, models, defaults)
# is fully declarative here; auth is semi-manual — put ZAI_API_KEY (pi) and/
# or ANTHROPIC_AUTH_TOKEN (claude-code) in ~/.config/t3-code-server/env (an
# env.example ships as a template), which the service loads as an optional
# EnvironmentFile. Without that file the service runs degraded-but-alive.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.sm.t3-code-server;

  # z.ai coding-plan endpoint + wire format, shared by every GLM model.
  zaiBaseUrl = "https://api.z.ai/api/coding/paas/v4";
  zaiCompat = {
    supportsStore = false;
    supportsReasoningEffort = true;
    maxTokensField = "max_tokens";
    thinkingFormat = "zai";
    supportsStrictMode = true;
    zaiToolStream = true;
  };
  zaiThinkingLevelMap = {
    off = null;
    minimal = null;
    low = "low";
    medium = null;
    high = "high";
    xhigh = null;
    max = "max";
  };
  zaiImageInputLimits = {
    images.resize = {
      maxWidth = 2000;
      maxHeight = 2000;
      maxBytes = 4718592;
      jpegQuality = 80;
    };
  };

  mkZaiModel = {
    id,
    name,
    input,
    cost,
    withImages ? false,
  }: ({
    inherit id name;
    reasoning = true;
    input =
      if withImages
      then ["text" "image"]
      else ["text"];
    inherit cost;
    contextWindow = 1000000;
    maxTokens = 131072;
    thinkingLevelMap = zaiThinkingLevelMap;
    compat = zaiCompat;
  }
  // (lib.optionalAttrs withImages { inherit zaiImageInputLimits; }));

  glm53 = mkZaiModel {
    id = "glm-5.3";
    name = "GLM-5.3";
    input = ["text"];
    cost = {
      input = 1.4;
      output = 4.4;
      cacheRead = 0.26;
      cacheWrite = 0;
    };
  };
  glm53flash = mkZaiModel {
    id = "glm-5.3-flash";
    name = "GLM-5.3-Flash";
    input = ["text" "image"];
    cost = {
      input = 0.15;
      output = 0.5;
      cacheRead = 0.03;
      cacheWrite = 0;
    };
    withImages = true;
  };
  glm54 = mkZaiModel {
    id = "glm-5.4";
    name = "GLM-5.4";
    input = ["text" "image"];
    cost = {
      input = 1.4;
      output = 4.4;
      cacheRead = 0.26;
      cacheWrite = 0;
    };
    withImages = true;
  };
in {
  options.sm.t3-code-server = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      example = true;
      description = "Whether to run the T3 Code remote server as a systemd user service.";
    };

    harnesses = lib.mkOption {
      type = lib.types.listOf (lib.types.enum ["pi" "claude-code"]);
      default = [];
      description = ''
        LLM harnesses to install and preconfigure for z.ai/GLM. "pi": the
        pi-coding-agent CLI with ~/.pi/agent settings + models.json.
        "claude-code": programs.claude-code with the z.ai endpoint + GLM model
        remaps in ~/.claude/settings.json.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.user.services.t3-code-server = {
      Unit.Description = "T3 Code remote server";
      Service = {
        ExecStart = "${pkgs.t3code}/bin/t3 serve --mode web --host 0.0.0.0 --port 3773 --lan --no-browser";
        Restart = "on-failure";
        RestartSec = 5;
        # Leading "-" = optional: without this file the service still runs,
        # the harnesses just fail auth until it exists.
        EnvironmentFile = "-%h/.config/t3-code-server/env";
      };
      Install.WantedBy = ["default.target"];
    };

    # Template for the semi-manual auth file the service loads.
    home.file =
      {
        ".config/t3-code-server/env.example".text = ''
          # Copy this file to "env" (same directory) and fill in the keys for the
          # harnesses you enabled. The t3-code-server service reads it at start;
          # restart the unit after changing it.
          #   ZAI_API_KEY=...           # pi harness
          #   ANTHROPIC_AUTH_TOKEN=...  # claude-code harness
        '';
      }
      // (lib.optionalAttrs (lib.elem "pi" cfg.harnesses) {
        # pi: defaults + z.ai provider/models (schema-validated models.json).
        # auth.json is deliberately NOT managed: either set ZAI_API_KEY in the
        # env file above or let pi store its own key there.
        ".pi/agent/settings.json".text = builtins.toJSON {
          defaultProvider = "zai";
          defaultModel = "glm-5.3";
        };
        ".pi/agent/models.json".text = builtins.toJSON {
          "$schema" = "https://pi.dev/schemas/models.schema.json";
          providers.zai = {
            name = "ZAI Coding Plan";
            baseUrl = zaiBaseUrl;
            api = "openai-completions";
            # "$NAME" = environment interpolation (pi providers.md); resolves
            # from the service env file above.
            apiKey = "$ZAI_API_KEY";
            models = [glm53 glm53flash glm54];
          };
        };
      });

    home.packages =
      lib.optionals (lib.elem "pi" cfg.harnesses)
      [pkgs.pi-coding-agent];

    # claude-code: z.ai endpoint + GLM remaps. The token is NOT in this file
    # (it's HM-managed) — it comes from ANTHROPIC_AUTH_TOKEN in the env file.
    programs.claude-code.settings = lib.mkIf (lib.elem "claude-code" cfg.harnesses) {
      env = {
        ANTHROPIC_BASE_URL = "https://api.z.ai/api/anthropic";
        ANTHROPIC_DEFAULT_OPUS_MODEL = "glm-5.3";
        ANTHROPIC_DEFAULT_SONNET_MODEL = "glm-5.3-flash";
        ANTHROPIC_DEFAULT_HAIKU_MODEL = "glm-4.7";
      };
    };
    programs.claude-code.enable = lib.elem "claude-code" cfg.harnesses;
  };
}
