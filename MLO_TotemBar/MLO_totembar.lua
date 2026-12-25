-- MLO - TotemBar plugin
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local TB = ns.TotemBar
if not TB then return end

local P
local type = type

local SHAMAN_ONLY = "|cff0070ddYou must be a shaman to use this feature.|r"
local DESC = "The circular rim around a ticking totem counts down to the next pulse, then resets. Aura totems keep the normal border."

local function NotShaman()
	return not TB.IsShaman()
end

local function IsShaman()
	return TB.IsShaman()
end

local function EnhancedOff()
	if NotShaman() then return true end
	if P and P.Get then return not P:Get("enabled") end
	return false
end

local function SpellLabel(spell, fallback)
	return function()
		local name = GetSpellInfo and GetSpellInfo(spell)
		if type(name) == "string" and name ~= "" then return name end
		return fallback
	end
end

local defaults = {
	enabled = true,
	grayOutOfRange = true,
	thickness = TB.DEFAULT_THICKNESS,
	showDefaultBorder = false,
}

local settings = {
	{ type = "description", fontSize = "medium", label = SHAMAN_ONLY, hidden = IsShaman },
	{ type = "description", fontSize = "small", label = DESC, hidden = NotShaman },
	{ type = "toggle", key = "enabled", label = "Enable enhanced totems",
		desc = "Show a tick countdown in the rim around pulsing totems such as Tremor Totem.",
		hidden = NotShaman },
	{ type = "toggle", key = "grayOutOfRange", label = "Show gray borders if out of range",
		desc = "Turn the tick countdown border gray when you are out of range of the totem.",
		hidden = NotShaman, disabled = EnhancedOff },
	{ type = "range", key = "thickness", label = "Tick countdown border thickness",
		min = 2, max = 12, step = 1,
		desc = "Thickness of the countdown ring around pulsing totem icons.",
		hidden = NotShaman, disabled = EnhancedOff },
	{ type = "toggle", key = "showDefaultBorder", label = "Show default border",
		desc = "Keep the normal circular rim around totem icons. The tick countdown is drawn on top of it.",
		hidden = NotShaman, disabled = EnhancedOff },
	{ type = "header", label = "Totems to track", hidden = NotShaman },
}

local i
for i = 1, #TB.TRACKED do
	local row = TB.TRACKED[i]
	defaults[row.key] = true
	settings[#settings + 1] = {
		type = "toggle",
		key = row.key,
		label = SpellLabel(row.spell, row.fallback),
		desc = "Show the tick countdown for this totem.",
		hidden = NotShaman,
		disabled = EnhancedOff,
	}
end

local def = {
	id = "totembar",
	name = "TotemBar",
	version = MLO.FeatureVersions and MLO.FeatureVersions.totembar or "",
	category = "Combat",
	desc = "Show tick countdowns in the rim around active shaman totem icons.",
	icon = "Interface\\Icons\\Spell_Nature_TremorTotem",
	defaultEnabled = false,
	defaults = defaults,
	settings = settings,
}

function def:OnInitialize()
	P = self
	if TB.Ring then TB.Ring.Bind(self) end
end

function def:OnEnable()
	P = self
	if TB.Ring then TB.Ring.Bind(self) end
	if not TB.IsShaman() then return end
	self:RegisterEvent("PLAYER_TOTEM_UPDATE")
	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	self:RegisterEvent("PLAYER_REGEN_ENABLED")
	self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
	self:RegisterEvent("UNIT_ENTERED_VEHICLE")
	self:RegisterEvent("UNIT_EXITED_VEHICLE")
	if TB.Ring then TB.Ring.Start() end
end

function def:OnDisable()
	if TB.Ring then TB.Ring.Stop() end
end

function def:OnSettingChanged()
	if TB.Ring then TB.Ring.Refresh() end
end

function def:OnProfileChanged()
	P = self
	if TB.Ring then
		TB.Ring.Bind(self)
		if self:IsRunning() then TB.Ring.Refresh() end
	end
end

function def:PLAYER_TOTEM_UPDATE()
	if TB.Ring then TB.Ring.Refresh() end
end

function def:PLAYER_ENTERING_WORLD()
	if TB.ClearAllDrops then TB.ClearAllDrops() end
	if TB.Ring then TB.Ring.Refresh() end
end

function def:PLAYER_REGEN_ENABLED()
	if TB.Ring then TB.Ring.OnRegen() end
end

function def:UNIT_ENTERED_VEHICLE(_, unit)
	if unit == "player" and TB.Ring then TB.Ring.Refresh() end
end

function def:UNIT_EXITED_VEHICLE(_, unit)
	if unit == "player" and TB.Ring then TB.Ring.Refresh() end
end

function def:COMBAT_LOG_EVENT_UNFILTERED(_, timestamp, subevent, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId, spellName)
	if TB.Ring then
		TB.Ring.OnCombat(timestamp, subevent, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId, spellName)
	end
end

if _G.MLO and _G.MLO.RegisterPlugin then
	P = _G.MLO:RegisterPlugin(def) or P
end
