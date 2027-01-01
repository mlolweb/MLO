-- MLO Extra Settings - Interface enhancements (minimap, tooltip, quest log, flight, extras)
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings
local T = ns.Theme

local M = {}
ES.RegisterModule("Interface", M)

local flightBar
local flightStart
local flightFrom
local flightTo
local flightDur
local flightPos
local taxiTakenAt
local taxiSeen
local taxiHooked
local taxiPoll
local flightEndedAt
local pingHooked
local volHolder

local function P() return ES.Plugin() end

---------------------------------------------------------------------------
-- Minimap
---------------------------------------------------------------------------
-- WotLK default round mask (same as LTP restore)
local MINIMAP_ROUND_MASK = [[Interface\CharacterFrame\TempPortraitAlphaMask]]
local minimapHooks

local function SetMinimapButtonShown(frame, shown)
	if not frame then return end
	if shown then frame:Show() else frame:Hide() end
end

local function RestoreMinimapDefaults()
	if MinimapCluster then MinimapCluster:SetScale(1) end
	if Minimap then
		Minimap:SetScale(1)
		Minimap:SetMaskTexture(MINIMAP_ROUND_MASK)
		Minimap:EnableMouseWheel(false)
		Minimap:SetScript("OnMouseWheel", nil)
	end
	_G.GetMinimapShape = function() return "ROUND" end
	SetMinimapButtonShown(MinimapZoomIn, true)
	SetMinimapButtonShown(MinimapZoomOut, true)
	if MinimapBorderTop then MinimapBorderTop:Show() end
	if MinimapZoneTextButton then
		MinimapZoneTextButton:ClearAllPoints()
		MinimapZoneTextButton:SetPoint("CENTER", MinimapBorderTop, "CENTER", -1, 3)
		MinimapZoneTextButton:Show()
	end
	SetMinimapButtonShown(MiniMapWorldMapButton, true)
	SetMinimapButtonShown(MiniMapTracking, true)
	SetMinimapButtonShown(GameTimeFrame, true)
	if MinimapBorder then MinimapBorder:Show() end
	if MinimapNorthTag then MinimapNorthTag:Show() end
end

local function ApplyMinimap()
	if not ES.Get("MinimapModder") then
		RestoreMinimapDefaults()
		return
	end

	local scale = tonumber(ES.Get("MinimapScale")) or 1
	if MinimapCluster then
		MinimapCluster:SetScale(tonumber(ES.Get("MiniClusterScale")) or 1)
	end
	if Minimap then Minimap:SetScale(scale) end

	local hideZoom = ES.Get("HideMiniZoomBtns") and true or false
	SetMinimapButtonShown(MinimapZoomIn, not hideZoom)
	SetMinimapButtonShown(MinimapZoomOut, not hideZoom)

	-- Zone text bar is controlled only by HideMiniZoneText (not by Square minimap)
	if ES.Get("HideMiniZoneText") then
		if MinimapBorderTop then MinimapBorderTop:Hide() end
		if MinimapZoneTextButton then MinimapZoneTextButton:Hide() end
	else
		if MinimapBorderTop then MinimapBorderTop:Show() end
		if MinimapZoneTextButton then
			MinimapZoneTextButton:ClearAllPoints()
			MinimapZoneTextButton:SetPoint("CENTER", MinimapBorderTop, "CENTER", -1, 3)
			MinimapZoneTextButton:Show()
		end
	end

	SetMinimapButtonShown(MiniMapWorldMapButton, not ES.Get("HideMiniMapButton"))
	SetMinimapButtonShown(MiniMapTracking, not ES.Get("HideMiniTracking"))
	SetMinimapButtonShown(GameTimeFrame, not ES.Get("HideMiniCalendar"))

	if ES.Get("SquareMinimap") then
		_G.GetMinimapShape = function() return "SQUARE" end
		Minimap:SetMaskTexture([[Interface\ChatFrame\ChatFrameBackground]])
		if MinimapBorder then MinimapBorder:Hide() end
		if MinimapNorthTag then MinimapNorthTag:Hide() end
	else
		_G.GetMinimapShape = function() return "ROUND" end
		Minimap:SetMaskTexture(MINIMAP_ROUND_MASK)
		if MinimapBorder then MinimapBorder:Show() end
		if MinimapNorthTag then MinimapNorthTag:Show() end
	end

	Minimap:EnableMouseWheel(true)
	Minimap:SetScript("OnMouseWheel", function(self, d)
		if d > 0 then Minimap_ZoomIn() else Minimap_ZoomOut() end
	end)

	-- Keep hidden buttons from Blizzard re-showing them
	if not minimapHooks then
		minimapHooks = true
		local function KeepHidden(frame, flagKey)
			if not frame or not frame.HookScript then return end
			hooksecurefunc(frame, "Show", function()
				if ES.IsRunning() and ES.Get("MinimapModder") and ES.Get(flagKey) then
					frame:Hide()
				end
			end)
		end
		KeepHidden(MiniMapWorldMapButton, "HideMiniMapButton")
		KeepHidden(MiniMapTracking, "HideMiniTracking")
		KeepHidden(GameTimeFrame, "HideMiniCalendar")
		if MinimapNorthTag and MinimapNorthTag.HookScript then
			hooksecurefunc(MinimapNorthTag, "Show", function()
				if ES.IsRunning() and ES.Get("MinimapModder") and ES.Get("SquareMinimap") then
					MinimapNorthTag:Hide()
				end
			end)
		end
	end
end

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------
local tipHooked
local function ApplyTooltip()
	if not tipHooked then
		tipHooked = true
		hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tip, parent)
			if not ES.IsRunning() or not ES.Get("TipModEnable") then return end
			local scale = UIParent:GetEffectiveScale() or 1
			local cx, cy = GetCursorPosition()
			tip:SetOwner(parent or UIParent, "ANCHOR_CURSOR")
			local x = tonumber(ES.Get("TipCursorX")) or 0
			local y = tonumber(ES.Get("TipCursorY")) or 0
			tip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cx / scale + x, cy / scale + y)
		end)
	end
	if ES.IsRunning() and ES.Get("TipModEnable") then
		if GameTooltip then
			GameTooltip:SetScale(tonumber(ES.Get("LeaPlusTipSize")) or 1)
		end
		if GameTooltipStatusBar then
			GameTooltipStatusBar:SetAlpha(ES.Get("TipNoHealthBar") and 0 or 1)
		end
	else
		if GameTooltip then GameTooltip:SetScale(1) end
		if GameTooltipStatusBar then GameTooltipStatusBar:SetAlpha(1) end
	end
end

---------------------------------------------------------------------------
-- Quest log
---------------------------------------------------------------------------
-- 3.3.5a quest titles are HybridScroll buttons on QuestLogScrollFrame, not QuestLogTitleN.
local questHooked
local questHeadersBtn
local restoringUI
local max = math.max

local function QuestLogOn()
	return not restoringUI and ES.IsRunning() and ES.Get("EnhanceQuestLog")
end

