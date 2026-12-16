-- MLO Extra Settings - settingsTabs schema
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings

local function On()
	return function(a) return a:IsEnabled() end
end

local function CollisionFn(key)
	return function()
		if not ES.CollisionHint then return nil end
		local hint = ES.CollisionHint(key)
		if type(hint) == "string" and hint ~= "" then return hint end
		return nil
	end
end

local function Tog(key, label, desc, reload, hidden)
	return {
		type = "toggle",
		key = key,
		label = label,
		desc = desc,
		requiresReload = reload and true or nil,
		hidden = hidden,
		disabled = function(a) return not a:IsEnabled() end,
		collision = CollisionFn(key),
	}
end

local function Hdr(label)
	return { type = "header", label = label }
end

local function Rng(key, label, desc, minV, maxV, step, reload, hidden)
	return {
		type = "range",
		key = key,
		label = label,
		desc = desc,
		min = minV,
		max = maxV,
		step = step,
		requiresReload = reload and true or nil,
		hidden = hidden,
		disabled = function(a) return not a:IsEnabled() end,
		collision = CollisionFn(key),
	}
end

-- Lua 5.1 cannot set fields on functions; map hidden closures -> expand parent key
local expandParentByFn = {}

local function parentOff(parentKey)
	local fn = function(a)
		return not a:Get(parentKey)
	end
	expandParentByFn[fn] = parentKey
	return fn
end

local function attachExpand(e)
	local hidden = e and e.hidden
	if type(hidden) == "function" then
		e.expandParent = expandParentByFn[hidden]
	end
	if e and e.key and not e.collision then
		e.collision = CollisionFn(e.key)
	end
	return e
end

-- Wrap Tog/Rng to copy expandParent from hidden fn
local _Tog, _Rng = Tog, Rng
Tog = function(key, label, desc, reload, hidden)
	return attachExpand(_Tog(key, label, desc, reload, hidden))
end
Rng = function(key, label, desc, minV, maxV, step, reload, hidden)
	return attachExpand(_Rng(key, label, desc, minV, maxV, step, reload, hidden))
end

local function MailFontValues()
	local t = {
		["Fonts\\FRIZQT__.TTF"] = "Friz Quadrata",
		["Fonts\\ARIALN.TTF"] = "Arial Narrow",
		["Fonts\\skurri.ttf"] = "Skurri",
		["Fonts\\MORPHEUS.TTF"] = "Morpheus",
	}
	local lsm = _G.LibStub and _G.LibStub("LibSharedMedia-3.0", true)
	if lsm and lsm.HashTable then
		local fonts = lsm:HashTable("font")
		if type(fonts) == "table" then
			for name, path in pairs(fonts) do
				t[path] = name
			end
		end
	end
	return t
end

