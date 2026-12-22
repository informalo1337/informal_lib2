inf_lib.net = inf_lib.net or {}

--советую ознакомится с кодом прежде чем добавлять это к себе на сервер.
local handlers = inf_lib.net.handlers or {}
local raw_handlers = inf_lib.net.raw_handlers or {}
local receivers = inf_lib.net.receivers or {}
local registered = inf_lib.net.registered or {}
local middlewares = inf_lib.net.middlewares or {}
local limits = inf_lib.net.limits or {}
local rate_state = inf_lib.net.rate_state or {}
local pending_requests = inf_lib.net.pending_requests or {}
local rpc_handlers = inf_lib.net.rpc_handlers or {}
local rpc_limits = inf_lib.net.rpc_limits or {}
local rpc_rate_state = inf_lib.net.rpc_rate_state or {}

inf_lib.net.handlers = handlers
inf_lib.net.raw_handlers = raw_handlers
inf_lib.net.receivers = receivers
inf_lib.net.registered = registered
inf_lib.net.middlewares = middlewares
inf_lib.net.limits = limits
inf_lib.net.rate_state = rate_state
inf_lib.net.pending_requests = pending_requests
inf_lib.net.rpc_handlers = rpc_handlers
inf_lib.net.rpc_limits = rpc_limits
inf_lib.net.rpc_rate_state = rpc_rate_state

local request_message = "__inf_lib_net_request"
local response_message = "__inf_lib_net_response"
local request_sequence = inf_lib.net.request_sequence or 0
local TABLE_COMPRESS_MIN = 96
local SERVER_TABLE_BUDGET = 1024 * 1024

local unpack_fn = unpack or table.unpack

local writer_by_lua_type = {}
local reader_by_type_id = {}
local pack = inf_lib.funca.pack
local unpackPacked = inf_lib.funca.unpackPacked
local schemas = inf_lib.net.schemas or {}
local counters = inf_lib.net.counters or {}
inf_lib.net.schemas = schemas
inf_lib.net.counters = counters

local safeCall

local function writeRawData(str)
    str = str or ""
    local len = #str
    net.WriteUInt(len, 16)
    if len > 0 then
        net.WriteData(str, len)
    end
end

local function readRawData()
    local _, bits = net.BytesLeft()
    if not bits or bits < 16 then error("missing data length") end
    local len = net.ReadUInt(16)
    if len <= 0 then
        return ""
    end
    _, bits = net.BytesLeft()
    if not bits or len * 8 > bits then error("truncated table data") end
    local data = net.ReadData(len)
    if not data or #data ~= len then error("truncated table data") end
    return data
end

--- переводит таблицу в JSON и сжимает его от 96 байт, только если так выходит меньше
local function writeFastTable(value)
    local ok, json = safeCall("tableToJson", util.TableToJSON, value or {}, false)
    if not ok then
        json = "{}"
    end

    local compressed = false
    local payload = json or "{}"
    if #payload >= TABLE_COMPRESS_MIN then
        local packed = util.Compress(payload)
        if packed and #packed < #payload then
            compressed = true
            payload = packed
        end
    end

    net.WriteBool(compressed)
    writeRawData(payload)
end

--- вычитает размер распакованного JSON из общего лимита на все таблицы сообщения
local function readFastTable(budget)
    local compressed = net.ReadBool()
    local payload = readRawData()
    if budget and budget.remaining <= 0 then error("message table budget exhausted") end
    if compressed then
        payload = util.Decompress(payload, budget and budget.remaining or nil)
    end

    if not payload then error("invalid compressed table") end
    if budget then
        budget.remaining = budget.remaining - #payload
        if budget.remaining < 0 then error("message table budget exhausted") end
    end

    local parsed = util.JSONToTable(payload)
    if not istable(parsed) then error("invalid table data") end
    return parsed
end

local function safeLogError(context_name, err)
    if inf_lib and inf_lib.Error then
        inf_lib.Error("[net] " .. context_name .. " failed: " .. tostring(err))
        return
    end

    ErrorNoHalt("[inf_lib.net] " .. context_name .. " failed: " .. tostring(err) .. "\n")
end