local function QuestLevelsOn()
	return QuestLogOn() and ES.Get("EnhanceQuestLevels")
end

local function LevelText(level)
	level = tonumber(level) or 0
	if level > 0 and level < 10 then return "0" .. level end
	return tostring(level)
end

local function DifficultySuffix(suggestedGroup)
	if not suggestedGroup then return "" end
	if suggestedGroup == LFG_TYPE_DUNGEON then return "D" end
	if suggestedGroup == RAID then return "R" end
	if suggestedGroup == ELITE or suggestedGroup == GROUP then return "+" end
	if suggestedGroup == PVP then return "P" end
	return ""
end

local function ResizeQuestTitle(questLogTitle)
	local questNormalText = questLogTitle.normalText
	local questTitleTag = questLogTitle.tag
	local questCheck = questLogTitle.check
	if not questNormalText or not questTitleTag or not questCheck then return end
	if not questLogTitle.GetLeft or not questNormalText.GetWidth then return end
	local left = questLogTitle:GetLeft()
	local width = questLogTitle:GetWidth()
	if not left or not width then return end
	local rightEdge
	if questTitleTag.IsShown and questTitleTag:IsShown() then
		if questCheck.IsShown and questCheck:IsShown() then
			rightEdge = left + width - questTitleTag:GetWidth() - 4 - questCheck:GetWidth() - 2
		else
			rightEdge = left + width - questTitleTag:GetWidth() - 4
		end
	elseif questCheck.IsShown and questCheck:IsShown() then
		rightEdge = left + width - questCheck:GetWidth() - 2
	else
		rightEdge = left + width
	end
	local questNormalTextWidth = questNormalText:GetWidth() - max((questNormalText:GetRight() or 0) - rightEdge, 0)
	if questNormalTextWidth > 0 then
		questNormalText:SetWidth(questNormalTextWidth)
	end
end

local function ApplyQuestTitleLevel(questLogTitle)
	if not QuestLevelsOn() or not questLogTitle or questLogTitle.isHeader then return end
	local questIndex = questLogTitle.GetID and questLogTitle:GetID()
	if not questIndex or questIndex < 1 or not GetQuestLogTitle then return end
	local title, level, _, _, _, _, _, _, questID, displayQuestID = GetQuestLogTitle(questIndex)
	if not title or not level or level <= 0 then return end
	local questNormalText = questLogTitle.normalText
	if questNormalText and questNormalText.SetWidth then
		questNormalText:SetWidth(0)
	end
	local text = "  [" .. LevelText(level) .. "] "
	if questID and displayQuestID then
		text = text .. questID .. " - " .. title
	else
		text = text .. title
	end
	questLogTitle:SetText(text)
	ResizeQuestTitle(questLogTitle)
end

local function ApplyQuestDetailLevel()
	if not QuestLevelsOn() then return end
	local quest = GetQuestLogSelection and GetQuestLogSelection()
	if not quest or quest < 1 or not GetQuestLogTitle then return end
	local title, level, _, suggestedGroup = GetQuestLogTitle(quest)
	if title and level and QuestInfoTitleHeader and QuestInfoTitleHeader.SetText then
		QuestInfoTitleHeader:SetText("[" .. LevelText(level) .. DifficultySuffix(suggestedGroup) .. "] " .. title)
	end
end

local function RefreshQuestHeaderButton()
	if not questHeadersBtn then return end
	if QuestLogOn() then
		questHeadersBtn:SetText(questHeadersBtn.collapsed and (EXPAND or "Expand") or (COLLAPSE or "Collapse"))
		questHeadersBtn:Show()
	else
		questHeadersBtn:Hide()
	end
end

local function EnsureQuestHeaderButton()
	if questHeadersBtn or not QuestLogFrame then return end
	local btn = CreateFrame("Button", "MLOESQuestHeaders", QuestLogFrame, "UIPanelButtonTemplate")
	btn:SetSize(80, 22)
	btn:SetPoint("TOPRIGHT", QuestLogFrame, "TOPRIGHT", -360, -44)
	btn:SetScript("OnClick", function(self)
		if self.collapsed then
			self.collapsed = nil
			if ExpandQuestHeader then ExpandQuestHeader(0) end
		else
			self.collapsed = 1
			if CollapseQuestHeader then CollapseQuestHeader(0) end
		end
		RefreshQuestHeaderButton()
	end)
	btn:Hide()
	questHeadersBtn = btn
end

local function RefreshQuestLog()
	RefreshQuestHeaderButton()
	if QuestLogFrame and QuestLogFrame.IsShown and QuestLogFrame:IsShown() then
		if type(QuestLog_Update) == "function" then QuestLog_Update() end
		if type(QuestLog_UpdateQuestDetails) == "function" then QuestLog_UpdateQuestDetails() end
	end
end

local function ApplyQuestLog()
	EnsureQuestHeaderButton()
	if not questHooked then
		if type(QuestLogTitleButton_Resize) ~= "function" and type(QuestLog_Update) ~= "function" then
			RefreshQuestHeaderButton()
			return
		end
		questHooked = true
		if type(QuestLogTitleButton_Resize) == "function" then
			hooksecurefunc("QuestLogTitleButton_Resize", ApplyQuestTitleLevel)
		end
		if type(QuestLog_Update) == "function" then
			hooksecurefunc("QuestLog_Update", function()
				if not QuestLevelsOn() then return end
				local scroll = QuestLogScrollFrame
				local buttons = scroll and scroll.buttons
				if type(buttons) ~= "table" then return end
				local i
				for i = 1, #buttons do
					ApplyQuestTitleLevel(buttons[i])
				end
			end)
		end
		if type(QuestLog_UpdateQuestDetails) == "function" then
			hooksecurefunc("QuestLog_UpdateQuestDetails", ApplyQuestDetailLevel)
		end
	end
	RefreshQuestLog()
end

---------------------------------------------------------------------------
-- Professions size (TradeSkill + Craft / Enchanting)
---------------------------------------------------------------------------
local PROF_TALL, PROF_EXTRA_ROWS = 73, 19
local PROF_W, PROF_H = 714, 487 + PROF_TALL
local profSaved = {}
local profApplied = {}
local highlightHooked = {}
local profInsets = {}
local profChrome = {}
local profScrollArt = {}
local profWells = {}
local PROF_SCROLL_TRACK = "Interface\\PaperDollInfoFrame\\UI-Character-ScrollBar"
local PROF_DETAIL_W, PROF_DETAIL_H, PROF_DETAIL_X, PROF_DETAIL_Y = 342, 456, 346, -70
local PROF_WELL_COVERS = {
	{ "Interface\\QuestFrame\\UI-QuestLogDualPane-Left", 16, -528, 112, 26, 16 / 512, 128 / 512, 409 / 512, 413 / 512 },
	{ "Interface\\QuestFrame\\UI-QuestLogDualPane-Left", 127, -528, 98, 26, 127 / 512, 225 / 512, 409 / 512, 413 / 512 },
	{ "Interface\\QuestFrame\\UI-QuestLogDualPane-Left", 223, -528, 100, 26, 223 / 512, 323 / 512, 409 / 512, 413 / 512 },
	{ "Interface\\QuestFrame\\UI-QuestLogDualPane-Right", 606, -528, 104, 26, 78 / 256, 164 / 256, 409 / 512, 413 / 512 },
}

