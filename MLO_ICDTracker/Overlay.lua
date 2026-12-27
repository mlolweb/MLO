-- MLO - Cooldowns / Overlay.lua: character gear internal-cooldown swipes
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ICD = ns.ICDTracker or {}
ns.ICDTracker = ICD
local Overlay = {}
ICD.Overlay = Overlay
local _G = _G
local pairs, ipairs, type, tonumber, next, pcall = pairs, ipairs, type, tonumber, next, pcall
local setmetatable, wipe = setmetatable, wipe
local strmatch = string.match

local LibStub = _G.LibStub

local GEAR_SLOTS = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist", "Hands",
	"Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged" }

local TICK = 0.25
local REAL_CD_MIN = 1.5
local SWIPE_ALPHA = 0.8

local P
local ICD_LIB
local enabled = false
local hooksInstalled = false
local CB_OWNER = {}

local active, activeCount = {}, 0
local slotItem = {}
local weak = { __mode = "k" }
local overlays = setmetatable({}, weak)
local gearButtons = setmetatable({}, weak)
local shown = setmetatable({}, weak)
local pendingCreate = setmetatable({}, weak)
local ticker, refreshTimer
local EnsureTicker

local function db() return P and P.db or {} end

local function linkItemID(link)
	if not link then return nil end
	return tonumber(strmatch(link, "item:(%d+)"))
end

local function RebuildSlot(slot)
	slotItem[slot] = linkItemID(_G.GetInventoryItemLink("player", slot))
	if not slotItem[slot] and type(_G.GetInventoryItemID) == "function" then
		slotItem[slot] = _G.GetInventoryItemID("player", slot)
	end
end

local function RebuildSlots()
	for slot = 1, 19 do RebuildSlot(slot) end
end

local function EntryFor(itemID, now)
	local e = active[itemID]
	if not e or e.start + e.duration <= now then return nil end
	if not e.test then
		local d = db()
		if e.set and not d.sets then return nil end
		if (e.source == "ENCHANT" or e.source == "META") and not d.enchants then return nil end
	end
	return e
end

local function RealCooldownRunning(itemID, now, slot)
	local s, d
	if ICD.GetUseCooldown then
		s, d = ICD.GetUseCooldown(itemID, slot)
	else
		s, d = _G.GetItemCooldown(itemID)
	end
	if s and d and s > 0 and d > REAL_CD_MIN and s + d > now then
		return true
	end
	return false
end

local function CreateOverlay(btn)
	local cd = overlays[btn]
	if cd then return cd end
	if type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() and btn.IsProtected and btn:IsProtected() then
		pendingCreate[btn] = true
		return nil
	end
	local name = btn.GetName and btn:GetName()
	local anchor = (name and _G[name .. "Cooldown"]) or btn.cooldown or btn
	if type(anchor) ~= "table" or not anchor.GetFrameLevel then anchor = btn end
	cd = _G.CreateFrame("Cooldown", nil, btn)
	cd:SetAllPoints(anchor)
	cd:SetFrameLevel((anchor ~= btn and anchor:GetFrameLevel() or btn:GetFrameLevel()) + 1)
	cd.noCooldownCount = true
	cd:Hide()
	overlays[btn] = cd
	pendingCreate[btn] = nil
	return cd
end

local function HideManualText(btn)
	if ICD.CooldownText and ICD.CooldownText.HideOn then
		ICD.CooldownText.HideOn(btn)
	end
end

local function ShowManualText(btn, e)
	if ICD.CooldownText and ICD.CooldownText.ShowOn then
		ICD.CooldownText.ShowOn(btn, e.start, e.duration)
	end
end

local function HideButton(btn)
	local cd = overlays[btn]
	if cd and shown[btn] then
		cd:Hide()
	end
	HideManualText(btn)
	shown[btn] = nil
end

local function UpdateButton(btn)
	if not btn then return end
	if not enabled then HideButton(btn); return end
	local d = db()
	if not d.gear then
		HideButton(btn)
		return
	end
	local now = _G.GetTime()
	local itemID = slotItem[gearButtons[btn]]
	local best = itemID and EntryFor(itemID, now)
	-- The character slot already draws the real use cooldown.
	-- Hide the internal swipe while that real cooldown is longer than the GCD.
	if best and not best.test and itemID and RealCooldownRunning(itemID, now, gearButtons[btn]) then
		HideButton(btn)
		return
	end
	if not best then HideButton(btn); return end
	local cd = overlays[btn] or CreateOverlay(btn)
	if not cd then return end
	if shown[btn] ~= best then
		cd.noCooldownCount = true
		cd:SetCooldown(best.start, best.duration)
		shown[btn] = best
	end
	cd:SetAlpha(SWIPE_ALPHA)
	cd:Show()
	ShowManualText(btn, best)
	EnsureTicker()
