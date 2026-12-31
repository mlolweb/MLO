-- MLO Bags - auto-organize gear in selected bags
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end

local Bags = ns.Bags or {}
ns.Bags = Bags
local Organize = {}
Bags.Organize = Organize

local type, tonumber = type, tonumber
local strlower = string.lower
local tsort = table.sort
local tconcat = table.concat

local DEBOUNCE = 0.20
local RETRY = 0.15
local MAX_SWAPS = 400
local MAX_STALLS = 40

local TYPE_RANK = {
	INVTYPE_TRINKET = 1,
	INVTYPE_FINGER = 2,
	INVTYPE_WEAPON = 3,
	INVTYPE_2HWEAPON = 3,
	INVTYPE_WEAPONMAINHAND = 3,
	INVTYPE_WEAPONOFFHAND = 3,
	INVTYPE_RANGED = 3,
	INVTYPE_RANGEDRIGHT = 3,
	INVTYPE_THROWN = 3,
	INVTYPE_HEAD = 4,
	INVTYPE_NECK = 5,
	INVTYPE_SHOULDER = 6,
	INVTYPE_CLOAK = 7,
	INVTYPE_CHEST = 8,
	INVTYPE_ROBE = 8,
	INVTYPE_WRIST = 9,
	INVTYPE_HAND = 10,
	INVTYPE_WAIST = 11,
	INVTYPE_LEGS = 12,
	INVTYPE_FEET = 13,
	INVTYPE_BODY = 14,
	INVTYPE_TABARD = 15,
	INVTYPE_SHIELD = 16,
	INVTYPE_HOLDABLE = 16,
	INVTYPE_RELIC = 17,
}

local TOOL_IDS = {
	[6219] = true,  -- Arclight Spanner
	[5956] = true,  -- Blacksmith Hammer
	[2901] = true,  -- Mining Pick
	[7005] = true,  -- Skinning Knife
	[10498] = true, -- Gyromatic Micro-Adjustor
	[4471] = true,  -- Flint and Tinder
	[40892] = true, -- Hammer Pick
	[40893] = true, -- Bladed Pickaxe
	[40772] = true, -- Gnomish Army Knife
}

local TOOL_NAMES = {
	["arclight spanner"] = true,
	["blacksmith hammer"] = true,
	["blacksmithing hammer"] = true,
	["mining pick"] = true,
	["skinning knife"] = true,
	["gyromatic micro-adjustor"] = true,
	["gyromatic micro-adjuster"] = true,
	["flint and tinder"] = true,
	["hammer pick"] = true,
	["bladed pickaxe"] = true,
	["gnomish army knife"] = true,
}

local plugin
local started = false
local pending = false
local busy = false
local combatWait = false
local manualRun = false
local stallCount = 0
local swapCount = 0
local worker
local setIndexByItem = {}
local setMembers = {}
local setsReady = false

local itemCache = {}
local familyCache = {}
local snap
local planSig
local doneSig
local waitingCache = false
local sigParts = {}

local function Setting(key)
	if not plugin or not plugin.Get then return nil end
	return plugin:Get(key)
end

local function BagSelected(bag)
	if bag == 0 then return Setting("organizeBag0") and true or false end
	if bag == 1 then return Setting("organizeBag1") and true or false end
	if bag == 2 then return Setting("organizeBag2") and true or false end
	if bag == 3 then return Setting("organizeBag3") and true or false end
	if bag == 4 then return Setting("organizeBag4") and true or false end
	return false
end

local function AnyBagSelected()
	local bag
	for bag = 0, 4 do
		if BagSelected(bag) then return true end
	end
	return false
end

local function OrganizeOn()
	if not started or not plugin or not plugin.IsRunning or not plugin:IsRunning() then
		return false
	end
	if not Setting("autoOrganize") then return false end
	return AnyBagSelected()
end

local function AlwaysMode()
	return Setting("organizeMode") == "always"
end

local function SortMode()
	local mode = Setting("sortBy")
	if mode == "equipset" then return "equipset" end
	return "itemtype"
end

local function InCombat()
	local lock = _G.InCombatLockdown
	if type(lock) == "function" and lock() then return true end
	local affect = _G.UnitAffectingCombat
	if type(affect) == "function" and affect("player") then return true end
	return false
end

local function FrameShown(name)
	local f = _G[name]
	return f and f.IsShown and f:IsShown() and true or false
