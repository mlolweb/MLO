-- MLO Bags - search parse, item cache, slot aliases, equipment sets
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end

local Bags = ns.Bags or {}
ns.Bags = Bags
local Search = {}
Bags.Search = Search

local type, tonumber, tostring, ipairs = type, tonumber, tostring, ipairs
local strlower, strfind, gsub, gmatch, sub = string.lower, string.find, string.gsub, string.gmatch, string.sub
local tconcat = table.concat

local MIN_CHARS = 2
local SET_SLOT_MIN, SET_SLOT_MAX = 0, 19

local BORDER_COLORS = {
	{ 0.25, 0.55, 1.00 }, -- blue
	{ 1.00, 0.82, 0.00 }, -- yellow
	{ 1.00, 0.55, 0.00 }, -- darkorange
}

local MATCH_R, MATCH_G, MATCH_B = 1.00, 1.00, 0.00

local itemCache = {}
local setByItem = {}
local setNames = {}
local setsReady = false
local words = nil
local categories = {}
local RebuildCategories

local QUALITY_GROUPS = {
	{ quality = 0, aliases = { "junk", "grey", "gray" } },
	{ quality = 1, aliases = { "white" } },
	{ quality = 2, aliases = { "green" } },
	{ quality = 3, aliases = { "blue" } },
}

local SLOT_GROUPS = {
	{ id = "head", aliases = { "head", "helm", "helmet" }, locs = { "INVTYPE_HEAD" } },
	{ id = "neck", aliases = { "neck", "necklace" }, locs = { "INVTYPE_NECK" } },
	{ id = "shoulder", aliases = { "shoulder", "shoulders" }, locs = { "INVTYPE_SHOULDER" } },
	{ id = "shirt", aliases = { "shirt" }, locs = { "INVTYPE_BODY" } },
	{ id = "chest", aliases = { "chest", "robe", "robes" }, locs = { "INVTYPE_CHEST", "INVTYPE_ROBE" } },
	{ id = "waist", aliases = { "waist", "belt" }, locs = { "INVTYPE_WAIST" } },
	{ id = "legs", aliases = { "legs", "pants", "leggings" }, locs = { "INVTYPE_LEGS" } },
	{ id = "feet", aliases = { "feet", "boots", "boot" }, locs = { "INVTYPE_FEET" } },
	{ id = "wrist", aliases = { "wrist", "wrists", "bracer", "bracers" }, locs = { "INVTYPE_WRIST" } },
	{ id = "hands", aliases = { "hand", "hands", "glove", "gloves" }, locs = { "INVTYPE_HAND" } },
	{ id = "finger", aliases = { "finger", "fingers", "ring", "rings" }, locs = { "INVTYPE_FINGER" } },
	{ id = "trinket", aliases = { "trinket", "trinkets" }, locs = { "INVTYPE_TRINKET" } },
	{ id = "back", aliases = { "back", "cloak" }, locs = { "INVTYPE_CLOAK" } },
	{ id = "weapon", aliases = { "weapon", "weapons", "mainhand", "onehand", "twohand", "staff" }, locs = { "INVTYPE_WEAPON", "INVTYPE_2HWEAPON", "INVTYPE_WEAPONMAINHAND", "INVTYPE_WEAPONOFFHAND" } },
	{ id = "offhand", aliases = { "offhand", "shield", "holdable" }, locs = { "INVTYPE_SHIELD", "INVTYPE_HOLDABLE", "INVTYPE_WEAPONOFFHAND", "INVTYPE_WEAPON" } },
	{ id = "ranged", aliases = { "ranged", "wand", "gun", "bow", "thrown" }, locs = { "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN" } },
	{ id = "relic", aliases = { "relic" }, locs = { "INVTYPE_RELIC" } },
	{ id = "tabard", aliases = { "tabard" }, locs = { "INVTYPE_TABARD" } },
	{ id = "ammo", aliases = { "ammo" }, locs = { "INVTYPE_AMMO" } },
}

local function Trim(s)
	if type(s) ~= "string" then return "" end
	s = gsub(s, "^%s+", "")
	s = gsub(s, "%s+$", "")
	return s
end

