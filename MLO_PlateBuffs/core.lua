-- MLO PlateBuffs runtime
-- Created by Sorcher @ Icecrown
local folder, core = ...

core.running = false

local LibNameplates = LibStub("LibNameplates-1.0", true)
if not LibNameplates then
	error("MLO_PlateBuffs requires LibNameplates-1.0.")
	return
end
core.LibNameplates = LibNameplates
core.hasModernEngine = LibNameplates.hasModernEngine
local hasModernEngine = core.hasModernEngine

local LSM = LibStub("LibSharedMedia-3.0", true)
if not LSM then
	error("MLO_PlateBuffs requires LibSharedMedia-3.0.")
	return
end
core.LSM = LSM

core.db = { profile = {} }
local db
local P

local pairs = pairs
local UnitExists = UnitExists
local UnitIsUnit = UnitIsUnit
local table_getn = table.getn
local string_sub = string.sub

core.buffFrames = {}
core.guidBuffs = {}
core.nametoGUIDs = {}
core.buffBars = {}
core.iconTestMode = false

local buffBars = core.buffBars
local guidBuffs = core.guidBuffs
local nametoGUIDs = core.nametoGUIDs
local buffFrames = core.buffFrames
local totems = core.totems

local function GetPlateName(plate) return LibNameplates:GetName(plate) end
local function GetPlateType(plate) return LibNameplates:GetType(plate) end
local function IsPlateInCombat(plate) return LibNameplates:IsInCombat(plate) end
local function GetPlateThreat(plate) return LibNameplates:GetThreatSituation(plate) end
local function GetPlateReaction(plate) return LibNameplates:GetReaction(plate) end
local function GetPlateGUID(plate) return LibNameplates:GetGUID(plate) end
local function PlateIsBoss(plate) return LibNameplates:IsBoss(plate) end
local function PlateIsElite(plate) return LibNameplates:IsElite(plate) end
local function GetPlateByGUID(guid) return LibNameplates:GetNameplateByGUID(guid) end
local function GetPlateByName(name, maxhp, filter) return LibNameplates:GetNameplateByName(name, maxhp, filter) end
local function IsTargetPlate(plate) return LibNameplates:IsTarget(plate) end
local function IteratePlates(preferFake) return LibNameplates:IteratePlates(preferFake) end
core.GetPlateName = GetPlateName
core.GetPlateType = GetPlateType
core.IsPlateInCombat = IsPlateInCombat
core.GetPlateThreat = GetPlateThreat
core.GetPlateReaction = GetPlateReaction
core.GetPlateGUID = GetPlateGUID
core.PlateIsBoss = PlateIsBoss
core.PlateIsElite = PlateIsElite
core.GetPlateByGUID = GetPlateByGUID
core.GetPlateByName = GetPlateByName
core.IsTargetPlate = IsTargetPlate
core.IteratePlates = IteratePlates

function core:Profile()
	return self.db and self.db.profile
end

local function FillDefaults(settings)
	local defs = core.defaultSettings and core.defaultSettings.profile
	local MLO = _G.MLO
	local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
	local copy = ns and ns.Util and ns.Util.CopyDefaults
	if type(settings) ~= "table" or type(defs) ~= "table" or type(copy) ~= "function" then return end
	copy(settings, defs)
end

function core:BindProfile(settings)
	if type(settings) ~= "table" then settings = {} end
	FillDefaults(settings)
	self.db = self.db or {}
	self.db.profile = settings
	db = self.db
	P = settings
	if type(P.spellOpts) ~= "table" then P.spellOpts = {} end
	if type(P.ignoreDefaultSpell) ~= "table" then P.ignoreDefaultSpell = {} end
	self:RestoreDisabledDefaults()
end

function core:IsEnabled()
	return self.running and true or false
end

function core:RegisterEvent(event)
	local plugin = self.plugin
	if not plugin or not plugin.RegisterEvent then return end
	plugin:RegisterEvent(event, function(_, ev, ...)
		local fn = core[ev]
		if type(fn) == "function" then fn(core, ev, ...) end
	end)
end

