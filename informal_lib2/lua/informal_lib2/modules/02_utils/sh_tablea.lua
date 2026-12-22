inf_lib.tablea = inf_lib.tablea or {}

local tablea = inf_lib.tablea

local math_floor = math.floor
local math_random = math.random
local math_min = math.min
local math_max = math.max
local math_huge = math.huge
local table_insert = table.insert
local table_sort = table.sort
local table_concat = table.concat

local function validateTable(value, arg_name, source)
    if not istable(value) then
        error("inf_lib.tablea." .. source .. ": " .. arg_name .. " must be a table")
    end
end

local function validateFunction(value, arg_name, source)
    if not isfunction(value) then
        error("inf_lib.tablea." .. source .. ": " .. arg_name .. " must be a function")
    end
end

--
-- база (итераторы)
--

--- вызывает fn(value, index) для каждого элемента последовательности
function tablea.forEach(tbl, fn)
    validateTable(tbl, "tbl", "forEach")
    validateFunction(fn, "fn", "forEach")

    for i = 1, #tbl do
        if fn(tbl[i], i) == false then
            break
        end
    end
end

--- то же но для пар ключ-значение (включая нечисловые ключи)
function tablea.forEachKV(tbl, fn)
    validateTable(tbl, "tbl", "forEachKV")
    validateFunction(fn, "fn", "forEachKV")

    for k, v in pairs(tbl) do
        if fn(v, k) == false then
            break
        end
    end
end

--
-- трансформаторы
--


--- возвращает новую таблицу, где каждый элемент прошёл через fn(value, index)
function tablea.map(tbl, fn)
    validateTable(tbl, "tbl", "map")
    validateFunction(fn, "fn", "map")

    local result = {}

    for i = 1, #tbl do
        result[i] = fn(tbl[i], i)
    end

    return result
end

--- map для пар ключ-значение. fn(value, key) -> new_value
function tablea.mapKV(tbl, fn)
    validateTable(tbl, "tbl", "mapKV")
    validateFunction(fn, "fn", "mapKV")

    local result = {}

    for k, v in pairs(tbl) do
        result[k] = fn(v, k)
    end

    return result
end

--- возвращает новую таблицу только с элементами, для которых fn(value, index) вернула true
function tablea.filter(tbl, fn)
    validateTable(tbl, "tbl", "filter")
    validateFunction(fn, "fn", "filter")

    local result = {}
    local n = 0

    for i = 1, #tbl do
        local v = tbl[i]

        if fn(v, i) then
            n = n + 1
            result[n] = v
        end
    end

    return result
end

--- filter для пар ключ-значение
function tablea.filterKV(tbl, fn)
    validateTable(tbl, "tbl", "filterKV")
    validateFunction(fn, "fn", "filterKV")

    local result = {}

    for k, v in pairs(tbl) do
        if fn(v, k) then
            result[k] = v
        end
    end

    return result
end

--- убирает элементы, для которых fn вернула true (обратный filter)
function tablea.reject(tbl, fn)
    validateTable(tbl, "tbl", "reject")
    validateFunction(fn, "fn", "reject")

    local result = {}
    local n = 0

    for i = 1, #tbl do
        local v = tbl[i]

        if not fn(v, i) then
            n = n + 1
            result[n] = v
        end
    end

    return result
end

--- сворачивает массив слева направо: reduce({1,2,3}, fn, 0)
function tablea.reduce(tbl, fn, initial)
    validateTable(tbl, "tbl", "reduce")
    validateFunction(fn, "fn", "reduce")

    local acc = initial
    local start = 1

    if acc == nil then
        if #tbl == 0 then
            error("inf_lib.tablea.reduce: empty table with no initial value")
        end

        acc = tbl[1]
        start = 2
    end

    for i = start, #tbl do
        acc = fn(acc, tbl[i], i)
    end

    return acc
end

--- сворачивает массив справа налево
function tablea.reduceRight(tbl, fn, initial)
    validateTable(tbl, "tbl", "reduceRight")
    validateFunction(fn, "fn", "reduceRight")

    local len = #tbl
    local acc = initial
    local start = len

    if acc == nil then
        if len == 0 then
            error("inf_lib.tablea.reduceRight: empty table with no initial value")
        end

        acc = tbl[len]
        start = len - 1
    end

    for i = start, 1, -1 do
        acc = fn(acc, tbl[i], i)
    end

    return acc