local function ProfOn()
	return not restoringUI and ES.IsRunning() and ES.Get("EnhanceProfessions")
end

local function SavePoint(frame)
	if not frame or not frame.GetPoint then return nil end
	local p, rel, rp, x, y = frame:GetPoint(1)
	return { p, rel, rp, x, y }
end

local function RestorePoint(frame, saved)
	if not frame or type(saved) ~= "table" then return end
	frame:ClearAllPoints()
	frame:SetPoint(saved[1] or "TOPLEFT", saved[2], saved[3], saved[4] or 0, saved[5] or 0)
end

local function SaveSize(frame)
	if not frame or not frame.GetWidth then return nil end
	return { frame:GetWidth(), frame:GetHeight() }
end

local function RestoreSize(frame, saved)
	if not frame or type(saved) ~= "table" then return end
	if saved[1] then frame:SetWidth(saved[1]) end
	if saved[2] then frame:SetHeight(saved[2]) end
end

local function HideNamed(name, bag)
	local f = _G[name]
	if not f then return end
	if bag and bag[name] == nil then
		bag[name] = f.IsShown and f:IsShown() and true or false
	end
	if f.Hide then f:Hide() end
end

local function RestoreNamed(name, bag)
	local f = _G[name]
	if not f then return end
	if bag and bag[name] == false then
		if f.Hide then f:Hide() end
	elseif f.Show then
		f:Show()
	end
end

local function EnsureSkillButtons(prefix, displayed, parent, template)
	local i
	for i = 2, displayed do
		local btn = _G[prefix .. i]
		local prev = _G[prefix .. (i - 1)]
		if btn and prev then
			btn:ClearAllPoints()
			btn:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, 1)
		end
	end
	for i = displayed + 1, displayed + PROF_EXTRA_ROWS do
		local name = prefix .. i
		if not _G[name] and parent then
			local ok, button = pcall(CreateFrame, "Button", name, parent, template)
			if not ok or not button then return false end
			button:SetID(i)
			button:Hide()
		end
		local btn = _G[name]
		local prev = _G[prefix .. (i - 1)]
		if btn and prev then
			btn:ClearAllPoints()
			btn:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, 1)
		end
	end
	return _G[prefix .. (displayed + PROF_EXTRA_ROWS)] ~= nil
end

local function IsOwnChrome(region)
	if region == profInsets.tradeList or region == profInsets.tradeDetail
		or region == profInsets.craftList or region == profInsets.craftDetail
		or region == profChrome.tradeLeft or region == profChrome.tradeRight
		or region == profChrome.craftLeft or region == profChrome.craftRight then
		return true
	end
	local key, bag, i
	for key, bag in pairs(profWells) do
		if type(bag) == "table" then
			for i = 1, #bag do
				if region == bag[i] then return true end
			end
		end
	end
	return false
end

local function EnsureInset(frame, key, texture, w, h, x, y)
	if not frame or not frame.CreateTexture then return profInsets[key] end
	local inset = profInsets[key]
	if not inset then
		inset = frame:CreateTexture(nil, "ARTWORK")
		profInsets[key] = inset
	end
	inset:SetSize(w, h)
	inset:ClearAllPoints()
	inset:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
	inset:SetTexture(texture)
	return inset
end

local function SetInsetShown(key, shown)
	local inset = profInsets[key]
	if not inset then return end
	if shown then inset:Show() else inset:Hide() end
end

local function EnsureChrome(frame, key)
	if not frame or not frame.CreateTexture then return end
	local leftKey, rightKey = key .. "Left", key .. "Right"
	if not profChrome[leftKey] then
		profChrome[leftKey] = frame:CreateTexture(nil, "BORDER")
		profChrome[rightKey] = frame:CreateTexture(nil, "BORDER")
	end
	local left, right = profChrome[leftKey], profChrome[rightKey]
	if left then
		left:SetTexture("Interface\\QuestFrame\\UI-QuestLogDualPane-Left")
		left:SetTexCoord(0, 1, 0, 436 / 512)
		left:ClearAllPoints()
		left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
		left:SetSize(512, PROF_H)
		left:Show()
	end
	if right and left then
		right:SetTexture("Interface\\QuestFrame\\UI-QuestLogDualPane-Right")
		right:SetTexCoord(0, 167 / 256, 0, 436 / 512)
		right:ClearAllPoints()
		right:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
		right:SetSize(PROF_W - 512, PROF_H)
		right:Show()
	end
end

local function SetChromeShown(key, shown)
	local left, right = profChrome[key .. "Left"], profChrome[key .. "Right"]
	if left then if shown then left:Show() else left:Hide() end end
	if right then if shown then right:Show() else right:Hide() end end
end

local function EachTrainerScrollTex(scroll, fn)
	if not scroll or not scroll.GetRegions or type(fn) ~= "function" then return end
	local regions = { scroll:GetRegions() }
	local i
	for i = 1, #regions do
		local r = regions[i]
		local path = r and r.GetTexture and r:GetTexture()
		if type(path) == "string" and path:find("UI-ClassTrainer-ScrollBar", 1, true) then
			fn(r)
		end
	end
end

local function HideTrainerScrollTex(scroll, saved, prefix)
	if saved and type(saved.scrollTex) ~= "table" then saved.scrollTex = {} end
	EachTrainerScrollTex(scroll, function(tex)
		local key = prefix .. tostring(tex)
		if saved and saved.scrollTex[key] == nil then
			saved.scrollTex[key] = { tex = tex, shown = tex.IsShown and tex:IsShown() and true or false }
		end
		if tex.Hide then tex:Hide() end
	end)
end

local function RestoreTrainerScrollTex(saved)
	if not saved or type(saved.scrollTex) ~= "table" then return end
	local key, info
	for key, info in pairs(saved.scrollTex) do
		local tex = info and info.tex
		if tex then
			if info.shown == false then
				if tex.Hide then tex:Hide() end
			elseif tex.Show then
				tex:Show()
			end
		end
	end
end

local function EnsureScrollTrack(scroll, key)
	if not scroll or not scroll.CreateTexture then return profScrollArt[key] end
	local tex = profScrollArt[key]
	if not tex then
		tex = scroll:CreateTexture(nil, "ARTWORK")
		profScrollArt[key] = tex
	end
	tex:SetTexture(PROF_SCROLL_TRACK)
	tex:SetTexCoord(0, 0.484375, 0.02, 0.98)
	tex:ClearAllPoints()
	tex:SetPoint("TOPLEFT", scroll, "TOPRIGHT", -4, 2)
	tex:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", -4, -2)
	tex:SetWidth(31)
	tex:Show()
	return tex
end

