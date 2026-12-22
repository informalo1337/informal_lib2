inf_lib = inf_lib or {}
if inf_lib._loaded or inf_lib._loading then return end

inf_lib.Name = "informal_lib2"
inf_lib.Version = "0.1.0"

local _pre = "[inf_lib] "

function inf_lib.Log(msg)
    MsgC(Color(120, 220, 255), _pre, color_white, tostring(msg), "\n")
end

function inf_lib.Warn(msg)
    MsgC(Color(255, 190, 80), _pre, color_white, tostring(msg), "\n")
end

function inf_lib.Error(msg)
    MsgC(Color(255, 100, 100), _pre, color_white, tostring(msg), "\n")
end

local ready = inf_lib._readyCallbacks or {}
inf_lib._readyCallbacks = ready

function inf_lib.isReady()
    return inf_lib._loaded == true
end

local function callReady(fn)
    local ok, err = xpcall(fn, debug.traceback)
    if not ok then inf_lib.Error(err) end
end

--- вызывает fn один раз после загрузки модулей или сразу, если библиотека уже готова
function inf_lib.onReady(fn)
    if not isfunction(fn) then error("inf_lib.onReady: expected a function") end
    if inf_lib.isReady() then
        callReady(fn)
        return
    end

    ready[#ready + 1] = fn
end

--
-- загрузка
--

local root = "informal_lib2/modules/"
local loader = "01_base/sh_include.lua"
local modules = {
    "01_base/sh_enum.lua",
    "01_base/sh_oop.lua",

    "02_utils/sh_funca.lua",
    "02_utils/sh_tablea.lua",
    "02_utils/sh_steamid.lua",

    "02_utils/sh_net.lua",
    "02_utils/sh_netguard.lua"
}

local function loadModule(name)
    local path = root .. name
    if SERVER then AddCSLuaFile(path) end

    local result = include(path)
    if not result then error("inf_lib: failed to load " .. path) end
    return result
end

local function loadModules()
    local includeRecursive = loadModule(loader)
    local loaded = { [root .. loader] = true }

    for i = 1, #modules do
        local name = modules[i]
        loadModule(name)
        loaded[root .. name] = true
    end

    -- дополнительные модули подключаем после встроенных
    includeRecursive(root, function(path)
        if not loaded[path] then inf_lib.IncludeFile(path) end
    end, true)
end

local queued = #ready
inf_lib._loading = true
local ok, err = xpcall(loadModules, debug.traceback)
inf_lib._loading = nil
if not ok then
    -- при повторной загрузке модули сами заново добавят свои колбэки
    for i = #ready, queued + 1, -1 do ready[i] = nil end
    error(err, 0)
end

inf_lib._loaded = true
inf_lib.Log("loaded v" .. inf_lib.Version)

for i = 1, #ready do
    callReady(ready[i])
    ready[i] = nil
end
hook.Run("InfLibReady")
