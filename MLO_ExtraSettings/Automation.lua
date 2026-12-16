-- MLO Extra Settings - Automation (quests, gossip, summon, res, release, sell, repair)
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings
local Timers = ns.Timers

local M = {}
ES.RegisterModule("Automation", M)

local function P() return ES.Plugin() end

local sellTicker
local releaseTimer

local function StopSell()
	if sellTicker then sellTicker:Cancel(); sellTicker = nil end
end

local function CancelRelease()
	if releaseTimer then releaseTimer:Cancel(); releaseTimer = nil end
end

local function QuestOverrideOk()
	return ES.QuestAutomationAllowed()
end

local function OnQuestDetail()
	if not ES.Get("AutomateQuests") or not ES.Get("AutoQuestAvailable") then return end
	if not QuestOverrideOk() then return end
	AcceptQuest()
end

local function OnQuestProgress()
	if not ES.Get("AutomateQuests") or not ES.Get("AutoQuestCompleted") then return end
	if not QuestOverrideOk() then return end
	if IsQuestCompletable() then CompleteQuest() end
end

local function OnQuestComplete()
	if not ES.Get("AutomateQuests") or not ES.Get("AutoQuestCompleted") then return end
	if not QuestOverrideOk() then return end
	local n = GetNumQuestChoices()
	if n and n > 0 then return end
	local money = GetQuestMoneyToGet and GetQuestMoneyToGet() or 0
	if money and money > 0 then return end
	GetQuestReward()
end

local function OnQuestGreeting()
	if not ES.Get("AutomateQuests") or not QuestOverrideOk() then return end
	if ES.Get("AutoQuestCompleted") then
		local n = GetNumActiveQuests()
		for i = 1, n do
			local _, complete = GetActiveTitle(i)
			if complete then
				SelectActiveQuest(i)
				return
			end
		end
	end
	if ES.Get("AutoQuestAvailable") then
		local n = GetNumAvailableQuests()
		if n and n > 0 then SelectAvailableQuest(1) end
	end
end

local function OnGossipShow()
	if ES.Get("AutomateQuests") and QuestOverrideOk() then
		local active = { GetGossipActiveQuests() }
		if ES.Get("AutoQuestCompleted") then
			local i, idx = 1, 1
			while active[i] do
				local complete = active[i + 3]
				if complete then
					SelectGossipActiveQuest(idx)
					return
				end
				i = i + 4
				idx = idx + 1
			end
		end
		if ES.Get("AutoQuestAvailable") then
			local avail = { GetGossipAvailableQuests() }
			if avail[1] then
				SelectGossipAvailableQuest(1)
				return
			end
		end
	end

	if not ES.Get("AutomateGossip") then return end
	if IsShiftKeyDown() then return end
	local nAvail = select("#", GetGossipAvailableQuests())
	local nActive = select("#", GetGossipActiveQuests())
	if nAvail > 0 or nActive > 0 then return end
	local n = GetNumGossipOptions()
	if not n or n < 1 then return end
	local _, gossipType = GetGossipOptions()
	local autoType = gossipType == "banker" or gossipType == "taxi" or gossipType == "trainer"
		or gossipType == "vendor" or gossipType == "battlemaster" or gossipType == "stable"
	if n == 1 or IsAltKeyDown() or autoType then
		SelectGossipOption(1)
	end
end

local function OnConfirmSummon()
	if not ES.Get("AutoAcceptSummon") then return end
	if UnitAffectingCombat("player") then return end
	local sName = GetSummonConfirmSummoner and GetSummonConfirmSummoner()
	local sLoc = GetSummonConfirmAreaName and GetSummonConfirmAreaName()
	local plug = P()
	if plug then
		plug:Print("Summon from |cffffffff" .. tostring(sName or "?") .. "|r in 10s unless cancelled.")
	end
	Timers.New(plug, 10, function()
		if not ES.IsRunning() or not ES.Get("AutoAcceptSummon") then return end
		local n2 = GetSummonConfirmSummoner and GetSummonConfirmSummoner()
		local l2 = GetSummonConfirmAreaName and GetSummonConfirmAreaName()
		if sName == n2 and sLoc == l2 then
			ConfirmSummon()
			StaticPopup_Hide("CONFIRM_SUMMON")
		end
	end)
end

local function OnResurrect()
	if not ES.Get("AutoAcceptRes") then return end
	if ES.Get("AutoResNoCombat") and UnitAffectingCombat("player") then return end
	AcceptResurrect()
	StaticPopup_Hide("RESURRECT_NO_SICKNESS")
	StaticPopup_Hide("RESURRECT_NO_TIMER")
	StaticPopup_Hide("RESURRECT")
end