local function SetScrollTrackShown(key, shown)
	local tex = profScrollArt[key]
	if not tex then return end
	if shown then tex:Show() else tex:Hide() end
end

local function EnsureWellCovers(frame, key)
	if not frame or not frame.CreateTexture then return end
	local bag = profWells[key]
	if not bag then
		bag = {}
		profWells[key] = bag
		local i
		for i = 1, #PROF_WELL_COVERS do
			local spec = PROF_WELL_COVERS[i]
			local tex = frame:CreateTexture(nil, "ARTWORK")
			tex:SetTexture(spec[1])
			tex:SetTexCoord(spec[6], spec[7], spec[8], spec[9])
			tex:ClearAllPoints()
			tex:SetPoint("TOPLEFT", frame, "TOPLEFT", spec[2], spec[3])
			tex:SetSize(spec[4], spec[5])
			bag[i] = tex
		end
	end
	local i
	for i = 1, #bag do
		if bag[i] and bag[i].Show then bag[i]:Show() end
	end
end

local function SetWellCoversShown(key, shown)
	local bag = profWells[key]
	if type(bag) ~= "table" then return end
	local i
	for i = 1, #bag do
		if bag[i] then
			if shown then bag[i]:Show() else bag[i]:Hide() end
		end
	end
end

local function ApplyProfessionChrome(frame, portrait, saved)
	if not frame then return end
	if frame.SetBackdrop then frame:SetBackdrop(nil) end
	if frame.GetRegions then
		local regions = { frame:GetRegions() }
		local i
		for i = 1, #regions do
			local r = regions[i]
			if r and r.GetObjectType and r:GetObjectType() == "Texture" and r ~= portrait and not IsOwnChrome(r) then
				if saved and saved.regions[r] == nil then
					saved.regions[r] = r.IsShown and r:IsShown() and true or false
				end
				if r.Hide then r:Hide() end
			end
		end
	end
end

local function RestoreProfessionChrome(frame, saved)
	if not frame or not saved then return end
	if frame.SetBackdrop then frame:SetBackdrop(nil) end
	local region, shown
	for region, shown in pairs(saved.regions) do
		if region then
			if shown then
				if region.Show then region:Show() end
			elseif region.Hide then
				region:Hide()
			end
		end
	end
end

local function ApplyPanelOverride(name, saved, pushable)
	if not UIPanelWindows then return end
	local orig = saved and saved.panel or UIPanelWindows[name] or {}
	UIPanelWindows[name] = {
		area = "override",
		pushable = orig.pushable or pushable,
		xoffset = 0,
		yoffset = 12,
		bottomClampOverride = 152,
		width = PROF_W,
		height = PROF_H,
		whileDead = 1,
		showFailedFunc = orig.showFailedFunc,
	}
end

local function SaveProfession(key, frame, names)
	if profSaved[key] then return profSaved[key] end
	local s = {
		w = frame.GetWidth and frame:GetWidth(),
		h = frame.GetHeight and frame:GetHeight(),
		panel = UIPanelWindows and UIPanelWindows[frame:GetName() or ""] or nil,
		points = {},
		sizes = {},
		shown = {},
		regions = {},
		scrollTex = {},
		displayed = nil,
	}
	local i
	for i = 1, #names do
		local obj = _G[names[i]]
		s.points[names[i]] = SavePoint(obj)
		s.sizes[names[i]] = SaveSize(obj)
	end
	profSaved[key] = s
	return s
end

local function RestoreProfessionLayout(s)
	local name, pt
	for name, pt in pairs(s.points) do
		RestorePoint(_G[name], pt)
		RestoreSize(_G[name], s.sizes[name])
	end
	for name in pairs(s.shown) do
		RestoreNamed(name, s.shown)
	end
end

local TRADE_NAMES = {
	"TradeSkillFrameTitleText", "TradeSkillListScrollFrame", "TradeSkillDetailScrollFrame",
	"TradeSkillCreateButton", "TradeSkillCancelButton", "TradeSkillFrameCloseButton",
	"TradeSkillInvSlotDropDown", "TradeSkillSubClassDropDown", "TradeSkillFrameEditBox",
	"TradeSkillFrameAvailableFilterCheckButton", "TradeSkillRankFrameSkillRank",
	"TradeSkillSkill1", "TradeSkillSkill2", "TradeSkillSkill3", "TradeSkillSkill4",
	"TradeSkillSkill5", "TradeSkillSkill6", "TradeSkillSkill7", "TradeSkillSkill8",
}

local CRAFT_NAMES = {
	"CraftFrameTitleText", "CraftListScrollFrame", "CraftDetailScrollFrame",
	"CraftCreateButton", "CraftCancelButton", "CraftFrameCloseButton",
	"CraftExpandButtonFrame",
	"Craft1", "Craft2", "Craft3", "Craft4", "Craft5", "Craft6", "Craft7", "Craft8",
}

