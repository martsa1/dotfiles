{pkgs, ...}: {
  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    appimage-run
    arandr
    arc-icon-theme
    arc-theme
    autojump
    # The pi-sandbox extension masks $HOME inside its bubblewrap namespace, so
    # its enforcement tools must live on system paths (/run/current-system/sw)
    # to be visible to sandboxed commands — matching upstream's expectation of
    # distro packages (apt-get install bubblewrap socat ripgrep). Home-profile
    # copies are not sufficient.
    bubblewrap
    ripgrep
    socat
    curl
    fd
    feh
    # firefox
    git
    gitg
    gnupg
    # home-manager
    htop
    imagemagick
    killall
    libnotify
    lxappearance
    moka-icon-theme
    networkmanagerapplet
    # notify-osd
    pass
    pavucontrol
    pciutils
    # pinentry
    pinentry-qt
    playerctl
    polkit
    python3
    ripgrep
    tmux
    udiskie
    unzip
    vim
    virt-manager
    wget
    xkill
    # zenity
    zip
    zlib
    zsh
    # (neovim.override {
    #   vimAlias = true;
    # })
  ];
}
