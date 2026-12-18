local M = {}

local palettes = {
  light = {
    base00 = "#eff1f5",
    base01 = "#e6e9ef",
    base02 = "#dce0e8",
    base03 = "#6a6d82",
    base04 = "#5c5f77",
    base05 = "#4c4f69",
    base06 = "#4c4f69",
    base07 = "#4c4f69",
    base08 = "#d20f39",
    base09 = "#b6371e",
    base0A = "#9a5f03",
    base0B = "#287b13",
    base0C = "#0673b4",
    base0D = "#145ff5",
    base0E = "#8839ef",
    base0F = "#b80028",
    bg = "#eff1f5",
    surface = "#e6e9ef",
    text = "#4c4f69",
    accent = "#8839ef",
    secondary = "#7b6e9f",
    tertiary = "#be408f",
    error = "#d20f39",
    red = "#d20f39",
    green = "#287b13",
    yellow = "#9a5f03",
    blue = "#145ff5",
    magenta = "#8839ef",
    cyan = "#0673b4",
  },
  dark = {
    base00 = "#11111b",
    base01 = "#181825",
    base02 = "#1e1e2e",
    base03 = "#a6adc8",
    base04 = "#bac2de",
    base05 = "#cdd6f4",
    base06 = "#cdd6f4",
    base07 = "#cdd6f4",
    base08 = "#f38ba8",
    base09 = "#f6b6ac",
    base0A = "#f9e2af",
    base0B = "#a6e3a1",
    base0C = "#74c7ec",
    base0D = "#89b4fa",
    base0E = "#cba6f7",
    base0F = "#fcabc1",
    bg = "#11111b",
    surface = "#181825",
    text = "#cdd6f4",
    accent = "#cba6f7",
    secondary = "#e3d3f7",
    tertiary = "#f7a6d2",
    error = "#f38ba8",
    red = "#f38ba8",
    green = "#a6e3a1",
    yellow = "#f9e2af",
    blue = "#89b4fa",
    magenta = "#cba6f7",
    cyan = "#74c7ec",
  },
}

local state = _G.omniwm_state or {}
_G.omniwm_state = state

local see_through = {
  "Normal", "NormalNC", "SignColumn", "EndOfBuffer", "LineNr", "FoldColumn",
  "CursorLineNr", "CursorLineSign", "CursorLineFold",
}

local function picker_highlights(c)
  return {
    TelescopeNormal = { link = "NormalFloat" },
    TelescopeBorder = { link = "FloatBorder" },
    TelescopeTitle = { fg = c.bg, bg = c.base0D, bold = true },
    TelescopePromptPrefix = { fg = c.base0D },
    TelescopeSelection = { link = "CursorLine" },
    TelescopeMatching = { fg = c.base0A, bold = true },
    MiniPickNormal = { link = "NormalFloat" },
    MiniPickBorder = { link = "FloatBorder" },
    MiniPickBorderText = { fg = c.base0D, bold = true },
    MiniPickPrompt = { fg = c.base05 },
    MiniPickMatchCurrent = { link = "CursorLine" },
    MiniPickMatchRanges = { fg = c.base0A, bold = true },
  }
end

local function apply(opts)
  local background = vim.o.background
  local colors = palettes[background] or palettes.dark
  state.active = true
  state.background = background

  local scheme = {}
  for name, value in pairs(colors) do
    if name:match("^base0%x$") then
      scheme[name] = value
    end
  end
  local announced = false
  local watch = vim.api.nvim_create_autocmd("ColorScheme", {
    once = true,
    callback = function()
      announced = true
    end,
  })
  require("base16-colorscheme").setup(scheme)
  pcall(vim.api.nvim_del_autocmd, watch)
  if vim.o.background ~= background then
    vim.o.background = background
  end

  for group, spec in pairs(picker_highlights(colors)) do
    vim.api.nvim_set_hl(0, group, spec)
  end
  if opts.transparent then
    for _, group in ipairs(see_through) do
      local spec = vim.api.nvim_get_hl(0, { name = group, link = false })
      spec.bg, spec.ctermbg = nil, nil
      vim.api.nvim_set_hl(0, group, spec)
    end
  end

  vim.g.colors_name = "omniwm"
  if not announced then
    vim.api.nvim_exec_autocmds("ColorScheme", { pattern = "omniwm", modeline = false })
  end
  vim.api.nvim_exec_autocmds("User", { pattern = "OmniWMColors", modeline = false, data = vim.deepcopy(colors) })
end

function M.setup(opts)
  if state.busy then
    return
  end
  if opts ~= nil then
    state.opts = opts
  end
  state.busy = true
  local ok, problem = pcall(apply, state.opts or {})
  state.busy = false
  if not ok then
    error(problem, 0)
  end
end

local function reapply()
  if not state.active then
    return
  end
  local current = vim.g.colors_name
  if current ~= nil and current ~= "omniwm" then
    return
  end
  package.loaded["omniwm"] = nil
  local ok, omniwm = pcall(require, "omniwm")
  if ok then
    pcall(omniwm.setup)
  end
end

local events = vim.api.nvim_create_augroup("OmniWM", { clear = true })
vim.api.nvim_create_autocmd("Signal", { group = events, pattern = "SIGUSR1", callback = reapply })
vim.api.nvim_create_autocmd("OptionSet", {
  group = events,
  pattern = "background",
  callback = function()
    if state.background ~= vim.o.background then
      reapply()
    end
  end,
})

return M
