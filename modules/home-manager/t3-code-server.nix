/*
vim: set filetype=nix ts=2 sw=2 tw=0 et :
*/
# T3 Code remote server — always-on agent environment as a systemd user
# service. Joins from any device at http://<host>.home:3773 over LAN or
# tailscale; pairing tokens are the only lock. Provider/Bitwarden
# credentials stay manual (rbw unlock / aws sso login): the service runs
# degraded-but-alive without them. Off by default; a machine opts in with
# `sm.t3-code-server.enable = true;`. The matching TCP port must also be
# opened on the NixOS side (networking.firewall.allowedTCPPorts).
#
# Named t3-code-server (not t3) to leave room for sibling t3 modules,
# e.g. UI/theme config, later.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.sm.t3-code-server;
in {
  options.sm.t3-code-server = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      example = true;
      description = "Whether to run the T3 Code remote server as a systemd user service.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.user.services.t3-code-server = {
      Unit.Description = "T3 Code remote server";
      Service = {
        ExecStart = "${pkgs.t3code}/bin/t3 serve --mode web --host 0.0.0.0 --port 3773 --lan --no-browser";
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = ["default.target"];
    };
  };
}
