-- MLO - ICD Tracker / Icons.lua: floating trinket/enchant icon HUD
-- Created by Sorcher @ Icecrown
-- Behaviour adapted from TrinketCDs (Ridepad / fork); MLO UI and settings.
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ICD = ns.ICDTracker or {}
ns.ICDTracker = ICD
local Icons = {}
ICD.Icons = Icons

local _G = _G
local pairs, ipairs, type, tonumber, select, wipe = pairs, ipairs, type, tonumber, select, wipe
local floor = math.floor
local format = string.format
local GetTime = _G.GetTime
local UnitBuff = _G.UnitBuff
local UnitGUID = _G.UnitGUID
local InCombatLockdown = _G.InCombatLockdown
local UnitAffectingCombat = _G.UnitAffectingCombat
local GetInventoryItemID = _G.GetInventoryItemID
local GetInventoryItemLink = _G.GetInventoryItemLink
local GetInventoryItemCooldown = _G.GetInventoryItemCooldown
local GetItemInfo = _G.GetItemInfo
local EquipItemByName = _G.EquipItemByName
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local LibStub = _G.LibStub

local LIB_CB = {}

local DB
local frames = {}
local itemsCache = {}
local pendingItemInfo = {} -- itemID -> true while waiting for item info
local MarkPending -- forward: defined with infoWatcher below
local PRECISION = { [0] = "%d", [1] = "%.1f" }
local TEXT_OVERLAY_LEVEL = 30
local enabled = false
local OmniCC = _G.OmniCC

local function IconsDb()
	local P = ICD.plugin
	return P and P.db and P.db.icons
end

local function SlotCfg(slotID)
	local d = IconsDb()
	return d and d.slots and d.slots[slotID]
end

local function PlayerInCombat()
	return UnitAffectingCombat("player") or UnitGUID("boss1")
end

-- Enchant id from an inventory item link (string key for DB.ENCHANTS).
local function EnchantIdFromLink(link)
	if not link then return nil end
	return link:match("item:%d+:(%d+)")
end

---------------------------------------------------------------------------
-- Item factories
---------------------------------------------------------------------------
local function NewItem(itemID)
	if not itemID then return end
	local _, _, quality, ilvl, _, _, _, _, _, texture = GetItemInfo(itemID)
	if not quality then
		-- Client has not cached the item yet; poll / GET_ITEM_INFO_RECEIVED.
		MarkPending(itemID)
		return
	end
	pendingItemInfo[itemID] = nil
	local item = { ID = itemID, ilvl = ilvl, quality = quality, texture = texture }
	itemsCache[itemID] = item
	return item
end

local function GetBuffIDs(itemID)
	local spellIDs = DB.TRINKET_PROC_MULTIBUFF[itemID]
	if not spellIDs then return end
	local t = {}
	for _, sid in pairs(spellIDs) do t[sid] = true end
	return t
end

local function NewTrinket(itemID)
	local item = NewItem(itemID)
	if not item then return end
	local buffID = DB.TRINKET_PROC_ID[itemID]
	local buffIDs = GetBuffIDs(itemID)
	item.spell_ID = buffID
	item.spell_IDs = buffIDs
	item.stacks_ID = buffID and DB.TRINKET_PROC_STACKS[buffID]
	item.onUse = ICD.IsOnUseItem and ICD.IsOnUseItem(itemID) or false
	if item.onUse then
		-- Use cooldown comes from the game. The buff, if any, is only the on-use effect.
		item.proc_in_DB = buffID ~= nil or buffIDs ~= nil
		item.CD = (DB.TRINKET_ON_USE and DB.TRINKET_ON_USE[itemID]) or 0
	elseif buffID or buffIDs then
		item.proc_in_DB = true
		item.CD = DB.TRINKET_PROC_CD[itemID] or 45
	end
	return item
end

local function NewNotTrinket(itemID, buffID)
	local item = NewItem(itemID)
	if not item then return end
	item.spell_ID = buffID
	item.proc_in_DB = true
	item.CD = (buffID and DB.ENCHANT_PROC_CD[buffID]) or 60
	return item
end

local function SyncSecureSlot(self)
	if not self.secureBtn or InCombatLockdown() then return end
	self.secureBtn:SetAttribute("item", self.slotID)
