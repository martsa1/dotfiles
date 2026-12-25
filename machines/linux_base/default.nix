# vim: set filetype=nix ts=2 sw=2 tw=0 et :
{
  config,
  pkgs,
  inputs,
  ...
}: {
  imports = [
    # Pull in common setup.
    ../common
  ];

  # Various packages I want my user to have access to
  home.packages = with pkgs; [
    #yubioath-desktop
    bitwarden-cli
    brightnessctl
    btop # Not in common because its broken on mac.
    discord
    dracula-theme # Not in common!
    feh
    firefox-devedition
    gthumb
    i3
    kdePackages.okular
    killall
    lua-language-server
    mate-polkit # polkit auth agent: GUI password prompts for privileged actions
    mupdf
    numlockx # enable numlock at session start (see startup.i3)
    pavucontrol
    peek
    playerctl
    prusa-slicer
    scrot
    shellcheck
    signal-desktop
    spotify
    xclip
    xautolock # auto-lock launcher; see dotfiles/i3/scripts/lock.sh
    thunar
    thunar-archive-plugin
    thunar-volman
    xfconf
    xev
    xkill
    xprop
    xrandr
    yubikey-manager
    yubioath-flutter
    zenity

    # My packages:
    dunst-dracula-theme
    # i3-config
    polybar-launcher
    polybar-mute
    polybar-spotify
    inputs.pulseaudio-listener.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  # Support fontconfig
  fonts.fontconfig.enable = true;

  # Set system theme
  gtk = {
    enable = true;
    iconTheme = {
      package = pkgs.dracula-theme;
      name = "dracula";
      #package = pkgs.arc-icon-theme;
      #name = "Arc";
    };

    theme = {
      #package = pkgs.arc-theme;
      #name = "Arc-Dark";
      package = pkgs.dracula-theme;
      name = "Dracula";
    };

    # Keep GTK4 using the same Dracula theme as GTK3 (locks in legacy default).
    gtk4.theme = config.gtk.theme;

    gtk2.extraConfig = ''
      gtk-cursor-theme-name="Dracula-cursors"
      gtk-cursor-theme-size=0
      gtk-button-images=0
      gtk-menu-images=0
      gtk-enable-event-sounds=1
      gtk-enable-input-feedback-sounds=1
      gtk-xft-antialias=1
      gtk-xft-hinting=1
      gtk-xft-hintstyle="hintslight"
      gtk-xft-rgba="rgb"
    '';

    gtk3.extraConfig = {
      gtk-button-images = 0;
      gtk-cursor-theme-name = "Dracula-cursors";
      gtk-enable-event-sounds = 1;
      gtk-enable-input-feedback-sounds = 1;
      gtk-menu-images = 0;
      gtk-xft-antialias = 1;
      gtk-xft-hinting = 1;
      gtk-xft-hintstyle = "hintslight";
      gtk-xft-rgba = "rgb";
    };
  };
  home.pointerCursor = {
    enable = true;
    package = pkgs.dracula-theme;
    name = "Dracula-cursors";
    x11.enable = true;
    gtk.enable = true;
  };

  qt = {
    enable = true;
    platformTheme.name = "gtk3";
  };

  # Setup notifications
  services.dunst = {
    enable = true;
    iconTheme = {
      package = pkgs.arc-icon-theme;
      name = "Arc";
    };
  };

  # Rofi and its adjacent tooling live in the sm.rofi home-manager module.
  sm.rofi.enable = true;

  # RBW - bitwarden CLI client. Config (incl. account email) is deliberately
  # not managed here — it lives in ~/.config/rbw/config.json, set per-machine
  # via `rbw config set email <address>` (and optionally `pinentry`), so no
  # personal data lands in this repo.
  programs.rbw = {
    enable = true;
  };

  # Playerctl support
  services.playerctld.enable = true;

  # Polybar
  services.polybar = {
    enable = true;
    config = ../../dotfiles/polybar/config;
    package = pkgs.polybarFull.override {
      i3Support = true;
    };
    script = ''
      set -x

      export HOME=/home/sam
      export DISPLAY=:0
      # export PATH=$HOME/.nix-profile/bin

      # polybar.service is wanted by tray.target, which is reached before i3
      # has created its IPC socket. Without this wait, polybar's internal/i3
      # module gets disabled at first start ("Could not find i3 socket: i3
      # --get-socketpath failed with exit code 1") and the bar comes up broken
      # until a manual `systemctl --user restart polybar`. It never self-heals
      # because polybar stays alive, so Restart=on-failure never fires.
      i3_socket=""
      for _ in $(seq 1 50); do
        i3_socket=$(${pkgs.i3}/bin/i3 --get-socketpath 2>/dev/null) && [ -n "$i3_socket" ] && break
        sleep 0.2
      done
      export I3SOCK="$i3_socket"

      . /home/sam/.nix-profile/etc/profile.d/hm-session-vars.sh
      export PATH="${pkgs.ripgrep.outPath}/bin:$PATH"
      export PATH="${pkgs.xrandr.outPath}/bin:$PATH"
      export PATH="${pkgs.coreutils.outPath}/bin:$PATH"

      echo $PATH
      xrandr_out=$(xrandr)
      secondaries=$(echo "$xrandr_out" | rg connected | rg -v 'disconnected|primary' | cut -d ' ' -f 1)
      primary=$(echo "$xrandr_out" | rg 'connected.*primary' | cut -f 1 -d ' ')

      for mon in $secondaries; do
        MONITOR=$mon polybar --config="$HOME/.config/polybar/config.ini" --reload secondary &
      done

      MONITOR=$primary polybar --config="$HOME/.config/polybar/config.ini" --reload primary &
    '';
  };

  # autorandr
  programs.autorandr = {
    enable = true;
  };
  services.autorandr = {
    enable = true;
  };

  # HM's xsession module auto-generates an xplugd service (to re-run setxkbmap on
  # keyboard hotplug) with a hardcoded callback script. Override only its
  # ExecStart to also re-apply the autorandr profile when a display changes
  # (dock/undock). xplugd runs in the user session where DISPLAY is set, so
  # autorandr can actually apply the profile — unlike the NixOS udev path, which
  # starts a root service with no display.
  systemd.user.services.xplugd.Service.ExecStart =
    pkgs.lib.mkForce
    (let
      xplugrc = pkgs.writeShellScript "xplugrc" ''
        case "$1,$3" in
          keyboard,connected)
            systemctl --user restart setxkbmap.service
            ;;
          display,*)
            ${pkgs.autorandr}/bin/autorandr --change --default default
            ;;
        esac
      '';
    in "${pkgs.xplugd}/bin/xplugd ${xplugrc}");

  # Enable GPGAgent
  programs.gpg.enable = true;
  # Start gnome-keyring in the session — provides org.freedesktop.secrets
  # (the T3 desktop app's connection catalog lives there) plus the ssh
  # secrets component. PAM unlock-at-login is wired per-machine on the
  # NixOS side (security.pam.services.<dm>.enableGnomeKeyring).
  services.gnome-keyring.enable = true;

  services.gpg-agent = {
    enable = true;
    #pinentryFlavor = "qt";
    grabKeyboardAndMouse = true;
  };

  # Setup z-lua
  programs.z-lua = {
    enable = true;
    enableBashIntegration = false;
    enableZshIntegration = true;
    enableFishIntegration = false;
  };

  # Udiskie daemon
  services.udiskie = {
    enable = true;
    tray = "always";
  };

  # Power Alert daemon
  services.poweralertd.enable = true;

  # Screen clipping
  services.flameshot.enable = true;

  # On linux systems, I tend to like to use meld for merge conflicts.

  # File setup for various RC/Config files etc.
  home.file = {
    ".background-image".source = ../../backgrounds/pexels-pixabay-220072.jpg;

    # Seems unecessary nowadays..?
    # ".themes/Dracula".source = "${pkgs.dracula-theme.outPath}/share/themes/Dracula";
    # ".icons/Dracula-cursors".source = "${pkgs.dracula-theme.outPath}/share/icons/Dracula-cursors";
    # ".icons/Dracula-cursors".source = "${pkgs.dracula-icon-theme.outPath}/share/icons/Dracula-cursors";
    # ".icons/Dracula".source = "${pkgs.gtk-dracula-icons}/Dracula";
    # ".icons/Dracula".source = "${pkgs.dracula-icon-theme}/Dracula";
  };

  # Ensure home-manager honours nixpkgs config
  nixpkgs.config = import ../../config.nix;

  # config file management
  xdg.enable = true;
  xdg.configFile = {
    "nixpkgs/config.nix".source = ../../config.nix;
    # lock.sh is referenced by the i3 xautolock startup line; deploying it via
    # HM gives it a stable path on every host, regardless of where the flake
    # repo is checked out.
    "i3/scripts/lock.sh".source = ../../dotfiles/i3/scripts/lock.sh;
    # "i3/config".source = "${pkgs.i3-config}/config";
    # "i3/config".onChange = "${pkgs.i3}/bin/i3-msg -s /run/user/1000/i3/ipc-socket.* restart && systemctl --user restart polybar";

    "dunst/dunstrc".source = "${pkgs.dunst-dracula-theme}/dunstrc";
  };

  # Attempt to sort out x Session.
  xsession.enable = true;
  xsession.windowManager.command = "i3";

  # Enable Lorri.
  services.lorri = {
    enable = true;
    enableNotifications = true;
  };
}