safeCall = function(context_name, fn, ...)
    local result = pack(pcall(fn, ...))
    if not result[1] then
        safeLogError(context_name, result[2])
        return false
    end

    return unpackPacked(result)
end

local function registerType(type_name, type_id, write_fn, read_fn)
    writer_by_lua_type[type_name] = { id = type_id, write = write_fn }
    reader_by_type_id[type_id] = read_fn
end

registerType("nil", 1, function() end, function()
    return nil
end)

registerType("boolean", 2, function(value)
    net.WriteBool(value)
end, function()
    return net.ReadBool()
end)

registerType("number", 3, function(value)
    net.WriteDouble(value)
end, function()
    return net.ReadDouble()
end)

registerType("string", 4, function(value)
    net.WriteString(value)
end, function()
    return net.ReadString()
end)

registerType("table", 5, writeFastTable, readFastTable)

registerType("entity", 6, function(value)
    net.WriteEntity(value)
end, function()
    return net.ReadEntity()
end)

registerType("vector", 7, function(value)
    net.WriteVector(value)
end, function()
    return net.ReadVector()
end)

registerType("angle", 8, function(value)
    net.WriteAngle(value)
end, function()
    return net.ReadAngle()
end)

registerType("color", 9, function(value)
    net.WriteColor(value)
end, function()
    return net.ReadColor()
end)

local function validateName(msg_name, source)
    if not isstring(msg_name) or msg_name == "" then
        error("inf_lib.net." .. source .. ": msg_name must be a non-empty string")
    end
end

local function valueType(value)
    local type_name = type(value)

    if isvector(value) then
        type_name = "vector"
    elseif isangle(value) then
        type_name = "angle"
    elseif IsColor and IsColor(value) then
        type_name = "color"
    elseif IsEntity(value) then
        type_name = "entity"
    end

    return type_name
end

local function writeValue(value)
    local type_name = valueType(value)
    local writer_data = writer_by_lua_type[type_name]
    if not writer_data then
        error("inf_lib.net: unsupported value type '" .. tostring(type_name) .. "'")
    end

    net.WriteUInt(writer_data.id, 6)
    writer_data.write(value)
end

local function readValue(budget)
    local type_id = net.ReadUInt(6)
    local read_fn = reader_by_type_id[type_id]
    if not read_fn then
        error("inf_lib.net: unknown value type id '" .. tostring(type_id) .. "'")
    end

    return read_fn(budget)
end

--
-- схемы
--

local codecs = {}

local function integerCodec(bits, signed)
    local min = signed and -2 ^ (bits - 1) or 0
    local max = min + 2 ^ bits - 1
    local write = signed and net.WriteInt or net.WriteUInt
    local read = signed and net.ReadInt or net.ReadUInt

    return {
        write = function(value)
            if not isnumber(value) or value < min or value > max or value % 1 ~= 0 then
                error("integer out of range for " .. bits .. " bits")
            end
            write(value, bits)
        end,
        read = function() return read(bits) end
    }
end

for _, bits in ipairs({ 8, 16, 32 }) do
    codecs["uint" .. bits] = integerCodec(bits, false)
    codecs["int" .. bits] = integerCodec(bits, true)
end

local function typedCodec(name, write, read)
    return {
        write = function(value)
            if valueType(value) ~= name then error("expected " .. name) end
            write(value)
        end,
        read = read
    }
end

for name, writer in pairs(writer_by_lua_type) do
    codecs[name] = typedCodec(name, writer.write, reader_by_type_id[writer.id])
end
codecs.bool = codecs.boolean
codecs.double = codecs.number
codecs.float = typedCodec("number", net.WriteFloat, function() return net.ReadFloat() end)

--- задаёт типы обычного сообщения на обеих сторонах. {"uint16", "uint8", "bool"}, nil убирает схему
function inf_lib.net.schema(msg_name, fields)
    validateName(msg_name, "schema")
    if msg_name == request_message or msg_name == response_message then
        error("inf_lib.net.schema: reserved message")
    end
    if fields == nil then
        schemas[msg_name] = nil
        return
    end
    if not istable(fields) or #fields > 255 then error("inf_lib.net.schema: expected up to 255 fields") end
    local result = {}
    for k in pairs(fields) do
        if not isnumber(k) or k % 1 ~= 0 or k < 1 or k > #fields then
            error("inf_lib.net.schema: expected an array")
        end
    end
    for i = 1, #fields do
        if not codecs[fields[i]] then error("inf_lib.net.schema: unknown type at " .. i) end
        result[i] = fields[i]
    end
    schemas[msg_name] = result
