-- MLO - Interrupt Bar spell list, combat-log filter and layout math
-- Created by Sorcher @ Icecrown
--
-- Stock ids and durations follow InterruptBar. Feral Charge is two spells.
-- Arcane Torrent is one row for every rank. Names are English fallbacks;
-- the client name from GetSpellInfo wins when it is available.
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end

local IB = ns.InterruptBar or {}
ns.InterruptBar = IB

local type, tonumber, tostring, ipairs, pairs = type, tonumber, tostring, ipairs, pairs
local floor, ceil, min = math.floor, math.ceil, math.min
local band, bor = bit.band, bit.bor

IB.PAGE = "interruptbar"
IB.ICON = 30
IB.GAP = 2
IB.TEST_SECONDS = 10
IB.TEST_HOLD_SECONDS = 60
IB.MAX_ICONS = 64

local HOSTILE = 0x00000040
local CONTROL_PLAYER = 0x00000100
local TYPE_PLAYER = 0x00000400
local TYPE_PET = 0x00001000
local TYPE_GUARDIAN = 0x00002000
local PET_OR_GUARDIAN = bor(TYPE_PET, TYPE_GUARDIAN)

-- id, English name, duration. ids lists every combat-log id for that row.
local STOCK = {
	{ id = 100, name = "Charge", duration = 20 },
	{ id = 16979, name = "Feral Charge - Bear", duration = 15 },
	{ id = 49376, name = "Feral Charge - Cat", duration = 30 },
	{ id = 61490, name = "Intercept", duration = 25 },
	{ id = 6552, name = "Pummel", duration = 10 },
	{ id = 72, name = "Shield Bash", duration = 12 },
	{ id = 1766, name = "Kick", duration = 10 },
	{ id = 8983, name = "Bash", duration = 60 },
	{ id = 47528, name = "Mind Freeze", duration = 10 },
	{ id = 2139, name = "Counterspell", duration = 24 },
	{ id = 28730, name = "Arcane Torrent", duration = 120, ids = { 28730, 25046, 50613 } },
	{ id = 19647, name = "Spell Lock", duration = 24 },
	{ id = 15487, name = "Silence", duration = 45 },
	{ id = 30283, name = "Shadowfury", duration = 20 },
	{ id = 57994, name = "Wind Shear", duration = 5 },
	{ id = 8177, name = "Grounding Totem", duration = 13 },
	{ id = 23920, name = "Spell Reflection", duration = 10 },
	{ id = 8643, name = "Kidney Shot", duration = 20 },
	{ id = 10308, name = "Hammer of Justice", duration = 40 },
	{ id = 10890, name = "Psychic Scream", duration = 23 },
	{ id = 31224, name = "Cloak of Shadows", duration = 60 },
	{ id = 19503, name = "Scatter Shot", duration = 30 },
	{ id = 36554, name = "Shadowstep", duration = 20 },
	{ id = 2094, name = "Blind", duration = 120 },
	{ id = 47860, name = "Death Coil", duration = 120 },
	{ id = 18708, name = "Fel Domination", duration = 180 },
	{ id = 48020, name = "Demonic Circle: Teleport", duration = 30 },
	{ id = 47585, name = "Dispersion", duration = 75 },
	{ id = 64044, name = "Psychic Horror", duration = 120 },
	{ id = 33206, name = "Pain Suppression", duration = 144 },
	{ id = 44572, name = "Deep Freeze", duration = 30 },
	{ id = 49203, name = "Hungering Cold", duration = 60 },
	{ id = 49206, name = "Summon Gargoyle", duration = 180 },
	{ id = 47476, name = "Strangulate", duration = 120 },
	{ id = 49576, name = "Death Grip", duration = 25 },
	{ id = 34600, name = "Snake Trap", duration = 28 },
	{ id = 34490, name = "Silencing Shot", duration = 20 },
	{ id = 14311, name = "Freezing Trap", duration = 28 },
	{ id = 60192, name = "Freezing Arrow", duration = 28 },
	{ id = 53271, name = "Master's Call", duration = 60 },
	{ id = 53480, name = "Roar of Sacrifice", duration = 60 },
	{ id = 53548, name = "Pin", duration = 40 },
	{ id = 23989, name = "Readiness", duration = 180 },
	{ id = 22812, name = "Barkskin", duration = 60 },
	{ id = 50334, name = "Berserk", duration = 180 },
	{ id = 1022, name = "Hand of Protection", duration = 180 },
	{ id = 20066, name = "Repentance", duration = 60 },
	{ id = 31884, name = "Avenging Wrath", duration = 120 },
	{ id = 51514, name = "Hex", duration = 45 },
	{ id = 59159, name = "Thunderstorm", duration = 35 },
	-- 3.3.5a: one spell per class. Druid is 3 min, Shaman is 2 min (since 3.1).
	{ id = 17116, name = "Nature's Swiftness (Druid)", class = "Druid", duration = 180, rev = 2 },
	{ id = 16188, name = "Nature's Swiftness (Shaman)", class = "Shaman", duration = 120, rev = 2 },
}

