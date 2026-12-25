-- MLO - core/Features.lua: LoadOnDemand feature catalog and enable/load bridge
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U = ns.MLO, ns.Util

local Features = {}
ns.Features = Features

local type, ipairs, pairs, tostring = type, ipairs, pairs, tostring

-- Known feature addons (folder name = Blizzard AddOns folder).
local catalog = {
	{
		id = "chatfilter",
		addon = "MLO_ChatFilter",
		name = "Chat Filter",
		category = "General",
		desc = "Hide spam and unwanted chat with filter rules, chat buttons, languages and soft-ignore.",
		icon = "Interface\\Icons\\Spell_Holy_Silence",
		defaultEnabled = false,
		conflicts = { "ChatFilterX" },
	},
	{
		id = "extrasettings",
		addon = "MLO_ExtraSettings",
		name = "Extra Settings",
		category = "General",
		desc = "Small quality-of-life options: quests, vendors, chat, frames, minimap and more.",
		icon = "Interface\\Icons\\INV_Misc_Gear_02",
		defaultEnabled = false,
		conflicts = { "Leatrix_Plus" },
	},
	{
		id = "icdtracker",
		addon = "MLO_ICDTracker",
		name = "ICD Tracker",
		category = "Combat",
		desc = "Track internal cooldowns on gear, with optional floating trinket and enchant icons.",
		icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
		defaultEnabled = false,
		conflicts = { "TrinketCDs" },
	},
	{
		id = "fasterkeypress",
		addon = "MLO_FasterKeyPress",
		name = "Faster Key Press",
		category = "Combat",
		desc = "Make key bindings fire when you press the key, instead of when you release it.",
		icon = "Interface\\Icons\\INV_Misc_Key_03",
		defaultEnabled = false,
		conflicts = { "SnowfallKeyPress" },
	},
	{
		id = "interruptbar",
		addon = "MLO_InterruptBar",
		name = "Interrupt Bar",
		category = "Combat",
		desc = "Show enemy interrupt and cooldown icons when a hostile player uses a tracked spell.",
		icon = "Interface\\Icons\\Ability_Kick",
		defaultEnabled = false,
		conflicts = { "InterruptBar" },
	},
	{
		id = "nameplates",
		addon = "MLO_Nameplates",
		name = "Nameplates",
		category = "Interface",
		desc = "Keeps nameplates above characters as you zoom the camera.",
		icon = "Interface\\Icons\\Ability_Hunter_MarkedForDeath",
		defaultEnabled = false,
		conflicts = {
			"NameplatesX",
			"NameplatesX-Lite",
			"TidyPlates",
			"TidyPlates_Neon",
			"TidyPlates_Grey",
			"TidyPlates_Quatre",
			"TidyPlates_Graphite",
			"TidyPlates_ThreatPlates",
			"NovaPlates",
			"Kui_Nameplates",
			"Aloft",
			"caelNameplates",
			"Plater",
			"defaultNameplatesThreat",
		},
	},
	{
		id = "platebuffs",
		addon = "MLO_PlateBuffs",
		name = "PlateBuffs",
		category = "Interface",
		desc = "Show buffs and debuffs on nameplates.",
		icon = "Interface\\Icons\\Spell_Holy_MagicalSentry",
		defaultEnabled = false,
		conflicts = {
			"PlateBuffs",
			"flyPlateBuffs",
			"NovaPlates",
			"Kui_Nameplates_Auras",
			"TidyPlates",
			"TidyPlates_Neon",
			"TidyPlates_Grey",
			"TidyPlates_Quatre",
			"TidyPlates_Graphite",
			"TidyPlates_ThreatPlates",
			"FruitPlates",
			"NotPlater",
			"NotPlater-3.3.5",
			"Plater",
		},
	},
	{
		id = "totembar",
		addon = "MLO_TotemBar",
		name = "TotemBar",
		category = "Combat",
		desc = "Show tick countdowns in the rim around active shaman totem icons.",
		icon = "Interface\\Icons\\Spell_Nature_TremorTotem",
		defaultEnabled = false,
	},
}

local byId = {}
local byAddon = {}
local stubs = {}

for _, f in ipairs(catalog) do
	byId[f.id] = f
	byAddon[string.lower(f.addon)] = f
end

local function ResolveAddon(folder)
	if type(folder) ~= "string" or folder == "" then return nil end
	local want = string.lower(folder)
	local n = 0
	if GetNumAddOns then n = tonumber(GetNumAddOns()) or 0 end
	local i
	for i = 1, n do
		local name, _, _, enabled, loadable, reason = GetAddOnInfo(i)
		if type(name) == "string" and name ~= "" and string.lower(name) == want then
			return name, enabled, loadable, reason
		end
	end
	return nil
end

function Features.Get(id)
	return type(id) == "string" and byId[id] or nil
end

function Features.GetByAddon(addon)
	if type(addon) ~= "string" then return nil end
	return byAddon[string.lower(addon)]
end

function Features.Iterate()
	return ipairs(catalog)
end

