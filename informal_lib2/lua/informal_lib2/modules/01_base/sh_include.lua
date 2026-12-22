inf_lib.include = inf_lib.include or {}

local loader = inf_lib.include

function loader.SharedFile(path)
    if SERVER then
        AddCSLuaFile(path)
    end
    include(path)
end

function loader.ServerFile(path)
    if SERVER then
        include(path)
    end
end

function loader.ClientFile(path)
    if SERVER then
        AddCSLuaFile(path)
    else
        include(path)
    end
end

local function includeAuto(path, fileName, allowShared)
    local prefix = string.sub(fileName, 1, 3)

    if prefix == "sv_" then
        loader.ServerFile(path)
    elseif prefix == "cl_" then
        loader.ClientFile(path)
    elseif prefix == "sh_" or allowShared then
        loader.SharedFile(path)
    else
        print("пропущен файл без префикса:" .. path)
    end
end

local function includeRecursive(folderPath, fileProcessor, sorted)
    if string.sub(folderPath, -1) ~= "/" then
        folderPath = folderPath .. "/"
    end

    local files, directories = file.Find(folderPath .. "*", "LUA")
    if sorted then
        table.sort(files)
        table.sort(directories)
    end

    for i = 1, #files do
        local fileName = files[i]
        fileProcessor(folderPath .. fileName, fileName)
    end

    for i = 1, #directories do
        local dirName = directories[i]
        if dirName ~= ".git" and dirName ~= "." and dirName ~= ".." then
            includeRecursive(folderPath .. dirName, fileProcessor, sorted)
        end
    end
end

local function includeFolder(folderPath, fileProcessor)
    includeRecursive(folderPath, function(path, name)
        if string.sub(name, -4) == ".lua" then
            fileProcessor(path, name)
        end
    end)
end

--- без префикса файл считается общим
function inf_lib.IncludeFile(path)
    includeAuto(path, string.GetFileFromFilename(path), true)
end

--- обходит файлы и папки по алфавиту. filter получает только имя файла
function inf_lib.IncludeDir(dirPath, filter)
    includeRecursive(dirPath, function(path, name)
        if not filter or filter(name) then
            inf_lib.IncludeFile(path)
        end
    end, true)
end

--- рекурсивно подключает все .lua файлы на сервере независимо от префикса
function loader.ServerFolder(folderPath)
    if SERVER then
        includeFolder(folderPath, loader.ServerFile)
    end
end

--- на сервере добавляет все .lua файлы из папки и подпапок в AddCSLuaFile, на клиенте подключает их
function loader.ClientFolder(folderPath)
    includeFolder(folderPath, loader.ClientFile)
end

--- рекурсивно подключает .lua файлы по префиксу (sv_, cl_, sh_). остальные пропускает
function loader.AutoFolder(folderPath)
    includeFolder(folderPath, includeAuto)
end

return includeRecursive