local STOCK_REV = 2

local byId = {}
local byName = {}

local function IndexStock()
	local i, entry, n, alias
	for i, entry in ipairs(STOCK) do
		entry.sort = i
		entry.ids = entry.ids or { entry.id }
		byName[entry.name:lower()] = entry
		for n = 1, #entry.ids do
			alias = entry.ids[n]
			byId[alias] = entry
		end
	end
end
IndexStock()

function IB.StockCount()
	return #STOCK
end

function IB.Primary(spellId)
	spellId = tonumber(spellId)
	local entry = spellId and byId[spellId]
	return entry and entry.id or nil
end

function IB.Entry(spellId)
	spellId = tonumber(spellId)
	return spellId and byId[spellId] or nil
end

local function Clamp(v, lo, hi, default)
	v = tonumber(v)
	if not v then return default end
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end
IB.Clamp = Clamp

function IB.ClampInt(v, lo, hi, default)
	return floor(Clamp(v, lo, hi, default) + 0.5)
end

local GROWS = { right = true, left = true, top = true, bottom = true }

function IB.SpellCount(db)
	local spells = db and db.spells
	if type(spells) ~= "table" then return 0 end
	local n, id, rec = 0
	for id, rec in pairs(spells) do
		if type(id) == "number" and type(rec) == "table" then n = n + 1 end
	end
	return n
end

-- 0 perRow means the whole spell list, split across the chosen number of rows.
function IB.IconsPerRow(db, spellCount)
	local rows = IB.ClampInt(db and db.rows, 1, 5, 1)
	local per = tonumber(db and db.perRow)
	if per and per >= 1 then return IB.ClampInt(per, 1, 20, 10) end
	local n = floor(tonumber(spellCount) or 0)
	if n < 1 then return 1 end
	return ceil(n / rows)
end

function IB.NormalizeGrow(grow)
	if type(grow) == "string" and GROWS[grow] then return grow end
	return "right"
end

-- Corner that stays put when the grid changes size. Growth leaves this corner.
function IB.AnchorPoint(grow)
	grow = IB.NormalizeGrow(grow)
	if grow == "left" then return "TOPRIGHT" end
	if grow == "top" then return "BOTTOMLEFT" end
	return "TOPLEFT"
end

function IB.IsPlayerCaster(flags)
	flags = tonumber(flags)
	if not flags then return false end
	if band(flags, TYPE_PLAYER) ~= 0 then return true end
	if band(flags, PET_OR_GUARDIAN) ~= 0 and band(flags, CONTROL_PLAYER) ~= 0 then
		return true
	end
	return false
end

function IB.IsHostileCaster(flags)
	flags = tonumber(flags)
	if not flags then return false end
	if band(flags, HOSTILE) == 0 then return false end
	return IB.IsPlayerCaster(flags)
end

-- Slot offset from the bar's top-left. +x right, -y down. index and count are 1-based.
function IB.Slot(index, count, perRow, grow, icon, gap)
	icon = icon or IB.ICON
	gap = gap or IB.GAP
	perRow = floor(tonumber(perRow) or 1)
	if perRow < 1 then perRow = 1 end
	count = floor(tonumber(count) or 1)
	if count < 1 then count = 1 end
	index = floor(tonumber(index) or 1)
	if index < 1 then index = 1 end
	local step = icon + gap
	local i = index - 1
	local col = i % perRow
	local row = floor(i / perRow)
	local along = min(count, perRow)
	if along < 1 then along = 1 end
	grow = IB.NormalizeGrow(grow)
	if grow == "left" then
		return (along - 1 - col) * step, -row * step
	elseif grow == "top" then
		return row * step, -(along - 1 - col) * step
	elseif grow == "bottom" then
		return row * step, -col * step
	end
	return col * step, -row * step
end

function IB.GridSize(count, perRow, grow, icon, gap)
	icon = icon or IB.ICON
	gap = gap or IB.GAP
	perRow = floor(tonumber(perRow) or 1)
	if perRow < 1 then perRow = 1 end
	count = floor(tonumber(count) or 1)
	if count < 1 then count = 1 end
	local along = min(count, perRow)
	local lines = ceil(count / perRow)
	local alongPx = along * icon + (along - 1) * gap
	local wrapPx = lines * icon + (lines - 1) * gap
	grow = IB.NormalizeGrow(grow)
	if grow == "top" or grow == "bottom" then
		return wrapPx, alongPx
	end
	return alongPx, wrapPx
