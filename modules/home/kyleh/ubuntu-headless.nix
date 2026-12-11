{ lib, pkgs, ... }:
{
  imports = [ ./ubuntu.nix ];

  targets.genericLinux.enable = true;
  targets.genericLinux.gpu.enable = false;

  programs = {
    bash = {
      enableCompletion = false;
      initExtra = lib.mkOrder 100 ''
        if [[ ! -v BASH_COMPLETION_VERSINFO && -r /usr/share/bash-completion/bash_completion ]]; then
          . /usr/share/bash-completion/bash_completion
        fi
      '';
    };

    git.package = null;
    less.package = null;
    ssh.package = null;

    # Keep generating htoprc. The pinned htop module requires a package.
    htop.package = pkgs.emptyDirectory;
  };
}
