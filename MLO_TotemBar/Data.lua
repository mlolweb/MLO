-- MLO - TotemBar pulse data and tick math
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end

local TB = ns.TotemBar or {}
ns.TotemBar = TB

local type, tonumber, pairs = type, tonumber, pairs
local max = math.max
local band = bit.band

TB.MAX_TOTEMS = 4
TB.SEARING_IDLE = 3.5
TB.SEARING_FALLBACK = 2.5
TB.AFFILIATION_MINE = 0x00000001
TB.DEFAULT_THICKNESS = 8
TB.GRAY = { 0.62, 0.62, 0.62 }

-- Slot colours: Fire, Earth, Water, Air.
TB.SLOT_COLOR = {
	[1] = { 1.00, 0.38, 0.16 },
	[2] = { 0.55, 0.78, 0.28 },
	[3] = { 0.28, 0.58, 1.00 },
	[4] = { 0.78, 0.88, 1.00 },
}

-- Tick-timer totems shown in the settings list. All enabled by default.
TB.TRACKED = {
	{ key = "trackTremor", spell = 8143, fallback = "Tremor Totem" },
	{ key = "trackHealingStream", spell = 5394, fallback = "Healing Stream Totem" },
	{ key = "trackManaSpring", spell = 5675, fallback = "Mana Spring Totem" },
	{ key = "trackCleansing", spell = 8170, fallback = "Cleansing Totem" },
	{ key = "trackManaTide", spell = 16190, fallback = "Mana Tide Totem" },
	{ key = "trackMagma", spell = 8190, fallback = "Magma Totem" },
	{ key = "trackSearing", spell = 3599, fallback = "Searing Totem" },
}

-- Summon spell ids used to learn localized totem names.
local SUMMONS = {
	{ id = 3599, interval = 0, kind = "searing", key = "trackSearing", range = 20 },
	{ id = 6363, interval = 0, kind = "searing", key = "trackSearing", range = 20 },
	{ id = 6364, interval = 0, kind = "searing", key = "trackSearing", range = 20 },
	{ id = 6365, interval = 0, kind = "searing", key = "trackSearing", range = 20 },
	{ id = 10437, interval = 0, kind = "searing", key = "trackSearing", range = 20 },
	{ id = 10438, interval = 0, kind = "searing", key = "trackSearing", range = 20 },
	{ id = 25533, interval = 0, kind = "searing", key = "trackSearing", range = 20 },
	{ id = 58699, interval = 0, kind = "searing", key = "trackSearing", range = 20 },
	{ id = 58703, interval = 0, kind = "searing", key = "trackSearing", range = 20 },
	{ id = 58704, interval = 0, kind = "searing", key = "trackSearing", range = 20 },
	{ id = 8190, interval = 2.0, kind = "pulse", key = "trackMagma", range = 8 },
	{ id = 10585, interval = 2.0, kind = "pulse", key = "trackMagma", range = 8 },
	{ id = 10586, interval = 2.0, kind = "pulse", key = "trackMagma", range = 8 },
	{ id = 10587, interval = 2.0, kind = "pulse", key = "trackMagma", range = 8 },
	{ id = 25552, interval = 2.0, kind = "pulse", key = "trackMagma", range = 8 },
	{ id = 58731, interval = 2.0, kind = "pulse", key = "trackMagma", range = 8 },
	{ id = 58734, interval = 2.0, kind = "pulse", key = "trackMagma", range = 8 },
	{ id = 5394, interval = 2.0, kind = "pulse", key = "trackHealingStream", range = 30 },
	{ id = 6375, interval = 2.0, kind = "pulse", key = "trackHealingStream", range = 30 },
	{ id = 6377, interval = 2.0, kind = "pulse", key = "trackHealingStream", range = 30 },
	{ id = 10462, interval = 2.0, kind = "pulse", key = "trackHealingStream", range = 30 },
	{ id = 10463, interval = 2.0, kind = "pulse", key = "trackHealingStream", range = 30 },
	{ id = 25567, interval = 2.0, kind = "pulse", key = "trackHealingStream", range = 30 },
	{ id = 58755, interval = 2.0, kind = "pulse", key = "trackHealingStream", range = 30 },
	{ id = 58756, interval = 2.0, kind = "pulse", key = "trackHealingStream", range = 30 },
	{ id = 58757, interval = 2.0, kind = "pulse", key = "trackHealingStream", range = 30 },
	{ id = 5675, interval = 5.0, kind = "pulse", key = "trackManaSpring", range = 30 },
	{ id = 10495, interval = 5.0, kind = "pulse", key = "trackManaSpring", range = 30 },
	{ id = 10496, interval = 5.0, kind = "pulse", key = "trackManaSpring", range = 30 },
	{ id = 10497, interval = 5.0, kind = "pulse", key = "trackManaSpring", range = 30 },
	{ id = 25570, interval = 5.0, kind = "pulse", key = "trackManaSpring", range = 30 },
	{ id = 58771, interval = 5.0, kind = "pulse", key = "trackManaSpring", range = 30 },
	{ id = 58773, interval = 5.0, kind = "pulse", key = "trackManaSpring", range = 30 },
	{ id = 58774, interval = 5.0, kind = "pulse", key = "trackManaSpring", range = 30 },
	{ id = 8143, interval = 3.0, kind = "pulse", key = "trackTremor", range = 30 },
	{ id = 8170, interval = 3.0, kind = "pulse", key = "trackCleansing", range = 30 },
	{ id = 16190, interval = 3.0, kind = "pulse", key = "trackManaTide", range = 30 },
}

