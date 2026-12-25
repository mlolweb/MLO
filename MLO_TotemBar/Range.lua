-- MLO - TotemBar drop position and out-of-range checks
-- Created by Sorcher @ Icecrown
--
-- 3.3.5 has no totem unit tokens. Totems drop at the player's feet.
-- The drop stays locked until that slot is empty or the same totem is recast.
-- Distance uses current-zone map yards. Walked distance covers a frozen map.
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local TB = ns.TotemBar
if not TB then return end

local tonumber, type, pairs = tonumber, type, pairs
local sqrt, sin, cos = math.sqrt, math.sin, math.cos

local drops = {}
local lastOOR = {}
local cached, cachedAt
local pendingDrop, pendingAt
local CACHE = 0.12
local sizes
local wanderX, wanderY = 0, 0
local lastMoveAt
local lastZoneFix = 0

local function CopyPos(pos)
	if not pos then return nil end
	return {
		file = pos.file,
		x = pos.x,
		y = pos.y,
		level = pos.level or 0,
		c = pos.c,
		z = pos.z,
		wx = pos.wx,
		wy = pos.wy,
		parent = pos.parent,
	}
end

local function CopyDrop(drop)
	if not drop then return nil end
	return {
		pos = CopyPos(drop.pos),
		wx = drop.wx,
		wy = drop.wy,
		key = drop.key,
	}
end

local function EnsureSizes()
	if sizes then return sizes end
	sizes = {}
	local function add(name, row)
		if type(name) == "string" and row and row.width and row.height then
			sizes[name:lower()] = row
		end
	end
	if TB.MAP_ZONE then
		for name, row in pairs(TB.MAP_ZONE) do add(name, row) end
	end
	if TB.MAP_CONT then
		for name, row in pairs(TB.MAP_CONT) do add(name, row) end
	end
	return sizes
end

local function NormalizeFile(file)
	if type(file) ~= "string" or file == "" then return nil end
	file = file:gsub("\\", "/")
	local name = file:match("([^/]+)$") or file
	name = name:gsub("%.[Bb][Ll][Pp]$", "")
	if name == "" then return nil end
	return name
end

local function Lookup(tbl, file)
	if not tbl or not file then return nil end
	if tbl[file] then return tbl[file], file end
	local key
	for key in pairs(tbl) do
		if key:lower() == file:lower() then return tbl[key], key end
	end
	return nil
end

local function MapSize(pos)
	if not pos or not pos.file then return nil end
	local row = EnsureSizes()[pos.file:lower()]
	if not row then return nil end
	return row.width, row.height, row
end

local function MapVisible()
	local frame = _G.WorldMapFrame
	if not frame then return false end
	if frame.IsVisible then return frame:IsVisible() and true or false end
	if frame.IsShown then return frame:IsShown() and true or false end
	return false
end

local function IsContinentFile(file)
	return Lookup(TB.MAP_CONT, file) ~= nil
end

local function ReadRaw()
	if not GetPlayerMapPosition then return nil end
	local x, y = GetPlayerMapPosition("player")
	x, y = tonumber(x), tonumber(y)
	if not x or not y or (x <= 0 and y <= 0) then return nil end
	local file = NormalizeFile(GetMapInfo and GetMapInfo())
	if not file then
		file = NormalizeFile(GetRealZoneText and GetRealZoneText())
	end
	local level = 0
	if GetCurrentMapDungeonLevel then
		level = tonumber(GetCurrentMapDungeonLevel()) or 0
	end
	local c = GetCurrentMapContinent and GetCurrentMapContinent()
	local z = GetCurrentMapZone and tonumber(GetCurrentMapZone()) or 0
	return { file = file, x = x, y = y, level = level, c = c, z = z or 0 }
end

local function RestoreMap(lastC, lastZ)
	if not SetMapZoom or lastC == nil then return end
	local nowC = GetCurrentMapContinent and GetCurrentMapContinent()
	local nowZ = GetCurrentMapZone and GetCurrentMapZone()
	if nowC == lastC and nowZ == lastZ then return end
	if lastZ and lastZ > 0 then
		SetMapZoom(lastC, lastZ)
	else
		SetMapZoom(lastC)
	end
