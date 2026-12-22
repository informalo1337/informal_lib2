inf_lib.funca = inf_lib.funca or {}

local funca = inf_lib.funca

local unpack_fn = unpack or table.unpack
local math_floor = math.floor
local math_huge = math.huge
local tonumber_fn = tonumber
local tostring_fn = tostring
local clock = RealTime or CurTime

local timer_sequence = funca.timer_sequence or 0

local function pack(...)
    return {
        n = select("#", ...),
        ...
    }
end

local function unpackPacked(data)
    return unpack_fn(data, 1, data.n or #data)
end

funca.pack = pack
funca.unpackPacked = unpackPacked

local function concatPacked(left, right)
    local merged = { n = left.n + right.n }

    for i = 1, left.n do
        merged[i] = left[i]
    end

    for i = 1, right.n do
        merged[left.n + i] = right[i]
    end

    return merged
end

local function safeLogError(context_name, err)
    if inf_lib and inf_lib.Error then
        inf_lib.Error("[funca] " .. context_name .. " failed: " .. tostring_fn(err))
        return
    end

    ErrorNoHalt("[inf_lib.funca] " .. context_name .. " failed: " .. tostring_fn(err) .. "\n")
end

local function safeCall(context_name, fn, ...)
    local ok, a, b, c, d, e, f = xpcall(fn, debug.traceback, ...)
    if not ok then
        safeLogError(context_name, a)
        return false
    end

    return true, a, b, c, d, e, f
end

local function validateFunction(value, arg_name, source)
    if not isfunction(value) then
        error("inf_lib.funca." .. source .. ": " .. arg_name .. " must be a function")
    end
end

local function validateCount(value, arg_name, source, allow_zero)
    value = tonumber_fn(value)

    if not value then
        error("inf_lib.funca." .. source .. ": " .. arg_name .. " must be a number")
    end

    value = math_floor(value)

    if allow_zero then
        if value < 0 then
            error("inf_lib.funca." .. source .. ": " .. arg_name .. " must be >= 0")
        end
    else
        if value <= 0 then
            error("inf_lib.funca." .. source .. ": " .. arg_name .. " must be > 0")
        end
    end

    return value
end

local function validateDelay(delay, source)
    delay = tonumber_fn(delay)

    if not delay or delay < 0 then
        error("inf_lib.funca." .. source .. ": delay must be >= 0")
    end

    return delay
end

local function nextTimerName(prefix)
    timer_sequence = timer_sequence + 1
    funca.timer_sequence = timer_sequence

    return "inf_lib.funca." .. prefix .. "." .. timer_sequence
end

local nil_sentinel = {}

local function normalizeKey(value)
    if value == nil then
        return nil_sentinel
    end

    return value
end

function funca.noop()
end

function funca.identity(...)
    return ...
end

--- возвращает функцию, которая при каждом вызове возвращает все переданные в constant значения
function funca.constant(...)
    local values = pack(...)

    return function()
        return unpackPacked(values)
    end
end

--- оборачивает fn в функцию с обратным условием (not fn(...))
function funca.negate(fn)
    validateFunction(fn, "fn", "negate")

    return function(...)
        return not fn(...)
    end
end

--- подставляет аргументы в начало вызова. bind(fn, a, b)(c) -> fn(a, b, c)
function funca.bind(fn, ...)
    validateFunction(fn, "fn", "bind")

    local bound_args = pack(...)

    return function(...)
        local args = concatPacked(bound_args, pack(...))
        return fn(unpackPacked(args))
    end
end

--
-- количество вызовов
--

--- вызывает fn один раз, дальше возвращает результаты первого вызова
function funca.once(fn)
    validateFunction(fn, "fn", "once")

    local called = false
    local results = nil

    return function(...)
        if not called then
            results = pack(fn(...))
            called = true
        end

        return unpackPacked(results)
    end
end

--- вызывает fn только первые count раз
function funca.before(count, fn)
    count = validateCount(count, "count", "before", true)
    validateFunction(fn, "fn", "before")

    local remaining = count

    return function(...)
        if remaining <= 0 then
            return
        end

        remaining = remaining - 1
        return fn(...)
    end
end

--- вызывает fn начиная с вызова номер count (включительно) и каждый раз после него
function funca.after(count, fn)
    count = validateCount(count, "count", "after", true)
    validateFunction(fn, "fn", "after")

    local remaining = count

    return function(...)
        if remaining > 0 then
            remaining = remaining - 1

            if remaining > 0 then
                return
            end
        end

        return fn(...)
    end
end

local function buildChain(source, reverse, ...)
    local count = select("#", ...)

    if count == 0 then
        return function(...)
            return ...
        end
    end

    local funcs = { ... }

    for i = 1, count do
        validateFunction(funcs[i], "fn #" .. i, source)
    end

    return function(...)
        local results = pack(...)

        if reverse then
            for i = count, 1, -1 do
                results = pack(funcs[i](unpackPacked(results)))
            end
        else
            for i = 1, count do
                results = pack(funcs[i](unpackPacked(results)))
            end
        end

        return unpackPacked(results)
    end
end

--
-- цепочки функций
--

--- вызывает функции справа налево. compose(f, g)(...) -> f(g(...))
function funca.compose(...)
    return buildChain("compose", true, ...)
end

--- то же но слева направо. pipe(f, g)(...) -> g(f(...))
function funca.pipe(...)
    return buildChain("pipe", false, ...)
end

--- собирает аргументы по частям и передаёт первые arity штук в fn. curry(fn, 3)(a)(b, c) -> fn(a, b, c)
function funca.curry(fn, arity)
    validateFunction(fn, "fn", "curry")
    arity = validateCount(arity, "arity", "curry", false)

    local function makeStep(collected)
        return function(...)
            local merged = concatPacked(collected, pack(...))

            if merged.n >= arity then
                return fn(unpack_fn(merged, 1, arity))
            end

            return makeStep(merged)
        end
    end

    return makeStep(pack())
end

--- кэширует результаты fn по всем аргументам или по значениям, которые вернула resolver(...)
function funca.memoize(fn, resolver)
    validateFunction(fn, "fn", "memoize")

    if resolver ~= nil then
        validateFunction(resolver, "resolver", "memoize")
    end

    local root = {
        children = {}
    }

    local function getNode(args)
        local node = root

        for i = 1, args.n do
            local key = normalizeKey(args[i])
            local children = node.children
            local next_node = children[key]

            if not next_node then
                next_node = {
                    children = {}
                }
                children[key] = next_node
            end

            node = next_node
        end

        return node
    end

    return function(...)
        local key_args

        if resolver then
            key_args = pack(resolver(...))
        else
            key_args = pack(...)
        end

        local node = getNode(key_args)

        if node.has_result then
            return unpackPacked(node.result)
        end

        local result = pack(fn(...))
        node.result = result
        node.has_result = true

        return unpackPacked(result)
    end
end

--
-- вызовы по таймеру
--

--- вызывает fn с последними аргументами после паузы в delay секунд. с immediate = true срабатывает только первый вызов в серии
--- возвращает обёртку и control (cancel, flush, pending)
function funca.debounce(delay, fn, immediate)
    delay = validateDelay(delay, "debounce")
    validateFunction(fn, "fn", "debounce")

    local timer_name = nextTimerName("debounce")
    local pending_args = nil
    local has_pending = false

    local function clearPending()
        pending_args = nil
        has_pending = false
    end

    local control = {}

    function control.cancel()
        timer.Remove(timer_name)
        clearPending()
    end

    function control.flush()
        timer.Remove(timer_name)

        if not has_pending then
            return
        end

        local args = pending_args
        clearPending()
        safeCall("debounce", fn, unpackPacked(args))
    end

    function control.pending()
        return timer.Exists(timer_name) or has_pending
    end

    control.timer_name = timer_name

    local function wrapped(...)
        local args = pack(...)
        local active = timer.Exists(timer_name)

        if immediate and not active then
            clearPending()
            safeCall("debounce", fn, unpackPacked(args))

            timer.Create(timer_name, delay, 1, function()
                clearPending()
            end)

            return
        end

        pending_args = args
        has_pending = true

        timer.Create(timer_name, delay, 1, function()
            if immediate then
                clearPending()
                return
            end

            if not has_pending then
                return
            end

            local queued = pending_args
            clearPending()
            safeCall("debounce", fn, unpackPacked(queued))
        end)
    end

    return wrapped, control
end

--- вызывает fn не чаще раза в delay секунд. последний вызов за это время откладывает до конца интервала, при trailing = false пропускает
--- возвращает обёртку и control (cancel, flush, pending)
function funca.throttle(delay, fn, trailing)
    delay = validateDelay(delay, "throttle")
    validateFunction(fn, "fn", "throttle")

    if trailing == nil then
        trailing = true
    end

    local timer_name = nextTimerName("throttle")
    local last_call_at = -math_huge
    local queued_args = nil
    local has_queued = false

    local function clearQueued()
        queued_args = nil
        has_queued = false
    end

    local function invoke(args)
        last_call_at = clock()
        safeCall("throttle", fn, unpackPacked(args))
    end

    local control = {}

    function control.cancel()
        timer.Remove(timer_name)
        clearQueued()
    end

    function control.flush()
        if not has_queued then
            timer.Remove(timer_name)
            return
        end

        timer.Remove(timer_name)

        local args = queued_args
        clearQueued()
        invoke(args)
    end

    function control.pending()
        return has_queued
    end

    control.timer_name = timer_name

    local function schedule(remaining)
        timer.Create(timer_name, remaining, 1, function()
            if not has_queued then
                return
            end

            local args = queued_args
            clearQueued()
            invoke(args)
        end)
    end

    local function wrapped(...)
        local now_time = clock()
        local args = pack(...)

        if last_call_at == -math_huge or now_time - last_call_at >= delay then
            timer.Remove(timer_name)
            clearQueued()
            invoke(args)
            return
        end

        if not trailing then
            return
        end

        queued_args = args
        has_queued = true

        local remaining = delay - (now_time - last_call_at)
        if remaining < 0 then
            remaining = 0
        end

        schedule(remaining)
    end

    return wrapped, control
end

return inf_lib.funca
