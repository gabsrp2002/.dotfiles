-- Tab config
vim.opt.expandtab = true
vim.opt.smarttab = true
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.softtabstop = 4

-- Auto update when file changes
vim.opt.autoread = true

-- Set the scroll offset
vim.opt.so = 7

-- Disable unused providers
vim.g.loaded_python3_provider = 0
vim.g.loaded_perl_provider = 0
vim.g.loaded_node_provider = 0
vim.g.loaded_ruby_provider = 0

-- Copy to clipboard
vim.schedule(function()
  vim.opt.clipboard = "unnamedplus"
end)

-- Set leader
vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- Better splitting
vim.opt.splitbelow = true
vim.opt.splitright = true

-- Set numbers
vim.opt.nu = true
vim.opt.rnu = true

-- Don't show mode
vim.opt.showmode = false

-- Set encoding
vim.opt.encoding = "UTF-8"

-- Disable mouse
vim.opt.mouse = ""

-- Case-insensitive searching
vim.opt.ignorecase = true
vim.opt.smartcase = true

-- Preview substitutions in a split window
vim.opt.inccommand = "split"

-- Decrease updatetime
vim.opt.updatetime = 250

-- Keep cursor in the same indent level
vim.opt.breakindent = true

-- Set undofile
vim.opt.undofile = true

-- LSP diagnostic signs
vim.diagnostic.config({
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = " ",
      [vim.diagnostic.severity.WARN] = " ",
      [vim.diagnostic.severity.HINT] = " ",
      [vim.diagnostic.severity.INFO] = " ",
    },
  },
})
