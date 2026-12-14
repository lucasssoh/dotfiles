-- ============================================================
-- INIT.LUA - CONFIG NEOVIM
-- ============================================================

-- =======================
-- OPTIONS DE BASE
-- =======================
vim.g.mapleader = " "

vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.termguicolors = true
vim.opt.mouse = "n"
vim.opt.paste = false
vim.opt.cursorline = true
-- Les touches tapées s'affichent dans lualine (lua/keys_shown.lua), qui
-- lit la commande en attente dans 'showcmd' : on la garde, mais envoyée
-- dans la barre, où lualine ne l'affiche pas.
vim.opt.showcmd = true
vim.opt.showcmdloc = "statusline"

vim.opt.clipboard = "unnamedplus"

-- Terminal window title: wezterm has no distinct window class for
-- "running nvim" vs "plain shell" (org.wezfurlong.wezterm either way),
-- so Veille's terminal tokenPattern (bar/veille.json) recognizes this
-- session by title shape instead -- "<file> - NVIM" -- which is why the
-- literal "NVIM" suffix stays even though it's redundant to the eye.
vim.opt.title = true
vim.opt.titlestring = "%t - NVIM"

vim.opt.timeoutlen = 300
vim.opt.ttimeoutlen = 0
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.expandtab = true

vim.opt.list = true

vim.opt.listchars = {
    tab = "»·",      -- tabulation
    trail = "·",     -- espaces en fin de ligne
    extends = "›",
    precedes = "‹",
    nbsp = "␣"
}
-- Séparateurs de fenêtres en pointillés, plus discrets qu'un trait plein.
vim.opt.fillchars:append({ vert = "┊", horiz = "┄" })
-- nvim ne connaît pas .puml (vim.filetype.match renvoie nil) : sans ça,
-- ftplugin/plantuml.lua (aperçu dans la liseuse) ne se chargerait jamais.
vim.filetype.add({
    extension = { puml = "plantuml", plantuml = "plantuml", pu = "plantuml", iuml = "plantuml" },
})

-- =======================
-- KEYMAPS
-- =======================
require("keymaps")

-- =======================
-- BUFFERS (:q ferme aussi l'onglet)
-- =======================
require("buffers")

-- =======================
-- FLOATING WINDOWS
-- =======================
require("float")

-- =======================
-- PLUGINS (LAZY.NVIM)
-- =======================
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
    vim.fn.system({ "git", "clone", "--filter=blob:none", "https://github.com/folke/lazy.nvim.git", "--branch=stable", lazypath })
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
    spec = {
        require("cursor"),
        require("start"),
        require("lsp.mason"),
        { import = "plugins" },
        require("theme"),
   },
})

-- =======================
-- RELOAD
-- =======================
-- Relancer init.lua sur place ne recharge pas les plugins : lazy.nvim ne
-- gère pas un second setup(). :restart (ou ZR) relance Neovim et rouvre
-- fenêtres et buffers ; ReloadConfig n'en reste que l'ancien nom.
vim.api.nvim_create_user_command("ReloadConfig", "restart", { desc = "Restart Neovim, keeping windows and buffers" })
