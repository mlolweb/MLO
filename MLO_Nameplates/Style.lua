-- MLO - Nameplates: custom style overlay and class cache
-- Created by Sorcher @ Icecrown
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end

local NP = ns.Nameplates or {}
ns.Nameplates = NP

local S = {}
NP.Style = S

local pairs, type, tonumber = pairs, type, tonumber
local CLASS_TEX = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local CACHE_MAX = 300
local LEVEL_SIZE = 8
local TALENT_SIZE = 7

-- One character per class keeps the SavedVariable string small.
local CLASS_CODE = {
	WARRIOR = "1", PALADIN = "2", HUNTER = "3", ROGUE = "4", PRIEST = "5",
	DEATHKNIGHT = "6", SHAMAN = "7", MAGE = "8", WARLOCK = "9", DRUID = "0",
}
local CODE_CLASS = {
	["1"] = "WARRIOR", ["2"] = "PALADIN", ["3"] = "HUNTER", ["4"] = "ROGUE",
	["5"] = "PRIEST", ["6"] = "DEATHKNIGHT", ["7"] = "SHAMAN", ["8"] = "MAGE",
	["9"] = "WARLOCK", ["0"] = "DRUID",
}

-- WotLK 3.3.5 talent tabs, in the order GetTalentTabInfo returns them.
-- The specialization is the tab with the most points.
local TREES = {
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

local db
local plates
local tokens = {}
local tokenKey = ""
local byName = {}
local order = {}
local touch = {}
local dirty = false
local talentByName = {}
local talentTree = {}
local talentOrder = {}
local talentDirty = false
local talentTouch = {}
local talentSeen = {}
local guidToken = {}
local pendingGUID
local pendingToken
local pendingName
local pendingSnap
local pendingAt = 0
local lastNotify = -1000
local lastTalentName
local lastSentName
local forceTarget = false
local forceMouse = false
local loaded = false
local saveElapsed = 0
local scanElapsed = 0
local inspectBlocked = false
local cleuOn = false
local running = false
-- Stays false through the loading screen. The first real frame sets it.
local worldIn = false
local SCAN_EVERY = 0.25
local SetCleu

local function Clear(t)
	if type(wipe) == "function" then
		wipe(t)
		return
	end
	for k in pairs(t) do t[k] = nil end
end

local function SetA(obj, a)
	if obj and obj.SetAlpha then obj:SetAlpha(a) end
end

local function MakeIcon(plate)
	local host = CreateFrame("Frame", nil, plate)
	host:EnableMouse(false)
	host:SetFrameLevel((plate:GetFrameLevel() or 0) + 6)
	local icon = host:CreateTexture(nil, "OVERLAY")
	icon:SetAllPoints(host)
	icon:Hide()
	host.icon = icon
	host:Hide()
	return host
end

local function Capture(plate, st)
	local regions = { plate:GetRegions() }
	local fonts = {}
	local i
	for i = 1, #regions do
		local r = regions[i]
		if r and r.GetObjectType and r:GetObjectType() == "FontString" then
			fonts[#fonts + 1] = r
		end
	end
	local cast
	local kids = { plate:GetChildren() }
	for i = 1, #kids do
		local c = kids[i]
		if c and c ~= st.bar and c.GetObjectType and c:GetObjectType() == "StatusBar" then
			cast = c
			break
		end
	end
	return {
		regions = regions,
		nameFs = fonts[1],
		levelFs = fonts[2],
		skull = regions[9],
		highlight = regions[6],
		health = st.bar,
		cast = cast,
	}
end

local function ShowNative(info)
	SetA(info.health, 1)
	SetA(info.cast, 1)
	local i
	for i = 1, #info.regions do SetA(info.regions[i], 1) end
end

local function Norm(name)
	if type(name) ~= "string" then return nil end
	name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	name = name:gsub("\226\128\147", "-"):gsub("\226\128\148", "-")
	name = name:gsub("^%s+", ""):gsub("%s+$", "")
	if name == "" then return nil end
	local base = name:match("^([^%-]+)")
	if base then base = base:gsub("%s+$", "") end
	if not base or base == "" then base = name end
	return base
end

local function IconSize()
	local size = db and tonumber(db.iconSize) or 20
	if size < 12 then size = 12 elseif size > 40 then size = 40 end
	return size
end

local function ReadName(info)
	if not info then return nil end
	local text = info.nameFs and info.nameFs.GetText and info.nameFs:GetText()
	if type(text) == "string" then
		text = text:gsub("^%s+", ""):gsub("%s+$", "")
		if text ~= "" then info.savedName = text end
	end
	return info.savedName
end

local function PlateIsEnemy(info)
	local bar = info and info.health
	if not bar or not bar.GetStatusBarColor then return false end
	local r, g, b = bar:GetStatusBarColor()
	if not r then return false end
	return r > 0.9 and g < 0.2 and b < 0.2
end

local function ClassEntry(info)
	if not db or not db.classIcon then return nil end
	if db.iconEnemies == false and PlateIsEnemy(info) then return nil end
	local key = Norm(ReadName(info))
	local class = key and byName[key]
	if class and _G.CLASS_ICON_TCOORDS and _G.CLASS_ICON_TCOORDS[class] then return class end
end

local function FindBorder(info)
	local i
	for i = 1, #info.regions do
		local r = info.regions[i]
		if r and r.GetObjectType and r:GetObjectType() == "Texture" then
			local tex = r.GetTexture and r:GetTexture()
			if type(tex) == "string" and tex:find("Nameplate-Border", 1, true) then
				return r
			end
		end
	end
	local r = info.regions[2]
	if r and r.GetObjectType and r:GetObjectType() == "Texture" then return r end
end

local function AnchorOf(info)
	if info.borderSrc == nil then
		info.borderSrc = FindBorder(info) or false
	end
	if info.borderSrc then return info.borderSrc end
	return info.health
end

local function LevelText(info)
	local fs = info.levelFs
	if fs and fs.GetText then
		local t = fs:GetText()
		if type(t) == "string" and t ~= "" then info.levelText = t end
	end
	return info.levelText
end

-- Distance from the level text (center of the level box) down to the box bottom.
local function BoxDrop(level, border)
	if level and border and level.GetCenter and border.GetCenter and border.GetHeight then
		local _, ly = level:GetCenter()
		local _, by = border:GetCenter()
		local bh = border:GetHeight()
		if ly and by and bh and bh > 0 then
			local scale = border.GetEffectiveScale and border:GetEffectiveScale() or 1
			if not scale or scale == 0 then scale = 1 end
			local drop = (ly - (by - bh * scale / 2)) / scale
			if drop >= 2 and drop <= bh then return drop end
		end
	end
	return 8
end

local function MakeLevel(plate, levelFs)
	local fs = plate:CreateFontString(nil, "OVERLAY")
	local font, flags = "Fonts\\FRIZQT__.TTF", "OUTLINE"
	if levelFs and levelFs.GetFont then
		local f, _, fl = levelFs:GetFont()
		if f then font = f end
		if fl then flags = fl end
	end
	fs:SetFont(font, LEVEL_SIZE, flags)
	fs:SetTextColor(1, 1, 1)
	fs:SetJustifyH("CENTER")
	fs:Hide()
	return fs
end

local function RestoreLevel(info)
	if info.levelFs and info.levelFs.SetAlpha then info.levelFs:SetAlpha(1) end
	if info.levelNum then info.levelNum:Hide() end
end

-- Class icon covers the level box. Its bottom sits on the bottom of that box,
-- and the level number is drawn just underneath.
local function PlaceIcon(info, plate, size, class)
	local host = info.iconHost
	if not host then return 0 end
	local text = ""
	if class then text = LevelText(info) or "" end
	if info.drawReady and info.drawClass == class and info.drawSize == size and info.drawLevel == text then
		return 0
	end
	info.drawReady = true
	info.drawClass = class
	info.drawSize = size
	info.drawLevel = text
	if not class then
		if host.icon then host.icon:Hide() end
		host:Hide()
		RestoreLevel(info)
		return 0
	end
	AnchorOf(info)
	local level = info.levelFs
	local rel = level or info.borderSrc or info.health or plate
	local drop = BoxDrop(level, info.borderSrc)
	local coords = _G.CLASS_ICON_TCOORDS[class]
	if host.SetScale then host:SetScale(1) end
	host:SetWidth(size)
	host:SetHeight(size)
	host:ClearAllPoints()
	host:SetPoint("BOTTOM", rel, "CENTER", 0, -drop)
	host.icon:SetTexture(CLASS_TEX)
	host.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
	host.icon:Show()
	host:Show()
	local text = LevelText(info)
	if level and level.SetAlpha then level:SetAlpha(0) end
	local num = info.levelNum
	if not num and plate.CreateFontString then
		num = MakeLevel(plate, level)
		info.levelNum = num
	end
	if num then
		if text and text ~= "" then
			num:SetText(text)
			num:SetFont("Fonts\\FRIZQT__.TTF", LEVEL_SIZE, "OUTLINE")
			num:SetTextColor(1, 1, 1)
			num:ClearAllPoints()
			num:SetPoint("TOP", host, "BOTTOM", 0, -1)
			num:Show()
		else
			num:Hide()
		end
	end
	return 0
end

local SHORT_SPEC = { ["Feral Combat"] = "Feral" }

local function ShortSpec(name)
	return SHORT_SPEC[name] or name
end

local ForgetTalent

local function TreeFits(class, tree)
	if type(tree) ~= "string" or tree == "" then return true end
	if type(class) ~= "string" or not TREES[class] then return true end
	local list = TREES[class]
	local shown = ShortSpec(tree)
	local i
	for i = 1, #list do
		if list[i] == tree or list[i] == shown then return true end
	end
	return false
end

local function TalentText(name, spec)
	local class = byName[name]
	local tree = talentTree[name]
	if not TreeFits(class, tree) then return nil end
	if db and db.talentMode == "spec" then
		if type(tree) == "string" and tree ~= "" then return ShortSpec(tree) end
		return nil
	end
	return spec
end

local function PlaceTalents(info, plate)
	local fs = info.talentFs
	local key = db and db.talents and Norm(ReadName(info))
	local spec = key and talentByName[key]
	local class = key and byName[key]
	local tree = key and talentTree[key]
	if key and spec and class and type(tree) == "string" and tree ~= "" and not TreeFits(class, tree) then
		ForgetTalent(key)
		spec = nil
	end
	local label = spec and TalentText(key, spec)
	if not label then
		if info.drawTalent ~= false then
			if fs then
				fs:SetText("")
				fs:Hide()
			end
			info.drawTalent = false
		end
		return
	end
	if info.drawTalent == label and fs and fs.IsShown and fs:IsShown() then return end
	info.drawTalent = label
	if not fs and info.health and info.health.CreateFontString then
		fs = info.health:CreateFontString(nil, "OVERLAY")
		fs:SetJustifyH("LEFT")
		info.talentFs = fs
	elseif not fs and plate.CreateFontString then
		fs = plate:CreateFontString(nil, "OVERLAY")
		fs:SetJustifyH("LEFT")
		info.talentFs = fs
	end
	if not fs then return end
	fs:SetFont("Fonts\\FRIZQT__.TTF", TALENT_SIZE, "OUTLINE")
	fs:SetText(label)
	fs:SetTextColor(0.75, 0.75, 0.75)
	fs:ClearAllPoints()
	local parent = info.health or info.nameFs or plate
	fs:SetPoint("LEFT", parent, "LEFT", 3, 0)
	fs:Show()
end

local function Near(a, b)
	if a == b then return true end
	if type(a) ~= "number" or type(b) ~= "number" then return false end
	local d = a - b
	if d < 0 then d = -d end
	return d < 0.02
end

-- Snapshot of what the overlay last drew. The Blizzard bar already fills with
-- health, so this does not read the bar value. Reading it every frame keeps
-- the bar dirty and can stall the loading screen.
local function ReadSig(info, plate)
	local name = ReadName(info) or ""
	local level = LevelText(info) or ""
	local class = ClassEntry(info) or ""
	local size = IconSize()
	local r, g, b = 0, 0, 0
	local bar = info.health
	if bar and bar.GetStatusBarColor then
		r, g, b = bar:GetStatusBarColor()
		r, g, b = r or 0, g or 0, b or 0
	end
	local spec, tree = "", ""
	if db and db.talents then
		local key = Norm(name)
		spec = (key and talentByName[key]) or ""
		tree = (key and talentTree[key]) or ""
	end
	local mode = (db and db.talentMode) or ""
	local icons = (db and db.classIcon) and 1 or 0
	local enemies = (db and db.iconEnemies ~= false) and 1 or 0
	local talentsOn = (db and db.talents) and 1 or 0
	local scale = (plate.GetScale and plate:GetScale()) or 1
	return name, level, class, size, r, g, b, spec, tree, mode, icons, enemies, talentsOn, scale
end

local function WriteSig(info, name, level, class, size, r, g, b, spec, tree, mode, icons, enemies, talentsOn, scale)
	info.kName, info.kLevel, info.kClass, info.kSize = name, level, class, size
	info.kR, info.kG, info.kB = r, g, b
	info.kSpec, info.kTree, info.kMode = spec, tree, mode
	info.kIcons, info.kEnemies, info.kTalents, info.kScale = icons, enemies, talentsOn, scale
end

local function Stamp(info, plate)
	WriteSig(info, ReadSig(info, plate))
end

-- nil: unchanged. "draw": icon, level, class, color, or talent text changed.
local function OverlayChanged(info, plate)
	local name, level, class, size, r, g, b, spec, tree, mode, icons, enemies, talentsOn, scale = ReadSig(info, plate)
	if info.kName == name and info.kLevel == level and info.kClass == class and info.kSize == size
		and Near(info.kR, r) and Near(info.kG, g) and Near(info.kB, b)
		and info.kSpec == spec and info.kTree == tree and info.kMode == mode
		and info.kIcons == icons and info.kEnemies == enemies and info.kTalents == talentsOn
		and info.kScale == scale then
		return nil
	end
	return "draw"
end

local function UpdatePlate(plate, st)
	if not st or not st.bar then return end
	if not st.style then st.style = Capture(plate, st) end
	local info = st.style
	if not info.restored then
		ShowNative(info)
		info.restored = true
	end
	if not info.iconHost then
		info.iconHost = MakeIcon(plate)
		info.visual = info.iconHost
	end
	if plate.GetScale and plate.SetScale and plate:GetScale() ~= 1 then plate:SetScale(1) end
	local prev = st.iconShift or 0
	local shift = PlaceIcon(info, plate, IconSize(), ClassEntry(info))
	PlaceTalents(info, plate)
	if NP.NoteShift then NP.NoteShift(st, shift) else st.iconShift = shift end
	if (shift ~= 0 or prev ~= 0) and NP.ApplyIconShift then NP.ApplyIconShift(plate, st) end
	Stamp(info, plate)
end

local function PlateName(st)
	return ReadName(st and st.style)
end

local function Push(name)
	local key = Norm(name)
	if not plates or not key then return false end
	local hit = false
	local plate, st
	for plate, st in pairs(plates) do
		local info = st.style
		if info and plate:IsShown() and Norm(PlateName(st)) == key then
			UpdatePlate(plate, st)
			hit = true
		end
	end
	return hit
end

local function RebuildTokens()
	local nRaid = (GetNumRaidMembers and GetNumRaidMembers()) or 0
	local nParty = (GetNumPartyMembers and GetNumPartyMembers()) or 0
	local key = nRaid .. ":" .. nParty
	if key == tokenKey then return end
	tokenKey = key
	Clear(tokens)
	local base = { "player", "pet", "target", "targettarget", "focus", "focustarget", "mouseover" }
	local i
	for i = 1, #base do tokens[#tokens + 1] = base[i] end
	if nRaid > 0 then
		for i = 1, nRaid do
			tokens[#tokens + 1] = "raid" .. i
			tokens[#tokens + 1] = "raid" .. i .. "target"
		end
	else
		for i = 1, nParty do
			tokens[#tokens + 1] = "party" .. i
			tokens[#tokens + 1] = "party" .. i .. "target"
			tokens[#tokens + 1] = "partypet" .. i
		end
	end
	for i = 1, 5 do
		tokens[#tokens + 1] = "arena" .. i
		tokens[#tokens + 1] = "arena" .. i .. "target"
		tokens[#tokens + 1] = "arenapet" .. i
	end
end

local function Now()
	if GetTime then return GetTime() end
	return 0
end

local function Pack()
	local parts = {}
	local i
	for i = 1, #order do
		local name = order[i]
		local code = CLASS_CODE[byName[name]]
		if name and code then parts[#parts + 1] = name .. "," .. code end
	end
	return table.concat(parts, ";")
end

local function PackTalents()
	local parts = {}
	local i
	for i = 1, #talentOrder do
		local name = talentOrder[i]
		local spec = talentByName[name]
		if name and spec then
			local tree = talentTree[name]
			if tree and tree ~= "" then
				parts[#parts + 1] = name .. "," .. spec .. "," .. tree
			else
				parts[#parts + 1] = name .. "," .. spec
			end
		end
	end
	return table.concat(parts, ";")
end

local function SaveCache()
	if not dirty and not talentDirty then return end
	local global = ns.db and ns.db.global
	if not global then return end
	if dirty then
		global.nameplates = Pack()
		dirty = false
	end
	if talentDirty then
		global.nameplatesTalents = PackTalents()
		talentDirty = false
	end
end

local function LoadCache()
	if loaded then return end
	local global = ns.db and ns.db.global
	if not global then return end
	loaded = true
	local raw = global.nameplates
	if type(raw) == "string" and raw ~= "" then
		for name, code in raw:gmatch("([^;]+),([0-9])") do
			local class = CODE_CLASS[code]
			if class and not byName[name] and #order < CACHE_MAX then
				byName[name] = class
				order[#order + 1] = name
			end
		end
	end
	raw = global.nameplatesTalents
	if type(raw) == "string" and raw ~= "" then
		local chunk
		for chunk in raw:gmatch("[^;]+") do
			local name, spec, tree = chunk:match("^([^,]+),(%d+/%d+/%d+),([^,]*)$")
			if not name then name, spec = chunk:match("^([^,]+),(%d+/%d+/%d+)$") end
			if name and spec and not talentByName[name] and #talentOrder < CACHE_MAX then
				talentByName[name] = spec
				if tree and tree ~= "" then talentTree[name] = tree end
				talentOrder[#talentOrder + 1] = name
			end
		end
	end
end

local function Remember(name, class, trusted)
	name = Norm(name)
	if not name or not CLASS_CODE[class] then return false end
	local now = Now()
	local known = byName[name]
	-- A spell guess must not replace a class already learned for this player.
	if known and known ~= class and not trusted then return false end
	if known == class and touch[name] and (now - touch[name]) < 30 then return false end
	touch[name] = now
	local changed = known ~= class
	byName[name] = class
	local idx, i
	for i = #order, 1, -1 do
		if order[i] == name then idx = i break end
	end
	if idx and idx ~= #order then
		table.remove(order, idx)
		idx = nil
	end
	if not idx then order[#order + 1] = name end
	while #order > CACHE_MAX do
		local old = table.remove(order, 1)
		if old and old ~= name then
			byName[old] = nil
			touch[old] = nil
		end
	end
	dirty = true
	return changed
end

local function RememberTalent(name, spec, tree)
	name = Norm(name)
	if not name or type(spec) ~= "string" or not spec:find("^%d+/%d+/%d+$") then return false end
	if type(tree) ~= "string" or tree == "" then tree = nil end
	if talentByName[name] == spec and talentTree[name] == tree then return false end
	talentByName[name] = spec
	talentTree[name] = tree
	local idx, i
	for i = #talentOrder, 1, -1 do
		if talentOrder[i] == name then idx = i break end
	end
	if idx and idx ~= #talentOrder then
		table.remove(talentOrder, idx)
		idx = nil
	end
	if not idx then talentOrder[#talentOrder + 1] = name end
	while #talentOrder > CACHE_MAX do
		local old = table.remove(talentOrder, 1)
		if old and old ~= name then
			talentByName[old] = nil
			talentTree[old] = nil
			talentTouch[old] = nil
			talentSeen[old] = nil
		end
	end
	talentDirty = true
	return true
end

ForgetTalent = function(name)
	if not name or not talentByName[name] then return end
	talentByName[name] = nil
	talentTree[name] = nil
	talentTouch[name] = nil
	talentSeen[name] = nil
	local i
	for i = #talentOrder, 1, -1 do
		if talentOrder[i] == name then table.remove(talentOrder, i) end
	end
	talentDirty = true
end

-- One inspect at a time. A same-frame answer is the previous player; the real one follows.
local INSPECT_GAP = 0.75
local INSPECT_WAIT = 2
local INSPECT_ECHO = 0.1
local TALENT_FRESH = 2
-- Long enough for one inspect slot per person in a raid before the mark expires.
local SEEN_FOR = 120

local function InspectShown()
	local frame = _G.InspectFrame
	return frame and frame.IsShown and frame:IsShown()
end

local function FinishPending()
	pendingGUID, pendingToken, pendingName = nil, nil, nil
end

local function ReleaseInspect()
	FinishPending()
	if InspectShown() then return end
	if ClearInspectPlayer then ClearInspectPlayer() end
end

local function ReadSpec(inspecting)
	if not GetTalentTabInfo then return end
	local group = GetActiveTalentGroup and GetActiveTalentGroup(inspecting and true or false) or nil
	local n1, _, a = GetTalentTabInfo(1, inspecting and true or false, false, group)
	local n2, _, b = GetTalentTabInfo(2, inspecting and true or false, false, group)
	local n3, _, c = GetTalentTabInfo(3, inspecting and true or false, false, group)
	if a == nil or b == nil or c == nil then return end
	a, b, c = tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
	local total = a + b + c
	local spec = a .. "/" .. b .. "/" .. c
	if total == 0 then return spec, nil, 0 end
	local best, pts = 1, a
	if b > pts then best, pts = 2, b end
	if c > pts then best, pts = 3, c end
	local names = { n1, n2, n3 }
	return spec, names[best], total
end

local function IsEnemy(unit)
	if UnitIsEnemy and UnitIsEnemy("player", unit) then return true end
	if UnitCanAttack and UnitCanAttack("player", unit) then return true end
	return false
end

local function CanRead(unit)
	if not unit or not UnitExists or not UnitExists(unit) then return false end
	if UnitIsUnit and UnitIsUnit(unit, "player") then return false end
	if not UnitIsPlayer or not UnitIsPlayer(unit) then return false end
	if IsEnemy(unit) then return false end
	if CanInspect and not CanInspect(unit) then return false end
	if CheckInteractDistance and not CheckInteractDistance(unit, 1) then return false end
	return true
end

local function ReadSelf(force)
	if not running or not db or not db.styleEnabled or not db.talents then return end
	if not UnitName then return end
	local name = Norm(UnitName("player"))
	if not name then return end
	if not force and talentTouch[name] and (Now() - talentTouch[name]) < TALENT_FRESH then return end
	local spec, tree, total = ReadSpec(false)
	if not spec or total == 0 then
		talentTouch[name] = Now()
		return
	end
	RememberTalent(name, spec, tree)
	talentTouch[name] = Now()
	Push(name)
end

local function NoteUnit(unit)
	if not running or not db or not db.styleEnabled or not db.talents then return end
	if UnitIsUnit and UnitIsUnit(unit, "player") then
		ReadSelf(false)
		return
	end
	local name = UnitName and Norm(UnitName(unit))
	local now = Now()
	if name and talentTouch[name] and (now - talentTouch[name]) < TALENT_FRESH and talentSeen[name] and (now - talentSeen[name]) < 1 then
		return
	end
	if not CanRead(unit) then return end
	name = Norm(UnitName(unit))
	if not name then return end
	talentSeen[name] = now
	local guid = UnitGUID and UnitGUID(unit)
	if guid then guidToken[guid] = unit end
end

local function Consider(unit, pri, needSeen, bestUnit, bestName, bestAge, bestPri)
	if not CanRead(unit) then return bestUnit, bestName, bestAge, bestPri end
	local name = Norm(UnitName(unit))
	if not name then return bestUnit, bestName, bestAge, bestPri end
	if needSeen then
		local seen = talentSeen[name]
		if not seen or (Now() - seen) > SEEN_FOR then return bestUnit, bestName, bestAge, bestPri end
	end
	local age = talentTouch[name] and (Now() - talentTouch[name]) or 100000
	if age < TALENT_FRESH then return bestUnit, bestName, bestAge, bestPri end
	if not bestAge or age > bestAge or (age == bestAge and pri > bestPri) then
		return unit, name, age, pri
	end
	return bestUnit, bestName, bestAge, bestPri
end

local function BeginInspect(unit, name)
	local guid = UnitGUID and UnitGUID(unit)
	if UnitGUID and not guid then return end
	local snap = ReadSpec(true)
	ReleaseInspect()
	pendingGUID = guid
	pendingToken = unit
	pendingName = name
	pendingSnap = snap or ""
	pendingAt = Now()
	lastNotify = pendingAt
	lastSentName = name
	NotifyInspect(unit)
end

local function IndexAll()
	RebuildTokens()
	Clear(guidToken)
	local i
	for i = 1, #tokens do
		local u = tokens[i]
		if UnitExists and UnitExists(u) and UnitGUID then
			local g = UnitGUID(u)
			if g then guidToken[g] = u end
		end
	end
end

local function HasValues(unit)
	if not UnitExists or not UnitExists(unit) or not UnitIsPlayer or not UnitIsPlayer(unit) then return true end
	local name = Norm(UnitName(unit))
	if not name then return true end
	return talentByName[name] ~= nil
end

local function TargetBlocks()
	if not UnitExists or not UnitExists("target") then return false end
	if not UnitIsPlayer or not UnitIsPlayer("target") then return false end
	if UnitIsUnit and UnitIsUnit("target", "player") then return false end
	local name = Norm(UnitName("target"))
	return not name or talentByName[name] == nil
end

local function SameRequest(unit, name, now)
	return pendingToken == unit and pendingName == name and (now - pendingAt) < INSPECT_WAIT
end

local function SentRecently(name, now)
	return lastSentName == name and (now - lastNotify) < INSPECT_GAP
end

local function PumpTalents()
	if not running or not db or not db.styleEnabled or not db.talents then return end
	-- NotifyInspect during the loading screen locks the client.
	if not worldIn then return end
	if InspectShown() then
		inspectBlocked = true
		return
	end
	inspectBlocked = false
	if not NotifyInspect then return end
	local now = Now()
	local wantTarget = CanRead("target") and (forceTarget or not HasValues("target"))
	if not CanRead("target") and (not UnitExists or not UnitExists("target") or not UnitIsPlayer or not UnitIsPlayer("target")) then
		forceTarget = false
	end
	if wantTarget then
		local name = Norm(UnitName("target"))
		if name and SameRequest("target", name, now) then
			forceTarget = false
			return
		end
		if name and not (HasValues("target") and SentRecently(name, now)) then
			if pendingToken then FinishPending() end
			forceTarget = false
			BeginInspect("target", name)
			return
		end
		forceTarget = false
	end
	if pendingToken then
		if (now - pendingAt) < INSPECT_WAIT then return end
		ReleaseInspect()
	end
	if TargetBlocks() then
		forceMouse = false
		return
	end
	if CanRead("mouseover") and (forceMouse or not HasValues("mouseover")) then
		local name = Norm(UnitName("mouseover"))
		if name and SameRequest("mouseover", name, now) then
			forceMouse = false
			return
		end
		if name and not (HasValues("mouseover") and SentRecently(name, now)) then
			if pendingToken then FinishPending() end
			forceMouse = false
			BeginInspect("mouseover", name)
			return
		end
	end
	forceMouse = false
	if (now - lastNotify) < INSPECT_GAP then return end
	local unit, name, age, pri
	local i
	for i = 1, #tokens do
		local u = tokens[i]
		if u ~= "mouseover" and u ~= "target" and u ~= "player" and u ~= "pet" then
			unit, name, age, pri = Consider(u, 0, true, unit, name, age, pri)
		end
	end
	if unit then BeginInspect(unit, name) end
end

local function DropIfMoved()
	if not pendingToken or not pendingGUID or not pendingName then return end
	local guid = UnitGUID and UnitGUID(pendingToken)
	local name = UnitName and Norm(UnitName(pendingToken))
	if guid ~= pendingGUID or name ~= pendingName then FinishPending() end
end

local function AcceptTalent(name, spec, tree)
	RememberTalent(name, spec, tree)
	talentTouch[name] = Now()
	lastTalentName = name
	FinishPending()
	Push(name)
end

local function ReadTalents()
	local unit = pendingToken
	if not unit or not pendingName or not pendingGUID then return end
	if InspectShown() then
		FinishPending()
		return
	end
	local guid = UnitGUID and UnitGUID(unit)
	local name = UnitName and Norm(UnitName(unit))
	if guid ~= pendingGUID or name ~= pendingName or IsEnemy(unit) then
		FinishPending()
		return
	end
	if not UnitExists or not UnitExists(unit) or not UnitIsPlayer or not UnitIsPlayer(unit) then return end
	local spec, tree, total = ReadSpec(true)
	if not spec then return end
	if total == 0 then
		if (Now() - pendingAt) >= INSPECT_WAIT then FinishPending() end
		return
	end
	local snap = pendingSnap or ""
	local knownSnap = snap ~= "" and snap ~= "0/0/0"
	local elapsed = Now() - pendingAt
	-- The same-frame reply is still the previous player. A later reply is this one.
	if elapsed < INSPECT_ECHO and (not knownSnap or (spec == snap and name ~= lastTalentName)) then
		return
	end
	AcceptTalent(name, spec, tree)
end

local function Learn(name, class, guid, also, trusted)
	local changed = Remember(name, class, trusted)
	if also then changed = Remember(also, class, trusted) or changed end
	if changed or also then
		Push(name)
		if also then Push(also) end
	end
	return changed
end

local function ScanUnits()
	if not UnitExists or not UnitIsPlayer or not UnitName or not UnitClass then return end
	RebuildTokens()
	local i
	for i = 1, #tokens do
		local u = tokens[i]
		if UnitExists(u) and UnitIsPlayer(u) then
			local name = UnitName(u)
			local _, class = UnitClass(u)
			local guid = UnitGUID and UnitGUID(u) or nil
			-- A unit's class is stored under that unit's name only.
			Learn(name, class, guid, nil, true)
			Push(name)
		end
	end
end

local function EachPlate(fn)
	if not plates then return end
	local plate, st
	for plate, st in pairs(plates) do fn(plate, st) end
end

function S.Bind(settings)
	db = settings
	LoadCache()
end

function S.Flush()
	SaveCache()
end

function S.Watch(map)
	plates = map
end

local function ForgetDraw(info)
	if not info then return end
	info.drawReady = nil
	info.drawTalent = nil
	info.kName = nil
end

function S.Stop()
	running = false
	inspectBlocked = false
	if SetCleu then SetCleu(false) end
	ReleaseInspect()
	SaveCache()
	EachPlate(function(plate, st)
		local info = st.style
		if info then ShowNative(info) end
		if info and info.iconHost then info.iconHost:Hide() end
		if info and info.talentFs then info.talentFs:Hide() end
		if info then RestoreLevel(info) end
		if info then ForgetDraw(info) end
		if plate.SetScale then plate:SetScale(1) end
		if NP.NoteShift then NP.NoteShift(st, 0) else st.iconShift = 0 end
		if NP.ApplyIconShift then NP.ApplyIconShift(plate, st) end
	end)
end

function S.Refresh()
	if not db or not db.styleEnabled then
		S.Stop()
		return
	end
	running = true
	-- Combat log registration waits for a real frame. Doing it here runs
	-- while the loading screen is still up.
	if worldIn and SetCleu then SetCleu(true) end
	EachPlate(function(plate, st)
		if st.style then ForgetDraw(st.style) end
		if plate:IsShown() then UpdatePlate(plate, st) end
	end)
	if db and db.talents then
		IndexAll()
		PumpTalents()
	end
end

function S.Tick(elapsed, map)
	plates = map or plates
	if (elapsed or 0) > 0 then worldIn = true end
	if dirty or talentDirty then
		saveElapsed = saveElapsed + (elapsed or 0)
		if saveElapsed >= 5 then
			saveElapsed = 0
			SaveCache()
		end
	end
	if not db or not db.styleEnabled then
		if SetCleu then SetCleu(false) end
		return
	end
	running = true
	if worldIn and SetCleu then SetCleu(true) end
	EachPlate(function(plate, st)
		if plate:IsShown() then
			if not st.style then
				UpdatePlate(plate, st)
			elseif st.style then
				-- Health fill is the Blizzard bar, so a health change does not
				-- rebuild the icon. Color, name, level, class, and talents do.
				if OverlayChanged(st.style, plate) then UpdatePlate(plate, st) end
			end
			if st.style then st.style.parked = nil end
		elseif st.style and not st.style.parked then
			if plate.SetScale then plate:SetScale(1) end
			if st.style.iconHost then st.style.iconHost:Hide() end
			if st.style.talentFs then st.style.talentFs:Hide() end
			RestoreLevel(st.style)
			st.style.levelText = nil
			st.style.savedName = nil
			ForgetDraw(st.style)
			if NP.NoteShift then NP.NoteShift(st, 0) else st.iconShift = 0 end
			if NP.ApplyIconShift then NP.ApplyIconShift(plate, st) end
			st.style.parked = true
		end
	end)
	local prevTokens = tokenKey
	RebuildTokens()
	if db.talents and tokenKey ~= prevTokens then IndexAll() end
	if inspectBlocked and not InspectShown() and db.talents then
		inspectBlocked = false
		PumpTalents()
	end
	scanElapsed = scanElapsed + (elapsed or 0)
	local timed = scanElapsed >= SCAN_EVERY
	if timed then scanElapsed = 0 end
	-- elapsed == 0 is an explicit refresh from tests. The live scanner never
	-- forwards a zero elapsed: the loading screen pumps those until login ends.
	local immediate = worldIn and (elapsed or 0) == 0
	if (timed or immediate) and db.classIcon then ScanUnits() end
	if timed and db.talents then
		IndexAll()
		PumpTalents()
	end
end

-- Spell ids that identify a class when a nearby player casts. Token scan cannot see them.
local CLASS_BY_SPELL = {
	[47450] = "WARRIOR", [47471] = "WARRIOR", [47520] = "WARRIOR", [47436] = "WARRIOR",
	[2457] = "WARRIOR", [71] = "WARRIOR", [2458] = "WARRIOR", [6552] = "WARRIOR",
	[47486] = "WARRIOR", [1680] = "WARRIOR", [7384] = "WARRIOR",
	[48782] = "PALADIN", [48785] = "PALADIN", [48819] = "PALADIN", [20271] = "PALADIN",
	[35395] = "PALADIN", [53595] = "PALADIN", [48827] = "PALADIN", [10308] = "PALADIN",
	[75] = "HUNTER", [49052] = "HUNTER", [49045] = "HUNTER", [49001] = "HUNTER",
	[53209] = "HUNTER", [60053] = "HUNTER", [34026] = "HUNTER", [19503] = "HUNTER",
	[48638] = "ROGUE", [48657] = "ROGUE", [1784] = "ROGUE", [1766] = "ROGUE",
	[51723] = "ROGUE", [48668] = "ROGUE", [57934] = "ROGUE",
	[48071] = "PRIEST", [48123] = "PRIEST", [48127] = "PRIEST", [15473] = "PRIEST",
	[48125] = "PRIEST", [48158] = "PRIEST", [48063] = "PRIEST",
	[49895] = "DEATHKNIGHT", [49909] = "DEATHKNIGHT", [49930] = "DEATHKNIGHT",
	[51425] = "DEATHKNIGHT", [49576] = "DEATHKNIGHT", [48266] = "DEATHKNIGHT",
	[48263] = "DEATHKNIGHT", [48265] = "DEATHKNIGHT", [55271] = "DEATHKNIGHT",
	[49238] = "SHAMAN", [49231] = "SHAMAN", [49236] = "SHAMAN", [51514] = "SHAMAN",
	[51505] = "SHAMAN", [60043] = "SHAMAN", [49273] = "SHAMAN", [57994] = "SHAMAN",
	[42842] = "MAGE", [42833] = "MAGE", [42897] = "MAGE", [42914] = "MAGE",
	[42859] = "MAGE", [47610] = "MAGE", [42873] = "MAGE", [1953] = "MAGE",
	[47809] = "WARLOCK", [47811] = "WARLOCK", [47813] = "WARLOCK", [47838] = "WARLOCK",
	[57946] = "WARLOCK", [47897] = "WARLOCK", [59172] = "WARLOCK",
	[48461] = "DRUID", [48463] = "DRUID", [48441] = "DRUID", [48443] = "DRUID",
	[768] = "DRUID", [5487] = "DRUID", [9634] = "DRUID", [24858] = "DRUID",
	[33891] = "DRUID", [48566] = "DRUID", [48465] = "DRUID",
}

local PLAYER_MASK = 0x00000400

-- English spell names. One entry covers every rank. Ids stay in CLASS_BY_SPELL.
local CLASS_BY_SPELLNAME = {
	["Mortal Strike"] = "WARRIOR", ["Bloodthirst"] = "WARRIOR", ["Shield Slam"] = "WARRIOR",
	["Devastate"] = "WARRIOR", ["Heroic Strike"] = "WARRIOR", ["Rend"] = "WARRIOR",
	["Thunder Clap"] = "WARRIOR", ["Charge"] = "WARRIOR", ["Intercept"] = "WARRIOR",
	["Overpower"] = "WARRIOR", ["Execute"] = "WARRIOR", ["Slam"] = "WARRIOR",
	["Whirlwind"] = "WARRIOR", ["Pummel"] = "WARRIOR", ["Battle Shout"] = "WARRIOR",
	["Commanding Shout"] = "WARRIOR", ["Sunder Armor"] = "WARRIOR", ["Revenge"] = "WARRIOR",
	["Hamstring"] = "WARRIOR", ["Recklessness"] = "WARRIOR", ["Bladestorm"] = "WARRIOR",
	["Shockwave"] = "WARRIOR", ["Spell Reflection"] = "WARRIOR", ["Shield Wall"] = "WARRIOR",
	["Cleave"] = "WARRIOR", ["Victory Rush"] = "WARRIOR", ["Bloodrage"] = "WARRIOR",
	["Holy Light"] = "PALADIN", ["Flash of Light"] = "PALADIN", ["Exorcism"] = "PALADIN",
	["Crusader Strike"] = "PALADIN", ["Divine Storm"] = "PALADIN", ["Hammer of Wrath"] = "PALADIN",
	["Consecration"] = "PALADIN", ["Hammer of Justice"] = "PALADIN", ["Avenger's Shield"] = "PALADIN",
	["Shield of Righteousness"] = "PALADIN", ["Holy Shock"] = "PALADIN", ["Beacon of Light"] = "PALADIN",
	["Judgement of Light"] = "PALADIN", ["Judgement of Wisdom"] = "PALADIN", ["Judgement of Justice"] = "PALADIN",
	["Blessing of Might"] = "PALADIN", ["Blessing of Kings"] = "PALADIN", ["Blessing of Wisdom"] = "PALADIN",
	["Greater Blessing of Might"] = "PALADIN", ["Greater Blessing of Kings"] = "PALADIN",
	["Greater Blessing of Wisdom"] = "PALADIN", ["Greater Blessing of Sanctuary"] = "PALADIN",
	["Avenging Wrath"] = "PALADIN", ["Hammer of the Righteous"] = "PALADIN", ["Divine Shield"] = "PALADIN",
	["Auto Shot"] = "HUNTER", ["Steady Shot"] = "HUNTER", ["Aimed Shot"] = "HUNTER",
	["Multi-Shot"] = "HUNTER", ["Arcane Shot"] = "HUNTER", ["Serpent Sting"] = "HUNTER",
	["Explosive Shot"] = "HUNTER", ["Chimera Shot"] = "HUNTER", ["Kill Shot"] = "HUNTER",
	["Kill Command"] = "HUNTER", ["Hunter's Mark"] = "HUNTER", ["Silencing Shot"] = "HUNTER",
	["Scatter Shot"] = "HUNTER", ["Concussive Shot"] = "HUNTER", ["Misdirection"] = "HUNTER",
	["Aspect of the Dragonhawk"] = "HUNTER", ["Aspect of the Viper"] = "HUNTER", ["Freezing Trap"] = "HUNTER",
	["Explosive Trap"] = "HUNTER", ["Frost Trap"] = "HUNTER", ["Volley"] = "HUNTER",
	["Sinister Strike"] = "ROGUE", ["Backstab"] = "ROGUE", ["Eviscerate"] = "ROGUE",
	["Mutilate"] = "ROGUE", ["Envenom"] = "ROGUE", ["Rupture"] = "ROGUE",
	["Slice and Dice"] = "ROGUE", ["Garrote"] = "ROGUE", ["Ambush"] = "ROGUE",
	["Cheap Shot"] = "ROGUE", ["Kidney Shot"] = "ROGUE", ["Kick"] = "ROGUE",
	["Fan of Knives"] = "ROGUE", ["Killing Spree"] = "ROGUE", ["Tricks of the Trade"] = "ROGUE",
	["Hemorrhage"] = "ROGUE", ["Shadowstep"] = "ROGUE", ["Sap"] = "ROGUE",
	["Smite"] = "PRIEST", ["Shadow Word: Pain"] = "PRIEST", ["Mind Blast"] = "PRIEST",
	["Mind Flay"] = "PRIEST", ["Vampiric Touch"] = "PRIEST", ["Devouring Plague"] = "PRIEST",
	["Flash Heal"] = "PRIEST", ["Greater Heal"] = "PRIEST", ["Renew"] = "PRIEST",
	["Power Word: Shield"] = "PRIEST", ["Power Word: Fortitude"] = "PRIEST", ["Prayer of Fortitude"] = "PRIEST",
	["Prayer of Mending"] = "PRIEST", ["Shadow Word: Death"] = "PRIEST", ["Penance"] = "PRIEST",
	["Holy Fire"] = "PRIEST", ["Shadowform"] = "PRIEST", ["Circle of Healing"] = "PRIEST",
	["Divine Hymn"] = "PRIEST", ["Hymn of Hope"] = "PRIEST", ["Dispersion"] = "PRIEST",
	["Icy Touch"] = "DEATHKNIGHT", ["Plague Strike"] = "DEATHKNIGHT", ["Obliterate"] = "DEATHKNIGHT",
	["Death Strike"] = "DEATHKNIGHT", ["Scourge Strike"] = "DEATHKNIGHT", ["Frost Strike"] = "DEATHKNIGHT",
	["Howling Blast"] = "DEATHKNIGHT", ["Death and Decay"] = "DEATHKNIGHT", ["Blood Boil"] = "DEATHKNIGHT",
	["Death Grip"] = "DEATHKNIGHT", ["Mind Freeze"] = "DEATHKNIGHT", ["Horn of Winter"] = "DEATHKNIGHT",
	["Chains of Ice"] = "DEATHKNIGHT", ["Rune Strike"] = "DEATHKNIGHT", ["Anti-Magic Shell"] = "DEATHKNIGHT",
	["Icebound Fortitude"] = "DEATHKNIGHT", ["Vampiric Blood"] = "DEATHKNIGHT", ["Heart Strike"] = "DEATHKNIGHT",
	["Lightning Bolt"] = "SHAMAN", ["Chain Lightning"] = "SHAMAN", ["Lava Burst"] = "SHAMAN",
	["Earth Shock"] = "SHAMAN", ["Flame Shock"] = "SHAMAN", ["Frost Shock"] = "SHAMAN",
	["Wind Shear"] = "SHAMAN", ["Stormstrike"] = "SHAMAN", ["Lava Lash"] = "SHAMAN",
	["Healing Wave"] = "SHAMAN", ["Lesser Healing Wave"] = "SHAMAN", ["Chain Heal"] = "SHAMAN",
	["Riptide"] = "SHAMAN", ["Earth Shield"] = "SHAMAN", ["Thunderstorm"] = "SHAMAN",
	["Hex"] = "SHAMAN", ["Heroism"] = "SHAMAN", ["Bloodlust"] = "SHAMAN",
	["Frostbolt"] = "MAGE", ["Fireball"] = "MAGE", ["Arcane Blast"] = "MAGE",
	["Arcane Missiles"] = "MAGE", ["Arcane Barrage"] = "MAGE", ["Frostfire Bolt"] = "MAGE",
	["Ice Lance"] = "MAGE", ["Scorch"] = "MAGE", ["Fire Blast"] = "MAGE",
	["Pyroblast"] = "MAGE", ["Polymorph"] = "MAGE", ["Counterspell"] = "MAGE",
	["Arcane Intellect"] = "MAGE", ["Arcane Brilliance"] = "MAGE", ["Ice Block"] = "MAGE",
	["Deep Freeze"] = "MAGE", ["Living Bomb"] = "MAGE", ["Blink"] = "MAGE",
	["Shadow Bolt"] = "WARLOCK", ["Incinerate"] = "WARLOCK", ["Immolate"] = "WARLOCK",
	["Corruption"] = "WARLOCK", ["Curse of Agony"] = "WARLOCK", ["Unstable Affliction"] = "WARLOCK",
	["Haunt"] = "WARLOCK", ["Chaos Bolt"] = "WARLOCK", ["Conflagrate"] = "WARLOCK",
	["Life Tap"] = "WARLOCK", ["Fear"] = "WARLOCK", ["Seed of Corruption"] = "WARLOCK",
	["Shadowburn"] = "WARLOCK", ["Rain of Fire"] = "WARLOCK", ["Metamorphosis"] = "WARLOCK",
	["Wrath"] = "DRUID", ["Starfire"] = "DRUID", ["Moonfire"] = "DRUID",
	["Insect Swarm"] = "DRUID", ["Starfall"] = "DRUID", ["Rejuvenation"] = "DRUID",
	["Regrowth"] = "DRUID", ["Lifebloom"] = "DRUID", ["Wild Growth"] = "DRUID",
	["Healing Touch"] = "DRUID", ["Mark of the Wild"] = "DRUID", ["Gift of the Wild"] = "DRUID",
	["Mangle"] = "DRUID", ["Mangle (Cat)"] = "DRUID", ["Mangle (Bear)"] = "DRUID",
	["Shred"] = "DRUID", ["Rake"] = "DRUID", ["Rip"] = "DRUID",
	["Ferocious Bite"] = "DRUID", ["Lacerate"] = "DRUID", ["Cyclone"] = "DRUID",
	["Cat Form"] = "DRUID", ["Dire Bear Form"] = "DRUID", ["Moonkin Form"] = "DRUID",
	["Tree of Life"] = "DRUID", ["Innervate"] = "DRUID", ["Barkskin"] = "DRUID",
}

local function OnCombat(timestamp, sub, srcGUID, srcName, srcFlags, _, _, _, spellId, spellName)
	if not running or not db or not db.styleEnabled then return end
	if db.talents and type(srcGUID) == "string" then
		local token = guidToken[srcGUID]
		if token and (not UnitGUID or UnitGUID(token) == srcGUID) then NoteUnit(token) end
	end
	if not db.classIcon then return end
	if type(sub) ~= "string" or type(srcName) ~= "string" then return end
	if not sub:find("SPELL_", 1, true) and not sub:find("RANGE_", 1, true) then return end
	local band = bit and bit.band
	if band and band(srcFlags or 0, PLAYER_MASK) == 0 then return end
	spellId = tonumber(spellId)
	if type(spellName) ~= "string" or spellName == "" then
		if spellId and GetSpellInfo then spellName = GetSpellInfo(spellId) end
	end
	local name = Norm(srcName)
	local known = name and byName[name]
	local class = (spellId and CLASS_BY_SPELL[spellId]) or (type(spellName) == "string" and CLASS_BY_SPELLNAME[spellName])
	if known and class and known ~= class then return end
	if not class or known then return end
	Learn(srcName, class, srcGUID, nil, false)
	Push(srcName)
end

local ev = CreateFrame("Frame")
SetCleu = function(on)
	if not ev or not ev.RegisterEvent then return end
	on = on and true or false
	if on == cleuOn then return end
	cleuOn = on
	if on then
		ev:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
	elseif ev.UnregisterEvent then
		ev:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
	end
end
if ev.RegisterEvent then
	ev:RegisterEvent("PLAYER_TARGET_CHANGED")
	ev:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
	ev:RegisterEvent("PLAYER_FOCUS_CHANGED")
	ev:RegisterEvent("UNIT_TARGET")
	ev:RegisterEvent("PARTY_MEMBERS_CHANGED")
	ev:RegisterEvent("RAID_ROSTER_UPDATE")
	ev:RegisterEvent("ARENA_OPPONENT_UPDATE")
	ev:RegisterEvent("INSPECT_TALENT_READY")
	ev:RegisterEvent("PLAYER_TALENT_UPDATE")
	ev:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
	ev:RegisterEvent("CHARACTER_POINTS_CHANGED")
	ev:RegisterEvent("PLAYER_LOGOUT")
	local handling = false
	local function OnStyleEvent(event, ...)
		if event == "PLAYER_LOGOUT" then
			SaveCache()
			return
		end
		-- Roster and target events fire in a burst while the loading screen
		-- is up. Inspect and unit walks wait until a real frame has been seen.
		if not worldIn or not running or not db or not db.styleEnabled then return end
		if event == "INSPECT_TALENT_READY" then
			DropIfMoved()
			ReadTalents()
			return
		end
		if event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "CHARACTER_POINTS_CHANGED" then
			ReadSelf(true)
			return
		end
		DropIfMoved()
		if event == "PLAYER_TARGET_CHANGED" then
			forceTarget = true
			NoteUnit("target")
		end
		if event == "UPDATE_MOUSEOVER_UNIT" then
			forceMouse = true
			NoteUnit("mouseover")
		end
		if event == "COMBAT_LOG_EVENT_UNFILTERED" then
			OnCombat(...)
		elseif db.classIcon then
			ScanUnits()
		end
		if db.talents then PumpTalents() end
	end
	ev:SetScript("OnEvent", function(_, event, ...)
		if handling then return end
		handling = true
		local ok, err = pcall(OnStyleEvent, event, ...)
		handling = false
		if not ok then error(err, 0) end
	end)
end
