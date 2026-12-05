# vim: set filetype=nix ts=2 sw=2 tw=0 et :
{
  config,
  lib,
  inputs,
  pkgs,
  outputs,
  ...
}:

let
  nvimPythonEnv = pkgs.python3.withPackages (ps: with ps; [
    mypy
    pylsp-mypy
    python-lsp-server
  ]);
in
{
  # No imports for the `sm.*` modules: mkHome injects every `homeModules` entry
  # into each config. tmux defaults to enabled, so a machine opts out with
  # `sm.tmux.enable = false;`.

  nixpkgs.overlays = outputs.overlays ;

  # Alacritty config lives in the sm.alacritty module. Every machine has wanted
  # it so far, so common opts in; opt out per machine with
  # `sm.alacritty.enable = lib.mkForce false;`.
  sm.alacritty.enable = true;

  # Various packages I want my user to have access to
  home.packages = with pkgs; [
    curl
    docker-compose
    fd
    feh
    file
    font-awesome_5
    fira
    imagemagick
    jq
    libnotify
    lsd
    luaformatter
    meld
    nerd-fonts.fira-code
    nerd-fonts.fira-mono
    nerd-fonts.noto
    nil
    nixd
    openmoji-color
    pass
    pstree
    python3
    python3Packages.ipython
    ripgrep
    roboto
    roboto-mono
    source-code-pro
    tldr
    universal-ctags
    vifm
    zplug
  ];

  programs = {
    # Generate ~/.bashrc so HM bash integrations (the direnv hook, already
    # enabled in sm.direnv) land somewhere. claude runs with SHELL=bash to work
    # around its sandbox's zsh incompatibility; the bash snapshot then picks up
    # project .envrc / nix-direnv envs like the zsh one did.
    bash = {
      enable = true;
    };

    zsh = {
      enable = true;
      dotDir = config.home.homeDirectory; # Lock in legacy ~/.zshrc location
      oh-my-zsh.enable = false;
      zplug.enable = true;

      initContent = lib.mkMerge [
        # Try to avoid relying on random system-wide settings...
        (lib.mkBefore ''
          zmodload zsh/zle 2>/dev/null || true
          setopt NO_GLOBAL_RCS
          setopt ZLE
        '')
        # Ensure ZSH setup pulls in my dotfiles stuff...
        ''
          export NIX_PATH=nixpkgs=${pkgs.path}:$NIX_PATH
          if [ -f "$HOME/.config/home-manager/dotfiles/zsh/zshrc" ]; then
            source "$HOME/.config/home-manager/dotfiles/zsh/zshrc"
          fi
        ''
      ];

      envExtra = ''
        if [[ -o login ]]; then
        else
          source "$HOME/.config/home-manager/dotfiles/zsh/envs.zsh"
        fi
      '';
    };

    starship = {
      enable = true;
      # Not the HM default forever: claude runs with SHELL=bash (see bash above)
      # and its prompt must keep rendering there, flagged by the shell module.
      enableBashIntegration = true;
      enableZshIntegration = true;
    };

    neovim = {
      enable = true;
      package = inputs.neovim-nightly-overlay.packages.${pkgs.stdenv.hostPlatform.system}.default;
      extraPackages = with pkgs; [
        bash-language-server
        biome
        clang-tools
        claude-agent-acp
        cmake-language-server
        gcc
        helm-ls
        nixd
        # nvimPythonEnv
        ruff
        rust-analyzer
        tailwindcss-language-server
        ty
        typescript-language-server
        vscode-langservers-extracted
        vtsls
        vue-language-server
        yaml-language-server
        # lua-fmt
        # zuban
        # zls
      ];
      viAlias = false;
      withRuby = false;
      withPython3 = false;
      withNodeJs = false;
      sideloadInitLua = true; # Prevent writing init.lua so I can manage it myself
      # Tree-sitter plugin + parsers via nix (one store path, so no plugin/parser
      # version or ABI skew). Setup lives in nvim/lua/smb/treesitter.lua.
      plugins = [
        { plugin = pkgs.vimPlugins.nvim-treesitter.withPlugins (p: builtins.attrValues p); }
      ];
      #extraConfig = builtins.readFile ../../nvim/init.vim;
      #initLua = builtins.readFile ../../nvim/init.lua;
    };

    delta = {
      enable = true;
      enableGitIntegration = true;
      options = {
        line-numbers = true;
        syntax-theme = "Dracula";
        tabs = 4;
      };
    };

    git = {
      enable = true;

      ignores = [
        ".direnv/"
        ".envrc"
        "shell.nix"
        "**/.claude/settings.local.json"
        "**/.claude/.cc-writes/"
      ];

      settings = {
        user.name = "Sam Martin-Brown";
        user.email = "Nivekkas@gmail.com";

        signing.signByDefault = true;
        commit.gpgsign = true;
        signing.format = "openpgp";
        # Setting this option might override default signing key selection...?
        #signing.key = "61CB737879759A958B6B886626E45D5144EF59EA";
        # signing.key = null;

        alias = {
          d = "diff";
        };

        # git mergetool uses the [mergetool "nvim"] section
        "mergetool \"nvim\"" = {
          cmd = "nvim -d -c \"wincmd l\" -c \"norm ]c\" \"$LOCAL\" \"$MERGED\" \"$REMOTE\"";
        };
        # "mergetool \"nvim\"" = {
        #   cmd = "nvim -f \"$BASE\"\"$LOCAL\"\"$REMOTE\"\"$MERGED\" ";
        # };

        init = {
          defaultBranch = "main";
        };

        merge = {
          tool = "${pkgs.meld}/bin/meld";
        };
      };
    };

    # Enable FZF
    fzf = {
      enable = true;
      enableZshIntegration = true;
    };

    # Let home-manager manage itself.
    home-manager.enable = true;
  };

  # config file management
  xdg.enable = true;
  xdg.configFile = {
    "nix/nix.conf".source = ../../nix.conf;
    "nixpkgs/config.nix".source = ../../config.nix;
    "starship.toml".source = ../../dotfiles/starship/starship.toml;
    "starship-narrow.toml".source = (pkgs.formats.toml {}).generate "starship-narrow.toml" (import ../../dotfiles/starship/narrow.nix {inherit lib;});
  };

  # Direct symlink to repo nvim dir so edits apply without rebuild (no store copy).
  home.activation.linkNvimConfig = config.lib.dag.entryAfter ["writeBoundary"] ''
    ln -sfn "${config.home.homeDirectory}/.config/home-manager/nvim" "${config.home.homeDirectory}/.config/nvim"
  '';

  # Direnv config (nix-direnv + inline direnvrc stdlib) lives in the sm.direnv
  # home-manager module, on by default for every machine.

  home.language = {
    base = "en-gb";
  };

  # Enable bat and theme it with dracula
  programs.bat = {
    enable = true;
    config = {
      theme = "Dracula";
    };
  };
}
