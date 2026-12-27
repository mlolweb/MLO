-- MLO - ui/Pages.lua: built-in About and Profiles pages
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U, T = ns.MLO, ns.Util, ns.Theme

local Pages = {}
ns.Pages = Pages

local function G() return ns.db.profile.general end

local function adapter(t)
	function t:Get(key) return nil end
	function t:Set(key, value) end
	return t
end

local DISCORD_URL = "https://discord.com/users/1527435740315652380"
local CURSEFORGE_URL = "https://www.curseforge.com/wow/addons/mlo"

local function FeatureListLabel()
	local hex = ns.accentHex or "3f9eff"
	local lines = {}
	local fv = MLO.FeatureVersions or {}
	if ns.Features and ns.Features.Iterate then
		for _, f in ns.Features.Iterate() do
			local ver = fv[f.id]
			local label = (ns.Features.DisplayName and ns.Features.DisplayName(f.id)) or f.name
			local row = "|cff" .. hex .. "•|r  |cffffffff" .. tostring(label) .. "|r"
			if ver and tostring(ver) ~= "" then
				row = row .. "   |cff909098v" .. tostring(ver) .. "|r"
			end
			lines[#lines + 1] = row
		end
	end
	if #lines == 0 then
		return "|cff909098No features registered.|r"
	end
	return table.concat(lines, "\n\n")
end

local function AboutTab()
	local tab = {}
	if ns.VersionSync and ns.VersionSync.HasNewFeature and ns.VersionSync.HasNewFeature() then
		tab[#tab + 1] = { type = "description", label = "New feature available", fontSize = 13, topPadding = 4 }
		tab[#tab + 1] = {
			type = "execute",
			label = "Download",
			func = function()
				if ns.Widgets and ns.Widgets.ShowUrlPopup then
					local url = CURSEFORGE_URL
					if ns.VersionSync.GetDownloadUrl then
						local fromSync = ns.VersionSync.GetDownloadUrl()
						if type(fromSync) == "string" and fromSync ~= "" then url = fromSync end
					end
					ns.Widgets.ShowUrlPopup("Download", "Download the latest MLO from CurseForge.", url)
				end
			end,
		}
	end
	tab[#tab + 1] = { type = "header", label = "Current features developed" }
	tab[#tab + 1] = { type = "description", label = FeatureListLabel, fontSize = 13, topPadding = 4 }
	tab[#tab + 1] = {
		type = "linktext",
		fontSize = 13,
		topPadding = 22,
		prefix = "Feature request or bug report? Send a message on ",
		link = "Discord",
		suffix = ".",
		onClick = function()
			if ns.Widgets and ns.Widgets.ShowUrlPopup then
				ns.Widgets.ShowUrlPopup(
					"Discord",
					"Send a feature request or bug report to Sorcher on Discord.",
					DISCORD_URL
				)
			end
		end,
	}
	tab[#tab + 1] = {
		type = "linktext",
		fontSize = 13,
		topPadding = 12,
		prefix = "Visit ",
		link = "project page",
		suffix = " at curseforge.com for more information.",
		onClick = function()
			if ns.Widgets and ns.Widgets.ShowUrlPopup then
				ns.Widgets.ShowUrlPopup(
					"Project page",
					"Visit the MLO project page on CurseForge for more information.",
					CURSEFORGE_URL
				)
			end
		end,
	}
	return tab
end

local AppearanceTab = {
	{ type = "color", label = "Accent colour", desc = "Highlight colour used across the MLO window.",
		get = function() return G().accent end,
		set = function(_, v)
			G().accent = v
			local r, g, b = U.ColorGet(v)
			T.SetAccent(r, g, b)
		end },
	{ type = "range", label = "Window scale", min = 0.7, max = 1.5, step = 0.05, isPercent = true, live = false,
		desc = "Size of the MLO window. Applied when you release the slider.",
		get = function() return G().scale end,
		set = function(_, v) G().scale = v; if ns.Window then ns.Window.ApplyScale() end end },
	{ type = "execute", label = "Reset window position", desc = "Moves the window back to the centre of the screen.",
		func = function() if ns.Window then ns.Window.ResetPosition() end end },
	{ type = "header", label = "Minimap" },
	{ type = "toggle", label = "Show minimap button", desc = "Left-click: toggle the window. Right-click: About page. Drag: move it around the minimap.",
		get = function() return not G().minimap.hide end,
		set = function(_, v) G().minimap.hide = not v; ns.Minimap.Update() end },
	{ type = "header", label = "Chat" },
	{ type = "toggle", label = "Show load message", desc = "Show the MLO load line in chat when you log in.",
		get = function() return G().loginMessage end,
		set = function(_, v) G().loginMessage = v and true or false end },
}

Pages.General = adapter({
	id = "__general",
	name = "About",
	pageTitle = "MLO - 3.3.5a toolkit",
	desc = "The best of several addons, rebuilt from scratch in one modern window — lighter, with the missing pieces added.",
	version = MLO.version,
	settings = {},
	settingsTabs = {
		{ id = "about", label = "Info", settings = AboutTab },
		{ id = "appearance", label = "Appearance", settings = AppearanceTab },
	},
})

local function others()
	local t = {}
	local cur = ns.DB.CurrentProfile()
	for _, name in ipairs(ns.DB.GetProfiles()) do
		if name ~= cur then t[name] = name end
	end
	return t
end

Pages.Profiles = adapter({
	id = "__profiles",
	name = "Profiles",
	desc = "Profiles are shared by all characters on this account. Each character picks which profile it uses. Changing, copying, or resetting a profile needs a UI reload.",
	version = "",
	settings = {
		{ type = "description", label = function() return "Character: |cffffffff" .. ns.DB.CharKey() .. "|r" end },
		{ type = "select", label = "Active profile", desc = "Profile used by this character. Reload the UI after switching.",
			values = function()
				local t = {}
				for _, name in ipairs(ns.DB.GetProfiles()) do t[name] = name end
				return t
			end,
			get = function() return ns.DB.CurrentProfile() end,
			set = function(_, v) if v and v ~= ns.DB.CurrentProfile() then ns.DB.SetProfile(v) end end },
		{ type = "input", label = "New profile", desc = "Type a name and press Enter. The new profile starts with default settings and becomes active. Reload the UI after creating it.",
			maxLetters = 48,
			get = function() return "" end,
			set = function(_, v)
				v = U.Trim(v)
				if v ~= "" then ns.DB.SetProfile(v); MLO:Print("Profile '" .. v .. "' is now active.") end
			end },
		{ type = "header", label = "Manage" },
		{ type = "select", label = "Copy from", desc = "Copy all settings from another profile into the active one. Reload the UI afterwards.", placeholder = "Choose a profile...",
			values = others,
			disabled = function() return next(others()) == nil end,
			get = function() return nil end,
			set = function(_, v)
				if not v then return end
				ns.Confirm("Copy '" .. v .. "' into '" .. ns.DB.CurrentProfile() .. "'? Current settings are overwritten.", function()
					ns.DB.CopyProfile(v)
					MLO:Print("Copied profile '" .. v .. "'.")
				end)
			end },
		{ type = "select", label = "Delete profile", desc = "Delete a profile that is not active.", placeholder = "Choose a profile...",
			values = others,
			disabled = function() return next(others()) == nil end,
			get = function() return nil end,
			set = function(_, v)
				if not v then return end
				ns.Confirm("Delete profile '" .. v .. "'?", function()
					ns.DB.DeleteProfile(v)
					MLO:Print("Deleted profile '" .. v .. "'.")
				end)
			end },
		{ type = "execute", label = "Reset profile", desc = "Reset the active profile to defaults, including every feature's settings. Reload the UI afterwards.",
			confirm = function() return "Reset the profile '" .. ns.DB.CurrentProfile() .. "' to defaults?" end,
			func = function() ns.DB.ResetProfile(); MLO:Print("Profile reset.") end },
	},
})
