-- MLO - UI & Talents Swap action-bar save/restore (ActionBarSaver logic)
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local Store = ns.UITswap
if not Store then return end

local Bars = {}
ns.UITalentsSwap = ns.UITalentsSwap or {}
ns.UITalentsSwap.Bars = Bars

local type, tonumber, tostring, pairs, ipairs = type, tonumber, tostring, pairs, ipairs
local strformat, strgsub, strfind, strlower, strsub = string.format, string.gsub, string.find, string.lower, string.sub

local MAX_MACROS = 54
local MAX_CHAR_MACROS = 18
local MAX_GLOBAL_MACROS = 36
local MAX_ACTION_BUTTONS = 144
local POSSESSION_START = 121
local POSSESSION_END = 132

local restoreErrors = {}
local spellCache, macroCache, macroNameCache, iconCache = {}, {}, {}, {}
local lastErrors = {}

local function Trim(text)
	if ns.Util and ns.Util.Trim then return ns.Util.Trim(text) end
	return (tostring(text or ""):match("^%s*(.-)%s*$"))
end

local function Split(str, sep)
	local out = {}
	if type(str) ~= "string" then return out end
	sep = sep or "|"
	local start = 1
	while true do
		local i = strfind(str, sep, start, true)
		if not i then
			out[#out + 1] = strsub(str, start)
			break
		end
		out[#out + 1] = strsub(str, start, i - 1)
		start = i + #sep
	end
	return out
end

local function Wipe(t)
	for k in pairs(t) do t[k] = nil end
	return t
end

function Bars.CompressText(text)
	text = tostring(text or "")
	text = strgsub(text, "\n", "/n")
	text = strgsub(text, "/n$", "")
	text = strgsub(text, "||", "/124")
	return Trim(text)
end

function Bars.UncompressText(text)
	text = tostring(text or "")
	text = strgsub(text, "/n", "\n")
	text = strgsub(text, "/124", "|")
	return Trim(text)
end

function Bars.LastErrors()
	return lastErrors
end

local function AddError(msg)
	restoreErrors[#restoreErrors + 1] = msg
end

local function IsPossession(actionID)
	return actionID >= POSSESSION_START and actionID <= POSSESSION_END
end

function Bars.SaveProfile(name)
	local cleaned, err = Store.ValidateName(name)
	if not cleaned then return false, err end
	local set = {}
	for actionID = 1, MAX_ACTION_BUTTONS do
		if not IsPossession(actionID) then
			local kind, id, subType, extraID = GetActionInfo(actionID)
			if kind and id then
				if kind == "companion" then
					local companionName = ""
					if GetCompanionInfo then
						companionName = GetCompanionInfo(subType, id) or ""
					end
					set[actionID] = strformat("%s|%s|%s|%s|%s|%s", kind, id, "", companionName, subType or "", extraID or "")
				elseif kind == "equipmentset" then
					set[actionID] = strformat("%s|%s|%s", kind, id, "")
				elseif kind == "item" then
					set[actionID] = strformat("%s|%d|%s|%s", kind, id, "", (GetItemInfo and GetItemInfo(id)) or "")
				elseif kind == "spell" and id > 0 then
					local spell, rank = GetSpellName(id, BOOKTYPE_SPELL)
					if not spell and GetSpellInfo then
						spell, rank = GetSpellInfo(extraID or id)
					end
					if spell then
						set[actionID] = strformat("%s|%d|%s|%s|%s|%s", kind, id, "", spell, rank or "", extraID or "")
					end
				elseif kind == "macro" then
					local macroName, icon, macro = GetMacroInfo(id)
					if macroName and icon and macro then
						set[actionID] = strformat("%s|%d|%s|%s|%s|%s", kind, actionID, "", Bars.CompressText(macroName), icon, Bars.CompressText(macro))
					end
				end
			end
		end
	end
	local ok, saved = Store.Put(cleaned, set)
	if not ok then return false, saved end
	return true, cleaned
end

local function FindMacro(id, name, data)
	if macroCache[id] == data then
		return id
	end
	for mid, currentMacro in pairs(macroCache) do
		if currentMacro == data then
			return mid
		end
	end
	if name and macroNameCache[name] then
		return macroNameCache[name]
	end
	return nil
end

local function CacheMacros()
	Wipe(macroCache)
	Wipe(macroNameCache)
	local blacklist = {}
	for i = 1, MAX_MACROS do
		local name, _, macro = GetMacroInfo(i)
		if name then
			if macroNameCache[name] then
				blacklist[name] = true
				macroNameCache[name] = i
			elseif not blacklist[name] then
				macroNameCache[name] = i
			end
		end
		macroCache[i] = macro and Bars.CompressText(macro) or nil
	end
	for name in pairs(blacklist) do
		macroNameCache[name] = nil
	end
end

local function CacheSpells()
	Wipe(spellCache)
	local tabs = GetNumSpellTabs and GetNumSpellTabs() or 0
	for book = 1, tabs do
		local _, _, offset, numSpells = GetSpellTabInfo(book)
		offset = tonumber(offset) or 0
		numSpells = tonumber(numSpells) or 0
		for i = 1, numSpells do
			local index = offset + i
			local spell, rank = GetSpellName(index, BOOKTYPE_SPELL)
			if spell then
				spellCache[spell] = index
				spellCache[strlower(spell)] = index
				if rank and rank ~= "" then
					spellCache[spell .. rank] = index
				end
			end
		end
	end
end

local function RestoreMacros(set)
	local perCharacter = true
	for _, data in pairs(set) do
		if type(data) == "string" then
			local kind, _, _, macroName, macroIcon, macroData = unpack(Split(data, "|"))
			if kind == "macro" then
				local macroID = FindMacro(nil, macroName, macroData)
				if not macroID then
					local globalNum, charNum = GetNumMacros()
					globalNum = tonumber(globalNum) or 0
					charNum = tonumber(charNum) or 0
					if globalNum >= MAX_GLOBAL_MACROS and charNum >= MAX_CHAR_MACROS then
						AddError("Unable to restore macros, you already have 36 global and 18 character macros.")
						break
					elseif charNum >= MAX_CHAR_MACROS then
						perCharacter = false
					end
					if not iconCache then
						iconCache = {}
						local n = GetNumMacroIcons and GetNumMacroIcons() or 0
						for i = 1, n do
							iconCache[GetMacroIconInfo(i)] = i
						end
					end
					macroName = Bars.UncompressText(macroName)
					CreateMacro(macroName == "" and " " or macroName, iconCache[macroIcon] or 1, Bars.UncompressText(macroData), nil, perCharacter)
				end
			end
		end
	end
	CacheMacros()
end

local function RestoreAction(slot, kind, actionID, binding, a, b, c)
	if kind == "spell" then
		local spellName, spellRank = a, b
		spellName = spellName or ""
		spellRank = spellRank or ""
		if spellCache[spellName] then
			PickupSpell(spellCache[spellName], BOOKTYPE_SPELL)
		elseif spellRank ~= "" and spellCache[spellName .. spellRank] then
			PickupSpell(spellCache[spellName .. spellRank], BOOKTYPE_SPELL)
		end
		if GetCursorInfo() ~= kind then
			AddError(strformat("Unable to restore spell \"%s\" to slot #%d, it does not appear to have been learned yet.", spellName, slot))
			ClearCursor()
			return
		end
		PlaceAction(slot)
	elseif kind == "equipmentset" then
		local slotID = -1
		local n = GetNumEquipmentSets and GetNumEquipmentSets() or 0
		for i = 1, n do
			if GetEquipmentSetInfo(i) == actionID then
				slotID = i
				break
			end
		end
		if slotID > 0 then PickupEquipmentSet(slotID) end
		if GetCursorInfo() ~= "equipmentset" then
			AddError(strformat("Unable to restore equipment set \"%s\" to slot #%d, it does not appear to exist anymore.", tostring(actionID), slot))
			ClearCursor()
			return
		end
		PlaceAction(slot)
	elseif kind == "companion" then
		local critterName, critterType = a, b
		PickupCompanion(critterType, actionID)
		if GetCursorInfo() ~= "companion" then
			AddError(strformat("Unable to restore companion \"%s\" to slot #%d, it does not appear to exist yet.", tostring(critterName or actionID), slot))
			ClearCursor()
			return
		end
		PlaceAction(slot)
	elseif kind == "item" then
		PickupItem(actionID)
		if GetCursorInfo() ~= kind then
			local itemName = a
			AddError(strformat("Unable to restore item \"%s\" to slot #%d, cannot be found in inventory.", (itemName and itemName ~= "" and itemName) or tostring(actionID), slot))
			ClearCursor()
			return
		end
		PlaceAction(slot)
	elseif kind == "macro" then
		local macroName, _, content = a, b, c
		local macroID = FindMacro(actionID, macroName, content or -1)
		if macroID then PickupMacro(macroID) end
		if GetCursorInfo() ~= kind then
			AddError(strformat("Unable to restore macro \"%s\" to slot #%d, it appears to have been deleted.", tostring(macroName or actionID), slot))
			ClearCursor()
			return
		end
		PlaceAction(slot)
	end
end

function Bars.RestoreProfile(name)
	Wipe(restoreErrors)
	Wipe(lastErrors)
	name = Trim(name)
	local set = Store.Get(name)
	if not set then
		return false, "No profile with that name exists."
	end
	if InCombatLockdown and InCombatLockdown() then
		return false, "Unable to restore that profile while you are in combat."
	end

	CacheSpells()
	CacheMacros()
	if Store.GetRecreateMacros() then
		RestoreMacros(set)
	end

	ClearCursor()
	local soundToggle = GetCVar and GetCVar("Sound_EnableAllSound")
	if SetCVar then SetCVar("Sound_EnableAllSound", 0) end

	local ok, err = pcall(function()
		for i = 1, MAX_ACTION_BUTTONS do
			if not IsPossession(i) then
				local kind, id = GetActionInfo(i)
				if id or kind then
					PickupAction(i)
					ClearCursor()
				end
				if set[i] then
					local parts = Split(set[i], "|")
					RestoreAction(i, parts[1], parts[2], parts[3], parts[4], parts[5], parts[6])
					ClearCursor()
				end
			end
		end
	end)

	if SetCVar and soundToggle ~= nil then
		SetCVar("Sound_EnableAllSound", soundToggle)
	end
	ClearCursor()

	for i = 1, #restoreErrors do
		lastErrors[i] = restoreErrors[i]
	end

	if not ok then
		return false, tostring(err or "Restore failed.")
	end
	Store.SetActive(name)
	return true, #lastErrors
end
