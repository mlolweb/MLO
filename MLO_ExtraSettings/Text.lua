-- MLO Extra Settings - Text visibility and font sizes
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings

local M = {}
ES.RegisterModule("Text", M)

local ZONE_EVENTS = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }
local savedFonts = {} -- [fs] = { path, size, flags }

local function ApplyErrors()
	if not UIErrorsFrame then return end
	if ES.IsRunning() and ES.Get("HideErrorMessages") then
		UIErrorsFrame:UnregisterEvent("UI_ERROR_MESSAGE")
	else
		UIErrorsFrame:RegisterEvent("UI_ERROR_MESSAGE")
	end
end

local function ApplyZoneText()
	if not ZoneTextFrame or not SubZoneTextFrame then return end
	if ES.IsRunning() and ES.Get("HideZoneText") then
		ZoneTextFrame:UnregisterAllEvents()
		SubZoneTextFrame:UnregisterAllEvents()
		ZoneTextFrame:Hide()
		SubZoneTextFrame:Hide()
	else
		local _, e
		for _, e in ipairs(ZONE_EVENTS) do
			ZoneTextFrame:RegisterEvent(e)
			SubZoneTextFrame:RegisterEvent(e)
		end
	end
end

local actionTextHooked
local applyingActionText
local function ApplyActionText()
	if applyingActionText then return end
	applyingActionText = true
	local hideHot = ES.IsRunning() and ES.Get("HideKeybindText")
	local hideMacro = ES.IsRunning() and ES.Get("HideMacroText")
	local function patch(btn)
		if not btn then return end
		local name = btn:GetName()
		if not name then return end
		local hot = _G[name .. "HotKey"]
		local mac = _G[name .. "Name"]
		if hot then hot:SetAlpha(hideHot and 0 or 1) end
		if mac then mac:SetAlpha(hideMacro and 0 or 1) end
	end
	local i
	for i = 1, 12 do
		patch(_G["ActionButton" .. i])
		patch(_G["BonusActionButton" .. i])
		patch(_G["MultiBarBottomLeftButton" .. i])
		patch(_G["MultiBarBottomRightButton" .. i])
		patch(_G["MultiBarRightButton" .. i])
		patch(_G["MultiBarLeftButton" .. i])
	end
	if not actionTextHooked and type(hooksecurefunc) == "function" and ActionButton_Update then
		actionTextHooked = true
		hooksecurefunc("ActionButton_Update", function()
			if ES.IsRunning() and (ES.Get("HideKeybindText") or ES.Get("HideMacroText")) then
				ApplyActionText()
			end
		end)
	end
	applyingActionText = nil
end

-- Combat text calls :Show on every hit, so a one-shot Hide does not stick.
local function ApplyPortraitNumbers()
	local hide = ES.IsRunning() and ES.Get("NoHitIndicators")
	local function Bind(fs)
		if not fs then return end
		fs:SetAlpha(hide and 0 or 1)
		if hide then fs:Hide() end
		if not fs.MLOESHitHook then
			fs.MLOESHitHook = true
			hooksecurefunc(fs, "Show", function(self)
				if ES.IsRunning() and ES.Get("NoHitIndicators") then
					self:Hide()
				end
			end)
		end
	end
	Bind(PlayerHitIndicator)
	Bind(PetHitIndicator)
end

local function RememberFont(fs)
	if not fs or savedFonts[fs] then return end
	local path, size, flags = fs:GetFont()
	savedFonts[fs] = { path = path, size = size, flags = flags or "" }
end

local function RestoreFont(fs)
	local s = savedFonts[fs]
	if not fs or not s then return end
	fs:SetFont(s.path, s.size, s.flags)
end

local function SetMailFont(fs, path, size)
	if not fs or not fs.SetFont then return end
	size = tonumber(size) or 15
	path = path or "Fonts\\FRIZQT__.TTF"
	local ok = fs:SetFont(path, size, "")
	if not ok then
		fs:SetFont("Fonts\\FRIZQT__.TTF", size, "")
	end
