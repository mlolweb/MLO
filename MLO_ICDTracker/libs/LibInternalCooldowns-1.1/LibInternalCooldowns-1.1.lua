--[[
LibInternalCooldowns-1.1 (MLO patched build)

Based on LibInternalCooldowns-1.0 (original authors) and the 3.3.5a
LibInternalCooldowns-1.1 by DarhangeR (MIT License, see LICENSE).
https://github.com/darhanger/LibInternalCooldowns-1-1

MLO patches (see MLO\dev\patches\LibInternalCooldowns-1.1.md):
 - high MINOR so this copy wins over older embedded copies
 - global API hooks removed (opt-in via lib:SetGlobalHooks(true), off by default)
 - combat log listening only while someone is registered for a callback
 - nil-slot guards; equipped check scans the 19 inventory slots (fixes INVTYPE_ROBE etc.)
 - exact item ID matching
 - expired cooldowns return nil instead of 0,0,0
 - SPELL_AURA_REFRESH / SPELL_AURA_APPLIED_DOSE / SPELL_PERIODIC_* ignored
 - duplicate events of the same proc (within 1 s) are ignored
 - set bonus procs flagged (7th callback argument isSetBonus)
 - set bonus pieces on head/hands are tracked (engineering skip is for shared procs only)
]]
local MAJOR, MINOR = "LibInternalCooldowns-1.1", 10017

local lib, oldminor = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local CallbackHandler = LibStub:GetLibrary("CallbackHandler-1.0")

local _G = _G
local type, tonumber, pairs, next, rawget = type, tonumber, pairs, next, rawget
local strsub, strmatch = string.sub, string.match
local GetTime = GetTime
local UnitGUID, UnitClass = UnitGUID, UnitClass
local GetInventoryItemLink = GetInventoryItemLink
local GetActionInfo = GetActionInfo

lib.spellToItem = lib.spellToItem or {}
lib.cooldownStartTimes = lib.cooldownStartTimes or {}
lib.cooldownDurations = lib.cooldownDurations or {}
lib.cooldownSpells = lib.cooldownSpells or {}
lib.cooldownSources = lib.cooldownSources or {}
lib.cooldowns = lib.cooldowns or {}
lib.enchants = lib.enchants or {}
lib.metas = lib.metas or {}
lib.talents = lib.talents or {}
lib.setBonuses = lib.setBonuses or {}
lib.hooks = lib.hooks or {}
lib.callbacks = lib.callbacks or CallbackHandler:New(lib)
lib.globalHooks = lib.globalHooks or false

local playerGUID = UnitGUID("player")
local enchantProcTimes = {}
local DEDUPE_WINDOW = 1

local INVALID_EVENTS = {
	SPELL_DISPEL = true, SPELL_DISPEL_FAILED = true, SPELL_STOLEN = true,
	SPELL_AURA_REMOVED = true, SPELL_AURA_REMOVED_DOSE = true,
	SPELL_AURA_BROKEN = true, SPELL_AURA_BROKEN_SPELL = true,
	SPELL_CAST_FAILED = true,
	SPELL_AURA_REFRESH = true, SPELL_AURA_APPLIED_DOSE = true,
}

-------------------------------------------------------------------------------
-- Event frame (reused from an older copy if present)
-------------------------------------------------------------------------------
local frame = lib.eventFrame or CreateFrame("Frame")
lib.eventFrame = frame
frame.lib = nil
frame:UnregisterAllEvents()
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(_, event, ...)
	local fn = lib[event]
	if fn then fn(lib, event, ...) end
end)

local listening = false
function lib:IsListening() return listening end

local function hasConsumers()
	local events = lib.callbacks.events
	for _, name in pairs({ "InternalCooldowns_Proc", "InternalCooldowns_TalentProc" }) do
		local t = rawget(events, name)
		if t and next(t) then return true end
	end
	return false
end

-- Combat log listening runs only while at least one callback is registered.
function lib:UpdateListening()
	local want = hasConsumers()
	if want == listening then return end
	listening = want
	if want then
		playerGUID = UnitGUID("player") or playerGUID
		frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
	else
		frame:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
	end
end
lib.callbacks.OnUsed = function() lib:UpdateListening() end
lib.callbacks.OnUnused = function() lib:UpdateListening() end

function lib:PLAYER_ENTERING_WORLD()
	playerGUID = UnitGUID("player") or playerGUID
end

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------
local function linkItemID(link)
	if not link then return nil end
	return tonumber(strmatch(link, "item:(%d+)"))
end

local equippedCache = {}
local function scanEquipped()
	for k in pairs(equippedCache) do equippedCache[k] = nil end
	for slot = 1, 19 do
		local id = linkItemID(GetInventoryItemLink("player", slot))
		if id and not equippedCache[id] then equippedCache[id] = slot end
	end
	return equippedCache
end

local function checkSlotForEnchantID(slot, enchantID)
	if type(slot) ~= "number" then return nil end
	local link = GetInventoryItemLink("player", slot)
	if not link then return nil end
	local itemID, enchant = strmatch(link, "item:(%d+):(%d+)")
	if tonumber(enchant or -1) == enchantID then return tonumber(itemID) end
	return nil
end

