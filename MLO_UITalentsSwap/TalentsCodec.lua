-- MLO - UI & Talents Swap talent string import and export
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local Store = ns.UITswap
local Talents = ns.UITalentsSwap and ns.UITalentsSwap.Talents
if not Store or not Talents then return end

local tonumber, type, tostring = tonumber, type, tostring
local strlower, strupper, strsub, strfind, gsub = string.lower, string.upper, string.sub, string.find, string.gsub
local tsort = table.sort
local floor = math.floor
local function GetTalentInfo(...)
	return _G.GetTalentInfo(...)
end
local function GetNumTalents(...)
	return _G.GetNumTalents(...)
end
local function LoadAddOn(...)
	if _G.LoadAddOn then return _G.LoadAddOn(...) end
end

local WH_KEY = "0zMcmVokRsaqbdrfwihuGINALpTjnyxtgevElBCDFHJKOPQSUWXYZ123456789"
local WH_CLASSES = {
	"DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST",
	"ROGUE", "SHAMAN", "WARLOCK", "WARRIOR", "DEATHKNIGHT",
}
local CLASS_ALIAS = {
	druid = "DRUID",
	hunter = "HUNTER",
	mage = "MAGE",
	paladin = "PALADIN",
	priest = "PRIEST",
	rogue = "ROGUE",
	shaman = "SHAMAN",
	warlock = "WARLOCK",
	warrior = "WARRIOR",
	deathknight = "DEATHKNIGHT",
	["death-knight"] = "DEATHKNIGHT",
	dk = "DEATHKNIGHT",
}
local CLASS_LABEL = {
	DRUID = "Druid",
	HUNTER = "Hunter",
	MAGE = "Mage",
	PALADIN = "Paladin",
	PRIEST = "Priest",
	ROGUE = "Rogue",
	SHAMAN = "Shaman",
	WARLOCK = "Warlock",
	WARRIOR = "Warrior",
	DEATHKNIGHT = "Death Knight",
}
local SPECS = {
	WARRIOR = { "Arms", "Fury", "Protection" },
	PALADIN = { "Holy", "Protection", "Retribution" },
	HUNTER = { "Beast Mastery", "Marksmanship", "Survival" },
	ROGUE = { "Assassination", "Combat", "Subtlety" },
	PRIEST = { "Discipline", "Holy", "Shadow" },
	DEATHKNIGHT = { "Blood", "Frost", "Unholy" },
	SHAMAN = { "Elemental", "Enhancement", "Restoration" },
	MAGE = { "Arcane", "Fire", "Frost" },
	WARLOCK = { "Affliction", "Demonology", "Destruction" },
	DRUID = { "Balance", "Feral", "Restoration" },
}

local function Num(v)
	return tonumber(v) or 0
end

local function Trim(s)
	s = tostring(s or "")
	s = gsub(s, "^%s+", "")
	s = gsub(s, "%s+$", "")
	return s
end

local function UrlDecode(s)
	s = gsub(s, "+", " ")
	s = gsub(s, "%%(%x%x)", function(h)
		return string.char(tonumber(h, 16) or 0)
	end)
	return s
end

local function ClassToken(name)
	if type(name) ~= "string" or name == "" then return nil end
	local key = strlower(name)
	key = gsub(key, "%s+", "")
	return CLASS_ALIAS[key]
end

local function EnsureTalentData()
	if LoadAddOn then LoadAddOn("Blizzard_TalentUI") end
	if not GetNumTalents or not GetTalentInfo then
		return false, "Talent data is not available."
	end
	local n = GetNumTalents(1, false, false) or 0
	if n <= 0 then
		return false, "Talent data is not available."
	end
	return true
end

local function VisualTrees()
	local group = Talents.ActiveGroup()
	local trees = {}
	local tab
	for tab = 1, 3 do
		local list = {}
		local n = GetNumTalents(tab, false, false) or 0
		local i
		for i = 1, n do
			local _, _, tier, col, _, maxRank = GetTalentInfo(tab, i, false, false, group)
			list[i] = {
				index = i,
				tier = Num(tier),
				col = Num(col),
				maxRank = Num(maxRank),
			}
		end
		tsort(list, function(a, b)
			if a.tier ~= b.tier then return a.tier < b.tier end
			if a.col ~= b.col then return a.col < b.col end
			return a.index < b.index
		end)
		trees[tab] = list
	end
	return trees
end

local function EmptyRanks(trees)
	local ranks = {}
	local tab
	for tab = 1, 3 do
		ranks[tab] = {}
		local n = GetNumTalents(tab, false, false) or 0
		local i
		for i = 1, n do
			ranks[tab][i] = 0
		end
	end
	return ranks
end

