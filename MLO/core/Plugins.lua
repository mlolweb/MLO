-- MLO - core/Plugins.lua: plugin registry, lifecycle and plugin methods
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U, Events, Timers = ns.MLO, ns.Util, ns.Events, ns.Timers

local Plugins = {}
ns.Plugins = Plugins

local type, pairs, ipairs, tostring, error, format = type, pairs, ipairs, tostring, error, string.format

local registry = {}   -- id -> plugin
local lowerIndex = {} -- lower(id) -> plugin
local order = {}      -- registration order
local state = {}      -- plugin -> { initialized, running }
Plugins.order = order

-- ids that would collide with slash commands or built-in pages
local RESERVED = {
	enable = true, disable = true, reset = true, version = true, help = true,
	minimap = true, settings = true, profiles = true,
}

local function Record(P)
	local db = ns.db
	if not db then return nil end
	local plugins = db.profile.plugins
	local rec = plugins[P.id]
	if type(rec) ~= "table" then
		rec = {}
		plugins[P.id] = rec
	end
	if type(rec.settings) ~= "table" then rec.settings = {} end
	if rec.enabled == nil then rec.enabled = P.defaultEnabled end
	return rec
end
Plugins.Record = Record

-- Feature work must gate on a local boolean (or P:IsRunning()) and return immediately
-- when false. The hub only calls OnEnable while enabled; Stop clears events/timers/messages.
local function Start(P)
	local st = state[P]
	if st.running or not st.initialized or not ns.loggedIn then return end
	if not P:IsEnabled() then return end
	st.running = true
	if type(P.OnEnable) == "function" then U.SafeCall(P.OnEnable, P) end
	MLO:SendMessage("MLO_PluginEnabled", P.id)
end

local function Stop(P)
	local st = state[P]
	if not st.running then return end
	st.running = false
	if type(P.OnDisable) == "function" then U.SafeCall(P.OnDisable, P) end
	Events.UnregisterAll(P)
	Timers.CancelOwner(P)
	MLO.UnregisterAllMessages(P)
	MLO:SendMessage("MLO_PluginDisabled", P.id)
end
Plugins.Start, Plugins.Stop = Start, Stop
-- Offline tests may call Start after a catalog-feature Enable (which defers Start).

local function Initialize(P)
	local st = state[P]
	if st.initialized or not ns.db then return end
	local rec = Record(P)
	if st.pendingEnabled ~= nil then
		rec.enabled = st.pendingEnabled
		st.pendingEnabled = nil
	end
	if type(P.defaults) == "table" then
		U.CopyDefaults(rec.settings, P.defaults)
	end
	P.db = rec.settings
	st.initialized = true
	if type(P.OnInitialize) == "function" then U.SafeCall(P.OnInitialize, P) end
end

function Plugins.SetEnabled(P, on)
	on = on and true or false
	local st = state[P]
	local rec = Record(P)
	if not rec then
		st.pendingEnabled = on
		return
	end
	local prev = rec.enabled and true or false
	rec.enabled = on
	if on and P.id == "uitswap" and ns.UITswap and ns.UITswap.TryImportFromABS then
		ns.UITswap.TryImportFromABS()
	end
	-- Feature addons: enable and disable only take effect after Reload UI.
	-- Do not Start, Stop, or run OnDisable from the toggle; the loaded feature keeps running.
	-- Non-addon plugins (tests / future in-hub) still start/stop live.
	local isFeature = ns.Features and ns.Features.NeedsReload and ns.Features.NeedsReload(P.id)
	if not isFeature then
		if on then Start(P) else Stop(P) end
	end
	if prev ~= on then
		if isFeature then
			if ns.Renderer and ns.Renderer.OnPluginEnabledSet then
				ns.Renderer.OnPluginEnabledSet(P.id, prev, on)
			else
				ns.needsReload = true
				if ns.Window and ns.Window.ShowReloadBanner then
					ns.Window.ShowReloadBanner()
				end
			end
		elseif P.reloadOnToggle then
			ns.needsReload = true
			if ns.Window and ns.Window.ShowReloadBanner then
				ns.Window.ShowReloadBanner()
			end
		end
	end
	if ns.Window then ns.Window.OnPluginStateChanged(P) end
end

---------------------------------------------------------------------------
-- Methods mixed into every plugin table
---------------------------------------------------------------------------
local Methods = {}
Plugins.Methods = Methods

