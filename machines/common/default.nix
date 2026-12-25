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

  # nixpkgs.* options (overlays, allowUnfree) deliberately do NOT live here:
  # machines/laptop-server evaluates this config through the NixOS
  # home-manager module with useGlobalPkgs, which forbids them. They're
  # provided by mkHome for standalone evals instead.

  # Alacritty config lives in the sm.alacritty module. Every machine has wanted
  # it so far, so common opts in; opt out per machine with
  # `sm.alacritty.enable = lib.mkForce false;`.
  sm.alacritty.enable = true;

  # Zsh lives in the sm.zsh module (modules/home-manager/zsh.nix): declarative
  # rc, nix-managed plugins, no zplug, no runtime sourcing of dotfiles/zsh.
  # Default-on, so this line is documentation as much as configuration.
  sm.zsh.enable = true;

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
  ];

  programs = {
    # Generate ~/.bashrc so HM bash integrations (the direnv hook, already
    # enabled in sm.direnv) land somewhere. claude runs with SHELL=bash to work
    # around its sandbox's zsh incompatibility; the bash snapshot then picks up
    # project .envrc / nix-direnv envs like the zsh one did.
    bash = {
      enable = true;
      # Same "source once" guard self-heal as sm.zsh does for zsh (see the
      # envExtra comment in modules/home-manager/zsh.nix): tmux-resurrect
      # restores bash panes that inherit a stale __HM_SESS_VARS_SOURCED from
      # the tmux server, which would otherwise freeze LANG/PATH forever and
      # break readline's prompt width accounting (same artifact as zle's).
      bashrcExtra = ''
        unset __HM_SESS_VARS_SOURCED
        . "${config.home.sessionVariablesPackage}/etc/profile.d/hm-session-vars.sh"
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
      signing.format = "openpgp";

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
    # Must be a real locale name (en_GB.UTF-8 exists in the system locales);
    # "en-gb" silently degrades to the C locale, which breaks zle's prompt
    # width accounting (the starship ❯ gets miscounted and typing overwrites
    # it). This used to be masked by envs.zsh force-exporting LANG/LC_ALL.
    base = "en_GB.UTF-8";
  };

  # Enable bat and theme it with dracula
  programs.bat = {
    enable = true;
    config = {
      theme = "Dracula";
    };
  };
}