local function TreePoints(ranks)
	local pts = { 0, 0, 0 }
	local tab
	for tab = 1, 3 do
		local row = ranks[tab]
		if type(row) == "table" then
			local i
			for i = 1, #row do
				pts[tab] = pts[tab] + (tonumber(row[i]) or 0)
			end
		end
	end
	return pts
end

local function SpecText(pts)
	return pts[1] .. "/" .. pts[2] .. "/" .. pts[3]
end

function Talents.SpecNameFromPoints(pts, class)
	class = class or Store.PlayerClass()
	local names = SPECS[class]
	if not names or type(pts) ~= "table" then return "Talents" end
	local best, bestPts, ties = 1, pts[1] or 0, 0
	local i
	for i = 1, 3 do
		local p = pts[i] or 0
		if p > bestPts then
			best, bestPts, ties = i, p, 0
		elseif p == bestPts then
			ties = ties + 1
		end
	end
	if bestPts <= 0 then return "Talents" end
	if ties > 0 then return names[best] end
	return names[best]
end

function Talents.DefaultImportName(build)
	if type(build) ~= "table" then return "Talents-0/0/0" end
	local pts = TreePoints(build.ranks or {})
	local spec = Talents.SpecNameFromPoints(pts, build.class)
	return spec .. "-" .. SpecText(pts)
end

local function FinishBuild(class, ranks, trees)
	local player = Store.PlayerClass()
	if class and class ~= player then
		local label = CLASS_LABEL[class] or class
		return nil, "That build is for " .. label .. "."
	end
	local tab
	for tab = 1, 3 do
		local row = ranks[tab]
		local list = trees[tab]
		local i
		for i = 1, #list do
			local talent = list[i]
			local rank = tonumber(row[talent.index]) or 0
			if rank < 0 or rank > talent.maxRank then
				return nil, "That talent string does not fit this class."
			end
			row[talent.index] = rank
		end
	end
	local pts = TreePoints(ranks)
	if pts[1] + pts[2] + pts[3] <= 0 then
		return nil, "That talent string has no points."
	end
	return {
		class = player,
		ranks = ranks,
		spec = SpecText(pts),
		points = pts,
	}
end

local function ApplyVisualDigits(ranks, trees, tab, digits)
	local list = trees[tab]
	if not list then return false end
	if #digits > #list then return false end
	local i
	for i = 1, #digits do
		local rank = tonumber(strsub(digits, i, i))
		if not rank then return false end
		ranks[tab][list[i].index] = rank
	end
	return true
end

local function SplitTrees(code)
	local trees = { "", "", "" }
	local n = 1
	local i
	for i = 1, #code do
		local ch = strsub(code, i, i)
		if ch == "-" then
			n = n + 1
			if n > 3 then return nil end
		elseif strfind(ch, "%d") then
			trees[n] = trees[n] .. ch
		else
			return nil
		end
	end
	return trees
end

local function ParseDashDigits(code, class, trees)
	code = tostring(code or "")
	local cut = strfind(code, "_", 1, true)
	if cut then code = strsub(code, 1, cut - 1) end
	cut = strfind(code, "/", 1, true)
	if cut then code = strsub(code, 1, cut - 1) end
	code = gsub(code, "%s+", "")
	if code == "" or not strfind(code, "%d") then
		return nil, "Could not read that talent string."
	end
	local parts = SplitTrees(code)
	if not parts then
		return nil, "Could not read that talent string."
	end
	local ranks = EmptyRanks(trees)
	local tab
	for tab = 1, 3 do
		if not ApplyVisualDigits(ranks, trees, tab, parts[tab]) then
			return nil, "That talent string does not fit this class."
		end
	end
	return FinishBuild(class, ranks, trees)
end

local function ParseBlizzardDigits(code, class, trees)
	code = gsub(tostring(code or ""), "%D", "")
	local need = #trees[1] + #trees[2] + #trees[3]
	if #code < 1 then
		return nil, "Could not read that talent string."
	end
	if #code > need then
		code = strsub(code, 1, need)
	end
	local ranks = EmptyRanks(trees)
	local pos = 1
	local tab
	for tab = 1, 3 do
		local n = #trees[tab]
		local chunk = strsub(code, pos, pos + n - 1)
		if not ApplyVisualDigits(ranks, trees, tab, chunk) then
			return nil, "That talent string does not fit this class."
		end
		pos = pos + n
	end
	return FinishBuild(class, ranks, trees)
end

local function KeyIndex(ch)
	local i = strfind(WH_KEY, ch, 1, true)
	if not i then return nil end
	return i - 1
end