function ES.BuildSettingsTabs()
	return {
		{
			id = "automation",
			label = "Automation",
			settings = {
				Hdr("Character"),
				Tog("AutomateQuests", "Automate quests", "Accept and turn in quests automatically (no gold-cost turn-ins)."),
				Tog("AutoQuestAvailable", "Accept available quests", nil, false, parentOff("AutomateQuests")),
				Tog("AutoQuestCompleted", "Turn in completed quests", nil, false, parentOff("AutomateQuests")),
				Tog("AutoQuestShift", "Require override key", "When on, hold the override key to automate. When off, hold it to prevent automation.", false, parentOff("AutomateQuests")),
				attachExpand({
					type = "select",
					key = "AutoQuestKey",
					label = "Override key",
					values = { [1] = "SHIFT", [2] = "ALT", [3] = "CONTROL" },
					sorting = { 1, 2, 3 },
					hidden = parentOff("AutomateQuests"),
					disabled = function(a) return not a:IsEnabled() end,
				}),
				Tog("AutomateGossip", "Automate gossip", "Skip single gossip options (Alt for others; Shift to prevent)."),
				Tog("AutoAcceptSummon", "Accept summon", "Accept summons automatically after 10 seconds when out of combat."),
				Tog("AutoAcceptRes", "Accept resurrection", "Accept resurrection requests automatically."),
				Tog("AutoResNoCombat", "Exclude combat resurrection", nil, false, parentOff("AutoAcceptRes")),
				Tog("AutoReleasePvP", "Release in PvP", "Release automatically after death in battlegrounds/arenas."),
				Tog("AutoReleaseNoAlterac", "Exclude Alterac Valley", nil, false, parentOff("AutoReleasePvP")),
				Rng("AutoReleaseDelay", "Release delay (ms)", nil, 200, 3000, 100, false, parentOff("AutoReleasePvP")),
				Hdr("Vendors"),
				Tog("AutoSellJunk", "Sell junk automatically", "Sell grey items at merchants (hold Shift to skip)."),
				Tog("AutoSellShowSummary", "Show vendor summary", nil, false, parentOff("AutoSellJunk")),
				attachExpand({
					type = "input",
					key = "AutoSellExcludeList",
					label = "Sell exclusions (item IDs)",
					desc = "Comma-separated item IDs. Greys listed here are kept; whites listed here are sold.",
					hidden = parentOff("AutoSellJunk"),
					disabled = function(a) return not a:IsEnabled() end,
				}),
				Tog("AutoRepairGear", "Repair automatically", "Repair at merchants (hold Shift to skip)."),
				Tog("AutoRepairGuildFunds", "Use guild funds if available", nil, false, parentOff("AutoRepairGear")),
				Tog("AutoRepairShowSummary", "Show repair summary", nil, false, parentOff("AutoRepairGear")),
			},
		},
		{
			id = "social",
			label = "Social",
			settings = {
				Hdr("Blocks"),
				Tog("NoDuelRequests", "Block duels", "Block duel requests unless from a friend."),
				Tog("NoPartyInvites", "Block party invites", "Block party invites unless from a friend."),
				Tog("NoGuildInvites", "Block guild invites", "Block guild invites unless from a friend."),
				Hdr("Groups"),
				Tog("AcceptPartyFriends", "Party from friends", "Auto-accept party invites from friends."),
				Tog("InviteFromWhisper", "Invite from whispers", "Invite players who whisper your keyword."),
				Tog("InviteFriendsOnly", "Restrict invites to friends", nil, false, parentOff("InviteFromWhisper")),
				attachExpand({
					type = "input",
					key = "InvKey",
					label = "Invite keyword",
					hidden = parentOff("InviteFromWhisper"),
					disabled = function(a) return not a:IsEnabled() end,
				}),
				Tog("FriendlyGuild", "Treat guild as friends", "Guild members count as friends for options on this tab."),
			},
		},
		{
			id = "chat",
			label = "Chat",
			settings = {
				Hdr("Chat frame"),
				Tog("UseEasyChatResizing", "Use easy resizing", "Drag the General chat tab to resize when locked.", true),
				Tog("NoCombatLogTab", "Hide the combat log", "Hide the combat log tab (must be docked).", true),
				Tog("NoChatButtons", "Hide chat buttons", "Hide chat frame buttons.", true),
				Tog("UnclampChat", "Unclamp chat frame", "Allow dragging chat to the screen edge.", true),
				Tog("MoveChatEditBoxToTop", "Move editbox to top", "Move the chat edit box above the chat frame.", true),
				Tog("MoreFontSizes", "More font sizes", "Extra font sizes in the chat font menu.", true),
				Tog("AltClickInv", "Alt-click invite", "Alt-click a player name in chat to invite.", true),
				Hdr("Mechanics"),
				Tog("NoStickyChat", "Disable sticky chat", "Do not keep the last chat type.", true),
				Tog("UseArrowKeysInChat", "Use arrow keys in chat", "Arrow keys move the cursor in the edit box.", true),
				Tog("NoChatFade", "Disable chat fade", "Chat text does not fade out.", true),
				Tog("UnivGroupColor", "Universal group color", "Color raid chat like party chat."),
				Tog("ClassColorsInChat", "Use class colors in chat", "Class-color player names in chat.", true),
				Tog("RecentChatWindow", "Recent chat window", "Ctrl-click a chat tab to copy recent chat.", true),
				Tog("MaxChatHstory", "Increase chat history", "Raise chat history to 4096 lines.", true),
			},
		},
		{
			id = "text",
			label = "Text",
			settings = {
				Hdr("Visibility"),
				Tog("HideErrorMessages", "Hide error messages", "Hide most red error messages.", true),
				Tog("NoHitIndicators", "Hide portrait numbers", "Hide damage/healing numbers on portraits.", true),
				Tog("HideZoneText", "Hide zone name popup", "Hide the large zone name that pops up in the middle of the screen when you enter a new zone or subzone.", true),
				Tog("HideKeybindText", "Hide keybind text", "Hide hotkey text on action buttons.", true),
				Tog("HideMacroText", "Hide macro text", "Hide macro names on action buttons.", true),
				Hdr("Text size"),
				Tog("MailFontChange", "Resize mail text", "Change the font size of open-mail and send-mail body text.", true),
				Rng("LeaPlusMailFontSize", "Mail font size", nil, 10, 36, 1, true, parentOff("MailFontChange")),
				Tog("MailFontStyle", "Change mail font", "Choose a different font face for open-mail and send-mail body text.", true),
				attachExpand({
					type = "select",
					key = "MailFontFile",
					label = "Font",
					values = MailFontValues,
					hidden = parentOff("MailFontStyle"),
					requiresReload = true,
					disabled = function(a) return not a:IsEnabled() end,
				}),
				attachExpand({
					type = "description",
					label = "The quick brown fox 0123456789",
					fontSize = 16,
					fontFile = function(a)
						return a:Get("MailFontFile") or "Fonts\\FRIZQT__.TTF"
					end,
					hidden = parentOff("MailFontStyle"),
				}),
				attachExpand({
					type = "description",
					fontSize = "small",
					label = function(a)
						return tostring(a:Get("MailFontFile") or "Fonts\\FRIZQT__.TTF")
					end,
					hidden = parentOff("MailFontStyle"),
				}),
				Tog("QuestFontChange", "Resize quest text", nil, true),
				Rng("LeaPlusQuestFontSize", "Quest font size", nil, 10, 36, 1, true, parentOff("QuestFontChange")),
				Tog("BookFontChange", "Resize book text", nil, true),
				Rng("LeaPlusBookFontSize", "Book font size", nil, 10, 36, 1, true, parentOff("BookFontChange")),
			},
		},
		{
			id = "interface",
			label = "Interface",
			settings = {
				Hdr("Enhancements"),
				Tog("MinimapModder", "Enhance minimap", "Customise the minimap.", true),
				Tog("HideMiniZoomBtns", "Hide zoom buttons", nil, false, parentOff("MinimapModder")),
				Tog("HideMiniZoneText", "Hide zone text bar", nil, false, parentOff("MinimapModder")),
				Tog("HideMiniMapButton", "Hide world map button", nil, false, parentOff("MinimapModder")),
				Tog("HideMiniTracking", "Hide tracking button", nil, true, parentOff("MinimapModder")),
				Tog("HideMiniCalendar", "Hide calendar button", nil, true, parentOff("MinimapModder")),
				Tog("SquareMinimap", "Square minimap", nil, true, parentOff("MinimapModder")),
				Tog("ShowWhoPinged", "Show who pinged", nil, false, parentOff("MinimapModder")),
				Rng("MinimapScale", "Minimap scale", nil, 1, 2, 0.05, false, parentOff("MinimapModder")),
				Tog("TipModEnable", "Enhance tooltip", "Cursor tooltip positioning and scale.", true),
				Rng("LeaPlusTipSize", "Tooltip scale", nil, 0.5, 2, 0.05, false, parentOff("TipModEnable")),
				Tog("TipNoHealthBar", "Hide tooltip health bar", nil, true, parentOff("TipModEnable")),
				Tog("EnhanceQuestLog", "Enhance quest log", "Show quest levels in the log.", true),
				Tog("EnhanceQuestLevels", "Show quest levels", nil, false, parentOff("EnhanceQuestLog")),
				Tog("EnhanceProfessions", "Enhance professions", "Larger professions frame.", true),
				Hdr("Extras"),
				Tog("ShowVolume", "Show volume slider", "Master volume slider above the character frame.", false),
				Tog("ShowVanityControls", "Toggle helm / cloak", "Helm and cloak checkboxes on the character frame.", false),
				Tog("ShowFlightTimes", "Show flight times", "Flight progress bar; times are learned as you fly.", true),
				Rng("FlightBarScale", "Flight bar scale", nil, 1, 3, 0.1, false, parentOff("ShowFlightTimes")),
				Rng("FlightBarWidth", "Flight bar width", nil, 100, 460, 10, false, parentOff("ShowFlightTimes")),
				Tog("FlightBarBackground", "Flight bar background", nil, false, parentOff("ShowFlightTimes")),
				Tog("FlightBarDestination", "Show destination", nil, false, parentOff("ShowFlightTimes")),
				Tog("FlightBarFillBar", "Fill instead of drain", nil, false, parentOff("ShowFlightTimes")),
			},
		},
		{
			id = "frames",
			label = "Frames",
			settings = {
				Hdr("Features"),
				Tog("FrmEnabled", "Manage frames", "Move/scale player and target frames.", true),
				Tog("ManageBuffs", "Manage buffs", "Move/scale the buff frame.", true),
				Tog("ManageDeBuffs", "Manage debuffs", "Move/scale the debuff frame.", true),
				Tog("ManageWidget", "Manage widget", "Move/scale objective/PvP widget frames.", true),
				Tog("ManageFocus", "Manage focus", "Move/scale the focus frame.", true),
				Tog("ManageTimer", "Manage timer", "Move/scale mirror timers.", true),
				Tog("ManageDurability", "Manage durability", "Move/scale the durability frame.", true),
				Tog("ManageVehicle", "Manage vehicle", "Move/scale the vehicle seat indicator.", true),
				Tog("ManageTracker", "Manage quest tracker", "Move/scale the watch frame.", true),
				Tog("ClassColFrames", "Class colored frames", "Class-color player/target health bars.", true),
				Tog("ClassColPlayer", "Color player frame", nil, false, parentOff("ClassColFrames")),
				Tog("ClassColTarget", "Color target/focus", nil, false, parentOff("ClassColFrames")),
				{
					type = "execute",
					label = "Unlock managed frames",
					desc = "Show drag overlays on managed frames. Click again in the unlock control via Disable drag when done — use the toggle below.",
					func = function(a)
						ES.SetFrameUnlock(true)
						a:Print("Managed frames unlocked. Drag to move. Use Lock managed frames when done.")
					end,
					disabled = function(a) return not a:IsEnabled() end,
				},
				{
					type = "execute",
					label = "Lock managed frames",
					func = function(a)
						ES.SetFrameUnlock(false)
						a:Print("Managed frames locked.")
					end,
					disabled = function(a) return not a:IsEnabled() end,
				},
				Hdr("Visibility"),
				Tog("NoAlerts", "Hide alerts", "Hide achievement alert frames.", true),
				Tog("NoGryphons", "Hide gryphons", "Hide main bar end caps.", true),
				Tog("NoClassBar", "Hide stance bar", "Hide the stance/shapeshift bar.", true),
			},
		},
		{
			id = "system",
			label = "System",
			settings = {
				Hdr("Graphics and sound"),
				Tog("NoScreenGlow", "Disable screen glow"),
				Tog("NoScreenEffects", "Disable screen effects"),
				Tog("SetWeatherDensity", "Set weather density"),
				Rng("WeatherLevel", "Weather density", nil, 0, 3, 1, false, parentOff("SetWeatherDensity")),
				Tog("MaxCameraZoom", "Max camera zoom"),
				Tog("ViewPortEnable", "Enable viewport", "Black borders around the world.", true),
				Rng("ViewPortTop", "Viewport top", nil, 0, 300, 5, false, parentOff("ViewPortEnable")),
				Rng("ViewPortBottom", "Viewport bottom", nil, 0, 300, 5, false, parentOff("ViewPortEnable")),
				Tog("NoRestedEmotes", "Silence rested emotes", "Mute character emote sounds (includes rested)."),
				Hdr("Game options"),
				Tog("FasterLooting", "Faster auto loot", "Loot corpses much faster.", true),
				Tog("FasterMovieSkip", "Faster movie skip", "Press Escape to stop a movie without the confirm dialog.", true),
				Tog("CombatPlates", "Combat plates", "Show enemy nameplates in combat only.", true),
				Tog("EasyItemDestroy", "Easy item destroy", "Prefill DELETE when destroying items.", true),
			},
		},
	}
end