function Methods:Enable() Plugins.SetEnabled(self, true) end
function Methods:Disable() Plugins.SetEnabled(self, false) end
function Methods:IsEnabled()
	local st = state[self]
	if st and st.pendingEnabled ~= nil then return st.pendingEnabled end
	local rec = Record(self)
	if rec then return rec.enabled and true or false end
	return self.defaultEnabled and true or false
end
function Methods:IsRunning() return state[self].running end

function Methods:Get(key)
	local db = self.db
	if db then return db[key] end
	local d = self.defaults
	return d and d[key]
end

function Methods:Set(key, value)
	local db = self.db
	if not db then error(format("MLO: %s:Set(%q) called before settings are ready", tostring(self.id), tostring(key)), 2) end
	local old = db[key]
	if old == value and type(value) ~= "table" then return end
	db[key] = value
	if state[self].running and type(self.OnSettingChanged) == "function" then
		U.SafeCall(self.OnSettingChanged, self, key, value)
	end
	MLO:SendMessage("MLO_SettingChanged", self.id, key, value)
end

function Methods:RegisterEvent(event, handler) Events.Register(self, event, handler) end
function Methods:UnregisterEvent(event) Events.Unregister(self, event) end
function Methods:UnregisterAllEvents() Events.UnregisterAll(self) end
function Methods:IsEventRegistered(event) return Events.IsRegistered(self, event) end

function Methods:After(sec, fn) return Timers.New(self, sec, fn) end
function Methods:NewTicker(interval, fn) return Timers.New(self, interval, fn, true) end
function Methods:CancelAllTimers() Timers.CancelOwner(self) end

-- Message handlers get (self, message, ...) like event handlers.
function Methods:RegisterMessage(message, handler)
	if handler == nil then handler = message end
	if type(handler) == "function" then
		MLO.RegisterMessage(self, message, handler, self)
	else
		MLO.RegisterMessage(self, message, handler)
	end
end
function Methods:UnregisterMessage(message) MLO.UnregisterMessage(self, message) end
function Methods:UnregisterAllMessages() MLO.UnregisterAllMessages(self) end
function Methods:SendMessage(message, ...) MLO:SendMessage(message, ...) end

function Methods:Print(...)
	local shown = self.name
	if ns.Features and ns.Features.DisplayName then
		local n = ns.Features.DisplayName(self.id)
		if type(n) == "string" and n ~= "" then shown = n end
	end
	DEFAULT_CHAT_FRAME:AddMessage(U.Prefix() .. "|cffb0b0b0[" .. tostring(shown) .. "]|r " .. U.Join(...))
end

function Methods:ResetSettings() Plugins.Reset(self) end

-- The hub uses the same owner-tagged helpers (owner = MLO, never auto-cancelled).
MLO.RegisterEvent = Methods.RegisterEvent
MLO.UnregisterEvent = Methods.UnregisterEvent
MLO.UnregisterAllEvents = Methods.UnregisterAllEvents
MLO.After = Methods.After
MLO.NewTicker = Methods.NewTicker