end

local function Trim(s)
	return (tostring(s or ""):match("^%s*(.-)%s*$"))
end

function IB.DisplayName(spellId)
	local entry = byId[tonumber(spellId) or 0]
	local primary = entry and entry.id or tonumber(spellId)
	local name
	if _G.GetSpellInfo and primary then
		local client = _G.GetSpellInfo(primary)
		if type(client) == "string" and client ~= "" then name = client end
	end
	if not name and entry then name = entry.name end
	if not name then return "Spell " .. tostring(spellId) end
	if entry and entry.class and not name:lower():find(entry.class:lower(), 1, true) then
		return name .. " (" .. entry.class .. ")"
	end
	return name
end

function IB.IconTexture(spellId)
	local entry = byId[tonumber(spellId) or 0]
	local primary = entry and entry.id or tonumber(spellId)
	if _G.GetSpellInfo and primary then
		local _, _, icon = _G.GetSpellInfo(primary)
		if icon and icon ~= "" then return icon end
	end
	return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function SpellTable(db)
	if type(db) ~= "table" then return nil end
	if type(db.spells) ~= "table" then db.spells = {} end
	return db.spells
end

local function NewRec(entry, duration, custom, sort)
	return {
		enabled = true,
		duration = duration,
		custom = custom and true or nil,
		sort = sort,
	}
end

local function NextCustomSort(spells)
	local maxSort = 1000
	local _, rec
	for _, rec in pairs(spells) do
		local s = type(rec) == "table" and tonumber(rec.sort) or 0
		if s and s >= maxSort then maxSort = s + 1 end
	end
	return maxSort
end

local function NormalizeKeys(spells)
	local pending, n, k, v = {}, 0
	for k, v in pairs(spells) do
		if type(k) == "string" then
			local id = tonumber(k)
			if id then
				n = n + 1
				pending[n] = { id, k, v }
			end
		end
	end
	for k = 1, n do
		local id, old, rec = pending[k][1], pending[k][2], pending[k][3]
		if spells[id] == nil then spells[id] = rec end
		spells[old] = nil
	end
end

local function FoldAliases(spells)
	local alias, entry
	for alias, entry in pairs(byId) do
		if alias ~= entry.id and spells[alias] then
			if spells[entry.id] == nil then spells[entry.id] = spells[alias] end
			spells[alias] = nil
		end
	end
end

local function TouchRec(id, rec)
	if type(rec) ~= "table" then return end
	local entry = byId[id]
	rec.enabled = rec.enabled ~= false
	local fallback = entry and entry.duration or 1
	local dur = Clamp(rec.duration, 1, 600, fallback)
	rec.duration = floor(dur + 0.5)
	if entry and entry.id == id then
		rec.custom = nil
		if rec.sort == nil then rec.sort = entry.sort end
	else
		rec.custom = true
		if rec.sort == nil then rec.sort = 100000 + id end
	end
end

function IB.Sanitize(db)
	if type(db) ~= "table" then return end
	db.lock = db.lock and true or false
	db.scale = Clamp(db.scale, 0.5, 2.5, 1)
	db.opacity = Clamp(db.opacity, 0.2, 1, 1)
	db.rows = IB.ClampInt(db.rows, 1, 5, 1)
	local per = tonumber(db.perRow)
	if per == 0 then
		db.perRow = 0
	else
		db.perRow = IB.ClampInt(per, 1, 20, 10)
	end
	db.grow = IB.NormalizeGrow(db.grow)
	if type(db.pos) ~= "table" then
		db.pos = { point = "CENTER", rel = "CENTER", x = 0, y = 0 }
	end
	local anchors = { CENTER = true, TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }
	if not anchors[db.pos.point] then db.pos.point = "CENTER" end
	db.pos.rel = "CENTER"
	db.pos.x = tonumber(db.pos.x) or 0
	db.pos.y = tonumber(db.pos.y) or 0
	local spells = SpellTable(db)
	NormalizeKeys(spells)
	FoldAliases(spells)
	local id, rec
	for id, rec in pairs(spells) do
		if type(id) == "number" and type(rec) == "table" then
			TouchRec(id, rec)
		else
			spells[id] = nil
		end
	end
end