end

local function CursorBusy()
	local hasItem = _G.CursorHasItem
	if type(hasItem) == "function" and hasItem() then return true end
	local targeting = _G.SpellIsTargeting
	if type(targeting) == "function" and targeting() then return true end
	return false
end

local function UiBlocked()
	if CursorBusy() then return true end
	if FrameShown("LootFrame") then return true end
	if FrameShown("MerchantFrame") then return true end
	if FrameShown("TradeFrame") then return true end
	if FrameShown("AuctionFrame") then return true end
	if FrameShown("MailFrame") then return true end
	return false
end

function Organize.IsTool(itemId, name)
	itemId = tonumber(itemId)
	if itemId and TOOL_IDS[itemId] then return true end
	if type(name) == "string" and name ~= "" then
		return TOOL_NAMES[strlower(name)] and true or false
	end
	return false
end

local function GearRank(itemId, name, equipLoc)
	if Organize.IsTool(itemId, name) then return nil end
	return TYPE_RANK[equipLoc]
end

local function ItemIdFromLink(link)
	if type(link) ~= "string" or link == "" then return nil end
	local id = link:match("item:(%d+)")
	return id and tonumber(id) or nil
end

function Organize.RebuildSets()
	setIndexByItem = {}
	setMembers = {}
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
			local ids = getIds(name)
			if type(ids) == "table" then
				for slot = 0, 19 do
					local raw = ids[slot]
					local itemId
					if type(raw) == "number" then
						itemId = raw
					elseif type(raw) == "string" then
						itemId = ItemIdFromLink(raw) or tonumber(raw)
					end
					if itemId and itemId > 0 then
						if not setIndexByItem[itemId] then
							setIndexByItem[itemId] = i
						end
						local sets = setMembers[itemId]
						if not sets then
							sets = {}
							setMembers[itemId] = sets
						end
						sets[i] = true
					end
				end
			end
		end
	end
end

local function EnsureSets()
	if not setsReady then Organize.RebuildSets() end
end

local function BagFamily(bag)
	if bag == 0 then return 0 end
	local cached = familyCache[bag]
	if cached ~= nil then return cached end
	local family = 0
	local freeFn = _G.GetContainerNumFreeSlots
	if type(freeFn) == "function" then
		local _, fam = freeFn(bag)
		family = tonumber(fam) or 0
	else
		local toInv = _G.ContainerIDToInventoryID
		local getLink = _G.GetInventoryItemLink
		local getFamily = _G.GetItemFamily
		if type(toInv) == "function" and type(getLink) == "function" and type(getFamily) == "function" then
			local inv = toInv(bag)
			local link = inv and getLink("player", inv)
			if link then family = tonumber(getFamily(link)) or 0 end
		end
	end
	familyCache[bag] = family
	return family
end

local function CacheItem(itemId, link)
	itemId = tonumber(itemId)
	if itemId then
		local rec = itemCache[itemId]
		if rec then return rec end
	end
	local getter = _G.GetItemInfo
	if type(getter) ~= "function" then return nil end
	local name, _, _, _, _, _, _, _, equipLoc = getter(link or itemId)
	if type(name) ~= "string" or name == "" then return nil end
	equipLoc = type(equipLoc) == "string" and equipLoc or ""
	local rec = {
		name = name,
		lower = strlower(name),
		equipLoc = equipLoc,
		rank = GearRank(itemId, name, equipLoc),
		tool = Organize.IsTool(itemId, name) and true or false,
	}
	if itemId then itemCache[itemId] = rec end
	return rec
end

local function SlotLocked(bag, slot)
	local info = _G.GetContainerItemInfo
	if type(info) ~= "function" then return false end
	local _, _, locked = info(bag, slot)
	return locked and true or false
end

local function ClearPlan()
	snap = nil
	planSig = nil
end

local function InvalidateDone()
	doneSig = nil
	ClearPlan()
end

local function BagsUnchanged(sig)
	return sig and doneSig and sig == doneSig
end

