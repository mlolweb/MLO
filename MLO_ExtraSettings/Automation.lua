-- MLO Extra Settings - Automation (quests, gossip, summon, res, release, sell, repair, loot rolls)
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings
local Timers = ns.Timers
local T = ns.Theme
local W = ns.Widgets

local M = {}
ES.RegisterModule("Automation", M)

local function P() return ES.Plugin() end

local sellTicker
local releaseTimer

local FROZEN_ORB_ID = 43102
local FROZEN_ORB_ICON = "Interface\\Icons\\INV_Misc_FrostEmblem_01"
local FROZEN_ORB_FALLBACK = "|cffa335ee|Hitem:43102:0:0:0:0:0:0:0|h[Frozen Orb]|h|r"
local ROLL_NEED, ROLL_GREED = 1, 2
local QUALITY_GREEN, QUALITY_BLUE = 2, 3

local rolled = {}
local autoGreedPending = {}
local frozenOrbHost
local scanTip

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

local function ItemIdFromLink(link)
	if type(link) ~= "string" then return nil end
	return tonumber(string.match(link, "item:(%d+)"))
end

local function QueryFrozenOrb()
	if GetItemInfo and GetItemInfo(FROZEN_ORB_ID) then return end
	if not scanTip then
		scanTip = CreateFrame("GameTooltip", "MLOESFrozenOrbTip", nil, "GameTooltipTemplate")
		if scanTip.SetOwner then scanTip:SetOwner(UIParent, "ANCHOR_NONE") end
	end
	if scanTip.SetHyperlink then
		scanTip:SetHyperlink("item:" .. FROZEN_ORB_ID)
	end
end

function ES.FrozenOrbItemLink()
	local _, link = GetItemInfo and GetItemInfo(FROZEN_ORB_ID)
	if type(link) == "string" and link ~= "" then return link end
	return FROZEN_ORB_FALLBACK
end

function ES.FrozenOrbIcon()
	if not GetItemInfo then return FROZEN_ORB_ICON end
	local tex = select(10, GetItemInfo(FROZEN_ORB_ID))
	if type(tex) == "string" and tex ~= "" then return tex end
	return FROZEN_ORB_ICON
end

local function HideLootRollConfirm(rollID)
	if type(StaticPopup_Hide) == "function" then
		StaticPopup_Hide("CONFIRM_LOOT_ROLL", rollID)
	end
	local n = STATICPOPUP_NUMDIALOGS or 4
	local i
	for i = 1, n do
		local f = _G["StaticPopup" .. i]
		if f and f.which == "CONFIRM_LOOT_ROLL" and (rollID == nil or f.data == rollID) then
			if f.Hide then f:Hide() end
		end
	end
end

local function ConfirmPopupShown(rollID)
	local n = STATICPOPUP_NUMDIALOGS or 4
	local i
	for i = 1, n do
		local f = _G["StaticPopup" .. i]
		if f and f.which == "CONFIRM_LOOT_ROLL" and f.data == rollID then
			if not f.IsShown or f:IsShown() then return true end
		end
	end
	return false
end

local function FinishLootRollConfirm(rollID, rollType)
	if not ES.IsRunning() then return end
	local name
	if type(GetLootRollItemInfo) == "function" then
		name = select(2, GetLootRollItemInfo(rollID))
	end
	if not name then
		HideLootRollConfirm(rollID)
		autoGreedPending[rollID] = nil
		return
	end
	if type(ConfirmLootRoll) == "function" then
		ConfirmLootRoll(rollID, rollType)
	end
	HideLootRollConfirm(rollID)
	autoGreedPending[rollID] = nil
end

local function ShouldSkipConfirm(rollID, rollType)
	if rollType ~= ROLL_NEED and rollType ~= ROLL_GREED then return false end
	if ES.Get("SkipLootRollConfirm") then return true end
	return rollType == ROLL_GREED and autoGreedPending[rollID] and true or false
end

local function OnConfirmLootRoll(_, _, rollID, rollType)
	if not ES.IsRunning() then return end
	rollID = tonumber(rollID)
	rollType = tonumber(rollType)
	if not rollID or not ShouldSkipConfirm(rollID, rollType) then return end
	if ConfirmPopupShown(rollID) then
		FinishLootRollConfirm(rollID, rollType)
		return
	end
	local plug = P()
	if plug and plug.After then
		plug:After(0, function()
			if ShouldSkipConfirm(rollID, rollType) then
				FinishLootRollConfirm(rollID, rollType)
			end
		end)
	else
		FinishLootRollConfirm(rollID, rollType)
	end