end

local function CheckOtherRing(self)
	local other = self.slotID == 11 and 12 or 11
	local itemID = GetInventoryItemID("player", other)
	local buffID = DB.ASHEN_RINGS[itemID]
	if buffID then
		self.slotID = other
		SyncSecureSlot(self)
		return itemID, buffID
	end
end

local function GetItemForFrame(self)
	local itemID = GetInventoryItemID("player", self.slotID)
	local item = itemsCache[itemID]
	if self.procType == "enchant" then
		local link = GetInventoryItemLink("player", self.slotID)
		if not link then return end
		local enchID = EnchantIdFromLink(link)
		local buffID = enchID and DB.ENCHANTS[enchID]
		if item and item.spell_ID == buffID then return item end
		if not buffID then
			local _, _, hasCd = GetInventoryItemCooldown("player", self.slotID)
			if hasCd == 0 then return end
		end
		return NewNotTrinket(itemID, buffID)
	elseif item then
		return item
	elseif self.procType == "trinket" then
		return NewTrinket(itemID)
	elseif self.procType == "ring" then
		local buffID = DB.ASHEN_RINGS[itemID]
		if not buffID then itemID, buffID = CheckOtherRing(self) end
		return buffID and NewNotTrinket(itemID, buffID)
	end
end

---------------------------------------------------------------------------
-- Aura helpers (3.3.5 UnitBuff layout)
---------------------------------------------------------------------------
-- Shaman weapon imbues (all ranks). These are 30-minute weapon buffs, not procs.
local IMBUE_SPELLS = {
	[8232] = true, [8235] = true, [10486] = true, [16362] = true, [25505] = true, [58801] = true, [58803] = true, [58804] = true, -- Windfury
	[8024] = true, [8027] = true, [8030] = true, [16339] = true, [16341] = true, [16342] = true, [25489] = true, [58785] = true, [58789] = true, [58790] = true, -- Flametongue
	[8033] = true, [8038] = true, [10456] = true, [16355] = true, [16356] = true, [25500] = true, [58794] = true, [58795] = true, [58796] = true, -- Frostbrand
	[8017] = true, [8018] = true, [8019] = true, [10399] = true, [16314] = true, [16315] = true, [16316] = true, [25479] = true, [25485] = true, -- Rockbiter
	[51730] = true, [51988] = true, [51991] = true, [51992] = true, [51993] = true, [51994] = true, -- Earthliving
}

local function IsWeaponImbue(name, spellID)
	if spellID and IMBUE_SPELLS[spellID] then return true end
	if type(name) ~= "string" then return false end
	local n = string.lower(name)
	return n == "windfury weapon" or n == "flametongue weapon" or n == "frostbrand weapon"
		or n == "rockbiter weapon" or n == "earthliving weapon"
end

local function PlayerBuffAt(index)
	local name, _, _, stacks, _, duration, expirationTime, _, _, _, buffSpellID = UnitBuff("player", index)
	return name, stacks, duration, expirationTime, buffSpellID
end

local function PlayerBuff(spellID)
	local i = 1
	repeat
		local name, stacks, duration, expiration, buffSpellID = PlayerBuffAt(i)
		if buffSpellID == spellID and not IsWeaponImbue(name, buffSpellID) then
			return stacks, duration, expiration, buffSpellID, name
		end
		i = i + 1
	until not buffSpellID
end

local function PlayerBuffMulti(spellIDs)
	local i = 1
	repeat
		local name, stacks, duration, expiration, buffSpellID = PlayerBuffAt(i)
		if spellIDs[buffSpellID] and not IsWeaponImbue(name, buffSpellID) then
			return stacks, duration, expiration, buffSpellID, name
		end
		i = i + 1
	until not buffSpellID
end

local function PlayerBuffStacks(spellID, stacksID)
	local stacksOut, durationOut, expirationOut, mainStacks
	local i = 1
	repeat
		local _, stacks, duration, expiration, buffSpellID = PlayerBuffAt(i)
		if buffSpellID == spellID and not IsWeaponImbue(nil, buffSpellID) then
			durationOut, expirationOut, mainStacks = duration, expiration, stacks
			if stacksOut then return stacksOut, durationOut, expirationOut end
		elseif buffSpellID == stacksID then
			stacksOut = stacks
			if durationOut then return stacksOut, durationOut, expirationOut end
		end
		i = i + 1
	until not buffSpellID
	if durationOut then return mainStacks or 0, durationOut, expirationOut end
