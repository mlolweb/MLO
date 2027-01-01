-- MLO Extra Settings - per-setting collision hints for common addons
-- Created by Sorcher @ Icecrown
--
-- If a listed addon folder is enabled or loaded, the matching Extra Settings
-- row shows: Possible collision: Addon.Feature
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings
local MLO = ns.MLO

-- setting key -> { { addon = "FolderName", feature = "ShortName" }, ... }
-- Addon names are AddOns folder names (GetAddOnInfo).
local MAP = {
	-- Minimap
	MinimapModder = {
		{ addon = "ElvUI", feature = "Maps" },
		{ addon = "SexyMap", feature = "Minimap" },
		{ addon = "MoveAnything", feature = "Minimap" },
	},
	HideMiniZoomBtns = {
		{ addon = "ElvUI", feature = "Maps" },
		{ addon = "SexyMap", feature = "Minimap" },
		{ addon = "MoveAnything", feature = "Minimap" },
	},
	HideMiniZoneText = {
		{ addon = "ElvUI", feature = "Maps" },
		{ addon = "SexyMap", feature = "Minimap" },
		{ addon = "MoveAnything", feature = "Minimap" },
	},
	HideMiniMapButton = {
		{ addon = "ElvUI", feature = "Maps" },
		{ addon = "SexyMap", feature = "Minimap" },
		{ addon = "MoveAnything", feature = "Minimap" },
	},
	HideMiniTracking = {
		{ addon = "ElvUI", feature = "Maps" },
		{ addon = "SexyMap", feature = "Minimap" },
		{ addon = "MoveAnything", feature = "Minimap" },
	},
	HideMiniCalendar = {
		{ addon = "ElvUI", feature = "Maps" },
		{ addon = "SexyMap", feature = "Minimap" },
		{ addon = "MoveAnything", feature = "Minimap" },
	},
	SquareMinimap = {
		{ addon = "ElvUI", feature = "Maps" },
		{ addon = "SexyMap", feature = "Minimap" },
	},
	ShowWhoPinged = {
		{ addon = "ElvUI", feature = "Maps" },
		{ addon = "SexyMap", feature = "Minimap" },
	},
	MinimapScale = {
		{ addon = "ElvUI", feature = "Maps" },
		{ addon = "SexyMap", feature = "Minimap" },
		{ addon = "MoveAnything", feature = "Minimap" },
	},

	-- Tooltip
	TipModEnable = {
		{ addon = "ElvUI", feature = "Tooltip" },
		{ addon = "TipTac", feature = "Tooltip" },
	},
	LeaPlusTipSize = {
		{ addon = "ElvUI", feature = "Tooltip" },
		{ addon = "TipTac", feature = "Tooltip" },
	},
	TipNoHealthBar = {
		{ addon = "ElvUI", feature = "Tooltip" },
		{ addon = "TipTac", feature = "Tooltip" },
	},

	-- Chat
	UseEasyChatResizing = {
		{ addon = "ElvUI", feature = "Chat" },
		{ addon = "Prat-3.0", feature = "Chat" },
		{ addon = "Chatter", feature = "Chat" },
	},
	NoCombatLogTab = {
		{ addon = "ElvUI", feature = "Chat" },
		{ addon = "Prat-3.0", feature = "Chat" },
		{ addon = "Chatter", feature = "Chat" },
	},
	NoChatButtons = {
		{ addon = "ElvUI", feature = "Chat" },
		{ addon = "Prat-3.0", feature = "Chat" },
		{ addon = "Chatter", feature = "Chat" },
	},
	UnclampChat = {
		{ addon = "ElvUI", feature = "Chat" },
		{ addon = "Prat-3.0", feature = "Chat" },
		{ addon = "Chatter", feature = "Chat" },
		{ addon = "MoveAnything", feature = "ChatFrame" },
	},
	MoveChatEditBoxToTop = {
		{ addon = "ElvUI", feature = "Chat" },
		{ addon = "Prat-3.0", feature = "Chat" },
		{ addon = "Chatter", feature = "Chat" },
	},
	MoreFontSizes = {
		{ addon = "ElvUI", feature = "Chat" },
		{ addon = "Prat-3.0", feature = "Fonts" },
		{ addon = "Chatter", feature = "Chat" },
	},
	NoStickyChat = {
		{ addon = "ElvUI", feature = "Chat" },
		{ addon = "Prat-3.0", feature = "Chat" },
		{ addon = "Chatter", feature = "Chat" },
	},
	UseArrowKeysInChat = {
		{ addon = "ElvUI", feature = "Chat" },
		{ addon = "Prat-3.0", feature = "Chat" },
		{ addon = "Chatter", feature = "Chat" },
	},
	NoChatFade = {
		{ addon = "ElvUI", feature = "Chat" },
		{ addon = "Prat-3.0", feature = "Chat" },
		{ addon = "Chatter", feature = "Chat" },
	},
	ClassColorsInChat = {
		{ addon = "ElvUI", feature = "Chat" },
		{ addon = "Prat-3.0", feature = "Chat" },
		{ addon = "Chatter", feature = "Chat" },
	},
	RecentChatWindow = {
		{ addon = "Prat-3.0", feature = "CopyChat" },
		{ addon = "Chatter", feature = "Chat" },
	},
	MaxChatHstory = {
		{ addon = "ElvUI", feature = "Chat" },
		{ addon = "Prat-3.0", feature = "History" },
	},

	-- Action bars / text
	HideKeybindText = {
		{ addon = "ElvUI", feature = "ActionBars" },
		{ addon = "Bartender4", feature = "ActionBars" },
		{ addon = "Dominos", feature = "ActionBars" },
	},
	HideMacroText = {
		{ addon = "ElvUI", feature = "ActionBars" },
		{ addon = "Bartender4", feature = "ActionBars" },
		{ addon = "Dominos", feature = "ActionBars" },
	},
	NoGryphons = {
		{ addon = "ElvUI", feature = "ActionBars" },
		{ addon = "Bartender4", feature = "ActionBars" },
		{ addon = "Dominos", feature = "ActionBars" },
		{ addon = "MoveAnything", feature = "MainMenuBar" },
	},
	NoClassBar = {
		{ addon = "ElvUI", feature = "ActionBars" },
		{ addon = "Bartender4", feature = "StanceBar" },
		{ addon = "Dominos", feature = "StanceBar" },
		{ addon = "MoveAnything", feature = "ShapeshiftBar" },
	},

	-- Unit frames / movers
	FrmEnabled = {
		{ addon = "ElvUI", feature = "UnitFrames" },
		{ addon = "XPerl", feature = "UnitFrames" },
		{ addon = "ShadowedUnitFrames", feature = "UnitFrames" },
		{ addon = "PitBull4", feature = "UnitFrames" },
		{ addon = "MoveAnything", feature = "UnitFrames" },
	},
	ManageFocus = {
		{ addon = "ElvUI", feature = "UnitFrames" },
		{ addon = "XPerl", feature = "Focus" },
		{ addon = "ShadowedUnitFrames", feature = "Focus" },
		{ addon = "PitBull4", feature = "Focus" },
		{ addon = "MoveAnything", feature = "FocusFrame" },
	},
	ManageBuffs = {
		{ addon = "ElvUI", feature = "Auras" },
		{ addon = "MoveAnything", feature = "BuffFrame" },
	},
	ManageDeBuffs = {
		{ addon = "ElvUI", feature = "Auras" },
		{ addon = "MoveAnything", feature = "Debuffs" },
	},
	ManageWidget = {
		{ addon = "ElvUI", feature = "UnitFrames" },
		{ addon = "MoveAnything", feature = "Widgets" },
	},
	ManageTimer = {
		{ addon = "MoveAnything", feature = "MirrorTimer" },
	},
	ManageDurability = {
		{ addon = "ElvUI", feature = "Bags" },
		{ addon = "MoveAnything", feature = "DurabilityFrame" },
	},
	ManageVehicle = {
		{ addon = "ElvUI", feature = "UnitFrames" },
		{ addon = "MoveAnything", feature = "VehicleSeat" },
	},
	ManageTracker = {
		{ addon = "ElvUI", feature = "ActionBars" },
		{ addon = "MoveAnything", feature = "WatchFrame" },
	},
	ClassColFrames = {
		{ addon = "ElvUI", feature = "UnitFrames" },
		{ addon = "XPerl", feature = "UnitFrames" },
		{ addon = "ShadowedUnitFrames", feature = "UnitFrames" },
		{ addon = "PitBull4", feature = "UnitFrames" },
	},
	ClassColPlayer = {
		{ addon = "ElvUI", feature = "UnitFrames" },
		{ addon = "XPerl", feature = "Player" },
		{ addon = "ShadowedUnitFrames", feature = "Player" },
		{ addon = "PitBull4", feature = "Player" },
	},
	ClassColTarget = {
		{ addon = "ElvUI", feature = "UnitFrames" },
		{ addon = "XPerl", feature = "Target" },
		{ addon = "ShadowedUnitFrames", feature = "Target" },
		{ addon = "PitBull4", feature = "Target" },
	},

	-- Misc UI
	NoHitIndicators = {
		{ addon = "ElvUI", feature = "UnitFrames" },
		{ addon = "XPerl", feature = "UnitFrames" },
	},
	ViewPortEnable = {
		{ addon = "ElvUI", feature = "General" },
	},
	ViewPortTop = {
		{ addon = "ElvUI", feature = "General" },
	},
	ViewPortBottom = {
		{ addon = "ElvUI", feature = "General" },
	},
	EnhanceProfessions = {
		{ addon = "MoveAnything", feature = "TradeSkillFrame" },
		{ addon = "ElvUI", feature = "Skin.tradeskill" },
	},
	ShowVolume = {
		{ addon = "ElvUI", feature = "Skins" },
		{ addon = "MoveAnything", feature = "CharacterFrame" },
	},
	ShowVanityControls = {
		{ addon = "ElvUI", feature = "Skins" },
		{ addon = "MoveAnything", feature = "CharacterFrame" },
	},
	CombatPlates = {
		{ addon = "NameplatesX", feature = "Nameplates" },
		{ addon = "NameplatesX-Lite", feature = "Nameplates" },
		{ addon = "TidyPlates", feature = "Nameplates" },
		{ addon = "Kui_Nameplates", feature = "Nameplates" },
	},
}