end

-- Astrolabe: keep a valid reading. Only zoom when coords are missing or the
-- closed map is still on a continent, which is too coarse for 8-yard Magma.
local function Snapshot()
	local pos = ReadRaw()
	local visible = MapVisible()
	local needZone = (not pos) or (pos and ((pos.z or 0) <= 0 or IsContinentFile(pos.file)))
	if visible or not needZone or not SetMapToCurrentZone then
		return pos
	end
	local now = GetTime and GetTime() or 0
	if (now - lastZoneFix) < 0.25 and pos then
		return pos
	end
	lastZoneFix = now
	local lastC = GetCurrentMapContinent and GetCurrentMapContinent()
	local lastZ = GetCurrentMapZone and GetCurrentMapZone()
	SetMapToCurrentZone()
	local zonePos = ReadRaw()
	if not zonePos and SetMapZoom and GetCurrentMapContinent then
		local cont = GetCurrentMapContinent()
		if cont and cont > 0 then
			SetMapZoom(cont)
			zonePos = ReadRaw()
		end
	end
	if visible then
		RestoreMap(lastC, lastZ)
	end
	return zonePos or pos
end

local function WorldPos(pos)
	if not pos then return nil end
	if pos.wx ~= nil and pos.wy ~= nil then return pos.wx, pos.wy, pos.parent end
	if not pos.file then return nil end
	-- Zone index 0 is the continent map. Do not treat those coords as a zone.
	if (pos.z or 0) <= 0 then
		local cont = Lookup(TB.MAP_CONT, pos.file)
		if not cont then return nil end
		local x = pos.x * cont.width + (cont.xOffset or 0)
		local y = pos.y * cont.height + (cont.yOffset or 0)
		return x, y, cont.parent
	end
	local zone = Lookup(TB.MAP_ZONE, pos.file)
	if zone then
		local cont = TB.MAP_CONT and TB.MAP_CONT[zone.continent]
		if not cont then return nil end
		local x = pos.x * zone.width + zone.xOffset + (cont.xOffset or 0)
		local y = pos.y * zone.height + zone.yOffset + (cont.yOffset or 0)
		return x, y, cont.parent
	end
	local cont = Lookup(TB.MAP_CONT, pos.file)
	if not cont then return nil end
	local x = pos.x * cont.width + (cont.xOffset or 0)
	local y = pos.y * cont.height + (cont.yOffset or 0)
	return x, y, cont.parent
end

local function AttachWorld(pos)
	if not pos then return nil end
	local wx, wy, parent = WorldPos(pos)
	pos.wx, pos.wy, pos.parent = wx, wy, parent
	return pos
end

local function SameMap(a, b)
	if not a or not b then return false end
	if (a.level or 0) ~= (b.level or 0) then return false end
	if a.file and b.file and a.file:lower() == b.file:lower() then return true end
	if a.c and b.c and a.z and b.z and a.c == b.c and a.z == b.z and a.z > 0 then
		return true
	end
	return false
end

local function MapYards(drop, player)
	if not drop or not player then return nil end
	if (drop.level or 0) ~= (player.level or 0) and ((drop.level or 0) > 0 or (player.level or 0) > 0) then
		return nil
	end
	local x1, y1, p1 = WorldPos(drop)
	local x2, y2, p2 = WorldPos(player)
	if x1 and x2 then
		if p1 ~= p2 then return 1e9 end
		local dx, dy = x2 - x1, y2 - y1
		return sqrt(dx * dx + dy * dy)
	end
	if SameMap(drop, player) then
		local w, h = MapSize(drop)
		if not w then w, h = MapSize(player) end
		if w and h then
			local dx = (player.x - drop.x) * w
			local dy = (player.y - drop.y) * h
			return sqrt(dx * dx + dy * dy)
		end
		local dx = (player.x - drop.x) * 10000
		local dy = (player.y - drop.y) * 10000
		return sqrt(dx * dx + dy * dy)
	end
	return nil
