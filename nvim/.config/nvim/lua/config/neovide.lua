if vim.g.neovide then
  vim.o.guifont = "JetBrainsMono Nerd Font:h18"
  local alpha = function()
    return string.format("%x", math.floor(255 * (vim.g.transparency or 0.8)))
  end
  vim.g.neovide_opacity = 0.0
  vim.g.transparency = 0.8
  local theme_bg = "#1e1e2e"
  local tf = io.open(vim.fn.expand("~/.config/theme/current"), "r")
  if tf then
    local name = (tf:read("*l") or ""):gsub("%s+", "")
    tf:close()
    local pf = io.open(vim.fn.expand("~/.local/share/themes/palettes/" .. name .. ".json"), "r")
    if pf then
      local raw = pf:read("*a")
      pf:close()
      local ok, data = pcall(vim.json.decode, raw)
      if ok and data and data.colors and data.colors.base then
        theme_bg = data.colors.base:lower()
      end
    end
  end
  vim.g.neovide_background_color = theme_bg .. alpha()

  vim.g.neovide_hide_mouse_when_typing = true

  vim.g.neovide_cursor_vfx_mode = "sonicboom"
end
