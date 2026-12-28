{
  config,
  lib,
  pkgs,
  ...
}:
let
  colors = import ./solarized.nix;
in
{
  programs.tmux = {
    enable = true;
    baseIndex = 1;
    escapeTime = 0;
    focusEvents = true;
    historyLimit = 50000;
    keyMode = "vi";
    mouse = true;
    customPaneNavigationAndResize = true;
    resizeAmount = 10;
    prefix = "C-a";
    terminal = "tmux-256color";

    plugins = [ pkgs.tmuxPlugins.vim-tmux-navigator ];

    extraConfig = ''
      set -g status-left-length 100
      set -g status-style "bg=${colors.base01},fg=${colors.base1}"
      set -g pane-border-style "fg=${colors.base01}"
      set -g pane-active-border-style "fg=${colors.blue}"
      set -g message-style "bg=${colors.base01},fg=${colors.base1}"

      set -g status-left "#[bg=${colors.green},fg=${colors.base03}]#{?client_prefix,#[bg=${colors.yellow}],} 󱄅 #[fg=${colors.green},bg=${colors.base01}]#{?client_prefix,#[fg=${colors.yellow}],}"
      set -g status-right "#[fg=${colors.base02},bg=${colors.base01}]#[fg=${colors.base1},bg=${colors.base02}] %I:%M %p "
      set -g status-interval 60

      # Size windows to the most recently active client so stale, disconnected
      # clients do not pin the width after a reconnect.
      set -g window-size latest
      setw -g aggressive-resize on
      set-hook -g client-attached 'refresh-client -S'
      set-hook -g client-session-changed 'refresh-client -S'

      setw -g window-status-style "fg=${colors.base1},bg=${colors.base01}"
      setw -g window-status-current-style "fg=${colors.base1},bg=${colors.base02}"
      setw -g window-status-format "#[fg=${colors.base1},bg=${colors.base01}] #I #W"
      setw -g window-status-current-format "#[fg=${colors.base01},bg=${colors.base02}]#[fg=${colors.base1},bg=${colors.base02}] #I #W #[fg=${colors.base02},bg=${colors.base01}]"
      setw -g window-status-activity-style "bold"
      setw -g window-status-bell-style "bold"

      set -as terminal-features ',xterm-256color:RGB:clipboard'
      set -ag update-environment WAYLAND_DISPLAY

      set -s extended-keys on
      set -g set-clipboard on
      set -g set-titles on
      set -g set-titles-string "#{user}@#h: #W"
      set -g renumber-windows on

      setw -g monitor-activity on
      set -g visual-activity off

      bind Tab select-pane -t :.+
      bind BTab select-pane -t :.-
      bind C-a last-window

      bind -T copy-mode-vi v send-keys -X begin-selection
      bind -T copy-mode-vi C-v send-keys -X rectangle-toggle
      bind -T copy-mode-vi y send-keys -X copy-pipe-and-cancel
      bind -T copy-mode-vi Enter send-keys -X copy-pipe-and-cancel

      bind c new-window -c "#{pane_current_path}"
      bind C-c new-window -c "#{pane_current_path}"
      bind | split-window -h -c "#{pane_current_path}"
      bind \\ split-window -fh -c "#{pane_current_path}"
      bind _ split-window -fv -c "#{pane_current_path}"
      bind % split-window -v -c "#{pane_current_path}"

      bind -r < swap-window -t -1 \; select-window -t -1
      bind -r > swap-window -t +1 \; select-window -t +1
    ''
    + lib.optionalString (!config.targets.genericLinux.enable) ''
      # GNOME Console may not handle OSC 52. Copy directly on the local desktop.
      set -s copy-command 'if [ -n "$WAYLAND_DISPLAY" ]; then ${lib.getExe' pkgs.wl-clipboard "wl-copy"}; fi'
    '';
  };
}
