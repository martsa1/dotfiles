{pkgs, lib, inputs, ...}: rec {
  imports = [
    ../linux_base
  ];

  home.username = "sam";
  home.homeDirectory = "/home/sam";

  sm.ssh.enable = true;

  sm.i3-config = {
    enable = true;
    hostname = "xps-laptop";
    username = home.username;
  };

  # 4K panel (3840x2160, 13.3in, ~332dpi -> DPR ~3.46), so the module's 12.0pt
  # default renders ~55px and reads big. This is what 10 ctrl+- presses landed
  # at (each press = 1 device px = 0.75/DPR pt at this DPR). If it looks off
  # after a switch, nudge in 0.25 steps -- the plausible range is 9.5-10.0
  # depending on whether the DPR snaps to a round value.
  sm.alacritty.fontSize = 9.8;

  # Setup core details for home-manager
  home.stateVersion = "22.05";

  # Wallpaper for the X session. NixOS' desktopManager.wallpaper module runs
  # `feh --bg-scale $HOME/.background-image` automatically for the none+i3
  # session, so we only need the image present at this fixed path. linux_base
  # sets a default image; mkForce overrides it for this machine.
  home.file.".background-image".source = lib.mkForce ../../backgrounds/pexels-kelly-lacy-2538504.jpg;

  home.packages = with pkgs; [
    android-tools
    bitwarden-desktop

    # tartube
    ffmpeg
    kubectl
    openspec
    prusa-slicer
    steam
    t3code
    teams-for-linux
    vlc
    yubioath-flutter
    inputs.omp-nix.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  # Set keyboard layout to gb, disable pesky capslock.
  home.keyboard = {
    layout = "gb";
    options = ["ctrl:nocaps"];
  };

  programs = {
    claude-code = {
      enable = true;
      # claude's Linux sandbox inner script uses `exec 3<&- || exit 126`, which
      # has bash semantics; under zsh the fd-close fails and every sandboxed
      # command dies with a silent exit 126. Pin SHELL to bash for claude only.
      package = pkgs.claude-code.overrideAttrs (old: {
        postFixup = (old.postFixup or "") + ''
          wrapProgram "$out/bin/claude" --set SHELL /run/current-system/sw/bin/bash
        '';
      });
    };

    git = {
      settings = {
        user = {
          name = "Sam Martin-Brown";
          email = lib.mkForce "Nivekkas@gmail.com";
          };
      };

      signing.signByDefault = true;
      # Setting this option might override default signing key selection...?
      signing.key = lib.mkForce "61CB737879759A958B6B886626E45D5144EF59EA";
    };


    gpg = {
      enable = true;
    };

    mullvad-vpn = {
      enable = true;
    };

    uv = {
      enable = true;
    };
  };

  services = {
    gpg-agent = {
      enable = true;
      # Prefer to set this based off the runtime pinentry...?
      # I'd really prefer a GUI pop-up when local, but a curses one when remote?
      # pinentryFlavor = "qt";
      pinentry.package = pkgs.pinentry-all;
    };

    trayscale.enable = true;

  };
}
