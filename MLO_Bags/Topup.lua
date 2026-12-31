-- MLO Bags - bank to bag consumable top-up and settings list
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end

local Bags = ns.Bags or {}
ns.Bags = Bags
local Topup = {}
Bags.Topup = Topup

local T = ns.Theme
local C = T and T.colors
local type, tonumber, tostring, pairs = type, tonumber, tostring, pairs
local strlower = string.lower
local tsort = table.sort
local floor, max = math.floor, math.max

local function Band(a, b)
	local bitlib = _G.bit
	if bitlib and bitlib.band then
		return bitlib.band(a, b)
	end
	local out, bitv = 0, 1
	a, b = tonumber(a) or 0, tonumber(b) or 0
	while a > 0 and b > 0 do
		if (a % 2 == 1) and (b % 2 == 1) then out = out + bitv end
		a = floor(a / 2)
		b = floor(b / 2)
		bitv = bitv * 2
	end
	return out
end

local DEBOUNCE = 0.25
local RETRY = 0.15
local MAX_MOVES = 200
local MAX_CACHE_WAITS = 8
local ROW_H, MAX_ROWS = 26, 8
local ICON_SZ = 18
local MAX_CAP = 1000
local HINT = "Select an item to set the max to keep in bags."

local SUBTYPES = {
	["food & drink"] = true,
	["food and drink"] = true,
	["food&drink"] = true,
	["potion"] = true,
	["potions"] = true,
	["elixir"] = true,
	["elixirs"] = true,
	["flask"] = true,
	["flasks"] = true,
	["speis & trank"] = true,
	["speis und trank"] = true,
	["trank"] = true,
	["elixier"] = true,
	["fläschchen"] = true,
	["nourriture & boissons"] = true,
	["nourriture et boissons"] = true,
	["élixir"] = true,
	["flacon"] = true,
	["comida y bebida"] = true,
	["poción"] = true,
	["pocion"] = true,
	["frasco"] = true,
}

local CONSUMABLE_TYPES = {
	["consumable"] = true,
	["verbrauchbar"] = true,
	["consommable"] = true,
	["consumible"] = true,
}

local plugin
local started = false
local busy = false
local moveCount = 0
local cacheWaits = 0
local worker
local root, list, scrollBar, emptyText, statusText, detail, maxEdit
local prefLabel, prefBtns
local selected
local rows = {}
local built = false
local refreshing = false
local listed = {}

local function Setting(key)
	if not plugin or not plugin.Get then return nil end
	return plugin:Get(key)
end

local function Db()
	return plugin and plugin.db
end

local function Items()
	local db = Db()
	if not db then return nil end
	if type(db.topupItems) ~= "table" then db.topupItems = {} end
	return db.topupItems
end

local function NormalizeItems()
	local items = Items()
	if not items then return nil end
	local key, rec
	for key, rec in pairs(items) do
		local id = tonumber(key)
		if not id or type(rec) ~= "table" then
			items[key] = nil
		else
			rec._skip = nil
			if rec.enabled ~= true then rec.enabled = false end
			if type(key) == "string" then
				if type(items[id]) ~= "table" then
					items[id] = rec
				end
				items[key] = nil
			end
		end
	end
	return items
end

local function Rec(itemId)
	local items = Items()
	itemId = tonumber(itemId)
	if not items or not itemId then return nil end
	local rec = items[itemId]
	if type(rec) == "table" then return rec end
	rec = items[tostring(itemId)]
	if type(rec) == "table" then return rec end
	return nil
end

local function TopupOn()
	if not started or not plugin or not plugin.IsRunning or not plugin:IsRunning() then
		return false
	end
	return Setting("topup") and true or false
end

local function ListOpen()
	return root and root.IsShown and root:IsShown() and true or false
end

local bankSession = false
local bagQueued = false
local combatHold = false

local function BankOpen()
	local bank = _G.BankFrame
	return bank and bank.IsShown and bank:IsShown() and true or false
end

local function BankReadable()
	return bankSession or BankOpen()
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

local function Blocked()
	local hasItem = _G.CursorHasItem
	if type(hasItem) == "function" and hasItem() then return true end
	local targeting = _G.SpellIsTargeting
	if type(targeting) == "function" and targeting() then return true end
	if FrameShown("LootFrame") or FrameShown("MerchantFrame") or FrameShown("TradeFrame") then return true end
	if FrameShown("AuctionFrame") or FrameShown("MailFrame") then return true end
	local org = Bags.Organize
	if org and org.IsBusy and org.IsBusy() then return true end
	return false
end

local function ItemIdFromLink(link)
	if type(link) ~= "string" then return nil end
	local id = link:match("item:(%d+)")
	return id and tonumber(id) or nil
end

local function NormalizeLabel(value)
	if type(value) ~= "string" then return "" end
	local text = strlower(value)
	text = text:gsub("%s+", " ")
	text = text:match("^%s*(.-)%s*$") or ""
	return text
end

local function ReadItemInfo(itemId, link)
	local getter = _G.GetItemInfo
	if type(getter) ~= "function" then return nil end
	local name, _, _, _, _, itemType, subType, stack
	if type(link) == "string" and link ~= "" then
		name, _, _, _, _, itemType, subType, stack = getter(link)
	end
	if (type(name) ~= "string" or name == "") and itemId then
		name, _, _, _, _, itemType, subType, stack = getter(itemId)
	end
	if (type(name) ~= "string" or name == "") and itemId then
		name, _, _, _, _, itemType, subType, stack = getter("item:" .. itemId)
	end
	if type(name) ~= "string" or name == "" then return nil end
	return name, itemType, subType, stack
end

