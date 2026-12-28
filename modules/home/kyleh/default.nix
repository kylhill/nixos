{ lib, ... }:
{
  _module.args.sshWorkstation = lib.mkDefault false;
  _module.args.sshLocalIdentity = lib.mkDefault false;
  _module.args.sshMultiplexing = lib.mkDefault true;
  imports = [
    ./bash.nix
    ./git.nix
    ./htop.nix
    ./ssh.nix
  ];

  home.preferXdgDirectories = true;

  programs.home-manager.enable = true;
}
