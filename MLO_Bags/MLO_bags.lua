-- MLO Bags plugin
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local Bags = ns.Bags
if not Bags or not Bags.Search or not Bags.UI or not Bags.Organize or not Bags.Topup then return end

local DESC = "Search bags and bank."
local TOPUP_DESC = "Keep chosen stacks of food, potions, flasks or elixirs in bags filled up by automatically\nmoving items from bank to bags when bank is open."
local T = ns.Theme

local function OrgOff(p)
	return not p:Get("autoOrganize")
end

local function TopupOff(p)
	return not p:Get("topup")
end

local function SortGet(mode)
	return function(p)
		return p:Get("sortBy") == mode
	end
end

local function SortSet(mode)
	return function(p, value)
		if value then
			p:Set("sortBy", mode)
		elseif p:Get("sortBy") == mode then
			p:Set("sortBy", mode)
		end
	end
end

local ORGANIZE_ICON = "Interface\\Buttons\\UI-RotationRight-Button-Up"

local function OrganizeMode()
	return function(p)
		local mode = p:Get("organizeMode")
		if mode ~= "always" then mode = "manual" end
		return mode
	end
end

local function ModeGet(mode)
	return function(p)
		return OrganizeMode()(p) == mode
	end
end

local function ModeSet(mode)
	return function(p, value)
		if value then
			p:Set("organizeMode", mode)
		elseif OrganizeMode()(p) == mode then
			p:Set("organizeMode", mode)
		end
	end
end

local function BagKey(prefix, bag)
	return prefix .. bag
end

local function BagDefaultOn(prefix)
	return prefix == "topupBag"
end

local function RefreshBagRow(host, adapter, prefix)
	if not host or not host.bagBtns or not adapter then return end
	local bag
	for bag = 0, 4 do
		local btn = host.bagBtns[bag]
		if btn and btn.switch then
			local value = adapter:Get(BagKey(prefix, bag))
			if value == nil then value = BagDefaultOn(prefix) end
			btn.switch:SetChecked(value and true or false)
		end
	end
end

local function SetupBagRow(host, adapter, prefix)
	if not host then return end
	host.bagPrefix = prefix
	host.bagAdapter = adapter
	if not host.bagBtns then
		host.bagBtns = {}
		local bag
		for bag = 4, 0, -1 do
			local cell = CreateFrame("Button", nil, host)
			cell:SetHeight(24)
			cell.switch = ns.Widgets and ns.Widgets.CreateSwitch and ns.Widgets.CreateSwitch(cell)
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
				local ad = host.bagAdapter
				if not ad then return end
				local key = BagKey(host.bagPrefix, bag)
				local value = ad:Get(key)
				if value == nil then value = BagDefaultOn(host.bagPrefix) end
				ad:Set(key, not value)
				RefreshBagRow(host, ad, host.bagPrefix)
			end)
			host.bagBtns[bag] = cell
		end
	end
	local width = host:GetWidth() or 420
	if width < 80 then width = 420 end
	local cellW = math.floor(width / 5)
	local bag
	for bag = 4, 0, -1 do
		local cell = host.bagBtns[bag]
		cell:ClearAllPoints()
		cell:SetWidth(cellW)
		cell:SetPoint("LEFT", host, "LEFT", (4 - bag) * cellW, 0)
		cell:Show()
	end
	RefreshBagRow(host, adapter, prefix)
end

local function BagsTab()
	return {
		{ type = "description", fontSize = "small", label = DESC },
		{ type = "toggle", key = "enabled", label = "Enable enhanced bags",
			desc = "Show a search box on the bags and fade items that do not match the search." },
		{ type = "toggle", key = "autoOrganize", label = "Auto-organize gear in bags",
			desc = "Keep gear sorted in the selected bags. Sorting waits until combat ends." },
		{ type = "description", fontSize = "small", indent = 16, hidden = OrgOff,
			label = "Select bags to organize gear in:" },
		{ type = "custom", height = 24, indent = 16, hidden = OrgOff,
			setup = function(host, adapter) SetupBagRow(host, adapter, "organizeBag") end,
			refresh = function(host, adapter) RefreshBagRow(host, adapter or host.bagAdapter, "organizeBag") end,
			teardown = function(host)
				if not host or not host.bagBtns then return end
				local bag
				for bag = 0, 4 do
					if host.bagBtns[bag] then host.bagBtns[bag]:Hide() end
				end
			end },
		{ type = "description", fontSize = "small", indent = 16, hidden = OrgOff,
			label = "Sort by:" },
		{ type = "toggle", label = "Equipset", width = "half", indent = 16, hidden = OrgOff,
			get = SortGet("equipset"), set = SortSet("equipset") },
		{ type = "toggle", label = "Item type", width = "half", indent = 16, hidden = OrgOff,
			get = SortGet("itemtype"), set = SortSet("itemtype") },
		{ type = "description", fontSize = "small", indent = 16, hidden = OrgOff,
			label = "Organize bags:" },
		{ type = "toggle", label = "Always", width = "half", indent = 16, hidden = OrgOff,
			get = ModeGet("always"), set = ModeSet("always") },
		{ type = "toggle", label = "Manually |T" .. ORGANIZE_ICON .. ":20:20|t", width = "half", indent = 16, hidden = OrgOff,
			get = ModeGet("manual"), set = ModeSet("manual") },
		{ type = "toggle", key = "outlineSimilar", label = "Outline similar items on mouse-over",
			desc = "Show a thin yellow border on similar bag items when the mouse is over a bag item." },
		{ type = "toggle", key = "topup", label = "Bank to Bag top-up", desc = TOPUP_DESC },
		{ type = "description", fontSize = "small", indent = 16, hidden = TopupOff, label = TOPUP_DESC },
		{ type = "custom", height = 372, indent = 16, hidden = TopupOff,
			setup = function(host) if Bags.Topup then Bags.Topup.Mount(host) end end,
			refresh = function() if Bags.Topup then Bags.Topup.RefreshList() end end,
			teardown = function() if Bags.Topup then Bags.Topup.Unmount() end end },
	}