local regEvents = {
	"PLAYER_TARGET_CHANGED",
	"UPDATE_MOUSEOVER_UNIT",
	"UNIT_AURA",
	"UNIT_TARGET",
	"PLAYER_ENTERING_WORLD",
}

local skipOnModernEngine = {
	["PLAYER_TARGET_CHANGED"] = true,
	["UPDATE_MOUSEOVER_UNIT"] = true,
	["UNIT_TARGET"] = true,
}

function core:OnEnable()
	db = self.db
	P = db.profile

	for i = 1, #regEvents do
		local event = regEvents[i]
		if not (hasModernEngine and skipOnModernEngine[event]) then
			self:RegisterEvent(event)
		end
	end

	LibNameplates.RegisterCallback(self, "LibNameplates_NewNameplate")
	LibNameplates.RegisterCallback(self, "LibNameplates_FoundGUID")
	LibNameplates.RegisterCallback(self, "LibNameplates_RecycleNameplate")
	LibNameplates.RegisterCallback(self, "LibNameplates_TargetNameplate")

	if P.playerCombatWithOnly == true or P.npcCombatWithOnly == true then
		LibNameplates.RegisterCallback(self, "LibNameplates_CombatChange")
		LibNameplates.RegisterCallback(self, "LibNameplates_ThreatChange")
	end

	for plate, bars in pairs(buffBars) do
		for i = 1, table_getn(bars) do
			bars[i]:Show()
		end
	end
end

function core:OnDisable()
	LibNameplates.UnregisterAllCallbacks(self)
	for plate, bars in pairs(buffBars) do
		for i = 1, table_getn(bars) do
			bars[i]:Hide()
		end
		if plate.PB_parentFrame then
			plate.PB_parentFrame:Hide()
		end
	end
end

function core:Start()
	if self.plugin and self.plugin.db then
		self:BindProfile(self.plugin.db)
	end
	self.running = true
	self:OnEnable()
end

function core:Stop()
	self.running = false
	self:OnDisable()
end

function core:OnProfileChanged()
	if not self.running then
		if self.plugin and self.plugin.db then self:BindProfile(self.plugin.db) end
		return
	end
	self:Stop()
	self:Start()
end

function core:HidePlateSpells(plate)
	if buffFrames[plate] then
		for i = 1, table_getn(buffFrames[plate]) do
			buffFrames[plate][i]:Hide()
		end
	end
	if plate and plate.PB_parentFrame then
		plate.PB_parentFrame:Hide()
	end
end

function core:ShouldAddBuffs(plate)
	if not P then return false end
	if P.targetOnly and not IsTargetPlate(plate) then
		return false
	end

	if P.blacklistTotems and totems[GetPlateName(plate)] then
		return false
	end

	local plateType = GetPlateType(plate)
	if (P.abovePlayers == true and plateType == "PLAYER") or (P.aboveNPC == true and plateType == "NPC") then
		if plateType == "PLAYER" and P.playerCombatWithOnly == true and (not IsPlateInCombat(plate)) then
			return false
		end

		if plateType == "NPC" and P.npcCombatWithOnly == true and (not IsPlateInCombat(plate) and GetPlateThreat(plate) == "LOW") then
			return false
		end

		local plateReaction = GetPlateReaction(plate)
		if P.aboveFriendly == true and plateReaction == "FRIENDLY" then
			return true
		elseif P.aboveNeutral == true and plateReaction == "NEUTRAL" then
			return true
		elseif P.aboveHostile == true and plateReaction == "HOSTILE" then
			return true
		end
	end

	return false
end

function core:AddOurStuffToPlate(plate)
	local GUID = GetPlateGUID(plate)
	if GUID then
		self:RemoveOldSpells(GUID)
		self:AddBuffsToPlate(plate, GUID)
		return
	end

	local plateName = GetPlateName(plate) or "UNKNOWN"
	if P.saveNameToGUID == true and nametoGUIDs[plateName] and (GetPlateType(plate) == "PLAYER" or PlateIsBoss(plate)) then
		self:RemoveOldSpells(nametoGUIDs[plateName])
		self:AddBuffsToPlate(plate, nametoGUIDs[plateName])
	elseif P.unknownSpellDataIcon == true then
		self:AddUnknownIcon(plate)
	end
