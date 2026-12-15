-- MLO Extra Settings - Chat frame/layout/mechanics (no message filters)
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local ES = ns.ExtraSettings

local M = {}
ES.RegisterModule("Chat", M)

local DEFAULT_CHAT_FONT_HEIGHTS = { 12, 14, 16, 18 }
local MORE_CHAT_FONT_HEIGHTS = { 10, 12, 14, 16, 18, 20, 22, 24, 26, 28 }
local chatButtonHooks
local savedClamp = {}
local CLASS_COLOR_GROUPS = {
	"SAY", "EMOTE", "YELL", "GUILD", "OFFICER", "WHISPER",
	"PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING",
	"BATTLEGROUND", "BATTLEGROUND_LEADER",
	"CHANNEL1", "CHANNEL2", "CHANNEL3", "CHANNEL4", "CHANNEL5",
}
local STICKY_TYPES = { "SAY", "PARTY", "RAID", "GUILD", "OFFICER", "WHISPER", "CHANNEL" }

local function ApplyChatButtons()
	local hide = ES.IsRunning() and ES.Get("NoChatButtons")
	local i
	for i = 1, NUM_CHAT_WINDOWS do
		local bf = _G["ChatFrame" .. i .. "ButtonFrame"]
		if bf then
			if hide then bf:Hide() else bf:Show() end
		end
		local up = _G["ChatFrame" .. i .. "ButtonFrameUpButton"]
		local down = _G["ChatFrame" .. i .. "ButtonFrameDownButton"]
		local bot = _G["ChatFrame" .. i .. "ButtonFrameBottomButton"]
		if up then if hide then up:Hide() else up:Show() end end
		if down then if hide then down:Hide() else down:Show() end end
		if bot then if hide then bot:Hide() else bot:Show() end end
	end
	if ChatFrameMenuButton then
		if hide then ChatFrameMenuButton:Hide() else ChatFrameMenuButton:Show() end
	end
	if FriendsMicroButton then
		if hide then FriendsMicroButton:Hide() else FriendsMicroButton:Show() end
	end

	if hide and not chatButtonHooks then
		chatButtonHooks = true
		local function KeepHidden(frame)
			if not frame then return end
			hooksecurefunc(frame, "Show", function()
				if ES.IsRunning() and ES.Get("NoChatButtons") then
					frame:Hide()
				end
			end)
		end
		for i = 1, NUM_CHAT_WINDOWS do
			KeepHidden(_G["ChatFrame" .. i .. "ButtonFrame"])
		end
		KeepHidden(ChatFrameMenuButton)
		KeepHidden(FriendsMicroButton)
	end
end

local function ApplyFontSizes()
	if ES.IsRunning() and ES.Get("MoreFontSizes") then
		CHAT_FONT_HEIGHTS = MORE_CHAT_FONT_HEIGHTS
	else
		CHAT_FONT_HEIGHTS = DEFAULT_CHAT_FONT_HEIGHTS
	end
end

local function RestoreEditBoxes()
	local i
	for i = 1, NUM_CHAT_WINDOWS do
		local eb = _G["ChatFrame" .. i .. "EditBox"]
		local f = _G["ChatFrame" .. i]
		if eb and f then
			eb:ClearAllPoints()
			eb:SetPoint("TOPLEFT", f, "BOTTOMLEFT", -5, -2)
			eb:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 5, -2)
		end
	end
end