local function OnPlayerDead()
	if not ES.Get("AutoReleasePvP") then return end
	if HasSoulstone and HasSoulstone() then return end
	local inInstance, instanceType = IsInInstance()
	if not inInstance or (instanceType ~= "pvp" and instanceType ~= "arena") then return end
	if ES.Get("AutoReleaseNoAlterac") then
		local zone = GetRealZoneText and GetRealZoneText() or GetZoneText()
		if zone == "Alterac Valley" then return end
	end
	local delay = (tonumber(ES.Get("AutoReleaseDelay")) or 1000) / 1000
	CancelRelease()
	local plug = P()
	releaseTimer = Timers.New(plug, delay, function()
		releaseTimer = nil
		if IsShiftKeyDown() then return end
		if UnitIsDeadOrGhost("player") then RepopMe() end
	end)
end

local function ParseExclude()
	local map = {}
	local list = tostring(ES.Get("AutoSellExcludeList") or "")
	for id in string.gmatch(list, "%d+") do
		map[tonumber(id)] = true
	end
	return map
end

local function SellJunkPass()
	if not MerchantFrame or not MerchantFrame:IsShown() then StopSell(); return end
	if IsShiftKeyDown() then return end
	local exclude = ParseExclude()
	local bag, slot
	for bag = 0, 4 do
		local slots = GetContainerNumSlots(bag)
		for slot = 1, slots do
			local link = GetContainerItemLink(bag, slot)
			if link then
				local _, _, quality, _, _, _, _, _, _, _, vendorPrice = GetItemInfo(link)
				local itemId = tonumber(string.match(link, "item:(%d+)"))
				local listed = itemId and exclude[itemId]
				local sell = false
				if quality == 0 and not listed then
					sell = true
				elseif quality == 1 and listed then
					sell = true
				end
				if listed and quality == 0 then sell = false end
				if sell and vendorPrice and vendorPrice > 0 then
					local _, count = GetContainerItemInfo(bag, slot)
					UseContainerItem(bag, slot)
					return vendorPrice * (count or 1)
				end
			end
		end
	end
	return 0
end

local sellTotal = 0

local function OnMerchantShow()
	if IsShiftKeyDown() then return end
	if ES.Get("AutoRepairGear") and CanMerchantRepair and CanMerchantRepair() then
		local cost = GetRepairAllCost()
		if cost and cost > 0 then
			local paid = 0
			local useGuild = ES.Get("AutoRepairGuildFunds") and CanGuildBankRepair and CanGuildBankRepair()
			if useGuild then
				local tryGuild = true
				if GetGuildBankWithdrawMoney then
					local withdraw = GetGuildBankWithdrawMoney()
					-- -1 = unlimited; otherwise must cover the full repair cost
					tryGuild = withdraw and (withdraw < 0 or withdraw >= cost)
				end
				if tryGuild then
					RepairAllItems(1)
					local after = GetRepairAllCost()
					if not after or after == 0 then
						paid = cost
					end
				end
			end
			if paid == 0 then
				cost = GetRepairAllCost() or 0
				if cost > 0 and GetMoney() >= cost then
					RepairAllItems()
					local after = GetRepairAllCost()
					if not after or after == 0 then
						paid = cost
					end
				end
			end
			if paid > 0 and ES.Get("AutoRepairShowSummary") then
				local plug = P()
				if plug then plug:Print("Repaired for " .. GetCoinTextureString(paid) .. ".") end
			end
		end
	end
	if ES.Get("AutoSellJunk") then
		StopSell()
		sellTotal = 0
		local plug = P()
		local ticks = 0
		sellTicker = Timers.New(plug, 0.15, function(t)
			ticks = ticks + 1
			local done = ticks > 80 or not MerchantFrame or not MerchantFrame:IsShown()
			if not done then
				local gained = SellJunkPass() or 0
				if gained > 0 then
					sellTotal = sellTotal + gained
					return
				end
				done = true
			end
			t:Cancel(); sellTicker = nil
			if sellTotal > 0 and ES.Get("AutoSellShowSummary") and plug then
				plug:Print("Sold junk for " .. GetCoinTextureString(sellTotal) .. ".")
			end
		end, 0.15)
	end
end

local function OnMerchantClosed()
	StopSell()
end

function M:Enable() end

function M:Disable()
	StopSell()
	CancelRelease()
end

function M:Apply() end
function M:Refresh() end

function M.RegisterEvents(plug)
	plug:RegisterEvent("QUEST_DETAIL", OnQuestDetail)
	plug:RegisterEvent("QUEST_PROGRESS", OnQuestProgress)
	plug:RegisterEvent("QUEST_COMPLETE", OnQuestComplete)
	plug:RegisterEvent("QUEST_GREETING", OnQuestGreeting)
	plug:RegisterEvent("GOSSIP_SHOW", OnGossipShow)
	plug:RegisterEvent("CONFIRM_SUMMON", OnConfirmSummon)
	plug:RegisterEvent("RESURRECT_REQUEST", OnResurrect)
	plug:RegisterEvent("PLAYER_DEAD", OnPlayerDead)
	plug:RegisterEvent("MERCHANT_SHOW", OnMerchantShow)
	plug:RegisterEvent("MERCHANT_CLOSED", OnMerchantClosed)
end

if M.RegisterEvents then ES.AddEventRegistrar(M.RegisterEvents) end
