-- MLO - Nameplates plugin (Position settings)
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local NP = ns.Nameplates or {}
ns.Nameplates = NP

local DESC = "This keeps your nameplates above the characters at any camera distance. Without it, Blizzard's default nameplates slide down and cover the characters as you zoom out. The addon moves each nameplate up or down to match your camera zoom, so they stay where you can see them."

local function PositionTab()
	return {
		{ type = "description", fontSize = "small", label = DESC },
		{ type = "toggle", key = "enabled", label = "Enable nameplate offset" },
		{ type = "range", key = "nearOffset", label = "Near offset (zoomed in)", min = -100, max = 100, step = 1 },
		{ type = "range", key = "farOffset", label = "Far offset (zoomed out)", min = -100, max = 100, step = 1 },
		{ type = "toggle", key = "clickArea", label = "Extend click area above the nameplates" },
	}
end

local STYLE_DESC = "Keeps the Blizzard nameplate. A class icon can cover the level box. Clicks still land on the Blizzard plate."

local function StyleOff(p)
	return not p:Get("styleEnabled")
end

local function StyleTab()
	return {
		{ type = "description", fontSize = "small", label = STYLE_DESC },
		{ type = "toggle", key = "styleEnabled", label = "Enable custom style" },
		{ type = "toggle", key = "classIcon", label = "Class icon", width = "half",
			desc = "Players show their class icon on the level box. The level number moves just below that box.",
			disabled = StyleOff },
		{ type = "toggle", key = "iconEnemies", label = "Show on enemies", width = "half",
			desc = "Enemy nameplates can show a class icon. Friendly nameplates are not affected.",
			disabled = function(p) return StyleOff(p) or not p:Get("classIcon") end },
		{ type = "range", key = "iconSize", label = "Class icon size", min = 12, max = 40, step = 1,
			disabled = function(p) return StyleOff(p) or not p:Get("classIcon") end },
		{ type = "description", fontSize = 10, label = "Friendly units" },
		{ type = "toggle", key = "talents", label = "Talents",
			desc = "Shows talents for a friendly target and the friendly unit under your cursor, and refreshes them when that player is seen again.",
			disabled = StyleOff },
		{ type = "select", key = "talentMode", label = "Talent text", indent = 16,
			desc = "Talent points shows 0/57/0. Specialization shows the tree with the most points, such as Restoration or Enhancement. An even split uses the earlier tree.",
			values = { points = "Show talent-points", spec = "Show specialization" },
			sorting = { "points", "spec" },
			disabled = function(p) return StyleOff(p) or not p:Get("talents") end },
	}
end

local def = {
	id = "nameplates",
	name = "Nameplates",
	version = "1.0",
	category = "Interface",
	desc = "Keeps your nameplates above the characters at any camera distance.",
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
