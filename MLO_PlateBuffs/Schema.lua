-- MLO PlateBuffs settings tabs
-- Created by Sorcher @ Icecrown
local ADDON, core = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns or not core then return end

local PB = ns.PlateBuffs or {}
ns.PlateBuffs = PB
PB.core = core

local function Header(label)
	return { type = "header", label = label, topPadding = 14 }
end

local function ShowOff(p)
	return not p:Get("showCooldown")
end

local function Show2Off(p)
	return not p:Get("showCooldown2")
end

local function SwipeOff(p)
	return not p:Get("showClockOverlay")
end

local function BlinkOff(p)
	return not p:Get("enableBlink")
end

local function FadeOff(p)
	return not p:Get("enableFade")
end

local SHOW_VALUES = {
	[1] = "All",
	[2] = "Mine + SpellList",
	[3] = "Only SpellList",
	[4] = "Mine Only",
	[5] = "None",
}
local SHOW_SORT = { 1, 2, 3, 4, 5 }

local ANCHOR_VALUES = {
	TOP = "Top",
	BOTTOM = "Bottom",
	TOPLEFT = "Top Left",
	BOTTOMLEFT = "Bottom Left",
	TOPRIGHT = "Top Right",
	BOTTOMRIGHT = "Bottom Right",
}
local ANCHOR_SORT = { "TOP", "BOTTOM", "TOPLEFT", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT" }

local function BorderValues()
	local media = "Interface\\AddOns\\MLO_PlateBuffs\\media\\"
	local values = {
		[""] = "None",
		[media .. "DefaultBorder.blp"] = "Default",
		[media .. "ThinBorder.tga"] = "Thin",
		[media .. "SquareBorder.tga"] = "Square",
		[media .. "ThinSquareBorder.tga"] = "Thin Square",
	}
	if core.MSQ or LibStub("LibButtonFacade", true) or LibStub("Masque", true) then
		values.Masque = "Masque"
	end
	return values
end

local function BorderSort()
	local media = "Interface\\AddOns\\MLO_PlateBuffs\\media\\"
	local sort = {
		"",
		media .. "DefaultBorder.blp",
		media .. "ThinBorder.tga",
		media .. "SquareBorder.tga",
		media .. "ThinSquareBorder.tga",
	}
	if core.MSQ or LibStub("LibButtonFacade", true) or LibStub("Masque", true) then
		sort[#sort + 1] = "Masque"
	end
	return sort
end

local function FontValues()
	local LSM = core.LSM
	local values = {}
	if LSM and LSM.HashTable then
		for name in pairs(LSM:HashTable("font") or {}) do
			values[name] = name
		end
	end
	if not next(values) then
		values["Friz Quadrata TT"] = "Friz Quadrata TT"
	end
	return values
end

local function DisplayTab()
	return {
		Header("Aura type"),
		{ type = "select", key = "defaultBuffShow", label = "Show Buffs", width = "half",
			desc = "Show buffs above nameplate.", values = SHOW_VALUES, sorting = SHOW_SORT },
		{ type = "select", key = "defaultDebuffShow", label = "Show Debuffs", width = "half",
			desc = "Show debuffs above nameplate.", values = SHOW_VALUES, sorting = SHOW_SORT },
		{ type = "toggle", key = "showInterrupts", label = "Show Interrupts",
			desc = "Show Interrupts as simulated debuffs above player nameplates." },
		Header("Unit type"),
		{ type = "toggle", key = "abovePlayers", label = "Players", width = "half",
			desc = "Add buffs above players. 'Class Color in Nameplates' must be enabled." },
		{ type = "toggle", key = "aboveNPC", label = "NPC", width = "half",
			desc = "Add buffs above NPCs." },
		Header("Unit reaction"),
		{ type = "toggle", key = "aboveFriendly", label = "Friendly", width = "half",
			desc = "Add buffs above friendly plates." },
		{ type = "toggle", key = "aboveNeutral", label = "Neutral", width = "half",
			desc = "Add buffs above neutral plates." },
		{ type = "toggle", key = "aboveHostile", label = "Hostile",
			desc = "Add buffs above hostile plates." },
		Header("Misc"),
		{ type = "toggle", key = "watchCombatlog", label = "Watch Combatlog", width = "half",
			desc = "Watch combatlog for people gaining/losing spells. Disable this if you're having performance issues." },
		{ type = "toggle", key = "saveNameToGUID", label = "Save player GUID", width = "half",
			desc = "Remember player GUIDs so target/mouseover isn't needed every time a nameplate appears. Keep this enabled." },
		{ type = "toggle", key = "unknownSpellDataIcon", label = "Show question mark", width = "half",
			desc = "Displays a question mark above unidentified nameplates. Identify them by target or mouseover." },
		{ type = "toggle", key = "blacklistTotems", label = "Blacklist Totems", width = "half",
			desc = "Ignore PlateBuffs on totem nameplates." },
		{ type = "toggle", key = "playerCombatWithOnly", label = "Player combat only", width = "half",
			desc = "Only show spells above nameplates that are in combat." },
		{ type = "toggle", key = "npcCombatWithOnly", label = "NPC combat only", width = "half",
			desc = "Only show spells above nameplates that are in combat." },
		{ type = "toggle", key = "targetOnly", label = "Target Only",
			desc = "Only show spell icons above your current target. Recommended to reduce overhead and visual clutter in big battles with many nameplates on screen." },
	}
end

local function StyleTab()
	return {
		Header("Icon settings"),
		{ type = "range", key = "iconSize", label = "Icon width", min = 8, max = 80, step = 1,
			desc = "Size of the icons." },
		{ type = "range", key = "iconSize2", label = "Icon height", min = 8, max = 80, step = 1,
			desc = "Size of the icons." },
		{ type = "range", key = "textureSize", label = "Texture zoom", min = 0, max = 0.3, step = 0.01,
			desc = "Increase texture zoom. Default = 0.0." },
		{ type = "toggle", key = "biggerSelfSpells", label = "Larger self spells",
			desc = "Make your spells 20% bigger than others." },
		Header("Border settings"),
		{ type = "select", key = "borderTexture", label = "Debuff Border Texture",
			values = BorderValues, sorting = BorderSort },
		{ type = "select", key = "borderTextureBuff", label = "Buff Border Texture",
			values = BorderValues, sorting = BorderSort },
		{ type = "toggle", key = "colorByType", label = "Color debuff by type",
			desc = "If not set, Physical color is used for all debuffs." },
		{ type = "color", key = "color1", label = "Physical", hasAlpha = true, width = "half" },
		{ type = "color", key = "color2", label = "Magic", hasAlpha = true, width = "half" },
		{ type = "color", key = "color3", label = "Curse", hasAlpha = true, width = "half" },
		{ type = "color", key = "color4", label = "Disease", hasAlpha = true, width = "half" },
		{ type = "color", key = "color5", label = "Poison", hasAlpha = true, width = "half" },
		{ type = "color", key = "color6", label = "Buff", hasAlpha = true, width = "half" },
		Header("Text settings"),
		{ type = "range", key = "cooldownSize", label = "Duration Text Size", min = 6, max = 20, step = 1 },
		{ type = "range", key = "stackSize", label = "Stack Text Size", min = 6, max = 20, step = 1 },
		{ type = "toggle", key = "showCooldown", label = "Show Duration",
			desc = "Show duration text on the spell icon." },
		{ type = "select", key = "cdAnchor", label = "Text Anchor",
			desc = "Anchor point for the duration text relative to the icon.",
			values = { BOTTOM = "Under Icon", CENTER = "On Icon", TOP = "Above Icon" },
			sorting = { "BOTTOM", "CENTER", "TOP" },
			disabled = ShowOff },
		{ type = "range", key = "cdOffsetX", label = "Offset X", min = -30, max = 30, step = 0.5, disabled = ShowOff },
		{ type = "range", key = "cdOffsetY", label = "Offset Y", min = -30, max = 30, step = 0.5, disabled = ShowOff },
		{ type = "select", key = "cooldownFont", label = "Text Font", values = FontValues, disabled = ShowOff },
		{ type = "range", key = "decimalThreshold", label = "Decimal Threshold", min = 0, max = 60, step = 1,
			desc = "Show decimal digits for durations below this value (in seconds). 0 = no threshold.",
			disabled = ShowOff },
		{ type = "range", key = "digitsnumber", label = "Decimal precision", min = 0, max = 2, step = 1,
			desc = "Number of decimal places for duration values below Decimal Threshold.",
			disabled = ShowOff },
		{ type = "range", key = "durationLimit", label = "Duration Threshold", min = 0, max = 300, step = 1,
			desc = "Hide the duration text while the remaining time is above this value (in seconds). 0 = no limit.",
			disabled = ShowOff },
		{ type = "toggle", key = "showCooldown2", label = "Alt. Duration Text",
			desc = "Displays an alternative duration text below the icon with a dark background." },
		{ type = "select", key = "cooldown2Font", label = "Text Font", values = FontValues, disabled = Show2Off },
		{ type = "range", key = "cooldown2Size", label = "Text Size", min = 6, max = 20, step = 1, disabled = Show2Off },
		{ type = "range", key = "cd2OffsetY", label = "Offset Y", min = -30, max = 30, step = 0.5, disabled = Show2Off },
		{ type = "range", key = "cd2BgAlpha", label = "Background Opacity", min = 0, max = 1, step = 0.01, isPercent = true, disabled = Show2Off },
		{ type = "range", key = "decimalThreshold2", label = "Decimal Threshold", min = 0, max = 60, step = 1,
			desc = "Show decimal digits for durations below this value (in seconds). 0 = no threshold.",
			disabled = Show2Off },
		{ type = "range", key = "digitsnumber2", label = "Decimal precision", min = 0, max = 2, step = 1,
			desc = "Number of decimal places for duration values below Decimal Threshold.",
			disabled = Show2Off },
		{ type = "range", key = "durationLimit2", label = "Duration Threshold", min = 0, max = 300, step = 1,
			desc = "Hide the duration text while the remaining time is above this value (in seconds). 0 = no limit.",
			disabled = Show2Off },
		{ type = "toggle", key = "cd2Scaled", label = "Scale with Icon",
			desc = "Scales the alt. duration text using each spell's icon scale.",
			disabled = Show2Off },
		Header("Interrupts settings"),
		{ type = "range", key = "interruptsScale", label = "Icon Scale", min = 1, max = 3, step = 0.1 },
		{ type = "range", key = "interruptsReduction", label = "Duration Reduction", min = 0, max = 0.3, step = 0.1,
			desc = "Forces a duration reduction factor on all interrupts to conservatively handle healer talent cases (up to 30%)." },
		{ type = "color", key = "color7", label = "Border Color", hasAlpha = true },
		Header("Animation settings"),
		{ type = "toggle", key = "showClockOverlay", label = "Enable Swipe",
			desc = "Show a radial swipe overlay over spell icons indicating the time remaining." },
		{ type = "toggle", key = "clockTargetOnly", label = "Swipe on target only",
			desc = "Restrict the swipe overlay to auras on the target's nameplate only.",
			disabled = SwipeOff },
		{ type = "range", key = "clockOverlayAlpha", label = "Swipe Opacity", min = 0, max = 1, step = 0.05, isPercent = true,
			desc = "Set the opacity of the swipe overlay.", disabled = SwipeOff },
		{ type = "toggle", key = "showSwipeEdge", label = "Show Edge",
			desc = "Show a bright edge along the swipe as it progresses.",
			disabled = function(p) return SwipeOff(p) or p:Get("verticalClock") end },
		{ type = "toggle", key = "swipeEdgeTargetOnly", label = "Edge on target only",
			desc = "Restrict the edge effect to auras on the target's nameplate only.",
			disabled = function(p)
				return SwipeOff(p) or not p:Get("showSwipeEdge") or p:Get("clockTargetOnly") or p:Get("verticalClock")
			end },
		{ type = "toggle", key = "verticalClock", label = "Vertical Swipe",
			desc = "Use a vertical fill instead of the default radial swipe.",
			disabled = SwipeOff },
		{ type = "toggle", key = "enableBlink", label = "Enable Blink",
			desc = "Blink the icon as its duration expires." },
		{ type = "toggle", key = "blinkTargetOnly", label = "Only blink on target",
			desc = "Restrict blinking effect to auras on the target's nameplate only.",
			disabled = BlinkOff },
		{ type = "range", key = "blinkThreshold", label = "Blink threshold time", min = 0, max = 10, step = 1,
			desc = "Blink icon below x seconds.", disabled = BlinkOff },
		{ type = "range", key = "blinkMinDuration", label = "Min duration for Blink", min = 3, max = 10, step = 1,
			desc = "Blink effect will only apply to auras with a duration longer than this value.",
			disabled = BlinkOff },
		{ type = "toggle", key = "enableFade", label = "Enable Fade",
			desc = "Progressively fade out the icon as its duration expires." },
		{ type = "toggle", key = "fadeTargetOnly", label = "Only fade on target",
			desc = "Restrict fade effect to auras on the target's nameplate only.",
			disabled = FadeOff },
		{ type = "range", key = "fadeThreshold", label = "Fade threshold time", min = 0, max = 10, step = 1,
			desc = "Progressive fade out icon below x seconds.", disabled = FadeOff },
		{ type = "range", key = "fadeMinDuration", label = "Min duration for Fade", min = 3, max = 10, step = 1,
			desc = "Fade effect will only apply to auras with a duration longer than this value.",
			disabled = FadeOff },
	}
end

local function PositionTab()
	return {
		Header("Position settings"),
		{ type = "select", key = "barAnchorPoint", label = "Buff frame's Anchor Point",
			desc = "Point of the buff frame that gets anchored to the nameplate. Default = Bottom.",
			values = ANCHOR_VALUES, sorting = ANCHOR_SORT },
		{ type = "select", key = "plateAnchorPoint", label = "Nameplate's Anchor Point",
			desc = "Point of the nameplate our buff frame gets anchored to. Default = Top.",
			values = ANCHOR_VALUES, sorting = ANCHOR_SORT },
		{ type = "range", key = "barOffsetX", label = "Offset X", min = -150, max = 150, step = 1,
			desc = "Offset of the buff frame containing all icons." },
		{ type = "range", key = "barOffsetY", label = "Offset Y", min = -150, max = 150, step = 1,
			desc = "Offset of the buff frame containing all icons." },
		{ type = "range", key = "iconsPerBar", label = "Icons per row", min = 1, max = 16, step = 1,
			desc = "Number of icons to display per row." },
		{ type = "range", key = "numBars", label = "Max rows", min = 1, max = 4, step = 1,
			desc = "Max number of rows to show." },
		{ type = "range", key = "intervalX", label = "Spacing X", min = 0, max = 80, step = 1,
			desc = "Change spacing between icons." },
		{ type = "range", key = "intervalY", label = "Spacing Y", min = 0, max = 80, step = 1,
			desc = "Change spacing between icons." },
		{ type = "select", key = "barGrowth", label = "Row Growth",
			desc = "Which way the bars grow, up or down.",
			values = { [1] = "Up", [2] = "Down" }, sorting = { 1, 2 } },
		{ type = "toggle", key = "shrinkBar", label = "Center Horizontally",
			desc = "Horizontally center the bar if not full." },
		{ type = "toggle", label = "Test Mode",
			desc = "For each spell on someone, multiply it by the number of icons per bar. This option won't be saved at logout.",
			get = function() return core.iconTestMode and true or false end,
			set = function(_, v) core.iconTestMode = v and true or false end },
		{ type = "toggle", key = "showBarBackground", label = "Show bar background",
			desc = "Show the area where spell icons will be. This is to help you configure the bars." },
	}
end

function PB.BuildSettingsTabs()
	return {
		{ id = "display", label = "Display conditions", settings = DisplayTab },
		{ id = "style", label = "Style settings", settings = StyleTab },
		{ id = "position", label = "Position settings", settings = PositionTab },
		{ id = "spells", label = "Specific Spells", settings = function()
			return {
				{ type = "description", fontSize = "small",
					label = "Add a spell by name or spell ID. The number beside each spell is its icon size multiplier. Select a spell to change how it shows." },
				{ type = "custom", height = 340,
					setup = function(host) if PB.Spells then PB.Spells.Mount(host) end end,
					refresh = function() if PB.Spells then PB.Spells.Refresh() end end,
					teardown = function() if PB.Spells then PB.Spells.Unmount() end end },
			}
		end },
	}
end