---------------------------------------------------------------------------
-- Registration
---------------------------------------------------------------------------
function MLO:RegisterPlugin(def)
	if type(def) ~= "table" then error("MLO:RegisterPlugin(def): def must be a table", 2) end
	local id = def.id
	if type(id) ~= "string" or not id:match("^%a[%w_]*$") then
		error("MLO:RegisterPlugin: def.id must be a string of letters, digits or _ (starting with a letter)", 2)
	end
	local lid = id:lower()
	if RESERVED[lid] then error(format("MLO:RegisterPlugin: id %q is reserved", id), 2) end
	if lowerIndex[lid] then error(format("MLO:RegisterPlugin: id %q is already registered", id), 2) end
	if def.defaults ~= nil and type(def.defaults) ~= "table" then error("MLO:RegisterPlugin: defaults must be a table", 2) end
	if def.settings ~= nil and type(def.settings) ~= "table" then error("MLO:RegisterPlugin: settings must be an array", 2) end
	if def.settingsTabs ~= nil and type(def.settingsTabs) ~= "table" then error("MLO:RegisterPlugin: settingsTabs must be an array", 2) end
	if (def.settings == nil or (type(def.settings) == "table" and #def.settings == 0)) and type(def.settingsTabs) == "table" and #def.settingsTabs > 0 then
		-- ok: tabbed plugins may omit a flat settings array
	elseif def.settings == nil and def.settingsTabs == nil then
		def.settings = {}
	end

	def.name = def.name and tostring(def.name) or id
	def.category = def.category and tostring(def.category) or "Plugins"
	-- Prefer hub FeatureVersions[id] when present (single source in MLO.lua).
	local fv = MLO.FeatureVersions and MLO.FeatureVersions[id]
	if fv ~= nil and tostring(fv) ~= "" then
		def.version = tostring(fv)
	else
		def.version = def.version and tostring(def.version) or ""
	end
	def.desc = def.desc and tostring(def.desc) or ""
	def.defaults = def.defaults or {}
	def.settings = def.settings or {}
	-- Features stay off until the user enables them (first install / new plugins).
	if def.defaultEnabled == nil then def.defaultEnabled = false end
	def.defaultEnabled = def.defaultEnabled and true or false
	def.isPlugin = true
	for k, fn in pairs(Methods) do
		if def[k] == nil then def[k] = fn end
	end

	state[def] = { initialized = false, running = false }
	registry[id] = def
	lowerIndex[lid] = def
	order[#order + 1] = def

	if ns.db then
		ns.DB.AddPlugin(def)
		Initialize(def)
		if def:IsEnabled() then Start(def) end
	end
	if ns.Window then ns.Window.OnPluginsChanged() end
	return def
end

function Plugins.Find(id)
	if type(id) ~= "string" then return nil end
	return lowerIndex[U.Trim(id):lower()]
end

function Plugins.InitializeAll()
	for _, P in ipairs(order) do Initialize(P) end
end

function Plugins.StartAll()
	for _, P in ipairs(order) do
		if state[P].initialized and P:IsEnabled() then Start(P) end
	end
end

function Plugins.IsInitialized(P) return state[P] and state[P].initialized end

-- Called after a profile switch / copy / reset: rebind P.db and apply the enabled state.
-- deferCatalog: after login, catalog feature addons keep this session's runtime until Reload UI.
function Plugins.OnProfileChanged(deferCatalog)
	for _, P in ipairs(order) do
		local st = state[P]
		if st.initialized then
			local rec = Record(P)
			if type(P.defaults) == "table" then
				U.CopyDefaults(rec.settings, P.defaults)
			end
			P.db = rec.settings
			local isFeature = ns.Features and ns.Features.NeedsReload and ns.Features.NeedsReload(P.id)
			if deferCatalog and isFeature then
				-- Saved profile is updated; loaded feature keeps running with this session's state.
			else
				local want = rec.enabled and true or false
				if st.running then
					if not want then
						Stop(P)
					elseif type(P.OnProfileChanged) == "function" then
						U.SafeCall(P.OnProfileChanged, P)
					else
						Stop(P)
						Start(P)
					end
				elseif want then
					Start(P)
				end
			end
		end
	end
end

-- Reset one plugin's settings to defaults (keeps the same table, so P.db stays valid).
function Plugins.Reset(P)
	local rec = Record(P)
	if not rec then return end
	U.Wipe(rec.settings)
	U.CopyDefaults(rec.settings, P.defaults)
	P.db = rec.settings
	if state[P].running then
		if type(P.OnProfileChanged) == "function" then
			U.SafeCall(P.OnProfileChanged, P)
		else
			Stop(P)
			Start(P)
		end
	end
	MLO:SendMessage("MLO_SettingChanged", P.id, nil, nil)
end

-- Public helpers
function MLO:GetPlugin(id) return Plugins.Find(id) end
function MLO:IteratePlugins() return ipairs(order) end
function MLO:EnablePlugin(id)
	if ns.Features and ns.Features.NeedsReload and ns.Features.NeedsReload(id) then
		return ns.Features.SetEnabled(id, true)
	end
	local P = Plugins.Find(id)
	if P then P:Enable() return true end
	return false
end
function MLO:DisablePlugin(id)
	if ns.Features and ns.Features.NeedsReload and ns.Features.NeedsReload(id) then
		return ns.Features.SetEnabled(id, false)
	end
	local P = Plugins.Find(id)
	if P then P:Disable() return true end
	return false
end
function MLO:ResetPlugin(id) local P = Plugins.Find(id) if P then Plugins.Reset(P) return true end return false end