function Topup.IsConsumable(itemId, link)
	local name, itemType, subType, stack = ReadItemInfo(itemId, link)
	if not name then return nil end
	local kind = NormalizeLabel(itemType)
	if kind ~= "" and not CONSUMABLE_TYPES[kind] then
		return false
	end
	local sub = NormalizeLabel(subType)
	if SUBTYPES[sub] then
		return true, name, tonumber(stack) or 20
	end
	return false
end

local function EnsureRec(itemId, name, stack)
	local items = Items()
	itemId = tonumber(itemId)
	if not items or not itemId then return nil end
	local rec = Rec(itemId)
	if not rec then
		rec = { enabled = false, max = stack or 20, name = name }
		items[itemId] = rec
	else
		items[itemId] = rec
		items[tostring(itemId)] = nil
		if name and name ~= "" then rec.name = name end
		if not tonumber(rec.max) then rec.max = stack or 20 end
		if rec.enabled ~= true then rec.enabled = false end
		rec._skip = nil
	end
	return rec
end

local function NumBagSlots()
	return tonumber(_G.NUM_BAG_SLOTS) or 4
end

local function BankId()
	return tonumber(_G.BANK_CONTAINER) or -1
end

local function NumBankBags()
	return tonumber(_G.NUM_BANKBAGSLOTS) or 7
end

local function BagFamily(bag)
	if bag == 0 or bag == BankId() then return 0 end
	local freeFn = _G.GetContainerNumFreeSlots
	if type(freeFn) == "function" then
		local _, family = freeFn(bag)
		return tonumber(family) or 0
	end
	return 0
end

local function ItemFamily(link)
	local fn = _G.GetItemFamily
	if type(fn) ~= "function" or type(link) ~= "string" then return 0 end
	return tonumber(fn(link)) or 0
end

local function BagCanHold(bag, link)
	local family = BagFamily(bag)
	if family == 0 then return true end
	local itemFamily = ItemFamily(link)
	if itemFamily == 0 then return false end
	return Band(family, itemFamily) ~= 0
end

local function ScanContainer(bag, seen)
	local getSlots = _G.GetContainerNumSlots
	local getLink = _G.GetContainerItemLink
	if type(getSlots) ~= "function" or type(getLink) ~= "function" then return end
	local size = tonumber(getSlots(bag)) or 0
	local slot
	for slot = 1, size do
		local link = getLink(bag, slot)
		local itemId = ItemIdFromLink(link)
		if itemId and not seen[itemId] then
			local ok, name, stack = Topup.IsConsumable(itemId, link)
			if ok then
				seen[itemId] = true
				EnsureRec(itemId, name, stack)
			elseif ok == nil then
				seen[itemId] = "cache"
			end
		end
	end
end

function Topup.Scan()
	if not NormalizeItems() then return false end
	local seen = {}
	local bag
	for bag = 0, NumBagSlots() do
		ScanContainer(bag, seen)
	end
	if BankReadable() then
		ScanContainer(BankId(), seen)
		local first = NumBagSlots() + 1
		for bag = first, NumBagSlots() + NumBankBags() do
			ScanContainer(bag, seen)
		end
	end
	local waiting = false
	for _, state in pairs(seen) do
		if state == "cache" then waiting = true end
	end
	Topup.RefreshList()
	return waiting
end

local function SlotLink(bag, slot)
	local getLink = _G.GetContainerItemLink
	if type(getLink) ~= "function" then return nil end
	local link = getLink(bag, slot)
	if type(link) ~= "string" or link == "" then return nil end
	return link
end

local function SlotLocked(bag, slot)
	local info = _G.GetContainerItemInfo
	if type(info) ~= "function" then return false end
	local _, _, locked = info(bag, slot)
	return locked and true or false
end

local function SlotCount(bag, slot)
	local link = SlotLink(bag, slot)
	if not link then return 0 end
	if _G.GetContainerItemInfo then
		local _, c = _G.GetContainerItemInfo(bag, slot)
		c = tonumber(c)
		if c and c > 0 then return c end
	end
	return 1
end

local function CountIn(bag, itemId)
	local getSlots = _G.GetContainerNumSlots
	if type(getSlots) ~= "function" then return 0 end
	local size = tonumber(getSlots(bag)) or 0
	local total, slot = 0, 1
	for slot = 1, size do
		if ItemIdFromLink(SlotLink(bag, slot)) == itemId then
			total = total + SlotCount(bag, slot)
		end
	end
	return total
end

local function ScanBagCount(itemId)
	local total, bag = 0, 0
	for bag = 0, NumBagSlots() do
		total = total + CountIn(bag, itemId)
	end
	return total
end

function Topup.BagCount(itemId)
	itemId = tonumber(itemId)
	if not itemId then return 0 end
	local scanned = ScanBagCount(itemId)
	local getter = _G.GetItemCount
	if type(getter) == "function" then
		local n = tonumber(getter(itemId))
		if n and n > scanned then return n end
	end
	return scanned
end

local function EachBagSlot(bag, callback)
	local getSlots = _G.GetContainerNumSlots
	if type(getSlots) ~= "function" then return end
	local size = tonumber(getSlots(bag)) or 0
	local slot
	for slot = 1, size do
		callback(bag, slot)
	end
end

local function ForEachPlayerSlot(callback)
	local bag
	for bag = 0, NumBagSlots() do
		EachBagSlot(bag, callback)
	end
end

local function ForEachBankSlot(callback)
	if not BankOpen() then return end
	EachBagSlot(BankId(), callback)
	local bag
	for bag = NumBagSlots() + 1, NumBagSlots() + NumBankBags() do
		EachBagSlot(bag, callback)
	end
end

local function ObservedStack(itemId)
	local best = 0
	local function consider(bag, slot)
		if ItemIdFromLink(SlotLink(bag, slot)) == itemId then
			local count = SlotCount(bag, slot)
			if count > best then best = count end
		end
	end
	ForEachPlayerSlot(consider)
	ForEachBankSlot(consider)
	return best
