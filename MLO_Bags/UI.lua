-- MLO Bags - search box, fade, bag/bank hooks
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end

local Bags = ns.Bags or {}
ns.Bags = Bags
local Search = Bags.Search
local UI = {}
Bags.UI = UI

local type, tonumber = type, tonumber
local FADE = 0.5
local MAX_LETTERS = 40
local SEARCH_HEIGHT = 18
local SEARCH_FONT = "Fonts\\FRIZQT__.TTF"
local SEARCH_FONT_SIZE = 12

local plugin
local searchBox, placeholder, searchHint, refreshFrame, clearBtn, organizeBtn
local searchInsetRight
local hiddenTitle
local ORGANIZE_ICON = "Interface\\Buttons\\UI-RotationRight-Button-Up"
local ORGANIZE_SIZE = 22
local hooksInstalled = false
local started = false
local suppressText = false
local shiftBActive = false
local shiftBText = nil
local borderOverlays = setmetatable({}, { __mode = "k" })
local solidBorders = setmetatable({}, { __mode = "k" })
local hoverBorders = setmetatable({}, { __mode = "k" })
local hoverHooked = setmetatable({}, { __mode = "k" })
local hoverBag, hoverSlot, hoverId, hoverLink
local ShowAllBags
local ApplyHover
local combatHold = false
local refreshWait = 0
local sliceButtons
local sliceIndex = 1
local SETTLE = 0.12
local SLICE = 28

local function InCombat()
	local lock = _G.InCombatLockdown
	if type(lock) == "function" and lock() then return true end
	local affect = _G.UnitAffectingCombat
	if type(affect) == "function" and affect("player") then return true end
	return false
end

local function NumBagSlots()
	return tonumber(_G.NUM_BAG_SLOTS) or 4
end

local function NumBankBags()
	return tonumber(_G.NUM_BANKBAGSLOTS) or 7
end

local function NumBankSlots()
	return tonumber(_G.NUM_BANKGENERIC_SLOTS) or 28
end

local function BankId()
	return tonumber(_G.BANK_CONTAINER) or -1
end

local function KeyringId()
	return tonumber(_G.KEYRING_CONTAINER) or -2
end

local function NumContainerFrames()
	return tonumber(_G.NUM_CONTAINER_FRAMES) or 13
end

local function EnhancedOn()
	if not started or not plugin or not plugin.IsRunning or not plugin:IsRunning() then
		return false
	end
	if plugin.Get and plugin:Get("enabled") == false then
		return false
	end
	return true
end

local function BankOpen()
	local bank = _G.BankFrame
	return bank and bank.IsShown and bank:IsShown() and true or false
end

local function ContainerFrameByBag(bagId)
	local i
	for i = 1, NumContainerFrames() do
		local frame = _G["ContainerFrame" .. i]
		if frame and frame.GetID and frame:GetID() == bagId then
			return frame
		end
	end
	return nil
end

local function ShownContainer(bagId)
	local frame = ContainerFrameByBag(bagId)
	if frame and frame.IsShown and frame:IsShown() then
		return frame
	end
	return nil
end

local function IsPlayerBag(bagId)
	return bagId == 0 or (bagId >= 1 and bagId <= NumBagSlots())
end

local function IsBankBag(bagId)
	local first = NumBagSlots() + 1
	local last = NumBagSlots() + NumBankBags()
	return bagId >= first and bagId <= last
end

local function AnyFilteredOpen()
	if BankOpen() then return true end
	local bag
	for bag = 0, NumBagSlots() do
		if ShownContainer(bag) then return true end
	end
	return false
end

local function FindHost()
	local backpack = ShownContainer(0)
	if backpack then return backpack, "backpack" end
	local bag
	for bag = 1, NumBagSlots() do
		local frame = ShownContainer(bag)
		if frame then return frame, "bag" end
	end
	if BankOpen() then return _G.BankFrame, "bank" end
	return nil, nil
end

