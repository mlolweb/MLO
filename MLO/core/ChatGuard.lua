-- MLO - core/ChatGuard.lua: hide the false chat-wait error and resend the stopped line
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...

local CG = {}
ns.ChatGuard = CG

local HOLD_AFTER = 10
local ERROR_WINDOW = 2
local RETRY_DELAY = 0.75

local started = false
local retrying = false
local retries = 0
local lastPlayer = nil
local lastPlayerAt = 0
local retryAt = nil
local handledAt = 0
local clearError = false
local restoreText = nil
local frame

local function now()
	if type(GetTime) == "function" then return GetTime() end
	return 0
end

local function isWaitError(text)
	if type(text) ~= "string" then return false end
	local low = string.lower(text)
	return string.find(low, "you must wait", 1, true) ~= nil
		and string.find(low, "speaking again", 1, true) ~= nil
end

-- 3.3.5 IM chat leaves the edit box shown at low alpha when nobody is typing.
-- IsShown/IsVisible stay true, so those must not count as the player typing.
local function boxHasFocus(box)
	if not box or not box.HasFocus then return false end
	return box:HasFocus()
end

local function chatBoxOpen()
	if type(ChatEdit_GetActiveWindow) == "function" then
		local box = ChatEdit_GetActiveWindow()
		if not box then return false end
		if box.HasFocus and not box:HasFocus() then return false end
		return true
	end
	if boxHasFocus(_G.ChatFrameEditBox) then return true end
	local windows = NUM_CHAT_WINDOWS or 10
	local i
	for i = 1, windows do
		if boxHasFocus(_G["ChatFrame" .. i .. "EditBox"]) then return true end
	end
	return false
end

function CG.HoldAddonChat()
	if chatBoxOpen() then return true end
	if lastPlayerAt > 0 and (now() - lastPlayerAt) < HOLD_AFTER then return true end
	return false
end

-- Channel messages are addon broadcasts. Everything else is the player's own chat.
-- Do not wrap ChatEdit_SendText: replacing it taints action-bar keybinds.
local function onChatSend(msg, chatType, language, target)
	if retrying or chatType == "CHANNEL" then return end
	if type(msg) ~= "string" or msg == "" then return end
	lastPlayer = {
		msg = msg,
		chatType = chatType or "SAY",
		language = language,
		target = target,
	}
	lastPlayerAt = now()
	retries = 0
end

local function restoreLine(text)
	if type(text) ~= "string" or text == "" then return end
	if type(ChatFrame_OpenChat) == "function" then
		pcall(ChatFrame_OpenChat, text)
	end
end

local function sendSaved()
	local saved = lastPlayer
	if not saved or type(SendChatMessage) ~= "function" then return end
	retrying = true
	pcall(SendChatMessage, saved.msg, saved.chatType, saved.language, saved.target)
	retrying = false
	lastPlayerAt = now()
end

local function onWaitError()
	if not lastPlayer then return false end
	if (now() - lastPlayerAt) > ERROR_WINDOW then return false end
	-- The same rejection can arrive as both UI_ERROR_MESSAGE and UIErrorsFrame:AddMessage.
	if handledAt > 0 and (now() - handledAt) < 0.2 then
		return true
	end
	handledAt = now()
	-- Clear and restore on the next frame. Doing it inside the error call taints
	-- the action-bar key that produced the message.
	clearError = true
	if retries >= 1 then
		restoreText = lastPlayer.msg
		return true
	end
	retries = 1
	retryAt = now() + RETRY_DELAY
	return true
end

local function onEvent(self, event, text)
	if event == "UI_ERROR_MESSAGE" or event == "CHAT_MSG_SYSTEM" then
		if isWaitError(text) then onWaitError() end
	end
end

local function onUpdate()
	if clearError then
		clearError = false
		local errors = _G.UIErrorsFrame
		if errors and errors.Clear then errors:Clear() end
	end
	if restoreText then
		local text = restoreText
		restoreText = nil
		restoreLine(text)
	end
	if not retryAt or now() < retryAt then return end
	retryAt = nil
	sendSaved()
end

function CG.Start()
	if started then return end
	if type(CreateFrame) ~= "function" then return end
	started = true
	if type(hooksecurefunc) == "function" then
		hooksecurefunc("SendChatMessage", onChatSend)
	end
	if type(ChatFrame_AddMessageEventFilter) == "function" then
		ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
			if isWaitError(msg) and lastPlayer and (now() - lastPlayerAt) <= ERROR_WINDOW then
				return true
			end
		end)
	end
	frame = CreateFrame("Frame")
	frame:SetScript("OnEvent", onEvent)
	frame:SetScript("OnUpdate", onUpdate)
	frame:RegisterEvent("UI_ERROR_MESSAGE")
	frame:RegisterEvent("CHAT_MSG_SYSTEM")
end