end

--- записывает до 255 аргументов вместе с их типами, включая nil
local function writeArgs(msg_name, ...)
    local arg_count = select("#", ...)
    local fields = schemas[msg_name]
    if fields then
        if arg_count ~= #fields then error("argument count does not match schema") end
        for i = 1, arg_count do
            codecs[fields[i]].write(select(i, ...))
        end
        return
    end
    if arg_count > 255 then
        error("inf_lib.net: too many arguments (" .. tostring(arg_count) .. "), max is 255")
    end

    net.WriteUInt(arg_count, 8)
    for i = 1, arg_count do
        writeValue(select(i, ...))
    end
end

--- возвращает таблицу аргументов и их количество отдельно, чтобы не потерять nil в конце
local function readArgs(msg_name)
    local fields = schemas[msg_name]
    local n = fields and #fields or net.ReadUInt(8)
    local args = {}
    local budget = SERVER and { remaining = SERVER_TABLE_BUDGET } or nil
    for i = 1, n do
        if fields then
            args[i] = codecs[fields[i]].read(budget)
        else
            args[i] = readValue(budget)
        end
    end
    return args, n
end

local function applyMiddlewares(msg_name, ply, args, arg_count)
    local list = middlewares[msg_name]
    if not list then
        return true
    end

    for i = 1, #list do
        local entry = list[i]
        local fn = istable(entry) and entry.fn or entry
        local ok, result = pcall(fn, ply, args, arg_count)
        if not ok then
            safeLogError(msg_name, result)
            return false
        end
        if result == false then
            return false
        end
    end

    return true
end

--
-- лимиты сообщений и RPC
--

local function checkLimit(msg_name, ply, config, states)
    local cfg = config[msg_name]
    if not cfg or CLIENT or not IsValid(ply) then
        return true
    end

    local bucket = states[msg_name]
    if not bucket then
        bucket = {}
        states[msg_name] = bucket
    end

    local steam_id = ply:SteamID64() or ply:SteamID() or tostring(ply)
    local now = CurTime()
    local state = bucket[steam_id]

    if not state then
        state = { count = 0, reset_at = now + cfg.window }
        bucket[steam_id] = state
    elseif now >= state.reset_at then
        state.count = 0
        state.reset_at = now + cfg.window
    end

    state.count = state.count + 1
    return state.count <= cfg.max_calls
end

local function setLimit(config, source, msg_name, max_calls, window)
    validateName(msg_name, source)
    max_calls, window = tonumber(max_calls), tonumber(window)
    if not max_calls or max_calls <= 0 or not window or window <= 0 then
        error("inf_lib.net." .. source .. ": max_calls and window must be > 0")
    end
    config[msg_name] = { max_calls = max_calls, window = window }
end

local function pruneRateStates(states, now)
    for msg_name, bucket in pairs(states) do
        for steam_id, state in pairs(bucket) do
            if now >= state.reset_at then
                bucket[steam_id] = nil
            end
        end

        if not next(bucket) then
            states[msg_name] = nil
        end
    end
end

local function gcRateLimits()
    local now = CurTime()
    pruneRateStates(rate_state, now)
    pruneRateStates(rpc_rate_state, now)
end

--
-- статистика
--

local function counter(name)
    if not counters[name] then
        counters[name] = { sent = 0, received = 0, sentBytes = 0, receivedBytes = 0 }
    end
    return counters[name]
end

--- возвращает копию счётчиков по имени или по всем сообщениям. рассылка считается за одну отправку
function inf_lib.net.stats(msg_name)
    if msg_name == nil then
        local result = {}
        for name in pairs(counters) do result[name] = inf_lib.net.stats(name) end
        return result
    end
    validateName(msg_name, "stats")
    local c = counter(msg_name)
    return { sent = c.sent, received = c.received, sentBytes = c.sentBytes, receivedBytes = c.receivedBytes }
end

function inf_lib.net.resetStats(msg_name)
    if msg_name then
        counters[msg_name] = nil
    else
        for name in pairs(counters) do counters[name] = nil end
    end
