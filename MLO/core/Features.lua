-- MLO - core/Features.lua: LoadOnDemand feature catalog and enable/load bridge
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U = ns.MLO, ns.Util

local Features = {}
ns.Features = Features

local type, ipairs, pairs, tostring, sort = type, ipairs, pairs, tostring, table.sort
local strlower = string.lower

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
		name = "Cooldowns",
		category = "Combat",
		desc = "Show internal cooldowns on gear and floating slot icons, and cooldown text on action bars, gear, and buffs.",
		icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
		defaultEnabled = false,
		conflicts = { "TrinketCDs", "OmniCC", "OmniCC_Config" },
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
	{
		id = "uitswap",
		addon = "MLO_UITalentsSwap",
		name = "UI & Talents Swap",
		category = "Interface",
		desc = "Save and restore action bar and talent profiles.",
		icon = "Interface\\Icons\\INV_Scroll_05",
		defaultEnabled = false,
		conflicts = { "ActionBarSaver" },
	},
	{
		id = "bags",
		addon = "MLO_Bags",
		name = "Bags",
		category = "Interface",
		desc = "Original blizzard bag UI enhanced with search filtering & options to organize inventory.",
		icon = "Interface\\Icons\\INV_Misc_Bag_10",
		defaultEnabled = false,
		conflicts = {
			"ArkInventory",
			"Bagnon",
			"BankStack",
			"OmniInventory",
			"RatStash",
			"Bagshui",
			"AdiBags",
			"UnifiedBags335",
			"BigBag",
			"ZBagTools",
			"LanceBags",
			"Combuctor",
			"BaudBag",
			"ElvUI",
		},
	},
}

local byId = {}
local stubs = {}
local extras = {}
local catalogAddon = {}

for _, f in ipairs(catalog) do
	byId[f.id] = f
	catalogAddon[string.lower(f.addon)] = true
end

local function ExtraId(folder)
	if type(folder) ~= "string" then return nil end
	local low = string.lower(folder)
	if string.sub(low, 1, 4) ~= "mlo_" then return nil end
	local id = string.lower((string.gsub(string.sub(folder, 5), "_", "")))
	if id == "" or not id:match("^%a[%w]*$") or byId[id] then return nil end
	return id
end

local function StripAddonTitle(title, fallback)
	if type(title) ~= "string" or title == "" then return fallback end
	title = string.gsub(title, "|c%x%x%x%x%x%x%x%x", "")
	title = string.gsub(title, "|r", "")
	title = string.gsub(title, "^MLO%s*", "")
	title = U.Trim(title)
	if title == "" then return fallback end
	return title
end

function Features.RefreshExtras()
	extras = {}
	local n = 0
	if GetNumAddOns then n = tonumber(GetNumAddOns()) or 0 end
	local i
	for i = 1, n do
		local name, title = GetAddOnInfo(i)
		if type(name) == "string" and name ~= "" and not catalogAddon[string.lower(name)] then
			local id = ExtraId(name)
			if id then
				extras[id] = {
					id = id,
					addon = name,
					name = StripAddonTitle(title, id),
					category = "Plugins",
					desc = "",
					icon = "Interface\\Icons\\INV_Misc_Gear_01",
					defaultEnabled = true,
				}
			end
		end
	end
	return extras
end

local function Def(id)
	if type(id) ~= "string" then return nil end
	if byId[id] then return byId[id] end
	if extras[id] then return extras[id] end
	Features.RefreshExtras()
	return extras[id]
end

function Features.NeedsReload(id)
	return Def(id) ~= nil
end

