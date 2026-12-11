{
  homeIdentity,
  ...
}:
{
  programs.git = {
    enable = true;
    settings = {
      alias.vlog = "log --show-signature";
      branch.sort = "-committerdate";
      column.branch = "auto";
      core = {
        autocrlf = "input";
        whitespace = "cr-at-eol";
      };
      diff = {
        algorithm = "histogram";
        colorMoved = "default";
        colorMovedWS = "allow-indentation-change";
        mnemonicprefix = true;
        wsErrorHighlight = "all";
      };
      fetch.prune = true;
      help.autocorrect = "prompt";
      init.defaultBranch = "main";
      log.date = "short";
      merge.conflictstyle = "zdiff3";
      pull.rebase = true;
      push.autoSetupRemote = true;
      rebase.autoSquash = true;
      rerere.enabled = true;
      safe.bareRepository = "explicit";
      tag.sort = "version:refname";
      user = {
        inherit (homeIdentity) email;
        name = homeIdentity.fullName;
      };
    };
  };
}