end

function core:UNIT_AURA(event, unitID)
	if P.targetOnly then
		if unitID == "target" and LibNameplates:GetTargetNameplate() then
			self:CollectUnitInfo("target")
		end
		return
	end
	if hasModernEngine and string_sub(unitID, 1, 9) ~= "nameplate" then return end
	if UnitExists(unitID) then
		self:CollectUnitInfo(unitID)
	end
end

function core:UNIT_TARGET(event, unitID)
	if P.targetOnly then return end
	if not UnitIsUnit(unitID, "player") then
		local unitTargetID = unitID .. "target"
		if UnitExists(unitTargetID) then
			self:CollectUnitInfo(unitTargetID)
		end
	end
end

function core:PLAYER_TARGET_CHANGED(event, ...)
	if P.targetOnly then return end
	if UnitExists("target") then
		self:CollectUnitInfo("target")
	end
end

function core:UPDATE_MOUSEOVER_UNIT(event, ...)
	if P.targetOnly then return end
	if UnitExists("mouseover") then
		self:CollectUnitInfo("mouseover")
	end
end

function core:LibNameplates_NewNameplate(event, plate)
	if self:ShouldAddBuffs(plate) == true then
		self:AddOurStuffToPlate(plate)
	end
end

function core:LibNameplates_FoundGUID(event, plate, GUID, unitID)
	if P.targetOnly then return end
	if hasModernEngine then
		self:RemoveOldSpells(GUID)
		self:CollectUnitInfo(unitID)
		if not self:ShouldAddBuffs(plate) then
			self:HidePlateSpells(plate)
		end
	elseif self:ShouldAddBuffs(plate) == true then
		if not guidBuffs[GUID] then
			self:CollectUnitInfo(unitID)
		end
		self:RemoveOldSpells(GUID)
		self:AddBuffsToPlate(plate, GUID)
	end
end

function core:LibNameplates_RecycleNameplate(event, plate)
	self:HidePlateSpells(plate)
end

function core:LibNameplates_TargetNameplate(event, plate)
	if P.targetOnly then
		if plate then
			self:CollectUnitInfo("target")
		end
		self:UpdateAllPlates()
	end
end

function core:LibNameplates_CombatChange(event, plate, inCombat)
	if self:ShouldAddBuffs(plate) == true then
		self:AddOurStuffToPlate(plate)
	else
		self:HidePlateSpells(plate)
	end
end

function core:LibNameplates_ThreatChange(event, plate, threatSit)
	if self:ShouldAddBuffs(plate) == true then
		self:AddOurStuffToPlate(plate)
	else
		self:HidePlateSpells(plate)
	end
end

local function SpellIDFromLink(link)
	if type(link) ~= "string" then return nil end
	return tonumber(link:match("spell:(%d+)"))
end

function core:LookupSpell(text)
	if type(text) ~= "string" then
		if type(text) == "number" then text = tostring(text) else return nil end
	end
	text = text:match("^%s*(.-)%s*$") or ""
	if text == "" then return nil end

	local asNum = tonumber(text)
	if asNum then
		local spellID = math.floor(asNum)
		if spellID < 1 or spellID ~= asNum then return nil end
		local spellName = GetSpellInfo(spellID)
		if spellName then return spellName, spellID end
		return nil
	end

	local linkID = SpellIDFromLink(text) or (GetSpellLink and SpellIDFromLink(GetSpellLink(text)))
	if linkID then
		local spellName = GetSpellInfo(linkID)
		if spellName then return spellName, linkID end
	end

	local spellName = GetSpellInfo(text)
	if not spellName then return nil end
	local spellID = GetSpellLink and SpellIDFromLink(GetSpellLink(spellName))
	return spellName, spellID
end

function core:PruneInvalidSpells()
	if not P or type(P.spellOpts) ~= "table" then return end
	if type(P.ignoreDefaultSpell) ~= "table" then P.ignoreDefaultSpell = {} end
	local name, data
	for name, data in pairs(P.spellOpts) do
		local spellID = type(data) == "table" and data.spellID or nil
		local ok = false
		if type(spellID) == "number" and GetSpellInfo(spellID) then
			ok = true
		elseif type(name) == "string" and GetSpellInfo(name) then
			ok = true
		end
		if not ok then
			P.spellOpts[name] = nil
			P.ignoreDefaultSpell[name] = nil
		end
	end