end

local function ApplyFonts()
	local mailFS = { _G.OpenMailBodyText, _G.SendMailBodyEditBox, _G.MailFrameEditBox }
	local _, fs
	for _, fs in ipairs(mailFS) do
		if fs then RememberFont(fs) end
	end
	if QuestFont then RememberFont(QuestFont) end
	if QuestFontNormalSmall then RememberFont(QuestFontNormalSmall) end
	if ItemTextFontNormal then RememberFont(ItemTextFontNormal) end

	local mailOn = ES.IsRunning() and (ES.Get("MailFontChange") or ES.Get("MailFontStyle"))
	if mailOn then
		local size = tonumber(ES.Get("LeaPlusMailFontSize")) or 15
		local path = ES.Get("MailFontFile") or "Fonts\\FRIZQT__.TTF"
		local useSize = ES.Get("MailFontChange") and size or nil
		local usePath = ES.Get("MailFontStyle") and path or nil
		for _, fs in ipairs(mailFS) do
			if fs then
				local curPath, curSize = fs:GetFont()
				SetMailFont(fs, usePath or curPath, useSize or curSize or 15)
			end
		end
	else
		for _, fs in ipairs(mailFS) do RestoreFont(fs) end
	end

	if ES.IsRunning() and ES.Get("QuestFontChange") and QuestFont then
		local qsize = tonumber(ES.Get("LeaPlusQuestFontSize")) or 15
		local f = QuestFont:GetFont()
		QuestFont:SetFont(f, qsize)
		if QuestFontNormalSmall then QuestFontNormalSmall:SetFont(f, qsize) end
	else
		RestoreFont(QuestFont)
		RestoreFont(QuestFontNormalSmall)
	end

	if ES.IsRunning() and ES.Get("BookFontChange") and ItemTextFontNormal then
		local bsize = tonumber(ES.Get("LeaPlusBookFontSize")) or 15
		local f = ItemTextFontNormal:GetFont()
		ItemTextFontNormal:SetFont(f, bsize)
	else
		RestoreFont(ItemTextFontNormal)
	end
end

function M:Apply()
	ApplyErrors()
	ApplyZoneText()
	ApplyActionText()
	ApplyPortraitNumbers()
	ApplyFonts()
end

function M:Refresh()
	self:Apply()
end

function M:Enable()
	self:Apply()
end

function M:Disable()
	ApplyErrors()
	ApplyZoneText()
	ApplyActionText()
	ApplyPortraitNumbers()
	ApplyFonts()
end

function M.RegisterEvents(plug)
	plug:RegisterEvent("PLAYER_ENTERING_WORLD", function()
		if ES.IsRunning() then M:Apply() end
	end)
	plug:RegisterEvent("ACTIONBAR_SLOT_CHANGED", function()
		if ES.IsRunning() then ApplyActionText() end
	end)
	plug:RegisterEvent("ACTIONBAR_PAGE_CHANGED", function()
		if ES.IsRunning() then ApplyActionText() end
	end)
	plug:RegisterEvent("UPDATE_BONUS_ACTIONBAR", function()
		if ES.IsRunning() then ApplyActionText() end
	end)
	plug:RegisterEvent("MAIL_SHOW", function()
		if ES.IsRunning() then ApplyFonts() end
	end)
	local function RefreshFonts()
		if ES.IsRunning() then ApplyFonts() end
	end
	plug:RegisterEvent("QUEST_DETAIL", RefreshFonts)
	plug:RegisterEvent("QUEST_PROGRESS", RefreshFonts)
	plug:RegisterEvent("QUEST_COMPLETE", RefreshFonts)
	plug:RegisterEvent("QUEST_GREETING", RefreshFonts)
	plug:RegisterEvent("ITEM_TEXT_BEGIN", RefreshFonts)
	plug:RegisterEvent("ITEM_TEXT_READY", RefreshFonts)
end

if M.RegisterEvents then ES.AddEventRegistrar(M.RegisterEvents) end
