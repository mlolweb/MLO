-- MLO - ICD Tracker / Overlay.lua: gear and action-bar ICD swipe overlays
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
local setmetatable, wipe, floor, ceil, max = setmetatable, wipe, math.floor, math.ceil, math.max
local strfind, strlower, strgsub, strmatch, strformat = string.find, string.lower, string.gsub, string.match, string.format
local gmatch = string.gmatch

local LibStub = _G.LibStub

---------------------------------------------------------------------------
-- Bar addon registry: ONE table, data driven. Every entry is best effort
-- and needs an in-game check. Missing frames/addons are simply skipped.
--   addons   : folder names (any loaded -> entry active); nil = always
--   patterns : { format, count [, count2] }  -> _G[format:format(i[, j])]
---------------------------------------------------------------------------
local BAR_REGISTRY = {
	{ name = "Blizzard", patterns = {
		{ "ActionButton%d", 12 }, { "BonusActionButton%d", 12 },
		{ "MultiBarBottomLeftButton%d", 12 }, { "MultiBarBottomRightButton%d", 12 },
		{ "MultiBarRightButton%d", 12 }, { "MultiBarLeftButton%d", 12 },
	} },
	{ name = "Bartender4", addons = { "Bartender4" }, patterns = { { "BT4Button%d", 120 } } },
	{ name = "Dominos", addons = { "Dominos" }, patterns = { { "DominosActionButton%d", 120 } } },
	{ name = "RazerNaga", addons = { "RazerNaga" }, patterns = { { "RazerNagaActionButton%d", 120 } } },
	{ name = "ElvUI", addons = { "ElvUI" }, patterns = { { "ElvUI_Bar%dButton%d", 10, 12 } } },
	{ name = "Tukui", addons = { "Tukui" }, patterns = { { "TukuiBar%dButton%d", 7, 12 } } },
	{ name = "Macaroon", addons = { "Macaroon" }, patterns = { { "MacaroonButton%d", 200 } } },
	{ name = "Trinity Bars", addons = { "TrinityBars", "Trinity_Bars", "Trinity" }, patterns = { { "TrinityButton%d", 200 } } },
	{ name = "nUI", addons = { "nUI" }, patterns = { { "nUI_ActionBar%dButton%d", 12, 12 } } },
	{ name = "Bongos", addons = { "Bongos", "Bongos2", "Bongos3", "Bongos_ActionBar", "Bongos3_ActionBar" }, patterns = { { "BongosActionButton%d", 120 }, { "Bongos3ActionButton%d", 120 } } },
	{ name = "FlexBar", addons = { "FlexBar", "FlexBar2" }, patterns = { { "FlexBarButton%d", 120 } } },
	{ name = "XBar / Rectangle", addons = { "XBar", "Rectangle" }, patterns = {} }, -- generic scan only
}
-- LibActionButton variants (generic): button registry + update callbacks
local LAB_MAJORS = { "LibActionButton-1.0", "LibActionButton-1.0-ElvUI", "LibActionButton-1.0-Tukui" }
-- Character frame gear slots
local GEAR_SLOTS = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist", "Hands",
	"Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged" }

local MAX_BUTTONS = 600        -- cap on tracked action buttons
local SCAN_FRAME_CAP = 40000   -- cap on frames visited by one generic scan
local SCAN_MIN_INTERVAL = 30   -- seconds between generic scans
local TICK = 0.25
local REAL_CD_MIN = 1.5        -- real cooldowns longer than the GCD win

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
local P                     -- plugin object returned by the hub
local ICD_LIB                   -- the lib
local enabled = false
local hooksInstalled = false
local CB_OWNER = {}         -- callback owner key for the lib
local LAB_OWNER = {}        -- callback owner key for LibActionButton