local function SelectedSig()
	local getSlots = _G.GetContainerNumSlots
	local getLink = _G.GetContainerItemLink
	if type(getSlots) ~= "function" or type(getLink) ~= "function" then
		return nil, "api"
	end
	local n = 0
	local bag, slot
	for bag = 0, 4 do
		if BagSelected(bag) and BagFamily(bag) == 0 then
			local size = tonumber(getSlots(bag)) or 0
			n = n + 1
			sigParts[n] = bag
			n = n + 1
			sigParts[n] = ":"
			n = n + 1
			sigParts[n] = size
			n = n + 1
			sigParts[n] = ":"
			for slot = 1, size do
				local link = getLink(bag, slot)
				n = n + 1
				sigParts[n] = (type(link) == "string" and link) or ""
				n = n + 1
				sigParts[n] = "#"
			end
			n = n + 1
			sigParts[n] = "|"
		end
	end
	local i
	for i = n + 1, #sigParts do
		sigParts[i] = nil
	end
	return tconcat(sigParts)
end

local function SigFromSnap(slots)
	if type(slots) ~= "table" then return nil end
	local n = 0
	local bag, size
	local i = 1
	local total = #slots
	while i <= total do
		bag = slots[i].bag
		size = 0
		n = n + 1
		sigParts[n] = bag
		n = n + 1
		sigParts[n] = ":"
		local start = n + 1
		n = n + 2
		sigParts[n] = ":"
		while i <= total and slots[i].bag == bag do
			size = size + 1
			n = n + 1
			sigParts[n] = slots[i].link or ""
			n = n + 1
			sigParts[n] = "#"
			i = i + 1
		end
		sigParts[start] = size
		n = n + 1
		sigParts[n] = "|"
	end
	local k
	for k = n + 1, #sigParts do
		sigParts[k] = nil
	end
	return tconcat(sigParts)
end

local function ClearRec(rec, bag, slot)
	rec.bag = bag
	rec.slot = slot
	rec.uid = bag * 100 + slot
	rec.empty = true
	rec.link = nil
	rec.itemId = nil
	rec.name = nil
	rec.equipLoc = nil
	rec.rank = nil
	rec.tool = nil
end

local function CollectSlots()
	local pool = snap
	local slots = {}
	local getSlots = _G.GetContainerNumSlots
	local getLink = _G.GetContainerItemLink
	if type(getSlots) ~= "function" or type(getLink) ~= "function" then
		return nil, "api"
	end
	local n = 0
	local bag, slot
	for bag = 0, 4 do
		if BagSelected(bag) and BagFamily(bag) == 0 then
			local size = tonumber(getSlots(bag)) or 0
			for slot = 1, size do
				n = n + 1
				local rec = pool and pool[n]
				if not rec then rec = {} end
				ClearRec(rec, bag, slot)
				local link = getLink(bag, slot)
				if type(link) == "string" and link ~= "" then
					local itemId = ItemIdFromLink(link)
					local info = CacheItem(itemId, link)
					if not info then
						waitingCache = true
						ClearPlan()
						return nil, "cache"
					end
					rec.empty = false
					rec.link = link
					rec.itemId = itemId
					rec.name = info.lower
					rec.equipLoc = info.equipLoc
					rec.rank = info.rank
					rec.tool = info.tool
				end
				slots[n] = rec
			end
		end
	end
	waitingCache = false
	snap = slots
	return slots
end

local function EquipsetKey(item)
	EnsureSets()
	local setIndex = item.itemId and setIndexByItem[item.itemId]
	if setIndex then return setIndex end
	return 1000
end

local function CompareGear(a, b, mode)
	if mode == "equipset" then
		local sa, sb = EquipsetKey(a), EquipsetKey(b)
		if sa ~= sb then return sa < sb end
	end
	local ra = a.rank or 100
	local rb = b.rank or 100
	if ra ~= rb then return ra < rb end
	if a.name ~= b.name then return a.name < b.name end
	local ia, ib = a.itemId or 0, b.itemId or 0
	if ia ~= ib then return ia < ib end
	return a.uid < b.uid
end

local function IsGearItem(item)
	return item and not item.empty and item.rank and not Organize.IsTool(item.itemId, item.name)
end

