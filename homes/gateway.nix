_: {
  imports = [
    ../modules/home/kyleh
    ../modules/home/kyleh/ubuntu-headless.nix
  ];

  home.sessionVariables = {
    EDITOR = "/usr/bin/vim.tiny";
    VISUAL = "/usr/bin/vim.tiny";
  };
}
