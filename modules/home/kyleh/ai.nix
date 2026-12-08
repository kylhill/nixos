{
  config,
  lib,
  pkgs,
  unstablePkgs,
  ...
}:
let
  systemBubblewrap = pkgs.writeShellScriptBin "bwrap" ''
    exec /usr/bin/bwrap "$@"
  '';

  codexPackage =
    if config.targets.genericLinux.enable then
      # Keep Ubuntu's bwrap ahead of the packaged sandbox fallback.
      (pkgs.writeShellApplication {
        name = "codex";
        runtimeInputs = [ systemBubblewrap ];
        text = ''
          exec ${unstablePkgs.codex}/bin/codex "$@"
        '';
      }).overrideAttrs
        (_: {
          version = unstablePkgs.codex.version;
        })
    else
      unstablePkgs.codex;
in
{
  home.file.".local/bin/codex" = {
    source = "${codexPackage}/bin/codex";
  };

  programs.codex = {
    enable = true;
    package = codexPackage;
  };

  systemd.user.startServices = lib.mkDefault true;

  systemd.user.services.codex-app-server = {
    Unit.Description = "Codex shared app server with remote control";
    Service = {
      Type = "simple";
      UMask = "0077";
      ExecStart = "${codexPackage}/bin/codex app-server --listen unix:// --remote-control";
      WorkingDirectory = config.home.homeDirectory;
      Environment = [
        "CODEX_HOME=${config.home.sessionVariables.CODEX_HOME}"
        "PATH=${config.home.profileDirectory}/bin:/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin"
      ];
      Restart = "always";
      RestartSec = 10;
      TimeoutStopSec = 30;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
