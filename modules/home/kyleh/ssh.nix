{
  config,
  lib,
  networkHosts,
  sshWorkstation,
  sshLocalIdentity,
  sshMultiplexing,
  ...
}:
let
  hosts = networkHosts;
  adminPublicKey = (import ../../../lib/inventory.nix).user.sshPublicKey;
  sshfpHosts = "syntax ${hosts.syntax.fqdn} syntax.l.tacomafia.net gateway ${hosts.gateway.fqdn} gateway.tacomafia.net oci ${hosts.oci.fqdn} oci.tacomafia.net";
  forwardingHosts = "${sshfpHosts} 192.168.1.30 192.168.1.1 192.168.6.6";
  managedHosts = "${forwardingHosts} unifi-vm.l.tacomafia.net";
  rootHosts = "htpc htpc.l.tacomafia.net htpc? htpc?.l.tacomafia.net kvm kvm.l.tacomafia.net";
  identityFile = if sshLocalIdentity then "~/.ssh/id_ed25519" else "~/.ssh/id_ed25519-admin.pub";
in
{
  home.file.".ssh/id_ed25519-admin.pub" = lib.mkIf (!sshLocalIdentity) {
    text = adminPublicKey + "\n";
  };

  systemd.user.tmpfiles.rules = lib.optionals sshMultiplexing [ "d %h/.cache/ssh 0700 - - -" ];

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      syntax.HostName = hosts.syntax.fqdn;
      gateway.HostName = hosts.gateway.fqdn;
      oci.HostName = hosts.oci.fqdn;

      "htpc htpc? kvm wap wap? sw-16".HostName = "%h.l.tacomafia.net";

      workstation-forwarding = lib.hm.dag.entryBefore [ "managed" ] {
        header = "Host ${forwardingHosts}";
        ForwardAgent = sshWorkstation;
      };

      sshfp = {
        header = "Host ${sshfpHosts}";
        VerifyHostKeyDNS = "ask";
      };

      managed = {
        header = "Host ${managedHosts}";
        KbdInteractiveAuthentication = false;
        PasswordAuthentication = false;
        StrictHostKeyChecking = "accept-new";
        UpdateHostKeys = true;
      }
      // lib.optionalAttrs sshMultiplexing {
        ControlMaster = "auto";
        ControlPath = "~/.cache/ssh/%C.sock";
        ControlPersist = "10m";
      };

      root-hosts = {
        header = "Host ${rootHosts}";
        KbdInteractiveAuthentication = false;
        PasswordAuthentication = false;
        StrictHostKeyChecking = "accept-new";
        User = "root";
      };

      admin-identity = {
        header = "Host ${managedHosts} ${rootHosts} github.com ${hosts.git.fqdn}";
        IdentityFile = identityFile;
        IdentitiesOnly = true;
      };

      network-devices = {
        header = "Host wap wap.l.tacomafia.net wap? wap?.l.tacomafia.net sw-16 sw-16.l.tacomafia.net";
        HostKeyAlgorithms = "+ssh-rsa";
        IdentityFile = "~/.ssh/ubnt-20220508";
        IdentitiesOnly = true;
        KbdInteractiveAuthentication = false;
        PasswordAuthentication = false;
        PubkeyAcceptedAlgorithms = "+ssh-rsa";
        StrictHostKeyChecking = "accept-new";
      };

      "github.com" = {
        User = "git";
      };

      ${hosts.git.fqdn} = {
        KbdInteractiveAuthentication = false;
        PasswordAuthentication = false;
        Port = hosts.git.port;
        StrictHostKeyChecking = "accept-new";
        User = "git";
      };

      "*" = {
        ConnectTimeout = 10;
        ForwardAgent = false;
        HashKnownHosts = true;
        ServerAliveCountMax = 3;
        ServerAliveInterval = lib.mkDefault 60;
        User = config.home.username;
      };
    };
  };
}