end

function core:RestoreDisabledDefaults()
	if not P then return end
	local defs = self.defaultSettings and self.defaultSettings.profile and self.defaultSettings.profile.spellOpts
	if type(defs) ~= "table" then return end
	if type(P.spellOpts) ~= "table" then P.spellOpts = {} end
	if type(P.ignoreDefaultSpell) ~= "table" then P.ignoreDefaultSpell = {} end
	local name, ignored
	for name, ignored in pairs(P.ignoreDefaultSpell) do
		if ignored and not P.spellOpts[name] and type(defs[name]) == "table" then
			local d = defs[name]
			P.spellOpts[name] = {
				spellID = d.spellID,
				increase = d.increase,
				show = d.show,
				grabid = d.grabid,
			}
		end
	end
end

function core:IsSpellEnabled(spellName)
	if not P or type(P.spellOpts) ~= "table" or not P.spellOpts[spellName] then return false end
	return not (P.ignoreDefaultSpell and P.ignoreDefaultSpell[spellName])
end

function core:SetSpellEnabled(spellName, on)
	if not P or type(P.spellOpts) ~= "table" or not P.spellOpts[spellName] then return false end
	if type(P.ignoreDefaultSpell) ~= "table" then P.ignoreDefaultSpell = {} end
	if on then
		P.ignoreDefaultSpell[spellName] = nil
	else
		P.ignoreDefaultSpell[spellName] = true
	end
	if self.SpellsChanged then self:SpellsChanged() end
	return true
end

function core:HaveSpellOpts(spellName, spellID)
	if not P or not P.spellOpts then return false end
	if type(P.ignoreDefaultSpell) ~= "table" then P.ignoreDefaultSpell = {} end
	if not P.ignoreDefaultSpell[spellName] and P.spellOpts[spellName] then
		if P.spellOpts[spellName].grabid then
			if P.spellOpts[spellName].spellID == spellID then
				return P.spellOpts[spellName]
			else
				return false
			end
		else
			return P.spellOpts[spellName]
		end
	end
	return false
end

function core:AddNewSpell(spellName, spellID)
	if not P then return false end
	local lookedName, lookedID = self:LookupSpell(spellID or spellName)
	if not lookedName and spellName then
		lookedName, lookedID = self:LookupSpell(spellName)
	end
	if not lookedName then return false end
	spellName = lookedName
	if lookedID then spellID = lookedID end
	if type(P.spellOpts) ~= "table" then P.spellOpts = {} end
	if type(P.ignoreDefaultSpell) ~= "table" then P.ignoreDefaultSpell = {} end
	P.ignoreDefaultSpell[spellName] = nil
	local cur = P.spellOpts[spellName]
	if not cur then
		P.spellOpts[spellName] = { show = 1, spellID = spellID, increase = P.increase or 1 }
	elseif spellID and type(cur.spellID) ~= "number" then
		cur.spellID = spellID
	end
	if self.SpellsChanged then self:SpellsChanged() end
	return true
end

function core:RemoveSpell(spellName)
	self:SetSpellEnabled(spellName, false)
end

function core:UpdatePlateByGUID(GUID)
	local plate = GetPlateByGUID(GUID)
	if plate then
		if self:ShouldAddBuffs(plate) == true then
			self:AddBuffsToPlate(plate, GUID)
		end
		return true
	end
	return false
end

local function IsPlayerOrBossPlate(plate)
	return GetPlateType(plate) == "PLAYER" or PlateIsBoss(plate)
end

function core:UpdatePlateByName(name, maxhp)
	local GUID = nametoGUIDs[name]
	if GUID then
		local plate = GetPlateByName(name, maxhp, IsPlayerOrBossPlate)
		if plate and self:ShouldAddBuffs(plate) == true then
			self:AddBuffsToPlate(plate, GUID)
			return true
		end
	end
	return false
end

