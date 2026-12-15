# vim: set filetype=nix ts=2 sw=2 tw=0 et :
{pkgs, lib, config, ...}: {

  imports = [
    ../mac_base
  ];

  sm.aerospace.enable = true;

  # Various packages I want my user to have access to
  home.packages = with pkgs; [
    # _1password-gui  -- Fails detecting it's not installed in the right place...
    # teams -- Fails to store login data for unknown reasons...
    # slack, teams -- installed and kept by Intune into /Applications; a nix copy duplicates them
    # claude-agent-acp
    # cloudflare-warp  # This is the front-end only, needs the server component. Try with homebrew
    ast-grep
    awscli2
    bitwarden-cli
    btop
    claude-code
    cloudflared
    code-cursor
    colima
    cursor-cli
    dbeaver-bin
    devcontainer
    docker
    dust
    flameshot
    gh
    git
    iproute2mac
    jira-cli-go
    openspec
    k9s
    kubectl
    kubernetes-helm
    mongodb-compass
    mongosh
    nmap
    notion-app
    postgresql
    pre-commit
    prek
    redpanda-client
    signal-desktop
    spotify
    ssm-session-manager-plugin
    t3code
    terraform
    terraform-docs
    tree
    uv
    watch
    worktrunk
    yq
    zstd
  ];

  programs = {
    firefox = {
      enable = true;
      package = pkgs.firefox-bin;

      policies = {
        AppAutoUpdate = false;
        BackgroundAppUpdate = false;

        DisablePocket = true;
        DisableTelemetry = true;

        GenerativeAI = {
          Enabled = false;
        };


        # Don't seem to work - but also don't really want to use arbitrary extra flake input
        # # see: https://wiki.nixos.org/wiki/Firefox/en
        # # and: https://mozilla.github.io/policy-templates/#extensionsettings
        # # keys in `ExtensionSettings` are the Extension "GUID", look that up like this:
        # # curl https://addons.mozilla.org/api/v5/addons/addon/{slug}/ | jq '.guid'
        # # where 'slug' is the name from the addons web-page (e.g. ublock-origin or vimium-ff etc.)
        # ExtensionSettings = let
        #   moz = short: "https://addons.mozilla.org/firefox/downloads/latest/${short}/latest.xpi";
        # in {
        #   "{7c4c19b9-2441-4942-873e-cb9eeee18a97}" = {
        #     install_url = moz "push-security";
        #     installation_mode = "force_installed";
        #   };
        #
        #   "uBlock0@raymondhill.net" = {
        #     install_url = moz "ublock-origin";
        #     installation_mode = "force_installed";
        #   };
        #
        #   "{b743f56d-1cc1-4048-8ba6-f9c2ab7aa54d}" = {
        #     install_url = moz "dracula-dark-colorscheme";
        #     installation_mode = "force_installed";
        #   };
        #
        #   "@testpiolot-containers" = {
        #     install_url = moz "multi-account-containers";
        #     installation_mode = "force_installed";
        #   };
        #
        #   "addon@darkreader.org" = {
        #     install_url = moz "darkreader";
        #     installation_mode = "force_installed";
        #   };
        #
        #   "treestyletab@piro.sakura.ne.jp" = {
        #     install_url = moz "tree-style-tab";
        #     installation_mode = "force_installed";
        #   };
        #
        #   "{d7742d87-e61d-4b78-b8a1-b469842139fa}" = {
        #     install_url = moz "vimium-ff";
        #     installation_mode = "force_installed";
        #   };
        # };
      };

      profiles.default = {
        search = {
          force = true;
          default = "ddg";
          privateDefault = "ddg";
        };

        # extensions.autoDisableScopes = 0;  # enable extensions by default
      };
    };

    git = {
      settings = {
        user.name = lib.mkForce "Sam Martin-Brown";
        user.email = lib.mkForce "samuel.martin-brown@watchtowr.com";
        user.signingKey = lib.mkForce "39910AEC07E0F211";

        # signing.signByDefault = true;

        # includes = [
        #   {
        #     path = "/Users/samuel/.config/git/config_work";
        #     condition = null;
        #   }
        #   # "~/.config/git/config_work"
        # ];

        # ignores = [
        #   "tags"
        #   "shell.nix"
        #   "flake.nix"
        # ];


        # extraConfig = {
        #   merge = {
        #     tool = "meld";
        #   };
        # };
      };
    };

    # `open -a` so extra args pass through, e.g. `ff https://example.com`.
    zsh.shellAliases = let
      hmApps = "${config.home.homeDirectory}/Applications/Home Manager Apps";
    in {
      ff = "open -a '${hmApps}/Firefox.app'";
      signal = "open -a '${hmApps}/Signal.app'";
      spotify = "open -a '${hmApps}/Spotify.app'";
      notion = "open -a '${hmApps}/Notion.app'";
      compass = "open -a '${hmApps}/MongoDB Compass.app'";
      # `-app` where the bare name is already a CLI on PATH.
      dbeaver-app = "open -a '${hmApps}/dbeaver.app'";
      t3-app = "open -a '${hmApps}/T3 Code (Beta).app'";
      claude-app = "open -a /Applications/Claude.app";
      vpn = "open -a /Applications/Tunnelblick.app";
      slack = "open -a /Applications/Slack.app";
      teams = "open -a '/Applications/Microsoft Teams.app'";
    };

    granted = {
      enable = true;
      enableZshIntegration = true;
    };

    ssh = {
      enable = true;
      enableDefaultConfig = false;
      settings = {
        "*" = {
          identitiesOnly = true;
          forwardAgent = false;
          # Keys land in the agent on first use: replaces the per-shell
          # `ssh-add` the old dotfiles/zsh/ssh_agent.zsh script did (the
          # script went away with the sm.zsh migration).
          addKeysToAgent = "yes";
          hashKnownHosts = false;
          userKnownHostsFile = "~/.ssh/known_hosts";
          controlMaster = "no";
          controlPersist = "no";
        };
        # "github.com" = {
        #   identityFile = "~/.ssh/id_rsa.github";
        #   user = "git";
        # };
        "git.home" = {
          identityFile = "~/.ssh/id_rsa.github";
          user = "gitea";
        };
      };
      includes = ["config_work"];
    };
  };

  services = {
    # TODO: Can I add support for mac flameshot service similar to Linux?
    # flameshot = {
    #   enable = true;
    # };
  };

  nixpkgs.config = {
    allowUnfree = true;
  };

  # Setup core details for home-manager
  home.username = "samuel";
  home.homeDirectory = "/Users/samuel";

  home.file = {
    # Attempt to configure the GPG agent...
    ".gnupg/gpg-agent.conf" = {
      text = ''
        allow-loopback-pinentry
        pinentry-program "${pkgs.pinentry-curses}/bin/pinentry-curses"
      '';
    };
  };


}
