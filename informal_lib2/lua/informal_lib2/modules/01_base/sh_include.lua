inf_lib.include = inf_lib.include or {}

function inf_lib.include.SharedFile(path)
    if SERVER then
        AddCSLuaFile(path)
    end
    include(path)
end

function inf_lib.include.ServerFile(path)
    if SERVER then
        include(path)
    end
end

function inf_lib.include.ClientFile(path)
    if SERVER then
        AddCSLuaFile(path)
    else
        include(path)
    end
end

local function includeRecursive(folderPath, fileProcessor)
    if string.sub(folderPath, -1) ~= "/" then
        folderPath = folderPath .. "/"
    end

    local files, directories = file.Find(folderPath .. "*", "LUA")

    for _, fileName in ipairs(files) do
        if string.sub(fileName, -4) == ".lua" then
            fileProcessor(folderPath .. fileName, fileName)
        end
    end

    for _, dirName in ipairs(directories) do
        if dirName == ".git" or dirName == "." or dirName == ".." then continue end
        includeRecursive(folderPath .. dirName, fileProcessor)
    end
end

--- рекурсивно подключает все .lua файлы на сервере независимо от префикса
function inf_lib.include.ServerFolder(folderPath)
    if SERVER then
        includeRecursive(folderPath, inf_lib.include.ServerFile)
    end
end

--- на сервере добавляет все .lua файлы из папки и подпапок в AddCSLuaFile, на клиенте подключает их
function inf_lib.include.ClientFolder(folderPath)
    includeRecursive(folderPath, inf_lib.include.ClientFile)
end

--- рекурсивно подключает .lua файлы по префиксу (sv_, cl_, sh_). остальные пропускает
function inf_lib.include.AutoFolder(folderPath)
    includeRecursive(folderPath, function(filePath, fileName)
        local prefix = string.sub(fileName, 1, 3)

        if prefix == "sv_" then
            inf_lib.include.ServerFile(filePath)
        elseif prefix == "cl_" then
            inf_lib.include.ClientFile(filePath)
        elseif prefix == "sh_" then
            inf_lib.include.SharedFile(filePath)
        else
           print("пропущен файл без префикса:" .. filePath)
        end
    end)
end
