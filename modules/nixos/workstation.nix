{
  config,
  pkgs,
  ...
}:
{
  console.colors = [
    "002b36"
    "dc322f"
    "859900"
    "b58900"
    "268bd2"
    "d33682"
    "2aa198"
    "93a1a1"
    "657b83"
    "dc322f"
    "859900"
    "b58900"
    "268bd2"
    "d33682"
    "2aa198"
    "fdf6e3"
  ];

  home-manager.users.${config.infrastructure.user.name}.imports = [ ../home/kyleh/workstation.nix ];

  users.users.${config.infrastructure.user.name}.extraGroups = [
    "networkmanager"
    "video"
  ];

  networking = {
    modemmanager.enable = false;
    nftables.enable = true;
  };

  systemd.oomd.enableUserSlices = true;

  services = {
    resolved = {
      enable = true;
      # Avahi owns mDNS for .local and DNS-SD printer discovery.
      settings.Resolve.MulticastDNS = false;
    };
    avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
    };

    displayManager.gdm.enable = true;
    desktopManager.gnome.enable = true;
    dleyna.enable = false;
    gnome = {
      gnome-remote-desktop.enable = false;
      gnome-software.enable = false;
      gnome-user-share.enable = false;
      rygel.enable = false;
    };
    printing.enable = true;
    speechd.enable = false;

    pipewire = {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
    };

    xserver.enable = false;
  };

  programs = {
    nautilus-open-any-terminal = {
      enable = true;
      terminal = "kgx";
    };

    xwayland.enable = false;
  };

  environment = {
    gnome.excludePackages = with pkgs; [
      epiphany
      gnome-connections
      gnome-maps
      gnome-tour
      gnome-user-docs
      orca
      simple-scan
      yelp
    ];

    systemPackages = [
      pkgs.android-tools
      pkgs.file-roller
      pkgs.unzip
    ];
  };

  fonts = {
    packages = [
      # Development
      pkgs.nerd-fonts.caskaydia-cove

      # Unicode
      pkgs.noto-fonts

      # Microsoft compatibility
      pkgs.corefonts
      pkgs.vista-fonts

      # Modern web fonts
      pkgs.inter
      pkgs.lato
      pkgs.open-sans
      pkgs.roboto
      pkgs.roboto-mono
    ];

    fontconfig = {
      defaultFonts = {
        sansSerif = [
          "Adwaita Sans"
          "Noto Sans"
          "DejaVu Sans"
        ];

        serif = [
          "Noto Serif"
          "DejaVu Serif"
        ];

        monospace = [
          "CaskaydiaCove Nerd Font Mono"
          "Noto Sans Mono"
          "DejaVu Sans Mono"
        ];
      };
      subpixel.rgba = "rgb";
    };
  };
}
