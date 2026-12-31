-- MLO - core/DB.lua: AceDB-3.0 profiles (account-wide, each character picks one)
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U = ns.MLO, ns.Util

local DB = {}
ns.DB = DB

local type, pairs, ipairs, sort = type, pairs, ipairs, table.sort

local defaults = {
	profile = {
		general = {
			accent = { r = 0.25, g = 0.62, b = 1.0, a = 1 },
			scale = 1,
			minimap = { hide = false, angle = 200 },
			loginMessage = true,
		},
		plugins = {},
		-- Per-profile window chrome: favorites and visual-only feature names.
		ui = {
			favorites = {},
			favoriteOrder = {},
			displayNames = {},
		},
	},
	global = {
		window = {
			lastPage = "__general",
			lastTab = nil,
			restoreOpen = false,
		},
		-- Account-wide Chat Filter data (shared by every character / profile).
		chatfilter = {
			softIgnore = {}, -- [lowerName] = displayName
			-- Hidden-message totals across every session / character.
			lifetime = {
				total = 0,
				global = 0,
				throttle = 0,
				faction = 0,
				ignore = 0,
				language = 0,
				buttons = {}, -- [buttonName] = count
			},
		},
		-- Per-class action-bar profiles for UI & Talents Swap.
		uitswap = {
			importedFromABS = false,
			recreateMacros = true,
			sets = {},
			talentSets = {},
		},
	},
	char = {
		uitswap = {
			active = "",
			talentActive = "",
		},
	},
}
DB.defaults = defaults
DB.DB_VERSION = 1

local function PluginDefaults(P)
	return { enabled = P.defaultEnabled, settings = U.DeepCopy(P.defaults) }
end

function DB.Init()
	if ns.db then return ns.db end
	if ns.Features and ns.Features.SeedDefaults then
		ns.Features.SeedDefaults(defaults)
	end
	for _, P in ipairs(ns.Plugins.order) do
		defaults.profile.plugins[P.id] = PluginDefaults(P)
	end
	local db = LibStub("AceDB-3.0"):New("MLODB", defaults, "Default")
	ns.db = db
	MLO.db = db
	db.global.dbVersion = DB.DB_VERSION
	db.RegisterCallback(DB, "OnProfileChanged", "ProfileUpdated")
	db.RegisterCallback(DB, "OnProfileCopied", "ProfileUpdated")
	db.RegisterCallback(DB, "OnProfileReset", "ProfileUpdated")
	db.RegisterCallback(DB, "OnProfileDeleted", "ProfileListChanged")
	return db
end

-- Late registration: extend the live defaults table (AceDB keeps a reference to it, so
-- logout cleanup and other profiles see it) and fill the current profile in place.
function DB.AddPlugin(P)
	local d = PluginDefaults(P)
	defaults.profile.plugins[P.id] = d
	local plugins = ns.db.profile.plugins
	if type(plugins[P.id]) ~= "table" then plugins[P.id] = {} end
	U.CopyDefaults(plugins[P.id], d)
end

function DB:ProfileUpdated()
	-- After login, copy/switch/reset writes the new profile, then Reload UI applies it.
	-- Mid-session LoadAddOn left features (Nameplates) half-started.
	local defer = ns.loggedIn and true or false
	if not defer and ns.Features and ns.Features.LoadEnabled then
		ns.Features.LoadEnabled()
	end
	ns.Plugins.OnProfileChanged(defer)
	if ns.Theme then ns.Theme.ApplyGeneral() end
	MLO:SendMessage("MLO_ProfileChanged", ns.db:GetCurrentProfile())
	if ns.Window then ns.Window.RefreshAll() end
	if defer then
		if ns.Renderer and ns.Renderer.OnProfileNeedsReload then
			ns.Renderer.OnProfileNeedsReload()
		else
			ns.needsReload = true
			if ns.Window and ns.Window.ShowReloadBanner then
				ns.Window.ShowReloadBanner()
			end
		end
	end
end

function DB:ProfileListChanged()
	if ns.Window then ns.Window.RefreshAll() end
end

function DB.General() return ns.db.profile.general end

function DB.GetProfiles()
	local list = ns.db:GetProfiles({})
	sort(list, function(a, b) return a:lower() < b:lower() end)
	return list
end

function DB.CurrentProfile() return ns.db:GetCurrentProfile() end
function DB.SetProfile(name) ns.db:SetProfile(name) end
function DB.CopyProfile(name) ns.db:CopyProfile(name) end
function DB.DeleteProfile(name) ns.db:DeleteProfile(name) end
function DB.ResetProfile() ns.db:ResetProfile() end
function DB.CharKey() return ns.db.keys and ns.db.keys.char or "" end