local function ParsePacked(code, trees)
	code = tostring(code or "")
	local cut = strfind(code, ":", 1, true)
	if cut then code = strsub(code, 1, cut - 1) end
	code = gsub(code, "%s+", "")
	if #code < 2 then
		return nil, "Could not read that talent string."
	end
	local classPos = KeyIndex(strsub(code, 1, 1))
	if not classPos then
		return nil, "Could not read that talent string."
	end
	local classIndex = floor(classPos / 3) + 1
	local class = WH_CLASSES[classIndex]
	if not class then
		return nil, "Could not read that talent string."
	end
	local ranks = EmptyRanks(trees)
	local tab, vis = 1, 1
	local i
	for i = 2, #code do
		local ch = strsub(code, i, i)
		if ch == "Z" then
			tab = tab + 1
			vis = 1
			if tab > 3 then break end
		else
			local idx = KeyIndex(ch)
			if not idx then
				return nil, "Could not read that talent string."
			end
			local a = floor(idx / 6)
			local b = idx % 6
			if tab > 3 then
				return nil, "That talent string does not fit this class."
			end
			local list = trees[tab]
			if vis <= #list then
				ranks[tab][list[vis].index] = a
				vis = vis + 1
			end
			if vis <= #list then
				ranks[tab][list[vis].index] = b
				vis = vis + 1
			elseif b ~= 0 then
				return nil, "That talent string does not fit this class."
			end
			if vis > #list then
				tab = tab + 1
				vis = 1
			end
		end
	end
	return FinishBuild(class, ranks, trees)
end

local function TavernBitPos(ch)
	local e = string.byte(ch)
	if not e then return nil end
	local n
	if e <= 57 then
		n = tonumber(ch)
	else
		local shift = (e >= 97) and 87 or 32
		n = e - shift
	end
	if not n or n < 0 then return nil end
	return floor(n / 4) + 1, (n % 4) + 1
end

local function ParseTavernBits(code, class, trees)
	code = gsub(tostring(code or ""), "%s+", "")
	if code == "" then
		return nil, "Could not read that talent string."
	end
	local ranks = EmptyRanks(trees)
	local tab = 1
	local grid = {}
	local t
	for t = 1, 3 do
		grid[t] = {}
		local i
		for i = 1, #trees[t] do
			local talent = trees[t][i]
			grid[t][talent.tier] = grid[t][talent.tier] or {}
			grid[t][talent.tier][talent.col] = talent
		end
	end
	local i
	for i = 1, #code do
		local ch = strsub(code, i, i)
		if ch == "A" then
			tab = 1
		elseif ch == "B" then
			tab = 2
		elseif ch == "C" then
			tab = 3
		elseif ch ~= "-" then
			local tier, col = TavernBitPos(ch)
			local talent = tier and grid[tab] and grid[tab][tier] and grid[tab][tier][col]
			if not talent then
				return nil, "Could not read that talent string."
			end
			local cur = ranks[tab][talent.index] or 0
			if cur >= talent.maxRank then
				return nil, "That talent string does not fit this class."
			end
			ranks[tab][talent.index] = cur + 1
		end
	end
	return FinishBuild(class, ranks, trees)
end

local function LooksLikeTavern(code)
	if type(code) ~= "string" or code == "" then return false end
	if not strfind(code, "[ABC]") then return false end
	return strfind(code, "^[ABC][0-9A-Za-z]+$") ~= nil
end

local function LooksLikeDash(code)
	return type(code) == "string" and strfind(code, "^[%d%-]+$") ~= nil and strfind(code, "%d") ~= nil
end

local function LooksLikePacked(code)
	if type(code) ~= "string" or #code < 2 then return false end
	if strfind(code, "[^%w]") then return false end
	local classPos = KeyIndex(strsub(code, 1, 1))
	if not classPos then return false end
	local classIndex = floor(classPos / 3) + 1
	return WH_CLASSES[classIndex] ~= nil
end