local function ForEachItemButton(callback)
	local bag, slot, frame, size
	for bag = 0, NumBagSlots() do
		frame = ShownContainer(bag)
		if frame then
			size = tonumber(frame.size) or (GetContainerNumSlots and GetContainerNumSlots(bag)) or 0
			for slot = 1, size do
				local btn = _G[frame:GetName() .. "Item" .. slot]
				if btn then callback(btn, bag, btn.GetID and btn:GetID() or slot) end
			end
		end
	end
	if BankOpen() then
		for slot = 1, NumBankSlots() do
			local btn = _G["BankFrameItem" .. slot]
			if btn then callback(btn, BankId(), slot) end
		end
		local lastBankBag = NumBagSlots() + NumBankBags()
		for bag = NumBagSlots() + 1, lastBankBag do
			frame = ShownContainer(bag)
			if frame then
				size = tonumber(frame.size) or (GetContainerNumSlots and GetContainerNumSlots(bag)) or 0
				for slot = 1, size do
					local btn = _G[frame:GetName() .. "Item" .. slot]
					if btn then callback(btn, bag, btn.GetID and btn:GetID() or slot) end
				end
			end
		end
	end
end

local function ForEachExistingButton(callback)
	local i, slot, frame, bag
	for i = 1, NumContainerFrames() do
		frame = _G["ContainerFrame" .. i]
		if frame and frame.GetName then
			bag = frame.GetID and frame:GetID()
			if bag ~= KeyringId() then
				for slot = 1, 36 do
					local btn = _G[frame:GetName() .. "Item" .. slot]
					if btn then callback(btn, bag, btn.GetID and btn:GetID() or slot) end
				end
			end
		end
	end
	for slot = 1, NumBankSlots() do
		local btn = _G["BankFrameItem" .. slot]
		if btn then callback(btn, BankId(), slot) end
	end
end

local function EnsureBorder(btn)
	local tex = borderOverlays[btn]
	if tex then return tex end
	if not btn.CreateTexture then return nil end
	tex = btn:CreateTexture(nil, "OVERLAY")
	tex:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	tex:SetBlendMode("ADD")
	tex:SetWidth(62)
	tex:SetHeight(62)
	tex:SetPoint("CENTER", btn, "CENTER", 0, 0)
	tex:Hide()
	borderOverlays[btn] = tex
	return tex
end

local function MakeSolidLine(btn)
	local tex = btn:CreateTexture(nil, "OVERLAY")
	tex:SetTexture("Interface\\Buttons\\WHITE8X8")
	if tex.SetBlendMode then tex:SetBlendMode("BLEND") end
	tex:Hide()
	return tex
end

local function EnsureSolidBorder(btn)
	local sides = solidBorders[btn]
	if sides then return sides end
	if not btn.CreateTexture then return nil end
	local top = MakeSolidLine(btn)
	top:SetHeight(1)
	top:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
	top:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
	local bottom = MakeSolidLine(btn)
	bottom:SetHeight(1)
	bottom:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
	bottom:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
	local left = MakeSolidLine(btn)
	left:SetWidth(1)
	left:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, -1)
	left:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 1)
	local right = MakeSolidLine(btn)
	right:SetWidth(1)
	right:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, -1)
	right:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 1)
	sides = { top, bottom, left, right }
	solidBorders[btn] = sides
	return sides
end

local function HideGlow(btn)
	local tex = borderOverlays[btn]
	if tex then tex:Hide() end
end

local function HideSolid(btn)
	local sides = solidBorders[btn]
	if not sides then return end
	local i
	for i = 1, #sides do
		sides[i]:Hide()
	end
end

local function SetBorder(btn, r, g, b, style)
	if not r or not g or not b then
		HideGlow(btn)
		HideSolid(btn)
		return
	end
	if style == "solid" then
		HideGlow(btn)
		local sides = EnsureSolidBorder(btn)
		if not sides then return end
		local i
		for i = 1, #sides do
			sides[i]:SetVertexColor(r, g, b)
			sides[i]:Show()
		end
		return
	end
	HideSolid(btn)
	local tex = EnsureBorder(btn)
	if not tex then return end
	tex:SetVertexColor(r, g, b)
	tex:Show()
end

local function MakeHoverLine(btn)
	local tex = btn:CreateTexture(nil, "OVERLAY")
	tex:SetTexture("Interface\\Buttons\\WHITE8X8")
	if tex.SetBlendMode then tex:SetBlendMode("BLEND") end
	tex:Hide()
	return tex
end