local function ApplyChatLayout()
	local i
	if ES.IsRunning() and ES.Get("UnclampChat") then
		for i = 1, NUM_CHAT_WINDOWS do
			local f = _G["ChatFrame" .. i]
			if f then
				if not savedClamp[i] then
					local l, r, t, b = f:GetClampRectInsets()
					savedClamp[i] = { l or 0, r or 0, t or 0, b or 0 }
				end
				f:SetClampRectInsets(0, 0, 0, 0)
			end
		end
	else
		for i = 1, NUM_CHAT_WINDOWS do
			local f = _G["ChatFrame" .. i]
			local s = savedClamp[i]
			if f and s then
				f:SetClampRectInsets(s[1], s[2], s[3], s[4])
			end
		end
	end

	if ES.IsRunning() and ES.Get("MoveChatEditBoxToTop") then
		for i = 1, NUM_CHAT_WINDOWS do
			local eb = _G["ChatFrame" .. i .. "EditBox"]
			local f = _G["ChatFrame" .. i]
			if eb and f then
				eb:ClearAllPoints()
				eb:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 3)
				eb:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, 3)
			end
		end
	else
		RestoreEditBoxes()
	end

	local stickyVal = (ES.IsRunning() and ES.Get("NoStickyChat")) and 0 or 1
	local _, st
	for _, st in ipairs(STICKY_TYPES) do
		if ChatTypeInfo[st] then ChatTypeInfo[st].sticky = stickyVal end
	end

	if ES.IsRunning() and ES.Get("UseArrowKeysInChat") then
		for i = 1, NUM_CHAT_WINDOWS do
			local eb = _G["ChatFrame" .. i .. "EditBox"]
			if eb then eb:SetAltArrowKeyMode(false) end
		end
	else
		for i = 1, NUM_CHAT_WINDOWS do
			local eb = _G["ChatFrame" .. i .. "EditBox"]
			if eb then eb:SetAltArrowKeyMode(true) end
		end
	end

	local fade = not (ES.IsRunning() and ES.Get("NoChatFade"))
	for i = 1, NUM_CHAT_WINDOWS do
		local f = _G["ChatFrame" .. i]
		if f then f:SetFading(fade) end
	end

	if ES.IsRunning() and ES.Get("UnivGroupColor") then
		ChangeChatColor("RAID", 0.67, 0.67, 1)
		ChangeChatColor("RAID_LEADER", 0.67, 0.67, 1)
	else
		ChangeChatColor("RAID", 1, 0.5, 0)
		ChangeChatColor("RAID_LEADER", 1, 0.28, 0.04)
	end

	if ToggleChatColorNamesByClassGroup then
		local on = ES.IsRunning() and ES.Get("ClassColorsInChat")
		local g
		for _, g in ipairs(CLASS_COLOR_GROUPS) do
			ToggleChatColorNamesByClassGroup(on and true or false, g)
		end
	end

end

-- SetMaxLines wipes chat history in 3.3.5. Only call it to raise the cap, or to
-- put it back after we raised it. Never stamp the default 128 on login.
local appliedMaxLines
local function SetAllMaxLines(n)
	local i
	for i = 1, NUM_CHAT_WINDOWS do
		local f = _G["ChatFrame" .. i]
		if f and f.SetMaxLines then f:SetMaxLines(n) end
	end
end

local function ApplyMaxChatLines()
	if ES.IsRunning() and ES.Get("MaxChatHstory") then
		if appliedMaxLines == 4096 then return end
		appliedMaxLines = 4096
		SetAllMaxLines(4096)
		return
	end
	if appliedMaxLines == 4096 then
		appliedMaxLines = nil
		SetAllMaxLines(128)
	end
end

local function ApplyChat()
	if ES.IsRunning() and ES.Get("NoCombatLogTab") and ChatFrame2 and FCF_Close then
		pcall(FCF_Close, ChatFrame2)
	end
	ApplyChatButtons()
	ApplyFontSizes()
	ApplyChatLayout()
end

hooksecurefunc("SetItemRef", function(link, text, button)
	if not ES.IsRunning() or not ES.Get("AltClickInv") then return end
	if not IsAltKeyDown() then return end
	local name = string.match(link or "", "^player:([^:]+)")
	if name then InviteUnit(name) end
end)

local resizeHooked
local function SetupEasyResize()
	if resizeHooked then return end
	resizeHooked = true
	local tab = _G["ChatFrame1Tab"]
	if not tab then return end
	tab:HookScript("OnDragStart", function(self)
		if not ES.IsRunning() or not ES.Get("UseEasyChatResizing") then return end
		local f = ChatFrame1
		if f and f.isLocked then
			f:StartSizing("TOP")
		end
	end)
end

