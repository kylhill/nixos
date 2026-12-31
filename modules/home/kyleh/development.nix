{ config, lib, pkgs, ... }:
let
  colors = import ./solarized.nix;
in
{
  imports = [ ./neovim.nix ];

  home.packages = [ pkgs.android-tools ];

  programs = {
    bat = {
      enable = true;
      config.theme = "Solarized (dark)";
    };
    delta = {
      enable = true;
      enableGitIntegration = true;
      options = {
        dark = true;
        syntax-theme = "Solarized (dark)";
        line-numbers = true;
        side-by-side = false;
      };
    };
    fd.enable = true;
    fzf = {
      enable = true;
      colors = {
        bg = colors.base03;
        "bg+" = colors.base02;
        fg = colors.base0;
        "fg+" = colors.base1;
        hl = colors.yellow;
        "hl+" = colors.yellow;
        border = colors.base01;
        info = colors.blue;
        prompt = colors.green;
        pointer = colors.magenta;
        marker = colors.cyan;
        spinner = colors.yellow;
        header = colors.blue;
      };
      defaultCommand = "fd --type f --hidden --exclude .git";
      fileWidget.command = "fd --type f --hidden --exclude .git";
      changeDirWidget.command = "fd --type d --hidden --exclude .git";
      defaultOptions = [
        "--height=40%"
        "--layout=reverse"
        "--border"
      ];
      fileWidget.options = [
        "--preview 'bat --color=always --style=numbers --line-range=:300 {}'"
      ];
      tmux = {
        enableShellIntegration = true;
        shellIntegrationOptions = [ "-p 80%,60%" ];
      };
    };
    ripgrep.enable = true;
    lazygit = {
      enable = true;
      settings = {
        # Delta reads its Solarized options from Git; Lazygit uses Git's own diff when staging.
        git.diffRenderers = [
          { command = "${lib.getExe config.programs.delta.package} --paging=never"; }
        ];
        gui.theme = {
          activeBorderColor = [
            colors.green
            "bold"
          ];
          inactiveBorderColor = [ colors.base01 ];
          selectedLineBgColor = [ colors.base02 ];
          defaultFgColor = [ colors.base0 ];
        };
      };
    };

    direnv = {
      enable = true;
      config.global.hide_env_diff = true;
      nix-direnv.enable = true;
      silent = true;
    };
  };
}