local function EnsureHoverBorder(btn)
	local sides = hoverBorders[btn]
	if sides then return sides end
	if not btn.CreateTexture then return nil end
	local top = MakeHoverLine(btn)
	top:SetHeight(1)
	top:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
	top:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
	local bottom = MakeHoverLine(btn)
	bottom:SetHeight(1)
	bottom:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
	bottom:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
	local left = MakeHoverLine(btn)
	left:SetWidth(1)
	left:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, -1)
	left:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 1)
	local right = MakeHoverLine(btn)
	right:SetWidth(1)
	right:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, -1)
	right:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 1)
	sides = { top, bottom, left, right }
	hoverBorders[btn] = sides
	return sides
end

local function SetHoverBorder(btn, on)
	if not on then
		local sides = hoverBorders[btn]
		if not sides then return end
		local i
		for i = 1, #sides do sides[i]:Hide() end
		return
	end
	local sides = EnsureHoverBorder(btn)
	if not sides then return end
	local i
	for i = 1, #sides do
		sides[i]:SetVertexColor(1, 1, 0)
		sides[i]:Show()
	end
end

local function ClearHoverBorders()
	ForEachExistingButton(function(btn)
		SetHoverBorder(btn, false)
	end)
end

local function ButtonItem(btn, bag, slot)
	local getLink = _G.GetContainerItemLink
	local link = type(getLink) == "function" and getLink(bag, slot) or nil
	if type(link) ~= "string" or link == "" then return nil, nil end
	local id = link:match("item:(%d+)")
	return id and tonumber(id) or nil, link
end

ApplyHover = function()
	if InCombat() then
		combatHold = true
		return
	end
	ClearHoverBorders()
	local org = Bags.Organize
	if not hoverId or not org or not org.HoverActive or not org.HoverActive() then
		return
	end
	ForEachItemButton(function(btn, bag, slot)
		local itemId, link = ButtonItem(btn, bag, slot)
		if itemId and org.HoverMatch(hoverId, hoverLink, itemId, link) then
			SetHoverBorder(btn, true)
		end
	end)
end

local function HoverButtonIds(btn)
	if not btn then return nil, nil end
	local slot = btn.GetID and btn:GetID()
	local parent = btn.GetParent and btn:GetParent()
	local bag = parent and parent.GetID and parent:GetID()
	if parent == _G.BankFrame or (btn.GetName and btn:GetName() and btn:GetName():find("^BankFrameItem")) then
		bag = BankId()
	end
	return bag, slot
end

local function OnItemEnter(btn)
	local bag, slot = HoverButtonIds(btn)
	if not bag or not slot then return end
	local itemId, link = ButtonItem(btn, bag, slot)
	hoverBag, hoverSlot, hoverId, hoverLink = bag, slot, itemId, link
	ApplyHover()
end

local function OnItemLeave()
	hoverBag, hoverSlot, hoverId, hoverLink = nil, nil, nil, nil
	ClearHoverBorders()
end

local function EnsureHoverHook(btn)
	if not btn or hoverHooked[btn] or not btn.HookScript then return end
	hoverHooked[btn] = true
	btn:HookScript("OnEnter", OnItemEnter)
	btn:HookScript("OnLeave", OnItemLeave)
end

local function RestoreAll()
	ForEachExistingButton(function(btn)
		if btn.SetAlpha then btn:SetAlpha(1) end
		SetBorder(btn, nil)
		SetHoverBorder(btn, false)
	end)
end

local function ApplyButton(btn, bag, slot)
	if not btn or not btn.SetAlpha then return end
	if not EnhancedOn() or not Search or not Search.IsActive() then
		btn:SetAlpha(1)
		SetBorder(btn, nil)
		return
	end
	if Search.SlotShouldFade(bag, slot) then
		btn:SetAlpha(FADE)
		SetBorder(btn, nil)
	else
		btn:SetAlpha(1)
		local r, g, b, style = Search.SlotBorderColor(bag, slot)
		SetBorder(btn, r, g, b, style)
	end
end

local function ResetSlice()
	sliceButtons = nil
	sliceIndex = 1
end