ES.COLLISIONS = MAP

-- Globals set by addons once their files have run (works even if GetAddOnInfo(name) misses).
local RUNTIME = {
	NameplatesX = function() return _G.NameplatesX_Active and true or false end,
	Bartender4 = function() return _G.Bartender4 and true or false end,
	MoveAnything = function() return _G.MAOptions and true or false end,
}

local function Norm(s)
	s = string.lower(tostring(s or ""))
	s = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
	s = string.gsub(s, "|r", "")
	return s
end

local function FirstToken(s)
	return string.match(s, "^(%S+)")
end

-- Enabled or loaded. Match folder name exactly, or the title's first word (color codes stripped).
local function AddonActive(folder)
	if type(folder) ~= "string" or folder == "" then return false end
	local flag = RUNTIME[folder]
	if flag and flag() then return true end
	if IsAddOnLoaded(folder) then return true end
	local want = Norm(folder)
	local n = 0
	if GetNumAddOns then n = tonumber(GetNumAddOns()) or 0 end
	local i
	for i = 1, n do
		local name, title, _, enabled, loadable, reason = GetAddOnInfo(i)
		local n = Norm(name)
		local token = FirstToken(Norm(title))
		if n == want or token == want then
			if reason == "DISABLED" or reason == "MISSING" then return false end
			if (name and IsAddOnLoaded(name)) or enabled or loadable then return true end
			return false
		end
	end
	if MLO and MLO.AddonConflicts then
		return MLO.AddonConflicts(folder) and true or false
	end
	return false
