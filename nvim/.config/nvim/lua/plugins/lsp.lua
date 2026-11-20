return {
  {
    "folke/lazydev.nvim",
    ft = "lua",
    opts = {
      library = {
        { path = "${3rd}/luv/library", words = { "vim%.uv" } },
      },
    },
  },
  {
    "neovim/nvim-lspconfig",
    dependencies = { "hrsh7th/cmp-nvim-lsp" },
    event = { "BufReadPre", "BufNewFile" },
    config = function()
      local root_pattern = function(root_markers, single_file_support)
        return function(bufnr, on_dir)
          local project_root = vim.fs.root(bufnr, root_markers)

          if project_root then
            on_dir(project_root)
            return
          end

          if single_file_support then
            on_dir(vim.fn.getcwd())
          end
        end
      end
      local capabilities = require("cmp_nvim_lsp").default_capabilities()
      local servers = {
        "pyright",
        "clangd",
        "texlab",
        "cssls",
        "html",
      }

      for _, server in ipairs(servers) do
        vim.lsp.config(server, { capabilities = capabilities })
        vim.lsp.enable(server)
      end

      vim.lsp.config("lua_ls", {
        capabilities = capabilities,
        settings = {
          Lua = {
            diagnostics = {
              globals = { "vim", "use", "Snacks" },
            },
          },
        },
      })

      vim.lsp.config("denols", {
        capabilities = capabilities,
        root_dir = root_pattern({ "deno.json", "deno.jsonc" }),
      })

      vim.lsp.config("ts_ls", {
        capabilities = capabilities,
        root_dir = root_pattern({ "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb", "bun.lock" }),
      })

      vim.lsp.enable({ "lua_ls", "denols", "ts_ls" })
    end,
  },
  {
    "folke/trouble.nvim",
    opts = {}, -- for default options, refer to the configuration section for custom setup.
    cmd = "Trouble",
    keys = {
      {
        "<leader>xx",
        "<cmd>Trouble diagnostics toggle<cr>",
        desc = "Diagnostics (Trouble)",
      },
      {
        "<leader>xX",
        "<cmd>Trouble diagnostics toggle filter.buf=0<cr>",
        desc = "Buffer Diagnostics (Trouble)",
      },
      {
        "<leader>cs",
        "<cmd>Trouble symbols toggle focus=false<cr>",
        desc = "Symbols (Trouble)",
      },
      {
        "<leader>cl",
        "<cmd>Trouble lsp toggle focus=false win.position=right<cr>",
        desc = "LSP Definitions / references / ... (Trouble)",
      },
      {
        "<leader>xL",
        "<cmd>Trouble loclist toggle<cr>",
        desc = "Location List (Trouble)",
      },
      {
        "<leader>xQ",
        "<cmd>Trouble qflist toggle<cr>",
        desc = "Quickfix List (Trouble)",
      },
    },
  },
  {
    "mhartington/formatter.nvim",
    config = function()
      local util = require("formatter.util")

      local clang_formatter = function()
        return {
          exe = "clang-format",
          args = {
            "-assume-filename",
            util.escape_path(util.get_current_buffer_file_name()),
            "-style",
            "Google",
          },
          stdin = true,
          try_node_modules = true,
        }
      end

      local search_ancestors = function(filename, pattern)
        local current_dir = vim.fn.fnamemodify(filename, ":p:h")
        while current_dir ~= "/" do
          local file_path = current_dir .. "/" .. pattern
          if vim.fn.filereadable(file_path) == 1 then
            return file_path
          end
          current_dir = vim.fn.fnamemodify(current_dir, ":h")
        end
        return nil
      end

      require("formatter").setup({
        -- Enable or disable logging
        logging = true,
        -- Set the log level
        log_level = vim.log.levels.WARN,
        -- All formatter configurations are opt-in
        filetype = {
          lua = {
            function()
              return {
                exe = "stylua",
                args = {
                  "--search-parent-directories",
                  "--stdin-filepath",
                  util.escape_path(util.get_current_buffer_file_path()),
                  "--indent-type=Spaces",
                  "--indent-width=2",
                  "--",
                  "-",
                },
                stdin = true,
              }
            end,
          },
          python = {
            function()
              return {
                exe = "black",
                args = { "--line-length", "79", "-q", "-" },
                stdin = true,
              }
            end,
          },
          c = {
            clang_formatter,
          },
          cpp = {
            clang_formatter,
          },
          html = {
            require("formatter.filetypes.html").prettier,
          },
          javascript = {
            require("formatter.filetypes.javascript").prettier,
          },
          css = {
            require("formatter.filetypes.css").prettier,
          },
          typescript = {
            require("formatter.filetypes.typescript").eslint_d,
          },
          typescriptreact = {
            require("formatter.filetypes.typescriptreact").prettier,
          },
          markdown = {
            require("formatter.filetypes.markdown").prettier,
          },
          json = {
            require("formatter.filetypes.json").fixjson,
          },
          jsonc = {
            require("formatter.filetypes.json").fixjson,
          },
          tex = {
            function()
              return {
                exe = "latexindent",
                args = {
                  "-l",
                  "-m",
                  "-y=\"modifyLineBreaks:textWrapOptions:columns: 120,defaultIndent: '    '\"",
                },
                stdin = true,
              }
            end,
          },
          go = {
            require("formatter.filetypes.go").gofmt,
          },
          swift = {
            function()
              local current_file = util.get_current_buffer_file_path()
              local config_path = search_ancestors(current_file, ".swiftformat")

              local args = {
                util.escape_path(current_file),
                "--output",
                "stdout",
              }

              if config_path then
                table.insert(args, "--config")
                table.insert(args, config_path)
              end

              local binary_path = search_ancestors(current_file, ".deps/swiftformat/swiftformat")

              return {
                exe = binary_path or "swiftformat",
                args = args,
                stdin = true,
              }
            end,
          },
          toml = {
            require("formatter.filetypes.toml").taplo,
          },
          ["*"] = {
            require("formatter.filetypes.any").remove_trailing_whitespace,
          },
        },
      })
    end,
    keys = {
      { "<leader>f", ":Format<CR>", silent = true, noremap = true },
    },
  },
}
