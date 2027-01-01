-- MLO - core/UITswap.lua: account-wide action-bar profile store and ActionBarSaver import
-- Created by Sorcher @ Icecrown
-- Lives in the hub so import can run when UI & Talents Swap is enabled, before that
-- LoadOnDemand addon is loaded and before ActionBarSaver is disabled.
local ADDON, ns = ...
local MLO, U = ns.MLO, ns.Util

local Store = {}
ns.UITswap = Store

local type, pairs, ipairs, sort = type, pairs, ipairs, table.sort
local strlower = string.lower

local function Db()
	return ns.db
end

function Store.Ensure()
	local db = Db()
	if not db then return nil end
	if type(db.global.uitswap) ~= "table" then
		db.global.uitswap = {}
	end
	local g = db.global.uitswap
	if g.importedFromABS == nil then g.importedFromABS = false end
	if g.recreateMacros == nil then g.recreateMacros = true end
	if type(g.sets) ~= "table" then g.sets = {} end
	if type(g.talentSets) ~= "table" then g.talentSets = {} end
	if type(g.talentBarLinks) ~= "table" then g.talentBarLinks = {} end
	if type(db.char) == "table" then
		if type(db.char.uitswap) ~= "table" then
			db.char.uitswap = { active = "", talentActive = "" }
		else
			if db.char.uitswap.active == nil then
				db.char.uitswap.active = ""
			end
			if db.char.uitswap.talentActive == nil then
				db.char.uitswap.talentActive = ""
			end
		end
	end
	return g
end

function Store.PlayerClass()
	local _, class = UnitClass("player")
	if type(class) ~= "string" or class == "" then return "UNKNOWN" end
	return class
end

function Store.ClassSets(class)
	local g = Store.Ensure()
	if not g then return nil end
	class = class or Store.PlayerClass()
	if type(g.sets[class]) ~= "table" then
		g.sets[class] = {}
	end
	return g.sets[class]
end

function Store.ValidateName(name)
	name = U.Trim(name)
	if name == "" then
		return nil, "Enter a profile name."
	end
	if string.find(name, "|", 1, true) then
		return nil, "Profile names cannot contain |."
	end
	if #name > 32 then
		return nil, "Use 32 characters or fewer."
	end
	return name
end

