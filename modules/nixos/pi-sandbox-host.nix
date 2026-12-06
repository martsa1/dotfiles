# Host-side support for the pi sandbox (the HM-side module is
# `homeModules.pi`, option `sm.pi.*`). A host running sandboxed pi needs two
# things NixOS does not provide by default:
#
# 1. `/bin/bash` — pi-sandbox's broker hardcodes the shell path
#    (@erichll/pi-sandbox src/srt-broker.mjs) and resolves it on the host
#    before entering the bubblewrap namespace. NixOS only ships /bin/sh there.
# 2. System-path enforcement tools — the sandbox masks $HOME for sandboxed
#    commands (that masking is the exfiltration boundary), so home-profile
#    binaries are invisible inside it. The broker's socat relay, rg (mandatory
#    deny searches) and nested bwrap must resolve from system paths, matching
#    upstream's assumption of distro packages (apt-get install bubblewrap
#    socat ripgrep).
#
# If the hardcoded shell path is fixed upstream, the tmpfiles rule can go;
# the packages remain required either way.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.sm.pi-sandbox-host;
in {
  options.sm.pi-sandbox-host = {
    enable = lib.mkEnableOption "host support for the pi coding agent sandbox (/bin/bash + system enforcement tools)";
  };

  config = lib.mkIf cfg.enable {
    # See above: the sandbox broker resolves "/bin/bash" literally.
    systemd.tmpfiles.rules = [
      "L+ /bin/bash - - - - /run/current-system/sw/bin/bash"
    ];

    environment.systemPackages = with pkgs; [
      bubblewrap
      ripgrep
      socat
    ];
  };
}