-- English fallbacks when GetSpellInfo is missing (offline tests).
local FALLBACK = {
	["Searing Totem"] = { interval = 0, kind = "searing", key = "trackSearing", range = 20 },
	["Magma Totem"] = { interval = 2.0, kind = "pulse", key = "trackMagma", range = 8 },
	["Healing Stream Totem"] = { interval = 2.0, kind = "pulse", key = "trackHealingStream", range = 30 },
	["Mana Spring Totem"] = { interval = 5.0, kind = "pulse", key = "trackManaSpring", range = 30 },
	["Tremor Totem"] = { interval = 3.0, kind = "pulse", key = "trackTremor", range = 30 },
	["Cleansing Totem"] = { interval = 3.0, kind = "pulse", key = "trackCleansing", range = 30 },
	["Mana Tide Totem"] = { interval = 3.0, kind = "pulse", key = "trackManaTide", range = 30 },
}

local byName = {}
local built = false

function TB.IsShaman()
	local _, class = UnitClass("player")
	return class == "SHAMAN"
end

function TB.IsMine(flags)
	flags = tonumber(flags)
	if not flags then return false end
	return band(flags, TB.AFFILIATION_MINE) ~= 0
end

function TB.BuildNames()
	byName = {}
	for name, info in pairs(FALLBACK) do
		byName[name] = info
	end
	if GetSpellInfo then
		local i
		for i = 1, #SUMMONS do
			local row = SUMMONS[i]
			local name = GetSpellInfo(row.id)
			if type(name) == "string" and name ~= "" then
				byName[name] = { interval = row.interval, kind = row.kind, key = row.key, range = row.range }
			end
		end
	end
	built = true
end

-- GetTotemInfo returns the creature name, which includes rank at higher levels
-- ("Magma Totem VII", "Searing Totem X"). Spell names do not.
local function StripRank(name)
	local base = name:match("^(.-)%s+[IVX]+$")
	if base and base ~= "" then return base end
	base = name:match("^(.-)%s+%d+$")
	if base and base ~= "" then return base end
	return name
end

function TB.PulseFor(name)
	if not built then TB.BuildNames() end
	if type(name) ~= "string" or name == "" then return nil end
	local info = byName[name]
	if info then return info end
	local base = StripRank(name)
	if base ~= name then
		info = byName[base]
		if info then return info end
	end
	local best, bestLen
	local known, row
	for known, row in pairs(byName) do
		if name:find(known, 1, true) == 1 then
			if not bestLen or #known > bestLen then
				best, bestLen = row, #known
			end
		end
	end
	return best
end