end

--
-- приём сообщений
--

--- регистрация нетки
function inf_lib.net.register(msg_name)
    validateName(msg_name, "register")
    if SERVER and not registered[msg_name] then
        util.AddNetworkString(msg_name)
        registered[msg_name] = true
    end
end

local function dispatch(msg_name, ply)
    local handler = handlers[msg_name]
    if not handler then
        return
    end

    if SERVER and not checkLimit(msg_name, ply, limits, rate_state) then
        return
    end

    local ok, args, arg_count = pcall(readArgs, msg_name)
    if not ok then
        if not SERVER then safeLogError(msg_name, args) end
        return
    end

    if not applyMiddlewares(msg_name, ply, args, arg_count) then
        return
    end

    local err
    if SERVER then
        ok, err = pcall(handler, ply, unpack_fn(args, 1, arg_count))
    else
        ok, err = pcall(handler, unpack_fn(args, 1, arg_count))
    end
    if not ok then
        safeLogError(msg_name, err)
    end
end

local function bindReceiver(msg_name)
    net.Receive(msg_name, function(len, ply)
        local c = counter(msg_name)
        c.received = c.received + 1
        c.receivedBytes = c.receivedBytes + math.ceil(len / 8)
        local handler = raw_handlers[msg_name]
        if not handler then
            dispatch(msg_name, ply)
            return
        end

        local ok, err
        if SERVER then
            ok, err = pcall(handler, len, ply)
        else
            ok, err = pcall(handler, len)
        end
        if not ok then safeLogError(msg_name, err) end
    end)
end

for msg_name in pairs(receivers) do
    bindReceiver(msg_name)
end

local function registerReceiver(msg_name)
    inf_lib.net.register(msg_name)
    if receivers[msg_name] then return end
    receivers[msg_name] = true
    bindReceiver(msg_name)
end

--- читает аргументы и вызывает callback(ply, ...) на сервере или callback(...) на клиенте
function inf_lib.net.hook(msg_name, callback)
    validateName(msg_name, "hook")
    if not isfunction(callback) then
        error("inf_lib.net.hook: callback must be a function")
    end

    handlers[msg_name] = callback
    raw_handlers[msg_name] = nil
    registerReceiver(msg_name)
end

--- снимает обработчик перед первым вызовом, который прошёл лимиты и middleware
function inf_lib.net.once(msg_name, callback)
    if not isfunction(callback) then error("inf_lib.net.once: expected a function") end
    inf_lib.net.hook(msg_name, function(...)
        inf_lib.net.unhook(msg_name)
        return callback(...)
    end)
end

--- для ручного чтения через net.Read*. вызывает callback(len, ply) на сервере или callback(len) на клиенте без limit и middleware
function inf_lib.net.rawHook(msg_name, callback)
    validateName(msg_name, "rawHook")
    if not isfunction(callback) then
        error("inf_lib.net.rawHook: callback must be a function")
    end

    raw_handlers[msg_name] = callback
    handlers[msg_name] = nil
    rpc_handlers[msg_name] = nil
    registerReceiver(msg_name)
end

--- убирает обработчик и разрешение на RPC. лимиты и middleware остаются
function inf_lib.net.unhook(msg_name)
    validateName(msg_name, "unhook")
    handlers[msg_name] = nil
    raw_handlers[msg_name] = nil
    rpc_handlers[msg_name] = nil
end

local function middlewareIndex(list, key)
    for i = 1, #list do
        local entry = list[i]
        if entry == key or (istable(entry) and entry.name == key) then return i end
    end
end