end

--- раскрывает массив массивов на один уровень: {{1,2},{3}} -> {1,2,3}
function tablea.flatten(tbl)
    validateTable(tbl, "tbl", "flatten")

    local result = {}
    local n = 0

    for i = 1, #tbl do
        local v = tbl[i]

        if istable(v) then
            for j = 1, #v do
                n = n + 1
                result[n] = v[j]
            end
        else
            n = n + 1
            result[n] = v
        end
    end

    return result
end

--- рекурсивно раскрывает вложенные массивы до плоского списка
function tablea.flattenDeep(tbl)
    validateTable(tbl, "tbl", "flattenDeep")

    local result = {}
    local n = 0

    local function walk(t)
        for i = 1, #t do
            local v = t[i]

            if istable(v) then
                walk(v)
            else
                n = n + 1
                result[n] = v
            end
        end
    end

    walk(tbl)
    return result
end

--- map + flatten в одно действие
function tablea.flatMap(tbl, fn)
    validateTable(tbl, "tbl", "flatMap")
    validateFunction(fn, "fn", "flatMap")

    local result = {}
    local n = 0

    for i = 1, #tbl do
        local v = fn(tbl[i], i)

        if istable(v) then
            for j = 1, #v do
                n = n + 1
                result[n] = v[j]
            end
        else
            n = n + 1
            result[n] = v
        end
    end

    return result
end

--
-- поиск
--

--- возвращает первый элемент, для которого fn(value, index) вернула true
function tablea.find(tbl, fn)
    validateTable(tbl, "tbl", "find")
    validateFunction(fn, "fn", "find")

    for i = 1, #tbl do
        local v = tbl[i]

        if fn(v, i) then
            return v, i
        end
    end

    return nil, nil
end

--- возвращает последний элемент, для которого fn вернула true
function tablea.findLast(tbl, fn)
    validateTable(tbl, "tbl", "findLast")
    validateFunction(fn, "fn", "findLast")

    for i = #tbl, 1, -1 do
        local v = tbl[i]

        if fn(v, i) then
            return v, i
        end
    end

    return nil, nil
end

--- возвращает индекс первого вхождения value
function tablea.indexOf(tbl, value)
    validateTable(tbl, "tbl", "indexOf")

    for i = 1, #tbl do
        if tbl[i] == value then
            return i
        end
    end

    return nil
end

--- возвращает индекс последнего вхождения value
function tablea.lastIndexOf(tbl, value)
    validateTable(tbl, "tbl", "lastIndexOf")

    for i = #tbl, 1, -1 do
        if tbl[i] == value then
            return i
        end
    end

    return nil
end

--- содержит ли массив такое то значение
function tablea.contains(tbl, value)
    return tablea.indexOf(tbl, value) ~= nil
end

--
-- проверки
--

--- все ли элементы удовлетворяют fn
function tablea.every(tbl, fn)
    validateTable(tbl, "tbl", "every")
    validateFunction(fn, "fn", "every")

    for i = 1, #tbl do
        if not fn(tbl[i], i) then
            return false
        end
    end

    return true
end

--- хотя бы один элемент удовлетворяет fn
function tablea.some(tbl, fn)
    validateTable(tbl, "tbl", "some")
    validateFunction(fn, "fn", "some")

    for i = 1, #tbl do
        if fn(tbl[i], i) then
            return true
        end
    end

    return false
end

--- ни один элемент не удовлетворяет fn
function tablea.none(tbl, fn)
    return not tablea.some(tbl, fn)
end

--
-- агрегация
--

--- количество элементов, удовлетворяющих fn. Без fn - длина массива
function tablea.count(tbl, fn)
    validateTable(tbl, "tbl", "count")

    if not fn then
        return #tbl
    end

    validateFunction(fn, "fn", "count")

    local n = 0

    for i = 1, #tbl do
        if fn(tbl[i], i) then
            n = n + 1
        end
    end

    return n
end

--- количество всех ключей (включая нечисловые)
function tablea.countKV(tbl)
    validateTable(tbl, "tbl", "countKV")

    local n = 0

    for _ in pairs(tbl) do
        n = n + 1
    end

    return n
