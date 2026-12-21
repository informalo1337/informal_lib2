inf_lib = inf_lib or {}
if inf_lib._loaded then return end
inf_lib._loaded = true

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

local file_Find = file.Find
local string_GetFileFromFilename = string.GetFileFromFilename
local string_sub = string.sub

local function getPrefix(fileName)
    return string_sub(fileName, 1, 3)
end

function inf_lib.IncludeFile(path)
    local fileName = string_GetFileFromFilename(path)
    local prefix = getPrefix(fileName)

    if prefix == "cl_" then
        if SERVER then
            AddCSLuaFile(path)
            return
        end

        include(path)
        return
    end

    if prefix == "sv_" then
        if SERVER then
            include(path)
        end
        return
    end

    if prefix == "sh_" then
        if SERVER then
            AddCSLuaFile(path)
        end
        include(path)
        return
    end

    if SERVER then
        AddCSLuaFile(path)
    end
    include(path)
end

function inf_lib.IncludeDir(dirPath, filter)
    if string_sub(dirPath, -1) ~= "/" then
        dirPath = dirPath .. "/"
    end

    local files, dirs = file_Find(dirPath .. "*", "LUA")

    table.sort(files)
    table.sort(dirs)

    for i = 1, #files do
        local name = files[i]
        if not filter or filter(name) then
            inf_lib.IncludeFile(dirPath .. name)
        end
    end

    for i = 1, #dirs do
        inf_lib.IncludeDir(dirPath .. dirs[i], filter)
    end
end

inf_lib.IncludeDir("informal_lib2/modules")
inf_lib.Log("loaded v" .. inf_lib.Version)