--- use(name, fn) или use(name, id, fn). повторный id заменяет проверку на том же месте
--- fn(ply, args, arg_count) прерывает обработку при ошибке или явном false
function inf_lib.net.use(msg_name, id, fn)
    validateName(msg_name, "use")
    if fn == nil then
        fn, id = id, nil
    else
        validateName(id, "use")
    end
    if not isfunction(fn) then error("inf_lib.net.use: expected a function") end

    local list = middlewares[msg_name] or {}
    middlewares[msg_name] = list
    local index = middlewareIndex(list, id or fn)
    list[index or #list + 1] = id and { name = id, fn = fn } or fn
end

--- снимает проверку по id или по самой функции для use(name, fn)
function inf_lib.net.removeMiddleware(msg_name, key)
    validateName(msg_name, "removeMiddleware")
    local list = middlewares[msg_name]
    local index = list and middlewareIndex(list, key)
    if not index then return false end
    table.remove(list, index)
    return true
end

--- на сервере пропускает до max_calls обычных сообщений от каждого игрока за window секунд
function inf_lib.net.limit(msg_name, max_calls, window)
    setLimit(limits, "limit", msg_name, max_calls, window)
end

--- ставит обычный hook и разрешает вызывать его через request. результаты callback уходят в ответ (до 253 значений)
function inf_lib.net.hookRPC(msg_name, callback)
    inf_lib.net.hook(msg_name, callback)
    rpc_handlers[msg_name] = true
end

--- разрешает вызывать уже установленный hook через request. для отключения передай false
function inf_lib.net.allowRPC(msg_name, allowed)
    validateName(msg_name, "allowRPC")
    if allowed == nil then
        allowed = true
    end

    rpc_handlers[msg_name] = allowed and true or nil
end

--- то же что limit, но с отдельным счётчиком для RPC
function inf_lib.net.limitRPC(msg_name, max_calls, window)
    setLimit(rpc_limits, "limitRPC", msg_name, max_calls, window)
end

--
-- отправка
--

local active_message

--- регистрирует сообщение и начинает ручную запись через net.Write*
function inf_lib.net.start(msg_name, unreliable)
    inf_lib.net.register(msg_name)
    net.Start(msg_name, unreliable)
    active_message = msg_name
end

local function canSendTo(target)
    if target == nil then return true end
    if istable(target) then return true end
    return IsEntity(target) and target:IsPlayer()
end

local function finishSend(target)
    local name = active_message
    active_message = nil
    local bytes
    if name then
        -- net.BytesWritten учитывает ещё 24 служебных бита движка
        local _, bits = net.BytesWritten()
        if bits then bytes = math.ceil((bits - 24) / 8) end
    end
    if CLIENT then
        net.SendToServer()
    elseif target == nil then
        net.Broadcast()
    else
        net.Send(target)
    end
    if bytes then
        local c = counter(name)
        c.sent = c.sent + 1
        c.sentBytes = c.sentBytes + bytes
    end
    return true
end

local function sendMessage(msg_name, target, unreliable, ...)
    validateName(msg_name, "send")
    if SERVER and not canSendTo(target) then return false end

    local started = false
    local ok, err = pcall(function(...)
        inf_lib.net.start(msg_name, unreliable)
        started = true
        writeArgs(msg_name, ...)
    end, ...)
    if not ok then
        if started then
            active_message = nil
            net.Abort()
        end
        safeLogError("prepareSend:" .. msg_name, err)
        return false
    end
    return finishSend(target)
end

--- сам записывает аргументы. на сервере target это игрок, список игроков или nil (всем), на клиенте отправляет серверу
function inf_lib.net.send(msg_name, target, ...)
    return sendMessage(msg_name, target, false, ...)
end

--- то же что send, но без гарантии доставки
function inf_lib.net.sendUnreliable(msg_name, target, ...)
    return sendMessage(msg_name, target, true, ...)
end

function inf_lib.net.broadcast(msg_name, ...)
    if CLIENT then
        error("inf_lib.net.broadcast can only be called on server")
    end

    return inf_lib.net.send(msg_name, nil, ...)
end

function inf_lib.net.sendTo(msg_name, ply, ...)
    if CLIENT then
        error("inf_lib.net.sendTo can only be called on server")
    end

    return inf_lib.net.send(msg_name, ply, ...)
end

--- отправляет всем игрокам кроме ботов и omitted_ply
function inf_lib.net.sendOmit(msg_name, omitted_ply, ...)
    if CLIENT then
        error("inf_lib.net.sendOmit can only be called on server")
    end

    local recipients = {}
    for _, ply in ipairs(player.GetHumans()) do
        if ply ~= omitted_ply then
            recipients[#recipients + 1] = ply
        end
    end

    return inf_lib.net.send(msg_name, recipients, ...)
end

--- отправляет только игрокам, у которых origin попадает в PVS. если получателей нет, тоже возвращает true
function inf_lib.net.sendPVS(msg_name, origin, ...)
    if CLIENT then
        error("inf_lib.net.sendPVS can only be called on server")
    end

    if not isvector(origin) then
        error("inf_lib.net.sendPVS: origin must be a vector")
    end

    local recipients = {}
    for _, ply in ipairs(player.GetHumans()) do
        if IsValid(ply) and ply.TestPVS and ply:TestPVS(origin) then
            recipients[#recipients + 1] = ply
        end
    end

    if #recipients == 0 then
        return true
    end

    return inf_lib.net.send(msg_name, recipients, ...)
end

function inf_lib.net.sendToServer(msg_name, ...)
    if SERVER then
        error("inf_lib.net.sendToServer can only be called on client")
    end

    return inf_lib.net.send(msg_name, nil, ...)
end

--- отправляет уже записанное через net.Write* сообщение. на сервере nil в target означает отправку всем
function inf_lib.net.rawSend(target)
    return finishSend(target)
end

--
-- запросы и ответы
--

local function beginRequest(all, msg_name, target, callback, timeout, ...)
    validateName(msg_name, "request")
    if not isfunction(callback) then error("inf_lib.net.request: expected a callback") end

    local recipients
    if SERVER then
        if not canSendTo(target) then return false end
        recipients = {}
        if target == nil or istable(target) then
            local players = target or (all and player.GetHumans() or player.GetAll())
            local unique = {}
            for _, ply in ipairs(players) do
                if not IsValid(ply) or not ply:IsPlayer() then return false end
                if not recipients[ply] then
                    recipients[ply] = true
                    unique[#unique + 1] = ply
                end
            end
            if all then target = unique end
        else
            recipients[target] = true
        end
    end

    request_sequence = request_sequence + 1
    inf_lib.net.request_sequence = request_sequence
    local id = request_sequence
    if all and not next(recipients) then
        safeCall("requestAll", callback, {}, false)
        return true, id
    end

    pending_requests[id] = {
        callback = callback,
        recipients = recipients,
        results = all and {} or nil,
        expire_at = CurTime() + (tonumber(timeout) or 8)
    }
    if not inf_lib.net.send(request_message, target, id, msg_name, ...) then
        pending_requests[id] = nil
        return false
    end
    return true, id
end

--- возвращает true, request_id или false при неудаче. из нескольких ответов принимает только первый
--- на сервере вызывает callback(ply, ok, ...), на клиенте callback(ok, ...). по таймауту ok = false и ошибка "timeout"
function inf_lib.net.request(msg_name, target, callback, timeout, ...)
    return beginRequest(false, msg_name, target, callback, timeout, ...)
end

--- ждёт всех игроков из target (nil = все без ботов), затем вызывает callback(results, timed_out)
--- results[ply] = {ok = true, values = {n = 2, ...}}. для неответивших ok = false и values[1] = "timeout"
function inf_lib.net.requestAll(msg_name, target, callback, timeout, ...)
    if CLIENT then error("inf_lib.net.requestAll: server only") end
    return beginRequest(true, msg_name, target, callback, timeout, ...)
end

--- снимает ожидание ответа без вызова callback. уже отправленный запрос дойдёт до получателя
function inf_lib.net.cancelRequest(id)
    if not pending_requests[id] then return false end
    pending_requests[id] = nil
    return true
end

--- вручную отправляет ответ по request_id. на клиенте первый аргумент игнорируется
function inf_lib.net.reply(ply_or_nil, request_id, ok, ...)
    if CLIENT then
        return inf_lib.net.send(response_message, nil, request_id, ok, ...)
    end

    return inf_lib.net.send(response_message, ply_or_nil, request_id, ok, ...)
end

local function completeRequest(id, state, timed_out, ply, ok, ...)
    pending_requests[id] = nil
    local context = "requestCallback:" .. id
    if state.results then
        for missing in pairs(state.recipients) do
            state.results[missing] = { ok = false, values = pack("timeout") }
        end
        safeCall(context, state.callback, state.results, timed_out)
    elseif SERVER then
        safeCall(context, state.callback, ply, ok, ...)
    else
        safeCall(context, state.callback, ok, ...)
    end
end

local function gcPendingRequests()
    local profiler = inf_lib.net.profiler
    local started = profiler and SysTime()
    local now = CurTime()
    for id, state in pairs(pending_requests) do
        if now >= state.expire_at then
            completeRequest(id, state, true, nil, false, "timeout")
        end
    end
    if profiler then safeCall("profiler", profiler, "Timer>inf_lib.net.gc", SysTime() - started) end
end

--- передаёт время очистки запросов в fn(name, seconds). nil отключает замеры
function inf_lib.net.setProfiler(fn)
    if fn ~= nil and not isfunction(fn) then error("inf_lib.net.setProfiler: expected a function") end
    inf_lib.net.profiler = fn
end

timer.Create("inf_lib.net.gc", 1, 0, gcPendingRequests)
if SERVER then
    timer.Create("inf_lib.net.pruneLimits", 60, 0, gcRateLimits)
end

local function validRequestID(id)
    return isnumber(id) and id > 0 and id <= 9007199254740991 and id % 1 == 0
end

local function handleRequest(ply, id, name, ...)
    if not validRequestID(id) or not isstring(name) then return end
    if not rpc_handlers[name] then return inf_lib.net.reply(ply, id, false, "rpc not allowed") end
    local handler = handlers[name]
    if not handler then return inf_lib.net.reply(ply, id, false, "no handler for " .. name) end
    if not checkLimit(name, ply, rpc_limits, rpc_rate_state) then
        return inf_lib.net.reply(ply, id, false, "rpc rate limit")
    end

    local args, count = { ... }, select("#", ...)
    if not applyMiddlewares(name, ply, args, count) then
        return inf_lib.net.reply(ply, id, false, "rpc denied by middleware")
    end

    local result
    if SERVER then
        result = pack(pcall(handler, ply, unpack_fn(args, 1, count)))
    else
        result = pack(pcall(handler, unpack_fn(args, 1, count)))
    end
    if not result[1] then
        safeLogError("rpcHandler:" .. name, result[2])
        return inf_lib.net.reply(ply, id, false, "internal error")
    end
    if result.n > 254 or not inf_lib.net.reply(ply, id, unpackPacked(result)) then
        inf_lib.net.reply(ply, id, false, "invalid response")
    end
end

local function handleResponse(ply, id, ok, ...)
    if not validRequestID(id) or not isbool(ok) then return end
    local state = pending_requests[id]
    if not state or CurTime() >= state.expire_at then return end
    if SERVER and (not state.recipients or not state.recipients[ply]) then return end

    if state.results then
        state.recipients[ply] = nil
        state.results[ply] = { ok = ok, values = pack(...) }
        if next(state.recipients) then return end
    end
    completeRequest(id, state, false, ply, ok, ...)
end

if SERVER then
    inf_lib.net.hook(request_message, handleRequest)
    inf_lib.net.hook(response_message, handleResponse)
else
    inf_lib.net.hook(request_message, function(...) return handleRequest(nil, ...) end)
    inf_lib.net.hook(response_message, function(...) return handleResponse(nil, ...) end)
end

function inf_lib.net.exists(msg_name)
    validateName(msg_name, "exists")
    return handlers[msg_name] ~= nil
end


--
-- пространства имён
--

local scoped_methods = {
    "register", "hook", "once", "rawHook", "unhook", "use", "removeMiddleware",
    "limit", "hookRPC", "allowRPC", "limitRPC", "schema", "start", "send",
    "sendUnreliable", "broadcast", "sendTo", "sendOmit", "sendPVS", "sendToServer",
    "request", "requestAll", "exists", "stats", "resetStats"
}

--- добавляет префикс к имени сообщения. namespace("inventory").send("open", ply) -> send("inventory.open", ply)
function inf_lib.net.namespace(prefix)
    validateName(prefix, "namespace")
    local scope = {}
    for _, method in ipairs(scoped_methods) do
        scope[method] = function(name, ...)
            validateName(name, method)
            return inf_lib.net[method](prefix .. "." .. name, ...)
        end
    end
    scope.cancelRequest = inf_lib.net.cancelRequest
    scope.rawSend = inf_lib.net.rawSend
    scope.reply = inf_lib.net.reply
    return scope
end

return inf_lib.net