end

local function StackMax(itemId, link)
	local getter = _G.GetItemInfo
	local api = 0
	if type(getter) == "function" then
		api = tonumber((select(8, getter(link or itemId)))) or 0
	end
	local seen = ObservedStack(itemId)
	local stack = api
	if seen > stack then stack = seen end
	if stack < 1 then stack = 20 end
	return stack
end

local function MaxFor(rec)
	local maxN = tonumber(rec and rec.max) or 20
	if maxN < 1 then maxN = 1 end
	if maxN > MAX_CAP then maxN = MAX_CAP end
	return maxN
end

local function AnyLocked()
	local locked = false
	local function check(bag, slot)
		if not locked and SlotLink(bag, slot) and SlotLocked(bag, slot) then
			locked = true
		end
	end
	ForEachPlayerSlot(check)
	ForEachBankSlot(check)
	return locked
end

local function CursorItemId()
	local info = _G.GetCursorInfo
	if type(info) == "function" then
		local kind, id = info()
		if kind == "item" then return tonumber(id) end
	end
	return nil
end

local function PreferredOn(bag)
	local value = Setting("topupBag" .. bag)
	if value == nil then return true end
	return value and true or false
end

local function AllPreferred()
	local bag
	for bag = 0, NumBagSlots() do
		if not PreferredOn(bag) then return false end
	end
	return true
end

local function AnyPreferred()
	local bag
	for bag = 0, NumBagSlots() do
		if PreferredOn(bag) then return true end
	end
	return false
end

local function BagAllowed(bag)
	if AllPreferred() then return true end
	return PreferredOn(bag)
end

local function FindPartialDest(itemId, stackMax, link)
	local bestBag, bestSlot, bestRoom, bestCount
	local lockedPartial = false
	ForEachPlayerSlot(function(bag, slot)
		if not BagAllowed(bag) or not BagCanHold(bag, link) then return end
		if ItemIdFromLink(SlotLink(bag, slot)) ~= itemId then return end
		local count = SlotCount(bag, slot)
		local room = stackMax - count
		if room <= 0 then return end
		if SlotLocked(bag, slot) then
			lockedPartial = true
			return
		end
		if not bestCount or count > bestCount or (count == bestCount and room > bestRoom) then
			bestBag, bestSlot, bestRoom, bestCount = bag, slot, room, count
		end
	end)
	return bestBag, bestSlot, bestRoom, lockedPartial
end

local function FindEmptyDest(link)
	local restricted = not AllPreferred()
	if restricted then
		local bag, slot
		for bag = NumBagSlots(), 0, -1 do
			if BagAllowed(bag) and BagCanHold(bag, link) then
				local size = tonumber(_G.GetContainerNumSlots and _G.GetContainerNumSlots(bag)) or 0
				for slot = 1, size do
					if not SlotLink(bag, slot) and not SlotLocked(bag, slot) then
						return bag, slot
					end
				end
			end
		end
		return nil
	end
	local destBag, destSlot
	ForEachPlayerSlot(function(bag, slot)
		if destBag then return end
		if not BagCanHold(bag, link) then return end
		if not SlotLink(bag, slot) and not SlotLocked(bag, slot) then
			destBag, destSlot = bag, slot
		end
	end)
	return destBag, destSlot
end

local function ItemLinkAnywhere(itemId)
	local found
	local function consider(bag, slot)
		if found then return end
		local link = SlotLink(bag, slot)
		if ItemIdFromLink(link) == itemId then found = link end
	end
	ForEachPlayerSlot(consider)
	ForEachBankSlot(consider)
	if found then return found end
	return "item:" .. itemId
end

local function FindBagMerge(itemId, stackMax, link)
	local destBag, destSlot, destRoom, locked = FindPartialDest(itemId, stackMax, link or ("item:" .. itemId))
	if locked then return nil, nil, nil, nil, nil, true end
	if not destBag then return nil end
	local srcBag, srcSlot, srcCount
	ForEachPlayerSlot(function(bag, slot)
		if bag == destBag and slot == destSlot then return end
		if ItemIdFromLink(SlotLink(bag, slot)) ~= itemId then return end
		local count = SlotCount(bag, slot)
		if count > 0 and count < stackMax and not SlotLocked(bag, slot) then
			if not srcCount or count < srcCount then
				srcBag, srcSlot, srcCount = bag, slot, count
			end
		end
	end)
	if not srcBag then return nil end
	return srcBag, srcSlot, srcCount, destBag, destSlot, false, destRoom
end

local function FindRelocate(itemId, stackMax, link)
	if AllPreferred() or not AnyPreferred() then return nil end
	local srcBag, srcSlot, srcCount
	local bag, slot
	for bag = 0, NumBagSlots() do
		if not PreferredOn(bag) then
			local size = tonumber(_G.GetContainerNumSlots and _G.GetContainerNumSlots(bag)) or 0
			for slot = 1, size do
				if ItemIdFromLink(SlotLink(bag, slot)) == itemId then
					if SlotLocked(bag, slot) then return nil, nil, nil, nil, nil, nil, true end
					srcBag, srcSlot, srcCount = bag, slot, SlotCount(bag, slot)
					break
				end
			end
		end
		if srcBag then break end
	end
	if not srcBag or srcCount < 1 then return nil end
	local srcLink = SlotLink(srcBag, srcSlot) or link
	local destBag, destSlot, destRoom, locked = FindPartialDest(itemId, stackMax, srcLink)
	if locked then return nil, nil, nil, nil, nil, nil, true end
	if destBag then
		local amount = srcCount
		if amount > destRoom then amount = destRoom end
		return srcBag, srcSlot, srcCount, destBag, destSlot, amount, false
	end
	destBag, destSlot = FindEmptyDest(srcLink)
	if not destBag then return nil end
	return srcBag, srcSlot, srcCount, destBag, destSlot, srcCount, false
