inf_lib.enum = inf_lib.enum or {}

local enum_mod = inf_lib.enum

local setmetatable_fn = setmetatable
local rawget_fn = rawget
local tostring_fn = tostring
local tonumber_fn = tonumber
local math_floor = math.floor
local table_sort = table.sort

local meta_by_enum = enum_mod.meta_by_enum or setmetatable({}, { __mode = "k" })
enum_mod.meta_by_enum = meta_by_enum

local function getMeta(enum_tbl)
    return meta_by_enum[enum_tbl]
end

local function copyArray(list)
    local result = {}

    for i = 1, #list do
        result[i] = list[i]
    end

    return result
end

local function isEnum(value)
    return istable(value) and getMeta(value) ~= nil
end

local function validateName(name, source)
    if name ~= nil and not isstring(name) then
        error("inf_lib.enum." .. source .. ": name must be a string or nil")
    end
end

local function validateTable(value, arg_name, source)
    if not istable(value) then
        error("inf_lib.enum." .. source .. ": " .. arg_name .. " must be a table")
    end
end

local function validateEnum(enum_tbl, arg_name, source)
    if not isEnum(enum_tbl) then
        error("inf_lib.enum." .. source .. ": " .. arg_name .. " must be an enum")
    end
end

local function validateKey(key, source)
    if not isstring(key) or key == "" then
        error("inf_lib.enum." .. source .. ": enum key must be a non-empty string")
    end
end

local function validateNumber(value, arg_name, source)
    value = tonumber_fn(value)

    if value == nil then
        error("inf_lib.enum." .. source .. ": " .. arg_name .. " must be a number")
    end

    return value
end

local function isListLike(tbl)
    local count = 0

    for k in pairs(tbl) do
        count = count + 1

        if not isnumber(k) or k < 1 or k ~= math_floor(k) then
            return false
        end
    end

    return count == #tbl
end

local function lockEnum(enum_tbl, name)
    return setmetatable_fn(enum_tbl, {
        __tostring = function()
            return "enum<" .. tostring_fn(name or "anonymous") .. ">"
        end,

        __newindex = function(_, key)
            error("inf_lib.enum: enum is read only, key = " .. tostring_fn(key))
        end,

        __metatable = false
    })
end

local function createEnum(name, ordered_keys, source_map)
    local enum_tbl = {}
    local by_value = {}
    local values = {}

    for i = 1, #ordered_keys do
        local key = ordered_keys[i]
        local value = source_map[key]

        if value == nil then
            error("inf_lib.enum: enum value for key '" .. tostring_fn(key) .. "' must not be nil")
        end

        local existing_key = by_value[value]
        if existing_key ~= nil then
            error("inf_lib.enum: duplicate enum value '" .. tostring_fn(value) .. "' for keys '" .. tostring_fn(existing_key) .. "' and '" .. tostring_fn(key) .. "'")
        end

        enum_tbl[key] = value
        by_value[value] = key
        values[i] = value
    end

    meta_by_enum[enum_tbl] = {
        name = name or "anonymous",
        keys = copyArray(ordered_keys),
        values = values,
        by_value = by_value,
        count = #ordered_keys
    }

    return lockEnum(enum_tbl, name)
end

function enum_mod.isEnum(value)
    return isEnum(value)
end

--
-- создание
--

--- нумерует ключи из списка начиная со start_at с шагом step (оба по умолчанию 1)
function enum_mod.fromList(name, list, start_at, step)
    validateName(name, "fromList")
    validateTable(list, "list", "fromList")

    start_at = start_at == nil and 1 or validateNumber(start_at, "start_at", "fromList")
    step = step == nil and 1 or validateNumber(step, "step", "fromList")

    if step == 0 then
        error("inf_lib.enum.fromList: step must not be 0")
    end

    local keys = {}
    local map = {}
    local seen = {}
    local current = start_at

    for i = 1, #list do
        local key = list[i]

        validateKey(key, "fromList")

        if seen[key] then
            error("inf_lib.enum.fromList: duplicate key '" .. tostring_fn(key) .. "'")
        end

        seen[key] = true
        keys[i] = key
        map[key] = current
        current = current + step
    end

    return createEnum(name, keys, map)
