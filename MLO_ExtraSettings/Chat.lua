-- MLO Extra Settings - Chat frame/layout/mechanics (message filters: Chat Filter plugin)
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings

local M = {}
ES.RegisterModule("Chat", M)

local DEFAULT_CHAT_FONT_HEIGHTS = { 12, 14, 16, 18 }
local MORE_CHAT_FONT_HEIGHTS = { 10, 12, 14, 16, 18, 20, 22, 24, 26, 28 }
local chatButtonHost
local chatButtonSaved = {}
local chatButtonHooked = {}
local chatButtonReparenting
local savedClamp = {}
local CLASS_COLOR_GROUPS = {
	"SAY", "EMOTE", "YELL", "GUILD", "OFFICER", "WHISPER",
	"PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING",
	"BATTLEGROUND", "BATTLEGROUND_LEADER",
	"CHANNEL1", "CHANNEL2", "CHANNEL3", "CHANNEL4", "CHANNEL5",
}
local STICKY_TYPES = { "SAY", "PARTY", "RAID", "GUILD", "OFFICER", "WHISPER", "CHANNEL" }

-- Hide by parking frames on a hidden host. Do not Hide() and then hook Show()
-- to Hide() again: chat addons Show the same buttons, and that fight can freeze
-- the client.
local function ChatButtonsWantedHidden()
	return ES.IsRunning() and ES.Get("NoChatButtons")
end

local function ChatButtonHost()
	if not chatButtonHost then
		chatButtonHost = CreateFrame("Frame", "MLOESChatButtonHost", UIParent)
		chatButtonHost:Hide()
	end
	return chatButtonHost
end

