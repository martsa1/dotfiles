/*
vim: set filetype=nix ts=2 sw=2 tw=0 et :
*/
# Sams alacritty setup: Dracula theme, font, scrollback, and the Shift+Enter
# binding Claude Code needs inside tmux (see the comment on the binding for
# why it has to live terminal-side rather than in tmux). Off by default;
# machines opt in with `sm.alacritty.enable = true;`.
{
  config,
  lib,
  ...
}: let
  cfg = config.sm.alacritty;
in {
  options.sm.alacritty = {
    enable = lib.mkEnableOption "Sams alacritty config";

    fontSize = lib.mkOption {
      type = lib.types.float;
      default = 12.0;
      description = "Terminal font size; override per machine for display scaling.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.alacritty = {
      enable = true;

      # Dracula theme. Migrated from dotfiles/alacritty/alacritty.toml; the HM
      # module writes the same file at the same path a manual xdg.configFile
      # entry would, so behaviour is unchanged.
      settings = {
        general.live_config_reload = true;

        bell = {
          animation = "EaseOutExpo";
          color = "#ffffff";
          duration = 100;
        };

        colors = {
          draw_bold_text_with_bright_colors = true;

          bright = {
            black = "0x555555";
            blue = "0xcaa9fa";
            cyan = "0x8be9fd";
            green = "0x50fa7b";
            magenta = "0xff79c6";
            red = "0xff5555";
            white = "0xffffff";
            yellow = "0xf1fa8c";
          };

          normal = {
            black = "0x000000";
            blue = "0xbd93f9";
            cyan = "0x8be9fd";
            green = "0x50fa7b";
            magenta = "0xff79c6";
            red = "0xff5555";
            white = "0xbbbbbb";
            yellow = "0xf1fa8c";
          };

          primary = {
            background = "0x282a36";
            foreground = "0xf8f8f2";
          };
        };

        cursor = {
          unfocused_hollow = true;
          vi_mode_style = "Block";
          style = {
            blinking = "On";
            shape = "Block";
          };
        };

        font = {
          size = cfg.fontSize;

          bold = {
            family = "FiraMono Nerd Font";
            style = "Bold";
          };

          italic = {
            family = "FiraMono Nerd Font";
            style = "Italic";
          };

          normal = {
            family = "FiraMono Nerd Font";
            style = "Regular";
          };
        };

        keyboard.bindings = [
          # Shift+Enter as a newline in Claude Code. Alacritty only distinguishes
          # it from Enter via the kitty keyboard protocol, which tmux does not
          # speak -- tmux's `extkeys` feature negotiates xterm modifyOtherKeys,
          # which Alacritty has never implemented -- so inside tmux Shift+Enter
          # arrives as a bare CR. Sending ESC+CR (Alt+Enter) instead passes
          # through tmux and Claude reads it as a newline.
          # The double backslashes survive to TOML as \u001b / \r escape
          # sequences; the HM module post-processes the generated file so the
          # escapes are emitted unescaped for alacritty's TOML parser.
          {
            chars = "\\u001b\\r";
            key = "Enter";
            mods = "Shift";
          }
        ];

        scrolling.history = 40000;

        window = {
          opacity = 0.8;
          padding = {
            x = 3;
            y = 3;
          };
        };
      };
    };
  };
}