local function SeedStock(spells)
	local i, entry
	for i, entry in ipairs(STOCK) do
		if spells[entry.id] == nil then
			spells[entry.id] = NewRec(entry, entry.duration, false, entry.sort)
		end
	end
end

function IB.Ensure(db)
	if type(db) ~= "table" then return end
	local spells = SpellTable(db)
	NormalizeKeys(spells)
	FoldAliases(spells)
	if not db.seeded then
		SeedStock(spells)
		db.seeded = true
		db.stockRev = STOCK_REV
	else
		local rev = tonumber(db.stockRev) or 1
		if rev < STOCK_REV then
			local i, entry
			for i, entry in ipairs(STOCK) do
				if (entry.rev or 1) > rev and spells[entry.id] == nil then
					spells[entry.id] = NewRec(entry, entry.duration, false, entry.sort)
				end
			end
			db.stockRev = STOCK_REV
		end
	end
	IB.Sanitize(db)
end

function IB.RestoreDefaults(db)
	IB.Ensure(db)
	local spells = SpellTable(db)
	local added, i, entry = 0
	for i, entry in ipairs(STOCK) do
		if spells[entry.id] == nil then
			spells[entry.id] = NewRec(entry, entry.duration, false, entry.sort)
			added = added + 1
		end
	end
	return added
end

local function Collect(db)
	local spells = SpellTable(db)
	local list, n, id, rec = {}, 0
	for id, rec in pairs(spells) do
		if type(id) == "number" and type(rec) == "table" then
			n = n + 1
			list[n] = {
				id = id,
				enabled = rec.enabled ~= false,
				duration = tonumber(rec.duration) or 0,
				custom = rec.custom and true or false,
				sort = tonumber(rec.sort) or 0,
			}
		end
	end
	return list
end

local function SortByName(a, b)
	local an = IB.DisplayName(a.id):lower()
	local bn = IB.DisplayName(b.id):lower()
	if an == bn then return a.id < b.id end
	return an < bn
end

local function SortByStock(a, b)
	if a.sort == b.sort then return a.id < b.id end
	return a.sort < b.sort
end

function IB.Ordered(db)
	local list = Collect(db)
	table.sort(list, SortByName)
	return list
end

-- Bar and test preview keep the stock priority order.
function IB.BySort(db)
	local list = Collect(db)
	table.sort(list, SortByStock)
	return list
end

-- "10 sec cooldown" / "2 min cooldown", including the client's recast line.
function IB.ParseCooldownText(text)
	if type(text) ~= "string" then return nil end
	local lower = text:lower()
	local n = lower:match("([%d%.]+)%s*sec%.?%s+cooldown")
	if n then
		n = tonumber(n)
		if n and n > 0 then return floor(n + 0.5) end
	end
	n = lower:match("([%d%.]+)%s*min%.?%s+cooldown")
	if n then
		n = tonumber(n)
		if n and n > 0 then return floor(n * 60 + 0.5) end
	end
	return nil
end

function IB.CooldownFromLines(lines)
	if type(lines) ~= "table" then return nil end
	local i, best
	for i = 1, #lines do
		local cd = IB.ParseCooldownText(lines[i])
		if cd and (not best or cd > best) then best = cd end
	end
	return best
end

