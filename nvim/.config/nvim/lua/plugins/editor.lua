return {
  {
    url = "https://codeberg.org/andyg/leap.nvim",
    config = function()
      local leap = require("leap")
      leap.opts.equivalence_classes = { " \t\r\n", "aáàãâ", "eéê", "oóôõ", "ií", "uú" }

      vim.keymap.set({ "n", "x", "o" }, "s", "<Plug>(leap)")
      vim.keymap.set("n", "S", "<Plug>(leap-from-window)")
    end,
  },
  {
    "kylechui/nvim-surround",
    version = "*",
    init = function()
      vim.g.nvim_surround_no_visual_mappings = true
    end,
    keys = {
      { "<C-g>s", nil, mode = "i" },
      { "<C-g>S", nil, mode = "i" },
      { "ys", nil, mode = "n" },
      { "yss", nil, mode = "n" },
      { "yS", nil, mode = "n" },
      { "ySS", nil, mode = "n" },
      { "<leader>s", "<Plug>(nvim-surround-visual)", mode = "x", desc = "Add a surrounding pair around a visual selection" },
      { "g<leader>s", "<Plug>(nvim-surround-visual-line)", mode = "x", desc = "Add a surrounding pair around a visual selection, on new lines" },
      { "ds", nil, mode = "n" },
      { "cs", nil, mode = "n" },
      { "cS", nil, mode = "n" },
    },
  },
  {
    "chrisgrieser/nvim-spider",
    keys = {
      { "w", "<cmd>lua require('spider').motion('w')<CR>", mode = { "n", "o", "x" }, desc = "Spider-w" },
      { "e", "<cmd>lua require('spider').motion('e')<CR>", mode = { "n", "o", "x" }, desc = "Spider-e" },
      { "b", "<cmd>lua require('spider').motion('b')<CR>", mode = { "n", "o", "x" }, desc = "Spider-b" },
      { "ge", "<cmd>lua require('spider').motion('ge')<CR>", mode = { "n", "o", "x" }, desc = "Spider-ge" },
    },
  },
  {
    "mcauley-penney/visual-whitespace.nvim",
    event = "ModeChanged *:[vV]",
    config = true,
  },
  {
    "windwp/nvim-autopairs",
    dependencies = { "hrsh7th/nvim-cmp" },
    event = "InsertEnter",
    config = function()
      local Rule = require("nvim-autopairs.rule")
      local npairs = require("nvim-autopairs")
      local cond = require("nvim-autopairs.conds")
      local ts_conds = require("nvim-autopairs.ts-conds")
      npairs.setup({
        disable_filetype = { "TelescopePrompt", "vim", "alpha", "netrw", "oil" },
        ignored_next_char = "[%w%.]",
        check_ts = true,
        ts_config = {
          lua = { "string", "comment" },
          python = { "string", "comment" },
          javascript = { "template_string" },
        },
      })

      -- Adds pair for tex file
      local textypes = { "tex", "latex", "plaintex" }
      npairs.add_rules({
        Rule("$", "$", textypes)
          -- add a pair if it's not already in an inline_formula (example 2)
          :with_pair(
            ts_conds.is_not_ts_node({ "inline_formula" })
          )
          -- move right when repeating $
          :with_move(cond.done())
          -- disable adding a newline when you press <cr>
          :with_cr(cond.none()),
        Rule("\\[", "\\]", textypes):with_cr(cond.none()):with_pair(ts_conds.is_not_ts_node({ "comment" })),
        Rule("\\(", "\\)", textypes):with_cr(cond.none()):with_pair(ts_conds.is_not_ts_node({ "comment" })),
        npairs.get_rule("{"):replace_endpair(function(opts)
          -- Checks if current filetype is a tex one
          local is_tex = false
          for _, value in pairs(textypes) do
            if value == vim.bo.filetype then
              is_tex = true
              break
            end
          end

          if not is_tex then
            return "}"
          end

          if string.find(opts.text, "\\begin%{$") then
            return ""
          end

          return "}"
        end),
        Rule("\\begin%{[^{]*}$", "", textypes)
          :replace_endpair(function(opts)
            local env_name = string.match(opts.text, "%{[^{]*}$")

            return "\\end" .. env_name
          end)
          :use_regex(cond.done())
          :with_cr(cond.done())
          :with_pair(ts_conds.is_not_ts_node({ "comment" })),
      })

      -- Make <CR> works fine with cmp
      local cmp_autopairs = require("nvim-autopairs.completion.cmp")
      local cmp = require("cmp")
      cmp.event:on("confirm_done", cmp_autopairs.on_confirm_done())
    end,
  },
  {
    "gbprod/substitute.nvim",
    keys = {
      { "cx", nil },
      { "cxx", nil },
      { "X", nil, mode = "v" },
      { "cxc", nil },
    },
    config = function()
      require("substitute").setup()
      vim.keymap.set("n", "cx", require("substitute.exchange").operator, { noremap = true })
      vim.keymap.set("n", "cxx", require("substitute.exchange").line, { noremap = true })
      vim.keymap.set("v", "X", require("substitute.exchange").visual, { noremap = true })
      vim.keymap.set("n", "cxc", require("substitute.exchange").cancel, { noremap = true })
    end,
  },
  {
    "mbbill/undotree",
    keys = {
      { "<leader>uu", vim.cmd.UndotreeToggle },
    },
  },
}
