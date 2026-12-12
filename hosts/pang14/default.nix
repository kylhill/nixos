{
  config,
  inputs,
  pkgs,
  ...
}:
{
  imports = [
    inputs.disko.nixosModules.disko
    inputs.home-manager.nixosModules.home-manager
    inputs.sops-nix.nixosModules.sops
    ./disko.nix
    ./hardware.nix
    ./zfs-backup.nix
    inputs.nixos-hardware.nixosModules.system76
    ../../modules/nixos/admin-tools.nix
    ../../modules/nixos/base.nix
    ../../modules/nixos/graphical-boot.nix
    ../../modules/nixos/laptop.nix
    ../../modules/nixos/networkmanager-profiles.nix
    ../../modules/nixos/secrets.nix
    ../../modules/nixos/user-kyleh.nix
    ../../modules/nixos/workstation.nix
    ../../modules/nixos/zfs-root.nix
  ];

  boot = {
    tmp = {
      useTmpfs = true;
      tmpfsSize = "4G";
    };

    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 3;
        editor = false;
        extraInstallCommands = ''
          ${pkgs.gnused}/bin/sed -i 's/^default .*/default @saved/' /boot/loader/loader.conf
          ${pkgs.gnugrep}/bin/grep -qx 'default @saved' /boot/loader/loader.conf
        '';
        windows.windows = {
          title = "Windows 11";
          efiDeviceHandle = "HD0e";
        };
      };
      efi = {
        canTouchEfiVariables = false;
      };
    };

    zswap = {
      enable = true;
      maxPoolPercent = 20;
    };

    zfs = {
      # This pool belongs exclusively to pang14. Forced import is an explicit
      # policy choice so the host recovers automatically after an unclean
      # shutdown or an installer import under a different host ID.
      forceImportRoot = true;
      forceImportAll = false;
    };
  };

  environment.systemPackages = [ pkgs.efibootmgr ];

  nix = {
    daemonCPUSchedPolicy = "batch";
    daemonIOSchedClass = "best-effort";
    daemonIOSchedPriority = 7;
    optimise.dates = "monthly";
    settings.build-dir = "/var/lib/nix-build";
  };

  systemd.services.nix-daemon.serviceConfig.StateDirectory = "nix-build";

  services.zfs = {
    autoScrub = {
      enable = true;
      interval = "monthly";
    };

    trim = {
      enable = true;
      interval = "weekly";
    };
  };

  systemd.services.clear-ssh-control-sockets = {
    description = "Remove SSH control sockets before sleep";
    wantedBy = [ "sleep.target" ];
    before = [ "sleep.target" ];

    serviceConfig = {
      Type = "oneshot";
      User = config.infrastructure.user.name;
    };

    script = ''
      socket_dir="${config.users.users.${config.infrastructure.user.name}.home}/.cache/ssh"

      if [[ -d "$socket_dir" ]]; then
        ${pkgs.findutils}/bin/find "$socket_dir" \
          -maxdepth 1 -type s -name '*.sock' -delete
      fi
    '';
  };

  sops.defaultSopsFile = ../../secrets/pang14.yaml;

  home-manager.users.${config.infrastructure.user.name} = {
    imports = [
      ../../modules/home/kyleh/ai.nix
      ../../modules/home/kyleh/development.nix
      ../../modules/home/kyleh/tmux.nix
    ];
    home.packages = [
      pkgs.ncdu
    ];
    home.stateVersion = "26.05";
  };

  system.stateVersion = "26.05";
}