function core:UpdateAllPlates()
	for _, plate in IteratePlates(true) do
		if self:ShouldAddBuffs(plate) == true then
			self:AddOurStuffToPlate(plate)
		else
			self:HidePlateSpells(plate)
		end
	end
end

function core:OnTargetOnlyChanged()
	if not self:IsEnabled() then return end
	self:PLAYER_ENTERING_WORLD()
	self:UpdateCLEUReg()
	if P.targetOnly and LibNameplates:GetTargetNameplate() then
		self:CollectUnitInfo("target")
	end
	self:UpdateAllPlates()
end

function core:SkinCallback(skin, glossAlpha, gloss, _, _, colors)
	local profile = self.db and self.db.profile
	if not profile then return end
	profile.skin_SkinID = skin
	profile.skin_Gloss = glossAlpha
	profile.skin_Backdrop = gloss
	profile.skin_Colors = colors
end

function core:ApplySetting(key)
	if not self.running or not P then return end
	if key == "showInterrupts" or key == "watchCombatlog" then
		self:UpdateCLEUReg()
	elseif key == "playerCombatWithOnly" or key == "npcCombatWithOnly" then
		self:Stop()
		self:Start()
	elseif key == "targetOnly" then
		self:OnTargetOnlyChanged()
	elseif key == "defaultBuffShow" or key == "defaultDebuffShow" then
		self:RefreshAuraDisplay()
	elseif key == "abovePlayers" or key == "aboveNPC" or key == "aboveFriendly" or key == "aboveNeutral" or key == "aboveHostile" or key == "blacklistTotems" then
		self:UpdateAllPlates()
	elseif key == "iconSize" or key == "iconSize2" or key == "intervalX" or key == "intervalY" then
		self:ResetIconSizes()
		if key == "intervalX" or key == "intervalY" then
			self:ResetAllPlateIcons()
			self:ShowAllKnownSpells()
		end
	elseif key == "textureSize" or key == "borderTexture" or key == "borderTextureBuff" or key == "iconsPerBar" then
		self:ResetAllPlateIcons()
		if key == "iconsPerBar" then self:ShowAllKnownSpells() end
	elseif key == "numBars" then
		self:ResetAllPlateIcons()
		self:UpdateBarsBackground()
		self:ShowAllKnownSpells()
	elseif key == "cooldownSize" or key == "durationLimit" or key == "durationLimit2" or key == "showCooldown" or key == "cooldownFont" then
		self:ResetDurationSizes()
	elseif key == "stackSize" then
		self:ResetStackSizes()
	elseif key == "cdAnchor" then
		P.cdOffsetX = self.defaultSettings.profile.cdOffsetX
		P.cdOffsetY = self.defaultSettings.profile.cdOffsetY
		self:UpdateAllDurationAnchors()
	elseif key == "cdOffsetX" or key == "cdOffsetY" then
		self:UpdateAllDurationAnchors()
	elseif key == "showCooldown2" or key == "cooldown2Font" or key == "cooldown2Size" or key == "cd2OffsetY" or key == "cd2BgAlpha" or key == "cd2Scaled" then
		self:UpdateAllDuration2()
	elseif key == "interruptsScale" then
		self:ResetDurationSizes()
		self:ResetStackSizes()
		self:ResetIconSizes()
	elseif key == "showClockOverlay" or key == "clockTargetOnly" or key == "clockOverlayAlpha" or key == "showSwipeEdge" or key == "swipeEdgeTargetOnly" or key == "verticalClock" then
		self:UpdateAllClockOverlays()
	elseif key == "barAnchorPoint" or key == "plateAnchorPoint" or key == "barOffsetX" or key == "barOffsetY" or key == "barGrowth" then
		self:ResetAllBarPoints()
	elseif key == "shrinkBar" then
		self:UpdateAllPlateBarSizes()
	elseif key == "showBarBackground" then
		self:UpdateBarsBackground()
	elseif key == "colorByType" or key == "color1" or key == "color2" or key == "color3" or key == "color4" or key == "color5" or key == "color6" or key == "color7" or key == "biggerSelfSpells" then
		self:ResetAllPlateIcons()
	end
end
