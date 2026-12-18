-- MLO Extra Settings plugin (Leatrix Plus-style QoL)
-- Created by Sorcher @ Icecrown
--
-- Quality of life options for automation, social, chat layout, text, interface,
-- frames and system options in one MLO plugin.
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings or {}
ns.ExtraSettings = ES

local P

local def = {
	id = "extrasettings",
	name = "Extra Settings",
	version = MLO.FeatureVersions and MLO.FeatureVersions.extrasettings or "",
	category = "General",
	desc = "Small quality-of-life options: quests, vendors, chat, frames, minimap and more.",
	icon = "Interface\\Icons\\INV_Misc_Gear_02",
	defaultEnabled = false,
	defaults = ES.defaults,
	settings = {},
	settingsTabs = ES.BuildSettingsTabs(),
}

function def:OnInitialize()
	P = self
	ES.Bind(self)
	if ES.RefreshDisplayName then ES.RefreshDisplayName(self) end
end

function def:OnEnable()
	ES.RegisterModuleEvents(self)
	ES.Enable()
	if ES.RefreshDisplayName then ES.RefreshDisplayName(self) end
	if ns.Window and ns.Window.RefreshSidebar then ns.Window.RefreshSidebar() end
end

function def:OnDisable()
	ES.Disable()
end

function def:OnSettingChanged(key, value)
	ES.Refresh(key)
end

function def:OnProfileChanged()
	ES.Bind(self)
	if self:IsRunning() then
		ES.Disable()
		ns.Events.UnregisterAll(self)
		ES.RegisterModuleEvents(self)
		ES.Enable()
	end
	if ES.RefreshDisplayName then ES.RefreshDisplayName(self) end
end

function def:slash(msg)
	msg = string.lower(tostring(msg or ""):gsub("^%s+", ""))
	if msg == "" or msg == "config" or msg == "options" then
		if _G.MLO and _G.MLO.OpenPlugin then
			_G.MLO:OpenPlugin(self.id)
		end
		return
	end
	self:Print("Usage: /mlo extrasettings")
end

if _G.MLO and _G.MLO.RegisterPlugin then
	P = _G.MLO:RegisterPlugin(def) or P
	if P and ES.RefreshDisplayName then ES.RefreshDisplayName(P) end
end