local recentHooked
local function SetupRecent()
	if recentHooked then return end
	recentHooked = true
	local i
	for i = 1, NUM_CHAT_WINDOWS do
		local cf = _G["ChatFrame" .. i]
		if cf and not cf.MLOESHistHook then
			cf.MLOESHistHook = true
			cf.MLOESHistory = {}
			hooksecurefunc(cf, "AddMessage", function(self, text)
				if not ES.IsRunning() or not ES.Get("RecentChatWindow") then return end
				local buf = self.MLOESHistory
				if type(buf) ~= "table" then return end
				buf[#buf + 1] = tostring(text or "")
				while #buf > 200 do table.remove(buf, 1) end
			end)
		end
		local tab = _G["ChatFrame" .. i .. "Tab"]
		if tab then
			tab:HookScript("OnClick", function(self, btn)
				if not ES.IsRunning() or not ES.Get("RecentChatWindow") then return end
				if not IsControlKeyDown() then return end
				local frame = _G["ChatFrame" .. i]
				if not frame then return end
				local copy = _G.MLOESChatCopy
				if not copy then
					copy = CreateFrame("Frame", "MLOESChatCopy", UIParent)
					copy:SetWidth(500)
					copy:SetHeight(300)
					copy:SetPoint("CENTER")
					copy:SetFrameStrata("DIALOG")
					ns.Theme.Backdrop(copy, { 0.08, 0.08, 0.1, 0.95 }, { 0.3, 0.3, 0.35, 1 })
					copy.scroll = CreateFrame("ScrollFrame", nil, copy)
					copy.scroll:SetPoint("TOPLEFT", 8, -28)
					copy.scroll:SetPoint("BOTTOMRIGHT", -8, 8)
					copy.edit = CreateFrame("EditBox", nil, copy.scroll)
					copy.edit:SetMultiLine(true)
					copy.edit:SetFontObject(ChatFontNormal)
					copy.edit:SetWidth(470)
					copy.edit:SetAutoFocus(false)
					copy.scroll:SetScrollChild(copy.edit)
					copy.title = ns.Theme.Text(copy, 12)
					copy.title:SetPoint("TOPLEFT", 8, -8)
					copy.title:SetText("Recent chat")
					local close = CreateFrame("Button", nil, copy, "UIPanelCloseButton")
					close:SetPoint("TOPRIGHT", 0, 0)
					tinsert(UISpecialFrames, "MLOESChatCopy")
					_G.MLOESChatCopy = copy
				end
				local buf = frame.MLOESHistory
				if type(buf) == "table" and #buf > 0 then
					copy.edit:SetText(table.concat(buf, "\n"))
				else
					copy.edit:SetText("(No buffered chat yet. Messages are recorded after this feature is enabled.)")
				end
				copy:Show()
			end)
		end
	end
end

function M:Apply()
	ApplyChat()
	ApplyMaxChatLines()
	SetupEasyResize()
	SetupRecent()
end

local CHAT_KEYS = {
	NoChatButtons = true,
	MoreFontSizes = true,
	MaxChatHstory = true,
	UseEasyChatResizing = true,
	NoCombatLogTab = true,
	UnclampChat = true,
	MoveChatEditBoxToTop = true,
	NoStickyChat = true,
	UseArrowKeysInChat = true,
	NoChatFade = true,
	ClassColorsInChat = true,
	UnivGroupColor = true,
	RecentChatWindow = true,
	AltClickInv = true,
}

function M:Refresh(key)
	if key == "NoChatButtons" then
		ApplyChatButtons()
		return
	end
	if key == "MoreFontSizes" then
		ApplyFontSizes()
		return
	end
	if key == "MaxChatHstory" then
		ApplyMaxChatLines()
		return
	end
	-- Ignore non-chat keys (e.g. Manage frames) — full Apply used to call SetMaxLines and wipe chat.
	if key and not CHAT_KEYS[key] then return end
	ApplyChat()
	SetupEasyResize()
	SetupRecent()
end

function M:Enable()
	self:Apply()
end

function M:Disable()
	ApplyChatButtons()
	ApplyFontSizes()
	ApplyChatLayout()
	if appliedMaxLines == 4096 then
		appliedMaxLines = nil
		SetAllMaxLines(128)
	end
	if _G.MLOESChatCopy then _G.MLOESChatCopy:Hide() end
end

function M.RegisterEvents(plug)
	plug:RegisterEvent("PLAYER_ENTERING_WORLD", function()
		if ES.IsRunning() then M:Apply() end
	end)
end

if M.RegisterEvents then ES.AddEventRegistrar(M.RegisterEvents) end