end

local function FindBankSource(itemId, need)
	if not BankOpen() then return nil end
	local exactBag, exactSlot, exactCount, exactLink
	local fitBag, fitSlot, fitCount, fitLink
	local anyBag, anySlot, anyCount, anyLink
	ForEachBankSlot(function(bag, slot)
		local link = SlotLink(bag, slot)
		if ItemIdFromLink(link) ~= itemId or SlotLocked(bag, slot) then return end
		local count = SlotCount(bag, slot)
		if count < 1 then return end
		if count == need and not exactBag then
			exactBag, exactSlot, exactCount, exactLink = bag, slot, count, link
		end
		if count >= need and (not fitCount or count < fitCount) then
			fitBag, fitSlot, fitCount, fitLink = bag, slot, count, link
		end
		if not anyCount or count > anyCount then
			anyBag, anySlot, anyCount, anyLink = bag, slot, count, link
		end
	end)
	if exactBag then return exactBag, exactSlot, exactCount, exactLink end
	if fitBag then return fitBag, fitSlot, fitCount, fitLink end
	if anyBag then return anyBag, anySlot, anyCount, anyLink end
	return nil
end

local function PlaceOrSplit(srcBag, srcSlot, srcCount, destBag, destSlot, amount, itemId)
	local pickup = _G.PickupContainerItem
	local hasItem = _G.CursorHasItem
	if type(pickup) ~= "function" or amount < 1 then return false end
	if type(hasItem) == "function" and hasItem() then return false end
	if srcBag == destBag and srcSlot == destSlot then return false end
	if amount < srcCount then
		local split = _G.SplitContainerItem
		if type(split) ~= "function" then return false end
		split(srcBag, srcSlot, amount)
	else
		pickup(srcBag, srcSlot)
	end
	if type(hasItem) == "function" and not hasItem() then
		return false
	end
	local cursorId = CursorItemId()
	if cursorId and itemId and cursorId ~= itemId then
		pickup(srcBag, srcSlot)
		return false
	end
	pickup(destBag, destSlot)
	if type(hasItem) == "function" and hasItem() then
		pickup(srcBag, srcSlot)
	end
	if type(hasItem) == "function" and hasItem() then
		if _G.ClearCursor then _G.ClearCursor() end
		return false
	end
	return true
end

local function NextAction()
	local items = Items()
	if not items then return nil end
	local bestId, bestRec
	local id, rec
	for id, rec in pairs(items) do
		id = tonumber(id)
		if id and type(rec) == "table" and rec.enabled and not rec._skip then
			if not bestId or id < bestId then
				bestId, bestRec = id, rec
			end
		end
	end
	if not bestId then return nil end
	local link = ItemLinkAnywhere(bestId)
	local ok, _, apiStack = Topup.IsConsumable(bestId, link)
	if ok == nil then return bestId, bestRec, "cache" end
	if not ok then return bestId, bestRec, "skip" end
	local stack = StackMax(bestId, link)
	if apiStack and apiStack > stack then stack = apiStack end
	local srcBag, srcSlot, srcCount, destBag, destSlot, locked, destRoom = FindBagMerge(bestId, stack, link)
	if locked then return bestId, bestRec, "wait" end
	if srcBag then
		local amount = srcCount
		if amount > destRoom then amount = destRoom end
		return bestId, bestRec, "merge", srcBag, srcSlot, srcCount, destBag, destSlot, amount, stack
	end
	local moveBag, moveSlot, moveCount, placeBag, placeSlot, placeAmount, placeLocked = FindRelocate(bestId, stack, link)
	if placeLocked then return bestId, bestRec, "wait" end
	if moveBag then
		return bestId, bestRec, "place", moveBag, moveSlot, moveCount, placeBag, placeSlot, placeAmount, stack
	end
	local have = Topup.BagCount(bestId)
	local need = MaxFor(bestRec) - have
	if need <= 0 then return bestId, bestRec, "skip" end
	if not BankOpen() then return bestId, bestRec, "skip" end
	if not AllPreferred() and not AnyPreferred() then return bestId, bestRec, "skip" end
	local bankBag, bankSlot, bankCount, bankLink = FindBankSource(bestId, need)
	if not bankBag then return bestId, bestRec, "skip" end
	local destBag2, destSlot2, room2, lockedPartial = FindPartialDest(bestId, stack, bankLink)
	if lockedPartial then return bestId, bestRec, "wait" end
	if not destBag2 then
		destBag2, destSlot2 = FindEmptyDest(bankLink)
		room2 = stack
	end
	if not destBag2 then return bestId, bestRec, "skip" end
	local amount = need
	if amount > bankCount then amount = bankCount end
	if amount > room2 then amount = room2 end
	if amount > stack then amount = stack end
	if amount < 1 then return bestId, bestRec, "skip" end
	return bestId, bestRec, "pull", bankBag, bankSlot, bankCount, destBag2, destSlot2, amount, stack
end

local function Schedule(delay)
	if plugin and plugin.After then
		plugin:After(delay or DEBOUNCE, function()
			Topup.Tick()
		end)
	end
end

local function StopWorker()
	busy = false
	moveCount = 0
	if worker then worker:Hide() end
end

local function QueueBagWork()
	if not started then return end
	if InCombat() then
		combatHold = true
		StopWorker()
		return
	end
	if bagQueued then return end
	bagQueued = true
	if plugin and plugin.After then
		plugin:After(DEBOUNCE, function()
			bagQueued = false
			if not started then return end
			if InCombat() then
				combatHold = true
				return
			end
			if TopupOn() or ListOpen() then Topup.Scan() end
			if busy then
				Schedule(RETRY)
				return
			end
			Topup.Request()
		end)
	else
		bagQueued = false
		if TopupOn() or ListOpen() then Topup.Scan() end
		Topup.Request()
	end
