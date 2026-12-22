inf_lib.netguard = inf_lib.netguard or {}

local G = inf_lib.netguard
local netMod = inf_lib.net

function G.validPlayer(ply)
	return IsValid(ply) and ply:IsPlayer()
end

function G.alive(ply)
	return G.validPlayer(ply) and ply:Alive()
end

function G.admin(ply)
	return G.validPlayer(ply) and (ply:IsAdmin() or ply:IsSuperAdmin())
end

--- пропускает только непустые имена из букв, цифр, "_" и "-" длиной до maxLen байт (по умолчанию 64)
function G.safeName(name, maxLen)
	if not isstring(name) or name == "" then return end
	if name:find("%.%.", 1, true) then return end
	if not name:match("^[%w_%-]+$") then return end
	maxLen = tonumber(maxLen) or 64
	if #name > maxLen then return end
	return name
end

--- оставляет первые maxLen байт строки (по умолчанию 64), для остальных типов возвращает ""
function G.clampStr(str, maxLen)
	if not isstring(str) then return "" end
	maxLen = math.max(1, tonumber(maxLen) or 64)
	return str:sub(1, maxLen)
end

local deadlines = G._deadlines or setmetatable({}, { __mode = "k" })
G._deadlines = deadlines

--- берёт первый доступный ключ игрока в порядке SteamID64, SteamID, EntIndex
function G.rateKey(ply)
	if not G.validPlayer(ply) then return "?" end
	return ply:SteamID64() or ply:SteamID() or tostring(ply:EntIndex())
end

--- запоминает в store время следующего разрешённого вызова для игрока. до этого возвращает false (interval по умолчанию 0.5 сек)
function G.rateLimit(store, ply, interval)
	interval = tonumber(interval) or 0.5
	if interval <= 0 then return true end

	local key = G.rateKey(ply)
	local now = CurTime()
	local lastDeadline = store[key]
	if lastDeadline and now < lastDeadline then return false end

	local expiresAt = now + interval
	if not deadlines[store] then deadlines[store] = {} end
	deadlines[store][key] = expiresAt
	store[key] = expiresAt
	return true
end

local function pruneStore(store, entries, now)
	for key, expiresAt in pairs(entries) do
		local expired = now >= expiresAt
		local replaced = rawget(store, key) ~= expiresAt

		if expired and not replaced then store[key] = nil end
		if expired or replaced then entries[key] = nil end
	end
end

local function gcRateLimits()
	local now = CurTime()
	for store, entries in pairs(deadlines) do
		pruneStore(store, entries, now)
		if not next(entries) then deadlines[store] = nil end
	end
end

timer.Create("inf_lib.netguard.pruneLimits", 60, 0, gcRateLimits)

--- оборачивает fn(ply, args, argCount) для net.use. из результатов fn передаёт дальше только явный false
function G.middleware(fn)
	if not isfunction(fn) then
		error("inf_lib.netguard.middleware: fn must be a function")
	end

	return function(ply, args, argCount)
		local ok = fn(ply, args, argCount)
		if ok == false then return false end
	end
end

function G.useRequirePlayer(msgName)
	netMod.use(msgName, "inf_lib.requirePlayer", G.middleware(function(ply)
		if not G.validPlayer(ply) then return false end
	end))
end

function G.useRequireAlive(msgName)
	netMod.use(msgName, "inf_lib.requireAlive", G.middleware(function(ply)
		if not G.alive(ply) then return false end
	end))
end

function G.useRequireAdmin(msgName)
	netMod.use(msgName, "inf_lib.requireAdmin", G.middleware(function(ply)
		if not G.admin(ply) then return false end
	end))
end

return inf_lib.netguard
