# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  config,
  pkgs,
  ...
}: {
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix

    # Various containers.
    ./baby-buddy.nix
    ./gitea.nix
    ./home-assistant.nix
    ./metube.nix
    ./step-ca.nix
    ./traefik.nix
  ];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.efi.efiSysMountPoint = "/boot/efi";

  # Mounted file-systems  (Uses NFSv4)
  fileSystems."/media/Multimedia" = {
    device = "nas.home:Multimedia";
    fsType = "nfs4";
    options = [
      "rsize=1048576"
      "wsize=1048576"
      "x-systemd.automount"
      "noauto"
      "x-systemd.idle-timeout=600"
      "users"
    ];
    noCheck = true;
  };

  # Use modern kernel
  #boot.kernelPackages = pkgs.linuxKernel.packages.<some_version>

  # Add home lan rootCA
  security.pki = {
    certificateFiles = [
      ../../certs/home-lan-rootCA.pem
    ];
  };

  # Configure not to suspend when the lid is closed
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchDocked = "ignore";
    HandleLidSwitchExternalPower = "ignore";
  };

  networking.hostName = "laptop-server"; # Define your hostname.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Enable networking
  networking.networkmanager.enable = true;

  # Seems to be not a nixos thing, but a fault in using NetworkManager, see
  # https://github.com/NixOS/nixpkgs/issues/180175
  systemd.services.NetworkManager-wait-online.enable = false;

  # Set your time zone.
  time.timeZone = "Europe/London";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_GB.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ALL = "en_GB.UTF-8"; # This overrides all other LC_* settings.
  };

  # Configure keymap in X11
  services.xserver = {
    xkb = {
      layout = "gb";
      variant = "";
    };
  };

  # Configure console keymap
  console.keyMap = "uk";

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users = {
    users = {
      sam = {
        createHome = true;
        description = "Sam";
        extraGroups = ["networkmanager" "wheel" "docker"];
        group = "users";
        home = "/home/sam";
        isNormalUser = true;
        shell = pkgs.zsh;
        # Keep the user manager running at boot so the t3 service starts
        # without an active login session.
        linger = true;
      };
    };
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    #  vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
    #  wget
    neovim
    tmux
  ];

  # Enable ZSH.
  programs.zsh = {
    enable = true;
  };

  security.sudo.extraConfig = "Defaults pwfeedback";

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:

  # Enable the OpenSSH daemon.
  services.openssh.enable = true;

  # Enable docker server.
  virtualisation = {
    podman = {
      enable = true;
      dockerCompat = true;
    };
    oci-containers = {
      backend = "podman";
    };
  };

  # Enable Tailscale
  services.tailscale = {
    # Fucks with DNS... irritating!
    enable = false;
  };

  # Open ports in the firewall.
  networking.firewall.allowedTCPPorts = [
    53
    443
    8443
    22
    8123
    8097 # temp...
    3773 # t3 remote server
  ];
  # networking.firewall.allowedUDPPorts = [ ... ];
  networking.firewall = {
    enable = true;
    checkReversePath = "loose"; # Needed by tailscale
  };

  # Nix settings
  nix = {
    # package = pkgs.nixFlakes;
    extraOptions = ''
      experimental-features = nix-command flakes
    '';

    settings = {
      substituters = [
        "https://nix-community.cachix.org"
      ];
      trusted-public-keys = [
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      ];
    };
  };

  # --- k3s cluster (laptop-server joins k1 as an agent) ---------------------
  # Join token is decrypted at activation by sops-nix from secrets/secrets.yaml.
  # The sm.k3s module lives in modules/nixos and is auto-injected by mkNixos.
  sops.age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
  sops.secrets.k3s_token = {
    sopsFile = ../../secrets/secrets.yaml;
    restartUnits = ["k3s.service"];
  };

  sm.k3s = {
    enable = true;
    role = "agent";
    tokenFile = config.sops.secrets.k3s_token.path;
    extraFlags = ["--node-ip=172.16.1.3"];
  };

  # NFS client for the csi-driver-nfs storage class (nas.home volumes).
  sm.nfs.enable = true;

  # Pull-based deploy: comin rebuilds nixosConfigurations.laptop-server when main
  # changes (brings laptop-server under the same GitOps flow as k1).
  sm.comin.enable = true;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leavecatenate(variables, "bootdev", bootdev)
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "22.05"; # Did you read the comment?
}