end

local function WantAutoGreed(quality, itemId, name)
	if itemId == FROZEN_ORB_ID or name == "Frozen Orb" then
		return ES.Get("AutoGreedFrozenOrb") and true or false
	end
	if quality == QUALITY_GREEN then return ES.Get("AutoGreedGreen") and true or false end
	if quality == QUALITY_BLUE then return ES.Get("AutoGreedBlue") and true or false end
	return false
end

local function TryAutoGreed(rollID, retried)
	if not ES.IsRunning() then return end
	if rolled[rollID] then return end
	if not (ES.Get("AutoGreedGreen") or ES.Get("AutoGreedBlue") or ES.Get("AutoGreedFrozenOrb")) then
		return
	end
	if IsShiftKeyDown and IsShiftKeyDown() then return end
	if type(GetLootRollItemInfo) ~= "function" then return end
	local _, name, _, quality, _, _, canGreed = GetLootRollItemInfo(rollID)
	if not name then
		if not retried then
			local plug = P()
			if plug and plug.After then
				plug:After(0, function() TryAutoGreed(rollID, true) end)
			end
		end
		return
	end
	local link = GetLootRollItemLink and GetLootRollItemLink(rollID)
	local itemId = ItemIdFromLink(link)
	if not WantAutoGreed(quality, itemId, name) then return end
	if not canGreed then return end
	rolled[rollID] = true
	autoGreedPending[rollID] = true
	if type(RollOnLoot) == "function" then
		RollOnLoot(rollID, ROLL_GREED)
	end
end

local function OnStartLootRoll(_, _, rollID)
	rollID = tonumber(rollID)
	if not rollID then return end
	TryAutoGreed(rollID, false)
end

local function OnCancelLootRoll(_, _, rollID)
	rollID = tonumber(rollID)
	if not rollID then return end
	rolled[rollID] = nil
	autoGreedPending[rollID] = nil
end

local function OnItemInfoReceived()
	if frozenOrbHost and ES.RefreshFrozenOrbToggle then
		ES.RefreshFrozenOrbToggle(frozenOrbHost, frozenOrbHost.adapter, frozenOrbHost.entry)
	end
end