end

local function RefreshAll()
	if not enabled then return end
	for btn in pairs(gearButtons) do UpdateButton(btn) end
end

local function RequestRefresh()
	if not enabled or refreshTimer or not P then return end
	refreshTimer = P:After(0, function()
		refreshTimer = nil
		RefreshAll()
	end)
end

local Tick

EnsureTicker = function()
	if not ticker and P and (activeCount > 0 or next(shown)) then
		ticker = P:NewTicker(TICK, Tick)
	end
end

local function StopTicker()
	if ticker then ticker:Cancel(); ticker = nil end
end

Tick = function()
	local now = _G.GetTime()
	local expired = false
	for id, e in pairs(active) do
		if e.start + e.duration <= now then
			active[id] = nil
			activeCount = activeCount - 1
			expired = true
		end
	end
	if expired then
		for btn, e in pairs(shown) do
			if e.start + e.duration <= now then HideButton(btn) end
		end
		RefreshAll()
	end
	-- A use cooldown can start or end without an ICD change.
	if next(shown) then RefreshAll() end
	if activeCount <= 0 then activeCount = 0 end
	if activeCount <= 0 and not next(shown) then
		StopTicker()
	end
end

local function AddActive(itemID, start, duration, spell, source, isSet, isTest)
	if type(itemID) ~= "number" or type(start) ~= "number" or type(duration) ~= "number" or duration <= 0 then return end
	local old = active[itemID]
	if isTest and old and not old.test and old.start + old.duration > _G.GetTime() then return end
	if not old then activeCount = activeCount + 1 end
	active[itemID] = { start = start, duration = duration, spell = spell, source = source, set = isSet and true or false, test = isTest and true or false }
	EnsureTicker()
	RefreshAll()
end

local function ClearActive()
	wipe(active)
	activeCount = 0
	StopTicker()
	for btn in pairs(shown) do HideButton(btn) end
end

local function OnProc(event, itemID, spellID, start, duration, source, isSet)
	if not enabled then return end
	if isSet == nil and ICD_LIB and ICD_LIB.setBonuses then isSet = ICD_LIB.setBonuses[spellID] end
	AddActive(itemID, start, duration, spellID, source, isSet, false)
end

local function ImportFromLib()
	if not ICD_LIB or not ICD_LIB.cooldownStartTimes then return end
	local now = _G.GetTime()
	for id, s in pairs(ICD_LIB.cooldownStartTimes) do
		local d = ICD_LIB.cooldownDurations and ICD_LIB.cooldownDurations[id]
		if type(id) == "number" and d and s + d > now and not active[id] then
			local spell = ICD_LIB.cooldownSpells and ICD_LIB.cooldownSpells[id]
			AddActive(id, s, d, spell, ICD_LIB.cooldownSources and ICD_LIB.cooldownSources[id] or "ITEM",
				spell and ICD_LIB.setBonuses and ICD_LIB.setBonuses[spell], false)
		end
	end
end

local function SetupGearButtons()
	for _, n in ipairs(GEAR_SLOTS) do
		local btn = _G["Character" .. n .. "Slot"]
		local slot = _G.GetInventorySlotInfo(n .. "Slot")
		if type(btn) == "table" and type(slot) == "number" then
			gearButtons[btn] = slot
			CreateOverlay(btn)
		end
	end
end

local function InstallHooks()
	if hooksInstalled then return end
	hooksInstalled = true
	if type(_G.PaperDollItemSlotButton_Update) == "function" then
		_G.hooksecurefunc("PaperDollItemSlotButton_Update", function(btn)
			if not enabled or not gearButtons[btn] then return end
			UpdateButton(btn)
		end)
	end
end