local function ExtractClassAndCode(text)
	local class, code

	local mloClass, mloCode = text:match("[Mm][Ll][Oo]1:([%a%-]+):([%d%-]+)")
	if mloClass and mloCode then
		return ClassToken(mloClass), mloCode, "dash"
	end

	local whmlClass, whmlCode = text:match("%[talent=([%a%-]+)/([^%]]+)%]")
	if whmlClass and whmlCode then
		return ClassToken(whmlClass), whmlCode, "dash"
	end

	local whClass, whCode = text:match("talent%-calc/embed/([%a%-]+)/([^/%s]+)")
	if not whClass then
		whClass, whCode = text:match("talent%-calc/([%a%-]+)/([^/%s]+)")
	end
	if whClass and whCode and ClassToken(whClass) then
		return ClassToken(whClass), whCode, "dash"
	end

	local tvClass, tvCode = text:match("talent%-calculator/([%a%-]+).*[?&]t=([0-9A-Za-z]+)")
	if not tvClass then
		tvClass, tvCode = text:match("talent%-calculator/([%a%-]+)#%?t=([0-9A-Za-z]+)")
	end
	if tvCode then
		return ClassToken(tvClass), tvCode, "tavern"
	end
	tvCode = text:match("[#&?]t=([0-9A-Za-z]+)")
	if tvCode and strfind(strlower(text), "warcrafttavern", 1, true) then
		tvClass = text:match("talent%-calculator/([%a%-]+)")
		return ClassToken(tvClass), tvCode, "tavern"
	end

	local blizzClass, blizzCode = text:match("talent[=#]([%a%-]+)%-(%d+)")
	if not blizzClass then
		blizzClass, blizzCode = text:match("[?&]talent=([%a%-]+)%-(%d+)")
	end
	if blizzClass and blizzCode and ClassToken(blizzClass) then
		return ClassToken(blizzClass), blizzCode, "blizzard"
	end

	local packed = text:match("talent%-calculator#([%w:]+)")
	if not packed then
		packed = text:match("talent#([%w:]+)")
	end
	if packed then
		local head = packed:match("^([^:]+)") or packed
		if strfind(head, "^[%a%-]+%-%d+$") then
			local c, d = head:match("^([%a%-]+)%-(%d+)$")
			return ClassToken(c), d, "blizzard"
		end
		if LooksLikePacked(head) then
			return nil, head, "packed"
		end
	end

	local pathClass, tal = text:match("/([%a%-]+)/talents.-tal=([%d]+)")
	if not tal then
		tal = text:match("[?&]tal=([%d]+)")
		pathClass = text:match("/([%a%-]+)/talents")
	end
	if tal then
		return ClassToken(pathClass), tal, "blizzard"
	end

	local raw = Trim(text)
	raw = gsub(raw, '^"+', "")
	raw = gsub(raw, '"+$', "")
	if raw:match("^[Mm][Ll][Oo]1:") then
		local c, d = raw:match("^[Mm][Ll][Oo]1:([%a%-]+):([%d%-]+)$")
		return ClassToken(c), d, "dash"
	end
	if LooksLikeDash(raw) then
		return nil, raw, "dash"
	end
	if LooksLikeTavern(raw) then
		return nil, raw, "tavern"
	end
	if raw:match("^[%a%-]+%-%d+$") then
		local c, d = raw:match("^([%a%-]+)%-(%d+)$")
		return ClassToken(c), d, "blizzard"
	end
	if LooksLikePacked(raw) then
		return nil, raw, "packed"
	end
	if raw:match("^%d+$") and #raw >= 10 then
		return nil, raw, "blizzard"
	end
	return nil, nil, nil
end

function Talents.ParseImport(text)
	local ok, why = EnsureTalentData()
	if not ok then return nil, why end
	text = UrlDecode(Trim(text))
	if text == "" then
		return nil, "Paste a talent calculator link or export string."
	end
	local trees = VisualTrees()
	local class, code, kind = ExtractClassAndCode(text)
	if not kind or not code then
		return nil, "Could not read that talent string."
	end
	if kind == "dash" then
		return ParseDashDigits(code, class, trees)
	end
	if kind == "tavern" then
		return ParseTavernBits(code, class, trees)
	end
	if kind == "blizzard" then
		return ParseBlizzardDigits(code, class, trees)
	end
	if kind == "packed" then
		return ParsePacked(code, trees)
	end
	return nil, "Could not read that talent string."
end

function Talents.ExportString(build)
	local ok, why = EnsureTalentData()
	if not ok then return nil, why end
	if type(build) ~= "table" or type(build.ranks) ~= "table" then
		return nil, "No talent profile to export."
	end
	local trees = VisualTrees()
	local parts = {}
	local tab
	for tab = 1, 3 do
		local digits = {}
		local list = trees[tab]
		local i
		for i = 1, #list do
			local rank = tonumber(build.ranks[tab] and build.ranks[tab][list[i].index]) or 0
			digits[i] = tostring(rank)
		end
		local s = table.concat(digits)
		s = gsub(s, "0+$", "")
		parts[tab] = s
	end
	while #parts > 1 and parts[#parts] == "" do
		parts[#parts] = nil
	end
	local class = Store.PlayerClass()
	return "MLO1:" .. class .. ":" .. table.concat(parts, "-")
end

function Talents.ImportBuild(name, build)
	local cleaned, err = Store.ValidateName(name)
	if not cleaned then return false, err end
	if type(build) ~= "table" or type(build.ranks) ~= "table" then
		return false, "Could not read that talent string."
	end
	local fits, fitErr = Talents.BuildFits(build)
	if not fits then return false, fitErr end
	local pts = TreePoints(build.ranks)
	local savedBuild = {
		spec = SpecText(pts),
		ranks = build.ranks,
	}
	local putOk, saved = Store.TalentPut(cleaned, savedBuild)
	if not putOk then return false, saved end
	return true, saved
end
