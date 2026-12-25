-- MLO Extra Settings - module registry and lifecycle
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings or {}
ns.ExtraSettings = ES

local type, pairs, ipairs = type, pairs, ipairs

local plugin
local running = false
local modules = {} -- name -> { Apply, Refresh, Enable, Disable }
local order = {}

function ES.Plugin() return plugin end
function ES.DB() return plugin and plugin.db end
function ES.IsRunning() return running end

function ES.Get(key)
	local db = ES.DB()
	if db and db[key] ~= nil then return db[key] end
	local d = ES.defaults
	return d and d[key]
end

function ES.Set(key, value)
	if plugin then plugin:Set(key, value) end
end

function ES.RegisterModule(name, mod)
	if type(name) ~= "string" or type(mod) ~= "table" then return end
	if not modules[name] then
		order[#order + 1] = name
	end
	modules[name] = mod
end

function ES.Bind(P)
	plugin = P
end

local function CallAll(method, key)
	for _, name in ipairs(order) do
		local m = modules[name]
		local fn = m and m[method]
		if type(fn) == "function" then
			ns.Util.SafeCall(fn, m, key)
		end
	end
end

function ES.Enable()
	if running then return end
	running = true
	CallAll("Enable")
	CallAll("Apply")
end

function ES.Disable()
	if not running then return end
	CallAll("Disable")
	running = false
end

function ES.Refresh(key)
	if not running then return end
	CallAll("Refresh", key)
end

function ES.ApplyAll()
	if not running then return end
	CallAll("Apply")
end

local eventRegistrars = {}

function ES.AddEventRegistrar(fn)
	if type(fn) == "function" then
		eventRegistrars[#eventRegistrars + 1] = fn
	end
end

function ES.RegisterModuleEvents(plug)
	-- One plugin owner can keep only one handler per event in the hub.
	-- Fan in every module callback so later modules cannot wipe earlier ones.
	local bags = {}
	local proxy = setmetatable({}, {
		__index = function(_, k)
			if k == "RegisterEvent" then
				return function(_, event, handler)
					if type(event) ~= "string" or type(handler) ~= "function" then return end
					local list = bags[event]
					if not list then
						list = {}
						bags[event] = list
					end
					list[#list + 1] = handler
				end
			end
			return plug[k]
		end,
	})
	local i
	for i = 1, #eventRegistrars do
		ns.Util.SafeCall(eventRegistrars[i], proxy)
	end
	for event, list in pairs(bags) do
		plug:RegisterEvent(event, function(owner, ev, ...)
			local j
			for j = 1, #list do
				ns.Util.SafeCall(list[j], owner, ev, ...)
			end
		end)
	end
end

-- Friend / guild check for social automations (3.3.5)
function ES.FriendCheck(name)
	if not name or name == "" then return false end
	local n = string.lower(name)
	for i = 1, GetNumFriends() do
		local fname = GetFriendInfo(i)
		if fname and string.lower(fname) == n then return true end
	end
	if ES.Get("FriendlyGuild") and IsInGuild() then
		for i = 1, GetNumGuildMembers() do
			local gname = GetGuildRosterInfo(i)
			if gname and string.lower(gname) == n then return true end
		end
	end
	return false
end

function ES.IsOverrideKeyDown()
	local k = tonumber(ES.Get("AutoQuestKey")) or 1
	if k == 2 then return IsAltKeyDown() end
	if k == 3 then return IsControlKeyDown() end
	return IsShiftKeyDown()
end

function ES.QuestAutomationAllowed()
	local held = ES.IsOverrideKeyDown()
	if ES.Get("AutoQuestShift") then
		return held
	end
	return not held
end