local function ApplyEquipSwapICD(slot, itemID)
	if not enabled or not itemID then return end
	local cd, spell = ICD.GetEquipSwapCD and ICD.GetEquipSwapCD(slot, itemID)
	if not cd then return end
	local now = _G.GetTime()
	local icons = db().icons
	local old = active[itemID]
	local remaining = 0
	if old and not old.test then
		remaining = old.start + old.duration - now
	end
	if icons and icons.force30 then
		if remaining > 30 then
			RequestRefresh()
			return
		end
		AddActive(itemID, now, 30, spell, "ITEM", false, false)
	else
		AddActive(itemID, now, cd, spell, "ITEM", false, false)
	end
end

local function OnEquipmentChanged(_, _, slot)
	if not enabled then return end
	if type(slot) == "number" and slot >= 1 and slot <= 19 then
		RebuildSlot(slot)
		ApplyEquipSwapICD(slot, slotItem[slot])
		if slotItem[slot] and not _G.GetInventoryItemLink("player", slot) and P then
			local retrySlot, retryId = slot, slotItem[slot]
			P:After(0, function()
				if not enabled then return end
				RebuildSlot(retrySlot)
				if slotItem[retrySlot] == retryId then
					ApplyEquipSwapICD(retrySlot, retryId)
				end
			end)
		end
	else
		local prev = {}
		for s = 1, 19 do prev[s] = slotItem[s] end
		RebuildSlots()
		for s = 1, 19 do
			local newId = slotItem[s]
			if newId and newId ~= prev[s] then
				ApplyEquipSwapICD(s, newId)
			end
		end
	end
	RequestRefresh()
end

local function OnEnteringWorld()
	if not enabled then return end
	RebuildSlots()
	SetupGearButtons()
	RequestRefresh()
end

local function OnRegenEnabled()
	if not enabled then return end
	for btn in pairs(pendingCreate) do CreateOverlay(btn) end
	RequestRefresh()
end

local function OnCooldownEvent()
	if not enabled then return end
	RefreshAll()
	if next(shown) then EnsureTicker() end
end

local function TestSwipe()
	if not enabled then
		if P then P:Print("Cooldowns is disabled.") end
		return
	end
	RebuildSlots()
	local now, any = _G.GetTime(), false
	for _, s in ipairs({ 13, 14 }) do
		if slotItem[s] then AddActive(slotItem[s], now, 10, nil, "TEST", false, true); any = true end
	end
	if P then P:Print(any and "Test swipe: 10 s on your equipped trinkets." or "Test swipe: no trinkets equipped.") end
end

local function ApplySettings()
	if not enabled then return end
	for btn in pairs(shown) do HideButton(btn) end
	RefreshAll()
end

function Overlay.Bind(plugin)
	P = plugin
end

function Overlay.OnEnable(plugin)
	P = plugin
	ICD_LIB = LibStub and LibStub("LibInternalCooldowns-1.1", true)
	if not ICD_LIB then
		plugin:Print("LibInternalCooldowns-1.1 not found; gear overlays inactive.")
		return false
	end
	enabled = true
	ICD_LIB.RegisterCallback(CB_OWNER, "InternalCooldowns_Proc", OnProc)
	plugin:RegisterEvent("PLAYER_ENTERING_WORLD", OnEnteringWorld)
	plugin:RegisterEvent("UNIT_INVENTORY_CHANGED", function(_, _, unit)
		if unit == "player" then OnEquipmentChanged() end
	end)
	plugin:RegisterEvent("PLAYER_REGEN_ENABLED", OnRegenEnabled)
	plugin:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN", OnCooldownEvent)
	plugin:RegisterEvent("BAG_UPDATE_COOLDOWN", OnCooldownEvent)
	InstallHooks()
	SetupGearButtons()
	RebuildSlots()
	ImportFromLib()
	RefreshAll()
	return true
end

function Overlay.OnDisable(plugin)
	enabled = false
	if ICD_LIB then ICD_LIB.UnregisterCallback(CB_OWNER, "InternalCooldowns_Proc") end
	if refreshTimer then refreshTimer:Cancel(); refreshTimer = nil end
	ClearActive()
	for btn, cd in pairs(overlays) do
		cd:Hide()
		HideManualText(btn)
	end
	wipe(shown)
	wipe(pendingCreate)
end

function Overlay.ApplySettings()
	ApplySettings()
end

function Overlay.TestSwipe()
	TestSwipe()
end

function Overlay.GetStatus()
	local n = 0
	for _ in pairs(active) do n = n + 1 end
	return n, ICD_LIB and ICD_LIB.IsListening and ICD_LIB:IsListening()
end