end

local function CheckProc(item)
	if item.stacks_ID then
		return PlayerBuffStacks(item.spell_ID, item.stacks_ID)
	elseif item.spell_ID then
		return PlayerBuff(item.spell_ID)
	elseif item.spell_IDs then
		return PlayerBuffMulti(item.spell_IDs)
	end
end

---------------------------------------------------------------------------
-- Frame methods
---------------------------------------------------------------------------
local function ToggleVisibility(self)
	-- Parent Show/Hide is safe in combat; only secure-child CreateFrame/attrs need lockdown.
	local cfg = SlotCfg(self.slotID)
	local d = IconsDb()
	if not cfg or not d then self:Hide(); return end
	if ICD.Controls and ICD.Controls.IsDragUnlock and ICD.Controls.IsDragUnlock() then
		if self.item and cfg.show then self:Show() else self:Hide() end
		return
	end
	if not self.item then self:Hide(); return end
	if (not cfg.show)
		or (d.combatOnly and not PlayerInCombat())
		or (d.hideReady and not self.cooldownEnd) then
		self:Hide()
	else
		self:Show()
	end
end

-- Always create the secure click button when possible (unlike upstream TrinketCDs,
-- which skipped it when "hide ready" was on — that broke Use on click / chicken).
local function EnsureSecureButton(self)
	if self.secureBtn then
		SyncSecureSlot(self)
		return true
	end
	if InCombatLockdown() then
		self.needSecureBtn = true
		return false
	end
	local name = self:GetName() or ("MLOICDIcon" .. tostring(self.slotID))
	local btn = CreateFrame("Button", name .. "Btn", self, "SecureActionButtonTemplate")
	btn:SetAttribute("type1", "item")
	btn:SetAttribute("item", self.slotID)
	btn:SetAllPoints()
	btn:SetScript("OnMouseDown", ICD.Controls.OnMouseDown)
	btn.parent = self
	self.secureBtn = btn
	self.needSecureBtn = nil
	return true
end

local function ToggleSecureButton(self)
	EnsureSecureButton(self)
	if not self.secureBtn then return end
	local d = IconsDb()
	local chicken = ICD.Controls and ICD.Controls.GetChickenId and ICD.Controls.GetChickenId()
	if (d and d.useOnClick and self.isUsable) or (self.item and self.item.ID == chicken) then
		self.secureBtn:Show()
	else
		self.secureBtn:Hide()
	end
end

local function ResetFrame(self)
	ICD.Glow.HideProc(self)
	self.cooldownEnd = nil
	self.cdShown = nil
	self.cdMode = nil
	self.stacksText:SetText("")
	self.texture:SetDesaturated(false)
	self.cooldown:SetReverse(false)
	self.cooldown:SetCooldown(0, 0)
	ToggleVisibility(self)
end

local function ApplyItemCD(self, dur)
	if self.item.applied then return end
	dur = dur or self.item.CD
	self.stacksText:SetText("")
	self.texture:SetDesaturated(true)
	self.cooldown:SetReverse(false)
	self.cooldown:SetCooldown(self.item.cd_start, dur)
	self.cooldownEnd = self.item.cd_start + dur
	self.cdShown = nil
	self.cdMode = nil
	ToggleVisibility(self)
end

local function ItemUsedCheck(self)
	if not self.item then return end
	if ICD.IsOnUseItem then self.isUsable = ICD.IsOnUseItem(self.item.ID) or self.isUsable end
	if not self.isUsable then return end
	local cdStart, cdDur
	if ICD.GetUseCooldown then
		cdStart, cdDur = ICD.GetUseCooldown(self.item.ID, self.slotID)
	else
		cdStart, cdDur = GetInventoryItemCooldown("player", self.slotID)
	end
	if not cdStart or not cdDur or cdDur <= 1.5 then return end
	local chicken = ICD.Controls.GetChickenId()
	if cdDur > 30 then
		self.item.CD = cdDur
		if self.item.ID == chicken and self.itemIdBeforeSwap and GetTime() - cdStart < 5 then
			EquipItemByName(self.itemIdBeforeSwap, self.slotID)
		end
	end
	self.item.cd_start = cdStart
	self.item.cd_end = cdStart + cdDur
	ApplyItemCD(self, cdDur)