local active, activeCount = {}, 0          -- itemID -> entry {start,duration,spell,source,set,test}
local slotItem = {}                        -- inventory slot -> itemID
local weak = { __mode = "k" }
local overlays = setmetatable({}, weak)    -- button -> Cooldown overlay
local texts = setmetatable({}, weak)       -- overlay -> FontString
local gearButtons = setmetatable({}, weak) -- button -> inventory slot
local actionButtons = setmetatable({}, weak) -- button -> true
local shown = setmetatable({}, weak)       -- button -> entry currently shown
local suppressed = setmetatable({}, weak)  -- button -> true (ICD hidden by a real cooldown)
local pendingCreate = setmetatable({}, weak)
local fontSizes = setmetatable({}, weak)    -- FontString -> font size set
local actionCount = 0
local macroCache = {}                      -- macro index -> parsed info or false
local ticker, refreshTimer, scanTimer
local EnsureTicker
local scanDirty, lastScan = false, -1e9
local labs = {}                            -- lib table -> true (callbacks registered)

local function db() return P and P.db or {} end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function linkItemID(link)
	if not link then return nil end
	return tonumber(strmatch(link, "item:(%d+)"))
end

local function RebuildSlot(slot)
	-- Link can lag a moment behind equip; fall back to inventory item id.
	slotItem[slot] = linkItemID(_G.GetInventoryItemLink("player", slot))
	if not slotItem[slot] and type(_G.GetInventoryItemID) == "function" then
		slotItem[slot] = _G.GetInventoryItemID("player", slot)
	end
end

local function RebuildSlots()
	for slot = 1, 19 do RebuildSlot(slot) end
end

local function AnyAddonLoaded(list)
	if not list then return true end
	for i = 1, #list do
		if _G.IsAddOnLoaded(list[i]) then return true end
	end
	return false
end

-- Resolve the action slot of any action button style. nil if not an action.
local function ResolveAction(btn)
	local st = btn._state_type
	if st ~= nil and st ~= "action" then return nil end
	local a = btn._state_action
	if type(a) ~= "number" then a = btn.action end
	if type(a) ~= "number" and type(btn.GetAction) == "function" then
		local ok, x, y = pcall(btn.GetAction, btn)
		if ok then
			if type(x) == "number" then a = x elseif x == "action" and type(y) == "number" then a = y end
		end
	end
	if type(a) ~= "number" and type(btn.GetAttribute) == "function" then
		a = tonumber(btn:GetAttribute("action"))
	end
	if type(a) == "number" and a >= 1 and a <= 200 then return a end
	return nil
end

