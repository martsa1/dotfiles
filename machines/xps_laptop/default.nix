{pkgs, lib, inputs, ...}: rec {
  imports = [
    ../linux_base
  ];

  home.username = "sam";
  home.homeDirectory = "/home/sam";

  sm.ssh.enable = true;

  # pi coding agent: declarative config + kernel-enforced sandbox
  # (@erichll/pi-sandbox, the same sandbox-runtime as Claude Code) + sub-agents
  # inside the boundary. The network allowlist is the module default — the
  # seven domains ported from ~/.claude/settings.json.
  sm.pi.enable = true;
  sm.pi.extensions.subagents.allowedNativeAgents = [
    "worker"
    "reviewer"
  ];

  sm.i3-config = {
    enable = true;
    hostname = "xps-laptop";
    username = home.username;
  };

  # X runs this 4K panel (13.3in) forced to 1920x1080 via the displayManager
  # setupCommand, so effective DPI is ~165 and each ctrl+/- press moves
  # 72/165 = 0.44pt. 7.35 = the module's old 3.0pt mistake plus the 10 presses
  # needed to fix it, measured live (a fresh 3.0pt window next to the tuned one
  # gave pitch ratio 21/9 = 2.33 -> 7.0-7.3pt, confirming the arithmetic).
  # Numbers look small next to other machines' 12.0 -- that's the low-res mode
  # on a dense panel, not a typo. Nudge in 0.25 steps if it needs tuning.
  sm.alacritty.fontSize = 7.35;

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
    gh
    kubectl
    openspec
    pi-coding-agent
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
      # Fixed upstream in claude-code 2.1.336 (present through 2.1.335); still
      # needed here because nixos-unstable hasn't carried 2.1.336 yet. Remove
      # this override once the pin crosses that version.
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