local function IsPrefix(word, text)
	if type(word) ~= "string" or type(text) ~= "string" then return false end
	if word == "" or #word > #text then return false end
	return sub(text, 1, #word) == word
end

local function ItemIdFromValue(v)
	if type(v) == "number" then
		if v > 0 then return v end
		return nil
	end
	if type(v) ~= "string" or v == "" then return nil end
	local id = v:match("item:(%d+)")
	if id then return tonumber(id) end
	return tonumber(v)
end

function Search.ItemIdFromLink(link)
	return ItemIdFromValue(link)
end

local function LocListHas(list, loc)
	if not list or type(loc) ~= "string" or loc == "" then return false end
	local i
	for i = 1, #list do
		if list[i] == loc then return true end
	end
	return false
end

local function CacheItem(itemId, link)
	itemId = tonumber(itemId)
	if not itemId then return nil end
	local rec = itemCache[itemId]
	if rec and rec.ready then return rec end
	local getter = _G.GetItemInfo
	if type(getter) ~= "function" then
		rec = rec or {}
		rec.ready = false
		itemCache[itemId] = rec
		return rec
	end
	local name, _, quality, _, _, itemType, subType, _, equipLoc = getter(link or itemId)
	rec = rec or {}
	if type(name) ~= "string" or name == "" then
		rec.ready = false
		itemCache[itemId] = rec
		return rec
	end
	rec.ready = true
	rec.name = strlower(name)
	rec.quality = tonumber(quality)
	rec.itemType = type(itemType) == "string" and strlower(itemType) or ""
	rec.subType = type(subType) == "string" and strlower(subType) or ""
	rec.equipLoc = type(equipLoc) == "string" and equipLoc or ""
	itemCache[itemId] = rec
	return rec
end

function Search.InvalidateItem(itemId)
	itemId = tonumber(itemId)
	if itemId then itemCache[itemId] = nil end
end

function Search.RebuildSets()
	setByItem = {}
	setNames = {}
	setsReady = true
	local getNum = _G.GetNumEquipmentSets
	local getInfo = _G.GetEquipmentSetInfo
	local getIds = _G.GetEquipmentSetItemIDs
	if type(getNum) ~= "function" or type(getInfo) ~= "function" or type(getIds) ~= "function" then
		return
	end
	local n = tonumber(getNum()) or 0
	local i, slot
	for i = 1, n do
		local name = getInfo(i)
		if type(name) == "string" and name ~= "" then
			local lowerName = strlower(name)
			setNames[#setNames + 1] = lowerName
			local ids = getIds(name)
			if type(ids) == "table" then
				for slot = SET_SLOT_MIN, SET_SLOT_MAX do
					local itemId = ItemIdFromValue(ids[slot])
					if itemId then
						local list = setByItem[itemId]
						if not list then
							list = {}
							setByItem[itemId] = list
						end
						local seen, j = false, 1
						for j = 1, #list do
							if list[j] == lowerName then seen = true; break end
						end
						if not seen then list[#list + 1] = lowerName end
					end
				end
			end
		end
	end
	if words then RebuildCategories() end
end

local function EnsureSets()
	if not setsReady then Search.RebuildSets() end
end

local function WordHitsSlotGroup(word, group)
	local i
	for i = 1, #group.aliases do
		if IsPrefix(word, group.aliases[i]) then return true end
	end
	for i = 1, #group.locs do
		local localized = _G[group.locs[i]]
		if type(localized) == "string" and localized ~= "" and IsPrefix(word, strlower(localized)) then
			return true
		end
	end
	return false
end

local function WordMatchesSlot(word, loc)
	if type(loc) ~= "string" or loc == "" then return false end
	local g
	for g = 1, #SLOT_GROUPS do
		local group = SLOT_GROUPS[g]
		if LocListHas(group.locs, loc) and WordHitsSlotGroup(word, group) then
			return true
		end
	end
	return false
end

local function WordMatchesSet(word, itemId)
	EnsureSets()
	local list = setByItem[itemId]
	if not list then return false end
	local i
	for i = 1, #list do
		if strfind(list[i], word, 1, true) then return true end
	end
	return false
end

local function WordMatchesQuality(word, quality)
	quality = tonumber(quality)
	if quality == nil then return false end
	local g, i
	for g = 1, #QUALITY_GROUPS do
		local group = QUALITY_GROUPS[g]
		if group.quality == quality then
			for i = 1, #group.aliases do
				if IsPrefix(word, group.aliases[i]) then return true end
			end
		end
	end
	return false
end

local function WordMatchesItem(word, rec, itemId)
	if rec.name and strfind(rec.name, word, 1, true) then return true end
	if rec.itemType ~= "" and strfind(rec.itemType, word, 1, true) then return true end
	if rec.subType ~= "" and strfind(rec.subType, word, 1, true) then return true end
	if WordMatchesQuality(word, rec.quality) then return true end
	if WordMatchesSlot(word, rec.equipLoc) then return true end
	if WordMatchesSet(word, itemId) then return true end
	return false
end

local function ColorForIndex(i)
	local c = BORDER_COLORS[i] or BORDER_COLORS[#BORDER_COLORS]
	return c[1], c[2], c[3]
end

RebuildCategories = function()
	categories = {}
	if not words then return end
	EnsureSets()
	local g, w, s
	for g = 1, #SLOT_GROUPS do
		local group = SLOT_GROUPS[g]
		local hit = false
		for w = 1, #words do
			if WordHitsSlotGroup(words[w], group) then
				hit = true
				break
			end
		end
		if hit then
			categories[#categories + 1] = { kind = "slot", group = group }
		end
	end
	for s = 1, #setNames do
		local name = setNames[s]
		local hit = false
		for w = 1, #words do
			if strfind(name, words[w], 1, true) then
				hit = true
				break
			end
		end
		if hit then
			categories[#categories + 1] = { kind = "set", name = name }
		end
	end
	local i
	for i = 1, #categories do
		local r, gcol, b = ColorForIndex(i)
		categories[i].r, categories[i].g, categories[i].b = r, gcol, b
	end
end

local function ItemInSet(itemId, setName)
	local list = setByItem[itemId]
	if not list then return false end
	local i
	for i = 1, #list do
		if list[i] == setName then return true end
	end
	return false
end

function Search.SetQuery(text)
	text = Trim(text)
	if #text < MIN_CHARS then
		words = nil
		categories = {}
		return false
	end
	local list, w = {}, nil
	for w in gmatch(strlower(text), "%S+") do
		list[#list + 1] = w
	end
	if #list == 0 then
		words = nil
		categories = {}
		return false
	end
	words = list
	RebuildCategories()
	return true
end

function Search.IsActive()
	return words ~= nil
end

function Search.GetWords()
	return words
end

function Search.ItemReady(itemId, link)
	local rec = CacheItem(itemId, link)
	return rec and rec.ready and true or false
end

-- true = keep full opacity, false = fade. Uncached items stay visible.
function Search.ItemMatches(itemId, link)
	if not words then return true end
	itemId = tonumber(itemId) or ItemIdFromValue(link)
	if not itemId then return false end
	local rec = CacheItem(itemId, link)
	if not rec or not rec.ready then return true end
	local i
	for i = 1, #words do
		if not WordMatchesItem(words[i], rec, itemId) then
			return false
		end
	end
	return true
end

function Search.ItemBorderColor(itemId, link)
	if not words then return nil end
	itemId = tonumber(itemId) or ItemIdFromValue(link)
	if not itemId then return nil end
	local rec = CacheItem(itemId, link)
	if not rec or not rec.ready then return nil end
	if not Search.ItemMatches(itemId, link) then return nil end
	local i
	for i = 1, #categories do
		local cat = categories[i]
		if cat.kind == "slot" and LocListHas(cat.group.locs, rec.equipLoc) then
			return cat.r, cat.g, cat.b, "glow"
		end
		if cat.kind == "set" and ItemInSet(itemId, cat.name) then
			return cat.r, cat.g, cat.b, "glow"
		end
	end
	return MATCH_R, MATCH_G, MATCH_B, "solid"
end

function Search.SlotShouldFade(bag, slot)
	if not words then return false end
	local getLink = _G.GetContainerItemLink
	local link = type(getLink) == "function" and getLink(bag, slot) or nil
	if type(link) ~= "string" or link == "" then
		return true
	end
	local itemId = ItemIdFromValue(link)
	return not Search.ItemMatches(itemId, link)
end

function Search.SlotBorderColor(bag, slot)
	if not words then return nil end
	local getLink = _G.GetContainerItemLink
	local link = type(getLink) == "function" and getLink(bag, slot) or nil
	if type(link) ~= "string" or link == "" then
		return nil
	end
	return Search.ItemBorderColor(ItemIdFromValue(link), link)
end

function Search.Reset()
	words = nil
	categories = {}
end

function Search.DebugQuery()
	if not words then return "" end
	return tconcat(words, " ")
end

function Search.CategoryCount()
	return #categories
end
