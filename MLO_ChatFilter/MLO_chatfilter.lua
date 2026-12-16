-- MLO Chat Filter plugin (replaces ChatFilterX)
-- Created by Sorcher @ Icecrown
--
-- Chat spam filters with custom rules, chat-tab buttons, duplicate throttle,
-- and Dalaran opposite-faction hiding. Settings live in MLO AceDB profiles.
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local CF = ns.ChatFilter or {}
ns.ChatFilter = CF

local P

local def = {
	id = "chatfilter",
	name = "Chat Filter",
	version = "1.0",
	category = "General",
	desc = "Chat spam filters with custom rules, chat buttons, and duplicate throttle.",
	icon = "Interface\\Icons\\Spell_Holy_Silence",
	defaultEnabled = false,
	defaults = CF.defaults,
	settings = {},
	settingsTabs = CF.BuildSettingsTabs(),
}

function def:OnInitialize()
	P = self
	CF.Bind(self)
end

function def:OnEnable()
	CF.Enable()
end

function def:OnDisable()
	CF.Disable()
end

function def:OnSettingChanged(key, value)
	CF.OnSettingChanged(key, value)
	if ns.Renderer and ns.Renderer.RefreshStates then
		ns.Renderer.RefreshStates()
	end
end

function def:OnProfileChanged()
	CF.Bind(self)
	if self:IsRunning() then
		CF.Disable()
		ns.Events.UnregisterAll(self)
		CF.Enable()
	elseif CF.RebuildButtons then
		CF.RebuildButtons()
	end
end

function def:slash(msg)
	msg = tostring(msg or "")
	msg = string.gsub(msg, "^%s+", "")
	local cmd, rest = string.match(msg, "^(%S*)%s*(.-)$")
	cmd = string.lower(cmd or "")
	rest = rest or ""

	if cmd == "" or cmd == "config" or cmd == "options" then
		if _G.MLO and _G.MLO.OpenPlugin then
			_G.MLO:OpenPlugin(self.id)
		end
		return
	end
	if cmd == "on" or cmd == "off" then
		if cmd == "on" then
			self:Enable()
		else
			self:Disable()
		end
		self:Print("chat filters " .. (cmd == "on" and "enabled." or "disabled (nothing is hidden)."))
		return
	end
	if cmd == "add" then
		if CF.AddRule(rest) then
			self:Print("added rule: " .. CF.Esc(rest) .. " (" .. CF.GetSpamlistCount() .. " global rules)")
			if ns.Window and ns.Window.RefreshAll then ns.Window.RefreshAll() end
		else
			self:Print("usage: /mlo chatfilter add <rule>")
		end
		return
	end
	if cmd == "test" then
		local _, result = CF.Test(rest)
		self:Print(CF.Esc(result))
		return
	end
	if cmd == "log" then
		local entries = CF.GetLog()
		if #entries == 0 then
			self:Print("nothing hidden yet this session.")
		else
			self:Print("last " .. math.min(#entries, 15) .. " hidden lines (newest first):")
			for i = 1, math.min(#entries, 15) do
				local e = entries[i]
				DEFAULT_CHAT_FRAME:AddMessage(string.format(
					"  |cff9a9a9a%s [%s] %s:|r %s |cffff8080(%s)|r",
					e.time, CF.Esc(e.channel), CF.Esc(e.sender), CF.Esc(e.text), CF.Esc(e.reason)
				))
			end
		end
		return
	end
	if cmd == "stats" then
		local lines = CF.StatsLines()
		self:Print(CF.Esc(lines[1]))
		for i = 2, #lines do
			DEFAULT_CHAT_FRAME:AddMessage(CF.Esc(lines[i]))
		end
		return
	end
	if cmd == "reset" then
		CF.ConfirmResetDefaults()
		return
	end
	if cmd == "ignore" then
		if rest == "" then
			local list = CF.GetSoftIgnoreList()
			if #list == 0 then
				self:Print("soft-ignore list is empty. /mlo chatfilter ignore <name>")
			else
				self:Print("soft-ignore (" .. #list .. ", account-wide): " .. table.concat(list, ", "))
			end
			return
		end
		local ok, result = CF.AddSoftIgnore(rest)
		if ok then
			self:Print("soft-ignore added: " .. CF.Esc(result) .. " (account-wide, silent)")
			if ns.Window and ns.Window.RefreshAll then ns.Window.RefreshAll() end
		else
			self:Print(tostring(result or "usage: /mlo chatfilter ignore <name>"))
		end
		return
	end
	if cmd == "unignore" then
		if rest == "" then
			self:Print("usage: /mlo chatfilter unignore <name>")
			return
		end
		if CF.RemoveSoftIgnore(rest) then
			self:Print("removed soft-ignore: " .. CF.Esc(rest))
			if ns.Window and ns.Window.RefreshAll then ns.Window.RefreshAll() end
		else
			self:Print("not on soft-ignore list: " .. CF.Esc(rest))
		end
		return
	end
	self:Print("Usage: /mlo chatfilter [on|off|add|test|log|stats|ignore|unignore|reset]")
end

if _G.MLO and _G.MLO.RegisterPlugin then
	P = _G.MLO:RegisterPlugin(def) or P
end

-- Right-click a name in chat: "Ignore +" under Blizzard's Ignore.
if CF.EnsureSoftIgnoreMenu then
	CF.EnsureSoftIgnoreMenu()
end
if type(hooksecurefunc) == "function" and not CF._softIgnoreMenuHooked then
	CF._softIgnoreMenuHooked = true
	hooksecurefunc("UnitPopup_OnClick", function(self)
		if not self or self.value ~= CF.SOFT_IGNORE_BUTTON then return end
		local dd = _G.UIDROPDOWNMENU_OPEN_MENU or _G.UIDROPDOWNMENU_INIT_MENU
		local name = dd and dd.name
		if (type(name) ~= "string" or name == "") and dd and dd.unit and type(UnitName) == "function" then
			name = UnitName(dd.unit)
		end
		if type(name) ~= "string" or name == "" then
			if P then P:Print("could not read that name.") end
			return
		end
		if CF.IsSoftIgnored(name) then
			if CF.RemoveSoftIgnore(name) then
				if P then P:Print("removed soft-ignore: " .. CF.Esc(name)) end
				if ns.Window and ns.Window.RefreshAll then ns.Window.RefreshAll() end
			elseif P then
				P:Print("not on soft-ignore list: " .. CF.Esc(name))
			end
			return
		end
		local ok, result = CF.AddSoftIgnore(name)
		if ok then
			if P then P:Print("soft-ignore added: " .. CF.Esc(result) .. " (account-wide, silent)") end
			if ns.Window and ns.Window.RefreshAll then ns.Window.RefreshAll() end
		elseif P then
			P:Print(tostring(result or "could not add that name."))
		end
	end)
end
