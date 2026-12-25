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

  # Standalone HM eval needs its own unfree gate (the NixOS
  # configuration.nix setting doesn't apply to mkHome evals).
  nixpkgs.config.allowUnfree = true;
  home.stateVersion = "22.05";

  imports = [
    # Pull in common setup.
    ../common

    # N.B. Can't import linux base as that has a bunch of GUI stuff in it I
    # don't want on the server.
  ];

  # T3 Code remote server (modules/home-manager/t3-code-server.nix). The
  # matching firewall port is opened in configuration.nix.
  sm.t3-code-server.enable = true;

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