end

local function IntegrateMove()
	local now = GetTime and GetTime() or 0
	if not lastMoveAt then
		lastMoveAt = now
		return
	end
	local dt = now - lastMoveAt
	lastMoveAt = now
	if dt <= 0 then return end
	if dt > 2 then dt = 2 end
	local speed = 0
	if GetUnitSpeed then speed = tonumber(GetUnitSpeed("player")) or 0 end
	if speed <= 0 then return end
	local facing = GetPlayerFacing and tonumber(GetPlayerFacing())
	if not facing then return end
	-- GetPlayerFacing: 0 = north, increases counter-clockwise.
	wanderX = wanderX + (-sin(facing) * speed * dt)
	wanderY = wanderY + (cos(facing) * speed * dt)
end

local function WanderYards(drop)
	if not drop or drop.wx == nil or drop.wy == nil then return nil end
	local dx, dy = wanderX - drop.wx, wanderY - drop.wy
	return sqrt(dx * dx + dy * dy)
end

-- Use the larger reading. Map noise can look like movement while still
-- reporting only a few yards, which must not hide a real walk away.
local function PickDistance(drop, player)
	local mapDist = MapYards(drop and drop.pos, player)
	local walkDist = WanderYards(drop)
	if mapDist and walkDist then
		if walkDist > mapDist then return walkDist end
		return mapDist
	end
	return mapDist or walkDist
end

function TB.RefreshPlayerPos(force)
	IntegrateMove()
	local now = GetTime and GetTime() or 0
	if not force and cached and cachedAt and (now - cachedAt) < CACHE then
		return cached
	end
	local pos = AttachWorld(Snapshot())
	if pos then
		cached = pos
		cachedAt = now
	elseif cached and cachedAt and (now - cachedAt) < 2 then
		return cached
	else
		cached = nil
		cachedAt = now
	end
	return cached
end

local function CaptureDrop()
	local pos = TB.RefreshPlayerPos(true)
	return {
		pos = CopyPos(pos),
		wx = wanderX,
		wy = wanderY,
	}
end

function TB.NotePendingDrop()
	pendingDrop = CaptureDrop()
	pendingAt = GetTime and GetTime() or 0
end

-- replace=true for a recast or a different totem in the same slot.
-- An existing drop otherwise stays at the original feet position.
function TB.NoteDrop(slot, token, replace)
	slot = tonumber(slot)
	if not slot then return end
	if drops[slot] and not replace then
		return
	end
	local now = GetTime and GetTime() or 0
	local drop
	if pendingDrop and pendingAt and (now - pendingAt) <= 3 then
		drop = pendingDrop
	else
		drop = CaptureDrop()
	end
	if drop then
		drops[slot] = CopyDrop(drop)
		drops[slot].key = token
		lastOOR[slot] = false
	end
end

function TB.ClearDrop(slot)
	slot = tonumber(slot)
	if slot then
		drops[slot] = nil
		lastOOR[slot] = nil
	end
end

function TB.ClearAllDrops()
	drops = {}
	lastOOR = {}
	cached, cachedAt = nil, nil
	pendingDrop, pendingAt = nil, nil
	wanderX, wanderY = 0, 0
	lastMoveAt = nil
	lastZoneFix = 0
end

function TB.HasDrop(slot)
	return drops[slot] ~= nil
end

function TB.DropPos(slot)
	local drop = drops[slot]
	return drop and drop.pos or nil
end

function TB.DropKey(slot)
	local drop = drops[slot]
	return drop and drop.key or nil
end

-- true = out of range, false = in range or still unknown.
function TB.IsOutOfRange(slot, yards)
	yards = tonumber(yards)
	slot = tonumber(slot)
	if not yards or yards <= 0 or not slot then return false end
	local drop = drops[slot]
	if not drop then return false end
	local player = TB.RefreshPlayerPos()
	local dist = PickDistance(drop, player)
	if not dist then
		return lastOOR[slot] and true or false
	end
	local oor = dist > yards
	lastOOR[slot] = oor
	return oor
end