end

local def = {
	id = "bags",
	name = "Bags",
	version = MLO.FeatureVersions and MLO.FeatureVersions.bags or "",
	category = "Interface",
	desc = "Original blizzard bag UI enhanced with search filtering & options to organize inventory.",
	icon = "Interface\\Icons\\INV_Misc_Bag_10",
	defaultEnabled = false,
	defaults = {
		enabled = true,
		autoOrganize = false,
		organizeBag0 = false,
		organizeBag1 = false,
		organizeBag2 = false,
		organizeBag3 = false,
		organizeBag4 = false,
		sortBy = "itemtype",
		organizeMode = "manual",
		topup = false,
		topupItems = {},
		topupBag0 = true,
		topupBag1 = true,
		topupBag2 = true,
		topupBag3 = true,
		topupBag4 = true,
		outlineSimilar = true,
	},
	settings = {},
	settingsTabs = {
		{ id = "bags", label = "#", settings = BagsTab },
	},
}

function def:OnInitialize()
	Bags.UI.Bind(self)
	Bags.Organize.Bind(self)
	Bags.Topup.Bind(self)
end

local function ApplyBagDefaultsOff(P)
	local db = P and P.db
	if type(db) ~= "table" or db.organizeBagsOffDefault then return end
	db.organizeBag0 = false
	db.organizeBag1 = false
	db.organizeBag2 = false
	db.organizeBag3 = false
	db.organizeBag4 = false
	db.organizeBagsOffDefault = true
end

function def:OnEnable()
	Bags.UI.Bind(self)
	Bags.Organize.Bind(self)
	Bags.Topup.Bind(self)
	ApplyBagDefaultsOff(self)
	self:RegisterEvent("BAG_UPDATE")
	self:RegisterEvent("BANKFRAME_OPENED")
	self:RegisterEvent("BANKFRAME_CLOSED")
	self:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
	self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	self:RegisterEvent("EQUIPMENT_SETS_CHANGED")
	self:RegisterEvent("PLAYER_REGEN_DISABLED")
	self:RegisterEvent("PLAYER_REGEN_ENABLED")
	self:RegisterEvent("ITEM_LOCK_CHANGED")
	Bags.UI.Start()
	Bags.Organize.Start()
	Bags.Topup.Start()
end

function def:OnDisable()
	Bags.Topup.Stop()
	Bags.Organize.Stop()
	Bags.UI.Stop()
end

function def:OnSettingChanged()
	Bags.UI.OnSettingChanged()
	Bags.Organize.OnSettingChanged()
	Bags.Topup.OnSettingChanged()
end

function def:OnProfileChanged()
	Bags.UI.Bind(self)
	Bags.Organize.Bind(self)
	Bags.Topup.Bind(self)
	if self:IsRunning() then
		Bags.UI.OnSettingChanged()
		Bags.Organize.OnSettingChanged()
		Bags.Topup.OnSettingChanged()
	end
end

function def:BAG_UPDATE()
	Bags.UI.OnBagUpdate()
	Bags.Organize.OnBagUpdate()
	Bags.Topup.OnBagUpdate()
end

function def:BANKFRAME_OPENED()
	Bags.UI.RefreshLayout()
	Bags.Topup.OnBankChanged(true)
end

function def:BANKFRAME_CLOSED()
	Bags.UI.RefreshLayout()
	Bags.Organize.Request()
	Bags.Topup.OnBankChanged(false)
end

function def:PLAYERBANKSLOTS_CHANGED()
	Bags.UI.OnBagUpdate()
	Bags.Topup.OnBagUpdate()
end

function def:GET_ITEM_INFO_RECEIVED(_, itemId)
	Bags.UI.OnItemInfo(itemId)
	Bags.Organize.OnItemInfo()
	Bags.Topup.OnItemInfo()
end

function def:EQUIPMENT_SETS_CHANGED()
	Bags.UI.OnSetsChanged()
	Bags.Organize.OnSetsChanged()
	Bags.UI.ApplyHover()
end

function def:PLAYER_REGEN_DISABLED()
	Bags.UI.OnCombatStart()
	Bags.Organize.OnCombatStart()
	Bags.Topup.OnCombatStart()
end

function def:PLAYER_REGEN_ENABLED()
	Bags.UI.OnCombatEnd()
	Bags.Organize.OnCombatEnd()
	Bags.Topup.OnCombatEnd()
end

function def:ITEM_LOCK_CHANGED()
	Bags.Organize.OnLockChanged()
	Bags.Topup.OnLockChanged()
end

if _G.MLO and _G.MLO.RegisterPlugin then
	_G.MLO:RegisterPlugin(def)
end
