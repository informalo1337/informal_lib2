if SERVER then
    AddCSLuaFile()
    AddCSLuaFile("informal_lib2/sh_core.lua")
end

inf_lib = inf_lib or {}

include("informal_lib2/sh_core.lua")