local function ToggleFrozenOrb(host)
	if not host or host.disabled then return end
	local adapter = host.adapter
	if not adapter or not adapter.Get or not adapter.Set then return end
	local v = not adapter:Get("AutoGreedFrozenOrb")
	if host.switch then host.switch:SetChecked(v) end
	PlaySound(v and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
	adapter:Set("AutoGreedFrozenOrb", v)
end

function ES.MountFrozenOrbToggle(host, adapter, entry)
	if not host then return end
	host.adapter = adapter
	host.entry = entry
	frozenOrbHost = host
	QueryFrozenOrb()
	if host._mloOrb then
		if host.row then host.row:Show() end
		ES.RefreshFrozenOrbToggle(host, adapter, entry)
		return
	end
	host._mloOrb = true
	host:SetHeight(24)

	local row = CreateFrame("Button", nil, host)
	row:SetAllPoints(host)
	row:EnableMouse(true)
	host.row = row

	if W and W.CreateSwitch then
		host.switch = W.CreateSwitch(row)
	else
		host.switch = CreateFrame("Button", nil, row)
		host.switch:SetWidth(30)
		host.switch:SetHeight(16)
		function host.switch:SetChecked(v) self.checked = v and true or false end
	end
	host.switch:SetPoint("LEFT", row, "LEFT", 0, 0)
	host.switch:EnableMouse(false)

	if T and T.Tex then
		host.hl = T.Tex(row, "BACKGROUND", { 1, 1, 1, 0.04 })
		host.hl:SetAllPoints()
		host.hl:Hide()
	end

	local prefix
	if T and T.Text then
		prefix = T.Text(row, 12, T.colors and T.colors.text)
	else
		prefix = row:CreateFontString(nil, "OVERLAY")
	end
	prefix:SetText("Auto-greed on")
	prefix:SetPoint("LEFT", host.switch, "RIGHT", 8, 0)
	host.prefix = prefix

	local item = CreateFrame("Button", nil, row)
	item:SetHeight(18)
	item:EnableMouse(true)
	item:SetPoint("LEFT", prefix, "RIGHT", 6, 0)
	host.item = item

	local icon = item:CreateTexture(nil, "ARTWORK")
	icon:SetWidth(16)
	icon:SetHeight(16)
	icon:SetPoint("LEFT", item, "LEFT", 0, 0)
	host.icon = icon

	local link
	if T and T.Text then
		link = T.Text(item, 12)
	else
		link = item:CreateFontString(nil, "OVERLAY")
	end
	link:SetPoint("LEFT", icon, "RIGHT", 3, 0)
	host.link = link

	local function ShowItemTip(self)
		local tipLink = ES.FrozenOrbItemLink()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if GameTooltip.SetHyperlink then
			GameTooltip:SetHyperlink(tipLink)
		end
		GameTooltip:Show()
	end
	item:SetScript("OnEnter", ShowItemTip)
	item:SetScript("OnLeave", function() GameTooltip:Hide() end)
	item:SetScript("OnClick", function(_, btn)
		local tipLink = ES.FrozenOrbItemLink()
		if IsModifiedClick and IsModifiedClick("CHATLINK") and HandleModifiedItemClick then
			HandleModifiedItemClick(tipLink)
			return
		end
		ToggleFrozenOrb(host)
	end)

	row:SetScript("OnEnter", function()
		if host.hl then host.hl:Show() end
		if T and T.Tooltip then
			local desc = entry and entry.desc
			T.Tooltip(row, "Auto-greed on Frozen Orb", desc)
		end
	end)
	row:SetScript("OnLeave", function()
		if host.hl then host.hl:Hide() end
		if T and T.HideTooltip then T.HideTooltip() else GameTooltip:Hide() end
	end)
	row:SetScript("OnClick", function() ToggleFrozenOrb(host) end)

	ES.RefreshFrozenOrbToggle(host, adapter, entry)
end

function ES.UnmountFrozenOrbToggle(host)
	if not host then return end
	if host.row then host.row:Hide() end
	if frozenOrbHost == host then frozenOrbHost = nil end
	host.adapter = nil
	host.entry = nil
	host.disabled = nil
end

function ES.RefreshFrozenOrbToggle(host, adapter, entry)
	if not host or not host._mloOrb then return end
	if host.entry and host.entry.key and host.entry.key ~= "AutoGreedFrozenOrb" then return end
	if entry and entry.key and entry.key ~= "AutoGreedFrozenOrb" then return end
	host.adapter = adapter or host.adapter
	host.entry = entry or host.entry
	frozenOrbHost = host
	if host.row then host.row:Show() end
	QueryFrozenOrb()
	local on = false
	if host.adapter and host.adapter.Get then
		on = host.adapter:Get("AutoGreedFrozenOrb") and true or false
	end
	if host.switch and host.switch.SetChecked then host.switch:SetChecked(on) end
	if host.icon and host.icon.SetTexture then host.icon:SetTexture(ES.FrozenOrbIcon()) end
	if host.link and host.link.SetText then host.link:SetText(ES.FrozenOrbItemLink()) end
	local lw = 80
	if host.link and host.link.GetStringWidth then
		lw = (host.link:GetStringWidth() or 70) + 4
	end
	if host.item then host.item:SetWidth(16 + 3 + lw) end
	local disabled = false
	if host.adapter and host.adapter.IsEnabled then
		disabled = not host.adapter:IsEnabled()
	end
	host.disabled = disabled
	host:SetAlpha(disabled and 0.45 or 1)
	if host.row and host.row.EnableMouse then host.row:EnableMouse(not disabled) end
	if host.item and host.item.EnableMouse then host.item:EnableMouse(true) end
end

function M:Enable()
	QueryFrozenOrb()
end

function M:Disable()
	StopSell()
	CancelRelease()
	wipe(rolled)
	wipe(autoGreedPending)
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
	plug:RegisterEvent("START_LOOT_ROLL", OnStartLootRoll)
	plug:RegisterEvent("CONFIRM_LOOT_ROLL", OnConfirmLootRoll)
	plug:RegisterEvent("CANCEL_LOOT_ROLL", OnCancelLootRoll)
	plug:RegisterEvent("GET_ITEM_INFO_RECEIVED", OnItemInfoReceived)
end

if M.RegisterEvents then ES.AddEventRegistrar(M.RegisterEvents) end