end

--- сумма элементов. fn(value, index) -> number (опционально)
function tablea.sum(tbl, fn)
    validateTable(tbl, "tbl", "sum")

    local total = 0

    for i = 1, #tbl do
        local v = fn and fn(tbl[i], i) or tbl[i]
        total = total + v
    end

    return total
end

--- минимальный элемент; fn - опциональная функция для извлечения числа
function tablea.min(tbl, fn)
    validateTable(tbl, "tbl", "min")

    if #tbl == 0 then
        return nil
    end

    local best = nil
    local best_val = math_huge

    for i = 1, #tbl do
        local v = tbl[i]
        local cmp = fn and fn(v, i) or v

        if cmp < best_val then
            best_val = cmp
            best = v
        end
    end

    return best
end

--- максимальный элемент
function tablea.max(tbl, fn)
    validateTable(tbl, "tbl", "max")

    if #tbl == 0 then
        return nil
    end

    local best = nil
    local best_val = -math_huge

    for i = 1, #tbl do
        local v = tbl[i]
        local cmp = fn and fn(v, i) or v

        if cmp > best_val then
            best_val = cmp
            best = v
        end
    end

    return best
end

--
-- группировка и разделение
--

--- группирует элементы по ключу, который возвращает fn(value, index)
function tablea.groupBy(tbl, fn)
    validateTable(tbl, "tbl", "groupBy")
    validateFunction(fn, "fn", "groupBy")

    local groups = {}

    for i = 1, #tbl do
        local v = tbl[i]
        local key = fn(v, i)

        if not groups[key] then
            groups[key] = {}
        end

        table_insert(groups[key], v)
    end

    return groups
end

--- создаёт словарь key -> value; fn(value, index) -> key
function tablea.keyBy(tbl, fn)
    validateTable(tbl, "tbl", "keyBy")
    validateFunction(fn, "fn", "keyBy")

    local result = {}

    for i = 1, #tbl do
        local v = tbl[i]
        result[fn(v, i)] = v
    end

    return result
end

--- разделяет массив на два: первый - где fn вернула true, второй - false
function tablea.partition(tbl, fn)
    validateTable(tbl, "tbl", "partition")
    validateFunction(fn, "fn", "partition")

    local pass = {}
    local fail = {}
    local pn, fn2 = 0, 0

    for i = 1, #tbl do
        local v = tbl[i]

        if fn(v, i) then
            pn = pn + 1
            pass[pn] = v
        else
            fn2 = fn2 + 1
            fail[fn2] = v
        end
    end

    return pass, fail
end

--- разбивает массив на чанки по размеру элементов
function tablea.chunk(tbl, size)
    validateTable(tbl, "tbl", "chunk")
    size = size or 1

    if size < 1 then
        error("inf_lib.tablea.chunk: size must be >= 1")
    end

    size = math_floor(size)

    local result = {}
    local n = 0
    local len = #tbl

    for i = 1, len, size do
        n = n + 1
        local piece = {}
        local pn = 0

        for j = i, math_min(i + size - 1, len) do
            pn = pn + 1
            piece[pn] = tbl[j]
        end

        result[n] = piece
    end

    return result
end

--
-- множества
--

--- уникальные элементы массива (сохраняя порядок)
function tablea.unique(tbl)
    validateTable(tbl, "tbl", "unique")

    local seen = {}
    local result = {}
    local n = 0

    for i = 1, #tbl do
        local v = tbl[i]

        if not seen[v] then
            seen[v] = true
            n = n + 1
            result[n] = v
        end
    end

    return result
end

--- уникальные по ключу, который возвращает fn(value)
function tablea.uniqueBy(tbl, fn)
    validateTable(tbl, "tbl", "uniqueBy")
    validateFunction(fn, "fn", "uniqueBy")

    local seen = {}
    local result = {}
    local n = 0

    for i = 1, #tbl do
        local v = tbl[i]
        local key = fn(v, i)

        if not seen[key] then
            seen[key] = true
            n = n + 1
            result[n] = v
        end
    end

    return result
end

