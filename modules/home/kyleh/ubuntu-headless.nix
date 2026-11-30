{ pkgs, ... }:
{
  imports = [ ./ubuntu.nix ];

  targets.genericLinux.enable = true;
  targets.genericLinux.gpu.enable = false;

  programs = {
    git.package = null;
    less.package = null;
    ssh.package = null;

    # Keep generating htoprc. The pinned htop module requires a package.
    htop.package = pkgs.emptyDirectory;
  };
}