local function ChatButtonFrames()
	local list = {}
	local function add(frame)
		if frame then list[#list + 1] = frame end
	end
	local i
	for i = 1, NUM_CHAT_WINDOWS do
		add(_G["ChatFrame" .. i .. "ButtonFrame"])
		add(_G["ChatFrame" .. i .. "ButtonFrameUpButton"])
		add(_G["ChatFrame" .. i .. "ButtonFrameDownButton"])
		add(_G["ChatFrame" .. i .. "ButtonFrameBottomButton"])
		add(_G["ChatFrame" .. i .. "ButtonFrameMinimizeButton"])
	end
	add(ChatFrameMenuButton)
	add(FriendsMicroButton)
	return list
end

local function ParkChatButton(frame)
	if not frame then return end
	local host = ChatButtonHost()
	if not chatButtonSaved[frame] then
		chatButtonSaved[frame] = {
			parent = frame.GetParent and frame:GetParent() or nil,
			mouse = (not frame.IsMouseEnabled) or frame:IsMouseEnabled(),
		}
	end
	if frame.GetParent and frame:GetParent() ~= host then
		chatButtonReparenting = true
		frame:SetParent(host)
		chatButtonReparenting = nil
	end
	if frame.EnableMouse then frame:EnableMouse(false) end
end

local function RestoreChatButton(frame)
	local saved = frame and chatButtonSaved[frame]
	if not saved then return end
	chatButtonReparenting = true
	if frame.SetParent then frame:SetParent(saved.parent or UIParent) end
	chatButtonReparenting = nil
	if frame.EnableMouse then frame:EnableMouse(saved.mouse and true or false) end
	chatButtonSaved[frame] = nil
end

local function KeepChatButtonParked(frame)
	if not frame or chatButtonHooked[frame] then return end
	if type(hooksecurefunc) ~= "function" then return end
	chatButtonHooked[frame] = true
	hooksecurefunc(frame, "SetParent", function(self, parent)
		if chatButtonReparenting then return end
		if not ChatButtonsWantedHidden() then return end
		if parent ~= chatButtonHost then
			ParkChatButton(self)
		end
	end)
end

local function EnsureChatButtonHooks()
	local frames = ChatButtonFrames()
	local i
	for i = 1, #frames do
		KeepChatButtonParked(frames[i])
	end
end

local function ApplyChatButtons(forceShow)
	local hide = not forceShow and ChatButtonsWantedHidden()
	EnsureChatButtonHooks()
	local frames = ChatButtonFrames()
	local i
	if hide then
		for i = 1, #frames do
			ParkChatButton(frames[i])
		end
	else
		for i = 1, #frames do
			RestoreChatButton(frames[i])
		end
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

-- FCF_Close undocks the combat log and strips its message groups, so the tab
-- cannot be brought back by unchecking the option. Hide the docked tab instead.
-- Restore must put scale, height and dock position back: this client parks
-- ChatFrame2Tab at x=0 on UPDATE_CHAT_WINDOWS, which lays Combat over General.
local combatLogHooks
local combatLogTabHiddenByUs
local combatLogTabHeight
local combatLogRestored
local combatLogDockFix
local combatLogDockFixing

local function CombatLogTab()
	return _G.ChatFrame2Tab
end

local function CombatLogWantedHidden()
	return ES.IsRunning() and ES.Get("NoCombatLogTab")
end

local function CombatLogClosed()
	local frame = _G.ChatFrame2
	local tab = CombatLogTab()
	if not frame then return false end
	if tab and tab.IsShown and not tab:IsShown() then return true end
	local list = frame.messageTypeList
	if type(list) == "table" and not list[1] then return true end
	return false
end

local function HideCombatLogTab()
	local frame = _G.ChatFrame2
	local tab = CombatLogTab()
	if not frame or not tab then return end
	if not frame.isDocked then return end
	if not combatLogTabHeight and tab.GetHeight then
		local h = tab:GetHeight()
		if h and h > 1 then combatLogTabHeight = h end
	end
	if tab.EnableMouse then tab:EnableMouse(false) end
	if tab.SetText then tab:SetText(" ") end
	if tab.SetScale then tab:SetScale(0.01) end
	if tab.SetWidth then tab:SetWidth(0.01) end
	if tab.SetHeight then tab:SetHeight(0.01) end
	combatLogTabHiddenByUs = true
	combatLogRestored = nil
	if combatLogDockFix then combatLogDockFix:Hide() end
end

local function RestoreCombatLogTab()
	local frame = _G.ChatFrame2
	local tab = CombatLogTab()
	if tab then
		if tab.SetScale then tab:SetScale(1) end
		if tab.SetHeight then tab:SetHeight(combatLogTabHeight or 32) end
		if tab.EnableMouse then tab:EnableMouse(true) end
		if tab.Show then tab:Show() end
	end
	local name = _G.COMBAT_LOG or "Combat Log"
	if frame and type(FCF_SetWindowName) == "function" then
		pcall(FCF_SetWindowName, frame, name, 1)
	elseif tab and tab.SetText then
		tab:SetText(name)
	end
	if tab and type(PanelTemplates_TabResize) == "function" then
		pcall(PanelTemplates_TabResize, tab, tab.sizePadding or 0)
	end
end

local function DockCombatLogTab()
	if combatLogDockFixing then return end
	combatLogDockFixing = true
	RestoreCombatLogTab()
	local frame = _G.ChatFrame2
	if frame and frame.isDocked and type(FCF_DockUpdate) == "function" then
		pcall(FCF_DockUpdate)
	end
	combatLogDockFixing = nil
	combatLogTabHiddenByUs = nil
	combatLogRestored = true
end

local function QueueCombatLogDockFix()
	if CombatLogWantedHidden() then return end
	if not combatLogDockFix then
		combatLogDockFix = CreateFrame("Frame")
		combatLogDockFix:Hide()
		combatLogDockFix:SetScript("OnUpdate", function(self, elapsed)
			if not elapsed or elapsed <= 0 then return end
			self:Hide()
			if CombatLogWantedHidden() then return end
			DockCombatLogTab()
		end)
	end
	combatLogDockFix:Show()
end

local function RestoreCombatLog()
	local frame = _G.ChatFrame2
	if not frame then return end
	RestoreCombatLogTab()
	if type(SetChatWindowShown) == "function" then
		pcall(SetChatWindowShown, 2, 1)
	end
	if not frame.isDocked and type(FCF_DockFrame) == "function" then
		pcall(FCF_DockFrame, frame, 2)
	end
	if not frame.isDocked and frame.Show then
		frame:Show()
	end
	local list = frame.messageTypeList
	if type(ChatFrame_ActivateCombatMessages) == "function" and (type(list) ~= "table" or not list[1]) then
		pcall(ChatFrame_ActivateCombatMessages, frame)
	end
	DockCombatLogTab()
	QueueCombatLogDockFix()
	if type(Blizzard_CombatLog_Update_QuickButtons) == "function" then
		pcall(Blizzard_CombatLog_Update_QuickButtons)
	end
end

local function ApplyCombatLogTab(forceShow)
	if not forceShow and CombatLogWantedHidden() then
		-- Already closed by the old FCF_Close path: leave it closed while hidden.
		if CombatLogClosed() then return end
		HideCombatLogTab()
		return
	end
	if CombatLogClosed() then
		RestoreCombatLog()
		return
	end
	if combatLogTabHiddenByUs or combatLogRestored then
		DockCombatLogTab()
		QueueCombatLogDockFix()
	end
end

local function EnsureCombatLogHooks()
	if combatLogHooks then return end
	combatLogHooks = true
	if type(hooksecurefunc) == "function" then
		hooksecurefunc("FCF_SetTabPosition", function(chatFrame)
			if chatFrame ~= _G.ChatFrame2 or combatLogDockFixing then return end
			if CombatLogWantedHidden() then
				if not CombatLogClosed() then HideCombatLogTab() end
				return
			end
			-- Blizzard parks the docked combat log tab at x=0; put it back.
			if chatFrame.isDocked and (combatLogTabHiddenByUs or combatLogRestored) then
				QueueCombatLogDockFix()
			end
		end)
	end
end

local function ApplyChat()
	EnsureCombatLogHooks()
	ApplyCombatLogTab()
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

-- StartSizing captures the mouse on ChatFrame1, so the tab often never sees
-- OnDragStop / OnMouseUp. Watch the button and always stop sizing on release.
local resizeHooked
local easySizing
local easyWatch

local function StopEasyResize()
	if not easySizing then
		if easyWatch then easyWatch:Hide() end
		return
	end
	local f = _G.ChatFrame1
	easySizing = nil
	if f and f.StopMovingOrSizing then
		f:StopMovingOrSizing()
	end
	if f and type(FCF_SavePositionAndDimensions) == "function" then
		pcall(FCF_SavePositionAndDimensions, f)
	end
	if easyWatch then easyWatch:Hide() end
end

local function StartEasyWatch()
	if not easyWatch then
		easyWatch = CreateFrame("Frame")
		easyWatch:Hide()
		easyWatch:SetScript("OnUpdate", function()
			if not easySizing then
				easyWatch:Hide()
				return
			end
			if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then
				StopEasyResize()
			end
		end)
	end
	easyWatch:Show()
end

local function BeginEasyResize()
	if not ES.IsRunning() or not ES.Get("UseEasyChatResizing") then return end
	local f = _G.ChatFrame1
	if not f or not f.isLocked then return end
	if easySizing then return end
	easySizing = true
	if f.SetResizable then f:SetResizable(true) end
	f:StartSizing("TOP")
	StartEasyWatch()
end

local function AddFrameScript(frame, script, fn, allowSet)
	if not frame or not fn then return end
	local existing = frame.GetScript and frame:GetScript(script)
	if existing and frame.HookScript then
		frame:HookScript(script, fn)
	elseif allowSet and frame.SetScript then
		frame:SetScript(script, fn)
	end
end

local function SetupEasyResize()
	if resizeHooked then return end
	local tab = _G.ChatFrame1Tab
	local f = _G.ChatFrame1
	if not tab or not f then return end
	resizeHooked = true
	AddFrameScript(tab, "OnMouseDown", function(_, button)
		if button == "LeftButton" then BeginEasyResize() end
	end, true)
	AddFrameScript(tab, "OnDragStart", function()
		BeginEasyResize()
	end, true)
	AddFrameScript(tab, "OnMouseUp", function(_, button)
		if button == "LeftButton" then StopEasyResize() end
	end, true)
	AddFrameScript(tab, "OnDragStop", function()
		StopEasyResize()
	end, true)
	-- Do not replace ChatFrame1 scripts; the mouse-up watcher covers capture loss.
	AddFrameScript(f, "OnMouseUp", function(_, button)
		if button == "LeftButton" then StopEasyResize() end
	end, false)
end

local recentHooked
local function EnsureRecentCopyFrame()
	local copy = _G.MLOESChatCopy
	if copy then return copy end

	copy = CreateFrame("Frame", "MLOESChatCopy", UIParent)
	copy:SetWidth(500)
	copy:SetHeight(300)
	copy:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
	copy:SetFrameStrata("DIALOG")
	copy:SetToplevel(true)
	copy:SetMovable(true)
	copy:SetClampedToScreen(true)
	copy:EnableMouse(true)
	ns.Theme.Backdrop(copy, { 0.08, 0.08, 0.1, 0.95 }, { 0.3, 0.3, 0.35, 1 })

	local titleBar = CreateFrame("Frame", nil, copy)
	titleBar:SetPoint("TOPLEFT", 4, -4)
	titleBar:SetPoint("TOPRIGHT", -28, -4)
	titleBar:SetHeight(22)
	titleBar:EnableMouse(true)
	-- OnMouseDown/Up is more reliable than RegisterForDrag on plain Frames in 3.3.5.
	titleBar:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" then
			copy:StartMoving()
		end
	end)
	titleBar:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" then
			copy:StopMovingOrSizing()
		end
	end)

	copy.title = ns.Theme.Text(titleBar, 12)
	copy.title:SetPoint("LEFT", 6, 0)
	copy.title:SetText("Recent chat")

	local close = CreateFrame("Button", nil, copy, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	close:SetScript("OnMouseDown", function()
		-- Don't let title-bar drag steal the close click.
		copy:StopMovingOrSizing()
	end)

	copy.scroll = CreateFrame("ScrollFrame", "MLOESChatCopyScroll", copy, "UIPanelScrollFrameTemplate")
	copy.scroll:SetPoint("TOPLEFT", 8, -28)
	copy.scroll:SetPoint("BOTTOMRIGHT", -28, 8)

	copy.edit = CreateFrame("EditBox", "MLOESChatCopyEdit", copy.scroll)
	copy.edit:SetMultiLine(true)
	copy.edit:SetFontObject(ChatFontNormal)
	copy.edit:SetWidth(450)
	copy.edit:SetAutoFocus(false)
	copy.edit:SetMaxLetters(0)
	copy.edit:SetTextInsets(4, 4, 4, 4)
	copy.scroll:SetScrollChild(copy.edit)
	copy.edit:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
		copy:Hide()
	end)
	copy.edit:SetScript("OnCursorChanged", function(self, x, y, w, h)
		if copy._scrolling then return end
		copy._scrolling = true
		local top = copy.scroll:GetVerticalScroll()
		local height = copy.scroll:GetHeight() or 0
		y = -(y or 0)
		if y < top then
			copy.scroll:SetVerticalScroll(y)
		elseif y + (h or 0) > top + height then
			copy.scroll:SetVerticalScroll(y + (h or 0) - height)
		end
		copy._scrolling = nil
	end)
	copy:SetScript("OnHide", function(self)
		self:SetScript("OnUpdate", nil)
		self._scrollTries = nil
		if self.edit then self.edit:ClearFocus() end
	end)

	-- Esc closes via special frames list.
	local found
	for i = 1, #(UISpecialFrames or {}) do
		if UISpecialFrames[i] == "MLOESChatCopy" then found = true break end
	end
	if not found then tinsert(UISpecialFrames, "MLOESChatCopy") end

	_G.MLOESChatCopy = copy
	return copy
