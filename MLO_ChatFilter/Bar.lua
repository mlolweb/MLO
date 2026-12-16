-- MLO Chat Filter - chat-tab filter button bar
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local CF = ns.ChatFilter or {}
ns.ChatFilter = CF

local host, allBtn, barFrame
local buttonPool = {}
local layoutWidth = nil
local BAR_RISE = 30
local tabsHooked = false
local draggingBar = false

local BUTTON_BACKDROP = {
	bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 8,
	insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

local function Paint(btn, on)
	if on then
		btn:SetBackdropColor(0.12, 0.42, 0.16, 0.95)
		btn:SetBackdropBorderColor(0.45, 0.85, 0.45, 1)
		btn.label:SetTextColor(1, 1, 1)
	else
		btn:SetBackdropColor(0.28, 0.28, 0.28, 0.9)
		btn:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
		btn.label:SetTextColor(0.78, 0.78, 0.78)
	end
end

local function SelectedChatFrame()
	local f
	if GENERAL_CHAT_DOCK and FCFDock_GetSelectedWindow then
		f = FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)
	end
	return f or SELECTED_DOCK_FRAME or SELECTED_CHAT_FRAME or DEFAULT_CHAT_FRAME
end
CF.SelectedChatFrame = SelectedChatFrame

local function HideTooltip()
	if GameTooltip then GameTooltip:Hide() end
end

local function ButtonTooltip(self)
	local channels = CF.GetRuntimeChannels and CF.GetRuntimeChannels() or {}
	local ch = channels[self.channelIndex]
	if not ch or not GameTooltip then return end
	local stats = CF.GetStats and CF.GetStats() or { buttons = {} }
	GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
	GameTooltip:AddLine(CF.Esc(ch.name), 1, 0.82, 0)
	if ch.on then
		GameTooltip:AddLine("Allowed (green): matching lines are shown", 0.4, 1, 0.4)
	else
		GameTooltip:AddLine("Hidden (grey): matching lines are hidden", 0.7, 0.7, 0.7)
	end
	GameTooltip:AddLine("Channels: " .. (CF.SCOPE_LABEL[ch.scope] or "All"), 1, 1, 1)
	GameTooltip:AddLine("Rules: " .. (ch.text ~= "" and CF.Esc(ch.text) or "(none)"), 0.8, 0.8, 0.8, true)
	GameTooltip:AddLine("Hidden this session: " .. (stats.buttons[ch.name] or 0), 1, 1, 1)
	GameTooltip:AddLine("Click to toggle.", 0.5, 0.5, 0.5)
	GameTooltip:Show()
end

local RebuildButtons

local function PlaceHost(frame)
	if not host or not frame then return end
	local ox, oy = CF.GetBarOffset()
	host:ClearAllPoints()
	host:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", ox, oy)
end

local function AttachBar(frame)
	if not host then return end
	if not CF.IsRunning or not CF.IsRunning() then
		host:Hide()
		return
	end
	if draggingBar then return end
	frame = frame or SelectedChatFrame()
	local channels = CF.GetRuntimeChannels and CF.GetRuntimeChannels() or {}
	if not frame or CF.IsCombatLog(frame) or #channels == 0 then
		barFrame = frame
		host:Hide()
		return
	end
	if barFrame ~= frame or host:GetParent() ~= frame then
		host:SetParent(frame)
		PlaceHost(frame)
		barFrame = frame
	else
		-- Keep saved offset if something else moved us.
		PlaceHost(frame)
	end
	host:SetFrameStrata(frame:GetFrameStrata() or "LOW")
	host:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
	host:Show()
	local w = frame:GetWidth()
	if w and (layoutWidth == nil or math.abs(w - layoutWidth) > 2) then
		RebuildButtons(frame)
	end
end
CF.AttachBar = AttachBar

function CF.HideBar()
	if host then host:Hide() end
end

