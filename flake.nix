{
  description = "Home Manager configuration of sam";

  inputs = {
    # Specify the source of Home Manager and Nixpkgs.
    # nixpkgs.url = "github:nixos/nixpkgs/master";
    nixpkgs.url = "github:nixos/nixpkgs/e77a0053d89cb474ca65891462d1beca750ced52";
    # nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    # nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable-small";

    # GitOps pull-based deployment (runs on each host)
    comin = {
      url = "github:nlewo/comin";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.treefmt-nix.follows = "treefmt-nix";
    };

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
    };

    flake-utils = {
      url = "github:numtide/flake-utils";
      inputs.systems.follows = "systems";
    };

    # Shared utility inputs — pinned once here and followed by everything that
    # uses them, so the lock keeps a single node for each instead of spawning
    # nixpkgs_2 / systems_2 / treefmt-nix_2 duplicates.
    systems.url = "github:nix-systems/default";

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # tmux plugin not in nixpkgs; packaged inline in modules/home-manager/tmux.nix
    tmux-claude-hatch = {
      url = "github:craftzdog/tmux-claude-hatch";
      flake = false;
    };

    # Declarative homebrew setup
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Encrypted secrets (age) committed to the repo; hosts decrypt from their
    # SSH host keys. Used for the k3s join token and future secrets.
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-homebrew = {
      url = "github:zhaofengli/nix-homebrew";
    };

    nix-darwin = {
      url = "github:lnl7/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    neovim-nightly-overlay = {
      url = "github:nix-community/neovim-nightly-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };

    nixgl = {
      url = "github:guibou/nixGL";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
    };

    pulseaudio-listener = {
      url = "github:martsa1/pulseaudio-source-listener";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.systems.follows = "systems";
      inputs.treefmt-nix.follows = "treefmt-nix";
    };

    omp-nix = {
      url = "github:yuxqiu/omp-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Zsh plugins not packaged in nixpkgs, loaded via programs.zsh.plugins
    # in modules/home-manager/zsh.nix. flake = false: plain repo checkouts,
    # pinned by the lock and bumpable with scripts/bump-flake-lock.
    zsh-auto-notify = {
      url = "github:MichaelAquilina/zsh-auto-notify";
      flake = false;
    };

    zsh-pip-completion = {
      url = "github:srijanshetty/zsh-pip-completion";
      flake = false;
    };
  };

  outputs = {
    self,
    comin,
    flake-utils,
    home-manager,
    homebrew-cask,
    homebrew-core,
    nix-darwin,
    nix-homebrew,
    nixgl,
    nixpkgs,
    pulseaudio-listener,
    omp-nix,
    zsh-auto-notify,
    zsh-pip-completion,
    ...
  } @ inputs: let
    inherit (self) outputs;

    # Build a NixOS system, auto-injecting every module in `nixosModules` plus
    # sops-nix, so hosts opt in via `sm.<name>.enable = true` with no per-host
    # import line. `modules` here carries host-specific extras (home-manager, comin).
    mkNixos = modules:
      nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = { inherit inputs; };
        modules =
          modules
          ++ builtins.attrValues self.nixosModules
          ++ [
            inputs.sops-nix.nixosModules.sops
            inputs.comin.nixosModules.comin
          ];
      };

    # Build a home-manager configuration, auto-injecting every module in
    # `homeModules`, so machines opt in via `sm.<name>.enable = true` with no
    # per-machine import line (the mirror of `mkNixos` above). `modules` here
    # carries machine-specific extras only. Note that an injected module must
    # NOT also be imported by a machine: `homeModules` values are functions
    # rather than paths, so the module system cannot dedupe them and a second
    # reference fails with "The option `sm.<name>.enable' ... is already
    # declared".
    mkHome = system: modules:
      home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.${system};
        modules = [
          # Standalone evals (manual `home-manager switch`) supply their own
          # nixpkgs settings: under the NixOS module (useGlobalPkgs) these
          # come from the system config and are forbidden in user configs —
          # mkHome only builds standalone configs, so they belong here.
          {
            nixpkgs.overlays = outputs.overlays;
            nixpkgs.config.allowUnfree = true;
          }
        ] ++ modules ++ builtins.attrValues self.homeModules;
        extraSpecialArgs = {inherit inputs outputs;};
      };
  in {
    overlays = [
      # inputs.neovim-nightly-overlay.overlays.default
      inputs.nixgl.overlay

      (final: prev: {
        dunst-dracula-theme = prev.callPackage ./pkgs/dunst-dracula-theme {};
        # gtk-dracula-icons = prev.callPackage ./pkgs/gtk-dracula-icons {};
        i3-config = prev.callPackage ./pkgs/i3-config {};
        polybar-launcher = prev.callPackage ./pkgs/polybar-launcher {};
        polybar-mute = prev.callPackage ./pkgs/polybar-mute {};
        polybar-spotify = prev.callPackage ./pkgs/polybar-spotify {};
        rofi-dracula-theme = prev.callPackage ./pkgs/rofi-dracula-theme {};

        # Drop once nixpkgs ships >= 7.46.0: Notion refuses to start on older builds (NixOS/nixpkgs#594024).
        notion-app = prev.notion-app.overrideAttrs (finalAttrs: _: {
          version = "7.46.0";
          src = prev.fetchurl {
            url = "https://desktop-release.notion-static.com/Notion-arm64-${finalAttrs.version}.zip";
            hash = "sha512-SdiKgVhJnvynx6eu6vSBAWY8Pi1TSOL8AsKUlEC6VtlmGha4ZRaTQC+oo59kWk3i9caZsLnDYRyzFz1Yr6yTPg==";
          };
        });
      })
    ];

    # Home-manager configs. mkHome auto-injects all `homeModules` and supplies
    # `extraSpecialArgs`; the list passed here is machine-specific extras only.
    homeConfigurations = {
      "sam@fswbsk088" = mkHome "x86_64-linux" [./machines/sm-fswbsk088/default.nix];

      "sam@laptop-server" = mkHome "x86_64-linux" [./machines/laptop-server/default.nix];

      "samuel@samuel-mac" = mkHome "aarch64-darwin" [
        ({
          nixpkgs.overlays = outputs.overlays;
        })

        ./machines/mac_dev/default.nix
      ];

      "sam@xps-laptop" = mkHome "x86_64-linux" [./machines/xps_laptop/default.nix];

      "sam@k1" = mkHome "x86_64-linux" [./machines/k1/default.nix];
    };

    # Custom home-manager modules
    homeModules = import ./modules/home-manager;

    # Custom NixOS modules (auto-injected into every host via mkNixos)
    nixosModules = import ./modules/nixos;

    # NixOS configs. mkNixos auto-injects all `nixosModules` + sops-nix; the
    # list passed here is host-specific extras only.
    nixosConfigurations = {
      laptop-server = mkNixos [
        ./machines/laptop-server/configuration.nix
        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          # Manage sam's home through the NixOS module so comin deploys user
          # config too (retires manual `home-manager switch` on the host).
          home-manager.users.sam = import ./machines/laptop-server/default.nix;
          # mkHome injects homeModules via homeManagerConfiguration; the NixOS
          # module path needs the equivalent — common/default.nix enables
          # sm.alacritty / sm.zsh, which only exist as injected modules.
          home-manager.sharedModules = builtins.attrValues self.homeModules;
          home-manager.extraSpecialArgs = { inherit inputs outputs; };
        }
      ];

      xps-laptop = mkNixos [
        ./machines/xps_laptop/configuration.nix
        # home-manager.nixosModules.home-manager
        # {
        #   home-manager.useGlobalPkgs = true;
        #   home-manager.useUserPackages = true;
        # }
      ];

      k1 = mkNixos [
        ./machines/k1/configuration.nix
        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
        }
      ];
    };

    darwinConfigurations =  {
      "samuel-mac" = nix-darwin.lib.darwinSystem {
        system = "aarch64-darwin";
        specialArgs = { inherit inputs outputs; };

        modules = [
          nix-homebrew.darwinModules.nix-homebrew
          ./machines/mac_dev/homebrew.nix
          ./machines/mac_dev/configuration.nix
        ];
      };
    };

    # packages = {
    #   ${curSystem} = nixpkgs.legacyPackages.${curSystem};
    # };
  };
}
