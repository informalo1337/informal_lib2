inf_lib.steamid = inf_lib.steamid or {}

local S = inf_lib.steamid
local PAT32 = "^STEAM_%d:%d:%d+$"
local SID64_MIN = "76561197960265728"
local SID64_MAX = "76561202255233023"

function S.norm(id)
	return tostring(id or ""):upper()
end

function S.clean(s)
	return tostring(s or ""):gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")
end

--
-- форматы SteamID
--

--- проверяет формат STEAM_X:Y:Z, где X и Y могут быть только 0 или 1
function S.valid32(s)
	if type(s) ~= "string" then return false end
	return s:match("^STEAM_[01]:[01]:%d+$") ~= nil
end

--- проверяет длину и диапазон SteamID64 без перевода строки в число
function S.valid64(s)
	if type(s) ~= "string" or #s ~= 17 or not s:match("^%d+$") then return false end
	return s >= SID64_MIN and s <= SID64_MAX
end

--- приводит SteamID к стандартному виду через SteamID64. при ошибке конвертации оставляет id в верхнем регистре
function S.canon(id)
	id = S.norm(id)
	if not id:match(PAT32) then return end

	local ok64, sid64 = pcall(util.SteamIDTo64, id)
	if not ok64 or not sid64 then return id end

	local ok32, sid32 = pcall(util.SteamIDFrom64, sid64)
	if ok32 and sid32 and sid32:match(PAT32) then return S.norm(sid32) end
	return id
end

--- меняет местами первые две цифры для старых записей. STEAM_0:1:123 <-> STEAM_1:0:123
function S.legacyAlt(id)
	id = S.norm(id)
	local u, y, z = id:match("^STEAM_(%d):(%d):(%d+)$")
	if not u then return end
	u, y, z = tonumber(u), tonumber(y), tonumber(z)
	if u == 0 and y == 1 then return ("STEAM_1:0:%d"):format(z) end
	if u == 1 and y == 0 then return ("STEAM_0:1:%d"):format(z) end
end

--- принимает SteamID или SteamID64, возвращает SteamID в формате STEAM_X:Y:Z
function S.to32(id)
	id = tostring(id or "")
	if id:match(PAT32) then return S.canon(id) end
	if S.valid64(id) or (#id >= 17 and id:match("^%d+$")) then
		local ok, sid32 = pcall(util.SteamIDFrom64, id)
		if ok and sid32 then return S.canon(sid32) end
	end
end

--- принимает оба формата, возвращает SteamID64 строкой или nil
function S.to64(id)
	local sid32 = S.to32(id)
	if not sid32 or not S.valid32(sid32) then
		if S.valid64(tostring(id or "")) then return tostring(id) end
		return
	end
	local ok, sid64 = pcall(util.SteamIDTo64, sid32)
	if ok and S.valid64(sid64) then return sid64 end
end

S.key = S.to64
S.fromAny = S.to32

--- собирает ключи для поиска по id и его legacyAlt без повторов. по возможности приводит их к SteamID64
function S.keys(id)
	local seen, out = {}, {}
	local function add(v)
		local k = S.to64(v) or S.norm(v)
		if k ~= "" and not seen[k] then
			seen[k] = true
			out[#out + 1] = k
		end
	end
	add(id)
	local alt = S.legacyAlt(id)
	if alt then add(alt) end
	local sid32 = S.to32(id)
	if sid32 then add(sid32) end
	return out
end

--
-- аргументы команд
--

--- обрезает пробелы по краям аргументов, выкидывает пустые строки и отдельные ":"
function S.normalizeArgs(args)
	local a = {}
	for i = 1, #(args or {}) do
		local v = S.clean(args[i])
		if v ~= "" and v ~= ":" then a[#a + 1] = v end
	end
	return a
end

--- склеивает части SteamID через ":", остальные аргументы через пробел
function S.joinIdArgs(parts)
	if #parts == 0 then return "" end
	if #parts == 1 then return parts[1] end
	if parts[1]:match("^STEAM_%d+$") then return table.concat(parts, ":") end
	return table.concat(parts, " ")
end

--
-- поиск игрока
--

--- возвращает SteamID по id или по первому совпадению с частью ника без учёта регистра
function S.resolve(id)
	local s = S.clean(id)
	if s == "" then return end
	if s:match(PAT32) then return S.norm(s) end
	if s:match("^%d+$") and #s >= 17 then
		local ok, sid32 = pcall(util.SteamIDFrom64, s)
		if ok and sid32 and sid32:match(PAT32) then return S.norm(sid32) end
	end
	local lower = s:lower()
	for _, ply in ipairs(player.GetHumans()) do
		if S.norm(ply:SteamID()) == S.norm(s) then return S.norm(ply:SteamID()) end
		if string.find(string.lower(ply:Nick()), lower, 1, true) then return S.norm(ply:SteamID()) end
	end
end

--- ищет игрока на сервере по SteamID или SteamID64
function S.findPlayer(sid)
	local want64 = S.to64(sid)
	local keys = {}
	for _, k in ipairs(S.keys(sid)) do keys[k] = true end
	local sidU = S.norm(sid)
	keys[sidU] = true

	local ply = player.GetBySteamID(sidU)
	if IsValid(ply) then return ply end

	for _, p in ipairs(player.GetHumans()) do
		if keys[S.norm(p:SteamID())] then return p end
		if want64 and p:SteamID64() == want64 then return p end
	end
end

--- возвращает SteamID64 по id из UCL. если не получилось, пробует найти игрока через resolve
function S.fromUcl(id)
	if not id then return end
	local k = S.key(id)
	if k then return k end
	return S.key(S.resolve(id))
end

--- для имени таймера берёт SteamID64 или CRC от исходного id, если перевести его не удалось
function S.timerKey(id)
	local sid64 = S.to64(id)
	if sid64 and sid64 ~= "0" then return sid64 end
	return util.CRC(tostring(id))
end

function S.isSid64(s)
	return type(s) == "string" and S.valid64(s)
end

return inf_lib.steamid