-- Spell tooltip lines. Tests replace this function.
function IB.SpellTipLines(spellId)
	spellId = tonumber(spellId)
	if not spellId or not _G.CreateFrame then return nil end
	local tip = _G.MLOIBSpellTip
	if not tip then
		tip = _G.CreateFrame("GameTooltip", "MLOIBSpellTip", _G.UIParent, "GameTooltipTemplate")
		if not tip then return nil end
		tip:SetOwner(_G.UIParent, "ANCHOR_NONE")
	end
	tip:ClearLines()
	tip:SetHyperlink("spell:" .. spellId)
	local lines, n, i = {}, tip:NumLines() or 0
	for i = 1, n do
		local left = _G["MLOIBSpellTipTextLeft" .. i]
		local text = left and left.GetText and left:GetText()
		if type(text) == "string" and text ~= "" then
			lines[#lines + 1] = text
		end
	end
	return lines
end

-- Stock spells use the built-in id-to-seconds table, the same kind of source
-- ICD Tracker uses. Anything else uses the cooldown line on the spell tooltip.
function IB.LookupDuration(spellId)
	local entry = IB.Entry(spellId)
	local stock = entry and tonumber(entry.duration)
	if stock and stock >= 1 and stock <= 600 then return stock end
	local cd = IB.CooldownFromLines(IB.SpellTipLines(spellId))
	if not cd then return nil, "Couldn't read that spell's cooldown." end
	if cd < 1 or cd > 600 then return nil, "Cooldown must be from 1 to 600 seconds." end
	return cd
end

-- 3.3.5 SPELL_CAST_SUCCESS fires for instant casts only. A spell with a cast
-- time, such as Hex, logs SPELL_CAST_START and then AURA_APPLIED or MISSED.
local CAST_DONE = {
	SPELL_CAST_SUCCESS = true,
	SPELL_AURA_APPLIED = true,
	SPELL_MISSED = true,
}

function IB.AcceptCast(subevent, srcFlags, spellId, db, allowFriendly)
	if not CAST_DONE[subevent] then return nil end
	if allowFriendly then
		if not IB.IsPlayerCaster(srcFlags) then return nil end
	elseif not IB.IsHostileCaster(srcFlags) then
		return nil
	end
	local id = IB.Primary(spellId)
	if not id or type(db) ~= "table" or type(db.spells) ~= "table" then return nil end
	local rec = db.spells[id]
	if type(rec) ~= "table" or rec.enabled == false then return nil end
	local dur = tonumber(rec.duration)
	if not dur or dur <= 0 then return nil end
	return id, dur
end

-- Returns primary id, isCustom on success, or nil, message.
function IB.Resolve(db, text)
	text = Trim(text)
	if text == "" then return nil, "Enter a spell name or id." end
	local asNumber = tonumber(text)
	if asNumber then
		asNumber = floor(asNumber)
		if asNumber < 1 or asNumber > 999999 then
			return nil, "Enter a spell id from 1 to 999999."
		end
		local entry = byId[asNumber]
		if entry then return entry.id, false end
		return asNumber, true
	end
	local key = text:lower()
	local entry = byName[key]
	if entry then return entry.id, false end
	if _G.GetSpellInfo then
		local found
		for i, entry in ipairs(STOCK) do
			local name = _G.GetSpellInfo(entry.id)
			if type(name) == "string" and name:lower() == key then
				if found then
					return nil, "Two spells share that name. Add Nature's Swiftness (Druid) or (Shaman)."
				end
				found = entry
			end
		end
		if found then return found.id, false end
		local spells = db and db.spells
		if type(spells) == "table" then
			local id
			for id in pairs(spells) do
				if type(id) == "number" then
					local name = _G.GetSpellInfo(id)
					if type(name) == "string" and name:lower() == key then
						return IB.Primary(id) or id, byId[id] == nil
					end
				end
			end
		end
	end
	return nil, "Unknown spell name. Enter a spell id."
end

function IB.Add(db, text, seconds)
	IB.Ensure(db)
	local id, customOrErr = IB.Resolve(db, text)
	if not id then return nil, customOrErr end
	local dur
	if seconds ~= nil and tostring(seconds) ~= "" then
		dur = tonumber(seconds)
		if not dur then return nil, "Enter a cooldown in seconds (1-600)." end
		dur = floor(dur + 0.5)
		if dur < 1 or dur > 600 then return nil, "Cooldown must be from 1 to 600 seconds." end
	end
	local spells = db.spells
	local rec = spells[id]
	if type(rec) == "table" then
		rec.enabled = true
		if dur then rec.duration = dur end
		return true
	end
	if not dur then
		local looked, err = IB.LookupDuration(id)
		if not looked then return nil, err end
		dur = looked
	end
	local entry = byId[id]
	local custom = customOrErr and true or false
	if entry then custom = false end
	spells[id] = NewRec(entry, dur, custom, entry and entry.sort or NextCustomSort(spells))
	return true
end

function IB.Remove(db, spellId)
	local spells = SpellTable(db)
	spellId = IB.Primary(spellId) or tonumber(spellId)
	if not spellId or spells[spellId] == nil then return false end
	spells[spellId] = nil
	return true
end

function IB.SetEnabled(db, spellId, on)
	local spells = SpellTable(db)
	spellId = IB.Primary(spellId) or tonumber(spellId)
	local rec = spellId and spells[spellId]
	if type(rec) ~= "table" then return false end
	rec.enabled = on and true or false
	return true
end

function IB.SetDuration(db, spellId, seconds)
	local spells = SpellTable(db)
	spellId = IB.Primary(spellId) or tonumber(spellId)
	local rec = spellId and spells[spellId]
	if type(rec) ~= "table" then return nil, "That spell is not in the list." end
	local dur = tonumber(seconds)
	if not dur then return nil, "Enter a cooldown in seconds (1-600)." end
	dur = floor(dur + 0.5)
	if dur < 1 or dur > 600 then return nil, "Cooldown must be from 1 to 600 seconds." end
	rec.duration = dur
	return true
end