end

--- создаёт enum из пар ключ-значение. ключи сортируются по алфавиту, значения должны быть уникальными
function enum_mod.fromMap(name, map)
    validateName(name, "fromMap")
    validateTable(map, "map", "fromMap")

    local keys = {}

    for key, value in pairs(map) do
        validateKey(key, "fromMap")

        if value == nil then
            error("inf_lib.enum.fromMap: value for key '" .. tostring_fn(key) .. "' must not be nil")
        end

        keys[#keys + 1] = key
    end

    table_sort(keys)

    return createEnum(name, keys, map)
end

--- для массива вызывает fromList(name, source, a, b), для остальных таблиц fromMap(name, source)
function enum_mod.new(name, source, a, b)
    validateName(name, "new")
    validateTable(source, "source", "new")

    if isListLike(source) then
        return enum_mod.fromList(name, source, a, b)
    end

    return enum_mod.fromMap(name, source)
end

--- выделяет по биту на каждый ключ начиная со start_bit (по умолчанию 0). {"A","B","C"} -> {A=1,B=2,C=4}
function enum_mod.flags(name, list, start_bit)
    validateName(name, "flags")
    validateTable(list, "list", "flags")

    start_bit = start_bit == nil and 0 or validateNumber(start_bit, "start_bit", "flags")

    if start_bit < 0 or start_bit ~= math_floor(start_bit) then
        error("inf_lib.enum.flags: start_bit must be an integer >= 0")
    end

    local keys = {}
    local map = {}
    local seen = {}

    for i = 1, #list do
        local key = list[i]

        validateKey(key, "flags")

        if seen[key] then
            error("inf_lib.enum.flags: duplicate key '" .. tostring_fn(key) .. "'")
        end

        seen[key] = true
        keys[i] = key
        map[key] = 2 ^ (start_bit + i - 1)
    end

    return createEnum(name, keys, map)
end

function enum_mod.name(enum_tbl)
    validateEnum(enum_tbl, "enum_tbl", "name")
    return getMeta(enum_tbl).name
end

function enum_mod.count(enum_tbl)
    validateEnum(enum_tbl, "enum_tbl", "count")
    return getMeta(enum_tbl).count
end

function enum_mod.hasKey(enum_tbl, key)
    validateEnum(enum_tbl, "enum_tbl", "hasKey")
    return rawget_fn(enum_tbl, key) ~= nil
end

function enum_mod.hasValue(enum_tbl, value)
    validateEnum(enum_tbl, "enum_tbl", "hasValue")
    return getMeta(enum_tbl).by_value[value] ~= nil
end

--
-- поиск
--

--- возвращает значение по ключу или default_value, если ключа нет
function enum_mod.valueOf(enum_tbl, key, default_value)
    validateEnum(enum_tbl, "enum_tbl", "valueOf")

    local value = rawget_fn(enum_tbl, key)
    if value == nil then
        return default_value
    end

    return value
end

--- обратный поиск по значению. если ничего не нашлось, возвращает default_key
function enum_mod.keyOf(enum_tbl, value, default_key)
    validateEnum(enum_tbl, "enum_tbl", "keyOf")

    local key = getMeta(enum_tbl).by_value[value]
    if key == nil then
        return default_key
    end

    return key
end

--- возвращает значение по ключу, кидает ошибку если ключа нет
function enum_mod.assertKey(enum_tbl, key)
    validateEnum(enum_tbl, "enum_tbl", "assertKey")

    local value = rawget_fn(enum_tbl, key)
    if value == nil then
        error("inf_lib.enum.assertKey: unknown key '" .. tostring_fn(key) .. "' in enum '" .. enum_mod.name(enum_tbl) .. "'")
    end

    return value
end

--- возвращает само значение, кидает ошибку если его нет в enum
function enum_mod.assertValue(enum_tbl, value)
    validateEnum(enum_tbl, "enum_tbl", "assertValue")

    if not enum_mod.hasValue(enum_tbl, value) then
        error("inf_lib.enum.assertValue: unknown value '" .. tostring_fn(value) .. "' in enum '" .. enum_mod.name(enum_tbl) .. "'")
    end

    return value
end

function enum_mod.keys(enum_tbl)
    validateEnum(enum_tbl, "enum_tbl", "keys")
    return copyArray(getMeta(enum_tbl).keys)
end

function enum_mod.values(enum_tbl)
    validateEnum(enum_tbl, "enum_tbl", "values")
    return copyArray(getMeta(enum_tbl).values)
end

--
-- перебор
--

--- возвращает массив пар в порядке ключей enum. {{key1, value1}, {key2, value2}, ...}
function enum_mod.entries(enum_tbl)
    validateEnum(enum_tbl, "enum_tbl", "entries")

    local meta = getMeta(enum_tbl)
    local result = {}

    for i = 1, meta.count do
        local key = meta.keys[i]
        result[i] = { key, enum_tbl[key] }
    end

    return result
end

--- итератор по enum. на каждом шаге возвращает key, value, index
function enum_mod.iter(enum_tbl)
    validateEnum(enum_tbl, "enum_tbl", "iter")

    local meta = getMeta(enum_tbl)
    local index = 0

    return function()
        index = index + 1

        local key = meta.keys[index]
        if key == nil then
            return nil
        end

        return key, enum_tbl[key], index
    end
end

--- возвращает обычную таблицу с теми же ключами и значениями
function enum_mod.toMap(enum_tbl)
    validateEnum(enum_tbl, "enum_tbl", "toMap")

    local meta = getMeta(enum_tbl)
    local result = {}

    for i = 1, meta.count do
        local key = meta.keys[i]
        result[key] = enum_tbl[key]
    end

    return result
end

--- сначала ищет по ключу, потом проверяет само значение. если оба варианта мимо, возвращает default_value
function enum_mod.parse(enum_tbl, value_or_key, default_value)
    validateEnum(enum_tbl, "enum_tbl", "parse")

    local by_key = rawget_fn(enum_tbl, value_or_key)
    if by_key ~= nil then
        return by_key
    end

    if enum_mod.hasValue(enum_tbl, value_or_key) then
        return value_or_key
    end

    return default_value
end

if bit then
    local bit_band = bit.band
    local bit_bor = bit.bor
    local bit_bxor = bit.bxor
    local bit_bnot = bit.bnot

    local function maskValue(value, arg_name, source)
        if value == nil then
            return 0
        end

        value = tonumber_fn(value)

        if value == nil then
            error("inf_lib.enum." .. source .. ": " .. arg_name .. " must be a number")
        end

        return value
    end

    --- проверяет, что в mask выставлены все биты из flag
    function enum_mod.hasFlag(mask, flag)
        mask = maskValue(mask, "mask", "hasFlag")
        flag = maskValue(flag, "flag", "hasFlag")
        return bit_band(mask, flag) == flag
    end

    function enum_mod.addFlag(mask, flag)
        mask = maskValue(mask, "mask", "addFlag")
        flag = maskValue(flag, "flag", "addFlag")
        return bit_bor(mask, flag)
    end

    function enum_mod.removeFlag(mask, flag)
        mask = maskValue(mask, "mask", "removeFlag")
        flag = maskValue(flag, "flag", "removeFlag")
        return bit_band(mask, bit_bnot(flag))
    end

    function enum_mod.toggleFlag(mask, flag)
        mask = maskValue(mask, "mask", "toggleFlag")
        flag = maskValue(flag, "flag", "toggleFlag")
        return bit_bxor(mask, flag)
    end
end

return inf_lib.enum
