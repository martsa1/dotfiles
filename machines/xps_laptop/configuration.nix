# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  pkgs,
  ...
}: {
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    ./packages.nix
  ];

  # Default to latest kernel
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.efi.efiSysMountPoint = "/boot/efi";

  # systemd-boot renders a text console (no font file), so this is the lever for
  # menu size on the high-DPI panel. "0" = 80x25 (largest glyphs). Flip to "1" or
  # "max" if you'd prefer smaller text once you see it.
  boot.loader.systemd-boot.consoleMode = "0";

  # NixOS 26.11 injects `lsm=landlock,yama,bpf` via the security.lsm module
  # default, which excludes the lockdown LSM. Kernel >= 7.3 now builds the
  # lockdown LSM, and with no locked_down hook registered,
  # security_locked_down() denies hibernation: /sys/power/disk reports
  # [disabled], `systemctl hibernate` fails with "not configured or
  # configuration is not supported by kernel" (silent EPERM even as root).
  # Kernel 7.2.9 didn't build the LSM at all, which is why this only broke
  # with the 2026-11-17 generation. Adding "lockdown" here re-registers the
  # hook (at level none — Secure Boot is off) and restores hibernation. The
  # module still appends "bpf" last on its own.
  security.lsm = [ "lockdown" ];

  # Add home lan rootCA
  security.pki = {
    certificateFiles = [
      ../../certs/home-lan-rootCA.pem
    ];
  };

  # Setup keyfile
  boot.initrd.secrets = {
    "/crypto_keyfile.bin" = null;
  };

  # Enable swap on luks
  boot.initrd.luks.devices."luks-44387a08-414f-4699-9086-b8a4a3972a7f".device = "/dev/disk/by-uuid/44387a08-414f-4699-9086-b8a4a3972a7f";
  boot.initrd.luks.devices."luks-44387a08-414f-4699-9086-b8a4a3972a7f".keyFile = "/crypto_keyfile.bin";

  # Resume from hibernation using the (decrypted) swap partition. The UUID is
  # that of the LUKS-mapped device, not the container (see swapDevices in
  # hardware-configuration.nix).
  boot.resumeDevice = "/dev/disk/by-uuid/4d9e46f0-ca8c-40b8-96d5-f2a93aed6ff9";

  # Enable TRIM for SSD maintenance
  services.fstrim.enable = true;

  networking.hostName = "xps-laptop"; # Define your hostname.
  programs.nm-applet.enable = true; # Enable the nm-applet for NetworkManager
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Enable networking
  networking.networkmanager.enable = true;

  # Set your time zone.
  time.timeZone = "Europe/London";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_GB.UTF-8";
  # i18n.defaultLocale = "en_GB.utf8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_GB.UTF-8";
    LC_IDENTIFICATION = "en_GB.UTF-8";
    LC_MEASUREMENT = "en_GB.UTF-8";
    LC_MONETARY = "en_GB.UTF-8";
    LC_NAME = "en_GB.UTF-8";
    LC_NUMERIC = "en_GB.UTF-8";
    LC_PAPER = "en_GB.UTF-8";
    LC_TELEPHONE = "en_GB.UTF-8";
    LC_TIME = "en_GB.UTF-8";
  };

  console = {
    keyMap = "uk";
  };

  # Enable the X11 windowing system.
  services.xserver = {
    enable = true;
    xkb = {
      options = "ctrl:nocaps";
      layout = "gb";
    };

    # Enable Intel Proprietary Drivers.
    # videoDrivers = [ "intel" ];

    # Enable touchpad support.
    synaptics.enable = false;

    # Enable i3
    windowManager.i3.enable = true;

    # Try disabling Desktop management
    displayManager = {
      lightdm = {
        enable = true;
        greeters.slick.enable = true;
        greeters.gtk.enable = false;
        greeters.pantheon.enable = false;
        greeters.mini.enable = false;
        greeters.tiny.enable = false;
        # background = /home/sam/.config/home-manager/backgrounds/pexels-kelly-lacy-2538504.jpg;
        background = ../../backgrounds/pexels-kelly-lacy-2538504.jpg;
      };
      startx.enable = false;
      # ly.enable = true;

      # Force the built-in panel to 1920x1080 once, right after X starts. Runs
      # before the lightdm greeter, and since lightdm shares one X server between
      # greeter and session, the mode carries into i3 too. If 1920x1080 isn't a
      # mode your panel exposes (common on 16:10 panels), run `xrandr` and swap
      # the value below for one it lists (e.g. 1920x1200).
      setupCommands = ''
        ${pkgs.xrandr}/bin/xrandr --output "$(${pkgs.xrandr}/bin/xrandr --current | ${pkgs.gawk}/bin/awk '/ connected/ {print $1; exit}')" --mode 1920x1080 || true
      '';
    };
    desktopManager.wallpaper.mode = "scale";
  };
  services.displayManager.defaultSession = "none+i3";

  # xdg-desktop-portal: flameshot >= 14 captures through the Screenshot portal
  # and fails with "Could not locate the org.freedesktop.portal.Desktop
  # service" when no portal backend is installed. gtk is the standard backend
  # for standalone WMs; "*" keeps pre-1.17 backend-selection behaviour.
  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    config.common.default = "*";
  };

  services.earlyoom.enable = true;

  # Unlock the user keyring at login (org.freedesktop.secrets): the T3
  # desktop app stores its connection catalog there — without it, pairing a
  # new environment fails with "Desktop secure storage is unavailable".
  security.pam.services.lightdm.enableGnomeKeyring = true;

  security.sudo.extraConfig = "Defaults pwfeedback";

  # Enable touchpad support (enabled default in most desktopManager).
  services.libinput = {
    enable = true;
    touchpad = {
      clickMethod = "clickfinger";
      middleEmulation = true;
      naturalScrolling = false;
      scrollMethod = "twofinger";
      tapping = true;
    };
  };

  # Enable CUPS to print documents.
  services.printing = {
    enable = true;
    drivers = [pkgs.gutenprint pkgs.gutenprintBin];
  };

  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # If you want to use JACK applications, uncomment this
    #jack.enable = true;

    # use the example session manager (no others are packaged yet so this is enabled by default,
    # no need to redefine it in your config for now)
    #media-session.enable = true;
  };

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.sam = {
    isNormalUser = true;
    description = "Sam Martin-Brown";
    extraGroups = [
      "libvirtd"
      "wheel"
      "networkmanager"
      "adbusers"
      "docker"
    ];
    shell = pkgs.zsh;
  };
  nix.settings.trusted-users = [ "sam" ];

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  # environment.systemPackages = [] # See packages.nix imported at top;

  programs.steam = {
    enable = true;
    # remotePlay.openFirewall = true; # Open ports in the firewall for Steam Remote Play
    # dedicatedServer.openFirewall = true; # Open ports in the firewall for Source Dedicated Server
    # localNetworkGameTransfers.openFirewall = true; # Open ports in the firewall for Steam Local Network Game Transfers
  };

  # Enable ZSH.
  programs.zsh = {
    enable = true;
  };

  # Setup Fonts.
  fonts = {
    fontDir.enable = true;
    packages = with pkgs; [
      # (nerdfonts.override {fonts = ["FiraCode" "FiraMono" "Noto"];})
      nerd-fonts.fira-mono
      nerd-fonts.fira-code
      fira
      nerd-fonts.noto
    ];
  };

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:

  services.mullvad-vpn = {
    enable = true;
  };

  # Enable the OpenSSH daemon.
  services.openssh = {
    enable = true;
    settings = {
      X11Forwarding = true;
    };
    allowSFTP = true;
  };

  # Enable Tailscale
  services.tailscale = {
    enable = true;
    useRoutingFeatures = "client";
  };

  # Setup access to yubikey
  services.udev.packages = [
    pkgs.yubikey-personalization
    pkgs.libu2f-host

    # pkgs.android-udev-rules
  ];
  services.pcscd.enable = true;

  # Enables Upower, which can act on battery levels.
  services.upower = {
    enable = true;
    criticalPowerAction = "HybridSleep";
  };

  # Firmware update server
  services.fwupd = {
    enable = true;
  };

  # Allow various tools to save their settings etc.
  programs.dconf.enable = true;

  # GVFS userspace virtual file system
  services.gvfs.enable = true;

  # picom (fomerly compton) - compositor
  services.picom = {
    enable = true;
    fade = true;
    fadeDelta = 10;
    vSync = true;
  };

  # Mounted file-systems  (Uses NFSv4)
  fileSystems."/media/Multimedia" = {
    device = "nas.home:Multimedia";
    fsType = "nfs4";
    options = ["rsize=1048576" "wsize=1048576" "x-systemd.automount" "noauto" "x-systemd.idle-timeout=600"];
  };

  # Thumbnail service
  services.tumbler.enable = true;

  # Enable docker daemon
  virtualisation.docker.enable = true;

  # Setup virtualisation via KVM + Libvirt.
  virtualisation.libvirtd.enable = true;
  # Tweak KVM settings for macOS guests
  environment.etc = {
    "modprobe.d/kvm.conf" = {
      text = ''
        # KVM tweaks to support macOS VM guests.
        options kvm_intel nested=1
        options kvm_intel emulate_invalid_guest_state=0
        options kvm ignore_msrs=1 report_ignored_msrs=0
      '';
    };
  };

  # TODO: switch the firewall to the nftables backend (networking.nftables.enable = true, extraCommands -> extraInputRules, then test docker/k3s/tailscale/mullvad).
  # Open ports in the firewall.
  networking.firewall.allowedTCPPorts = [
    8000
  ];

  # T3 Code's desktop server (mobile app pairing). The server binds
  # 0.0.0.0:3773; this admits it only from the home LAN subnet, on any
  # interface (wifi or ethernet). Device pairing (t3 pair QR) is the auth,
  # and the server speaks plain HTTP — keep the scope tight.
  # extraCommands is iptables-backend-only, which is this host's backend
  # (no networking.nftables.enable / services.firewalld here).
  networking.firewall.extraCommands = ''
    iptables -A nixos-fw -p tcp --dport 3773 -s 172.16.1.0/24 -j nixos-fw-accept
  '';
  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;

  # Various options for the nix package management tooling
  nix = {
    # Configure NixOS to automatically collect garbage packages etc.
    gc = {
      automatic = true;
      dates = "weekly";
      persistent = true;
      options = "--delete-older-than 60d";
      randomizedDelaySec = "10min";
    };

    optimise = {
      automatic = true;
      dates = ["weekly"];
    };

    package = pkgs.nixVersions.stable;
    extraOptions = ''
      experimental-features = nix-command flakes
    '';
  };

  # pi sandbox host support: /bin/bash symlink (pi-sandbox's broker hardcodes
  # it) + system-path enforcement tools (the sandbox masks $HOME, so
  # home-profile binaries are invisible inside it). Centralized in
  # nixosModules.pi-sandbox-host; flip this one line to opt the host in.
  sm.pi-sandbox-host.enable = true;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "22.05"; # Did you read the comment?
}