end

local function ItemBuffApplied(self, duration, expirationTime, procSpellID)
	local cdStart = expirationTime - duration
	local item = self.item
	item.applied = true
	if not item.cd_start or cdStart > item.cd_start then
		item.cd_start = cdStart
		item.cd_end = self.noSwapCd and expirationTime or (cdStart + item.CD)
	end
	-- Always record the buff end. A combat-log ICD may already have set cd_start
	-- for this same proc; leaving buff_end nil retriggers the swipe on every aura.
	item.buff_end = expirationTime
	self.texture:SetDesaturated(false)
	self.cooldown:SetReverse(true)
	self.cooldown:SetCooldown(cdStart, duration)
	self.cooldownEnd = expirationTime
	self.cdShown = nil
	self.cdMode = nil
	self.lastProcSpell = procSpellID
	ToggleVisibility(self)
	ICD.Glow.ShowProc(self, procSpellID)
end

local function ItemBuffFaded(self)
	self.item.applied = false
	ICD.Glow.HideProc(self)
	if self.noSwapCd then
		ResetFrame(self)
	elseif self.isUsable then
		ItemUsedCheck(self)
	else
		ApplyItemCD(self)
	end
end

local function AuraCheck(self, swapped)
	if not self.item then return end
	local stacks, duration, expiration, procSpellID, buffName = CheckProc(self.item)
	-- Weapon enchants often sit on the player as a duration-0 aura the whole
	-- time the weapon is equipped. That is not the proc. A real proc has a timer.
	-- Shaman imbues (Windfury and the rest) last 30 minutes; weapon procs do not.
	local weaponSlot = self.slotID == 16 or self.slotID == 17
	if self.procType == "enchant" and duration == 0 then
		duration = nil
	end
	if weaponSlot and (IsWeaponImbue(buffName, procSpellID) or (duration and duration > 60)) then
		duration = nil
	end
	if duration == 0 then
		self.item.applied = true
		self.stacksText:SetText(stacks or "")
		self.lastProcSpell = procSpellID
		ICD.Glow.ShowProc(self, procSpellID)
	elseif duration then
		if stacks and stacks ~= 0 then self.stacksText:SetText(stacks) end
		if swapped or expiration ~= self.item.buff_end then
			ItemBuffApplied(self, duration, expiration, procSpellID)
		else
			self.lastProcSpell = procSpellID
			ICD.Glow.ShowProc(self, procSpellID)
		end
	elseif self.item.applied then
		ItemBuffFaded(self)
	end
end

local function OnUpdateCD(self)
	if self.item and self.item.cd_end and GetTime() > self.item.cd_end then
		self.item.cd_end = nil
		self.cooldownEnd = nil
		self.cdShown = nil
		self.cdMode = nil
		self.texture:SetDesaturated(false)
		local d = IconsDb()
		if d and d.hideReady then self:Hide() end
	end
end