local function CollectSliceButtons()
	local list = {}
	ForEachItemButton(function(btn, bag, slot)
		list[#list + 1] = { btn, bag, slot }
	end)
	return list
end

local function ApplyFilterSlice()
	if InCombat() then
		combatHold = true
		ResetSlice()
		return true
	end
	if not sliceButtons then
		sliceButtons = CollectSliceButtons()
		sliceIndex = 1
	end
	local n = 0
	local active = EnhancedOn() and Search and Search.IsActive()
	while sliceButtons[sliceIndex] and n < SLICE do
		local entry = sliceButtons[sliceIndex]
		local btn, bag, slot = entry[1], entry[2], entry[3]
		EnsureHoverHook(btn)
		if active then
			ApplyButton(btn, bag, slot)
		elseif btn.SetAlpha then
			btn:SetAlpha(1)
			SetBorder(btn, nil)
		end
		sliceIndex = sliceIndex + 1
		n = n + 1
	end
	if sliceButtons[sliceIndex] then return false end
	ResetSlice()
	ApplyHover()
	return true
end

local function ScheduleRefresh(settle)
	if InCombat() then
		combatHold = true
		if refreshFrame then refreshFrame:Hide() end
		return
	end
	if settle then
		if refreshWait < SETTLE then refreshWait = SETTLE end
		ResetSlice()
	else
		refreshWait = 0
	end
	if refreshFrame then refreshFrame:Show() end
end

local function ApplySearchInsets()
	if not searchBox or not searchBox.SetTextInsets then return end
	local text = searchBox.GetText and searchBox:GetText() or ""
	local right = 4
	if text ~= "" then right = 16 end
	if searchInsetRight == right then return end
	searchInsetRight = right
	local pos = searchBox.GetCursorPosition and searchBox:GetCursorPosition()
	searchBox:SetTextInsets(6, right, 2, 2)
	if pos and searchBox.SetCursorPosition then searchBox:SetCursorPosition(pos) end
end

local function HideSearch()
	if searchBox then searchBox:Hide() end
	if searchHint then searchHint:Hide() end
	if placeholder then placeholder:Hide() end
	if clearBtn then clearBtn:Hide() end
end

local function PlaceSearchHint()
	if not searchHint or not searchBox then return end
	local host = searchBox.GetParent and searchBox:GetParent()
	if host then searchHint:SetParent(host) end
	searchHint:ClearAllPoints()
	searchHint:SetAllPoints(searchBox)
	if searchBox.GetFrameLevel and searchHint.SetFrameLevel then
		searchHint:SetFrameLevel((searchBox:GetFrameLevel() or 1) + 1)
	end
	if searchBox.IsShown and searchBox:IsShown() then
		searchHint:Show()
	else
		searchHint:Hide()
	end
end

local function UpdateClearButton()
	if not searchBox or not clearBtn then return end
	local text = searchBox.GetText and searchBox:GetText() or ""
	if text ~= "" then
		clearBtn:Show()
	else
		clearBtn:Hide()
	end
	ApplySearchInsets()
end

local function UpdatePlaceholder()
	if not searchBox or not placeholder then return end
	local text = searchBox.GetText and searchBox:GetText() or ""
	if text == "" and not searchBox.hasFocus then
		placeholder:SetText("Search")
		placeholder:Show()
	else
		placeholder:SetText("")
		placeholder:Hide()
	end
	UpdateClearButton()
end

local function ReadQuery()
	if not searchBox or not searchBox.GetText then return "" end
	return searchBox:GetText() or ""
end

local function ApplyQueryFromBox()
	if Search then Search.SetQuery(ReadQuery()) end
	UpdatePlaceholder()
	ScheduleRefresh()
end

local function ShiftDown()
	local fn = _G.IsShiftKeyDown
	return type(fn) == "function" and fn() and true or false
end

local function CtrlDown()
	local fn = _G.IsControlKeyDown
	return type(fn) == "function" and fn() and true or false
end

local function AltDown()
	local fn = _G.IsAltKeyDown
	return type(fn) == "function" and fn() and true or false
end

local function IsShiftBKey(key)
	return key == "B" or key == "b"
end

local function BeginShiftB(box)
	if shiftBActive then return end
	if not EnhancedOn() then return end
	if not ShiftDown() or CtrlDown() or AltDown() then return end
	shiftBActive = true
	shiftBText = box and box.GetText and (box:GetText() or "") or ""
	ShowAllBags()
end

local function FinishShiftB(box)
	if not shiftBActive then return false end
	shiftBActive = false
	local saved = shiftBText or ""
	shiftBText = nil
	if box and box.GetText and box.SetText and (box:GetText() or "") ~= saved then
		suppressText = true
		box:SetText(saved)
		if box.SetCursorPosition then box:SetCursorPosition(#saved) end
		suppressText = false
	end
	return true
end

ShowAllBags = function()
	if not EnhancedOn() then return end
	local isOpen = _G.IsBagOpen
	local openBag = _G.OpenBag
	local openBackpack = _G.OpenBackpack
	local slots = _G.GetContainerNumSlots
	local function BagOpen(bag)
		if type(isOpen) == "function" then
			return isOpen(bag) and true or false
		end
		return ShownContainer(bag) ~= nil
	end
	if not BagOpen(0) then
		if type(openBackpack) == "function" then
			openBackpack()
		elseif type(openBag) == "function" then
			openBag(0)
		end
	end
	local bag
	for bag = 1, NumBagSlots() do
		if not BagOpen(bag) then
			local n = type(slots) == "function" and (tonumber(slots(bag)) or 0) or 0
			if n > 0 and type(openBag) == "function" then
				openBag(bag)
			end
		end
	end
	if BankOpen() then
		local first = NumBagSlots() + 1
		local last = NumBagSlots() + NumBankBags()
		for bag = first, last do
			if not BagOpen(bag) then
				local n = type(slots) == "function" and (tonumber(slots(bag)) or 0) or 0
				if n > 0 and type(openBag) == "function" then
					openBag(bag)
				end
			end
		end
	end
	UI.RefreshLayout()
end

function UI.ShowAllBags()
	ShowAllBags()
end

local function ClearSearch(blur)
	suppressText = true
	if searchBox then
		if searchBox.SetText then searchBox:SetText("") end
		if blur and searchBox.ClearFocus then searchBox:ClearFocus() end
	end
	suppressText = false
	if Search then Search.Reset() end
	UpdatePlaceholder()
	ScheduleRefresh()
end

local function ManualOrganizeOn()
	if not started or not plugin or not plugin.IsRunning or not plugin:IsRunning() then
		return false
	end
	if not plugin.Get or not plugin:Get("autoOrganize") then return false end
	return plugin:Get("organizeMode") ~= "always"
end

local function RestoreBagTitle()
	if hiddenTitle and hiddenTitle.Show then hiddenTitle:Show() end
	hiddenTitle = nil
end

local function BagTitle(host, kind)
	if kind == "bank" then
		return _G.BankFrameTitleText
	end
	local name = host and host.GetName and host:GetName()
	if not name then return nil end
	return _G[name .. "Name"]
end

local function BagClose(host, kind)
	if kind == "bank" then
		return _G.BankCloseButton or _G.BankFrameCloseButton or (host and host.CloseButton)
	end
	local name = host and host.GetName and host:GetName()
	if not name then return nil end
	return _G[name .. "CloseButton"]
end

local function TitleTextWidth(title)
	if not title then return 0 end
	if title.GetStringWidth then
		local w = tonumber(title:GetStringWidth())
		if w and w > 0 then return w end
	end
	if title.GetText then
		return #(title:GetText() or "") * 6
	end
	return 0
end

local function TitleBoxWidth(title)
	if title and title.GetWidth then
		local w = tonumber(title:GetWidth())
		if w and w > 0 then return w end
	end
	return 112
end

local function CenteredTextEnd(title)
	local tw = TitleTextWidth(title)
	local box = TitleBoxWidth(title)
	if box > tw then
		return math.floor((box + tw) / 2)
	end
	return box
end

local function IconFitsAfterTitle(title, close, kind)
	if not title then return false end
	if kind == "bank" then
		if title.GetRight and close and close.GetLeft then
			local right = title:GetRight()
			local left = close:GetLeft()
			if right and left then
				return (right + 4 + ORGANIZE_SIZE) <= left
			end
		end
		return true
	end
	-- Bag names use GameFontHighlight, which is center-justified in the 112px title box.
	return (CenteredTextEnd(title) + 4 + ORGANIZE_SIZE) <= TitleBoxWidth(title)
end

local function EnsureOrganizeButton()
	if organizeBtn then return organizeBtn end
	local b = CreateFrame("Button", "MLO_BagsOrganizeButton", UIParent)
	b:SetWidth(ORGANIZE_SIZE)
	b:SetHeight(ORGANIZE_SIZE)
	b:SetNormalTexture(ORGANIZE_ICON)
	b:SetPushedTexture(ORGANIZE_ICON)
	if b.GetNormalTexture and b:GetNormalTexture() and b:GetNormalTexture().SetTexCoord then
		b:GetNormalTexture():SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	if b.GetPushedTexture and b:GetPushedTexture() and b:GetPushedTexture().SetTexCoord then
		b:GetPushedTexture():SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
	b:SetScript("OnClick", function()
		local org = Bags.Organize
		if org and org.RunNow then org.RunNow() end
	end)
	b:SetScript("OnEnter", function(self)
		if not _G.GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Organize bags")
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		if _G.GameTooltip then GameTooltip:Hide() end
	end)
	b:Hide()
	organizeBtn = b
	return b
end

local function PlaceOrganize(host, kind, title)
	if not organizeBtn or not host then return end
	organizeBtn:SetParent(host)
	organizeBtn:ClearAllPoints()
	organizeBtn:SetWidth(ORGANIZE_SIZE)
	organizeBtn:SetHeight(ORGANIZE_SIZE)
	local close = BagClose(host, kind)
	if close then
		organizeBtn:SetPoint("RIGHT", close, "LEFT", -1, -1)
	elseif title and title.IsShown and title:IsShown() then
		organizeBtn:SetPoint("LEFT", title, "LEFT", CenteredTextEnd(title) + 6, 0)
	elseif title then
		organizeBtn:SetPoint("RIGHT", host, "TOPRIGHT", -34, -5)
	elseif kind == "bank" then
		organizeBtn:SetPoint("TOPRIGHT", host, "TOPRIGHT", -56, -9)
	else
		organizeBtn:SetPoint("TOPRIGHT", host, "TOPRIGHT", -34, -5)
	end
	if host.GetFrameLevel and organizeBtn.SetFrameLevel then
		organizeBtn:SetFrameLevel((host:GetFrameLevel() or 1) + 8)
	end
end

local function UpdateOrganizeButton()
	if not ManualOrganizeOn() or not AnyFilteredOpen() then
		if organizeBtn then organizeBtn:Hide() end
		RestoreBagTitle()
		return
	end
	local host, kind = FindHost()
	if not host then
		if organizeBtn then organizeBtn:Hide() end
		RestoreBagTitle()
		return
	end
	EnsureOrganizeButton()
	RestoreBagTitle()
	local title = BagTitle(host, kind)
	local close = BagClose(host, kind)
	if title and not IconFitsAfterTitle(title, close, kind) and title.Hide then
		title:Hide()
		hiddenTitle = title
	end
	PlaceOrganize(host, kind, title)
	organizeBtn:Show()
end

local function EnsureRefreshFrame()
	if refreshFrame then return end
	refreshFrame = CreateFrame("Frame")
	refreshFrame:Hide()
	refreshFrame:SetScript("OnUpdate", function(self, elapsed)
		if InCombat() then
			combatHold = true
			self:Hide()
			return
		end
		if refreshWait > 0 then
			refreshWait = refreshWait - (tonumber(elapsed) or 0)
			if refreshWait > 0 then return end
			refreshWait = 0
		end
		if ApplyFilterSlice() then self:Hide() end
	end)
end

local function PlaceSearch(host, kind)
	if not searchBox or not host then return end
	searchBox:SetParent(host)
	searchBox:ClearAllPoints()
	if kind == "backpack" then
		searchBox:SetPoint("TOPLEFT", host, "TOPLEFT", 50, -27)
		searchBox:SetWidth(122)
	elseif kind == "bank" then
		searchBox:SetPoint("TOP", host, "TOP", 20, -36)
		searchBox:SetWidth(170)
	else
		searchBox:SetPoint("TOP", host, "TOP", 6, -22)
		searchBox:SetWidth(140)
	end
	searchBox:SetHeight(SEARCH_HEIGHT)
	if host.GetFrameLevel and searchBox.SetFrameLevel then
		searchBox:SetFrameLevel((host:GetFrameLevel() or 1) + 6)
	end
	ApplySearchInsets()
	PlaceSearchHint()
end

local function EnsureSearch()
	if searchBox then return searchBox end
	EnsureRefreshFrame()
	local e = CreateFrame("EditBox", "MLO_BagsSearchBox", UIParent)
	e:SetAutoFocus(false)
	e:SetMaxLetters(MAX_LETTERS)
	e:SetHeight(SEARCH_HEIGHT)
	e:SetWidth(152)
	e:EnableMouse(true)
	if e.SetFont then
		e:SetFont(_G.STANDARD_TEXT_FONT or SEARCH_FONT, SEARCH_FONT_SIZE, "")
	elseif e.SetFontObject and GameFontHighlightSmall then
		e:SetFontObject(GameFontHighlightSmall)
	end
	if e.SetTextInsets then e:SetTextInsets(6, 4, 2, 2) end
	searchInsetRight = 4
	if e.SetBackdrop then
		e:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 8,
			edgeSize = 8,
			insets = { left = 2, right = 2, top = 2, bottom = 2 },
		})
		e:SetBackdropColor(0, 0, 0, 0.65)
		e:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.9)
	end
	searchHint = CreateFrame("Frame", "MLO_BagsSearchHint", UIParent)
	searchHint:EnableMouse(false)
	searchHint:Hide()
	placeholder = searchHint:CreateFontString(nil, "OVERLAY")
	placeholder:SetPoint("LEFT", searchHint, "LEFT", 6, 0)
	if placeholder.SetFont then
		placeholder:SetFont(_G.STANDARD_TEXT_FONT or SEARCH_FONT, SEARCH_FONT_SIZE, "")
	elseif placeholder.SetFontObject and GameFontDisableSmall then
		placeholder:SetFontObject(GameFontDisableSmall)
	end
	placeholder:SetText("Search")
	if placeholder.SetTextColor then placeholder:SetTextColor(0.6, 0.6, 0.6) end
	clearBtn = CreateFrame("Button", "MLO_BagsSearchClear", e)
	clearBtn:SetWidth(12)
	clearBtn:SetHeight(12)
	clearBtn:SetPoint("RIGHT", e, "RIGHT", -3, 0)
	clearBtn:SetNormalTexture("Interface\\Buttons\\UI-Panel-CloseButton-Up")
	clearBtn:SetPushedTexture("Interface\\Buttons\\UI-Panel-CloseButton-Down")
	clearBtn:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight")
	clearBtn:SetScript("OnClick", function()
		ClearSearch(false)
	end)
	clearBtn:Hide()
	e:SetScript("OnTextChanged", function(self)
		if FinishShiftB(self) then return end
		if suppressText then return end
		ApplyQueryFromBox()
	end)
	e:SetScript("OnEscapePressed", function(self)
		ClearSearch(true)
	end)
	e:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)
	e:SetScript("OnEditFocusGained", function(self)
		self.hasFocus = true
		UpdatePlaceholder()
		ApplySearchInsets()
	end)
	e:SetScript("OnEditFocusLost", function(self)
		self.hasFocus = false
		FinishShiftB(self)
		UpdatePlaceholder()
	end)
	if not e.HasScript or e:HasScript("OnKeyDown") then
		e:SetScript("OnKeyDown", function(self, key)
			if IsShiftBKey(key) then BeginShiftB(self) end
		end)
	end
	if not e.HasScript or e:HasScript("OnChar") then
		e:SetScript("OnChar", function(self, ch)
			if IsShiftBKey(ch) then BeginShiftB(self) end
		end)
	end
	if not e.HasScript or e:HasScript("OnKeyUp") then
		e:SetScript("OnKeyUp", function(self, key)
			if IsShiftBKey(key) then FinishShiftB(self) end
		end)
	end
	e:Hide()
	searchBox = e
	UpdatePlaceholder()
	return e