end

-- Returns "Possible collision: Addon.Feature[, ...]" or nil.
function ES.CollisionHint(key)
	local list = MAP[key]
	if type(list) ~= "table" then return nil end
	local hits = {}
	local i
	for i = 1, #list do
		local c = list[i]
		if c and AddonActive(c.addon) then
			hits[#hits + 1] = tostring(c.addon) .. "." .. tostring(c.feature)
		end
	end
	if #hits == 0 then return nil end
	return "Possible collision: " .. table.concat(hits, ", ")
end

local COUNTABLE = {
	toggle = true,
	range = true,
	select = true,
	input = true,
	execute = true,
	color = true,
	custom = true,
}

function ES.CountSettings(tabs)
	local n = 0
	if type(tabs) ~= "table" then return n end
	local _, tab
	for _, tab in ipairs(tabs) do
		local list = tab and tab.settings
		if type(list) == "function" then
			local ok, res = pcall(list)
			if ok then list = res end
		end
		if type(list) == "table" then
			local _, e
			for _, e in ipairs(list) do
				if type(e) == "table" and COUNTABLE[e.type] then
					n = n + 1
				end
			end
		end
	end
	return n
end

function ES.RefreshDisplayName(P)
	if not P then return end
	local n = ES.CountSettings(P.settingsTabs)
	-- Page title only. Sidebar uses P.name ("Extra Settings").
	P.pageTitle = tostring(n) .. " Extra Settings"
	P.name = "Extra Settings"
end