-- Echoes of Light (Althor's Abacus) and other instant procs never buff the player,
-- so UNIT_AURA never starts the ICD. The combat log does. Buff procs still go
-- through AuraCheck so the icon shows the buff first, then the remaining ICD.
local function StartProcICD(self, start, duration)
	local item = self.item
	if not item or self.noSwapCd or self.isUsable or not item.proc_in_DB then return end
	if item.applied then return end
	local cd = item.CD
	if not cd or cd <= 0 then cd = duration end
	if not cd or cd <= 0 or type(start) ~= "number" then return end
	item.cd_start = start
	item.cd_end = start + cd
	ApplyItemCD(self, cd)
end

local function OnLibProc(_, itemID, _, start, duration)
	if not enabled or type(itemID) ~= "number" then return end
	for _, frame in pairs(frames) do
		local item = frame.item
		if item and item.ID == itemID then
			local _, dur = CheckProc(item)
			if dur then
				AuraCheck(frame)
			else
				StartProcICD(frame, start, duration)
			end
		end
	end
end

local function UnregisterLib()
	local lib = LibStub and LibStub("LibInternalCooldowns-1.1", true)
	if lib then lib.UnregisterCallback(LIB_CB, "InternalCooldowns_Proc") end
end

local function RegisterLib()
	local lib = LibStub and LibStub("LibInternalCooldowns-1.1", true)
	if not lib then return end
	lib.RegisterCallback(LIB_CB, "InternalCooldowns_Proc", OnLibProc)
end

local function RestoreCachedCD(self)
	local item = self.item
	if not item or item.applied then return false end
	local now = GetTime()
	if item.cd_end and item.cd_start and item.cd_end > now then
		ApplyItemCD(self, item.cd_end - item.cd_start)
		return true
	end
	return false
end

-- Equip / re-equip ICD (TrinketCDs ItemChanged).
-- Ctrl+Left "re-equip to force CD" relies on this: with Force 30 off, always
-- restart the full ICD even if a timer was already running; with Force 30 on,
-- keep remaining only when it is still above 30s, otherwise start a fresh 30s.
local function ItemChanged(self)
	if not self.item or self.noSwapCd or self.isUsable or not self.item.proc_in_DB then return end
	local now = GetTime()
	local fullCd = self.item.CD
	if not fullCd or fullCd <= 0 then
		fullCd = ICD.GetEquipSwapCD and ICD.GetEquipSwapCD(self.slotID, self.item.ID)
	end
	if not fullCd or fullCd <= 0 then return end
	local d = IconsDb()
	if not (d and d.force30) then
		self.item.cd_start = now
		self.item.cd_end = now + fullCd
		ApplyItemCD(self, fullCd)
	elseif self.item.cd_end and (self.item.cd_end - now) > 30 then
		ApplyItemCD(self, self.item.cd_end - (self.item.cd_start or (self.item.cd_end - 30)))
	else
		self.item.cd_start = now
		self.item.cd_end = now + 30
		ApplyItemCD(self, 30)
	end
end

local function ItemUpdate(self)
	local oldID = self.item and self.item.ID
	local chicken = ICD.Controls.GetChickenId()
	if oldID and oldID ~= chicken then self.itemIdBeforeSwap = oldID end
	local item = GetItemForFrame(self)
	if item and item == self.item then return end
	self.item = item
	if not item then self:Hide(); return end
	self.texture:SetTexture(item.texture)
	self.ilvlText:SetText(item.ilvl or "")
	local rgb = DB.ITEM_QUALITY[item.quality] or DB.ITEM_QUALITY[1]
	self.ilvlText:SetTextColor(rgb())
	local _, _, usable = GetInventoryItemCooldown("player", self.slotID)
	self.isUsable = (ICD.IsOnUseItem and ICD.IsOnUseItem(item.ID)) or usable == 1
	-- A zero ICD means the proc has no internal cooldown. On-use items still tick their use cooldown.
	self.noSwapCd = (not self.isUsable) and item.CD == 0
	self:SetScript("OnUpdate", (self.isUsable or item.CD ~= 0) and OnUpdateCD or nil)
	ResetFrame(self)
	AuraCheck(self, true)
	ItemUsedCheck(self)
	if not self.item.applied then RestoreCachedCD(self) end
	ToggleSecureButton(self)
end

local function SetFont(fs, iconSize, pct, fontFile)
	if not fs then return end
	local size = floor(iconSize / 100 * pct + 1)
	local ok = fs:SetFont(fontFile, size, "OUTLINE")
	if ok ~= 1 and ok ~= true then
		fs:SetFont(ICD.DEFAULT_FONT, size, "OUTLINE")
	end
end

local function RedrawFrame(self)
	local cfg = SlotCfg(self.slotID)
	local d = IconsDb()
	if not cfg or not d then return end
	local zoom = (cfg.zoom or 0) / 100
	local mooz = 1 - zoom
	self.texture:SetTexCoord(zoom, zoom, zoom, mooz, mooz, zoom, mooz, mooz)
	local margin = cfg.border or 0
	self.border:SetPoint("TOPLEFT", self, -margin, margin)
	self.border:SetPoint("BOTTOMRIGHT", self, margin, -margin)
	self.border:SetBackdrop({ edgeFile = ICD.BORDER, edgeSize = cfg.edge or 10 })
	self.border:SetBackdropBorderColor(0, 0, 0, 1)
	if cfg.showIlvl then self.ilvlText:Show() else self.ilvlText:Hide() end
	local iconSize = cfg.size or 44
	local stacksPos = d.stacksBottom and -1 or 1
	self.stacksText:ClearAllPoints()
	self.stacksText:SetPoint("CENTER", 0, iconSize / 2 * stacksPos)
	local font = d.fontFile or ICD.DEFAULT_FONT
	SetFont(self.stacksText, iconSize, cfg.stacksSize or 50, font)
	SetFont(self.ilvlText, iconSize, cfg.ilvlSize or 25, font)
	SetFont(self.cdText, iconSize, cfg.cdSize or 40, font)
	if not InCombatLockdown() then
		self:SetWidth(iconSize); self:SetHeight(iconSize)
		self:ClearAllPoints()
		self:SetPoint("CENTER", UIParent, "CENTER", cfg.x or 0, cfg.y or 0)
		if self.textOverlay then
			self.textOverlay:SetFrameLevel(self:GetFrameLevel() + TEXT_OVERLAY_LEVEL)
		end
		ICD.Glow.OnResize(self)
		ToggleSecureButton(self)
	end
	ToggleVisibility(self)
end

local function SafeRegisterEvent(frame, event)
	return pcall(frame.RegisterEvent, frame, event)
end

local function RegisterFrameEvents(self)
	self:RegisterEvent("BAG_UPDATE_COOLDOWN")
	self:RegisterEvent("ITEM_UNLOCKED")
	self:RegisterEvent("MODIFIER_STATE_CHANGED")
	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	-- PLAYER_EQUIPMENT_CHANGED is post-WotLK (some private servers add it).
	if not SafeRegisterEvent(self, "PLAYER_EQUIPMENT_CHANGED") then
		SafeRegisterEvent(self, "UNIT_INVENTORY_CHANGED")
	end
	self:RegisterEvent("PLAYER_REGEN_DISABLED")
	self:RegisterEvent("PLAYER_REGEN_ENABLED")
	self:RegisterEvent("UNIT_AURA")
	self:RegisterEvent("UNIT_NAME_UPDATE")
	self:RegisterEvent("ARENA_TEAM_ROSTER_UPDATE")
end

local function OnEvent(self, event, arg1, arg2)
	if not enabled then return end
	if event == "MODIFIER_STATE_CHANGED" then
		if InCombatLockdown() then return end
		if ICD.Controls.IsDragUnlock() then return end
		self:EnableMouse(arg2 == 1)
	elseif event == "UNIT_AURA" then
		if arg1 ~= "player" then return end
		AuraCheck(self)
	elseif event == "ARENA_TEAM_ROSTER_UPDATE" then
		ResetFrame(self)
	elseif event == "BAG_UPDATE_COOLDOWN" then
		if self.item and ICD.IsOnUseItem then
			self.isUsable = ICD.IsOnUseItem(self.item.ID) or self.isUsable
		end
		ItemUsedCheck(self)
	elseif event == "PLAYER_REGEN_DISABLED" then
		ToggleVisibility(self)
		self:UnregisterEvent("MODIFIER_STATE_CHANGED")
	elseif event == "PLAYER_REGEN_ENABLED" then
		if self.needSecureBtn then EnsureSecureButton(self) end
		ToggleSecureButton(self)
		ToggleVisibility(self)
		self:RegisterEvent("MODIFIER_STATE_CHANGED")
	elseif event == "ITEM_UNLOCKED" then
		if self.swapBackItemId then
			EquipItemByName(self.swapBackItemId, self.slotID)
		end
	elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "UNIT_INVENTORY_CHANGED" then
		if event == "UNIT_INVENTORY_CHANGED" and arg1 ~= "player" then return end
		if event == "PLAYER_EQUIPMENT_CHANGED" and DB.ITEM_GROUP[arg1] ~= self.itemGroup then return end
		if self.swapBackItemId == GetInventoryItemID("player", self.slotID) then
			self.swapBackItemId = nil
		end
		local oldItem, oldSlot = self.item, self.slotID
		ItemUpdate(self)
		if oldItem == self.item and oldSlot == self.slotID then return end
		ItemChanged(self)
	elseif event == "PLAYER_ENTERING_WORLD" then
		if not self.item then ItemUpdate(self) end
	elseif event == "UNIT_NAME_UPDATE" then
		if arg1 ~= "player" then return end
		if not self.item then ItemUpdate(self) end
		ItemChanged(self)
	end
end

local function CreateItemFrame(slotID)
	local name = "MLOICDIcon" .. slotID
	local self = CreateFrame("Frame", name, UIParent)
	self.slotID = slotID
	self.itemGroup = DB.ITEM_GROUP[slotID]
	self.procType = DB.ITEM_PROC_TYPES[slotID]
	self.GetSlotCfg = function() return SlotCfg(self.slotID) end

	self.texture = self:CreateTexture(nil, "OVERLAY")
	self.texture:SetAllPoints()
	self.texture:SetTexture("Interface\\Icons\\Trade_Engineering")

	self.border = CreateFrame("Frame", nil, self)
	self.border:SetFrameStrata("MEDIUM")

	self.cooldown = CreateFrame("Cooldown", nil, self, "CooldownFrameTemplate")
	self.cooldown:SetAllPoints()
	if self.cooldown.SetEdgeScale then self.cooldown:SetEdgeScale(0) end

	EnsureSecureButton(self)

	if not OmniCC then
		self.cdText = self.cooldown:CreateFontString(nil, "OVERLAY")
		self.cdText:SetShadowColor(0, 0, 0, 1)
		self.cdText:SetShadowOffset(1, -1)
		self.cdText:SetPoint("CENTER")
		self.cooldown:SetScript("OnUpdate", function()
			if not self.cooldownEnd then return end
			local diff = self.cooldownEnd - GetTime()
			local dd = IconsDb()
			local decimals = dd and dd.showDecimals and 1 or 0
			local mode, key
			if diff > 100 then
				mode = 2
				key = floor(diff / 60)
			elseif diff < 0.1 then
				self.cooldownEnd = nil
				self.cdShown = nil
				self.cdMode = nil
				self.cdText:SetText("")
				return
			elseif decimals == 1 then
				mode = 1
				key = floor(diff * 10 + 0.5)
			else
				mode = 0
				key = floor(diff)
			end
			if self.cdMode == mode and self.cdShown == key then return end
			self.cdMode = mode
			self.cdShown = key
			if mode == 2 then
				self.cdText:SetFormattedText("%dm", key)
			else
				self.cdText:SetFormattedText(PRECISION[decimals], diff)
			end
		end)
	end

	self.textOverlay = CreateFrame("Frame", nil, self)
	self.textOverlay:SetAllPoints()
	self.textOverlay:SetFrameLevel(self:GetFrameLevel() + TEXT_OVERLAY_LEVEL)
	self.stacksText = self.textOverlay:CreateFontString(nil, "OVERLAY")
	self.stacksText:SetShadowColor(0, 0, 0, 1)
	self.stacksText:SetShadowOffset(1, -1)
	self.stacksText:SetWidth(44)
	self.ilvlText = self.textOverlay:CreateFontString(nil, "OVERLAY")
	self.ilvlText:SetShadowColor(0, 0, 0, 1)
	self.ilvlText:SetShadowOffset(1, -1)
	self.ilvlText:SetPoint("BOTTOMRIGHT", 0, 2)

	RegisterFrameEvents(self)
	self:SetScript("OnEvent", OnEvent)
	self:SetScript("OnMouseDown", ICD.Controls.OnMouseDown)
	self:EnableMouse(false)

	ICD.Controls.SetupDrag(self)
	RedrawFrame(self)
	return self
end

---------------------------------------------------------------------------
-- Finish icons that failed while the item was uncached.
-- Prefer GET_ITEM_INFO_RECEIVED when present; otherwise poll briefly.
---------------------------------------------------------------------------
local infoWatcher = CreateFrame("Frame")
infoWatcher:Hide()
local pendingPoll = 0

local function FinishPendingItem(itemID)
	itemID = tonumber(itemID)
	if not itemID or not pendingItemInfo[itemID] then return end
	if not GetItemInfo(itemID) then return end
	pendingItemInfo[itemID] = nil
	if not enabled then return end
	for _, frame in pairs(frames) do
		if GetInventoryItemID("player", frame.slotID) == itemID then
			ItemUpdate(frame)
			RedrawFrame(frame)
		end
	end
end

local function EnsurePendingPoll()
	if infoWatcher:IsShown() then return end
	pendingPoll = 0
	infoWatcher:Show()
end

infoWatcher:SetScript("OnUpdate", function(self, elapsed)
	if not next(pendingItemInfo) then
		self:Hide()
		return
	end
	pendingPoll = pendingPoll + elapsed
	if pendingPoll < 0.2 then return end
	pendingPoll = 0
	local pending = {}
	for id in pairs(pendingItemInfo) do pending[#pending + 1] = id end
	for i = 1, #pending do FinishPendingItem(pending[i]) end
	if not next(pendingItemInfo) then self:Hide() end
end)

if pcall(infoWatcher.RegisterEvent, infoWatcher, "GET_ITEM_INFO_RECEIVED") then
	infoWatcher:SetScript("OnEvent", function(_, _, itemID)
		FinishPendingItem(itemID)
	end)
end

MarkPending = function(itemID)
	pendingItemInfo[itemID] = true
	EnsurePendingPoll()
end

---------------------------------------------------------------------------
-- Module API
---------------------------------------------------------------------------
function Icons.ApplyDragMode(unlock)
	for _, frame in pairs(frames) do
		local cfg = SlotCfg(frame.slotID)
		if unlock then
			if frame.item and cfg and cfg.show then
				frame:EnableMouse(true)
				frame:Show()
				if not frame.dragHl then
					frame.dragHl = frame:CreateTexture(nil, "HIGHLIGHT")
					frame.dragHl:SetAllPoints()
					frame.dragHl:SetTexture(1, 1, 0, 0.3)
				end
				frame.dragHl:Show()
			else
				frame:EnableMouse(false)
				frame:Hide()
			end
		else
			frame:EnableMouse(false)
			if frame.dragHl then frame.dragHl:Hide() end
			ToggleVisibility(frame)
		end
	end
end

function Icons.RedrawAll()
	for _, frame in pairs(frames) do
		RedrawFrame(frame)
		AuraCheck(frame, true)
	end
end

function Icons.ApplySettings()
	if not enabled then return end
	Icons.RedrawAll()
end

function Icons.OnEnable(plugin)
	DB = ICD.Data
	if not DB then return end
	local d = IconsDb()
	if not d or not d.enabled then
		enabled = false
		UnregisterLib()
		for _, frame in pairs(frames) do
			ICD.Glow.Stop(frame)
			frame:Hide()
		end
		return
	end
	enabled = true
	RegisterLib()
	OmniCC = _G.OmniCC
	for _, slotID in ipairs(ICD.SORTED_SLOTS) do
		local frame = frames[slotID]
		if not frame then
			local ok, f = pcall(CreateItemFrame, slotID)
			if ok and f then
				frames[slotID] = f
				frame = f
			else
				if ICD.plugin then
					ICD.plugin:Print("icon slot " .. tostring(slotID) .. " failed: " .. tostring(f))
				end
			end
		else
			RegisterFrameEvents(frame)
			frame:SetScript("OnEvent", OnEvent)
		end
		if frame then
			pcall(ItemUpdate, frame)
			pcall(RedrawFrame, frame)
		end
	end
end

function Icons.OnDisable()
	enabled = false
	UnregisterLib()
	wipe(pendingItemInfo)
	if ICD.Controls then ICD.Controls.dragUnlock = false end
	for _, frame in pairs(frames) do
		ICD.Glow.Stop(frame)
		frame:Hide()
		frame:UnregisterAllEvents()
		frame:SetScript("OnUpdate", nil)
	end
end

function Icons.EnsureEnabled()
	if not ICD.plugin or not ICD.plugin.IsRunning or not ICD.plugin:IsRunning() then
		Icons.OnDisable()
		return
	end
	local d = IconsDb()
	if d and d.enabled then
		Icons.OnEnable(ICD.plugin)
	else
		Icons.OnDisable()
	end
end

function Icons.GetFrameCount()
	local n = 0
	for _ in pairs(frames) do n = n + 1 end
	return n
end
