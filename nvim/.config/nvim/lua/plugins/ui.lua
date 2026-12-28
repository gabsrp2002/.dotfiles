return {
  {
    "catppuccin/nvim",
    name = "catppuccin",
    priority = 1000,
    config = function()
      local function get_active_theme()
        local f = io.open(vim.fn.expand("~/.config/theme/current"), "r")
        if not f then
          return "catppuccin"
        end
        local name = f:read("*l") or "catppuccin"
        f:close()
        return name:gsub("%s+", "")
      end

      local function load_palette(name)
        local path = vim.fn.expand("~/.local/share/themes/palettes/" .. name .. ".json")
        local f = io.open(path, "r")
        if not f then
          return nil
        end
        local raw = f:read("*a")
        f:close()
        local ok, data = pcall(vim.json.decode, raw)
        if not ok or not data or not data.colors then
          return nil
        end
        return data.colors
      end

      local color_overrides = {}
      local active = get_active_theme()
      local p = load_palette(active)
      if p then
        local keys = {
          "base",
          "mantle",
          "crust",
          "surface0",
          "surface1",
          "surface2",
          "overlay0",
          "overlay1",
          "overlay2",
          "subtext0",
          "subtext1",
          "text",
          "rosewater",
          "flamingo",
          "pink",
          "mauve",
          "red",
          "maroon",
          "peach",
          "yellow",
          "green",
          "teal",
          "sky",
          "sapphire",
          "blue",
          "lavender",
        }
        local mocha = {}
        for _, key in ipairs(keys) do
          if p[key] then
            mocha[key] = p[key]
          end
        end
        color_overrides = { mocha = mocha }
      end

      require("catppuccin").setup({
        flavour = "mocha",
        float = {
          transparent = true,
          solid = false,
        },
        transparent_background = true,
        show_end_of_buffer = false,
        term_colors = false,
        dim_inactive = {
          enabled = false,
          shade = "dark",
          percentage = 0.15,
        },
        no_italic = false,
        no_bold = false,
        no_underline = false,
        styles = {
          comments = { "italic" },
          conditionals = { "italic" },
          loops = {},
          functions = { "bold" },
          keywords = { "italic" },
          strings = { "italic" },
          variables = {},
          numbers = {},
          booleans = {},
          properties = {},
          types = {},
          operators = {},
        },
        color_overrides = color_overrides,
        custom_highlights = {},
        integrations = {
          cmp = true,
          gitsigns = true,
          leap = true,
          mini = { enabled = true },
          rainbow_delimiters = true,
          snacks = { enabled = true },
          telescope = { enabled = true },
          treesitter = true,
          lsp_trouble = true,
        },
      })
      vim.cmd.colorscheme("catppuccin")
    end,
  },

  {
    "nvim-lualine/lualine.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    init = function()
      local refresh_callback = function()
        -- Requires lualine now to lazyload it
        vim.defer_fn(function()
          local ft = vim.bo.filetype
          local ignore_filetypes = {
            "TelescopePrompt",
            "help",
            "qf",
            "lazy",
            "minifiles",
          }

          if vim.tbl_contains(ignore_filetypes, ft) then
            return
          end
          require("lualine").refresh()
        end, 50)
      end

      local refresh_group = vim.api.nvim_create_augroup("LualineRefresh", { clear = true })

      vim.api.nvim_create_autocmd({
        "BufReadPost",
        "BufWritePost",
        "FileChangedShellPost",
        "VimResized",
        "ModeChanged",
        "LspAttach",
        "LspDetach",
      }, {
        group = refresh_group,
        desc = "Lualine refresh group",
        callback = refresh_callback,
      })

      vim.api.nvim_create_autocmd("User", {
        pattern = "WindowMaximized",
        group = refresh_group,
        desc = "Lualine Refresh group",
        callback = refresh_callback,
      })
    end,
    config = function()
      local lualine = require("lualine")

      local colors = require("catppuccin.palettes").get_palette("mocha")
      local conditions = {
        buffer_not_empty = function()
          return vim.fn.empty(vim.fn.expand("%:t")) ~= 1
        end,
        check_git_workspace = function()
          local filepath = vim.fn.expand("%:p:h")
          local gitdir = vim.fn.finddir(".git", filepath .. ";")
          return gitdir and #gitdir > 0 and #gitdir < #filepath
        end,
        start_up_dashboard = function()
          local buf_ft = vim.bo.filetype
          return buf_ft ~= "snacks_dashboard"
        end,
      }

      local mode_color = {
        n = colors.red,
        i = colors.green,
        v = colors.blue,
        ["\22"] = colors.blue,
        V = colors.blue,
        c = colors.pink,
        no = colors.red,
        s = colors.yellow,
        S = colors.yellow,
        ["\19"] = colors.yellow,
        ic = colors.yellow,
        R = colors.teal,
        Rv = colors.teal,
        cv = colors.red,
        ce = colors.red,
        r = colors.sky,
        rm = colors.sky,
        ["r?"] = colors.sky,
        ["!"] = colors.red,
        t = colors.blue,
      }
      local mode_name = {
        n = "NORMAL",
        i = "INSERT",
        v = "VIRTUAL",
        ["\22"] = "VIRTUAL",
        V = "VIRTUAL",
        c = "COMMAND",
        s = "SELECT",
        S = "SELECT",
        ["\19"] = "SELECT",
        ic = "INSERT",
        R = "REPLACE",
        Rv = "REPLACE",
        ["!"] = "SHELL",
        t = "TERMINAL",
      }

      -- Config
      local catppuccin_mocha_theme = require("lualine.themes.catppuccin-mocha")
      catppuccin_mocha_theme.normal.c.bg = nil
      catppuccin_mocha_theme.inactive.c.bg = nil
      local config = {
        options = {
          -- Disable sections and component separators
          component_separators = "",
          section_separators = "",
          theme = catppuccin_mocha_theme,
          globalstatus = true,
          refresh = {
            statusline = 999999999,
            tabline = 999999999,
            winbar = 999999999,
            refresh_time = 16, -- ~60fps
            events = { "VimEnter" },
          },
        },
        sections = {
          -- these are to remove the defaults
          lualine_a = {},
          lualine_b = {},
          lualine_y = {},
          lualine_z = {},
          -- These will be filled later
          lualine_c = {},
          lualine_x = {},
        },
        inactive_sections = {
          -- these are to remove the defaults
          lualine_a = {},
          lualine_b = {},
          lualine_y = {},
          lualine_z = {},
          lualine_c = {},
          lualine_x = {},
        },
      }

      -- Inserts a component in lualine_c at left section
      local function ins_left(component)
        table.insert(config.sections.lualine_c, component)
      end

      -- Inserts a component in lualine_x ot right section
      local function ins_right(component)
        table.insert(config.sections.lualine_x, component)
      end

      ins_left({
        -- mode component
        function()
          -- auto change color according to neovims mode
          local mode = vim.fn.mode()
          local bg = mode_color[mode] or colors.red
          vim.api.nvim_command("hi! LualineMode guifg=" .. colors.surface0 .. " guibg=" .. bg)
          return mode_name[mode] or mode
        end,
        color = "LualineMode",
        padding = { right = 1, left = 1 },
        cond = conditions.start_up_dashboard,
      })

      ins_left({ "location", padding = { left = 1 } })

      ins_left({
        function()
          return vim.t.maximized and "  " or ""
        end,
      })

      ins_left({
        "diagnostics",
        sources = { "nvim_diagnostic" },
        symbols = { Error = " ", Warn = " ", Hint = " ", Info = " " },
        diagnostics_color = {
          color_error = { fg = colors.red },
          color_warn = { fg = colors.yellow },
          color_info = { fg = colors.sky },
        },
        padding = { left = 1 },
      })

      -- Insert mid section. You can make any number of sections in neovim :)
      -- for lualine it's any number greater then 2
      ins_left({
        function()
          return "%="
        end,
        padding = { right = 1 },
      })

      ins_left({
        -- Lsp server name .
        function()
          local msg = "No Active Lsp"
          local clients = vim.lsp.get_clients({
            bufnr = vim.api.nvim_get_current_buf(),
          })
          if clients == nil or next(clients) == nil then
            return msg
          end

          local ignore = {
            "GitHub Copilot",
          }

          local seen = {}
          local curr_buf_clients = {}
          for _, client in ipairs(clients) do
            if not seen[client.name] and not vim.tbl_contains(ignore, client.name) then
              seen[client.name] = true
              table.insert(curr_buf_clients, client.name)
            end
          end

          if next(curr_buf_clients) == nil then
            return msg
          end

          return "[" .. table.concat(curr_buf_clients, ", ") .. "]"
        end,
        icon = " ",
        color = { fg = colors.text, gui = "bold" },
        cond = conditions.start_up_dashboard,
      })

      ins_right({
        "branch",
        icon = "",
        color = { fg = colors.teal, gui = "bold" },
        cond = conditions.check_git_workspace,
      })

      ins_right({
        "diff",
        symbols = { added = " ", modified = " ", removed = " " },
        diff_color = {
          added = { fg = colors.green },
          modified = { fg = colors.blue },
          removed = { fg = colors.red },
        },
        cond = conditions.check_git_workspace,
      })

      ins_right({
        function()
          -- auto change color according to neovims mode
          local fg = mode_color[vim.fn.mode()] or colors.red
          vim.api.nvim_command("hi! LualineEndMode guifg=" .. fg)
          return "▊"
        end,
        color = "LualineEndMode",
        padding = { left = 0 },
        cond = conditions.start_up_dashboard,
      })

      lualine.setup(config)
    end,
  },

  {
    "akinsho/bufferline.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    event = "BufReadPre",
    config = function()
      vim.opt.termguicolors = true
      require("bufferline").setup({
        highlights = require("catppuccin.special.bufferline").get_theme(),
        options = {
          mode = "buffers",
          buffer_close_icon = "",
          modified_icon = "●",
          close_icon = "",
          left_trunc_marker = "",
          right_trunc_marker = "",
        },
      })
      vim.keymap.set("n", "<leader>tc", ":BufferLinePick<CR>", { noremap = true, silent = true })
    end,
  },

  {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,
    opts = {
      bigfile = { enabled = true },
      dashboard = {
        enabled = true,
        preset = {
          keys = {
            { icon = " ", key = "f", desc = "Find File", action = ":lua Snacks.dashboard.pick('files')" },
            { icon = " ", key = "n", desc = "New File", action = ":ene | startinsert" },
            { icon = " ", key = "g", desc = "Find Text", action = ":lua Snacks.dashboard.pick('live_grep')" },
            { icon = " ", key = "r", desc = "Recent Files", action = ":lua Snacks.dashboard.pick('oldfiles')" },
            {
              icon = " ",
              key = "c",
              desc = "Config",
              action = ":lua Snacks.dashboard.pick('files', { cwd = vim.fn.stdpath('config') })",
            },
            { icon = "󰒲 ", key = "L", desc = "Lazy", action = ":Lazy", enabled = package.loaded.lazy ~= nil },
            { icon = " ", key = "q", desc = "Quit", action = ":qa" },
          },
        },
      },
      notifier = {
        enabled = true,
      },
      quickfile = { enabled = true },
      statuscolumn = { enabled = true },
      words = { enabled = true },
      styles = {
        notification = {
          wo = { wrap = true },
        },
      },
    },
    keys = {
      {
        "<leader>.",
        function()
          Snacks.scratch()
        end,
        desc = "Toggle Scratch Buffer",
      },
      {
        "<leader>in",
        function()
          Snacks.dashboard.open()
        end,
        desc = "Open dashboard",
      },
      {
        "<leader>bs",
        function()
          Snacks.scratch.select()
        end,
        desc = "Select Scratch Buffer",
      },
      {
        "<leader>n",
        function()
          Snacks.notifier.show_history()
        end,
        desc = "Notification History",
      },
      {
        "<leader>bd",
        function()
          Snacks.bufdelete()
        end,
        desc = "Delete Buffer",
      },
      {
        "<leader>cR",
        function()
          Snacks.rename.rename_file()
        end,
        desc = "Rename File",
      },
      {
        "<leader>gB",
        function()
          Snacks.gitbrowse()
        end,
        desc = "Git Browse",
      },
      {
        "<leader>gb",
        function()
          Snacks.git.blame_line()
        end,
        desc = "Git Blame Line",
      },
      {
        "<leader>gf",
        function()
          Snacks.lazygit.log_file()
        end,
        desc = "Lazygit Current File History",
      },
      {
        "<leader>gg",
        function()
          Snacks.lazygit()
        end,
        desc = "Lazygit",
      },
      {
        "<leader>gl",
        function()
          Snacks.lazygit.log()
        end,
        desc = "Lazygit Log (cwd)",
      },
      {
        "<leader>un",
        function()
          Snacks.notifier.hide()
        end,
        desc = "Dismiss All Notifications",
      },
      {
        "]]",
        function()
          Snacks.words.jump(vim.v.count1)
        end,
        desc = "Next Reference",
        mode = { "n", "t" },
      },
      {
        "[[",
        function()
          Snacks.words.jump(-vim.v.count1)
        end,
        desc = "Prev Reference",
        mode = { "n", "t" },
      },
      {
        "<leader>N",
        desc = "Neovim News",
        function()
          Snacks.win({
            file = vim.api.nvim_get_runtime_file("doc/news.txt", false)[1],
            width = 0.6,
            height = 0.6,
            wo = {
              spell = false,
              wrap = false,
              signcolumn = "yes",
              statuscolumn = " ",
              conceallevel = 3,
            },
          })
        end,
      },
    },
    init = function()
      vim.api.nvim_create_autocmd("User", {
        pattern = "VeryLazy",
        callback = function()
          -- Setup some globals for debugging (lazy-loaded)
          _G.dd = function(...)
            Snacks.debug.inspect(...)
          end
          _G.bt = function()
            Snacks.debug.backtrace()
          end
          vim.print = _G.dd -- Override print to use snacks for `:=` command

          -- Create some toggle mappings
          Snacks.toggle.option("spell", { name = "Spelling" }):map("<leader>us")
          Snacks.toggle.option("wrap", { name = "Wrap" }):map("<leader>uw")
          Snacks.toggle.option("relativenumber", { name = "Relative Number" }):map("<leader>uL")
          Snacks.toggle.diagnostics():map("<leader>ud")
          Snacks.toggle.line_number():map("<leader>ul")
          Snacks.toggle
            .option("conceallevel", { off = 0, on = vim.o.conceallevel > 0 and vim.o.conceallevel or 2 })
            :map("<leader>uc")
          Snacks.toggle.treesitter():map("<leader>uT")
          -- Snacks.toggle.option("background", { off = "light", on = "dark", name = "Dark Background" }):map("<leader>ub")
          Snacks.toggle.inlay_hints():map("<leader>uh")
        end,
      })
    end,
  },
}
