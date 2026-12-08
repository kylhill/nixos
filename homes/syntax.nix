{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  attach = pkgs.writeShellApplication {
    name = "syntax-tmux-attach";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.util-linux
      config.programs.tmux.package
    ];
    text = builtins.readFile ../scripts/syntax-tmux-attach.sh;
  };
in
{
  _module.args.sshLocalIdentity = true;
  _module.args.sshWorkstation = true;

  imports = [
    inputs.sops-nix.homeManagerModules.sops
    ../modules/home/kyleh
    ../modules/home/kyleh/ai.nix
    ../modules/home/kyleh/development.nix
    ../modules/home/kyleh/docker-tools.nix
    ../modules/home/kyleh/postgres-operator.nix
    ../modules/home/kyleh/mariadb-operator.nix
    ../modules/home/kyleh/tmux.nix
    ../modules/home/kyleh/ubuntu-headless.nix
  ];

  programs = {
    bash = {
      shellAliases.do-updates = ''SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/ssh-agent.socket" "$HOME/infra/update.sh"'';

      initExtra = ''
        if [[ -n "''${XDG_RUNTIME_DIR:-}" && -z "''${TMUX:-}" ]]; then
          SSH_AUTH_SOCK="$(${lib.getExe attach} --shell-socket)"
          export SSH_AUTH_SOCK
          unset SSH_AGENT_PID
        fi
      '';

      profileExtra = lib.mkAfter ''
        if [[ $- == *i* ]] \
          && [[ -z "''${TMUX:-}" ]] \
          && [[ "''${TERM:-}" != dumb ]]; then
          exec ${lib.getExe attach}
        fi

        if [[ $- == *i* && -n "''${TMUX:-}" ]]; then
          export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/ssh-agent-interactive.sock"
        elif [[ $- != *i* ]]; then
          export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/ssh-agent.socket"
        fi
        unset SSH_AGENT_PID
      '';
    };

    tmux.extraConfig = lib.mkAfter ''
      set-environment -gu SSH_AGENT_PID
      set-environment -g SSH_AUTH_SOCK "$XDG_RUNTIME_DIR/ssh-agent-interactive.sock"
      set -g update-environment "DISPLAY KRB5CCNAME MSYSTEM SSH_ASKPASS SSH_CONNECTION WAYLAND_DISPLAY WINDOWID XAUTHORITY XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE"
    '';
  };

  services.ssh-agent = {
    enable = true;
    socket = "ssh-agent.socket";
  };

  sops = {
    defaultSopsFile = ../secrets/home.yaml;
    age.keyFile = "${config.xdg.configHome}/sops/age/keys.txt";
    secrets = {
      "ssh/private-key" = {
        path = "${config.home.homeDirectory}/.ssh/id_ed25519";
        mode = "0600";
      };
      "ssh/public-key" = {
        path = "${config.home.homeDirectory}/.ssh/id_ed25519.pub";
        mode = "0644";
      };
      "ssh/ubnt-20220508/private-key" = {
        sopsFile = ../secrets/syntax.yaml;
        path = "${config.home.homeDirectory}/.ssh/ubnt-20220508";
        mode = "0600";
      };
      "ssh/ubnt-20220508/public-key" = {
        sopsFile = ../secrets/syntax.yaml;
        path = "${config.home.homeDirectory}/.ssh/ubnt-20220508.pub";
        mode = "0644";
      };
    };
  };

  systemd.user.sessionVariables.SSH_AUTH_SOCK = "\${XDG_RUNTIME_DIR}/ssh-agent.socket";
}
