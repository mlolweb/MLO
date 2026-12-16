-- MLO - ui/Pages.lua: built-in Settings and Profiles pages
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

Pages.General = adapter({
	id = "__general",
	name = "Settings",
	desc = "Appearance and behaviour of the MLO hub. These settings are part of the active profile.",
	version = MLO.version,
	settings = {
		{ type = "header", label = "Appearance" },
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
		{ type = "toggle", label = "Show minimap button", desc = "Left-click: toggle the window. Right-click: Settings page. Drag: move it around the minimap.",
			get = function() return not G().minimap.hide end,
			set = function(_, v) G().minimap.hide = not v; ns.Minimap.Update() end },
		{ type = "header", label = "Chat" },
		{ type = "toggle", label = "Show load message", desc = "Print the MLO version and author line in chat at login.",
			get = function() return G().loginMessage end,
			set = function(_, v) G().loginMessage = v and true or false end },
		{ type = "header", label = "Info" },
		{ type = "description", label = function()
			return "Key binding: Key Bindings > MLO > Toggle MLO window.\nSlash commands: /mlo help\nDouble-click window-border to collapse page.\nCreated by Sorcher @ Icecrown"
		end },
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
	desc = "Profiles are shared by all characters on this account. Each character picks which profile it uses.",
	version = "",
	settings = {
		{ type = "description", label = function() return "Character: |cffffffff" .. ns.DB.CharKey() .. "|r" end },
		{ type = "select", label = "Active profile", desc = "Profile used by this character.",
			values = function()
				local t = {}
				for _, name in ipairs(ns.DB.GetProfiles()) do t[name] = name end
				return t
			end,
			get = function() return ns.DB.CurrentProfile() end,
			set = function(_, v) if v and v ~= ns.DB.CurrentProfile() then ns.DB.SetProfile(v) end end },
		{ type = "input", label = "New profile", desc = "Type a name and press Enter. The new profile starts with default settings and becomes active.",
			maxLetters = 48,
			get = function() return "" end,
			set = function(_, v)
				v = U.Trim(v)
				if v ~= "" then ns.DB.SetProfile(v); MLO:Print("Profile '" .. v .. "' is now active.") end
			end },
		{ type = "header", label = "Manage" },
		{ type = "select", label = "Copy from", desc = "Copy all settings from another profile into the active one.", placeholder = "Choose a profile...",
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
		{ type = "execute", label = "Reset profile", desc = "Reset the active profile to defaults (all plugins).",
			confirm = function() return "Reset the profile '" .. ns.DB.CurrentProfile() .. "' to defaults?" end,
			func = function() ns.DB.ResetProfile(); MLO:Print("Profile reset.") end },
	},
})