end

local function ClearSkips()
	local items = Items()
	if not items then return end
	local rec
	for _, rec in pairs(items) do
		if type(rec) == "table" then rec._skip = nil end
	end
end

function Topup.Tick()
	if not TopupOn() then
		StopWorker()
		return
	end
	if Topup.Scan() then
		cacheWaits = cacheWaits + 1
		if cacheWaits <= MAX_CACHE_WAITS then
			Schedule(RETRY)
			return
		end
	else
		cacheWaits = 0
	end
	if InCombat() or Blocked() then
		StopWorker()
		return
	end
	if AnyLocked() then
		busy = true
		Schedule(RETRY)
		return
	end
	ClearSkips()
	local itemId, rec, kind, srcBag, srcSlot, srcCount, destBag, destSlot, amount
	local guard = 0
	while guard < 200 do
		guard = guard + 1
		itemId, rec, kind, srcBag, srcSlot, srcCount, destBag, destSlot, amount = NextAction()
		if not itemId then
			StopWorker()
			return
		end
		if kind == "cache" then
			cacheWaits = cacheWaits + 1
			if cacheWaits <= MAX_CACHE_WAITS then
				Schedule(RETRY)
				return
			end
			if rec then rec._skip = true end
		elseif kind == "wait" then
			busy = true
			Schedule(RETRY)
			return
		elseif kind == "skip" then
			if rec then rec._skip = true end
		elseif kind == "merge" or kind == "pull" or kind == "place" then
			break
		else
			if rec then rec._skip = true end
		end
		itemId = nil
	end
	ClearSkips()
	if not itemId or (kind ~= "merge" and kind ~= "pull" and kind ~= "place") then
		StopWorker()
		return
	end
	if not BankOpen() and kind == "pull" then
		StopWorker()
		return
	end
	busy = true
	moveCount = moveCount + 1
	if moveCount > MAX_MOVES then
		StopWorker()
		Schedule(RETRY)
		return
	end
	if SlotLocked(srcBag, srcSlot) or SlotLocked(destBag, destSlot) then
		Schedule(RETRY)
		return
	end
	local before = Topup.BagCount(itemId)
	if not PlaceOrSplit(srcBag, srcSlot, srcCount, destBag, destSlot, amount, itemId) then
		Schedule(RETRY)
		return
	end
	if kind == "pull" and Topup.BagCount(itemId) > MaxFor(rec) then
		Schedule(RETRY)
		return
	end
	if kind == "pull" and Topup.BagCount(itemId) <= before then
		Schedule(RETRY)
		return
	end
	Schedule(RETRY)
end

local function EnsureWorker()
	if worker then return end
	worker = CreateFrame("Frame")
	worker:Hide()
	worker:SetScript("OnUpdate", function(self)
		self:Hide()
		Topup.Tick()
	end)
end

function Topup.Request()
	if not TopupOn() then return end
	Schedule(DEBOUNCE)
end

function Topup.Bind(P)
	plugin = P
	NormalizeItems()
end

function Topup.Start()
	started = true
	cacheWaits = 0
	EnsureWorker()
	if InCombat() then
		combatHold = true
	elseif TopupOn() or ListOpen() then
		Topup.Scan()
	end
	Topup.Request()
end

function Topup.Stop()
	started = false
	bagQueued = false
	combatHold = false
	bankSession = false
	ClearSkips()
	StopWorker()
	Topup.Unmount()
end

function Topup.OnSettingChanged()
	if not started then return end
	if not TopupOn() then
		StopWorker()
		Topup.RefreshPreferred()
		Topup.RefreshList()
		return
	end
	if InCombat() then
		combatHold = true
	else
		Topup.Scan()
	end
	Topup.RefreshPreferred()
	Topup.Request()
end

function Topup.OnBagUpdate()
	QueueBagWork()
end

function Topup.OnBankChanged(isOpen)
	if isOpen == nil then isOpen = BankOpen() end
	bankSession = isOpen and true or false
	if InCombat() then
		combatHold = true
		StopWorker()
		return
	end
	if TopupOn() or ListOpen() then Topup.Scan() end
	Topup.Request()
	if bankSession and plugin and type(plugin.After) == "function" then
		plugin:After(0.25, function()
			if not started or not bankSession then return end
			if InCombat() then
				combatHold = true
				return
			end
			if TopupOn() or ListOpen() then Topup.Scan() end
		end)
	end
end

function Topup.OnItemInfo()
	QueueBagWork()
end

function Topup.OnCombatStart()
	combatHold = true
	bagQueued = false
	StopWorker()
end

function Topup.OnCombatEnd()
	combatHold = false
	QueueBagWork()
end

function Topup.OnLockChanged()
	if InCombat() then
		combatHold = true
		return
	end
	if busy then Schedule(RETRY) end
end

function Topup.IsBusy()
	return busy
end

function Topup.SetEnabled(itemId, on)
	local rec = Rec(tonumber(itemId))
	if not rec then return end
	rec.enabled = on and true or false
	Topup.RefreshList()
	Topup.Request()
end

function Topup.SetMax(itemId, value)
	local rec = Rec(tonumber(itemId))
	if not rec then return end
	local n = tonumber(value)
	if not n then
		Topup.RefreshList()
		return
	end
	n = floor(n + 0.5)
	if n < 1 then n = 1 end
	if n > MAX_CAP then n = MAX_CAP end
	rec.max = n
	Topup.RefreshList()
	Topup.Request()
end