-- Parse a macro body: /use 13, /use 14, /use item:ID, /use <item name>
local function ParseMacro(index)
	local cached = macroCache[index]
	if cached ~= nil then return cached end
	local body = _G.GetMacroBody and _G.GetMacroBody(index)
	local info = false
	if type(body) == "string" then
		for line in gmatch(body, "[^\r\n]+") do
			local l = strlower(line)
			local rest = strmatch(l, "^%s*/use%s+(.*)$")
			if rest then
				rest = strgsub(rest, "%b[]", "")
				for token in gmatch(rest, "[^;,]+") do
					token = strmatch(token, "^%s*(.-)%s*$")
					if token ~= "" then
						info = info or { slots = {}, ids = {}, names = {} }
						local n = tonumber(token)
						if n == 13 or n == 14 then
							info.slots[#info.slots + 1] = n
						elseif strmatch(token, "^item:(%d+)") then
							info.ids[#info.ids + 1] = tonumber(strmatch(token, "^item:(%d+)"))
						elseif not n then
							info.names[#info.names + 1] = token
						end
					end
				end
			end
		end
	end
	macroCache[index] = info
	return info
end

local items = {}
-- Fill 'items' with the equipped item IDs this button represents.
local function CollectItems(btn)
	wipe(items)
	local slot = gearButtons[btn]
	if slot then
		if slotItem[slot] then items[1] = slotItem[slot] end
		return items
	end
	local action = ResolveAction(btn)
	if not action then return items end
	local t, id = _G.GetActionInfo(action)
	if t == "item" then
		if id and _G.IsEquippedAction(action) then items[1] = id end
	elseif t == "macro" and db().macros and id then
		local info = ParseMacro(id)
		if info then
			for i = 1, #info.slots do
				local it = slotItem[info.slots[i]]
				if it then items[#items + 1] = it end
			end
			for i = 1, #info.ids do
				for s = 1, 19 do
					if slotItem[s] == info.ids[i] then items[#items + 1] = info.ids[i]; break end
				end
			end
			if #info.names > 0 then
				for s = 1, 19 do
					local it = slotItem[s]
					if it then
						local name = _G.GetItemInfo(it)
						if name then
							name = strlower(name)
							for i = 1, #info.names do
								if info.names[i] == name then items[#items + 1] = it end
							end
						end
					end
				end
			end
		end
	end
	return items
end

-- Active, visible entry for an item (respects settings), or nil.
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

local realEntries = {}
local function RealEntry(itemID, start, duration)
	local e = realEntries[itemID]
	if not e or e.start ~= start or e.duration ~= duration then
		e = { start = start, duration = duration, real = true }
		realEntries[itemID] = e
	end
	return e
end

-- Longest active use cooldown. The enable flag is ignored: it is 0 for some
-- on-use trinkets, and one API can report only the GCD while the other has the real timer.
local function RealCooldown(itemID, now, slot)
	local s, d
	if ICD.GetUseCooldown then
		s, d = ICD.GetUseCooldown(itemID, slot)
	else
		s, d = _G.GetItemCooldown(itemID)
		if not (s and d and s > 0 and d > REAL_CD_MIN and s + d > now) then s, d = nil, nil end
	end
	if s and d then return RealEntry(itemID, s, d) end
	return nil
end

local function SlotForItem(itemID)
	for slot = 1, 19 do
		if slotItem[slot] == itemID then return slot end
	end
	return nil
end

---------------------------------------------------------------------------
-- Overlays
---------------------------------------------------------------------------
local function CreateOverlay(btn)
	local cd = overlays[btn]
	if cd then return cd end
	if _G.InCombatLockdown() and btn.IsProtected and btn:IsProtected() then
		pendingCreate[btn] = true
		return nil
	end
	local name = btn.GetName and btn:GetName()
	local anchor = (name and _G[name .. "Cooldown"]) or btn.cooldown or btn
	if type(anchor) ~= "table" or not anchor.GetFrameLevel then anchor = btn end
	cd = _G.CreateFrame("Cooldown", nil, btn)
	cd:SetAllPoints(anchor)
	cd:SetFrameLevel((anchor ~= btn and anchor:GetFrameLevel() or btn:GetFrameLevel()) + 1)
	cd:Hide()
	overlays[btn] = cd
	pendingCreate[btn] = nil
	return cd
end

local function GetText(cd, btn)
	local fs = texts[cd]
	if not fs then
		local holder = _G.CreateFrame("Frame", nil, cd)
		holder:SetAllPoints(cd)
		holder:SetFrameLevel(cd:GetFrameLevel() + 1)
		fs = holder:CreateFontString(nil, "OVERLAY")
		fs:SetPoint("CENTER", holder, "CENTER", 0, 0)
		texts[cd] = fs
	end
	local w = (btn.GetWidth and btn:GetWidth()) or 36
	local size = max(8, floor((w > 0 and w or 36) * 0.42))
	if fontSizes[fs] ~= size then
		fs:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
		fontSizes[fs] = size
	end
	return fs
end

local function FormatRemaining(r)
	if r >= 60 then return strformat("%dm", ceil(r / 60)) end
	return strformat("%d", ceil(r))
end

local function UpdateText(btn, cd, e, now)
	local fs = texts[cd]
	if db().text and e then
		fs = GetText(cd, btn)
		fs:SetText(FormatRemaining(e.start + e.duration - now))
		fs:Show()
		cd.noCooldownCount = true -- keep OmniCC from adding a second text
	elseif fs then
		fs:SetText("")
		fs:Hide()
		cd.noCooldownCount = nil
	end
end

local function HideButton(btn)
	local cd = overlays[btn]
	if cd and shown[btn] then
		cd:Hide()
		UpdateText(btn, cd, nil)
	end
	shown[btn] = nil
end

local function UpdateButton(btn)
	if not btn then return end
	if not enabled then HideButton(btn); suppressed[btn] = nil; return end
	local d = db()
	local isGear = gearButtons[btn] ~= nil
	if (isGear and not d.gear) or (not isGear and not d.bars) then
		HideButton(btn); suppressed[btn] = nil
		return
	end
	local now = _G.GetTime()
	local best, bestItem
	local real, realItem
	local list = CollectItems(btn)
	local gearSlot = gearButtons[btn]
	for i = 1, #list do
		local itemID = list[i]
		local e = EntryFor(itemID, now)
		if e and (not best or e.start + e.duration > best.start + best.duration) then best, bestItem = e, itemID end
		local r = RealCooldown(itemID, now, gearSlot or SlotForItem(itemID))
		if r and (not real or r.start + r.duration > real.start + real.duration) then real, realItem = r, itemID end
	end
	-- A use cooldown is the timer the player needs on the slot and the bar.
	-- Draw it ourselves: the button's own cooldown can be only the GCD.
	-- The test swipe stays visible even while a real cooldown is running.
	if real and not (best and best.test) and (d.hideReal or not best) then
		best = real
		bestItem = realItem
	end
	if not best then HideButton(btn); suppressed[btn] = nil; return end
	suppressed[btn] = nil
	local cd = overlays[btn] or CreateOverlay(btn)
	if not cd then return end
	if shown[btn] ~= best then
		-- OmniCC reads this flag inside its SetCooldown hook, so set it first
		cd.noCooldownCount = d.text and true or nil
		cd:SetCooldown(best.start, best.duration)
		shown[btn] = best
	end
	cd:SetAlpha(d.alpha or 0.8)
	cd:Show()
	UpdateText(btn, cd, best, now)
	EnsureTicker()
end

local function RefreshAll()
	if not enabled then return end
	for btn in pairs(gearButtons) do UpdateButton(btn) end
	for btn in pairs(actionButtons) do UpdateButton(btn) end
end

-- coalesce bursts of events into one refresh on the next frame
local function RequestRefresh()
	if not enabled or refreshTimer or not P then return end
	refreshTimer = P:After(0, function()
		refreshTimer = nil
		RefreshAll()
	end)
end

local function RefreshCooldownStates()
	RefreshAll()
end

---------------------------------------------------------------------------
-- Active ICD bookkeeping + ticker (runs only while something is active)
---------------------------------------------------------------------------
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
	local realLive = false
	for btn, e in pairs(shown) do
		if e.real then
			if e.start + e.duration <= now then
				HideButton(btn)
			else
				realLive = true
			end
		end
	end
	if realLive then RefreshAll() end
	if db().text then
		for btn, e in pairs(shown) do
			local cd = overlays[btn]
			if cd then UpdateText(btn, cd, e, now) end
		end
	end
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

local function NoteRealCooldowns()
	if not enabled then return end
	RefreshAll()
	if next(shown) then EnsureTicker() end
end

local function ClearActive()
	wipe(active)
	activeCount = 0
	StopTicker()
	for btn in pairs(shown) do HideButton(btn) end
	wipe(suppressed)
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

---------------------------------------------------------------------------
-- Button discovery
---------------------------------------------------------------------------
local function RegisterActionButton(btn)
	if type(btn) ~= "table" or type(btn.GetObjectType) ~= "function" then return end
	if actionButtons[btn] or gearButtons[btn] then return end
	if actionCount >= MAX_BUTTONS then return end
	actionButtons[btn] = true
	actionCount = actionCount + 1
	CreateOverlay(btn) -- queued until PLAYER_REGEN_ENABLED if protected + in combat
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

local function DiscoverPatterns()
	for _, entry in ipairs(BAR_REGISTRY) do
		if AnyAddonLoaded(entry.addons) then
			for _, p in ipairs(entry.patterns or {}) do
				local fmt, n1, n2 = p[1], p[2], p[3]
				for i = 1, n1 do
					if n2 then
						for j = 1, n2 do RegisterActionButton(_G[strformat(fmt, i, j)]) end
					else
						RegisterActionButton(_G[strformat(fmt, i)])
					end
				end
			end
		end
	end
end

local function OnLABUpdate(event, btn)
	if not enabled or type(btn) ~= "table" then return end
	RegisterActionButton(btn)
	if activeCount > 0 or shown[btn] then UpdateButton(btn) end
end

local function DiscoverLAB()
	if not LibStub then return end
	for _, major in ipairs(LAB_MAJORS) do
		local lab = LibStub(major, true)
		if type(lab) == "table" then
			local reg = lab.buttonRegistry
			if type(reg) ~= "table" and type(lab.GetAllButtons) == "function" then
				local ok, r = pcall(lab.GetAllButtons, lab)
				if ok then reg = r end
			end
			if type(reg) == "table" then
				for k, v in pairs(reg) do RegisterActionButton(type(k) == "table" and k or v) end
			end
			if not labs[lab] and type(lab.RegisterCallback) == "function" then
				pcall(lab.RegisterCallback, LAB_OWNER, "OnButtonCreated", OnLABUpdate)
				pcall(lab.RegisterCallback, LAB_OWNER, "OnButtonUpdate", OnLABUpdate)
				labs[lab] = true
			end
		end
	end
end

-- Generic fallback: one capped EnumerateFrames pass, out of combat only.
local function LooksLikeActionButton(f)
	local ot = f:GetObjectType()
	if ot ~= "CheckButton" and ot ~= "Button" then return false end
	if f.IsForbidden and f:IsForbidden() then return false end
	if not ResolveAction(f) then return false end
	if f._state_action then return true end
	local t = f.GetAttribute and f:GetAttribute("type")
	return t == "action" or (t == nil and type(f.action) == "number")
end

local function GenericScan(force)
	if not enabled then return end
	if _G.InCombatLockdown() then scanDirty = true; return end
	local now = _G.GetTime()
	if not force and now - lastScan < SCAN_MIN_INTERVAL then scanDirty = true; return end
	lastScan = now
	scanDirty = false
	local EnumerateFrames = _G.EnumerateFrames
	if not EnumerateFrames then return end
	local f, n = EnumerateFrames(), 0
	while f and n < SCAN_FRAME_CAP and actionCount < MAX_BUTTONS do
		n = n + 1
		if not actionButtons[f] and not gearButtons[f] then
			local ok, yes = pcall(LooksLikeActionButton, f)
			if ok and yes then RegisterActionButton(f) end
		end
		f = EnumerateFrames(f)
	end
	RequestRefresh()
end

local function ScheduleScan(delay, force)
	if not P or scanTimer then return end
	scanTimer = P:After(delay, function()
		scanTimer = nil
		GenericScan(force)
	end)
end

local function DiscoverAll()
	DiscoverPatterns()
	DiscoverLAB()
end

local watchedAddons = {}
for _, entry in ipairs(BAR_REGISTRY) do
	for _, a in ipairs(entry.addons or {}) do watchedAddons[strlower(a)] = true end
end

---------------------------------------------------------------------------
-- Secure post-hooks (never unhookable: they early-return when disabled)
---------------------------------------------------------------------------
local function InstallHooks()
	if hooksInstalled then return end
	hooksInstalled = true
	if type(_G.ActionButton_Update) == "function" then
		_G.hooksecurefunc("ActionButton_Update", function(btn)
			if not enabled or type(btn) ~= "table" then return end
			if not actionButtons[btn] then RegisterActionButton(btn) end
			UpdateButton(btn)
		end)
	end
	if type(_G.PaperDollItemSlotButton_Update) == "function" then
		_G.hooksecurefunc("PaperDollItemSlotButton_Update", function(btn)
			if not enabled or not gearButtons[btn] then return end
			UpdateButton(btn)
		end)
	end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
-- Mirror TrinketCDs equip-swap ICD onto gear/bar overlays (same rules as Icons.ItemChanged).
-- Force 30 off: always restart full ICD on equip/re-equip (Ctrl+Left force CD).
-- Force 30 on: keep only when remaining > 30s; otherwise start a fresh 30s.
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
		-- Enchant parse needs the item link; it can lag one frame behind the item id.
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
		-- UNIT_INVENTORY_CHANGED has no slot: diff before/after and apply swap ICD.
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
	DiscoverAll()
	ScheduleScan(3, true)
	RequestRefresh()
end

local function OnRegenEnabled()
	if not enabled then return end
	for btn in pairs(pendingCreate) do CreateOverlay(btn) end
	if scanDirty then ScheduleScan(1, true) end
	RequestRefresh()
end

local function OnAddonLoaded(_, _, name)
	if not enabled then return end
	if type(name) == "string" and watchedAddons[strlower(name)] then
		DiscoverAll()
		ScheduleScan(1, true)
	end
end

local function OnMacrosChanged()
	if not enabled then return end
	wipe(macroCache)
	RequestRefresh()
end

local function OnCooldownEvent()
	if not enabled then return end
	NoteRealCooldowns()
end

---------------------------------------------------------------------------
-- Test swipe: 10 s fake ICD on equipped trinkets
---------------------------------------------------------------------------
local function TestSwipe()
	if not enabled then
		if P then P:Print("ICD Tracker is disabled.") end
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
	wipe(macroCache)
	for btn in pairs(shown) do
		local cd = overlays[btn]
		if cd then cd:SetAlpha(db().alpha or 0.8) end
	end
	for btn in pairs(shown) do HideButton(btn) end
	RefreshAll()
end

---------------------------------------------------------------------------
-- Module API
---------------------------------------------------------------------------
function Overlay.Bind(plugin)
	P = plugin
end

function Overlay.OnEnable(plugin)
	P = plugin
	ICD_LIB = LibStub and LibStub("LibInternalCooldowns-1.1", true)
	if not ICD_LIB then
		plugin:Print("LibInternalCooldowns-1.1 not found; gear/bar overlays inactive.")
		return false
	end
	enabled = true
	ICD_LIB.RegisterCallback(CB_OWNER, "InternalCooldowns_Proc", OnProc)
	plugin:RegisterEvent("PLAYER_ENTERING_WORLD", OnEnteringWorld)
	-- Stock 3.3.5: UNIT_INVENTORY_CHANGED (PLAYER_EQUIPMENT_CHANGED is post-WotLK).
	plugin:RegisterEvent("UNIT_INVENTORY_CHANGED", function(_, _, unit)
		if unit == "player" then OnEquipmentChanged() end
	end)
	plugin:RegisterEvent("PLAYER_REGEN_ENABLED", OnRegenEnabled)
	plugin:RegisterEvent("ADDON_LOADED", OnAddonLoaded)
	plugin:RegisterEvent("UPDATE_MACROS", OnMacrosChanged)
	plugin:RegisterEvent("ACTIONBAR_SLOT_CHANGED", RequestRefresh)
	plugin:RegisterEvent("ACTIONBAR_PAGE_CHANGED", RequestRefresh)
	plugin:RegisterEvent("UPDATE_BONUS_ACTIONBAR", RequestRefresh)
	plugin:RegisterEvent("UPDATE_SHAPESHIFT_FORM", RequestRefresh)
	plugin:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN", OnCooldownEvent)
	plugin:RegisterEvent("BAG_UPDATE_COOLDOWN", OnCooldownEvent)
	InstallHooks()
	SetupGearButtons()
	RebuildSlots()
	DiscoverAll()
	ScheduleScan(3, true)
	ImportFromLib()
	NoteRealCooldowns()
	return true
end

function Overlay.OnDisable(plugin)
	enabled = false
	if ICD_LIB then ICD_LIB.UnregisterCallback(CB_OWNER, "InternalCooldowns_Proc") end
	for lab in pairs(labs) do
		if type(lab.UnregisterCallback) == "function" then
			pcall(lab.UnregisterCallback, LAB_OWNER, "OnButtonCreated")
			pcall(lab.UnregisterCallback, LAB_OWNER, "OnButtonUpdate")
		end
	end
	wipe(labs)
	if refreshTimer then refreshTimer:Cancel(); refreshTimer = nil end
	if scanTimer then scanTimer:Cancel(); scanTimer = nil end
	ClearActive()
	for btn, cd in pairs(overlays) do
		cd:Hide()
		UpdateText(btn, cd, nil)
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
	return actionCount, n, ICD_LIB and ICD_LIB.IsListening and ICD_LIB:IsListening()
end
