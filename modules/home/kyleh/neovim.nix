{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  colors = import ./solarized.nix;
  mkLuaMap = key: command: desc: {
    inherit key;
    mode = "n";
    action = "<cmd>lua ${command}<cr>";
    options = { inherit desc; };
  };
in
{
  imports = [ inputs.nixvim.homeModules.nixvim ];

  home.sessionVariables.MANPAGER = "nvim +Man! -";

  programs = {
    nixvim = {
      enable = true;
      enablePrintInit = false;
      defaultEditor = true;
      vimAlias = true;
      vimdiffAlias = true;
      waylandSupport = lib.mkDefault (!config.targets.genericLinux.enable);
      withPython3 = false;
      withRuby = false;

      nixpkgs.useGlobalPackages = true;

      dependencies = {
        git.enable = false;
      };

      # Suffix formatter and linter packages so project-provided tools take precedence.
      extraPackagesAfter = with pkgs; [
        nixfmt
        shellcheck
        shfmt
      ];

      lsp.servers = {
        "*".config.capabilities.__raw = ''require("blink.cmp").get_lsp_capabilities()'';
        nil_ls = {
          enable = true;
          packageFallback = true;
        };
        bashls = {
          enable = true;
          packageFallback = true;
          # The server pulls bashIde settings from the client, replacing initialization options.
          config.settings.bashIde = {
            backgroundAnalysisMaxFiles = 0;
            shellcheckPath = "";
            shfmt.path = "";
          };
        };
        yamlls = {
          enable = true;
          packageFallback = true;
          config.settings.yaml = {
            schemaStore.enable = false;
            format.enable = false;
          };
        };
      };

      diagnostic.settings = {
        severity_sort = true;
        virtual_text = false;
        float.source = "if_many";
      };

      extraConfigLuaPre = ''
        require("NeoSolarized").setup({
          style = "dark",
          transparent = false,
          on_highlights = function(hl, colors)
            hl.Keyword = { fg = colors.green }
            hl.Statement = { link = "Keyword" }
            hl.Conditional = { link = "Keyword" }
            hl.Repeat = { link = "Keyword" }
            hl.Include = { link = "Keyword" }
            hl.Exception = { link = "Keyword" }
            hl.Function = { fg = colors.blue }
            hl.Type = { fg = colors.orange }
            hl.String = { fg = colors.aqua }
            hl["@keyword.operator"] = { link = "Keyword" }
            hl["@function.builtin"] = { link = "Function" }
            hl["@lsp.type.keyword"] = { link = "Keyword" }
            hl["@lsp.typemod.function.defaultLibrary"] = { link = "Function" }
            hl["@lsp.typemod.method.defaultLibrary"] = { link = "Function" }
            hl["@lsp.typemod.type.defaultLibrary"] = { fg = colors.green }
            hl.Visual = { fg = "${colors.base03}", bg = "${colors.yellow}" }
          end,
        })
        vim.cmd.colorscheme("NeoSolarized")

        -- Prefer the native desktop clipboard when it is available. Remote
        -- tmux clients can write to the terminal clipboard via OSC 52.
        if vim.env.WSL_DISTRO_NAME and not vim.env.SSH_CONNECTION
          and vim.fn.executable("clip.exe") == 1 and vim.fn.executable("powershell.exe") == 1 then
          local copy = { "clip.exe" }
          local paste = {
            "powershell.exe", "-NoLogo", "-NoProfile", "-Command",
            '[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; [Console]::Write((Get-Clipboard -Raw) -replace "`r", "")',
          }
          vim.g.clipboard = {
            name = "Windows clipboard",
            copy = { ["+"] = copy, ["*"] = copy },
            paste = { ["+"] = paste, ["*"] = paste },
            cache_enabled = 0,
          }
        elseif not (vim.env.WAYLAND_DISPLAY or vim.env.DISPLAY)
          and vim.env.TMUX and vim.fn.executable("tmux") == 1 then
          local copy = { "tmux", "load-buffer", "-w", "-" }
          local paste = { "tmux", "save-buffer", "-" }
          vim.g.clipboard = {
            name = "tmux",
            copy = { ["+"] = copy, ["*"] = copy },
            paste = { ["+"] = paste, ["*"] = paste },
            cache_enabled = 0,
          }
        elseif not (vim.env.WAYLAND_DISPLAY or vim.env.DISPLAY)
          and (vim.env.SSH_CONNECTION or vim.env.SSH_TTY) then
          -- Direct SSH sessions can still copy through OSC 52.
          vim.o.clipboard = ""
          local osc52 = require("vim.ui.clipboard.osc52")
          vim.g.clipboard = {
            name = "OSC 52 (copy only)",
            copy = { ["+"] = osc52.copy("+"), ["*"] = osc52.copy("*") },
            paste = { ["+"] = function() return {}, "v" end, ["*"] = function() return {}, "v" end },
            cache_enabled = 0,
          }
          vim.api.nvim_create_autocmd("TextYankPost", {
            callback = function()
              if vim.v.event.operator == "y" and vim.v.event.regname == "" then
                osc52.copy("+")(vim.v.event.regcontents)
              end
            end,
          })
        end
      '';

      autoCmd = [
        {
          event = "BufReadPost";
          callback.__raw = ''
            function(event)
              local options = vim.bo[event.buf]
              if options.buftype ~= "" or options.filetype == "gitcommit"
                or options.filetype == "gitrebase" then
                return
              end
              local mark = vim.api.nvim_buf_get_mark(event.buf, '"')
              if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(event.buf) then
                local line = vim.api.nvim_buf_get_lines(event.buf, mark[1] - 1, mark[1], false)[1]
                vim.api.nvim_win_set_cursor(0, { mark[1], math.min(mark[2], #line) })
              end
            end
          '';
        }
        {
          event = "FileType";
          pattern = "nix";
          command = "setlocal shiftwidth=2";
        }
        {
          event = "TextYankPost";
          callback.__raw = "function() vim.hl.on_yank({ timeout = 150 }) end";
        }
      ];

      lsp.onAttach = ''
        local function map(lhs, rhs, desc)
          vim.keymap.set("n", lhs, rhs, { buffer = bufnr, desc = desc })
        end
        map("gd", vim.lsp.buf.definition, "Go to Definition")
        map("grr", Snacks.picker.lsp_references, "Find References")
        map("K", vim.lsp.buf.hover, "Hover Documentation")
        map("grn", vim.lsp.buf.rename, "Rename Symbol")
        map("gra", vim.lsp.buf.code_action, "Code Action")
      '';

      extraPlugins = [
        (pkgs.vimUtils.buildVimPlugin {
          pname = "NeoSolarized.nvim";
          version = "unstable-2025-05-15";
          src = pkgs.fetchFromGitHub {
            owner = "Tsuzat";
            repo = "NeoSolarized.nvim";
            rev = "3c55ad358c062aa4879950c4f83b4deeac6b72df";
            hash = "sha256-Z8XiaYpGyvCBb96hKbIj0ud4/sQl1K6gino20tDtiAQ=";
          };
        })
      ];

      globals = {
        mapleader = " ";
      };

      opts = {
        autowrite = true;
        background = "dark";
        clipboard = "unnamedplus";
        confirm = true;
        cursorline = true;
        expandtab = true;
        foldexpr = "v:lua.vim.treesitter.foldexpr()";
        foldlevelstart = 99;
        foldmethod = "expr";
        ignorecase = true;
        modeline = false;
        mouse = "a";
        number = true;
        scrolloff = 4;
        shiftwidth = 4;
        showmatch = true;
        sidescroll = 1;
        sidescrolloff = 8;
        signcolumn = "yes";
        smartcase = true;
        smoothscroll = true;
        softtabstop = -1;
        splitbelow = true;
        splitright = true;
        tabstop = 4;
        termguicolors = true;
        timeoutlen = 300;
        undofile = true;
        undolevels = 10000;
        updatetime = 200;
        wrap = false;
      };

      keymaps = [
        (mkLuaMap "<leader><space>" "Snacks.picker.files()" "Find Files")
        (mkLuaMap "<leader>," "Snacks.picker.buffers()" "Buffers")
        (mkLuaMap "<leader>/" "Snacks.picker.grep()" "Grep")
        (mkLuaMap "<leader>:" "Snacks.picker.command_history()" "Command History")
        (mkLuaMap "<leader>e" "Snacks.explorer()" "Explorer")
        (mkLuaMap "<leader>fr" "Snacks.picker.recent()" "Recent Files")
        (mkLuaMap "<leader>sb" "Snacks.picker.lines()" "Buffer Lines")
        (
          (mkLuaMap "<leader>sw" "Snacks.picker.grep_word()" "Visual Selection or Word")
          // {
            mode = [
              "n"
              "x"
            ];
          }
        )
        (mkLuaMap "<leader>sh" "Snacks.picker.help()" "Help Pages")
        (mkLuaMap "<leader>sk" "Snacks.picker.keymaps()" "Keymaps")
        (mkLuaMap "<leader>sR" "Snacks.picker.resume()" "Resume")
        (mkLuaMap "<leader>gs" "Snacks.picker.git_status()" "Git Status")
        (mkLuaMap "<leader>gd" "Snacks.picker.git_diff()" "Git Diff")
        (mkLuaMap "<leader>gl" "Snacks.picker.git_log()" "Git Log")
        (mkLuaMap "<leader>gb" "Snacks.picker.git_branches()" "Git Branches")
        (mkLuaMap "<leader>gf" "Snacks.picker.git_log_file()" "Git File History")
        (mkLuaMap "<leader>gg" "Snacks.lazygit()" "Lazygit")
        (mkLuaMap "<leader>ghn" ''require("gitsigns").nav_hunk("next")'' "Next Hunk")
        (mkLuaMap "<leader>ghN" ''require("gitsigns").nav_hunk("prev")'' "Previous Hunk")
        (mkLuaMap "<leader>ghp" ''require("gitsigns").preview_hunk()'' "Preview Hunk")
        (mkLuaMap "<leader>ghs" ''require("gitsigns").stage_hunk()'' "Stage Hunk")
        (mkLuaMap "<leader>ghr" ''require("gitsigns").reset_hunk()'' "Reset Hunk")
        (mkLuaMap "<leader>ghb" ''require("gitsigns").blame_line()'' "Blame Line")
        (mkLuaMap "<leader>cf" ''require("conform").format({ async = true })'' "Format Buffer")
        (mkLuaMap "<leader>cd" "vim.diagnostic.open_float()" "Diagnostic Details")
        (mkLuaMap "<leader>sd" "Snacks.picker.diagnostics()" "Workspace Diagnostics")
        (mkLuaMap "<leader>sD" "Snacks.picker.diagnostics_buffer()" "Buffer Diagnostics")
        {
          key = "<leader>y";
          mode = [
            "n"
            "x"
          ];
          action = ''"+y'';
          options.desc = "Copy to Clipboard";
        }
      ];

      plugins = {
        tmux-navigator.enable = true;
        mini-ai.enable = true;
        mini-pairs.enable = true;
        lspconfig.enable = true;
        blink-cmp = {
          enable = true;
          setupLspCapabilities = false;
          settings.keymap.preset = "super-tab";
        };
        conform-nvim = {
          enable = true;
          settings = {
            formatters_by_ft = {
              nix = [ "nixfmt" ];
              sh = [ "shfmt" ];
            };
          };
        };
        gitsigns.enable = true;
        lualine = {
          enable = true;
          settings.options = {
            globalstatus = true;
            theme.__raw = ''
              (function()
                local theme = require("lualine.themes.NeoSolarized")
                theme.visual.a.bg = "${colors.yellow}"
                return theme
              end)()
            '';
          };
        };
        noice = {
          enable = true;
          settings.presets = {
            bottom_search = true;
            command_palette = true;
            long_message_to_split = true;
          };
        };
        snacks = {
          enable = true;
          settings = {
            explorer.enabled = true;
            picker.enabled = true;
            scroll.enabled = true;
          };
        };
        treesitter = {
          enable = true;
          highlight.enable = true;
          grammarPackages = with config.programs.nixvim.plugins.treesitter.package.builtGrammars; [
            bash
            diff
            json
            lua
            markdown
            markdown_inline
            nix
            query
            regex
            vim
            vimdoc
            yaml
          ];
        };
        ts-comments.enable = true;
        web-devicons.enable = true;
        which-key.enable = true;

        lint = {
          enable = true;
          lintersByFt.sh = [ "shellcheck" ];
        };
      };
    };
  };
}