local function EnhanceTradeSkill()
	local frame = TradeSkillFrame
	if not frame then return end
	local s = SaveProfession("trade", frame, TRADE_NAMES)
	s.displayed = s.displayed or TRADE_SKILLS_DISPLAYED or 8
	if not EnsureSkillButtons("TradeSkillSkill", s.displayed, frame, "TradeSkillSkillButtonTemplate") then
		return
	end
	ApplyPanelOverride("TradeSkillFrame", s, 3)
	frame:SetWidth(PROF_W)
	frame:SetHeight(PROF_H)
	ApplyProfessionChrome(frame, TradeSkillFramePortrait, s)
	EnsureChrome(frame, "trade")
	EnsureInset(frame, "tradeList", "Interface\\RAIDFRAME\\UI-RaidFrame-GroupBg", 304, 361 + PROF_TALL, 16, -72)
	EnsureInset(frame, "tradeDetail", "Interface\\AchievementFrame\\UI-Achievement-Parchment-Horizontal-Desaturated", PROF_DETAIL_W, PROF_DETAIL_H, PROF_DETAIL_X, PROF_DETAIL_Y)
	SetInsetShown("tradeList", true)
	SetInsetShown("tradeDetail", true)
	EnsureWellCovers(frame, "trade")
	if TradeSkillFrameTitleText then
		TradeSkillFrameTitleText:ClearAllPoints()
		TradeSkillFrameTitleText:SetPoint("TOP", frame, "TOP", 0, -18)
	end
	if TradeSkillListScrollFrame then
		TradeSkillListScrollFrame:ClearAllPoints()
		TradeSkillListScrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 25, -75)
		TradeSkillListScrollFrame:SetSize(295, 336 + PROF_TALL)
		HideTrainerScrollTex(TradeSkillListScrollFrame, s, "tradeList")
		EnsureScrollTrack(TradeSkillListScrollFrame, "tradeList")
	end
	_G.TRADE_SKILLS_DISPLAYED = s.displayed + PROF_EXTRA_ROWS
	if TradeSkillHighlightFrame and not highlightHooked.trade then
		highlightHooked.trade = true
		hooksecurefunc(TradeSkillHighlightFrame, "Show", function()
			if ProfOn() and TradeSkillHighlightFrame.SetWidth then
				TradeSkillHighlightFrame:SetWidth(290)
			end
		end)
	end
	if TradeSkillDetailScrollFrame then
		TradeSkillDetailScrollFrame:ClearAllPoints()
		TradeSkillDetailScrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 352, -74)
		TradeSkillDetailScrollFrame:SetSize(298, 336 + PROF_TALL)
		EnsureScrollTrack(TradeSkillDetailScrollFrame, "tradeDetail")
	end
	HideNamed("TradeSkillDetailScrollFrameTop", s.shown)
	HideNamed("TradeSkillDetailScrollFrameBottom", s.shown)
	HideNamed("TradeSkillExpandTabLeft", s.shown)
	HideNamed("TradeSkillHorizontalBarLeft", s.shown)
	HideNamed("TradeSkillFrameBottomLeftTexture", s.shown)
	HideNamed("TradeSkillFrameBottomRightTexture", s.shown)
	if TradeSkillRankFrameSkillRank and TradeSkillRankFrame then
		TradeSkillRankFrameSkillRank:ClearAllPoints()
		TradeSkillRankFrameSkillRank:SetPoint("TOP", TradeSkillRankFrame, "TOP", 0, -1)
	end
	if TradeSkillCreateButton and TradeSkillCancelButton then
		TradeSkillCreateButton:ClearAllPoints()
		TradeSkillCreateButton:SetPoint("RIGHT", TradeSkillCancelButton, "LEFT", -1, 0)
	end
	if TradeSkillCancelButton then
		TradeSkillCancelButton:SetSize(80, 22)
		if CLOSE then TradeSkillCancelButton:SetText(CLOSE) end
		TradeSkillCancelButton:ClearAllPoints()
		TradeSkillCancelButton:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -42, 54)
	end
	if TradeSkillFrameCloseButton then
		TradeSkillFrameCloseButton:ClearAllPoints()
		TradeSkillFrameCloseButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -30, -8)
	end
	if TradeSkillInvSlotDropDown then
		TradeSkillInvSlotDropDown:ClearAllPoints()
		TradeSkillInvSlotDropDown:SetPoint("TOPLEFT", frame, "TOPLEFT", 510, -40)
	end
	if TradeSkillSubClassDropDown and TradeSkillInvSlotDropDown then
		TradeSkillSubClassDropDown:ClearAllPoints()
		TradeSkillSubClassDropDown:SetPoint("RIGHT", TradeSkillInvSlotDropDown, "LEFT", 0, 0)
	end
	if TradeSkillFrameEditBox and TradeSkillRankFrame then
		TradeSkillFrameEditBox:ClearAllPoints()
		TradeSkillFrameEditBox:SetPoint("TOPRIGHT", TradeSkillRankFrame, "BOTTOMRIGHT", 0, 1)
		if TradeSkillFrameEditBox.SetFrameLevel then TradeSkillFrameEditBox:SetFrameLevel(3) end
	end
	if TradeSkillFrameAvailableFilterCheckButton then
		TradeSkillFrameAvailableFilterCheckButton:ClearAllPoints()
		TradeSkillFrameAvailableFilterCheckButton:SetPoint("TOPLEFT", frame, "TOPLEFT", 70, -53)
	end
	if TradeSkillFrameAvailableFilterCheckButtonText then
		TradeSkillFrameAvailableFilterCheckButtonText:SetWidth(110)
		TradeSkillFrameAvailableFilterCheckButtonText:SetWordWrap(false)
		TradeSkillFrameAvailableFilterCheckButtonText:SetJustifyH("LEFT")
	end
	profApplied.trade = true
	if frame.IsShown and frame:IsShown() and type(TradeSkillFrame_Update) == "function" then
		TradeSkillFrame_Update()
	end
	if type(UpdateUIPanelPositions) == "function" then UpdateUIPanelPositions() end
end

local function RestoreTradeSkill()
	local frame = TradeSkillFrame
	local s = profSaved.trade
	if not frame or not s or not profApplied.trade then return end
	if s.w then frame:SetWidth(s.w) end
	if s.h then frame:SetHeight(s.h) end
	RestoreProfessionChrome(frame, s)
	if UIPanelWindows and s.panel then UIPanelWindows.TradeSkillFrame = s.panel end
	RestoreProfessionLayout(s)
	RestoreTrainerScrollTex(s)
	if TradeSkillCancelButton and EXIT then TradeSkillCancelButton:SetText(EXIT) end
	if s.displayed then _G.TRADE_SKILLS_DISPLAYED = s.displayed end
	local i
	if s.displayed then
		for i = s.displayed + 1, s.displayed + PROF_EXTRA_ROWS do
			local btn = _G["TradeSkillSkill" .. i]
			if btn then btn:Hide() end
		end
	end
	SetInsetShown("tradeList", false)
	SetInsetShown("tradeDetail", false)
	SetChromeShown("trade", false)
	SetWellCoversShown("trade", false)
	SetScrollTrackShown("tradeList", false)
	SetScrollTrackShown("tradeDetail", false)
	profApplied.trade = nil
	if frame.IsShown and frame:IsShown() and type(TradeSkillFrame_Update) == "function" then
		TradeSkillFrame_Update()
	end
	if type(UpdateUIPanelPositions) == "function" then UpdateUIPanelPositions() end
end

