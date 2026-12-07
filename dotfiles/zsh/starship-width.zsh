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
