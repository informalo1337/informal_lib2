inf_lib.oop = inf_lib.oop or {}

local oop = inf_lib.oop

local setmetatable_fn = setmetatable
local rawget_fn = rawget
local tostring_fn = tostring

local meta_names = {
    "__len",
    "__unm",
    "__add",
    "__sub",
    "__mul",
    "__div",
    "__mod",
    "__pow",
    "__concat",
    "__eq",
    "__lt",
    "__le"
}

local class_api = {}

local function isClass(value)
    return istable(value) and rawget_fn(value, "__is_inf_lib_class") == true
end

local function validateName(name, source)
    if name ~= nil and not isstring(name) then
        error("inf_lib.oop." .. source .. ": name must be a string or nil")
    end
end

local function validateClass(value, arg_name, source)
    if not isClass(value) then
        error("inf_lib.oop." .. source .. ": " .. arg_name .. " must be a class")
    end
end

local function validateMixin(value, source)
    if not istable(value) then
        error("inf_lib.oop." .. source .. ": mixin must be a table")
    end
end

local function validateSelfClass(self, source)
    if not isClass(self) then
        error("inf_lib.oop." .. source .. ": must be called on a class")
    end
end

local function applyInstanceMetamethods(class)
    local mt = class.__instance_mt

    for i = 1, #meta_names do
        local meta_name = meta_names[i]
        local fn = class[meta_name]

        if isfunction(fn) then
            mt[meta_name] = function(...)
                local current = class[meta_name]

                if not isfunction(current) then
                    error("inf_lib.oop: metamethod " .. meta_name .. " is not a function on class " .. tostring_fn(class.__name))
                end

                return current(...)
            end
        else
            mt[meta_name] = nil
        end
    end
end

function oop.isClass(value)
    return isClass(value)
end

--
-- проверки
--

--- возвращает класс объекта. если передали сам класс, вернёт его же
function oop.classof(value)
    if not istable(value) then
        return nil
    end

    local class = rawget_fn(value, "__class")
    if isClass(class) then
        return class
    end

    if isClass(value) then
        return value
    end

    return nil
end

--- проверяет, что объект создан от class или одного из его наследников
function oop.instanceof(value, class)
    validateClass(class, "class", "instanceof")

    if isClass(value) then
        return false
    end

    local current = oop.classof(value)

    while current do
        if current == class then
            return true
        end

        current = current.__base
    end

    return false
end

--- ищет base по цепочке наследования начиная с самого class
function oop.subclassof(class, base)
    validateClass(class, "class", "subclassof")
    validateClass(base, "base", "subclassof")

    local current = class

    while current do
        if current == base then
            return true
        end

        current = current.__base
    end

    return false
end

--
-- экземпляры и наследование
--

--- создаёт объект и вызывает у него init(...), если он есть
function class_api:new(...)
    validateSelfClass(self, "new")

    local obj = {
        __class = self
    }

    setmetatable_fn(obj, self.__instance_mt)

    local init = self.init
    if isfunction(init) then
        init(obj, ...)
    end

    return obj
end

--- то же но без вызова init
function class_api:alloc()
    validateSelfClass(self, "alloc")

    local obj = {
        __class = self
    }

    return setmetatable_fn(obj, self.__instance_mt)
end

--- создаёт дочерний класс с текущим классом в качестве базового
function class_api:extend(name)
    validateSelfClass(self, "extend")
    return oop.class(name, self)
end

--- копирует поля mixin в класс с заменой, затем вызывает mixin.included(class), если он есть
function class_api:include(mixin)
    validateSelfClass(self, "include")
    validateMixin(mixin, "include")

    for k, v in pairs(mixin) do
        if k ~= "included" then
            self[k] = v
        end
    end

    self:refreshMeta()

    if isfunction(mixin.included) then
        mixin.included(self)
    end

    return self
end

--- обновляет метаметоды в общей метатаблице экземпляров (в том числе уже созданных)
function class_api:refreshMeta()
    validateSelfClass(self, "refreshMeta")
    applyInstanceMetamethods(self)
    return self
end

function class_api:isSubclassOf(other)
    validateSelfClass(self, "isSubclassOf")
    validateClass(other, "other", "isSubclassOf")

    return oop.subclassof(self, other)
end

--- для класса проверяет subclassof, для объекта instanceof
function class_api:is(other)
    validateClass(other, "other", "is")

    if isClass(self) then
        return oop.subclassof(self, other)
    end

    return oop.instanceof(self, other)
end

function class_api:getClass()
    if isClass(self) then
        return self
    end

    return oop.classof(self)
end

function class_api:getBase()
    if isClass(self) then
        return self.__base
    end

    local class = oop.classof(self)
    return class and class.__base or nil
end

--- вызывает метод базового класса. Child:super("init", self, ...)
function class_api:super(method_name, instance, ...)
    validateSelfClass(self, "super")

    if not isstring(method_name) or method_name == "" then
        error("inf_lib.oop.super: method_name must be a non-empty string")
    end

    local base = self.__base
    if not base then
        error("inf_lib.oop.super: class " .. tostring_fn(self.__name) .. " has no base class")
    end

    local method = base[method_name]
    if not isfunction(method) then
        error("inf_lib.oop.super: base class has no method " .. tostring_fn(method_name))
    end

    return method(instance, ...)
end

--- создаёт класс с опциональным наследованием от base. Class(...) то же что Class:new(...)
function oop.class(name, base)
    validateName(name, "class")

    if base ~= nil then
        validateClass(base, "base", "class")
    end

    local class = {
        __name = name or "anonymous",
        __base = base,
        __is_inf_lib_class = true
    }

    for k, v in pairs(class_api) do
        class[k] = v
    end

    class.__instance_mt = {
        __index = class,

        __tostring = function(self)
            local fn = class.__tostring

            if isfunction(fn) then
                return fn(self)
            end

            return "instance<" .. tostring_fn(class.__name or "?") .. ">"
        end
    }

    setmetatable_fn(class, {
        __index = base,

        __call = function(self, ...)
            return self:new(...)
        end,

        __tostring = function(self)
            return "class<" .. tostring_fn(self.__name or "?") .. ">"
        end
    })

    applyInstanceMetamethods(class)

    return class
end

inf_lib.class = oop.class

return inf_lib.oop