local function EnhanceCraft()
	local frame = CraftFrame
	if not frame then return end
	local s = SaveProfession("craft", frame, CRAFT_NAMES)
	s.displayed = s.displayed or CRAFTS_DISPLAYED or 8
	if not EnsureSkillButtons("Craft", s.displayed, frame, "CraftButtonTemplate") then
		return
	end
	ApplyPanelOverride("CraftFrame", s, 4)
	frame:SetWidth(PROF_W)
	frame:SetHeight(PROF_H)
	ApplyProfessionChrome(frame, CraftFramePortrait, s)
	EnsureChrome(frame, "craft")
	EnsureInset(frame, "craftList", "Interface\\RAIDFRAME\\UI-RaidFrame-GroupBg", 304, 361 + PROF_TALL, 16, -72)
	EnsureInset(frame, "craftDetail", "Interface\\AchievementFrame\\UI-Achievement-Parchment-Horizontal-Desaturated", PROF_DETAIL_W, PROF_DETAIL_H, PROF_DETAIL_X, PROF_DETAIL_Y)
	SetInsetShown("craftList", true)
	SetInsetShown("craftDetail", true)
	EnsureWellCovers(frame, "craft")
	if CraftFrameTitleText then
		CraftFrameTitleText:ClearAllPoints()
		CraftFrameTitleText:SetPoint("TOP", frame, "TOP", 0, -18)
	end
	if CraftListScrollFrame then
		CraftListScrollFrame:ClearAllPoints()
		CraftListScrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 25, -75)
		CraftListScrollFrame:SetSize(295, 336 + PROF_TALL)
		HideTrainerScrollTex(CraftListScrollFrame, s, "craftList")
		EnsureScrollTrack(CraftListScrollFrame, "craftList")
	end
	_G.CRAFTS_DISPLAYED = s.displayed + PROF_EXTRA_ROWS
	if CraftHighlightFrame and not highlightHooked.craft then
		highlightHooked.craft = true
		hooksecurefunc(CraftHighlightFrame, "Show", function()
			if ProfOn() and CraftHighlightFrame.SetWidth then
				CraftHighlightFrame:SetWidth(290)
			end
		end)
	end
	if CraftDetailScrollFrame then
		CraftDetailScrollFrame:ClearAllPoints()
		CraftDetailScrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 352, -74)
		CraftDetailScrollFrame:SetSize(298, 336 + PROF_TALL)
		EnsureScrollTrack(CraftDetailScrollFrame, "craftDetail")
	end
	HideNamed("CraftDetailScrollFrameTop", s.shown)
	HideNamed("CraftDetailScrollFrameBottom", s.shown)
	HideNamed("CraftExpandTabLeft", s.shown)
	HideNamed("CraftHorizontalBarLeft", s.shown)
	if CraftCreateButton and CraftCancelButton then
		CraftCreateButton:ClearAllPoints()
		CraftCreateButton:SetPoint("RIGHT", CraftCancelButton, "LEFT", -1, 0)
	end
	if CraftCancelButton then
		CraftCancelButton:ClearAllPoints()
		CraftCancelButton:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -42, 54)
	end
	if CraftFrameCloseButton then
		CraftFrameCloseButton:ClearAllPoints()
		CraftFrameCloseButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -30, -8)
	end
	profApplied.craft = true
	if frame.IsShown and frame:IsShown() and type(CraftFrame_Update) == "function" then
		CraftFrame_Update()
	end
	if type(UpdateUIPanelPositions) == "function" then UpdateUIPanelPositions() end
end

local function RestoreCraft()
	local frame = CraftFrame
	local s = profSaved.craft
	if not frame or not s or not profApplied.craft then return end
	if s.w then frame:SetWidth(s.w) end
	if s.h then frame:SetHeight(s.h) end
	RestoreProfessionChrome(frame, s)
	if UIPanelWindows and s.panel then UIPanelWindows.CraftFrame = s.panel end
	RestoreProfessionLayout(s)
	RestoreTrainerScrollTex(s)
	if s.displayed then _G.CRAFTS_DISPLAYED = s.displayed end
	local i
	if s.displayed then
		for i = s.displayed + 1, s.displayed + PROF_EXTRA_ROWS do
			local btn = _G["Craft" .. i]
			if btn then btn:Hide() end
		end
	end
	SetInsetShown("craftList", false)
	SetInsetShown("craftDetail", false)
	SetChromeShown("craft", false)
	SetWellCoversShown("craft", false)
	SetScrollTrackShown("craftList", false)
	SetScrollTrackShown("craftDetail", false)
	profApplied.craft = nil
	if frame.IsShown and frame:IsShown() and type(CraftFrame_Update) == "function" then
		CraftFrame_Update()
	end
	if type(UpdateUIPanelPositions) == "function" then UpdateUIPanelPositions() end
end

local function ApplyProfessions()
	if ProfOn() then
		EnhanceTradeSkill()
		EnhanceCraft()
	else
		RestoreTradeSkill()
		RestoreCraft()
	end
end

---------------------------------------------------------------------------
-- Volume (above character frame) / vanity
---------------------------------------------------------------------------
local extrasBuilt

local function SyncVolumeLabel(slider)
	if not volHolder or not volHolder.label or not slider then return end
	local v = slider:GetValue() or 0
	volHolder.label:SetFormattedText("Volume: %d%%", math.floor(v * 100 + 0.5))
end

local function BuildExtras()
	if extrasBuilt or not CharacterFrame then return end
	extrasBuilt = true

	-- Volume: sits above the character frame (outside), follows it when moved
	if not volHolder then
		local holder = CreateFrame("Frame", "MLOESVolumeHolder", CharacterFrame)
		holder:SetWidth(160)
		holder:SetHeight(32)
		holder:SetPoint("BOTTOM", CharacterFrame, "TOP", 0, 0)
		holder:SetFrameStrata("HIGH")
		holder:Hide()

		local label = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		label:SetPoint("BOTTOM", holder, "BOTTOM", 0, 14)
		label:SetText("Volume: 100%")
		holder.label = label

		local s = CreateFrame("Slider", "MLOESVolumeSlider", holder)
		s:SetOrientation("HORIZONTAL")
		s:SetHeight(14)
		s:SetWidth(150)
		s:SetPoint("BOTTOM", holder, "BOTTOM", 0, 0)
		s:SetMinMaxValues(0, 1)
		s:SetValueStep(0.01)
		s:EnableMouse(true)

		local white = (T and T.WHITE) or "Interface\\Buttons\\WHITE8X8"
		local track = s:CreateTexture(nil, "BACKGROUND")
		track:SetTexture(white)
		track:SetVertexColor(0.2, 0.2, 0.22, 1)
		track:SetHeight(4)
		track:SetPoint("LEFT", s, "LEFT", 0, 0)
		track:SetPoint("RIGHT", s, "RIGHT", 0, 0)

		local thumb = s:CreateTexture(nil, "OVERLAY")
		thumb:SetTexture(white)
		thumb:SetWidth(10)
		thumb:SetHeight(14)
		thumb:SetVertexColor(0.92, 0.92, 0.95, 1)
		s:SetThumbTexture(thumb)

		local fill = s:CreateTexture(nil, "ARTWORK")
		fill:SetTexture(white)
		fill:SetHeight(4)
		fill:SetPoint("LEFT", track, "LEFT")
		fill:SetPoint("RIGHT", thumb, "CENTER")
		T.OnAccent(s, function(self, r, g, b)
			fill:SetVertexColor(r, g, b, 1)
		end)

		s:SetScript("OnValueChanged", function(self, value)
			if self._lock then return end
			value = tonumber(value) or 0
			if value < 0 then value = 0 elseif value > 1 then value = 1 end
			SetCVar("Sound_MasterVolume", value)
			SyncVolumeLabel(self)
		end)

		local function RefreshFromCVar()
			local v = tonumber(GetCVar("Sound_MasterVolume")) or 1
			s._lock = true
			s:SetValue(v)
			s._lock = false
			SyncVolumeLabel(s)
		end
		holder:SetScript("OnShow", RefreshFromCVar)
		CharacterFrame:HookScript("OnShow", function()
			if holder:IsShown() then RefreshFromCVar() end
		end)

		holder.slider = s
		volHolder = holder
	end

	-- Helm / cloak
	if not CharacterFrame.MLOESHelm then
		local helm = CreateFrame("CheckButton", "MLOESShowHelm", CharacterFrame, "UICheckButtonTemplate")
		helm:SetPoint("BOTTOMLEFT", CharacterFrame, "BOTTOMLEFT", 50, 12)
		helm:SetScript("OnClick", function(self) ShowHelm(self:GetChecked()) end)
		_G[helm:GetName() .. "Text"]:SetText("Helm")
		local cloak = CreateFrame("CheckButton", "MLOESShowCloak", CharacterFrame, "UICheckButtonTemplate")
		cloak:SetPoint("LEFT", helm, "RIGHT", 60, 0)
		cloak:SetScript("OnClick", function(self) ShowCloak(self:GetChecked()) end)
		_G[cloak:GetName() .. "Text"]:SetText("Cloak")
		helm:Hide(); cloak:Hide()
		CharacterFrame.MLOESHelm = helm
		CharacterFrame.MLOESCloak = cloak
	end