local function Listed()
	listed = {}
	local items = NormalizeItems()
	if not items then return listed end
	local id, rec
	for id, rec in pairs(items) do
		id = tonumber(id)
		if id and type(rec) == "table" then
			listed[#listed + 1] = id
		end
	end
	tsort(listed, function(a, b)
		local ra, rb = Rec(a), Rec(b)
		local ea = ra and ra.enabled and true or false
		local eb = rb and rb.enabled and true or false
		if ea ~= eb then return ea end
		local na = (ra and ra.name) or tostring(a)
		local nb = (rb and rb.name) or tostring(b)
		if na ~= nb then return strlower(na) < strlower(nb) end
		return a < b
	end)
	return listed
end

function Topup.Listed()
	return Listed()
end

local function ItemIcon(itemId)
	local getter = _G.GetItemInfo
	if type(getter) == "function" then
		local _, _, _, _, _, _, _, _, _, tex = getter(itemId)
		if tex then return tex end
	end
	return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function MakeButton(parent, width, label)
	local b = CreateFrame("Button", nil, parent)
	b:SetWidth(width)
	b:SetHeight(20)
	if T and T.Backdrop and C then T.Backdrop(b, C.widget, C.border) end
	b.text = b:CreateFontString(nil, "OVERLAY")
	if T and T.Text then
		b.text = T.Text(b, 11)
	elseif b.text.SetFont then
		b.text:SetFont((T and T.FONT) or "Fonts\\FRIZQT__.TTF", 11, "")
	end
	b.text:SetPoint("CENTER", 0, 0)
	b.text:SetText(label or "")
	return b
end

local function MakeEdit(parent, width)
	local e = CreateFrame("EditBox", nil, parent)
	e:SetWidth(width)
	e:SetHeight(20)
	e:SetAutoFocus(false)
	e:SetMaxLetters(4)
	if e.SetNumeric then e:SetNumeric(true) end
	if T and T.Backdrop and C then T.Backdrop(e, C.widget, C.border) end
	if e.SetFont then e:SetFont((T and T.FONT) or "Fonts\\FRIZQT__.TTF", 12, "") end
	if e.SetTextInsets then e:SetTextInsets(6, 4, 0, 0) end
	return e
end

local function RefreshDetail()
	if not detail then return end
	local rec = selected and Rec(selected)
	if not rec then
		detail:Hide()
		return
	end
	detail:Show()
	detail.icon:SetTexture(ItemIcon(selected))
	local enabled = rec.enabled and true or false
	if detail.icon.SetDesaturated then detail.icon:SetDesaturated(not enabled) end
	if enabled then
		detail.icon:SetVertexColor(1, 1, 1, 1)
	else
		detail.icon:SetVertexColor(0.45, 0.45, 0.45, 1)
	end
	detail.title:SetText(rec.name or ("Item " .. selected))
	if detail.haveText then
		detail.haveText:SetText("In bags: " .. tostring(Topup.BagCount(selected)))
	end
	if maxEdit and not (maxEdit.HasFocus and maxEdit:HasFocus()) then
		maxEdit:SetText(tostring(rec.max or 20))
	end
end

local function SelectItem(itemId)
	if not itemId then return end
	selected = itemId
	Topup.RefreshList()
end

local function CreateRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(ROW_H)
	if T and T.Tex then
		row.bg = T.Tex(row, "BACKGROUND", (index % 2 == 0) and { 1, 1, 1, 0.03 } or { 1, 1, 1, 0 })
		row.bg:SetAllPoints()
		row.bg._alt = (index % 2 == 0)
	end
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetWidth(ICON_SZ)
	row.icon:SetHeight(ICON_SZ)
	row.icon:SetPoint("LEFT", 4, 0)
	row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	row.toggleBtn = MakeButton(row, 70, "Enable")
	row.toggleBtn:SetPoint("RIGHT", -4, 0)
	row.toggleBtn:SetScript("OnClick", function()
		local itemId = row.itemId
		if not itemId then return end
		local rec = Rec(itemId)
		local enable = not (rec and rec.enabled)
		Topup.SetEnabled(itemId, enable)
		if enable then SelectItem(itemId) end
	end)
	row.maxText = row:CreateFontString(nil, "OVERLAY")
	if T and T.Text then row.maxText = T.Text(row, 12) end
	row.maxText:SetWidth(36)
	row.maxText:SetJustifyH("RIGHT")
	if row.maxText.SetWordWrap then row.maxText:SetWordWrap(false) end
	row.maxText:SetPoint("RIGHT", row.toggleBtn, "LEFT", -8, 0)
	row.hit = CreateFrame("Button", nil, row)
	row.hit:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.hit:SetPoint("RIGHT", row.maxText, "LEFT", -6, 0)
	row.hit:SetHeight(ROW_H)
	row.name = row.hit:CreateFontString(nil, "OVERLAY")
	if T and T.Text then row.name = T.Text(row.hit, 12) end
	row.name:SetPoint("LEFT", 0, 0)
	row.name:SetPoint("RIGHT", -2, 0)
	row.name:SetJustifyH("LEFT")
	if row.name.SetWordWrap then row.name:SetWordWrap(false) end
	row.hit:SetScript("OnClick", function()
		SelectItem(row.itemId)
	end)
	row.hit:SetScript("OnEnter", function(self)
		if not row.itemId or not _G.GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetHyperlink("item:" .. row.itemId)
		GameTooltip:Show()
	end)
	row.hit:SetScript("OnLeave", function()
		if _G.GameTooltip then GameTooltip:Hide() end
	end)
	row.iconBtn = CreateFrame("Button", nil, row)
	row.iconBtn:SetWidth(ICON_SZ)
	row.iconBtn:SetHeight(ICON_SZ)
	row.iconBtn:SetPoint("CENTER", row.icon, "CENTER", 0, 0)
	row.iconBtn:SetScript("OnClick", function()
		SelectItem(row.itemId)
	end)
	row.iconBtn:SetScript("OnEnter", function(self)
		if not row.itemId or not _G.GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetHyperlink("item:" .. row.itemId)
		GameTooltip:Show()
	end)
	row.iconBtn:SetScript("OnLeave", function()
		if _G.GameTooltip then GameTooltip:Hide() end
	end)
	row:Hide()
	return row
end

local function SetRow(row, itemId)
	if not itemId then
		row.itemId = nil
		row:Hide()
		return
	end
	local rec = Rec(itemId) or {}
	local enabled = rec.enabled and true or false
	row.itemId = itemId
	row.icon:SetTexture(ItemIcon(itemId))
	if row.icon.SetDesaturated then row.icon:SetDesaturated(not enabled) end
	if enabled then
		row.icon:SetVertexColor(1, 1, 1, 1)
		if C and row.name.SetTextColor then
			row.name:SetTextColor(C.text[1], C.text[2], C.text[3])
			row.maxText:SetTextColor(C.text[1], C.text[2], C.text[3])
		end
		row.toggleBtn.text:SetText("Disable")
	else
		row.icon:SetVertexColor(0.45, 0.45, 0.45, 1)
		if C and row.name.SetTextColor then
			row.name:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
			row.maxText:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
		end
		row.toggleBtn.text:SetText("Enable")
	end
	if row.bg then
		if selected == itemId then
			row.bg:SetVertexColor(1, 1, 1, 0.08)
		else
			row.bg:SetVertexColor(1, 1, 1, (row.bg._alt and 0.03) or 0)
		end
	end
	row.name:SetText(rec.name or ("Item " .. itemId))
	row.maxText:SetText(tostring(rec.max or 20))
	row:Show()
end

local function RefreshList()
	if refreshing or not root or not scrollBar then return end
	refreshing = true
	if statusText then
		statusText:SetText(HINT)
	end
	local ids = Listed()
	local n = #ids
	if emptyText then
		if n == 0 then emptyText:Show() else emptyText:Hide() end
	end
	local maxOff = n - MAX_ROWS
	if maxOff < 0 then maxOff = 0 end
	scrollBar:SetMinMaxValues(0, maxOff)
	if maxOff > 0 then scrollBar:Show() else scrollBar:Hide() end
	local offset = floor((scrollBar:GetValue() or 0) + 0.5)
	if offset > maxOff then
		offset = maxOff
		scrollBar:SetValue(offset)
	end
	local i
	for i = 1, MAX_ROWS do
		SetRow(rows[i], ids[offset + i])
	end
	if selected and not Rec(selected) then selected = nil end
	RefreshDetail()
	refreshing = false
end

function Topup.RefreshList()
	if ListOpen() then RefreshList() end
end

local function Build()
	root = CreateFrame("Frame", nil, UIParent)
	root:Hide()
	statusText = root:CreateFontString(nil, "OVERLAY")
	if T and T.Text then statusText = T.Text(root, 11, C and C.dim) end
	statusText:SetPoint("TOPLEFT", 0, 0)
	statusText:SetWidth(420)
	statusText:SetWordWrap(true)
	statusText:SetJustifyH("LEFT")
	statusText:SetText(HINT)
	list = CreateFrame("Frame", nil, root)
	list:SetPoint("TOPLEFT", statusText, "BOTTOMLEFT", 0, -8)
	list:SetWidth(400)
	list:SetHeight(MAX_ROWS * ROW_H + 2)
	if T and T.Backdrop and C then T.Backdrop(list, C.panel, C.border) end
	emptyText = list:CreateFontString(nil, "OVERLAY")
	if T and T.Text then emptyText = T.Text(list, 12, C and C.dim) end
	emptyText:SetPoint("CENTER", 0, 0)
	emptyText:SetText("No food, potions, flasks or elixirs found.")
	emptyText:Hide()
	local i
	for i = 1, MAX_ROWS do
		local row = CreateRow(list, i)
		row:SetPoint("TOPLEFT", 1, -1 - (i - 1) * ROW_H)
		row:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * ROW_H)
		rows[i] = row
	end
	scrollBar = CreateFrame("Slider", nil, root)
	scrollBar:SetOrientation("VERTICAL")
	scrollBar:SetWidth(12)
	scrollBar:SetPoint("TOPLEFT", list, "TOPRIGHT", 2, 0)
	scrollBar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 2, 0)
	if T and T.Backdrop and C then T.Backdrop(scrollBar, C.widget, C.border) end
	local thumb = scrollBar:CreateTexture(nil, "OVERLAY")
	thumb:SetTexture((T and T.WHITE) or "Interface\\Buttons\\WHITE8X8")
	thumb:SetWidth(10)
	thumb:SetHeight(24)
	if thumb.SetVertexColor then thumb:SetVertexColor(0.5, 0.5, 0.55, 1) end
	scrollBar:SetThumbTexture(thumb)
	scrollBar:SetMinMaxValues(0, 0)
	scrollBar:SetValue(0)
	scrollBar:SetValueStep(1)
	scrollBar:SetScript("OnValueChanged", function()
		if not refreshing then RefreshList() end
	end)
	scrollBar:EnableMouseWheel(true)
	scrollBar:SetScript("OnMouseWheel", function(_, delta)
		if ns.Widgets and ns.Widgets.InnerWheel then
			ns.Widgets.InnerWheel(scrollBar, delta, 1)
		else
			local v = (scrollBar:GetValue() or 0) - delta
			local lo, hi = scrollBar:GetMinMaxValues()
			if v < lo then v = lo end
			if v > hi then v = hi end
			scrollBar:SetValue(v)
		end
	end)
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta)
		if ns.Widgets and ns.Widgets.InnerWheel then
			ns.Widgets.InnerWheel(scrollBar, delta, 1)
		else
			local v = (scrollBar:GetValue() or 0) - delta
			local lo, hi = scrollBar:GetMinMaxValues()
			if v < lo then v = lo end
			if v > hi then v = hi end
			scrollBar:SetValue(v)
		end
	end)
	detail = CreateFrame("Frame", nil, root)
	detail:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -8)
	detail:SetPoint("RIGHT", root, "RIGHT", -16, 0)
	detail:SetHeight(28)
	detail:Hide()
	detail.icon = detail:CreateTexture(nil, "ARTWORK")
	detail.icon:SetWidth(22)
	detail.icon:SetHeight(22)
	detail.icon:SetPoint("LEFT", 0, 0)
	detail.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	detail.title = detail:CreateFontString(nil, "OVERLAY")
	if T and T.Text then detail.title = T.Text(detail, 12) end
	detail.title:SetPoint("LEFT", detail.icon, "RIGHT", 6, 0)
	if detail.title.SetWordWrap then detail.title:SetWordWrap(false) end
	detail.haveText = detail:CreateFontString(nil, "OVERLAY")
	if T and T.Text then detail.haveText = T.Text(detail, 11, C and C.dim) end
	detail.haveText:SetPoint("LEFT", detail.title, "RIGHT", 8, 0)
	detail.maxLabel = detail:CreateFontString(nil, "OVERLAY")
	if T and T.Text then detail.maxLabel = T.Text(detail, 11, C and C.dim) end
	detail.maxLabel:SetPoint("LEFT", detail.haveText, "RIGHT", 10, 0)
	detail.maxLabel:SetText("Max")
	maxEdit = MakeEdit(detail, 48)
	maxEdit:SetPoint("LEFT", detail.maxLabel, "RIGHT", 6, 0)
	local function ApplyMax(self)
		if selected then Topup.SetMax(selected, self:GetText()) end
		self:ClearFocus()
		RefreshDetail()
	end
	maxEdit:SetScript("OnEnterPressed", ApplyMax)
	maxEdit:SetScript("OnEditFocusLost", ApplyMax)
	prefLabel = root:CreateFontString(nil, "OVERLAY")
	if T and T.Text then prefLabel = T.Text(root, 12) end
	prefLabel:SetPoint("TOPLEFT", detail, "BOTTOMLEFT", 0, -10)
	prefLabel:SetWidth(420)
	prefLabel:SetWordWrap(true)
	prefLabel:SetJustifyH("LEFT")
	prefLabel:SetText("Preferred bag for consumables:")
	prefBtns = {}
	local bag
	for bag = 4, 0, -1 do
		local cell = CreateFrame("Button", nil, root)
		cell:SetHeight(24)
		cell.switch = ns.Widgets and ns.Widgets.CreateSwitch and T and ns.Widgets.CreateSwitch(cell)
		if cell.switch then
			cell.switch:SetPoint("LEFT", 0, 0)
			cell.switch:EnableMouse(false)
		end
		cell.label = cell:CreateFontString(nil, "OVERLAY")
		if T and T.Text then cell.label = T.Text(cell, 12) end
		if cell.switch then
			cell.label:SetPoint("LEFT", cell.switch, "RIGHT", 6, 0)
		else
			cell.label:SetPoint("LEFT", 0, 0)
		end
		cell.label:SetText("Bag " .. bag)
		cell:SetScript("OnClick", function()
			if not plugin or not plugin.Get or not plugin.Set then return end
			local key = "topupBag" .. bag
			local value = plugin:Get(key)
			if value == nil then value = true end
			plugin:Set(key, not value)
			Topup.RefreshPreferred()
		end)
		prefBtns[bag] = cell
	end
	built = true