function Features.IterateExtras()
	Features.RefreshExtras()
	local list = {}
	local _, f
	for _, f in pairs(extras) do
		list[#list + 1] = f
	end
	sort(list, function(a, b) return a.id < b.id end)
	return ipairs(list)
end

function Features.ResolveAddon(folder)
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

function Features.Iterate()
	return ipairs(catalog)
end

function Features.ListIds()
	local t = {}
	local i
	for i = 1, #catalog do t[i] = catalog[i].id end
	return t
end

local NAME_MIN, NAME_MAX = 3, 24

local function UiStore()
	if not ns.db or not ns.db.profile then return nil end
	local ui = ns.db.profile.ui
	if type(ui) ~= "table" then
		ui = { favorites = {}, favoriteOrder = {}, displayNames = {} }
		ns.db.profile.ui = ui
	end
	if type(ui.favorites) ~= "table" then ui.favorites = {} end
	if type(ui.favoriteOrder) ~= "table" then ui.favoriteOrder = {} end
	if type(ui.displayNames) ~= "table" then ui.displayNames = {} end
	return ui
end

function Features.OriginalName(id)
	if type(id) ~= "string" or id == "" then return "" end
	local f = Def(id)
	if f and f.name then return tostring(f.name) end
	local P = ns.Plugins and ns.Plugins.Find and ns.Plugins.Find(id)
	if P and P.name then return tostring(P.name) end
	return id
end

local function CustomName(id)
	local ui = UiStore()
	if not ui then return nil end
	local custom = ui.displayNames[id]
	if type(custom) ~= "string" then return nil end
	custom = U.Trim(custom)
	if custom == "" then return nil end
	return custom
end

function Features.DisplayName(id)
	return CustomName(id) or Features.OriginalName(id)
end

function Features.HasCustomName(id)
	if type(id) ~= "string" then return false end
	local custom = CustomName(id)
	return custom ~= nil and custom ~= Features.OriginalName(id)
end

local function NameTaken(id, name)
	local want = strlower(name)
	local i, f
	for i, f in ipairs(catalog) do
		if f.id ~= id and strlower(Features.DisplayName(f.id)) == want then
			return true
		end
	end
	if ns.Plugins and ns.Plugins.order then
		local _, P
		for _, P in ipairs(ns.Plugins.order) do
			if P.id ~= id and not byId[P.id] and strlower(Features.DisplayName(P.id)) == want then
				return true
			end
		end
	end
	return false
end

-- Returns cleaned name, or nil + error text.
function Features.ValidateDisplayName(id, name)
	name = U.Trim(name)
	if name == "" or #name < NAME_MIN then
		return nil, "Use at least 3 characters."
	end
	if #name > NAME_MAX then
		return nil, "Use 24 characters or fewer."
	end
	if not name:match("^[%w%s%-]+$") then
		return nil, "Use letters, numbers, spaces and hyphens only."
	end
	-- Case-only edits are real renames, including against the original or current name.
	if NameTaken(id, name) then
		return nil, "That name is already used by another feature."
	end
	return name
end

local function RefreshUi()
	if ns.Window and ns.Window.RefreshAll then
		ns.Window.RefreshAll()
	end
end

function Features.SetDisplayName(id, name)
	if type(id) ~= "string" or id == "" then return false, "Unknown feature." end
	local cleaned, err = Features.ValidateDisplayName(id, name)
	if not cleaned then return false, err end
	local ui = UiStore()
	if not ui then return false, "Settings are not ready." end
	if cleaned == Features.OriginalName(id) then
		ui.displayNames[id] = nil
	else
		ui.displayNames[id] = cleaned
	end
	RefreshUi()
	return true
end

function Features.ResetDisplayName(id)
	if type(id) ~= "string" or id == "" then return false end
	local ui = UiStore()
	if ui then ui.displayNames[id] = nil end
	RefreshUi()
	return true
end

function Features.IsFavorite(id)
	if type(id) ~= "string" then return false end
	local ui = UiStore()
	return ui and ui.favorites[id] and true or false
end

local function FavoriteKnown(id)
	return Def(id) or (ns.Plugins and ns.Plugins.Find and ns.Plugins.Find(id))
end

local function SyncFavoriteOrder(ui)
	if type(ui.favoriteOrder) ~= "table" then ui.favoriteOrder = {} end
	local seen, out = {}, {}
	local i, id
	for i = 1, #ui.favoriteOrder do
		id = ui.favoriteOrder[i]
		if type(id) == "string" and ui.favorites[id] and not seen[id] and FavoriteKnown(id) then
			seen[id] = true
			out[#out + 1] = id
		end
	end
	local missing = {}
	for id in pairs(ui.favorites) do
		if ui.favorites[id] and not seen[id] and FavoriteKnown(id) then
			missing[#missing + 1] = id
		end
	end
	sort(missing, function(a, b)
		return strlower(Features.DisplayName(a)) < strlower(Features.DisplayName(b))
	end)
	for i = 1, #missing do out[#out + 1] = missing[i] end
	ui.favoriteOrder = out
	return out
end

function Features.SetFavorite(id, on)
	if type(id) ~= "string" or id == "" then return false end
	if id == "__general" or id == "__profiles" then return false end
	if not FavoriteKnown(id) then return false end
	local ui = UiStore()
	if not ui then return false end
	SyncFavoriteOrder(ui)
	if on then
		ui.favorites[id] = true
		local found = false
		local i
		for i = 1, #ui.favoriteOrder do
			if ui.favoriteOrder[i] == id then found = true; break end
		end
		if not found then ui.favoriteOrder[#ui.favoriteOrder + 1] = id end
	else
		ui.favorites[id] = nil
		local kept = {}
		local i
		for i = 1, #ui.favoriteOrder do
			if ui.favoriteOrder[i] ~= id then kept[#kept + 1] = ui.favoriteOrder[i] end
		end
		ui.favoriteOrder = kept
	end
	RefreshUi()
	return Features.IsFavorite(id)
end

function Features.ToggleFavorite(id)
	return Features.SetFavorite(id, not Features.IsFavorite(id))
end

function Features.FavoriteIds()
	local ui = UiStore()
	if not ui then return {} end
	local order = SyncFavoriteOrder(ui)
	local out = {}
	local i
	for i = 1, #order do out[i] = order[i] end
	return out
end

function Features.SetFavoriteOrder(ids)
	if type(ids) ~= "table" then return false end
	local ui = UiStore()
	if not ui then return false end
	local current = SyncFavoriteOrder(ui)
	if #ids ~= #current then return false end
	local want, seen = {}, {}
	local i, id
	for i = 1, #ids do
		id = ids[i]
		if type(id) ~= "string" or not ui.favorites[id] or seen[id] or not FavoriteKnown(id) then
			return false
		end
		seen[id] = true
		want[i] = id
	end
	for i = 1, #current do
		if not seen[current[i]] then return false end
	end
	ui.favoriteOrder = want
	RefreshUi()
	return true
end

function Features.IsPresent(id)
	local f = Def(id)
	if not f then return false end
	return Features.ResolveAddon(f.addon) ~= nil
end

function Features.IsLoaded(id)
	local f = Def(id)
	if not f then return false end
	if IsAddOnLoaded and IsAddOnLoaded(f.addon) then return true end
	local name = Features.ResolveAddon(f.addon)
	return name and IsAddOnLoaded and IsAddOnLoaded(name) and true or false
end

function Features.Record(id)
	local f = Def(id)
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
	local f = Def(id)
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
	if on and id == "uitswap" and ns.UITswap and ns.UITswap.TryImportFromABS then
		ns.UITswap.TryImportFromABS()
	end
	NotifyReloadToggle(id, prev, on)
	if ns.Window and ns.Window.OnPluginStateChanged then
		ns.Window.OnPluginStateChanged(Features.GetAdapter(id))
	end
	return true
end

local function ShouldLoad(id)
	local f = Def(id)
	if not f then return false end
	if byId[id] then return Features.IsEnabled(id) end
	local plugins = ns.db and ns.db.profile and ns.db.profile.plugins
	local rec = plugins and plugins[id]
	if type(rec) == "table" and rec.enabled ~= nil then
		return rec.enabled and true or false
	end
	-- First discovery: load once so the addon can register and apply its own default.
	return true
end

function Features.LoadOne(id)
	local f = Def(id)
	if not f then return false end
	if Features.IsLoaded(id) then return true end
	local name = Features.ResolveAddon(f.addon)
	if not name then return false end
	if type(EnableAddOn) == "function" then
		pcall(EnableAddOn, name)
	end
	if type(LoadAddOn) ~= "function" then
		return Features.IsLoaded(id)
	end
	pcall(LoadAddOn, name)
	return Features.IsLoaded(id)
end

function Features.HasUnloadedEnabled()
	local _, f
	for _, f in ipairs(catalog) do
		if Features.IsEnabled(f.id) and Features.IsPresent(f.id) and not Features.IsLoaded(f.id) then
			return true
		end
	end
	Features.RefreshExtras()
	for _, f in pairs(extras) do
		if ShouldLoad(f.id) and Features.IsPresent(f.id) and not Features.IsLoaded(f.id) then
			return true
		end
	end
	return false
end

local function ActivateLoaded()
	if not ns.Plugins then return end
	if ns.Plugins.InitializeAll then ns.Plugins.InitializeAll() end
	if ns.loggedIn and ns.Plugins.StartAll then ns.Plugins.StartAll() end
end

function Features.LoadEnabled()
	Features.RefreshExtras()
	local _, f
	for _, f in ipairs(catalog) do
		if Features.IsEnabled(f.id) then
			Features.LoadOne(f.id)
		end
	end
	for _, f in pairs(extras) do
		if ShouldLoad(f.id) then
			Features.LoadOne(f.id)
		end
	end
	-- A LoadAddOn during another addon's load can fail once. Try leftovers again.
	for _, f in ipairs(catalog) do
		if Features.IsEnabled(f.id) and not Features.IsLoaded(f.id) then
			Features.LoadOne(f.id)
		end
	end
	for _, f in pairs(extras) do
		if ShouldLoad(f.id) and not Features.IsLoaded(f.id) then
			Features.LoadOne(f.id)
		end
	end
	ActivateLoaded()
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
	local f = Def(id)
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
