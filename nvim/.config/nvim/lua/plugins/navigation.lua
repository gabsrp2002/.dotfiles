return {
  {
    "nvim-telescope/telescope.nvim",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-tree/nvim-web-devicons",
      "nvim-lua/popup.nvim",
      "BurntSushi/ripgrep",
      "nvim-telescope/telescope-ui-select.nvim",
      { "nvim-telescope/telescope-fzf-native.nvim", build = "make" },
    },
    cmd = "Telescope",
    keys = {
      { "<leader>tf", ":Telescope find_files<CR>" },
      { "<leader>tr", ":Telescope oldfiles<CR>" },
      { "<leader>tk", ":Telescope keymaps<CR>" },
      { "<leader>bb", ":Telescope buffers<CR>" },
      { "<leader>tw", ":Telescope grep_string<CR>" },
      { "<leader>tg", ":Telescope live_grep<CR>" },
      { "<leader>dd", ":Telescope diagnostics<CR>" },
      { "gd", ":Telescope lsp_definitions<CR>" },
      { "gi", ":Telescope lsp_implementations<CR>" },
      { "gr", ":Telescope lsp_references<CR>" },
      { "gt", ":Telescope lsp_type_definitions<CR>" },
    },
    config = function()
      require("telescope").setup({
        extensions = {
          ["ui-select"] = {
            require("telescope.themes").get_dropdown(),
          },
          fzf = {
            fuzzy = true, -- false will only do exact matching
            override_generic_sorter = true, -- override the generic sorter
            override_file_sorter = true, -- override the file sorter
            case_mode = "smart_case", -- or "ignore_case" or "respect_case"
          },
        },
        defaults = {
          vimgrep_arguments = {
            "rg",
            "--hidden",
            "--color=never",
            "--no-heading",
            "--with-filename",
            "--line-number",
            "--column",
            "--smart-case",
            "-g",
            "!.git",
          },
        },
        pickers = {
          find_files = {
            find_command = { "rg", "--files", "--hidden", "-g", "!.git" },
            follow = true,
          },
        },
      })
      require("telescope").load_extension("ui-select")
      require("telescope").load_extension("fzf")
    end,
  },
  {
    "echasnovski/mini.files",
    version = "*",
    lazy = true,
    opts = {
      content = {
        filter = function(entry)
          return entry.name ~= ".DS_Store" and entry.name ~= ".git" and entry.name ~= ".direnv"
        end,
      },
      mappings = {
        close = "q",
        go_in = "",
        go_in_plus = "<cr>",
        go_out = "",
        go_out_plus = "-",
        reset = "<bs>",
        reveal_cwd = "@",
        show_help = "g?",
        synchronize = "=",
        trim_left = "<",
        trim_right = ">",
      },
    },
    keys = {
      {
        "-",
        function()
          require("mini.files").open(vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":p:h"), false)
        end,
        { noremap = true, silent = true },
      },
    },
    init = function()
      vim.api.nvim_create_autocmd("BufEnter", {
        group = vim.api.nvim_create_augroup("MiniFilesStartDirectory", { clear = true }),
        desc = "Start Mini Files with directory",
        once = true,
        callback = function()
          if package.loaded["mini.files"] then
            return
          else
            if vim.fn.argc() ~= 1 then
              return
            end

            local dir_name = vim.fn.argv(0)
            if type(dir_name) ~= "string" then
              return
            end

            local stats = vim.uv.fs_stat(dir_name)
            if stats and stats.type == "directory" then
              require("mini.files").open(vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":p:h"), false)
            end
          end
        end,
      })
    end,
  },
  {
    "christoomey/vim-tmux-navigator",
    cmd = {
      "TmuxNavigateLeft",
      "TmuxNavigateDown",
      "TmuxNavigateUp",
      "TmuxNavigateRight",
      "TmuxNavigatePrevious",
    },
    keys = {
      { "<c-h>", "<cmd><C-U>TmuxNavigateLeft<cr>" },
      { "<c-j>", "<cmd><C-U>TmuxNavigateDown<cr>" },
      { "<c-k>", "<cmd><C-U>TmuxNavigateUp<cr>" },
      { "<c-l>", "<cmd><C-U>TmuxNavigateRight<cr>" },
      { "<c-\\>", "<cmd><C-U>TmuxNavigatePrevious<cr>" },
    },
  },
}
