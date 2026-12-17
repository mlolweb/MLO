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
		local e = Tog(prefix .. "_" .. ch, labels[ch] or ch,
			"Hide matching " .. (labels[ch] or ch) .. " messages for this language.",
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
			label = "Hide messages based on languages. Party, raid, guild and battleground chat is never filtered. Each language has its own channel list. Latin, French, Bulgarian, Hungarian and Lithuanian need two or more of their own words, so one casual word is not hidden.",
		},
		Tog("langRussian", "Russian",
			"Hide messages that contain Cyrillic (Russian) script."),
	}
	AppendAll(languagesSettings, LangChannelToggles("langRussian"))
	languagesSettings[#languagesSettings + 1] = Tog("langBulgarian", "Bulgarian",
		"Hide Bulgarian recruitment chat written in Latin letters. Needs two or more Bulgarian words.")
	AppendAll(languagesSettings, LangChannelToggles("langBulgarian"))
	languagesSettings[#languagesSettings + 1] = Tog("langFrench", "French",
		"Hide French recruitment chat. Needs two or more French words.")
	AppendAll(languagesSettings, LangChannelToggles("langFrench"))
	languagesSettings[#languagesSettings + 1] = Tog("langHungarian", "Hungarian",
		"Hide Hungarian recruitment chat. Needs two or more Hungarian words.")
	AppendAll(languagesSettings, LangChannelToggles("langHungarian"))
	languagesSettings[#languagesSettings + 1] = Tog("langLithuanian", "Lithuanian",
		"Hide Lithuanian recruitment chat. Needs two or more Lithuanian words.")
	AppendAll(languagesSettings, LangChannelToggles("langLithuanian"))
	languagesSettings[#languagesSettings + 1] = Tog("langLatin", "Latin",
		"Hide Latin American Spanish and Portuguese. Needs two or more of those words.")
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
					label = "Global filter",
					desc = "Edit the global filter list. Commas separate rules; + = AND, | = OR, !word = NOT, =word = whole word.",
					func = function()
						CF.EditGlobalList()
					end,
					disabled = OnEnabled,
				},
				attachExpand({
					type = "select",
					key = "globalScope",
					label = "Global list channels",
					desc = "Which chat channels the global list applies to.",
					values = ScopeValues,
					sorting = CF.SCOPES,
					disabled = OnEnabled,
				}),
				Hdr("Exceptions"),
				Tog("hideOpposite", "Hide opposite faction in Dalaran",
					"Hides chat in the other faction's languages while you are in Dalaran."),
				Tog("whitelist", "Never filter friends, guild, party and raid",
					"Messages and whispers from these players are always shown. Guild, officer, party, raid and battleground chat is never filtered."),
				Tog("filterWhispers", "Filter whispers from strangers",
					"Applies the global list and chat buttons to whispers."),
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
					label = "Grey button = matches hidden, green = shown. Clear the name and Save to remove. Order, name, Filter…, channel scope, then Save.",
				},
				Tog("buttonsVisible", "Show chat buttons",
					"Show the filter buttons above the chat tabs."),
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
					label = "Account-wide mute beyond Blizzard's ignore list. Shared by all characters. Silent (they are not told). Party, raid, guild and battleground chat is still shown. Add names below, with /mlo chatfilter ignore <name>, or Shift+click a player name in chat while this tab is open (fills the box, same idea as Blizzard's Add Ignore dialog). Right-click menu items are not used — they block Target.",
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
				Tog("throttleDupes", "Throttle duplicated messages",
					"Hides repeats of the same line from the same player for the time window. Very short replies, whispers and group channels are never throttled."),
				Rng("throttleWindow", "Duplicate window (seconds)",
					"Window starts when a line is first allowed and is not extended by hidden repeats.",
					0, 30, 1, parentOff("throttleDupes")),
				Hdr("Test"),
				{
					type = "description",
					fontSize = "small",
					label = "Runs the line through the live filters as a message from a stranger in every channel type.",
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
					desc = "Show recently hidden lines.",
					width = "half",
					func = function() CF.ShowLogPopup() end,
					disabled = OnEnabled,
				},
				{
					type = "execute",
					label = "Export",
					desc = "Copy global list and buttons as text.",
					width = "half",
					func = function() CF.ShowExportPopup() end,
					disabled = OnEnabled,
				},
				{
					type = "execute",
					label = "Import",
					desc = "Paste Chat Filter / ChatFilterX export text.",
					width = "half",
					func = function() CF.ShowImportPopup() end,
					disabled = OnEnabled,
				},
				Hdr("Defaults"),
				{
					type = "execute",
					label = "Restore defaults",
					desc = "Replace rules and buttons with the shipped defaults.",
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
				Hdr("Filter Stats"),
				{
					type = "description",
					fontSize = "small",
					label = "How many chat lines Chat Filter hid. This Session resets on reload. All Time is account-wide and kept across sessions.",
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
						-- Two blocks (session + all-time): title, total, 5 cats, Buttons header, rows.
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
					desc = "Clear the account-wide All Time counters. This Session is not changed.",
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
