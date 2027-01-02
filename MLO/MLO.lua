-- MLO - MLO.lua: hub bootstrap and public window API
-- Created by Sorcher @ Icecrown
-- Single source of truth for hub + feature versions (bump via tools\01_MLO_feature_version_update.ps1).
local FeatureVersions = { hub="1.5", chatfilter="1.4", extrasettings="1.3", icdtracker="1.2", fasterkeypress="1.0", interruptbar="1.1", nameplates="1.1", platebuffs="1.1", totembar="1.0", uitswap="1.3", bags="1.0" }
local ADDON, ns = ...
local MLO, U, Events = ns.MLO, ns.Util, ns.Events

MLO.FeatureVersions = FeatureVersions
MLO.version = FeatureVersions.hub or MLO.version or "0.0"
-- Pages.lua loads before this file, so refresh the captured About version string.
if ns.Pages and ns.Pages.General then
	ns.Pages.General.version = MLO.version
end

BINDING_HEADER_MLO = "MLO"
BINDING_NAME_MLO_TOGGLE = "Toggle MLO window"

function MLO:ToggleWindow() ns.Window.Toggle() end
function MLO:OpenWindow(pageId) ns.Window.Open(pageId) end
function MLO:CloseWindow() ns.Window.Close() end
function MLO:OpenPlugin(id) ns.Window.Open(id) end

---------------------------------------------------------------------------
-- Addon enable/load helpers (ACP-style via GetAddOnInfo / IsAddOnLoaded)
-- Folder lookup lives in Features.ResolveAddon (index scan; GetAddOnInfo("Name") is unreliable on some 3.3.5 cores).
---------------------------------------------------------------------------

local function ResolveAddon(folder)
	return ns.Features.ResolveAddon(folder)
end

-- Folder name is present in the AddOns list (not MISSING).
function MLO.IsAddonPresent(name)
	local addonName = ResolveAddon(name)
	return addonName ~= nil
end

-- Checked to load on next login/reload (ACP "enabled" column).
function MLO.IsAddonEnabled(name)
	local addonName, enabled = ResolveAddon(name)
	if not addonName then return false end
	return enabled and true or false
end

-- Currently loaded in this session.
function MLO.IsAddonLoaded(name)
	if type(name) ~= "string" or name == "" then return false end
	if IsAddOnLoaded(name) then return true end
	local addonName = ResolveAddon(name)
	return addonName and IsAddOnLoaded(addonName) and true or false
end

-- Conflict if the addon is enabled for load and/or already loaded this session.
function MLO.AddonConflicts(name)
	if MLO.IsAddonLoaded(name) then return true end
	return MLO.IsAddonEnabled(name)
end

function MLO.GetPluginConflictAddons(pluginId)
	if ns.Features and ns.Features.GetConflicts then
		return ns.Features.GetConflicts(pluginId)
	end
	return nil
end

function MLO.DisableAddonsAndReload(names)
	if type(names) ~= "table" then return end
	if ns.Window and ns.Window.RememberForReload then
		ns.Window.RememberForReload()
	end
	for _, name in ipairs(names) do
		if type(name) == "string" and MLO.IsAddonPresent(name) then
			if name == "ActionBarSaver" and ns.UITswap and ns.UITswap.TryImportFromABS then
				ns.UITswap.TryImportFromABS()
			end
			DisableAddOn(name)
		end
	end
	ReloadUI()
end

local boot = {}
local restoreQueued

local function QueueWindowRestore()
	if restoreQueued or not ns.db or not ns.Window then return end
	local flag = ns.db.global.window and ns.db.global.window.restoreOpen
	if not flag then return end
	restoreQueued = true
	-- After the world UI is up (Reload UI / login); short delay so plugins finish StartAll
	MLO:After(0.3, function()
		restoreQueued = false
		if LoadingScreenFrame and LoadingScreenFrame.IsShown then
			local ok, shown = pcall(LoadingScreenFrame.IsShown, LoadingScreenFrame)
			if ok and shown then
				QueueWindowRestore()
				return
			end
		end
		if ns.Window and ns.Window.TryRestoreAfterReload then
			ns.Window.TryRestoreAfterReload()
		end
	end)
end

local function Login()
	if ns.loggedIn then return end
	ns.loggedIn = true
	-- Retry loads that failed while the hub itself was still loading.
	if ns.Features and ns.Features.LoadEnabled then
		ns.Features.LoadEnabled()
	end
	ns.Minimap.Init()
	ns.Plugins.StartAll()
	if ns.UITswap and ns.UITswap.TryImportFromABS and ns.Features and ns.Features.IsEnabled and ns.Features.IsEnabled("uitswap") then
		ns.UITswap.TryImportFromABS()
	end
	local c = "|cff" .. ns.accentHex
	DEFAULT_CHAT_FRAME:AddMessage(c .. "MLO|r |cff909090v" .. MLO.version .. "|r |cff808080- by Sorcher@Icecrown|r - type " .. c .. "/mlo|r")
	QueueWindowRestore()
	if ns.ChatGuard and ns.ChatGuard.Start then
		ns.ChatGuard.Start()
	end
	if ns.VersionSync and ns.VersionSync.Start then
		ns.VersionSync.Start()
	end
end

Events.Register(boot, "ADDON_LOADED", function(self, event, name)
	if name ~= ADDON then return end
	Events.Unregister(boot, "ADDON_LOADED")
	ns.DB.Init()
	if ns.Features and ns.Features.LoadEnabled then
		ns.Features.LoadEnabled()
	end
	ns.Theme.ApplyGeneral()
	ns.Plugins.InitializeAll()
	if IsLoggedIn and IsLoggedIn() then Login() end
end)

Events.Register(boot, "PLAYER_LOGIN", function()
	Events.Unregister(boot, "PLAYER_LOGIN")
	if ns.db then Login() end
end)

-- Reload UI: world UI is ready here; catch restore if login timer was too early
Events.Register(boot, "PLAYER_ENTERING_WORLD", function()
	if ns.Features and ns.Features.HasUnloadedEnabled and ns.Features.HasUnloadedEnabled() then
		ns.Features.LoadEnabled()
	end
	QueueWindowRestore()
end)
