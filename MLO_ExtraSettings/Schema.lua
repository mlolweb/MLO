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
				Tog("AutomateQuests", "Automate quests", "Accept and turn in quests for you. Quests that cost gold to turn in are skipped."),
				Tog("AutoQuestAvailable", "Accept available quests", "Automatically accept new quests from NPCs.", false, parentOff("AutomateQuests")),
				Tog("AutoQuestCompleted", "Turn in completed quests", "Automatically turn in finished quests.", false, parentOff("AutomateQuests")),
				Tog("AutoQuestShift", "Require override key", "On: hold the key below to automate. Off: hold that key to stop automation for a moment.", false, parentOff("AutomateQuests")),
				attachExpand({
					type = "select",
					key = "AutoQuestKey",
					label = "Override key",
					desc = "Which modifier key controls quest automation.",
					values = { [1] = "SHIFT", [2] = "ALT", [3] = "CONTROL" },
					sorting = { 1, 2, 3 },
					hidden = parentOff("AutomateQuests"),
					disabled = function(a) return not a:IsEnabled() end,
				}),
				Tog("AutomateGossip", "Automate gossip", "Auto-pick the only gossip option. Hold Alt for other NPCs; hold Shift to skip."),
				Tog("AutoAcceptSummon", "Accept summon", "Accept summons after 10 seconds when you are out of combat."),
				Tog("AutoAcceptRes", "Accept resurrection", "Accept resurrection offers automatically."),
				Tog("AutoResNoCombat", "Exclude combat resurrection", "Do not auto-accept resurrections offered during combat.", false, parentOff("AutoAcceptRes")),
				Tog("AutoReleasePvP", "Release in PvP", "Release spirit automatically after death in battlegrounds and arenas."),
				Tog("AutoReleaseNoAlterac", "Exclude Alterac Valley", "Do not auto-release in Alterac Valley.", false, parentOff("AutoReleasePvP")),
				Rng("AutoReleaseDelay", "Release delay (ms)", "How long to wait before releasing.", 200, 3000, 100, false, parentOff("AutoReleasePvP")),
				Hdr("Vendors"),
				Tog("AutoSellJunk", "Sell junk automatically", "Sell grey items when you open a merchant. Hold Shift to skip once."),
				Tog("AutoSellShowSummary", "Show vendor summary", "Print what was sold in chat.", false, parentOff("AutoSellJunk")),
				attachExpand({
					type = "input",
					key = "AutoSellExcludeList",
					label = "Sell exclusions (item IDs)",
					desc = "Comma-separated item IDs. Grey items listed here are kept; white items listed here are sold.",
					hidden = parentOff("AutoSellJunk"),
					disabled = function(a) return not a:IsEnabled() end,
				}),
				Tog("AutoRepairGear", "Repair automatically", "Repair your gear at merchants. Hold Shift to skip once."),
				Tog("AutoRepairGuildFunds", "Use guild funds if available", "Prefer guild bank repair when you can use it.", false, parentOff("AutoRepairGear")),
				Tog("AutoRepairShowSummary", "Show repair summary", "Print repair cost in chat.", false, parentOff("AutoRepairGear")),
				Hdr("Loot rolls"),
				Tog("SkipLootRollConfirm", "Skip roll-confirm windows", "Clicking Greed or Need on a loot roll applies immediately, without the confirm popup."),
				Tog("AutoGreedGreen", "Auto-greed on Green items", "Greed on uncommon (green) group loot rolls. Hold Shift to skip a roll."),
				Tog("AutoGreedBlue", "Auto-greed on Blue items", "Greed on rare (blue) group loot rolls. Hold Shift to skip a roll."),
				attachExpand({
					type = "custom",
					key = "AutoGreedFrozenOrb",
					height = 24,
					desc = "Greed on Frozen Orb group loot rolls. Hold Shift to skip a roll. Hover the item for its tooltip.",
					setup = function(host, adapter, entry)
						if ES.MountFrozenOrbToggle then ES.MountFrozenOrbToggle(host, adapter, entry) end
					end,
					refresh = function(host, adapter, entry)
						if ES.RefreshFrozenOrbToggle then ES.RefreshFrozenOrbToggle(host, adapter, entry) end
					end,
					teardown = function(host)
						if ES.UnmountFrozenOrbToggle then ES.UnmountFrozenOrbToggle(host) end
					end,
					disabled = function(a) return not a:IsEnabled() end,
				}),
			},
		},
		{
			id = "social",
			label = "Social",
			settings = {
				Hdr("Blocks"),
				Tog("NoDuelRequests", "Block duels", "Ignore duel requests unless they come from a friend."),
				Tog("NoPartyInvites", "Block party invites", "Ignore party invites unless they come from a friend."),
				Tog("NoGuildInvites", "Block guild invites", "Ignore guild invites unless they come from a friend."),
				Hdr("Groups"),
				Tog("AcceptPartyFriends", "Party from friends", "Automatically accept party invites from friends."),
				Tog("InviteFromWhisper", "Invite from whispers", "Invite anyone who whispers your keyword."),
				Tog("InviteFriendsOnly", "Restrict invites to friends", "Only invite from whispers if the sender is a friend.", false, parentOff("InviteFromWhisper")),
				attachExpand({
					type = "input",
					key = "InvKey",
					label = "Invite keyword",
					desc = "The whisper text that triggers an invite.",
					hidden = parentOff("InviteFromWhisper"),
					disabled = function(a) return not a:IsEnabled() end,
				}),
				Tog("FriendlyGuild", "Treat guild as friends", "Guild members count as friends for the options on this tab."),
			},
		},
		{
			id = "chat",
			label = "Chat",
			settings = {
				Hdr("Chat frame"),
				Tog("UseEasyChatResizing", "Use easy resizing", "Drag the General chat tab to resize the chat frame even when it is locked."),
				Tog("NoCombatLogTab", "Hide the combat log", "Hide the Combat Log tab. It must stay docked for this to work."),
				Tog("NoChatButtons", "Hide chat buttons", "Hide the buttons on the side of the chat frame."),
				Tog("UnclampChat", "Unclamp chat frame", "Let you drag the chat frame all the way to the screen edge."),
				Tog("MoveChatEditBoxToTop", "Move edit box to top", "Put the chat input box above the chat frame instead of below it."),
				Tog("MoreFontSizes", "More font sizes", "Add extra sizes to the chat font size menu."),
				Tog("AltClickInv", "Alt-click invite", "Alt-click a player name in chat to invite them."),
				Hdr("Mechanics"),
				Tog("NoStickyChat", "Disable sticky chat", "Opening chat does not stay on the last chat type you used."),
				Tog("UseArrowKeysInChat", "Use arrow keys in chat", "Arrow keys move the cursor in the chat input box."),
				Tog("NoChatFade", "Disable chat fade", "Keep chat text visible instead of fading it out."),
				Tog("UnivGroupColor", "Universal group color", "Use the same colour for party and raid chat."),
				Tog("ClassColorsInChat", "Use class colors in chat", "Show player names in their class colour."),
				Tog("RecentChatWindow", "Recent chat window", "Ctrl-click a chat tab to open a window with recent lines you can copy."),
				Tog("MaxChatHstory", "Increase chat history", "Keep up to 4096 lines of chat history."),
			},
		},
		{
			id = "text",
			label = "Text",
			settings = {
				Hdr("Visibility"),
				Tog("HideErrorMessages", "Hide error messages", "Hide most of the red error text that appears near the top of the screen."),
				Tog("NoHitIndicators", "Hide portrait numbers", "Hide floating damage and healing numbers on unit portraits."),
				Tog("HideZoneText", "Hide zone name popup", "Hide the large zone name that appears when you enter a new area."),
				Tog("HideKeybindText", "Hide keybind text", "Hide the hotkey letters on action buttons."),
				Tog("HideMacroText", "Hide macro text", "Hide macro names on action buttons."),
				Hdr("Text size"),
				Tog("MailFontChange", "Resize mail text", "Change the size of the text in open-mail and send-mail windows."),
				Rng("LeaPlusMailFontSize", "Mail font size", "Font size for mail body text.", 10, 36, 1, false, parentOff("MailFontChange")),
				Tog("MailFontStyle", "Change mail font", "Choose a different font for open-mail and send-mail body text."),
				attachExpand({
					type = "select",
					key = "MailFontFile",
					label = "Font",
					values = MailFontValues,
					hidden = parentOff("MailFontStyle"),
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
				Tog("QuestFontChange", "Resize quest text", "Change the size of quest window text."),
				Rng("LeaPlusQuestFontSize", "Quest font size", "Font size for quest text.", 10, 36, 1, false, parentOff("QuestFontChange")),
				Tog("BookFontChange", "Resize book text", "Change the size of in-game book and item text."),
				Rng("LeaPlusBookFontSize", "Book font size", "Font size for book text.", 10, 36, 1, false, parentOff("BookFontChange")),
			},
		},
		{
			id = "interface",
			label = "Interface",
			settings = {
				Hdr("Enhancements"),
				Tog("MinimapModder", "Enhance minimap", "Extra options for the minimap look and buttons."),
				Tog("HideMiniZoomBtns", "Hide zoom buttons", "Hide the + and − zoom buttons.", false, parentOff("MinimapModder")),
				Tog("HideMiniZoneText", "Hide zone text bar", "Hide the zone name under the minimap.", false, parentOff("MinimapModder")),
				Tog("HideMiniMapButton", "Hide world map button", "Hide the button that opens the world map.", false, parentOff("MinimapModder")),
				Tog("HideMiniTracking", "Hide tracking button", "Hide the tracking menu button. Right-click the minimap to open tracking.", false, parentOff("MinimapModder")),
				Tog("HideMiniCalendar", "Hide calendar button", "Hide the calendar button.", false, parentOff("MinimapModder")),
				Tog("SquareMinimap", "Square minimap", "Make the minimap square instead of round.", false, parentOff("MinimapModder")),
				Tog("ShowWhoPinged", "Show who pinged", "Show the name of whoever pinged the minimap.", false, parentOff("MinimapModder")),
				Rng("MinimapScale", "Minimap scale", "Size of the minimap.", 1, 2, 0.05, false, parentOff("MinimapModder")),
				Tog("TipModEnable", "Enhance tooltip", "Place the tooltip at the cursor and let you change its scale."),
				Rng("LeaPlusTipSize", "Tooltip scale", "Size of tooltips.", 0.5, 2, 0.05, false, parentOff("TipModEnable")),
				Tog("TipNoHealthBar", "Hide tooltip health bar", "Hide the health bar under unit tooltips.", false, parentOff("TipModEnable")),
				Tog("EnhanceQuestLog", "Enhance quest log", "Add a Collapse/Expand button and extra quest log options."),
				Tog("EnhanceQuestLevels", "Show quest levels", "Show each quest's level in the quest log list and detail pane.", false, parentOff("EnhanceQuestLog")),
				Tog("EnhanceProfessions", "Enhance professions", "Make the professions window larger, with the recipe list and details side by side."),
				Hdr("Extras"),
				Tog("ShowVolume", "Show volume slider", "Add a master volume slider above the character panel.", false),
				Tog("ShowVanityControls", "Toggle helm / cloak", "Add helm and cloak checkboxes on the character panel.", false),
				Tog("ShowFlightTimes", "Show flight times", "Show a flight progress bar. Times are learned as you fly routes.", false),
				Rng("FlightBarScale", "Flight bar scale", "Size of the flight progress bar.", 1, 3, 0.1, false, parentOff("ShowFlightTimes")),
				Rng("FlightBarWidth", "Flight bar width", "Width of the flight progress bar.", 100, 460, 10, false, parentOff("ShowFlightTimes")),
				Tog("FlightBarBackground", "Flight bar background", "Show a background behind the flight bar.", false, parentOff("ShowFlightTimes")),
				Tog("FlightBarDestination", "Show destination", "Show the flight destination name on the bar.", false, parentOff("ShowFlightTimes")),
				Tog("FlightBarFillBar", "Fill instead of drain", "Fill the bar as you fly, instead of draining it.", false, parentOff("ShowFlightTimes")),
			},
		},
		{
			id = "frames",
			label = "Frames",
			settings = {
				Hdr("Features"),
				Tog("FrmEnabled", "Manage player & target frames", "Let you move and scale the player and target frames."),
				Rng("FrmPlayerScale", "Player frame scale", "Size of the player frame.", 0.5, 2, 0.05, false, parentOff("FrmEnabled")),
				Rng("FrmTargetScale", "Target frame scale", "Size of the target frame.", 0.5, 2, 0.05, false, parentOff("FrmEnabled")),
				Tog("ManageBuffs", "Manage buffs", "Let you move and scale the buff frame."),
				Rng("BuffsScale", "Buff frame scale", "Size of the buff frame.", 0.5, 2, 0.05, false, parentOff("ManageBuffs")),
				Tog("ManageDeBuffs", "Manage debuffs", "Let you move and scale the debuff frame."),
				Rng("DebuffsScale", "Debuff frame scale", "Size of the debuff frame.", 0.5, 2, 0.05, false, parentOff("ManageDeBuffs")),
				Tog("ManageWidget", "Manage widget", "Let you move and scale objective and PvP widget frames."),
				Rng("WidgetFrameScale", "Widget frame scale", "Size of the objective / PvP widget frame.", 0.5, 2, 0.05, false, parentOff("ManageWidget")),
				Tog("ManageFocus", "Manage focus", "Let you move and scale the focus frame."),
				Rng("FocusFrameScale", "Focus frame scale", "Size of the focus frame.", 0.5, 2, 0.05, false, parentOff("ManageFocus")),
				Tog("ManageTimer", "Manage timer", "Let you move and scale breath and other mirror timers."),
				Rng("TimerFrameScale", "Timer frame scale", "Size of breath and other mirror timers.", 0.5, 2, 0.05, false, parentOff("ManageTimer")),
				Tog("ManageDurability", "Manage durability", "Let you move and scale the durability frame."),
				Rng("DurabilityFrameScale", "Durability frame scale", "Size of the durability frame.", 0.5, 2, 0.05, false, parentOff("ManageDurability")),
				Tog("ManageVehicle", "Manage vehicle", "Let you move and scale the vehicle seat indicator."),
				Rng("VehicleFrameScale", "Vehicle frame scale", "Size of the vehicle seat indicator.", 0.5, 2, 0.05, false, parentOff("ManageVehicle")),
				Tog("ManageTracker", "Manage quest tracker", "Let you move and scale the quest tracker."),
				Rng("TrackerFrameScale", "Quest tracker scale", "Size of the quest tracker.", 0.5, 2, 0.05, false, parentOff("ManageTracker")),
				Tog("ClassColFrames", "Class colored frames", "Colour unit frames by class."),
				Tog("ClassColPlayer", "Color player frame", "Use your class colour on the player frame.", false, parentOff("ClassColFrames")),
				Tog("ClassColTarget", "Color target/focus", "Use class colour on the target and focus frames.", false, parentOff("ClassColFrames")),
				{
					type = "execute",
					label = "Unlock managed frames",
					desc = "Show drag handles on managed frames. Drag a handle to move. Use the mouse wheel on a handle to scale. Use Lock managed frames when you are done.",
					func = function(a)
						ES.SetFrameUnlock(true)
						a:Print("Managed frames unlocked. Drag to move, mouse wheel to scale. Use Lock managed frames when done.")
					end,
					disabled = function(a) return not a:IsEnabled() end,
				},
				{
					type = "execute",
					label = "Lock managed frames",
					desc = "Hide drag handles and lock managed frames in place.",
					func = function(a)
						ES.SetFrameUnlock(false)
						a:Print("Managed frames locked.")
					end,
					disabled = function(a) return not a:IsEnabled() end,
				},
				Hdr("Visibility"),
				Tog("NoAlerts", "Hide alerts", "Hide achievement pop-up alerts."),
				Tog("NoGryphons", "Hide gryphons", "Hide the gryphon decorations on the main action bar."),
				Tog("NoClassBar", "Hide stance bar", "Hide the stance / shapeshift bar."),
			},
		},
		{
			id = "system",
			label = "System",
			settings = {
				Hdr("Graphics and sound"),
				Tog("NoScreenGlow", "Disable screen glow", "Turn off the full-screen glow effect."),
				Tog("NoScreenEffects", "Disable screen effects", "Turn off full-screen effect overlays."),
				Tog("SetWeatherDensity", "Set weather density", "Override the weather particle density. You can \"calm down\" stormy rain/snow effects."),
				Rng("WeatherLevel", "Weather density", "How dense weather effects are (0 is off).", 0, 3, 1, false, parentOff("SetWeatherDensity")),
				Tog("MaxCameraZoom", "Max camera zoom", "Allow the maximum camera distance."),
				Tog("ViewPortEnable", "Enable viewport", "Add black bars at the top and/or bottom of the world view."),
				Rng("ViewPortTop", "Viewport top", "Height of the top black bar.", 0, 300, 5, false, parentOff("ViewPortEnable")),
				Rng("ViewPortBottom", "Viewport bottom", "Height of the bottom black bar.", 0, 300, 5, false, parentOff("ViewPortEnable")),
				Tog("NoRestedEmotes", "Silence rested emotes", "Mute character emote sounds, including the rested yawn."),
				Hdr("Game options"),
				Tog("FasterLooting", "Faster auto loot", "When auto loot is on, pick up every loot slot as soon as the loot window opens, instead of waiting for the default loot delay. The corpse is emptied automatically until nothing is left or your bags are full."),
				Tog("FasterMovieSkip", "Faster movie skip", "Press Escape to stop a movie without a confirm dialog."),
				Tog("CombatPlates", "Combat plates", "Show enemy nameplates only while you are in combat."),
				Tog("EasyItemDestroy", "Easy item destroy", "Prefill DELETE in the destroy-item confirm box."),
			},
		},
	}
end