function Store.ListNames(class)
	local sets = Store.ClassSets(class)
	local out = {}
	if not sets then return out end
	for name in pairs(sets) do
		if type(name) == "string" and name ~= "" then
			out[#out + 1] = name
		end
	end
	sort(out, function(a, b)
		local la, lb = strlower(a), strlower(b)
		if la == lb then return a < b end
		return la < lb
	end)
	return out
end

function Store.Get(name, class)
	if type(name) ~= "string" or name == "" then return nil end
	local sets = Store.ClassSets(class)
	return sets and sets[name] or nil
end

function Store.Put(name, data, class)
	local cleaned, err = Store.ValidateName(name)
	if not cleaned then return false, err end
	local sets = Store.ClassSets(class)
	if not sets then return false, "Settings are not ready." end
	sets[cleaned] = data or {}
	return true, cleaned
end

local function ClassBarLinks(class)
	local g = Store.Ensure()
	if not g then return nil end
	if type(g.talentBarLinks) ~= "table" then
		g.talentBarLinks = {}
	end
	class = class or Store.PlayerClass()
	if type(g.talentBarLinks[class]) ~= "table" then
		g.talentBarLinks[class] = {}
	end
	return g.talentBarLinks[class]
end

local function ClearBarLinksTo(barName, class)
	if type(barName) ~= "string" or barName == "" then return end
	local links = ClassBarLinks(class)
	if not links then return end
	for talentName, linked in pairs(links) do
		if linked == barName then
			links[talentName] = nil
		end
	end
end

local function RenameBarLinks(old, new, class)
	if type(old) ~= "string" or old == "" or type(new) ~= "string" or new == "" then return end
	local links = ClassBarLinks(class)
	if not links then return end
	for talentName, linked in pairs(links) do
		if linked == old then
			links[talentName] = new
		end
	end
end

function Store.Delete(name, class)
	local sets = Store.ClassSets(class)
	if not sets or type(name) ~= "string" then return false end
	if sets[name] == nil then return false end
	sets[name] = nil
	if Store.GetActive() == name then
		Store.SetActive("")
	end
	ClearBarLinksTo(name, class)
	return true
end

function Store.Rename(old, new, class)
	local cleaned, err = Store.ValidateName(new)
	if not cleaned then return false, err end
	local sets = Store.ClassSets(class)
	if not sets then return false, "Settings are not ready." end
	if type(old) ~= "string" or sets[old] == nil then
		return false, "That profile does not exist."
	end
	if cleaned == old then return true, cleaned end
	if sets[cleaned] ~= nil then
		return false, "A profile with that name already exists."
	end
	sets[cleaned] = sets[old]
	sets[old] = nil
	if Store.GetActive() == old then
		Store.SetActive(cleaned)
	end
	RenameBarLinks(old, cleaned, class)
	return true, cleaned
end

function Store.GetActive()
	local db = Db()
	if not db or type(db.char) ~= "table" then return "" end
	Store.Ensure()
	local active = db.char.uitswap and db.char.uitswap.active
	if type(active) ~= "string" then return "" end
	return active
end

function Store.SetActive(name)
	local db = Db()
	if not db or type(db.char) ~= "table" then return end
	Store.Ensure()
	db.char.uitswap.active = type(name) == "string" and name or ""
end

function Store.GetRecreateMacros()
	local g = Store.Ensure()
	if not g then return true end
	return g.recreateMacros and true or false
end

function Store.SetRecreateMacros(on)
	local g = Store.Ensure()
	if not g then return end
	g.recreateMacros = on and true or false
end

function Store.TalentClassSets(class)
	local g = Store.Ensure()
	if not g then return nil end
	class = class or Store.PlayerClass()
	if type(g.talentSets[class]) ~= "table" then
		g.talentSets[class] = {}
	end
	return g.talentSets[class]
end

function Store.TalentListNames(class)
	local sets = Store.TalentClassSets(class)
	local out = {}
	if not sets then return out end
	for name in pairs(sets) do
		if type(name) == "string" and name ~= "" then
			out[#out + 1] = name
		end
	end
	sort(out, function(a, b)
		local la, lb = strlower(a), strlower(b)
		if la == lb then return a < b end
		return la < lb
	end)
	return out
end

function Store.TalentGet(name, class)
	if type(name) ~= "string" or name == "" then return nil end
	local sets = Store.TalentClassSets(class)
	return sets and sets[name] or nil
end

function Store.TalentPut(name, data, class)
	local cleaned, err = Store.ValidateName(name)
	if not cleaned then return false, err end
	local sets = Store.TalentClassSets(class)
	if not sets then return false, "Settings are not ready." end
	sets[cleaned] = data or {}
	return true, cleaned
end

function Store.TalentDelete(name, class)
	local sets = Store.TalentClassSets(class)
	if not sets or type(name) ~= "string" then return false end
	if sets[name] == nil then return false end
	sets[name] = nil
	if Store.GetTalentActive() == name then
		Store.SetTalentActive("")
	end
	local links = ClassBarLinks(class)
	if links then
		links[name] = nil
	end
	return true
end

function Store.TalentRename(old, new, class)
	local cleaned, err = Store.ValidateName(new)
	if not cleaned then return false, err end
	local sets = Store.TalentClassSets(class)
	if not sets then return false, "Settings are not ready." end
	if type(old) ~= "string" or sets[old] == nil then
		return false, "That profile does not exist."
	end
	if cleaned == old then return true, cleaned end
	if sets[cleaned] ~= nil then
		return false, "A profile with that name already exists."
	end
	sets[cleaned] = sets[old]
	sets[old] = nil
	if Store.GetTalentActive() == old then
		Store.SetTalentActive(cleaned)
	end
	local links = ClassBarLinks(class)
	if links and links[old] ~= nil then
		links[cleaned] = links[old]
		links[old] = nil
	end
	return true, cleaned
end

function Store.GetTalentActive()
	local db = Db()
	if not db or type(db.char) ~= "table" then return "" end
	Store.Ensure()
	local active = db.char.uitswap and db.char.uitswap.talentActive
	if type(active) ~= "string" then return "" end
	return active
end

function Store.SetTalentActive(name)
	local db = Db()
	if not db or type(db.char) ~= "table" then return end
	Store.Ensure()
	db.char.uitswap.talentActive = type(name) == "string" and name or ""
end

function Store.GetTalentBarLink(talentName, class)
	if type(talentName) ~= "string" or talentName == "" then return "" end
	if not Store.TalentGet(talentName, class) then return "" end
	local links = ClassBarLinks(class)
	if not links then return "" end
	local bar = links[talentName]
	if type(bar) ~= "string" or bar == "" then return "" end
	if not Store.Get(bar, class) then
		links[talentName] = nil
		return ""
	end
	return bar
end

function Store.SetTalentBarLink(talentName, barName, class)
	if type(talentName) ~= "string" or talentName == "" then
		return false, "No profile with that name exists."
	end
	if not Store.TalentGet(talentName, class) then
		return false, "No profile with that name exists."
	end
	local links = ClassBarLinks(class)
	if not links then return false, "Settings are not ready." end
	if barName == nil or barName == "" or barName == "None" then
		links[talentName] = nil
		return true, ""
	end
	if type(barName) ~= "string" or not Store.Get(barName, class) then
		return false, "No action bar profile with that name exists."
	end
	links[talentName] = barName
	return true, barName
end

local function CopySet(src)
	local dst = {}
	if type(src) ~= "table" then return dst end
	for slot, value in pairs(src) do
		dst[slot] = value
	end
	return dst
end

local function CountProfiles(sets)
	local n = 0
	if type(sets) ~= "table" then return 0 end
	for _, profiles in pairs(sets) do
		if type(profiles) == "table" then
			for name, set in pairs(profiles) do
				if type(name) == "string" and name ~= "" and type(set) == "table" then
					n = n + 1
				end
			end
		end
	end
	return n
end

-- ActionBarSaver SavedVariables exist only after that addon is loaded.
local function EnsureABSDB()
	local abs = _G.ActionBarSaverDB
	if type(abs) == "table" and type(abs.sets) == "table" then
		return abs
	end
	local loaded = IsAddOnLoaded and IsAddOnLoaded("ActionBarSaver")
	if not loaded and LoadAddOn then
		if EnableAddOn then EnableAddOn("ActionBarSaver") end
		LoadAddOn("ActionBarSaver")
	end
	abs = _G.ActionBarSaverDB
	if type(abs) == "table" and type(abs.sets) == "table" then
		return abs
	end
	return nil
end

-- Copy ActionBarSaver class profiles once. Keep an existing MLO name if both have it.
-- Returns imported count, or nil if ActionBarSaver data is not in memory.
function Store.TryImportFromABS()
	local g = Store.Ensure()
	if not g then return nil end
	-- Retry if a previous attempt marked import done before ActionBarSaver data was available.
	if g.importedFromABS and CountProfiles(g.sets) > 0 then
		return 0
	end
	if g.importedFromABS and CountProfiles(g.sets) == 0 then
		g.importedFromABS = false
	end
	local abs = EnsureABSDB()
	if not abs then
		return nil
	end
	local imported = 0
	for class, profiles in pairs(abs.sets) do
		if type(class) == "string" and type(profiles) == "table" then
			if type(g.sets[class]) ~= "table" then
				g.sets[class] = {}
			end
			local dest = g.sets[class]
			for name, set in pairs(profiles) do
				if type(name) == "string" and name ~= "" and type(set) == "table" then
					if dest[name] == nil then
						dest[name] = CopySet(set)
						imported = imported + 1
					end
				end
			end
		end
	end
	g.importedFromABS = true
	if imported > 0 and MLO and MLO.Print then
		MLO:Print("Imported " .. imported .. " ActionBarSaver profile" .. (imported == 1 and "" or "s") .. ".")
	end
	return imported
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
watcher:SetScript("OnEvent", function()
	if not ns.Features or not ns.Features.IsEnabled then return end
	if not ns.Features.IsEnabled("uitswap") then return end
	Store.TryImportFromABS()
	if ns.UITalentsSwap and ns.UITalentsSwap.UI and ns.UITalentsSwap.UI.Refresh then
		ns.UITalentsSwap.UI.Refresh()
	end
end)