local function CollectGear(slots, mode)
	local gear = {}
	local i
	for i = 1, #slots do
		if IsGearItem(slots[i]) then
			gear[#gear + 1] = slots[i]
		end
	end
	tsort(gear, function(a, b) return CompareGear(a, b, mode) end)
	return gear
end

local function FindUid(slots, uid)
	local i
	for i = 1, #slots do
		if slots[i].uid == uid then return i end
	end
	return nil
end

local function CopySlots(slots)
	local copy = {}
	local i
	for i = 1, #slots do
		copy[i] = slots[i]
	end
	return copy
end

function Organize.BuildOrder(slots, mode)
	if type(slots) ~= "table" then return nil end
	mode = mode == "equipset" and "equipset" or "itemtype"
	local gear = CollectGear(slots, mode)
	local work = CopySlots(slots)
	local i
	for i = 1, #gear do
		if work[i].uid ~= gear[i].uid then
			local j = FindUid(work, gear[i].uid)
			if j then
				work[i], work[j] = work[j], work[i]
			end
		end
	end
	return work
end

local function GearInPlace(slots, gear)
	local i
	for i = 1, #gear do
		if not slots[i] or slots[i].uid ~= gear[i].uid then
			return false
		end
	end
	return true
end

local function SwapPayload(a, b)
	a.empty, b.empty = b.empty, a.empty
	a.link, b.link = b.link, a.link
	a.itemId, b.itemId = b.itemId, a.itemId
	a.name, b.name = b.name, a.name
	a.equipLoc, b.equipLoc = b.equipLoc, a.equipLoc
	a.rank, b.rank = b.rank, a.rank
	a.tool, b.tool = b.tool, a.tool
end

local function SwapSlots(a, b)
	local pickup = _G.PickupContainerItem
	if type(pickup) ~= "function" then return false end
	if a.bag == b.bag and a.slot == b.slot then return true end
	if SlotLocked(a.bag, a.slot) or SlotLocked(b.bag, b.slot) then return false end
	pickup(a.bag, a.slot)
	pickup(b.bag, b.slot)
	local hasItem = _G.CursorHasItem
	if type(hasItem) == "function" and hasItem() then
		pickup(a.bag, a.slot)
	end
	if type(hasItem) == "function" and hasItem() then
		local clear = _G.ClearCursor
		if type(clear) == "function" then clear() end
		return false
	end
	return true
end

local function Schedule(delay)
	if pending then return end
	pending = true
	if plugin and plugin.After then
		plugin:After(delay or DEBOUNCE, function()
			Organize.Tick()
		end)
	else
		pending = false
	end
end

local function StopWorker()
	busy = false
	swapCount = 0
	stallCount = 0
	manualRun = false
	if worker then worker:Hide() end
end

local function MarkDone(sig)
	doneSig = sig or planSig
	planSig = doneSig
	waitingCache = false
end

function Organize.Tick()
	pending = false
	if not OrganizeOn() then
		StopWorker()
		return
	end
	if InCombat() then
		local resume = manualRun
		combatWait = true
		StopWorker()
		manualRun = resume
		return
	end
	combatWait = false
	if UiBlocked() then
		Schedule(RETRY)
		return
	end
	local topup = Bags.Topup
	if topup and topup.IsBusy and topup.IsBusy() then
		Schedule(RETRY)
		return
	end
	local sig, sigErr = SelectedSig()
	if not sig then
		if sigErr == "api" then return end
		return
	end
	if not busy and BagsUnchanged(sig) then
		StopWorker()
		return
	end
	local slots
	if snap and planSig and sig == planSig then
		slots = snap
	else
		local err
		slots, err = CollectSlots()
		if not slots then
			if err == "cache" then Schedule(RETRY) end
			return
		end
		planSig = sig
	end
	if #slots == 0 then
		MarkDone(sig)
		StopWorker()
		return
	end
	local gear = CollectGear(slots, SortMode())
	if GearInPlace(slots, gear) then
		MarkDone(sig)
		StopWorker()
		return
	end
	busy = true
	swapCount = swapCount + 1
	if swapCount > MAX_SWAPS then
		StopWorker()
		Schedule(RETRY)
		return
	end
	local i
	for i = 1, #gear do
		if slots[i].uid ~= gear[i].uid then
			local j = FindUid(slots, gear[i].uid)
			if not j then
				StopWorker()
				Schedule(RETRY)
				return
			end
			if SlotLocked(slots[i].bag, slots[i].slot) or SlotLocked(slots[j].bag, slots[j].slot) then
				stallCount = stallCount + 1
				if stallCount > MAX_STALLS then
					StopWorker()
					Schedule(0.40)
					return
				end
				Schedule(RETRY)
				return
			end
			if not SwapSlots(slots[i], slots[j]) then
				stallCount = stallCount + 1
				Schedule(RETRY)
				return
			end
			stallCount = 0
			SwapPayload(slots[i], slots[j])
			local live = SelectedSig()
			local expect = SigFromSnap(slots)
			if live and expect and live == expect then
				planSig = live
				snap = slots
			else
				ClearPlan()
			end
			if worker then worker:Show() end
			return
		end
	end
	MarkDone(sig)
	StopWorker()
end

local function EnsureWorker()
	if worker then return end
	worker = CreateFrame("Frame")
	worker:Hide()
	worker:SetScript("OnUpdate", function(self)
		self:Hide()
		Organize.Tick()
	end)
end

function Organize.Request()
	if not OrganizeOn() or not AlwaysMode() then return end
	if InCombat() then
		combatWait = true
		return
	end
	Schedule(DEBOUNCE)
end

function Organize.RunNow()
	if not OrganizeOn() then return end
	manualRun = true
	InvalidateDone()
	if InCombat() then
		combatWait = true
		return
	end
	Schedule(DEBOUNCE)
end

function Organize.ManualMode()
	return not AlwaysMode()
end

function Organize.Bind(P)
	plugin = P
end

function Organize.Start()
	started = true
	EnsureWorker()
	Organize.RebuildSets()
	InvalidateDone()
	Organize.Request()
end

function Organize.Stop()
	started = false
	pending = false
	combatWait = false
	manualRun = false
	waitingCache = false
	InvalidateDone()
	StopWorker()
end

function Organize.OnSettingChanged()
	if not started then return end
	InvalidateDone()
	if not OrganizeOn() then
		StopWorker()
		return
	end
	if AlwaysMode() then
		Organize.Request()
	elseif not busy and not manualRun then
		pending = false
	end
end

function Organize.OnBagUpdate()
	familyCache = {}
	if InCombat() then
		combatWait = true
		return
	end
	if busy then
		if worker then worker:Show() end
		return
	end
	if not OrganizeOn() or not AlwaysMode() then return end
	Organize.Request()
end

function Organize.OnItemInfo()
	if not OrganizeOn() then return end
	if InCombat() then
		combatWait = true
		return
	end
	if waitingCache then
		waitingCache = false
		if manualRun then
			Organize.RunNow()
		else
			Organize.Request()
		end
		return
	end
	if busy or manualRun then
		if manualRun then Organize.RunNow() else Organize.Request() end
		return
	end
	if not AlwaysMode() then return end
	Organize.Request()
end

function Organize.OnSetsChanged()
	Organize.RebuildSets()
	if InCombat() then
		combatWait = true
		return
	end
	if SortMode() == "equipset" then
		InvalidateDone()
		if manualRun then Organize.RunNow() else Organize.Request() end
	end
end

function Organize.OnCombatStart()
	local resume = manualRun
	combatWait = true
	StopWorker()
	manualRun = resume
end

function Organize.OnCombatEnd()
	combatWait = false
	if manualRun then
		Organize.RunNow()
		return
	end
	Organize.Request()
end

function Organize.OnLockChanged()
	if InCombat() then
		combatWait = true
		return
	end
	if busy or pending then
		if worker then worker:Show() end
	end
end

function Organize.IsBusy()
	return busy
end

function Organize.HoverActive()
	if not started or not plugin or not plugin.IsRunning or not plugin:IsRunning() then
		return false
	end
	if not Setting("autoOrganize") then return false end
	local outline = Setting("outlineSimilar")
	if outline == nil then return true end
	return outline and true or false
end

local function ReadHoverItem(itemId, link)
	local info = CacheItem(itemId, link)
	if not info then return nil end
	return info.name, info.equipLoc, info.rank
end

function Organize.HoverMatch(hoverId, hoverLink, itemId, link)
	if not Organize.HoverActive() then return false end
	hoverId = tonumber(hoverId)
	itemId = tonumber(itemId)
	if not hoverId or not itemId then return false end
	if SortMode() == "equipset" then
		EnsureSets()
		local hoverSets = setMembers[hoverId]
		local itemSets = setMembers[itemId]
		if not hoverSets or not itemSets then return false end
		local idx
		for idx in pairs(hoverSets) do
			if itemSets[idx] then return true end
		end
		return false
	end
	local hoverName, hoverLoc, hoverRank = ReadHoverItem(hoverId, hoverLink)
	local name, loc, rank = ReadHoverItem(itemId, link)
	if not hoverName or not name then return false end
	return hoverRank ~= nil and hoverRank == rank
end
