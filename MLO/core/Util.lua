-- MLO - core/Util.lua: shared helpers
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO = ns.MLO

local U = {}
ns.Util = U

local type, pairs, tostring, select, rawget, rawset, pcall = type, pairs, tostring, select, rawget, rawset, pcall
local floor, format, tconcat = math.floor, string.format, table.concat

function U.DeepCopy(src)
	if type(src) ~= "table" then return src end
	local t = {}
	for k, v in pairs(src) do t[k] = U.DeepCopy(v) end
	return t
end

-- Same semantics as AceDB copyDefaults (no wildcards): fills missing keys, keeps user values.
function U.CopyDefaults(dest, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if rawget(dest, k) == nil then rawset(dest, k, {}) end
			if type(dest[k]) == "table" then U.CopyDefaults(dest[k], v) end
		elseif rawget(dest, k) == nil then
			rawset(dest, k, v)
		end
	end
end

function U.Wipe(t)
	for k in pairs(t) do t[k] = nil end
	return t
end

function U.Trim(s)
	return (tostring(s or ""):match("^%s*(.-)%s*$"))
end

local buf = {}
function U.Join(...)
	local n = select("#", ...)
	for i = 1, n do buf[i] = tostring((select(i, ...))) end
	local s = tconcat(buf, " ", 1, n)
	for i = 1, n do buf[i] = nil end
	return s
end

local function clamp01(v)
	v = tonumber(v) or 0
	if v < 0 then return 0 elseif v > 1 then return 1 end
	return v
end
U.Clamp01 = clamp01

function U.Hex(r, g, b)
	return format("%02x%02x%02x", floor(clamp01(r) * 255 + 0.5), floor(clamp01(g) * 255 + 0.5), floor(clamp01(b) * 255 + 0.5))
end

-- Colours may be stored as {r=,g=,b=,a=} or {r,g,b,a}; both are accepted everywhere.
function U.ColorGet(c)
	if type(c) ~= "table" then return 1, 1, 1, 1 end
	local r = c.r or c[1] or 1
	local g = c.g or c[2] or 1
	local b = c.b or c[3] or 1
	local a = c.a or c[4] or 1
	return r, g, b, a
end

function U.ColorMake(template, r, g, b, a)
	if type(template) == "table" and template.r == nil and template[1] ~= nil then
		return { r, g, b, a }
	end
	return { r = r, g = g, b = b, a = a }
end

function U.ErrorHandler(err)
	local h = geterrorhandler and geterrorhandler()
	if h then h(err) end
end

function U.SafeCall(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then U.ErrorHandler(err) end
	return ok
end

-- Evaluates schema callbacks (disabled/hidden/values/label); errors are reported and return nil.
function U.Eval(v, ...)
	if type(v) ~= "function" then return v end
	local ok, res = pcall(v, ...)
	if not ok then U.ErrorHandler(res) return nil end
	return res
end

function U.Prefix()
	return "|cff" .. (ns.accentHex or "3f9eff") .. "MLO|r: "
end

function MLO:Print(...)
	DEFAULT_CHAT_FRAME:AddMessage(U.Prefix() .. U.Join(...))
end
