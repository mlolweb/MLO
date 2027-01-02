-- MLO - core/Slash.lua: /mlo
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U = ns.MLO, ns.Util

local Slash = {}
ns.Slash = Slash

local ipairs = ipairs
local extraCmds = {}

-- Extra commands are not listed in /mlo help. Built-in commands still win.
function Slash.Register(cmd, fn)
	if type(cmd) ~= "string" or type(fn) ~= "function" then return false end
	cmd = cmd:lower()
	if cmd == "" then return false end
	extraCmds[cmd] = fn
	return true
end

function Slash.Parse(msg)
	msg = U.Trim(msg)
	local cmd, rest = msg:match("^(%S+)%s*(.-)$")
	if not cmd then return nil, "" end
	return cmd:lower(), U.Trim(rest)
end

local function ShownName(id, fallback)
	if ns.Features and ns.Features.DisplayName then
		local n = ns.Features.DisplayName(id)
		if type(n) == "string" and n ~= "" then return n end
	end
	return fallback
end

local function PluginList()
	if ns.Features and ns.Features.ListIds then
		local ids = ns.Features.ListIds()
		return #ids > 0 and table.concat(ids, ", ") or "none"
	end
	local t = {}
	for _, P in ipairs(ns.Plugins.order) do t[#t + 1] = P.id end
	return #t > 0 and table.concat(t, ", ") or "none"
end

function Slash.Help()
	local c = "|cff" .. (ns.accentHex or "3f9eff")
	MLO:Print("commands:")
	local lines = {
		{ "/mlo", "toggle the window" },
		{ "/mlo about | settings | profiles", "open that page" },
		{ "/mlo enable <plugin>", "enable a plugin" },
		{ "/mlo disable <plugin>", "disable a plugin" },
		{ "/mlo reset [plugin]", "reset a plugin, or the whole profile" },
		{ "/mlo minimap", "show or hide the minimap button" },
		{ "/mlo version", "show the version" },
		{ "/mlo <plugin> [args]", "plugin command or settings page" },
	}
	for _, l in ipairs(lines) do
		DEFAULT_CHAT_FRAME:AddMessage("   " .. c .. l[1] .. "|r - " .. l[2])
	end
	DEFAULT_CHAT_FRAME:AddMessage("   Plugins: " .. PluginList())
end

function Slash.Handle(msg)
	local cmd, rest = Slash.Parse(msg)
	local Plugins = ns.Plugins
	if not cmd then
		MLO:ToggleWindow()
	elseif cmd == "help" or cmd == "?" then
		Slash.Help()
	elseif cmd == "version" then
		MLO:Print("v" .. MLO.version .. " - Created by Sorcher @ Icecrown")
	elseif cmd == "about" or cmd == "settings" then
		MLO:OpenWindow("__general")
	elseif cmd == "profiles" then
		MLO:OpenWindow("__profiles")
	elseif cmd == "minimap" then
		ns.Minimap.Toggle()
	elseif cmd == "enable" or cmd == "disable" then
		local feat = ns.Features and ns.Features.NeedsReload and ns.Features.NeedsReload(rest)
		local P = Plugins.Find(rest)
		if not feat and not P then
			MLO:Print("Unknown plugin '" .. rest .. "'. Plugins: " .. PluginList())
		else
			local id = (P and P.id) or rest
			local name = ShownName(id, (P and P.name) or rest)
			if ns.Features and feat then
				ns.Features.SetEnabled(rest, cmd == "enable")
			elseif cmd == "enable" then
				P:Enable()
			else
				P:Disable()
			end
			MLO:Print(name .. (cmd == "enable" and " |cff40ff40enabled|r." or " |cffff5050disabled|r."))
		end
	elseif cmd == "reset" then
		if rest == "" then
			ns.Confirm("Reset the profile '" .. ns.DB.CurrentProfile() .. "' to defaults?", function()
				ns.DB.ResetProfile()
				MLO:Print("Profile reset.")
			end)
		else
			local P = Plugins.Find(rest)
			if not P then
				MLO:Print("Unknown plugin '" .. rest .. "'. Plugins: " .. PluginList())
			else
				Plugins.Reset(P)
				local shown = ShownName(P.id, P.name)
				MLO:Print(shown .. " settings reset to defaults.")
			end
		end
	else
		local extra = extraCmds[cmd]
		if extra then
			U.SafeCall(extra, rest)
			return
		end
		local P = Plugins.Find(cmd)
		local feat = ns.Features and ns.Features.NeedsReload and ns.Features.NeedsReload(cmd)
		if P then
			if type(P.slash) == "function" then
				U.SafeCall(P.slash, P, rest)
			else
				MLO:OpenWindow(P.id)
			end
		elseif feat then
			MLO:OpenWindow(cmd)
		else
			MLO:Print("Unknown command '" .. cmd .. "'. Type /mlo help")
		end
	end
end

SLASH_MLO1 = "/mlo"
SlashCmdList["MLO"] = Slash.Handle