end

function Topup.RefreshPreferred()
	if not prefBtns then return end
	local bag
	for bag = 0, 4 do
		local btn = prefBtns[bag]
		if btn and btn.switch then
			local value = plugin and plugin.Get and plugin:Get("topupBag" .. bag)
			if value == nil then value = true end
			btn.switch:SetChecked(value and true or false)
		end
	end
end

local function LayoutPreferred(width)
	if not prefLabel or not prefBtns then return end
	prefLabel:SetWidth(max(width - 8, 80))
	local cellW = floor(width / 5)
	if cellW < 40 then cellW = 40 end
	local bag
	for bag = 4, 0, -1 do
		local cell = prefBtns[bag]
		cell:ClearAllPoints()
		cell:SetWidth(cellW)
		cell:SetPoint("TOPLEFT", prefLabel, "BOTTOMLEFT", (4 - bag) * cellW, -4)
		cell:Show()
	end
	Topup.RefreshPreferred()
end

function Topup.Mount(host)
	if not host then return end
	if host.bagBtns then
		local bag
		for bag = 0, 4 do
			if host.bagBtns[bag] then host.bagBtns[bag]:Hide() end
		end
	end
	if not built then
		local ok, err = pcall(Build)
		if not ok then
			root = nil
			built = false
			if ns.Util and ns.Util.ErrorHandler then ns.Util.ErrorHandler(err) end
			return
		end
	end
	Topup.Scan()
	local width = host:GetWidth() or 420
	if width < 80 then width = 420 end
	if statusText then statusText:SetWidth(max(width - 8, 80)) end
	if list then list:SetWidth(max(width - 116, 80)) end
	root:SetParent(host)
	root:ClearAllPoints()
	root:SetAllPoints(host)
	root:Show()
	LayoutPreferred(width)
	RefreshList()
end

function Topup.Unmount()
	selected = nil
	if _G.GameTooltip then GameTooltip:Hide() end
	if not root then return end
	root:Hide()
	root:SetParent(UIParent)
	root:ClearAllPoints()
end
