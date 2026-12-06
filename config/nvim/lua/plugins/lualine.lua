return {
    "nvim-lualine/lualine.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },

    config = function()
        -- Jauge ccslide : "󰐩 4/12 · 18/44" = slide courante / total, puis
        -- hauteur de la slide / hauteur disponible dans le terminal. Le
        -- second nombre suit la taille reelle de la fenetre, resize compris.
        local function ccslide_gauge()
            local ok, ccslide = pcall(require, "ccslide")
            return ok and ccslide.status() or ""
        end

        local function ccslide_color()
            local ok, ccslide = pcall(require, "ccslide")
            if ok and ccslide.over_budget() then
                return "DiagnosticError"
            end
            return "Comment"
        end

        -- Compteur de selection : en mode visuel, le nombre de mots (w) et de
        -- caracteres (c) selectionnes, precede du nombre de lignes (l) quand
        -- il y en a plusieurs. Pratique pour la redaction academique.
        local function selection_stats()
            local mode = vim.fn.mode(true)
            if not mode:match("^[vV\22]") then
                return ""
            end

            local ok, region = pcall(
                vim.fn.getregion,
                vim.fn.getpos("v"),
                vim.fn.getpos("."),
                { type = mode }
            )
            if not ok then
                return ""
            end

            local chars, words = 0, 0
            for _, line in ipairs(region) do
                chars = chars + vim.fn.strchars(line)
                words = words + #vim.split(line, "%s+", { trimempty = true })
            end

            -- Compact: "3l 9w 66c", lines only when there are several.
            local stats = string.format("%dw %dc", words, chars)
            if #region > 1 then
                stats = #region .. "l " .. stats
            end
            return stats
        end

        -- Current folder name
        local function get_current_folder()
            return " " .. vim.fn.fnamemodify(vim.fn.getcwd(), ":t")
        end

        -- The register being recorded into, while a macro is recorded.
        local function recording()
            local reg = vim.fn.reg_recording()
            return reg ~= "" and "󰑋 @" .. reg or ""
        end
        vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, {
            group = vim.api.nvim_create_augroup("LualineRecording", { clear = true }),
            callback = function()
                -- reg_recording() still holds the register during
                -- RecordingLeave: read it once the event is over.
                vim.schedule(function()
                    require("lualine").refresh({ place = { "statusline" } })
                end)
            end,
        })

        -- gitsigns' counts, updated while typing rather than on save.
        local function diff_source()
            local d = vim.b.gitsigns_status_dict
            if d then
                return { added = d.added, modified = d.changed, removed = d.removed }
            end
        end

        local function location()
            local cur = vim.api.nvim_win_get_cursor(0)
            return cur[1] .. ":" .. vim.fn.virtcol(".")
        end

        require("keys_shown").setup()

        -- "Nue": no separators. The bar sits on the tab line's background,
        -- the mode and the keys typed are pills in the mode's colour
        -- (taken from the colorscheme's lualine theme), everything else is
        -- grey, the position in the text colour. Rebuilt on every ColorScheme, since
        -- lualine calls a theme function again then.
        local function hex(n)
            return n and string.format("#%06x", n) or nil
        end

        -- Mix two 0xRRGGBB colours: t = 0 gives a, t = 1 gives b.
        local function blend(a, b, t)
            local out = 0
            for shift = 16, 0, -8 do
                local ca = math.floor(a / 2 ^ shift) % 256
                local cb = math.floor(b / 2 ^ shift) % 256
                out = out * 256 + math.floor(ca + (cb - ca) * t + 0.5)
            end
            return out
        end

        -- Pills (lua/keys_shown.lua): the mode, and the train of commands
        -- typed. Older commands fade from the text colour into the bar's
        -- background, so the same steps work on a light theme and a dark one.
        local AGE_FILL = { 0.20, 0.13, 0.08 }
        local AGE_TEXT = { 0.80, 0.62, 0.46 }

        local function nue_theme()
            local loader = require("lualine.utils.loader")
            local ok, base = pcall(loader.load_theme, vim.g.colors_name or "auto")
            if not ok or type(base) ~= "table" then
                base = loader.load_theme("auto")
            end

            local function get(name)
                return vim.api.nvim_get_hl(0, { name = name, link = false })
            end
            local light = vim.o.background == "light"
            local normal = get("Normal")
            -- The bar takes the tab line's background (bufferline's fill),
            -- so the two frame the editor alike.
            local fill = get("BufferLineFill").bg or get("TabLineFill").bg or normal.bg
            local transparent = vim.g.theme_bg == "transparent" or not fill
            -- Without a background (transparent), pills still need one to
            -- fade from: black or white, whichever the theme sits on.
            local ground = fill or (light and 0xffffff or 0x000000)
            local text = normal.fg or (light and 0x000000 or 0xffffff)
            local bar = not transparent and hex(fill) or nil
            local fg = hex(text)
            local muted = hex(get("Comment").fg) or fg

            local function set(name, attrs)
                vim.api.nvim_set_hl(0, name, attrs)
            end
            for age = 1, #AGE_FILL do
                local fill = blend(ground, text, AGE_FILL[age])
                set("NueAge" .. age, { fg = blend(ground, text, AGE_TEXT[age]), bg = fill })
            end

            -- The command line under the bar on the same background, so the
            -- two read as one band, like the tab line above.
            local msg = get("MsgArea")
            msg.bg = bar and fill or nil
            set("MsgArea", msg)

            set("NueGap", { bg = bar })

            local theme = {}
            for mode, parts in pairs(base) do
                local accent = parts.a and (parts.a.bg or parts.a.fg) or fg
                set("NueMode_" .. mode, { fg = hex(ground), bg = accent, bold = true })
                theme[mode] = {
                    a = { fg = mode == "inactive" and muted or accent, bg = bar or "NONE", gui = "bold" },
                    b = { fg = muted, bg = bar or "NONE" },
                    c = { fg = muted, bg = bar or "NONE" },
                    z = { fg = fg, bg = bar or "NONE" },
                }
            end
            -- Modes a theme may leave out borrow from normal.
            for _, mode in ipairs({ "insert", "visual", "replace", "command", "terminal" }) do
                if not base[mode] then
                    vim.api.nvim_set_hl(0, "NueMode_" .. mode, { link = "NueMode_normal" })
                end
            end
            return theme
        end

        require("lualine").setup({
            options = {
                theme = nue_theme,
                globalstatus = true,
                component_separators = "",
                section_separators = "",
            },

            sections = {
                lualine_a = {
                    {
                        function()
                            return "%{%v:lua.require'keys_shown'.mode_status()%}"
                        end,
                        -- Flush with the left edge of the screen.
                        padding = { left = 0, right = 1 },
                    },
                },

                lualine_b = {
                    get_current_folder,
                    { "branch", icon = "" },
                    { "diff", source = diff_source },
                    {
                        "diagnostics",
                        sections = { "error", "warn" },
                        symbols = { error = "", warn = "" },
                    },
                },

                lualine_c = {
                    {
                        recording,
                        color = function()
                            return { fg = hex(vim.api.nvim_get_hl(0, { name = "DiagnosticError", link = false }).fg) }
                        end,
                    },

                    {
                        ccslide_gauge,
                        color = ccslide_color,
                    },

                    selection_stats,

                },

                lualine_x = {
                    -- The keys typed, newest first, older ones fading out
                    -- towards the file type.
                    {
                        function()
                            return "%{%v:lua.require'keys_shown'.status()%}"
                        end,
                        padding = { left = 0, right = 1 },
                    },
                    "filetype",
                    {
                        "encoding",
                        cond = function()
                            local enc = vim.bo.fileencoding
                            return enc ~= "" and enc ~= "utf-8"
                        end,
                    },
                    {
                        "fileformat",
                        icons_enabled = false,
                        cond = function()
                            return vim.bo.fileformat ~= "unix"
                        end,
                    },
                },

                lualine_y = {},

                lualine_z = { location },
            },
        })
    end,
}
