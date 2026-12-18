-- MLO - Faster Key Press plugin (register + settings)
-- Created by Sorcher @ Icecrown
--
-- Accelerates key bindings so they fire on press (SnowfallKeyPress-style),
-- using SecureActionButton AnyDown overrides. Keys live in MLO AceDB profiles.
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local FKP = ns.FasterKeyPress or {}
ns.FasterKeyPress = FKP

local P

local def = {
	id = "fasterkeypress",
	name = "Faster Key Press",
	version = MLO.FeatureVersions and MLO.FeatureVersions.fasterkeypress or "",
	category = "Combat",
	desc = "Make key bindings fire when you press the key, instead of when you release it.",
	icon = "Interface\\Icons\\INV_Misc_Key_03",
	defaultEnabled = false,
	defaults = {},
	settings = {
		{
			type = "custom",
			height = 52,
			setup = function(host)
				FKP.HelpMount(host)
			end,
			teardown = function()
				FKP.HelpUnmount()
			end,
		},
		{ type = "header", label = "Keys" },
		{
			type = "custom",
			height = 208,
			setup = function(host, adapter)
				FKP.EditorMount(host, adapter)
			end,
			refresh = function(_, adapter)
				FKP.EditorRefresh(adapter)
			end,
			teardown = function()
				FKP.EditorUnmount()
			end,
		},
		{
			type = "description",
			fontSize = "small",
			label = "You can accelerate mouse buttons 3–5. Left click, right click and Print Screen cannot be accelerated. Clicks handled by other addons (such as Clique) are not changed. The mouse wheel does not need this.",
		},
	},
}

function def:OnInitialize()
	P = self
	FKP.Bind(self)
end

function def:OnEnable()
	FKP.Enable()
end

function def:OnDisable()
	FKP.Disable()
end

function def:OnProfileChanged()
	FKP.Bind(self)
	if self:IsRunning() then
		FKP.UpdateBindings()
	end
	FKP.EditorRefresh(self)
end

function def:slash(msg)
	msg = string.lower(string.gsub(msg or "", "^%s+", ""))
	if msg == "" or msg == "config" or msg == "options" then
		if _G.MLO and _G.MLO.OpenPlugin then
			_G.MLO:OpenPlugin(self.id)
		end
		return
	end
	if msg == "status" then
		local on = self:IsEnabled() and "on" or "off"
		self:Print(on .. ", " .. tostring(FKP.KeyCount()) .. " keys.")
		return
	end
	self:Print("Usage: /mlo fasterkeypress [status]")
end

if _G.MLO and _G.MLO.RegisterPlugin then
	P = _G.MLO:RegisterPlugin(def) or P
end
