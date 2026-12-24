-- MLO PlateBuffs plugin
-- Created by Sorcher @ Icecrown
local ADDON, core = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end

local PB = ns.PlateBuffs or {}
ns.PlateBuffs = PB
PB.core = core

local def = {
	id = "platebuffs",
	name = "PlateBuffs",
	version = MLO.FeatureVersions and MLO.FeatureVersions.platebuffs or "1.0",
	category = "Interface",
	desc = "Show buffs and debuffs on nameplates.",
	icon = "Interface\\Icons\\Spell_Holy_MagicalSentry",
	defaultEnabled = false,
	defaults = core.defaultSettings.profile,
	settings = {},
	settingsTabs = PB.BuildSettingsTabs(),
}

function def:OnInitialize()
	core.plugin = self
	core:BindProfile(self.db)
end

function def:OnEnable()
	core.plugin = self
	if SetCVar then SetCVar("ShowClassColorInNameplate", 1) end
	core:Start()
end

function def:OnDisable()
	core:Stop()
end

function def:OnSettingChanged(key)
	core:ApplySetting(key)
	if ns.Renderer and ns.Renderer.RefreshStates then
		ns.Renderer.RefreshStates()
	end
end

function def:OnProfileChanged()
	core.plugin = self
	core:OnProfileChanged()
end

if _G.MLO and _G.MLO.RegisterPlugin then
	_G.MLO:RegisterPlugin(def)
end