end

function UI.RefreshLayout()
	if InCombat() then
		combatHold = true
	end
	if not EnhancedOn() then
		HideSearch()
		if not InCombat() then RestoreAll() end
		UpdateOrganizeButton()
		return
	end
	if not AnyFilteredOpen() then
		ClearSearch(true)
		HideSearch()
		if not InCombat() then RestoreAll() end
		UpdateOrganizeButton()
		return
	end
	local host, kind = FindHost()
	if not host then
		HideSearch()
		UpdateOrganizeButton()
		return
	end
	EnsureSearch()
	PlaceSearch(host, kind)
	searchBox:Show()
	PlaceSearchHint()
	UpdatePlaceholder()
	ScheduleRefresh()
	UpdateOrganizeButton()
end

local function OnContainerUpdate(frame)
	if not frame or not frame.GetID then return end
	local bag = frame:GetID()
	if bag == KeyringId() then return end
	if not IsPlayerBag(bag) and not IsBankBag(bag) then return end
	if InCombat() then
		combatHold = true
		return
	end
	local size = tonumber(frame.size) or 0
	local slot
	for slot = 1, size do
		local btn = frame.GetName and _G[frame:GetName() .. "Item" .. slot]
		if btn then EnsureHoverHook(btn) end
	end
	ScheduleRefresh(true)
