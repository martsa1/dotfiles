# vim: set filetype=nix ts=2 sw=2 tw=0 et :
{
  #inputs,
  lib,
  config,
  pkgs,
  outputs,
  ...
}: {
  home.username = "sam";
  home.homeDirectory = "/home/sam";

  # nixpkgs.config.allowUnfree is NOT set here: this config is also evaluated
  # through the NixOS home-manager module (useGlobalPkgs forbids nixpkgs.*
  # options). Standalone evals get it from mkHome in flake.nix; the NixOS
  # path inherits the system's setting.
  home.stateVersion = "22.05";

  imports = [
    # Pull in common setup.
    ../common

    # N.B. Can't import linux base as that has a bunch of GUI stuff in it I
    # don't want on the server.
  ];

  # T3 Code remote server (modules/home-manager/t3-code-server.nix) — both
  # harnesses. The matching firewall port is opened in configuration.nix.
  sm.t3-code-server.enable = true;
  sm.t3-code-server.harnesses = ["pi" "claude-code"];

  programs.git = {
    # Setting this option might override default signing key selection...?
    signing.key = lib.mkForce "61CB737879759A958B6B886626E45D5144EF59EA";
  };

  # Various packages I want my user to have access to
  home.packages = with pkgs; [
  ];

  # Support fontconfig
  fonts.fontconfig.enable = true;

  # Enable GPGAgent
  programs.gpg.enable = true;
  services.gpg-agent = {
    enable = true;
    pinentry.package = pkgs.pinentry-curses;
    grabKeyboardAndMouse = true;
  };

  # config file management
  xdg.enable = true;

  # Enable Lorri.
  services.lorri = {
    enable = true;
    enableNotifications = true;
  };
}