--- элементы, которые есть в обоих массивах
function tablea.intersection(a, b)
    validateTable(a, "a", "intersection")
    validateTable(b, "b", "intersection")

    local set = {}

    for i = 1, #b do
        set[b[i]] = true
    end

    local result = {}
    local n = 0

    for i = 1, #a do
        local v = a[i]

        if set[v] then
            n = n + 1
            result[n] = v
        end
    end

    return tablea.unique(result)
end

--- элементы a, которых нет в b
function tablea.difference(a, b)
    validateTable(a, "a", "difference")
    validateTable(b, "b", "difference")

    local set = {}

    for i = 1, #b do
        set[b[i]] = true
    end

    local result = {}
    local n = 0

    for i = 1, #a do
        local v = a[i]

        if not set[v] then
            n = n + 1
            result[n] = v
        end
    end

    return result
end

--- объединение двух массивов (уникальные элементы)
function tablea.union(a, b)
    validateTable(a, "a", "union")
    validateTable(b, "b", "union")

    local seen = {}
    local result = {}
    local n = 0

    for i = 1, #a do
        local v = a[i]

        if not seen[v] then
            seen[v] = true
            n = n + 1
            result[n] = v
        end
    end

    for i = 1, #b do
        local v = b[i]

        if not seen[v] then
            seen[v] = true
            n = n + 1
            result[n] = v
        end
    end

    return result
end

-- 
-- извлечение
--