end

local function ApplyExtras()
	BuildExtras()
	if volHolder then
		if ES.Get("ShowVolume") then volHolder:Show() else volHolder:Hide() end
	end
	if CharacterFrame and CharacterFrame.MLOESHelm then
		local show = ES.Get("ShowVanityControls")
		if show then
			CharacterFrame.MLOESHelm:Show()
			CharacterFrame.MLOESCloak:Show()
			CharacterFrame.MLOESHelm:SetChecked(ShowingHelm())
			CharacterFrame.MLOESCloak:SetChecked(ShowingCloak())
		else
			CharacterFrame.MLOESHelm:Hide()
			CharacterFrame.MLOESCloak:Hide()
		end
	end
end

---------------------------------------------------------------------------
-- Who pinged
---------------------------------------------------------------------------
local function SetupPing()
	if pingHooked or not Minimap then return end
	pingHooked = true
	Minimap:RegisterEvent("MINIMAP_PING")
	Minimap:HookScript("OnEvent", function(self, event, unit)
		if event ~= "MINIMAP_PING" then return end
		if not ES.IsRunning() or not ES.Get("MinimapModder") or not ES.Get("ShowWhoPinged") then return end
		if unit == "player" then return end
		local name = UnitName(unit)
		if name then
			UIErrorsFrame:AddMessage(name .. " pinged the minimap.", 1, 1, 0)
		end
	end)
end

---------------------------------------------------------------------------
-- Flight times (learn-as-you-fly)
-- 3.3.5: UnitOnTaxi is still false when PLAYER_CONTROL_LOST fires at takeoff.
---------------------------------------------------------------------------
local FLIGHT_TAKEOFF_WINDOW = 5
local FLIGHT_CONFIRM_WAIT = 6
local FLIGHT_LAND_HOLD = 3

local function FlightTimesDB()
	local db = ES.Get("FlightTimes")
	if type(db) ~= "table" then
		db = {}
		ES.Set("FlightTimes", db)
	end
	return db
end

local function FlightKey(a, b)
	return tostring(a or "") .. ">" .. tostring(b or "")
end

local function NodeName(i)
	if not i or not TaxiNodeName then return nil end
	local n = TaxiNodeName(i)
	if type(n) ~= "string" or n == "" then return nil end
	return string.match(n, "[^,]+") or n
end

local function CurrentTaxiName()
	if NumTaxiNodes and TaxiNodeGetType then
		local i
		for i = 1, NumTaxiNodes() do
			if TaxiNodeGetType(i) == "CURRENT" then
				local n = NodeName(i)
				if n then return n end
			end
		end
	end
	local z = GetMinimapZoneText and GetMinimapZoneText()
	if type(z) == "string" and z ~= "" then return z end
	return nil
end

local function FormatFlightTime(sec)
	sec = math.max(0, math.floor((tonumber(sec) or 0) + 0.5))
	local m = math.floor(sec / 60)
	local s = sec % 60
	if m > 0 then return string.format("%d:%02d", m, s) end
	return string.format("%ds", s)
end

local function KnownFlightTime(from, to)
	if not from or not to or from == "" or to == "" or from == to then return nil end
	local db = FlightTimesDB()
	local dur = db[FlightKey(from, to)] or db[FlightKey(to, from)]
	if type(dur) == "number" and dur > 0 then return dur end
	return nil
end

local function RememberFlightTime(from, to, dur)
	local db = FlightTimesDB()
	db[FlightKey(from, to)] = dur
	db[FlightKey(to, from)] = dur
	ES.Set("FlightTimes", db)
end

local function RecentlyLanded()
	return flightEndedAt and (GetTime() - flightEndedAt) < FLIGHT_LAND_HOLD
end

local function StopTaxiPoll()
	if taxiPoll then
		taxiPoll:Cancel()
		taxiPoll = nil
	end
end

local function PlaceFlightBar(bar)
	bar:ClearAllPoints()
	if flightPos and flightPos.point then
		bar:SetPoint(flightPos.point, UIParent, flightPos.rel or flightPos.point, flightPos.x or 0, flightPos.y or 0)
	else
		bar:SetPoint("TOP", UIParent, "TOP", 0, -80)
	end
end

local function EnsureFlightBar()
	if flightBar then return flightBar end
	flightBar = CreateFrame("Frame", "MLOESFlightBar", UIParent)
	flightBar:SetHeight(24)
	flightBar:SetFrameStrata("HIGH")
	flightBar:SetMovable(true)
	flightBar:EnableMouse(true)
	flightBar:RegisterForDrag("LeftButton")
	flightBar:SetScript("OnDragStart", flightBar.StartMoving)
	flightBar:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, rel, x, y = self:GetPoint(1)
		if point then
			flightPos = { point = point, rel = rel, x = x, y = y }
		end
	end)
	flightBar.bg = flightBar:CreateTexture(nil, "BACKGROUND")
	flightBar.bg:SetAllPoints()
	flightBar.bg:SetTexture(0.1, 0.1, 0.1, 0.8)
	flightBar.fill = flightBar:CreateTexture(nil, "ARTWORK")
	flightBar.fill:SetPoint("TOPLEFT")
	flightBar.fill:SetPoint("BOTTOMLEFT")
	flightBar.fill:SetTexture(0.25, 0.62, 1, 0.9)
	flightBar.text = flightBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	flightBar.text:SetPoint("CENTER")
	flightBar:Hide()
	return flightBar
end

local function FinishFlight(save)
	StopTaxiPoll()
	if flightBar then
		flightBar:SetScript("OnUpdate", nil)
		flightBar:Hide()
	end
	local started, from, to = flightStart, flightFrom, flightTo
	flightStart = nil
	flightDur = nil
	flightFrom = nil
	flightTo = nil
	taxiSeen = nil
	taxiTakenAt = nil
	flightEndedAt = GetTime()
	if save and started and from and to and from ~= to then
		local dur = GetTime() - started
		if dur > 1 then
			RememberFlightTime(from, to, dur)
		end
	end
end

