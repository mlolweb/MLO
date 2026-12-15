-- MLO - core/Events.lua: one shared, owner-tagged event frame
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local U = ns.Util

local Events = {}
ns.Events = Events

local type, pairs, next, pcall, format = type, pairs, next, pcall, string.format

local frame = CreateFrame("Frame")
local handlers = {} -- event -> { [owner] = handler }
local depth = {}    -- event -> nested dispatch depth
local pending = {}  -- event -> { [owner] = handler } (new keys added while dispatching)

local function call(owner, handler, event, ...)
	local fn = handler
	if type(fn) == "string" then
		fn = owner[handler]
		if type(fn) ~= "function" then
			U.ErrorHandler(format("MLO: event handler method %q not found for %s", handler, event))
			return
		end
	end
	local ok, err = pcall(fn, owner, event, ...)
	if not ok then U.ErrorHandler(err) end
end

function Events.Register(owner, event, handler)
	if type(event) ~= "string" or event == "" then error("MLO RegisterEvent: event must be a string", 3) end
	if handler == nil then handler = event end
	local ht = type(handler)
	if ht ~= "function" and ht ~= "string" then error("MLO RegisterEvent: handler must be a function or a method name", 3) end
	local list = handlers[event]
	if depth[event] and (not list or list[owner] == nil) then
		local p = pending[event]
		if not p then p = {}; pending[event] = p end
		p[owner] = handler
		return
	end
	if not list then
		-- Register with the engine first so a bad event name cannot leave an
		-- orphan handlers[event] that forever skips RegisterEvent.
		local ok, err = pcall(frame.RegisterEvent, frame, event)
		if not ok then
			error(err or ("MLO RegisterEvent failed: " .. tostring(event)), 3)
		end
		list = {}
		handlers[event] = list
	end
	list[owner] = handler
end

function Events.Unregister(owner, event)
	local p = pending[event]
	if p then
		p[owner] = nil
		if next(p) == nil then pending[event] = nil end
	end
	local list = handlers[event]
	if list and list[owner] ~= nil then
		list[owner] = nil
		if next(list) == nil then
			handlers[event] = nil
			frame:UnregisterEvent(event)
		end
	end
end

function Events.UnregisterAll(owner)
	for event, list in pairs(handlers) do
		if list[owner] ~= nil then Events.Unregister(owner, event) end
	end
	for event, p in pairs(pending) do
		if p[owner] ~= nil then
			p[owner] = nil
			if next(p) == nil then pending[event] = nil end
		end
	end
end

function Events.IsRegistered(owner, event)
	local list = handlers[event]
	return (list and list[owner] ~= nil) or (pending[event] and pending[event][owner] ~= nil) or false
end

frame:SetScript("OnEvent", function(self, event, ...)
	local list = handlers[event]
	if not list then return end
	depth[event] = (depth[event] or 0) + 1
	for owner, handler in pairs(list) do
		-- skip owners unregistered earlier in this same dispatch
		if list[owner] ~= nil then call(owner, handler, event, ...) end
	end
	local d = depth[event] - 1
	if d > 0 then depth[event] = d return end
	depth[event] = nil
	local p = pending[event]
	if p then
		pending[event] = nil
		for owner, handler in pairs(p) do Events.Register(owner, event, handler) end
	end
end)

ns.EventFrame = frame
