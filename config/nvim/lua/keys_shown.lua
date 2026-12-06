-- ============================================================
-- KEYS_SHOWN.LUA - the keys being typed, for lualine
-- ============================================================
-- Every key in normal, visual and operator-pending mode; only the special
-- ones (Esc, CR, C-w…) in insert and on the command line, where the text
-- itself already shows what was typed. Cleared 2 s after the last key.
--
-- Keys are grouped by command ("ciw", "Esc", "Vj>", ":CR", "12gg") and
-- drawn as a row of pills: the command being typed in the
-- mode's colour, older ones fading into the bar (plugins/lualine.lua
-- defines the Nue* groups for the current theme, light or dark).
--
-- Nothing runs between two keys: vim.on_key hands each one over, and a
-- single reused timer clears the list. The bar is redrawn from on_key
-- itself, since scheduled callbacks wait while a command is pending
-- (after "12" or "g"), which is exactly when the keys matter.

local M = {}

local MAX = 10
local CLEAR_MS = 2000
local AGES = 3

local groups = {}
local timer

-- Modes where every key is a command worth seeing.
local all_keys = { n = true, v = true, V = true, ["\22"] = true, o = true, s = true, S = true }

-- Vim's names without the brackets.
local names = { ["<Space>"] = "Spc", ["<lt>"] = "<", ["<Bslash>"] = "\\", ["<Bar>"] = "|" }

local function ignored(k)
    return k:find("Mouse", 1, true)
        or k:find("Drag", 1, true)
        or k:find("Release", 1, true)
        or k:find("ScrollWheel", 1, true)
        or k:find("Focus", 1, true)
        or k == "<Ignore>"
        or k == "<Cmd>"
end

local function label(k)
    if names[k] then
        return names[k]
    end
    local inner = k:match("^<(.+)>$")
    if not inner then
        return k
    end
    -- Shift is already in the character it gave: on AZERTY the digits need
    -- it, and the terminal reports "1" as <S-1>, which Vim reads as 1. Only
    -- a letter keeps it (<C-S-a> is not <C-a>).
    local base = inner:match("%-(.)$")
    if base and not base:match("%a") then
        inner = inner:gsub("S%-", "")
    end
    return inner
end

local function count()
    local n = 0
    for _, g in ipairs(groups) do
        n = n + #g
    end
    return n
end

local function redraw()
    pcall(vim.api.nvim__redraw, { statusline = true, flush = true })
end

-- Keys that wait for another one in visual mode: a count, a text object
-- (iw, ap), a jump (f, t), a register, a mark, a g/z/[/] command.
local visual_prefix = {
    i = true, a = true, g = true, z = true, f = true, t = true, F = true, T = true,
    r = true, ['"'] = true, ["'"] = true, ["`"] = true, ["["] = true, ["]"] = true,
}

-- Is the command typed so far still going on? In normal mode Neovim knows:
-- a count or an unfinished command shows in 'showcmd' (kept out of sight,
-- see init.lua). In visual mode 'showcmd' holds the selection's size
-- instead, so there the last key says it: each motion is its own command
-- unless it waits for more. Operator-pending and command-line modes last
-- until they end.
local function continuing(mode, group)
    if mode:sub(1, 2) == "no" or mode:sub(1, 1) == "c" then
        return true
    end
    if mode:match("^[vV\22sS]") then
        local prev = group and group[#group]
        if not prev then
            return false
        end
        -- A count, except a lone 0 (start of line).
        if prev:match("^%d$") and not (prev == "0" and #group == 1) then
            return true
        end
        return visual_prefix[prev] or false
    end
    return vim.api.nvim_eval_statusline("%S", {}).str ~= ""
end

local function on_key(_, typed)
    -- The mode the key is typed in: on_key runs before Neovim handles it.
    local mode = vim.api.nvim_get_mode().mode
    local every = all_keys[mode:sub(1, 1)]

    -- `typed` holds what the user pressed, before mappings: empty for keys
    -- a mapping or a macro replay produced, which is what keeps those out.
    if not typed or typed == "" then
        return
    end
    local k = vim.fn.keytrans(typed)
    if k == "" or ignored(k) then
        return
    end
    -- One key at a time: a single character or a single <…> name. Several
    -- keys handed over at once (typeahead) are not something typed here.
    if vim.fn.strchars(k) > 1 and not k:match("^<[^<>]+>$") then
        return
    end
    -- Special once Shift is folded in: <S-1> is a plain 1, kept out of
    -- insert mode like any other character.
    local text = label(k)
    if not every and vim.fn.strchars(text) == 1 then
        return
    end

    local last = groups[#groups]
    if not last or not continuing(mode, last) then
        last = {}
        groups[#groups + 1] = last
    end
    last[#last + 1] = text
    -- Whole commands go, never half of one: the one being typed plus one
    -- per shade of grey, and no more than MAX keys in all.
    while #groups > AGES + 1 or (#groups > 1 and count() > MAX) do
        table.remove(groups, 1)
    end

    timer:stop()
    timer:start(CLEAR_MS, 0, vim.schedule_wrap(function()
        groups = {}
        redraw()
    end))
    redraw()
end

-- lualine's theme name for a mode, which names its Nue groups.
function M.mode_name(mode)
    local c = (mode or vim.api.nvim_get_mode().mode):sub(1, 1)
    if c == "i" then
        return "insert"
    elseif c == "v" or c == "V" or c == "\22" or c == "s" or c == "S" then
        return "visual"
    elseif c == "R" then
        return "replace"
    elseif c == "c" then
        return "command"
    elseif c == "t" then
        return "terminal"
    end
    return "normal"
end

-- One pill: a plain rectangle, one space on each side of the text. Back to
-- the bar's background after it, so lualine's padding stays outside.
function M.pill(text, fill)
    return "%#" .. fill .. "# " .. text .. " %#NueGap#"
end

-- The statusline string, evaluated by Neovim at every redraw (lualine
-- inserts it as a %{%…%} expression).
function M.status()
    local n = #groups
    if n == 0 then
        return ""
    end
    local mode = M.mode_name()
    local parts = {}
    -- Newest first, older ones trailing off to the right.
    for i = n, 1, -1 do
        local text = table.concat(groups[i]):gsub("%%", "%%%%")
        if i == n then
            parts[#parts + 1] = M.pill(text, "NueMode_" .. mode)
        else
            local age = math.min(n - i, AGES)
            parts[#parts + 1] = M.pill(text, "NueAge" .. age)
        end
    end
    -- Side by side, no gap: the shades alone tell the commands apart.
    return table.concat(parts)
end

-- The mode as a pill too, so the bar is balanced: one on each side.
function M.mode_status()
    local ok, mode = pcall(require("lualine.utils.mode").get_mode)
    local name = M.mode_name()
    return M.pill(ok and mode or name:upper(), "NueMode_" .. name)
end

function M.setup()
    if timer then
        return
    end
    timer = vim.uv.new_timer()
    vim.on_key(on_key, vim.api.nvim_create_namespace("keys_shown"))
end

return M
