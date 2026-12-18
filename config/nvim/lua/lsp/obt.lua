-- ============================================================
-- LSP/OBT.LUA
-- Projets construits avec OkaranaBuildTool (obt) : un BuildConfig.lua
-- a la racine, des modules dans Modules/ et ThirdParty/. Sans ce fichier,
-- clangd et lua_ls soulignent des erreurs qui n'en sont pas.
--
-- clangd : obt ecrit son compile_commands.json dans
-- Build/<Cible>/<Systeme>/<Arch-Env>/, trop profond pour que clangd le
-- trouve seul. On lui donne le plus recent. Avant le premier build, des
-- flags de secours (-std et un -I par dossier d'en-tetes) evitent les
-- includes rouges.
--
-- lua_ls : les fichiers de regles (*.Module.lua, *.Target.lua...) utilisent
-- des globales fournies par obt a l'execution.
-- ============================================================
local M = {}

local function is_obt(root)
    return root
        and vim.uv.fs_stat(root .. "/BuildConfig.lua")
        and vim.uv.fs_stat(root .. "/Modules")
end

-- Le compile_commands.json le plus recent (Debug, Release, tests...).
local function newest_compile_commands_dir(root)
    local best, best_mtime
    for _, f in ipairs(vim.fn.glob(root .. "/Build/*/*/*/compile_commands.json", false, true)) do
        local mtime = vim.uv.fs_stat(f).mtime.sec
        if not best_mtime or mtime > best_mtime then
            best, best_mtime = vim.fs.dirname(f), mtime
        end
    end
    return best
end

-- "CPP23" dans Targets/Debug.Target.lua -> "-std=c++23".
local function cpp_standard(root)
    local f = io.open(root .. "/Targets/Debug.Target.lua")
    if f then
        local std = f:read("*a"):match('CppStandard%s*=%s*"CPP(%d+)"')
        f:close()
        if std then
            return "-std=c++" .. std
        end
    end
    return "-std=c++23"
end

local function fallback_flags(root)
    local flags = { cpp_standard(root) }
    local patterns = {
        "Modules/*/Public", "Modules/*/Private",
        "ThirdParty/*/include",
        "Tests/*/Public", "Tests/*/Source/Public",
    }
    for _, p in ipairs(patterns) do
        for _, dir in ipairs(vim.fn.glob(root .. "/" .. p, false, true)) do
            table.insert(flags, "-I" .. dir)
        end
    end
    return flags
end

M.clangd = {
    before_init = function(params, config)
        local root = config.root_dir
        if not is_obt(root) then
            return
        end
        params.initializationOptions = params.initializationOptions or {}
        params.initializationOptions.fallbackFlags = fallback_flags(root)
        local dir = newest_compile_commands_dir(root)
        if dir then
            params.initializationOptions.compilationDatabasePath = dir
        end
    end,
}

M.lua_ls = {
    on_init = function(client)
        if not is_obt(client.root_dir) then
            return
        end
        local settings = client.config.settings or {}
        settings.Lua = vim.tbl_deep_extend("force", settings.Lua or {}, {
            diagnostics = {
                globals = { "System", "UnitRoot", "Copy", "BuildOutputDirectory" },
            },
        })
        client.config.settings = settings
        client:notify("workspace/didChangeConfiguration", { settings = settings })
    end,
}

return M