-------------------------------------------------------------------------------
-- Combat log
-------------------------------------------------------------------------------
function lib:COMBAT_LOG_EVENT_UNFILTERED(_, timestamp, event, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags, spellID)
	if sourceGUID ~= playerGUID and destGUID ~= playerGUID then return end
	if not ((destGUID == playerGUID and (sourceGUID == nil or sourceGUID == destGUID)) or sourceGUID == playerGUID) then return end
	if INVALID_EVENTS[event] or strsub(event, 1, 6) ~= "SPELL_" or strsub(event, 1, 15) == "SPELL_PERIODIC_" then return end
	if not spellID then return end

	local mapped = lib.spellToItem[spellID]
	if mapped then
		local eq = scanEquipped()
		if type(mapped) == "table" then
			local isSet = lib.setBonuses[spellID] and true or false
			for i = 1, #mapped do
				local id = mapped[i]
				local slot = eq[id]
				-- slots 1 (head) and 10 (hands) carry engineering tinkers; skip them for shared procs
				if slot and (isSet or (slot ~= 1 and slot ~= 10)) then
					self:SetCooldownFor(id, spellID, "ITEM", isSet)
				end
			end
		elseif eq[mapped] then
			self:SetCooldownFor(mapped, spellID, "ITEM", lib.setBonuses[spellID] and true or false)
		end
		return
	end

	local ench = lib.enchants[spellID]
	if ench then
		local enchantID, slot1, slot2 = ench[1], ench[2], ench[3]
		local cd = lib.cooldowns[spellID] or 45
		local now = GetTime()
		local id1 = checkSlotForEnchantID(slot1, enchantID)
		if id1 and (enchantProcTimes[slot1] or -1e9) <= now - cd then
			enchantProcTimes[slot1] = now
			self:SetCooldownFor(id1, spellID, "ENCHANT")
			return
		end
		local id2 = checkSlotForEnchantID(slot2, enchantID)
		if id2 and (enchantProcTimes[slot2] or -1e9) <= now - cd then
			enchantProcTimes[slot2] = now
			self:SetCooldownFor(id2, spellID, "ENCHANT")
		end
		-- both slots busy: duplicate event of an already recorded proc, ignore
		return
	end

	if lib.metas[spellID] then
		local id = linkItemID(GetInventoryItemLink("player", 1))
		if id and (not GetItemSpell or GetItemSpell(id) == nil) then
			self:SetCooldownFor(id, spellID, "META")
		end
		return
	end

	local talent = lib.talents[spellID]
	if talent then
		self:SetCooldownFor(("%s: %s"):format(UnitClass("player") or "?", talent), spellID, "TALENT")
	end
end

function lib:SetCooldownFor(itemID, spellID, procSource, isSetBonus)
	if itemID == nil then return end
	local now = GetTime()
	local prev = lib.cooldownStartTimes[itemID]
	if prev and lib.cooldownSpells[itemID] == spellID and now - prev < DEDUPE_WINDOW then return end
	local duration = lib.cooldowns[spellID] or 45
	if duration <= 0 then return end
	lib.cooldownStartTimes[itemID] = now
	lib.cooldownDurations[itemID] = duration
	lib.cooldownSpells[itemID] = spellID
	lib.cooldownSources[itemID] = procSource
	if procSource == "TALENT" then
		lib.callbacks:Fire("InternalCooldowns_TalentProc", spellID, now, duration, procSource)
	else
		lib.callbacks:Fire("InternalCooldowns_Proc", itemID, spellID, now, duration, procSource, isSetBonus and true or false)
	end
end

-- Returns start, duration of an ACTIVE internal cooldown, or nil.
function lib:GetICD(id)
	if id == nil then return nil end
	local s, d = lib.cooldownStartTimes[id], lib.cooldownDurations[id]
	if s and d and s + d > GetTime() then return s, d end
	return nil
end

function lib:IsInternalItemCooldown(itemID)
	return lib:GetICD(itemID) ~= nil
end

function lib:IsSetBonusSpell(spellID)
	return lib.setBonuses[spellID] and true or false
end

-------------------------------------------------------------------------------
-- Optional global API hooks (OFF by default). Once installed they are never
-- reassigned, so other addons' later wrappers are never clobbered; turning the
-- option off makes the wrappers pure pass-through.
-------------------------------------------------------------------------------
local HOOKED = { "GetInventoryItemCooldown", "GetActionCooldown", "GetItemCooldown" }

local function original(name)
	return lib.hooks[name] or _G[name]
end

local function realActive(s, d, e)
	return s and d and e and s > 0 and d > 0 and e > 0
end

function lib:GetInventoryItemCooldown(unit, slot)
	local s, d, e = original("GetInventoryItemCooldown")(unit, slot)
	if lib.globalHooks and unit == "player" and not realActive(s, d, e) then
		local is, id = lib:GetICD(linkItemID(GetInventoryItemLink("player", slot)))
		if is then return is, id, 1 end
	end
	return s, d, e
end

function lib:GetActionCooldown(slot)
	local s, d, e = original("GetActionCooldown")(slot)
	if lib.globalHooks and not realActive(s, d, e) then
		local t, id = GetActionInfo(slot)
		if t == "item" then
			local is, idur = lib:GetICD(id)
			if is then return is, idur, 1 end
		end
	end
	return s, d, e
end

function lib:GetItemCooldown(item)
	local s, d, e = original("GetItemCooldown")(item)
	if lib.globalHooks and not realActive(s, d, e) then
		local id = tonumber(item)
		if not id and type(item) == "string" then
			local _, link = GetItemInfo(item)
			id = linkItemID(link)
		end
		local is, idur = lib:GetICD(id)
		if is then return is, idur, 1 end
	end
	return s, d, e
end

function lib:SetGlobalHooks(enable)
	lib.globalHooks = enable and true or false
	if not enable then return end
	for _, name in pairs(HOOKED) do
		if not lib.hooks[name] then
			lib.hooks[name] = _G[name]
			_G[name] = function(...) return lib[name](lib, ...) end
		end
	end
end

-- An older copy may have installed wrappers that call lib[name]; those now pass through.
lib.Hook = nil

lib:UpdateListening()
