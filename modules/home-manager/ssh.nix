# Sams SSH client config (Host aliases and their keys). Off by default;
# machines opt in with `sm.ssh.enable = true;`.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.sm.ssh;
in {
  options.sm.ssh = {
    enable = lib.mkEnableOption "Sams SSH client config";
  };

  config = lib.mkIf cfg.enable {
    programs.ssh = {
      enable = true;
      # Default Host * values are being removed from home-manager; inline the
      # former defaults here so the generated ~/.ssh/config is unchanged.
      enableDefaultConfig = false;
      settings = {
        "*" = {
          forwardAgent = false;
          # Keys land in the agent on first use: replaces the per-shell
          # `ssh-add` the old dotfiles/zsh/ssh_agent.zsh script did.
          addKeysToAgent = "yes";
          compression = false;
          serverAliveInterval = 0;
          serverAliveCountMax = 3;
          hashKnownHosts = false;
          userKnownHostsFile = "~/.ssh/known_hosts";
          controlMaster = "no";
          controlPath = "~/.ssh/master-%r@%n:%p";
          controlPersist = "no";
          identitiesOnly = true;
        };

        "github.com" = {
          identityFile = "~/.ssh/id_rsa.github";
          user = "git";
        };

        "git.home" = {
          identityFile = "~/.ssh/id_rsa.github";
          user = "gitea";
        };

        "laptop-server.home" = {
          identityFile = "~/.ssh/id_rsa.abitmoredepth";
          user = "sam";
        };

        "k1.home" = {
          identityFile = "~/.ssh/id_rsa.abitmoredepth";
          user = "sam";
        };
      };
    };
  };
}

