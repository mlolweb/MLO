-- MLO - core/Timers.lua: one shared OnUpdate scheduler, hidden while idle
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local U = ns.Util

local Timers = {}
ns.Timers = Timers

local type, pcall, tonumber, setmetatable, huge = type, pcall, tonumber, setmetatable, math.huge
local GetTime = GetTime

local frame = CreateFrame("Frame")
frame:Hide()

local timers = {}
local nextDue = huge
local dirty = false

local Handle = {}
Handle.__index = Handle
function Handle:Cancel()
	if not self.cancelled then
		self.cancelled = true
		dirty = true
	end
end
function Handle:IsCancelled() return self.cancelled == true end

local function compact()
	local j = 0
	local n = #timers
	for i = 1, n do
		local t = timers[i]
		if not t.cancelled then
			j = j + 1
			timers[j] = t
		end
	end
	for i = n, j + 1, -1 do timers[i] = nil end
	dirty = false
end

frame:SetScript("OnUpdate", function(self)
	local now = GetTime()
	if now >= nextDue then
		nextDue = huge
		local n = #timers
		for i = 1, n do
			local t = timers[i]
			if not t.cancelled then
				if now >= t.when then
					if t.interval then
						t.when = t.when + t.interval
						if t.when <= now then t.when = now + t.interval end
					else
						t.cancelled = true
						dirty = true
					end
					local ok, err = pcall(t.fn, t)
					if not ok then U.ErrorHandler(err) end
				end
				if not t.cancelled and t.when < nextDue then nextDue = t.when end
			end
		end
		for i = n + 1, #timers do
			local t = timers[i]
			if not t.cancelled and t.when < nextDue then nextDue = t.when end
		end
	end
	if dirty then compact() end
	if #timers == 0 then
		nextDue = huge
		self:Hide()
	end
end)

function Timers.New(owner, delay, fn, interval)
	if type(fn) ~= "function" then error("MLO timer: callback must be a function", 3) end
	delay = tonumber(delay)
	if not delay then error("MLO timer: delay/interval must be a number", 3) end
	if delay < 0 then delay = 0 end
	if interval then interval = delay end
	local t = setmetatable({ when = GetTime() + delay, fn = fn, interval = interval, owner = owner }, Handle)
	timers[#timers + 1] = t
	if t.when < nextDue then nextDue = t.when end
	frame:Show()
	return t
end

function Timers.CancelOwner(owner)
	for i = 1, #timers do
		local t = timers[i]
		if t.owner == owner and not t.cancelled then
			t.cancelled = true
			dirty = true
		end
	end
end

function Timers.Count()
	local c = 0
	for i = 1, #timers do if not timers[i].cancelled then c = c + 1 end end
	return c
end

ns.TimerFrame = frame