end

-- 3.3.5 EditBox caret walks can freeze on chat markup, links, and a trailing
-- colour escape. Keep the copy text plain.
local function PlainChatLine(msg)
	if type(msg) ~= "string" or msg == "" then return nil end
	msg = string.gsub(msg, "|T.-|t", "")
	msg = string.gsub(msg, "|H.-|h(.-)|h", "%1")
	msg = string.gsub(msg, "|c%x%x%x%x%x%x%x%x", "")
	msg = string.gsub(msg, "|r", "")
	msg = string.gsub(msg, "|n", " ")
	msg = string.gsub(msg, "|", "||")
	if msg == "" then return nil end
	return msg
end

-- Build text from the live chat frame (3.3.5 has GetNumMessages / GetMessageInfo).
local function CollectRecentChat(frame)
	local lines = {}
	if frame and frame.GetNumMessages and frame.GetMessageInfo then
		local num = frame:GetNumMessages() or 0
		local start = 1
		if num > 128 then start = num - 127 end
		local i
		for i = start, num do
			local msg = PlainChatLine(frame:GetMessageInfo(i))
			if msg then
				lines[#lines + 1] = msg
			end
		end
	end
	if #lines == 0 then
		return "(No chat messages in this window yet.)", 0
	end
	return table.concat(lines, "\n"), #lines
end

local function ScrollRecentToBottom(copy)
	if not copy or not copy.scroll or not copy.edit then return end
	if copy.scroll.UpdateScrollChildRect then
		copy.scroll:UpdateScrollChildRect()
	end
	local range = 0
	if copy.scroll.GetVerticalScrollRange then
		range = copy.scroll:GetVerticalScrollRange() or 0
	end
	if range <= 0 then
		local eh = copy.edit:GetHeight() or 0
		local sh = copy.scroll:GetHeight() or 0
		range = math.max(0, eh - sh)
	end
	copy.scroll:SetVerticalScroll(range)
end

local function ShowRecentChat(frame)
	local copy = EnsureRecentCopyFrame()
	if copy:IsShown() then copy:Hide() end

	local text, count = CollectRecentChat(frame)
	local name = (frame and frame.GetName and frame:GetName()) or "Chat"
	copy.title:SetText("Recent chat — " .. tostring(name) .. " (" .. count .. ")")

	local w = math.max(200, (copy:GetWidth() or 500) - 50)
	copy.edit:SetWidth(w)
	copy.edit:SetText("")
	copy.edit:SetText(text)

	copy:Show()
	if copy.edit.ClearFocus then copy.edit:ClearFocus() end
	-- Do not HighlightText or jump the caret to the end: that walk freezes 3.3.5
	-- when a chat line still has markup. Scroll after layout settles.
	ScrollRecentToBottom(copy)
	copy._scrollTries = 0
	copy:SetScript("OnUpdate", function(self, elapsed)
		if not elapsed or elapsed <= 0 then return end
		self._scrollTries = (self._scrollTries or 0) + 1
		ScrollRecentToBottom(self)
		if self._scrollTries >= 3 then
			self:SetScript("OnUpdate", nil)
			self._scrollTries = nil
		end
	end)
end

local function SetupRecent()
	if recentHooked then return end
	recentHooked = true
	local i
	for i = 1, NUM_CHAT_WINDOWS do
		local tab = _G["ChatFrame" .. i .. "Tab"]
		if tab then
			tab:HookScript("OnClick", function(self)
				if not ES.IsRunning() or not ES.Get("RecentChatWindow") then return end
				if not IsControlKeyDown() then return end
				ShowRecentChat(_G["ChatFrame" .. i])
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
	StopEasyResize()
	ApplyCombatLogTab(true)
	ApplyChatButtons(true)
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
	plug:RegisterEvent("UPDATE_CHAT_WINDOWS", function()
		if ES.IsRunning() then
			ApplyCombatLogTab()
			ApplyChatButtons()
		end
	end)
end

if M.RegisterEvents then ES.AddEventRegistrar(M.RegisterEvents) end
