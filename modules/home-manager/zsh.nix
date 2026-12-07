/*
vim: set filetype=nix ts=2 sw=2 tw=0 et :
*/
# Sams zsh setup, migrated from the raw files that used to live under
# dotfiles/zsh/ (zshrc, aliases.zsh, envs.zsh, keys.zsh, ssh_agent.zsh,
# zplug.zsh). One home-manager module now owns the whole shell. See the
# openspec change `migrate-zsh-into-home-manager-module` for the mapping
# table and the reasoning behind each drop (zplug, k, pyenv/nvm/rbenv, ...).
#
# Conventions worth keeping in mind when touching this file:
#
#  - Values here are PLAIN, not mkDefault. In current home-manager the zsh
#    module's own internals (history.nix, session-vars plumbing, ...) set
#    options like setOptions/envExtra at plain priority, and mixed
#    priorities make the module system DISCARD the weaker definition
#    entirely -- an mkDefault here silently vanishes. Plain values merge
#    (lists concat, attrs merge per key, lines concatenate), which is also
#    what machines need: per-machine overrides of these options compose.
#    Override a leaf (bool/str) per machine with lib.mkForce.
#  - initContent fragments MUST use mkBefore/mkOrder/mkAfter (never plain
#    strings -- though a machine's plain initContent still composes at the
#    default order). Bands follow the documented order values: 500 early
#    init, 550 before compinit, 1500 last. 1500 lands after HM sources
#    plugins (order ~1000), so AUTO_NOTIFY_IGNORE lands after the
#    auto-notify plugin is sourced, like the old zshrc did after zplug
#    load. Note current HM builds the ENTIRE .zshrc from initContent
#    fragments (compinit, plugins, aliases, integrations are all internal
#    mkOrder bands).
#  - All plugin sources go through programs.zsh.plugins, whose generated
#    `[[ -f ]] && source` guards keep ~/.zshrc pasteable onto non-nix
#    remote hosts. Do NOT swap the highlighter to
#    fastSyntaxHighlighting.enable: that option emits an unguarded
#    /nix/store source and breaks remote portability (see spec).
#  - The old ssh-agent script (dotfiles/zsh/ssh_agent.zsh) is replaced by
#    services.ssh-agent on Linux; darwin keeps using the system agent.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  cfg = config.sm.zsh;
in {
  options.sm.zsh = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      example = false;
      description = "Whether to enable Sams zsh setup. On by default; set to false to opt a machine out.";
    };

    profiling.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Load zsh/zprof and print per-function startup timings after the rc runs.";
    };

    workIntegration.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Source machine-local work overrides (~/.zshrc_work and ~/.config/bash_work.sh) when present.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Completions from nixpkgs reach compinit via HM's NIX_PROFILES fpath
    # loop (was the zsh-completions zplug entry). No sourcing needed.
    home.packages = [pkgs.zsh-completions];

    # One-time migration: HM's default history path (~/.zsh_history)
    # replaces the legacy ~/.histfile from the hand-written zshrc. Copy
    # once, never delete the source, so the worst case is a few
    # post-switch entries left behind in the old file.
    home.activation.migrateHistfile =
      config.lib.dag.entryAfter ["writeBoundary"]
      ''
        if [ -f "${config.home.homeDirectory}/.histfile" ] && [ ! -f "${config.home.homeDirectory}/.zsh_history" ]; then
          cp -p "${config.home.homeDirectory}/.histfile" "${config.home.homeDirectory}/.zsh_history"
          chmod 600 "${config.home.homeDirectory}/.zsh_history" || true
        fi
      '';

    home.sessionPath = [
      "$HOME/.local/bin"
      "$HOME/bin"
      "$HOME/.cargo/bin"
      "$HOME/.node/bin"
      "$HOME/Coding/go/bin"
    ];

    # Environment variables (was dotfiles/zsh/envs.zsh). Shell-agnostic on
    # purpose: HM pipes these into hm-session-vars.sh, which .zshenv sources
    # for non-login shells and .zprofile for login shells -- and which also
    # covers the /bin/bash-launched programs the work machine cares about.
    # Dropped vs envs.zsh: locale (home.language.base covers LANG -- and it
    # must stay a VALID locale name there, see common/default.nix; LC_ALL is
    # still pinned here like envs.zsh did, because zle's prompt-width
    # accounting depends on it),
    # BROWSER (was `which firefox-developer-edition`, empty on most
    # machines), HISTTIMEFORMAT (bash-only variable, dead in zsh),
    # ZPLUG_HOME/ZPLUG_LOADFILE (zplug is gone), PYENV_ROOT (pyenv dropped),
    # NIX_PATH hack and the manual hm-session-vars sourcing (HM does both
    # natively now).
    home.sessionVariables = {
      LC_ALL = "en_GB.UTF-8";
      EDITOR = "nvim";
      VAMPIRE = "1"; # nvim colourscheme flag
      NVIM_CONFIG_BASE = "${config.home.homeDirectory}/.config/nvim";
      UV_LOCKED = "true";
      BETTER_EXCEPTIONS = "1";
      GOPATH = "${config.home.homeDirectory}/Coding/go";
      WORKON_HOME = "${config.home.homeDirectory}/.python";
      # Still the repo-checkout copy like the rest of the i3 scripts; revisit
      # when the i3 scripts get packaged.
      SUDO_ASKPASS = "${config.home.homeDirectory}/.config/home-manager/dotfiles/i3/scripts/password_prompt.sh";
    };

    programs.zsh = {
      enable = true;
      # Legacy layout: rc files live directly in $HOME, not $ZDOTDIR.
      dotDir = config.home.homeDirectory;

      # --- shell options (was setopt lines in dotfiles/zsh/zshrc) ---
      autocd = true;
      # viins renders `bindkey -v` (the old zshrc's incantation). NOTE:
      # defaultKeymap = "vicmd" would render `bindkey -a`, which with no
      # arguments LISTS the vicmd map on every startup instead of selecting
      # vi mode -- HM maps vicmd literally to bindkey -a, so viins is the
      # correct choice for vi-mode users.
      defaultKeymap = "viins";
      # history.* below contribute the rest of the old setopts via HM's
      # history.nix; these are the leftovers with no HM option.
      setOptions = [
        "BANG_HIST"
        "HIST_VERIFY"
        "HIST_REDUCE_BLANKS"
        "INTERACTIVE_COMMENTS"
        "EXTENDED_GLOB"
        "NOTIFY"
      ];

      # --- history (was the HIST* block in dotfiles/zsh/zshrc) ---
      history = {
        # $HOME form (allowed by HM: "a path containing shell variables") so
        # the pasted rc targets the remote user's home, not /home/sam.
        path = "$HOME/.zsh_history";
        size = 100000;
        save = 100000;
        append = true;
        share = true;
        extended = true;
        ignoreDups = true;
        expireDuplicatesFirst = true;
      };

      # --- completion ---
      enableCompletion = true;
      # Kept from the old zshrc: only pay for a full compinit scan when
      # .zcompdump is stale, so rebuilds don't rescan every shell start.
      # (autoload included because this option is the whole compinit block.)
      completionInit = ''
        autoload -Uz compinit
        # Fresh-vs-cached .zcompdump hack, migrated verbatim from
        # dotfiles/zsh/zshrc (Linux: stat -c, Darwin: stat -f).
        if [ "$(uname)" = "Linux" ]; then
          if [ "$(date +'%s')" != "$(stat -c '%Y' "''${ZDOTDIR:-$HOME}/.zcompdump")" ]; then
            let fresh=1
          else
            let fresh=0
          fi
        else
          if [ "$(date +'%s')" != "$(stat -f '%m' "''${ZDOTDIR:-$HOME}/.zcompdump")" ]; then
            let fresh=1
          else
            let fresh=0
          fi
        fi
        if [ "$fresh" = 1 ]; then
          compinit
        else
          compinit -C
        fi
      '';

      # --- plugins (was dotfiles/zsh/zplug.zsh; zplug is gone) ---
      # Order matters: fast-syntax-highlighting last (highlighting wants to
      # load after user widgets; HM's own syntaxHighlighting module would
      # also do this, but it renders an unguarded store source, so the
      # plugins mechanism is used instead for remote portability).
      plugins = [
        # srijanshetty/zsh-pip-completion -- not packaged in nixpkgs; pinned
        # flake input (zsh-pip-completion.plugin.zsh matches the default
        # `file`, so it is omitted).
        {
          name = "zsh-pip-completion";
          src = inputs.zsh-pip-completion;
        }
        # MichaelAquilina/zsh-auto-notify -- not packaged in nixpkgs; pinned
        # flake input. Upstream threshold/duration defaults are kept, like
        # the old setup. The plugin script is auto-notify.plugin.zsh at the
        # repo root, hence the explicit file.
        {
          name = "zsh-auto-notify";
          src = inputs.zsh-auto-notify;
          file = "auto-notify.plugin.zsh";
        }
        {
          name = "fast-syntax-highlighting";
          src = pkgs.zsh-fast-syntax-highlighting;
          file = "share/zsh/plugins/fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh";
        }
      ];

      envExtra = ''
        # Block system-wide zsh rc pollution. Migrated from the top of
        # dotfiles/zsh/zshrc -- where it never actually worked, since zsh
        # reads /etc/zshrc BEFORE ~/.zshrc. .zshenv is read before the
        # global rc files, so here the setopt finally applies.
        setopt NO_GLOBAL_RCS

        # HM wraps hm-session-vars.sh in a "source once" guard
        # (__HM_SESS_VARS_SOURCED). The flag is exported, so a tmux server
        # started from a pre-switch shell freezes its session vars for every
        # pane it ever spawns afterwards -- this bit us when the locale fix
        # landed (frozen LANG=en-gb broke zle's prompt-width accounting and
        # typing overwrote the prompt glyph). Unset and re-source on every
        # start: the exports are idempotent, and zsh's `typeset -U path`
        # dedupes the PATH re-prepend. Runs after HM's guarded block (which
        # early-returned), so these values are what sticks.
        unset __HM_SESS_VARS_SOURCED __HM_ZSH_SESS_VARS_SOURCED
        . "${config.home.sessionVariablesPackage}/etc/profile.d/hm-session-vars.sh"
      '';

      initContent = lib.mkMerge [
        (lib.mkBefore ''
          zmodload zsh/zle 2>/dev/null || true
          setopt ZLE
        '')
        (lib.mkOrder 550 ''
          # Completion zstyles (was dotfiles/zsh/zshrc; must precede compinit)
          zstyle ':completion:*' completer _expand _complete _ignored
          zstyle ':completion:*' max-errors 8
          zstyle ':completion:*' menu select

          # Extra key bindings (was dotfiles/zsh/keys.zsh plus the two
          # history-search bindkeys from the old zshrc)
          autoload -Uz edit-command-line
          zle -N edit-command-line
          bindkey -M vicmd v edit-command-line
          bindkey -M viins '\e.' insert-last-word
          bindkey "^P" history-beginning-search-backward
          bindkey "^N" history-beginning-search-forward
        '')
        # 1000-band deliberately empty: machines may add plain initContent
        # (e.g. sm-fswbsk088's "setopt monitor") and it merges here.
        (lib.mkAfter ''
          # Auto-notify ignore additions -- must come after the plugin is
          # sourced (plugins render before the 1500 band), matching the old
          # ordering after zplug load.
          AUTO_NOTIFY_IGNORE+=("pipenv shell")
          AUTO_NOTIFY_IGNORE+=("poetry shell")
          AUTO_NOTIFY_IGNORE+=("python -m poetry shell")

          # gpg-agent wants to know the tty (was dotfiles/zsh/envs.zsh).
          # Redundant on machines whose HM gpg-agent integration also sets
          # it ($TTY), but keeps parity everywhere else (darwin).
          export GPG_TTY=$(tty)

          # Homebrew (darwin only)
          if [ -f "/opt/homebrew/bin/brew" ]; then
            eval "$(/opt/homebrew/bin/brew shellenv)"
          fi

          # Worktrunk shell integration
          if command -v wt >/dev/null 2>&1; then eval "$(command wt config shell init zsh)"; fi

          ${lib.optionalString config.programs.starship.enable ''
            # Switch to the compact starship config in panes narrower than 120 columns.
            # An explicit STARSHIP_CONFIG (e.g. previewing a config) is left alone.
            if [[ -z $STARSHIP_CONFIG ]]; then
              _starship_width_config() {
                local narrow=$HOME/.config/starship-narrow.toml
                if (( COLUMNS < 120 )) && [[ -r $narrow ]]; then
                  export STARSHIP_CONFIG=$narrow
                else
                  unset STARSHIP_CONFIG
                fi
              }
              autoload -Uz add-zsh-hook
              add-zsh-hook precmd _starship_width_config
            fi
          ''}

          ${lib.optionalString cfg.workIntegration.enable ''
            # Machine-local work overrides (kept from the old zshrc and
            # aliases.zsh). Files stay machine-local, outside the closure.
            if [ -f "$HOME/.zshrc_work" ]; then
              source "$HOME/.zshrc_work"
            fi
            if [ -f "$HOME/.config/bash_work.sh" ]; then
              . "$HOME/.config/bash_work.sh"
            fi
          ''}

          ${lib.optionalString cfg.profiling.enable ''
            zprof
          ''}
        '')
      ];

      # zprof instrumentation: toggle for startup profiling. HM renders
      # `zmodload zsh/zprof` at the very top when enabled; the `zprof`
      # printer sits in the mkAfter band above.
      zprof.enable = lib.mkIf cfg.profiling.enable true;
    };

    # Shell functions (autoloaded -- faster than the old eager sourcing).
    # `tless`/`tmore`/`tman` aliases below call tmux_scrollable.
    programs.zsh.siteFunctions = {
      # Was the `nv ()` function in dotfiles/zsh/aliases.zsh.
      nv = ''
        neovide "$@" & disown
      '';
      # Was the tmux_scrollable function in dotfiles/zsh/aliases.zsh:
      # toggle tmux mouse off for pagers, since tmux's mouse mode eats
      # their scrollback.
      tmux_scrollable = ''
        echo "tmux_scrollable called with arguments: $*"
        local tmux_command=$1
        shift
        if [[ -n "''${TMUX}" ]]; then
          tmux set -g mouse off && $tmux_command "$@" && tmux set -g mouse on
        else
          echo "Executing $tmux_command, with arguments: $*"
          $tmux_command "$@"
        fi
      '';
    };

    programs.zsh.shellAliases = let
      tmuxUnscrollables = ["less" "more" "man"];
    in
      lib.mkMerge [
        (lib.listToAttrs (
          map (item: lib.nameValuePair "t${item}" "tmux_scrollable ${item}") tmuxUnscrollables
        ))
        {
          # Long-running command alert (was aliases.zsh). HM escapes alias
          # values itself (escapeShellArg), so the value is the raw command.
          alert = ''notify-send --urgency=low -i "$([ $? = 0 ] && echo terminal || echo error)" "$(history|tail -n1|sed -e 's/^\s*[0-9]\+\s*//;s/[;&|]\s*alert$//')" '';

          # ls (lsd comes from the user profile)
          ll = "lsd -la";
          la = "ls -A";
          l = "ls -CF";

          # Git
          gs = "git status";
          gb = "git branch -vv";
          gd = "git log --left-right --graph --cherry-pick --oneline";
          wip = "git commit -a -m WIP";
          squish = "git status && git commit -a --amend -C HEAD";

          # Docker
          dc = "docker-compose";
          dlf = "docker logs --follow";
          dm = "docker-machine";

          # tmux with a dedicated socket
          tmx = "tmux -L mysocket -S $HOME/.tmux_sockets/mysocket";

          igrep = "grep -i";
          ipython = "ipython --TerminalInteractiveShell.editing_mode=vi";
          python_tags = "ctags -R --fields=+l --languages=python --python-kinds=-iv -f ./tags $(python -c \"import os, sys; print(' '.join('{}'.format(d) for d in sys.path if os.path.isdir(d)))\")";
          batinfo = "upower -i /org/freedesktop/UPower/devices/battery_BAT0";
          pshell = "python -m poetry shell";
          to_clip = "xclip -sel clipboard";
          dclaude = "claude --dangerously-skip-permissions";

          # Chrome-in-docker, resource constrained (was the dchrome alias)
          dchrome = "docker run -it --net host --cpuset-cpus 0-2 --memory 1024m -v /tmp/.X11-unix:/tmp/.X11-unix -e DISPLAY=unix$DISPLAY -v $HOME/Downloads:/root/Downloads -v $HOME/.config/google-chrome/:/data --device /dev/snd --name chrome jess/chrome";

          # Kill Chrome renderer tabs to free memory
          chromekill = "ps ux | grep '[C]hrome Helper --type=renderer' | grep -v extension-process | tr -s ' ' | cut -d ' ' -f2 | xargs -r kill";
        }
      ];

    # The old dotfiles/zsh/ssh_agent.zsh script (spawn agent, persist to
    # ~/.ssh/environment, source it in every shell, ssh-add every start) is
    # replaced by a proper user service. darwin keeps the system agent.
    # AddKeysToAgent is flipped to yes inside the sm.ssh module, restoring
    # the old UX (keys in the agent without a manual ssh-add) -- it cannot
    # live here because ssh_config is first-obtained-value-wins.
    services.ssh-agent.enable = lib.mkIf pkgs.stdenv.hostPlatform.isLinux true;
  };
}