local function UpdateFlightBar(self)
	local elapsedT = GetTime() - (flightStart or GetTime())
	local dest = ""
	if ES.Get("FlightBarDestination") and flightTo and flightTo ~= "" then
		dest = "  " .. flightTo
	end
	if flightDur and flightDur > 0 then
		self.text:SetText(FormatFlightTime(math.max(0, flightDur - elapsedT)) .. dest)
	else
		self.text:SetText("Flight " .. FormatFlightTime(elapsedT) .. dest)
	end
	local frac = 1
	if flightDur and flightDur > 0 then
		frac = math.min(1, elapsedT / flightDur)
	end
	local w = self:GetWidth() or 230
	if ES.Get("FlightBarFillBar") then
		self.fill:SetWidth(math.max(1, w * frac))
	else
		self.fill:SetWidth(math.max(1, w * (1 - frac)))
	end
end

local function OnFlightUpdate(self)
	if not ES.IsRunning() or not ES.Get("ShowFlightTimes") then
		FinishFlight(false)
		return
	end
	if UnitOnTaxi("player") then
		taxiSeen = true
	elseif taxiSeen then
		FinishFlight(true)
		return
	elseif flightStart and (GetTime() - flightStart) > FLIGHT_CONFIRM_WAIT then
		FinishFlight(false)
		return
	end
	UpdateFlightBar(self)
end

local function StartFlightBar()
	if not ES.IsRunning() or not ES.Get("ShowFlightTimes") then return end
	if RecentlyLanded() then return end
	if flightStart and flightBar and flightBar:IsShown() then return end
	if not flightFrom then flightFrom = CurrentTaxiName() end
	flightStart = GetTime()
	taxiSeen = UnitOnTaxi("player") and true or nil
	flightDur = KnownFlightTime(flightFrom, flightTo)
	local bar = EnsureFlightBar()
	local w = tonumber(ES.Get("FlightBarWidth")) or 230
	local sc = tonumber(ES.Get("FlightBarScale")) or 1.5
	bar:SetWidth(w)
	bar:SetScale(sc)
	PlaceFlightBar(bar)
	if ES.Get("FlightBarBackground") then bar.bg:Show() else bar.bg:Hide() end
	bar:Show()
	UpdateFlightBar(bar)
	bar:SetScript("OnUpdate", OnFlightUpdate)
end

local function RecentTaxiTake()
	return taxiTakenAt and (GetTime() - taxiTakenAt) <= FLIGHT_TAKEOFF_WINDOW
end

local function PollTaxiStart()
	taxiPoll = nil
	if not ES.IsRunning() or not ES.Get("ShowFlightTimes") then return end
	if flightStart then return end
	if UnitOnTaxi("player") then
		taxiTakenAt = nil
		StartFlightBar()
		return
	end
	if RecentTaxiTake() then
		local plug = ES.Plugin()
		if plug and plug.After then
			taxiPoll = plug:After(0.1, PollTaxiStart)
		end
	else
		taxiTakenAt = nil
	end
end

local function OnTakeTaxiNode(node)
	if not ES.IsRunning() or not ES.Get("ShowFlightTimes") then return end
	flightEndedAt = nil
	taxiTakenAt = GetTime()
	flightFrom = CurrentTaxiName()
	flightTo = NodeName(node)
	flightDur = KnownFlightTime(flightFrom, flightTo)
	StopTaxiPoll()
	local plug = ES.Plugin()
	if plug and plug.After then
		taxiPoll = plug:After(0.1, PollTaxiStart)
	end
end

local function OnTaxiMapOpened()
	if not ES.Get("ShowFlightTimes") then return end
	flightFrom = CurrentTaxiName()
end

local function OnTaxiNodeEnter(button)
	if not ES.IsRunning() or not ES.Get("ShowFlightTimes") then return end
	if not button or not GameTooltip then return end
	local dest = NodeName(button.GetID and button:GetID())
	local from = CurrentTaxiName()
	if not from or not dest or from == dest then return end
	local dur = KnownFlightTime(from, dest)
	if dur then
		GameTooltip:AddLine("Duration: " .. FormatFlightTime(dur), 0.9, 0.9, 0.9)
		GameTooltip:Show()
	end
end

local function SetupFlightHooks()
	if taxiHooked then return end
	taxiHooked = true
	if TakeTaxiNode then
		hooksecurefunc("TakeTaxiNode", OnTakeTaxiNode)
	end
	if TaxiNodeOnButtonEnter then
		hooksecurefunc("TaxiNodeOnButtonEnter", OnTaxiNodeEnter)
	end
end

local function OnControlLost()
	if not ES.IsRunning() or not ES.Get("ShowFlightTimes") then return end
	if RecentlyLanded() then return end
	if RecentTaxiTake() or UnitOnTaxi("player") then
		taxiTakenAt = nil
		StartFlightBar()
	end
end

local function OnControlGained()
	if flightStart then
		FinishFlight(true)
	end
end

local function CheckFlightResume()
	if RecentlyLanded() then return end
	if ES.IsRunning() and ES.Get("ShowFlightTimes") and UnitOnTaxi("player") then
		StartFlightBar()
	end
end

function M:Apply()
	ApplyMinimap()
	ApplyTooltip()
	ApplyQuestLog()
	ApplyProfessions()
	ApplyExtras()
	SetupPing()
	SetupFlightHooks()
	if ES.Get("ShowFlightTimes") then
		CheckFlightResume()
	else
		FinishFlight(false)
	end
end

function M:Refresh(key)
	self:Apply()
	if key == "LeaPlusTipSize" and GameTooltip then
		GameTooltip:SetScale(tonumber(ES.Get("LeaPlusTipSize")) or 1)
	end
end

function M:Enable()
	self:Apply()
end

function M:Disable()
	FinishFlight(false)
	if flightBar then flightBar:Hide(); flightBar:SetScript("OnUpdate", nil) end
	RestoreMinimapDefaults()
	if volHolder then volHolder:Hide() end
	if CharacterFrame and CharacterFrame.MLOESHelm then
		CharacterFrame.MLOESHelm:Hide()
		CharacterFrame.MLOESCloak:Hide()
	end
	ApplyTooltip()
	restoringUI = true
	ApplyQuestLog()
	ApplyProfessions()
	restoringUI = nil
end

function M.RegisterEvents(plug)
	plug:RegisterEvent("TAXIMAP_OPENED", OnTaxiMapOpened)
	plug:RegisterEvent("PLAYER_CONTROL_LOST", OnControlLost)
	plug:RegisterEvent("PLAYER_CONTROL_GAINED", OnControlGained)
	plug:RegisterEvent("PLAYER_ENTERING_WORLD", function()
		if ES.IsRunning() then
			M:Apply()
			CheckFlightResume()
		end
	end)
	plug:RegisterEvent("TRADE_SKILL_SHOW", function()
		if ES.IsRunning() then ApplyProfessions() end
	end)
	plug:RegisterEvent("CRAFT_SHOW", function()
		if ES.IsRunning() then ApplyProfessions() end
	end)
	plug:RegisterEvent("ADDON_LOADED", function(_, _, name)
		if ES.IsRunning() and (name == "Blizzard_TradeSkillUI" or name == "Blizzard_CraftUI") then
			ApplyProfessions()
		end
	end)
end

if M.RegisterEvents then ES.AddEventRegistrar(M.RegisterEvents) end