local function SaveHostPosition()
	local parent = host and host:GetParent()
	if not host or not parent or parent == UIParent then return end
	local hl, ht = host:GetLeft(), host:GetTop()
	local pl, pt = parent:GetLeft(), parent:GetTop()
	if not hl or not ht or not pl or not pt then return end
	-- BOTTOMLEFT of host relative to TOPLEFT of parent.
	local hb = host:GetBottom()
	if not hb then return end
	local x = hl - pl
	local y = hb - pt
	CF.SaveBarOffset(x, y)
	PlaceHost(parent)
end

RebuildButtons = function(forFrame)
	if not DEFAULT_CHAT_FRAME then return end
	if not CF.IsRunning or not CF.IsRunning() then
		if host then host:Hide() end
		return
	end
	local frame = forFrame or SelectedChatFrame()
	if not host then
		host = CreateFrame("Frame", "MLO_ChatFilterBar", UIParent)
		host:SetWidth(20)
		host:SetHeight(20)
		host:EnableMouse(false)
		host:SetMovable(true)
		host:SetClampedToScreen(true)
	end
	if not allBtn then
		allBtn = CreateFrame("Button", "MLO_ChatFilterToggle", host, "UIPanelButtonTemplate")
		allBtn:SetWidth(22)
		allBtn:SetHeight(20)
		allBtn:SetText("<")
		allBtn:RegisterForDrag("LeftButton")
		allBtn:SetScript("OnClick", function(self)
			if self._dragged then
				self._dragged = nil
				return
			end
			CF.SetButtonsVisible(not CF.ButtonsVisible())
			-- SetButtonsVisible uses plugin:Set -> OnSettingChanged rebuilds the bar.
			if not (CF.Plugin and CF.Plugin()) then
				RebuildButtons()
			elseif ns.Window and ns.Window.RefreshAll then
				-- Keep open settings page toggle in sync without full rebuild if possible.
				if ns.Renderer and ns.Renderer.RefreshStates then
					ns.Renderer.RefreshStates()
				end
			end
		end)
		allBtn:SetScript("OnDragStart", function(self)
			if not IsShiftKeyDown() then return end
			if not host or not CF.IsRunning or not CF.IsRunning() then return end
			draggingBar = true
			self._dragged = true
			HideTooltip()
			host:StartMoving()
		end)
		allBtn:SetScript("OnDragStop", function(self)
			if not draggingBar then return end
			draggingBar = false
			host:StopMovingOrSizing()
			SaveHostPosition()
			-- Suppress the click that fires after a drag.
			self._dragged = true
		end)
		allBtn:SetScript("OnEnter", function(self)
			if draggingBar or not GameTooltip then return end
			local stats = CF.GetStats and CF.GetStats() or { total = 0 }
			GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
			GameTooltip:AddLine("Chat Filter")
			GameTooltip:AddLine("Click: show or hide the filter buttons.", 1, 1, 1)
			GameTooltip:AddLine("Shift-drag: move the button bar.", 1, 1, 1)
			GameTooltip:AddLine("Hidden this session: " .. (stats.total or 0), 0.8, 0.8, 0.8)
			GameTooltip:Show()
		end)
		allBtn:SetScript("OnLeave", HideTooltip)
	end

	local channels = CF.GetRuntimeChannels() or {}
	local order = {}
	for i = 1, #channels do order[#order + 1] = i end
	table.sort(order, function(a, b)
		local oa, ob = channels[a].order or 0, channels[b].order or 0
		if oa == ob then return a < b end
		return oa < ob
	end)

	local visible = CF.ButtonsVisible()
	local x, y, maxX = 0, 0, 0
	if #order > 0 then
		allBtn:SetText(visible and "<" or ">")
		allBtn:ClearAllPoints()
		allBtn:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
		allBtn:Show()
		maxX = allBtn:GetWidth()
		if visible then x = allBtn:GetWidth() + 2 end
	else
		allBtn:Hide()
	end

	local limit = ((frame and frame:GetWidth()) or 300) - 10
	if limit < 80 then limit = 80 end

	for n = 1, #order do
		local idx = order[n]
		local ch = channels[idx]
		local btn = buttonPool[n]
		if not btn then
			btn = CreateFrame("Button", "MLO_ChatFilterButton" .. n, host)
			btn:SetHeight(20)
			btn:SetBackdrop(BUTTON_BACKDROP)
			btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			btn.label:SetPoint("CENTER", 0, 0)
			btn:SetScript("OnClick", function(self)
				local on = CF.ToggleChannel(self.channelIndex)
				if on == false or on == true then
					Paint(self, on)
					local row = (CF.GetRuntimeChannels() or {})[self.channelIndex]
					local P = CF.Plugin and CF.Plugin()
					if P and row then
						P:Print((on and "Showing " or "Hiding ") .. CF.Esc(row.name) .. " messages.")
					end
					if GameTooltip and GameTooltip:IsOwned(self) then ButtonTooltip(self) end
				end
			end)
			btn:SetScript("OnEnter", ButtonTooltip)
			btn:SetScript("OnLeave", HideTooltip)
			buttonPool[n] = btn
		end
		btn.channelIndex = idx
		btn.label:SetText(ch.name)
		local w = (btn.label:GetStringWidth() or 0) + 16
		local guess = (#ch.name * 7) + 16
		if w < guess then w = guess end
		if w < 28 then w = 28 elseif w > 120 then w = 120 end
		btn:SetWidth(w)
		Paint(btn, ch.on)
		if visible then
			if x > 0 and (x + w) > limit then
				x = 0
				y = y - 22
			end
			btn:ClearAllPoints()
			btn:SetPoint("TOPLEFT", host, "TOPLEFT", x, y)
			btn:Show()
			x = x + w + 3
			if x > maxX then maxX = x end
		else
			btn:Hide()
		end
	end
	for n = #order + 1, #buttonPool do
		buttonPool[n]:Hide()
	end
	local barH = 20
	if visible then barH = math.abs(y) + 22 end
	host:SetWidth(math.max(20, maxX))
	host:SetHeight(barH)
	layoutWidth = frame and frame:GetWidth() or nil
	AttachBar(frame)
end
CF.RebuildButtons = RebuildButtons

function CF.HookTabs()
	if tabsHooked then return end
	tabsHooked = true
	if FCF_SelectDockFrame then
		hooksecurefunc("FCF_SelectDockFrame", function(frame)
			if CF.IsRunning and CF.IsRunning() then AttachBar(frame) end
		end)
	end
	if FCFDock_SelectWindow then
		hooksecurefunc("FCFDock_SelectWindow", function(dock, frame)
			if CF.IsRunning and CF.IsRunning() then AttachBar(frame) end
		end)
	end
	if FCF_Tab_OnClick then
		hooksecurefunc("FCF_Tab_OnClick", function(tab)
			if not (CF.IsRunning and CF.IsRunning()) then return end
			local id = tab and tab.GetID and tab:GetID()
			AttachBar(id and _G["ChatFrame" .. id] or nil)
		end)
	end
	local n = tonumber(NUM_CHAT_WINDOWS) or 7
	for i = 1, n do
		local f = _G["ChatFrame" .. i]
		if f and f.HookScript then
			f:HookScript("OnShow", function(self)
				if CF.IsRunning and CF.IsRunning() and self == SelectedChatFrame() then
					AttachBar(self)
				end
			end)
			f:HookScript("OnSizeChanged", function(self)
				if CF.IsRunning and CF.IsRunning() and self == barFrame and host and host:IsShown() then
					AttachBar(self)
				end
			end)
		end
	end
	local poll = CreateFrame("Frame", "MLO_ChatFilterBarPoll")
	local acc = 0
	poll:SetScript("OnUpdate", function(self, elapsed)
		if not (CF.IsRunning and CF.IsRunning()) then return end
		if draggingBar then return end
		acc = acc + (elapsed or 0)
		if acc < 0.5 then return end
		acc = 0
		local f = SelectedChatFrame()
		if f ~= barFrame then AttachBar(f) end
	end)
end
