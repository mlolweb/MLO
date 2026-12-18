-- MLO - Nameplates plugin (Position settings)
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local NP = ns.Nameplates or {}
ns.Nameplates = NP

local DESC = "Keeps nameplates above characters as you zoom the camera. Without this, default nameplates slide down and cover the models when you zoom out."

local function PositionTab()
	return {
		{ type = "description", fontSize = "small", label = DESC },
		{ type = "toggle", key = "enabled", label = "Enable nameplate offset",
			desc = "Move nameplates up or down based on camera zoom." },
		{ type = "range", key = "nearOffset", label = "Near offset (zoomed in)", min = -100, max = 100, step = 1,
			desc = "Extra vertical offset when the camera is zoomed in." },
		{ type = "range", key = "farOffset", label = "Far offset (zoomed out)", min = -100, max = 100, step = 1,
			desc = "Extra vertical offset when the camera is zoomed out." },
		{ type = "toggle", key = "clickArea", label = "Extend click area above the nameplates",
			desc = "Make it easier to click nameplates that have been moved upward." },
	}
end

local STYLE_DESC = "Optional extras on top of Blizzard nameplates. Clicks still use the normal nameplate."

local function StyleOff(p)
	return not p:Get("styleEnabled")
end

local function StyleTab()
	return {
		{ type = "description", fontSize = "small", label = STYLE_DESC },
		{ type = "toggle", key = "styleEnabled", label = "Enable custom style",
			desc = "Turn on class icons and talent text options below." },
		{ type = "toggle", key = "classIcon", label = "Class icon", width = "half",
			desc = "Show the player's class icon over the level box. The level number moves just below it.",
			disabled = StyleOff },
		{ type = "toggle", key = "iconEnemies", label = "Show on enemies", width = "half",
			desc = "Also show class icons on enemy nameplates. Friendly plates are unchanged by this option.",
			disabled = function(p) return StyleOff(p) or not p:Get("classIcon") end },
		{ type = "range", key = "iconSize", label = "Class icon size", min = 12, max = 40, step = 1,
			desc = "Size of the class icon.",
			disabled = function(p) return StyleOff(p) or not p:Get("classIcon") end },
		{ type = "description", fontSize = 10, label = "Friendly units" },
		{ type = "toggle", key = "talents", label = "Talents",
			desc = "Show talent info for your friendly target and the friendly unit under your mouse.",
			disabled = StyleOff },
		{ type = "select", key = "talentMode", label = "Talent text", indent = 16,
			desc = "Talent points shows numbers like 0/57/0. Specialization shows the main tree name, such as Restoration.",
			values = { points = "Show talent points", spec = "Show specialization" },
			sorting = { "points", "spec" },
			disabled = function(p) return StyleOff(p) or not p:Get("talents") end },
	}
end

local def = {
	id = "nameplates",
	name = "Nameplates",
	version = MLO.FeatureVersions and MLO.FeatureVersions.nameplates or "",
	category = "Interface",
	desc = "Keeps nameplates above characters as you zoom the camera.",
	icon = "Interface\\Icons\\Ability_Hunter_MarkedForDeath",
	defaultEnabled = false,
	defaults = {
		enabled = true,
		nearOffset = 0,
		farOffset = 45,
		clickArea = true,
		styleEnabled = false,
		classIcon = true,
		iconEnemies = true,
		iconSize = 20,
		talents = false,
		talentMode = "points",
	},
	settings = {},
	settingsTabs = {
		{ id = "position", label = "Position", settings = PositionTab },
		{ id = "style", label = "Style", settings = StyleTab },
	},
}

function def:OnInitialize()
	NP.Bind(self)
end

function def:OnEnable()
	NP.Bind(self)
	NP.Start()
end

function def:OnDisable()
	NP.Stop()
end

function def:OnSettingChanged(key)
	NP.Apply(key)
end

function def:OnProfileChanged()
	NP.Bind(self)
	if self:IsRunning() then NP.Apply() end
end

if _G.MLO and _G.MLO.RegisterPlugin then
	_G.MLO:RegisterPlugin(def)
end