end

local function OnBankButtonUpdate(button)
	if not button then return end
	if button.isBag then return end
	if InCombat() then
		combatHold = true
		return
	end
	EnsureHoverHook(button)
	ScheduleRefresh(true)
end

local function InstallHooks()
	if hooksInstalled then return end
	hooksInstalled = true
	if type(_G.hooksecurefunc) ~= "function" then return end
	if type(_G.ContainerFrame_Update) == "function" then
		hooksecurefunc("ContainerFrame_Update", OnContainerUpdate)
	end
	if type(_G.BankFrameItemButton_Update) == "function" then
		hooksecurefunc("BankFrameItemButton_Update", OnBankButtonUpdate)
	end
	if type(_G.ContainerFrame_OnShow) == "function" then
		hooksecurefunc("ContainerFrame_OnShow", function()
			UI.RefreshLayout()
		end)
	end
	if type(_G.ContainerFrame_OnHide) == "function" then
		hooksecurefunc("ContainerFrame_OnHide", function()
			UI.RefreshLayout()
		end)
	end
	local bank = _G.BankFrame
	if bank and bank.HookScript then
		bank:HookScript("OnShow", function()
			UI.RefreshLayout()
		end)
		bank:HookScript("OnHide", function()
			UI.RefreshLayout()
		end)
	end
