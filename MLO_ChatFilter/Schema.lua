-- MLO Chat Filter - settingsTabs schema
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local CF = ns.ChatFilter or {}
ns.ChatFilter = CF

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
	return e
end

local function OnEnabled(a)
	return not a:IsEnabled()
end

local function Tog(key, label, desc, hidden)
	return attachExpand({
		type = "toggle",
		key = key,
		label = label,
		desc = desc,
		hidden = hidden,
		disabled = OnEnabled,
	})
end

local function Hdr(label)
	return { type = "header", label = label }
end

local function Rng(key, label, desc, minV, maxV, step, hidden)
	return attachExpand({
		type = "range",
		key = key,
		label = label,
		desc = desc,
		min = minV,
		max = maxV,
		step = step,
		hidden = hidden,
		disabled = OnEnabled,
	})
end

local function ScopeValues()
	local t = {}
	for i = 1, #CF.SCOPES do
		local id = CF.SCOPES[i]
		t[id] = CF.SCOPE_LABEL[id] or id
	end
	return t
end

local function LangChannelToggles(prefix)
	local list = {}
	local channels = CF.LANG_CHANNELS or {}
	local labels = CF.LANG_CHANNEL_LABEL or {}
	local i
	for i = 1, #channels do
		local ch = channels[i]
		local name = labels[ch] or ch
		local e = Tog(prefix .. "_" .. ch, name,
			"Also filter " .. name .. " for this language.",
			parentOff(prefix))
		e.width = "half"
		e.indent = 22
		if i == 1 then e.topPadding = 10 end
		if i == #channels then e.bottomPadding = 14 end
		list[#list + 1] = e
	end
	return list
end

local function AppendAll(dst, src)
	local i
	for i = 1, #src do
		dst[#dst + 1] = src[i]
	end
end

function CF.BuildSettingsTabs()
	local languagesSettings = {
		Hdr("Languages"),
		{
			type = "description",
			fontSize = "small",
			label = "Hide chat in the languages you turn on. Party, raid, guild and battleground are never filtered. Each language has its own channel list below it. Languages that use the Latin alphabet only hide a line when it has two or more matching words, so a single greeting stays visible.",
		},
		Tog("langRussian", "Russian",
			"Hide messages written with Cyrillic letters."),
	}
	AppendAll(languagesSettings, LangChannelToggles("langRussian"))
	languagesSettings[#languagesSettings + 1] = Tog("langBulgarian", "Bulgarian",
		"Hide Bulgarian chat. Needs two or more Bulgarian words in the line.")
	AppendAll(languagesSettings, LangChannelToggles("langBulgarian"))
	languagesSettings[#languagesSettings + 1] = Tog("langFrench", "French",
		"Hide French chat. Needs two or more French words in the line.")
	AppendAll(languagesSettings, LangChannelToggles("langFrench"))
	languagesSettings[#languagesSettings + 1] = Tog("langHungarian", "Hungarian",
		"Hide Hungarian chat. Needs two or more Hungarian words in the line.")
	AppendAll(languagesSettings, LangChannelToggles("langHungarian"))
	languagesSettings[#languagesSettings + 1] = Tog("langLithuanian", "Lithuanian",
		"Hide Lithuanian chat. Needs two or more Lithuanian words in the line.")
	AppendAll(languagesSettings, LangChannelToggles("langLithuanian"))
	languagesSettings[#languagesSettings + 1] = Tog("langIranian", "Iranian",
		"Hide Iranian / Farsi chat written in Latin letters. Needs two or more matching words in the line.")
	AppendAll(languagesSettings, LangChannelToggles("langIranian"))
	languagesSettings[#languagesSettings + 1] = Tog("langTurkish", "Turkish",
		"Hide Turkish chat. Needs two or more Turkish words in the line.")
	AppendAll(languagesSettings, LangChannelToggles("langTurkish"))
	languagesSettings[#languagesSettings + 1] = Tog("langCzech", "Czech / Slovak",
		"Hide Czech and Slovak chat. Needs two or more matching words in the line.")
	AppendAll(languagesSettings, LangChannelToggles("langCzech"))
	languagesSettings[#languagesSettings + 1] = Tog("langLatin", "Latin",
		"Hide Latin American Spanish and Portuguese. Needs two or more matching words in the line.")
	AppendAll(languagesSettings, LangChannelToggles("langLatin"))

	return {
		{
			id = "filter",
			label = "Filter",
			settings = {
				Hdr("Global list"),
				{
					type = "description",
					fontSize = "small",
					label = CF.RULE_HINT or "Commas separate rules. + = AND, | = OR, !word = NOT, =word = whole word.",
				},
				{
					type = "execute",
					label = "Edit global list",
					desc = "Open the shared filter list that applies across the channels you choose below.",
					func = function()
						CF.EditGlobalList()
					end,
					disabled = OnEnabled,
				},
				attachExpand({
					type = "select",
					key = "globalScope",
					label = "Apply global list to",
					desc = "Which chat channels use the global filter list.",
					values = ScopeValues,
					sorting = CF.SCOPES,
					disabled = OnEnabled,
				}),
				Hdr("Exceptions"),
				Tog("hideOpposite", "Hide opposite faction in Dalaran",
					"While you are in Dalaran, hide chat spoken in the other faction's languages."),
				Tog("whitelist", "Never filter friends, guild, party and raid",
					"Always show messages and whispers from these players. Guild, officer, party, raid and battleground chat is never filtered."),
				Tog("filterWhispers", "Filter whispers from strangers",
					"Apply the global list and chat buttons to whispers from people you do not know."),
			},
		},
		{
			id = "buttons",
			label = "Buttons",
			settings = {
				Hdr("Chat buttons"),
				{
					type = "description",
					fontSize = "small",
					label = "Buttons sit above your chat tabs. Grey hides matching lines; green shows them. Set order, name, filter and channel scope, then Save. Clear the name and Save to remove a button.",
				},
				Tog("buttonsVisible", "Show chat buttons",
					"Show the filter buttons above the chat frame."),
				{
					type = "custom",
					height = 340,
					setup = function(host)
						CF.ButtonsEditorMount(host)
					end,
					refresh = function()
						CF.ButtonsEditorRefresh()
					end,
					teardown = function()
						CF.ButtonsEditorUnmount()
					end,
				},
			},
		},
		{
			id = "languages",
			label = "Languages",
			settings = languagesSettings,
		},
		{
			id = "ignore",
			label = "Ignore",
			settings = {
				Hdr("Soft-ignore"),
				{
					type = "description",
					fontSize = "small",
					label = "Hide chat from listed players without using Blizzard's ignore list. Shared by every character on the account. They are not notified. Party, raid, guild and battleground chat is still shown.\n\nAdd a name in the box below, use /mlo chatfilter ignore <name>, or Shift+click a player name in chat while this tab is open to fill the box.",
				},
				{
					type = "custom",
					height = 200,
					setup = function(host)
						CF.IgnoreEditorMount(host)
					end,
					refresh = function()
						CF.IgnoreEditorRefresh()
					end,
					teardown = function()
						CF.IgnoreEditorUnmount()
					end,
				},
			},
		},
		{
			id = "tools",
			label = "Tools",
			settings = {
				Hdr("Anti-spam"),
				Tog("throttleDupes", "Hide repeated messages",
					"Hide the same line from the same player when it is sent again within the time window. Short replies, whispers, and group channels are not affected."),
				Rng("throttleWindow", "Repeat window (seconds)",
					"How long to keep hiding that repeated line after it was first shown.",
					0, 30, 1, parentOff("throttleDupes")),
				Hdr("Test"),
				{
					type = "description",
					fontSize = "small",
					label = "Type a chat line and press Test to see whether your current filters would hide it. The test treats the line as coming from a stranger.",
				},
				{
					type = "custom",
					height = 56,
					setup = function(host)
						CF.TestEditorMount(host)
					end,
					refresh = function()
						CF.TestEditorRefresh()
					end,
					teardown = function()
						CF.TestEditorUnmount()
					end,
				},
				Hdr("Session"),
				{
					type = "execute",
					label = "Log",
					desc = "Show lines hidden during this session.",
					func = function() CF.ShowLogPopup() end,
					disabled = OnEnabled,
				},
				Hdr("Backup"),
				{
					type = "execute",
					label = "Export",
					desc = "Copy your global list and buttons as text you can save or share.",
					width = "half",
					func = function() CF.ShowExportPopup() end,
					disabled = OnEnabled,
				},
				{
					type = "execute",
					label = "Import",
					desc = "Paste export text from Chat Filter (or ChatFilterX) to replace your list and buttons.",
					width = "half",
					func = function() CF.ShowImportPopup() end,
					disabled = OnEnabled,
				},
				Hdr("Defaults"),
				{
					type = "execute",
					label = "Restore defaults",
					desc = "Replace your rules and buttons with the ones that ship with Chat Filter.",
					confirm = "Restore Chat Filter default rules and buttons?",
					func = function()
						CF.ResetDefaults()
					end,
					disabled = OnEnabled,
				},
			},
		},
		{
			id = "stats",
			label = "Stats",
			settings = {
				Hdr("Hidden chat"),
				{
					type = "description",
					fontSize = "small",
					label = "How many lines Chat Filter has hidden. This Session clears when you reload the UI. All Time is saved for your account and keeps growing.",
				},
				{
					type = "custom",
					height = function()
						local n = 7
						if CF.GetChannels then
							n = math.max(n, #(CF.GetChannels() or {}))
						end
						local life = CF.GetLifetimeStats and CF.GetLifetimeStats()
						local orphan = 0
						if life and type(life.buttons) == "table" and CF.StatsButtonRows then
							orphan = math.max(0, #CF.StatsButtonRows(life) - n)
						end
						local block = 28 + 22 + (5 * 18) + 22 + ((n + orphan) * 24) + 16
						return math.max(320, block * 2 + 12)
					end,
					setup = function(host)
						CF.StatsEditorMount(host)
					end,
					refresh = function()
						CF.StatsEditorRefresh()
					end,
					teardown = function()
						CF.StatsEditorUnmount()
					end,
				},
				{
					type = "execute",
					label = "Reset All-Time",
					desc = "Clear the All Time counters. This Session is left as it is.",
					confirm = "Reset Chat Filter all-time stats? This cannot be undone.",
					func = function()
						if CF.ResetLifetimeStats then CF.ResetLifetimeStats() end
						if CF.StatsEditorRefresh then CF.StatsEditorRefresh() end
						if ns.Window and ns.Window.RefreshAll then ns.Window.RefreshAll() end
					end,
					disabled = OnEnabled,
				},
			},
		},
	}
end