function Features.ListIds()
	local t = {}
	local i
	for i = 1, #catalog do t[i] = catalog[i].id end
	return t
end

function Features.IsPresent(id)
	local f = byId[id]
	if not f then return false end
	return ResolveAddon(f.addon) ~= nil
end

function Features.IsLoaded(id)
	local f = byId[id]
	if not f then return false end
	if IsAddOnLoaded(f.addon) then return true end
	local name = ResolveAddon(f.addon)
	return name and IsAddOnLoaded(name) and true or false
end

function Features.Record(id)
	local f = byId[id]
	if not f or not ns.db then return nil end
	local plugins = ns.db.profile.plugins
	local rec = plugins[id]
	if type(rec) ~= "table" then
		rec = { enabled = f.defaultEnabled, settings = {} }
		plugins[id] = rec
	end
	if type(rec.settings) ~= "table" then rec.settings = {} end
	if rec.enabled == nil then rec.enabled = f.defaultEnabled end
	return rec
end

function Features.IsEnabled(id)
	local P = ns.Plugins and ns.Plugins.Find(id)
	if P and P.IsEnabled then return P:IsEnabled() end
	local rec = Features.Record(id)
	if rec then return rec.enabled and true or false end
	local f = byId[id]
	return f and f.defaultEnabled and true or false
end

function Features.SeedDefaults(defaultsTable)
	if type(defaultsTable) ~= "table" or type(defaultsTable.profile) ~= "table" then return end
	local plugins = defaultsTable.profile.plugins
	if type(plugins) ~= "table" then
		plugins = {}
		defaultsTable.profile.plugins = plugins
	end
	local _, f
	for _, f in ipairs(catalog) do
		if type(plugins[f.id]) ~= "table" then
			plugins[f.id] = { enabled = f.defaultEnabled, settings = {} }
		end
	end
end

local function NotifyReloadToggle(id, prev, on)
	if prev == on then return end
	if ns.Renderer and ns.Renderer.OnPluginEnabledSet then
		ns.Renderer.OnPluginEnabledSet(id, prev, on)
	else
		ns.needsReload = true
		if ns.Window and ns.Window.ShowReloadBanner then
			ns.Window.ShowReloadBanner()
		end
	end
end

-- Enable/disable preference only. Load/Start happens on login (or profile load).
function Features.SetEnabled(id, on)
	on = on and true or false
	local f = byId[id]
	if not f then return false end
	local P = ns.Plugins and ns.Plugins.Find(id)
	if P then
		ns.Plugins.SetEnabled(P, on)
		return true
	end
	local rec = Features.Record(id)
	if not rec then return false end
	local prev = rec.enabled and true or false
	rec.enabled = on
	NotifyReloadToggle(id, prev, on)
	if ns.Window and ns.Window.OnPluginStateChanged then
		ns.Window.OnPluginStateChanged(Features.GetAdapter(id))
	end
	return true
end

function Features.LoadOne(id)
	local f = byId[id]
	if not f then return false end
	if Features.IsLoaded(id) then return true end
	local name = ResolveAddon(f.addon)
	if not name then return false end
	if EnableAddOn then EnableAddOn(name) end
	local ok = LoadAddOn(name)
	return ok and true or Features.IsLoaded(id)
end

function Features.LoadEnabled()
	local _, f
	for _, f in ipairs(catalog) do
		if Features.IsEnabled(f.id) then
			Features.LoadOne(f.id)
		end
	end
end

function Features.GetConflicts(id)
	local f = byId[id]
	if not f or type(f.conflicts) ~= "table" then return nil end
	local out
	local _, name
	for _, name in ipairs(f.conflicts) do
		if MLO.AddonConflicts and MLO.AddonConflicts(name) then
			out = out or {}
			out[#out + 1] = name
		end
	end
	return out
end

local STUB_SETTINGS = {
	{
		type = "description",
		label = "This feature is not loaded yet. Enable it and reload the UI to load the addon and its settings.",
	},
}

function Features.GetAdapter(id)
	if ns.Plugins then
		local P = ns.Plugins.Find(id)
		if P then return P end
	end
	local f = byId[id]
	if not f then return nil end
	local stub = stubs[id]
	if stub then return stub end
	local fv = MLO.FeatureVersions and MLO.FeatureVersions[f.id]
	stub = {
		id = f.id,
		name = f.name,
		category = f.category,
		desc = f.desc,
		icon = f.icon,
		version = (fv ~= nil and tostring(fv) ~= "") and tostring(fv) or "",
		isPlugin = true,
		isFeatureStub = true,
		reloadOnToggle = true,
		defaultEnabled = f.defaultEnabled,
		defaults = {},
		settings = STUB_SETTINGS,
		IsEnabled = function(self) return Features.IsEnabled(self.id) end,
		Enable = function(self) Features.SetEnabled(self.id, true) end,
		Disable = function(self) Features.SetEnabled(self.id, false) end,
		IsRunning = function() return false end,
		Get = function() return nil end,
		Set = function() end,
	}
	stubs[id] = stub
	return stub
end