end

function UI.Bind(P)
	plugin = P
end

function UI.Start()
	started = true
	EnsureRefreshFrame()
	InstallHooks()
	if Search then Search.RebuildSets() end
	UI.RefreshLayout()
	ForEachItemButton(EnsureHoverHook)
	ApplyHover()
end

function UI.Stop()
	started = false
	combatHold = false
	refreshWait = 0
	ResetSlice()
	if refreshFrame then refreshFrame:Hide() end
	ClearSearch(true)
	HideSearch()
	if organizeBtn then organizeBtn:Hide() end
	RestoreBagTitle()
	RestoreAll()
end

function UI.OnCombatStart()
	combatHold = true
	refreshWait = 0
	ResetSlice()
	if refreshFrame then refreshFrame:Hide() end
end

function UI.OnCombatEnd()
	if not started then return end
	combatHold = false
	ScheduleRefresh(true)
end

function UI.OnSettingChanged()
	if not started then return end
	if InCombat() then
		combatHold = true
		return
	end
	if not EnhancedOn() then
		ClearSearch(true)
		HideSearch()
		RestoreAll()
		UpdateOrganizeButton()
		ApplyHover()
		return
	end
	UI.RefreshLayout()
	ApplyHover()
end

function UI.ApplyHover()
	ApplyHover()
end

function UI.OnItemInfo(itemId)
	if Search then Search.InvalidateItem(itemId) end
	if InCombat() then
		combatHold = true
		return
	end
	if EnhancedOn() then
		ScheduleRefresh(true)
	else
		ScheduleRefresh(true)
	end
end

function UI.OnSetsChanged()
	if Search then Search.RebuildSets() end
	if InCombat() then
		combatHold = true
		return
	end
	if EnhancedOn() then ScheduleRefresh() end
end

function UI.OnBagUpdate()
	if InCombat() then
		combatHold = true
		return
	end
	ScheduleRefresh(true)
end