--- первые n элементов
function tablea.take(tbl, n)
    validateTable(tbl, "tbl", "take")
    n = math_min(n or 1, #tbl)

    local result = {}

    for i = 1, n do
        result[i] = tbl[i]
    end

    return result
end

--- последние n элементов
function tablea.takeLast(tbl, n)
    validateTable(tbl, "tbl", "takeLast")
    local len = #tbl
    n = math_min(n or 1, len)

    local result = {}
    local start = len - n + 1

    for i = start, len do
        result[i - start + 1] = tbl[i]
    end

    return result
end

--- все элементы кроме первых n
function tablea.drop(tbl, n)
    validateTable(tbl, "tbl", "drop")
    n = n or 1

    local result = {}
    local len = #tbl
    local rn = 0

    for i = n + 1, len do
        rn = rn + 1
        result[rn] = tbl[i]
    end

    return result
end

--- все элементы кроме последних n
function tablea.dropLast(tbl, n)
    validateTable(tbl, "tbl", "dropLast")
    n = n or 1

    local len = #tbl
    local keep = math_max(len - n, 0)
    local result = {}

    for i = 1, keep do
        result[i] = tbl[i]
    end

    return result
end

--- срез массива [from, to] включительно
function tablea.slice(tbl, from, to)
    validateTable(tbl, "tbl", "slice")
    local len = #tbl
    from = math_max(from or 1, 1)
    to = math_min(to or len, len)

    local result = {}
    local n = 0

    for i = from, to do
        n = n + 1
        result[n] = tbl[i]
    end

    return result
end

--
-- Извлечение полей
--

--- извлекает поле key из каждого элемента таблицы
function tablea.pluck(tbl, key)
    validateTable(tbl, "tbl", "pluck")

    local result = {}

    for i = 1, #tbl do
        local v = tbl[i]
        result[i] = istable(v) and v[key] or nil
    end

    return result
end

--
-- конвертация
--

--- список ключей таблицы
function tablea.keys(tbl)
    validateTable(tbl, "tbl", "keys")

    local result = {}
    local n = 0

    for k in pairs(tbl) do
        n = n + 1
        result[n] = k
    end

    return result
end

--- список значений таблицы
function tablea.values(tbl)
    validateTable(tbl, "tbl", "values")

    local result = {}
    local n = 0

    for _, v in pairs(tbl) do
        n = n + 1
        result[n] = v
    end

    return result
end

--- меняет ключи и значения местами
function tablea.invert(tbl)
    validateTable(tbl, "tbl", "invert")

    local result = {}

    for k, v in pairs(tbl) do
        result[v] = k
    end

    return result
end

--- массив пар {{key, value}, ...}
function tablea.entries(tbl)
    validateTable(tbl, "tbl", "entries")

    local result = {}
    local n = 0

    for k, v in pairs(tbl) do
        n = n + 1
        result[n] = { k, v }
    end

    return result
end

--- обратная ентри: пары -> таблица
function tablea.fromEntries(pairs_tbl)
    validateTable(pairs_tbl, "pairs_tbl", "fromEntries")

    local result = {}

    for i = 1, #pairs_tbl do
        local pair = pairs_tbl[i]
        result[pair[1]] = pair[2]
    end

    return result
end

--
-- копирование / слияние
--

--- поверхностная копия.
function tablea.copy(tbl)
    validateTable(tbl, "tbl", "copy")

    local result = {}

    for k, v in pairs(tbl) do
        result[k] = v
    end

    return result
end

--- глубокая копия (рекурсивная)
function tablea.deepCopy(tbl)
    validateTable(tbl, "tbl", "deepCopy")

    local copies = {}

    local function doCopy(t)
        if not istable(t) then
            return t
        end

        if copies[t] then
            return copies[t]
        end

        local c = {}
        copies[t] = c

        for k, v in pairs(t) do
            c[doCopy(k)] = doCopy(v)
        end

        local mt = getmetatable(t)

        if mt then
            setmetatable(c, doCopy(mt))
        end

        return c
    end

    return doCopy(tbl)
end

--- объединяет несколько таблиц в одну (поверхностно). последние перезаписывают
function tablea.merge(...)
    local count = select("#", ...)
    local result = {}

    for i = 1, count do
        local t = select(i, ...)

        if istable(t) then
            for k, v in pairs(t) do
                result[k] = v
            end
        end
    end

    return result
end

--- глубокое рекурсивное слияние. таблицы мержатся, остальное перезаписывается
function tablea.deepMerge(...)
    local count = select("#", ...)

    local function merge2(base, over)
        local result = {}

        for k, v in pairs(base) do
            result[k] = v
        end

        for k, v in pairs(over) do
            if istable(v) and istable(result[k]) then
                result[k] = merge2(result[k], v)
            else
                result[k] = v
            end
        end

        return result
    end

    local result = {}

    for i = 1, count do
        local t = select(i, ...)

        if istable(t) then
            result = merge2(result, t)
        end
    end

    return result
end

--
-- перемешивание
--

--- перемешивает массив (Fisher-Yates). возвращает новый массив
function tablea.shuffle(tbl)
    validateTable(tbl, "tbl", "shuffle")

    local result = {}

    for i = 1, #tbl do
        result[i] = tbl[i]
    end

    for i = #result, 2, -1 do
        local j = math_random(1, i)
        result[i], result[j] = result[j], result[i]
    end

    return result
end

--- случайный элемент из массива
function tablea.sample(tbl)
    validateTable(tbl, "tbl", "sample")

    local len = #tbl

    if len == 0 then
        return nil
    end

    return tbl[math_random(1, len)]
end

--- n случайных элементов (без повторов)
function tablea.sampleN(tbl, n)
    validateTable(tbl, "tbl", "sampleN")

    local shuffled = tablea.shuffle(tbl)
    n = math_min(n or 1, #shuffled)

    local result = {}

    for i = 1, n do
        result[i] = shuffled[i]
    end

    return result
end

--
-- Сортировка
--

--- возвращает отсортированную копию. fn - компаратор (опционально)
function tablea.sort(tbl, fn)
    validateTable(tbl, "tbl", "sort")

    local result = {}

    for i = 1, #tbl do
        result[i] = tbl[i]
    end

    if fn then
        validateFunction(fn, "fn", "sort")
        table_sort(result, fn)
    else
        table_sort(result)
    end

    return result
end

--- сортировка по ключу, который возвращает fn(value)
function tablea.sortBy(tbl, fn)
    validateTable(tbl, "tbl", "sortBy")
    validateFunction(fn, "fn", "sortBy")

    local result = {}

    for i = 1, #tbl do
        result[i] = tbl[i]
    end

    table_sort(result, function(a, b)
        return fn(a) < fn(b)
    end)

    return result
end

--- переворачивает массив. возвращает новый
function tablea.reverse(tbl)
    validateTable(tbl, "tbl", "reverse")

    local result = {}
    local len = #tbl

    for i = 1, len do
        result[i] = tbl[len - i + 1]
    end

    return result
end

--
-- конкатенация
--

--- jбъединяет несколько массивов в один последовательный массив
function tablea.concat(...)
    local count = select("#", ...)
    local result = {}
    local n = 0

    for i = 1, count do
        local t = select(i, ...)

        if istable(t) then
            for j = 1, #t do
                n = n + 1
                result[n] = t[j]
            end
        end
    end

    return result
end

--- cклеивает элементы в строку через разделитель
function tablea.join(tbl, sep)
    validateTable(tbl, "tbl", "join")

    local strings = {}

    for i = 1, #tbl do
        strings[i] = tostring(tbl[i])
    end

    return table_concat(strings, sep or "")
end

--
-- зип
--

--- объединяет элементы по индексу: zip({1,2},{a,b}) -> {{1,a},{2,b}}.
function tablea.zip(...)
    local arrays = { ... }
    local count = #arrays

    if count == 0 then
        return {}
    end

    local min_len = math_huge

    for i = 1, count do
        validateTable(arrays[i], "tbl #" .. i, "zip")
        local len = #arrays[i]

        if len < min_len then
            min_len = len
        end
    end

    local result = {}

    for i = 1, min_len do
        local tuple = {}

        for j = 1, count do
            tuple[j] = arrays[j][i]
        end

        result[i] = tuple
    end

    return result
end

--
-- Создание
--

--- создаёт массив чисел от start до stop с шагом step.
function tablea.range(start, stop, step)
    if not stop then
        stop = start
        start = 1
    end

    step = step or (start <= stop and 1 or -1)

    if step == 0 then
        error("inf_lib.tablea.range: step must not be 0")
    end

    local result = {}
    local n = 0

    if step > 0 then
        for i = start, stop, step do
            n = n + 1
            result[n] = i
        end
    else
        for i = start, stop, step do
            n = n + 1
            result[n] = i
        end
    end

    return result
end

--- создаёт массив из n элементов, каждый = fn(index) или value
function tablea.fill(n, value_or_fn)
    if n < 0 then
        error("inf_lib.tablea.fill: n must be >= 0")
    end

    local result = {}
    local is_fn = isfunction(value_or_fn)

    for i = 1, n do
        result[i] = is_fn and value_or_fn(i) or value_or_fn
    end

    return result
end

--
-- проверки таблиц
--

--- пустая ли таблица
function tablea.isEmpty(tbl)
    validateTable(tbl, "tbl", "isEmpty")
    return next(tbl) == nil
end

--- является ли таблица последовательным массивом (только числовые ключи 1..n)
function tablea.isArray(tbl)
    validateTable(tbl, "tbl", "isArray")

    local count = 0

    for _ in pairs(tbl) do
        count = count + 1
    end

    return count == #tbl
end

--- глубокое сравнение двух таблиц.
function tablea.equal(a, b)
    if a == b then
        return true
    end

    if not istable(a) or not istable(b) then
        return false
    end

    for k, v in pairs(a) do
        if not tablea.equal(v, b[k]) then
            return false
        end
    end

    for k in pairs(b) do
        if a[k] == nil then
            return false
        end
    end

    return true
end

--- выбирает из таблицы только указанные ключи.
function tablea.pick(tbl, keys_tbl)
    validateTable(tbl, "tbl", "pick")
    validateTable(keys_tbl, "keys_tbl", "pick")

    local result = {}

    for i = 1, #keys_tbl do
        local k = keys_tbl[i]
        result[k] = tbl[k]
    end

    return result
end

--- исключает из таблицы указанные ключи.
function tablea.omit(tbl, keys_tbl)
    validateTable(tbl, "tbl", "omit")
    validateTable(keys_tbl, "keys_tbl", "omit")

    local skip = {}

    for i = 1, #keys_tbl do
        skip[keys_tbl[i]] = true
    end

    local result = {}

    for k, v in pairs(tbl) do
        if not skip[k] then
            result[k] = v
        end
    end

    return result
end

--- заморозка таблицы (только чтение) возвращает proxy
function tablea.freeze(tbl)
    validateTable(tbl, "tbl", "freeze")

    return setmetatable({}, {
        __index = tbl,

        __newindex = function()
            error("inf_lib.tablea.freeze: attempt to modify a frozen table")
        end,

        __metatable = false
    })
end

return inf_lib.tablea