TB.SEARING_BOLT = {
	[3606] = true, [6350] = true, [6351] = true, [6352] = true,
	[10435] = true, [10436] = true, [25530] = true, [39592] = true,
}

function TB.IsSearingHit(spellId, spellName)
	spellId = tonumber(spellId)
	if spellId and TB.SEARING_BOLT[spellId] then return true end
	if spellName == "Attack" or spellName == "Searing Bolt" then return true end
	if type(spellName) == "string" and spellName:find("Searing", 1, true) then return true end
	return false
end

function TB.IsTracked(key, db)
	if type(key) ~= "string" or key == "" then return true end
	if type(db) ~= "table" then return true end
	local v = db[key]
	if v == nil then return true end
	return v and true or false
end

function TB.Thickness(db)
	local t = TB.DEFAULT_THICKNESS
	if type(db) == "table" then
		t = tonumber(db.thickness) or t
	end
	if t < 2 then t = 2 end
	if t > 12 then t = 12 end
	return t
end

function TB.TotemEnd(startTime, duration)
	startTime = tonumber(startTime) or 0
	duration = tonumber(duration) or 0
	if duration <= 0 then return nil end
	return startTime + duration
end

-- Remaining totem time. Prefer GetTotemTimeLeft on this client.
function TB.TimeLeft(slot, startTime, duration, now)
	if GetTotemTimeLeft and slot then
		local left = tonumber(GetTotemTimeLeft(slot))
		if left then return max(0, left) end
	end
	now = now or GetTime()
	local finish = TB.TotemEnd(startTime, duration)
	if not finish then return 0 end
	return max(0, finish - now)
end

-- Delayed first pulse: next tick is start + interval, then every interval.
-- Returns remaining, span, nextTick. span is the current window length.
function TB.TickWindow(startTime, interval, now, timeLeft)
	startTime = tonumber(startTime) or 0
	interval = tonumber(interval) or 0
	now = tonumber(now) or 0
	timeLeft = tonumber(timeLeft)
	if interval <= 0 then return nil end
	local elapsed = now - startTime
	if elapsed < 0 then elapsed = 0 end
	local phase = elapsed % interval
	local remaining = interval - phase
	if remaining <= 0 then remaining = interval end
	local span = interval
	if timeLeft and timeLeft < remaining then
		remaining = max(0, timeLeft)
		local used = interval - remaining
		if used < 0 then used = 0 end
		span = remaining + used
		if span <= 0 then span = remaining end
	end
	if span <= 0 then span = interval end
	return remaining, span, now + remaining
end

function TB.Fraction(remaining, span)
	remaining = tonumber(remaining) or 0
	span = tonumber(span) or 0
	if span <= 0 then return 0 end
	local f = remaining / span
	if f < 0 then return 0 end
	if f > 1 then return 1 end
	return f
end

-- Searing: combat-log driven. Hide when idle.
function TB.SearingWindow(lastPulse, interval, now, timeLeft)
	lastPulse = tonumber(lastPulse)
	interval = tonumber(interval) or TB.SEARING_FALLBACK
	now = tonumber(now) or 0
	if not lastPulse then return nil end
	if (now - lastPulse) > TB.SEARING_IDLE then return nil end
	if interval < 1.5 then interval = TB.SEARING_FALLBACK end
	if interval > 4 then interval = TB.SEARING_FALLBACK end
	local remaining = (lastPulse + interval) - now
	if remaining < 0 then remaining = 0 end
	if timeLeft and timeLeft < remaining then remaining = max(0, timeLeft) end
	return remaining, interval, lastPulse + interval
end

TB.PULSE_EVENTS = {
	SPELL_PERIODIC_HEAL = true,
	SPELL_PERIODIC_ENERGIZE = true,
	SPELL_PERIODIC_DAMAGE = true,
	SPELL_DAMAGE = true,
	SPELL_CAST_SUCCESS = true,
	SPELL_DISPEL = true,
	SPELL_HEAL = true,
	SPELL_ENERGIZE = true,
	SWING_DAMAGE = true,
}

function TB.IsPulseEvent(subevent)
	return subevent and TB.PULSE_EVENTS[subevent] and true or false
end
