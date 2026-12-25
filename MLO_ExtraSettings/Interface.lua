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
-- Quest log levels
---------------------------------------------------------------------------
local questHooked
local function ApplyQuestLog()
	if not ES.Get("EnhanceQuestLog") then return end
	if questHooked then return end
	questHooked = true
	hooksecurefunc("QuestLog_Update", function()
		if not ES.IsRunning() or not ES.Get("EnhanceQuestLog") or not ES.Get("EnhanceQuestLevels") then return end
		local i
		for i = 1, QUESTS_DISPLAYED or 22 do
			local title = _G["QuestLogTitle" .. i]
			local qi = title and title:GetID()
			if qi and qi > 0 then
				local questTitle, level = GetQuestLogTitle(qi)
				if questTitle and level and level > 0 then
					local text = title:GetText()
					if text and not string.find(text, "%[" .. level) then
						title:SetText("[" .. level .. "] " .. questTitle)
					end
				end
			end
		end
	end)
end

---------------------------------------------------------------------------
-- Professions / trainers size
---------------------------------------------------------------------------
local tradeSkillWidthSaved
local function ApplyProfessions()
	if not TradeSkillFrame then return end
	if ES.IsRunning() and ES.Get("EnhanceProfessions") then
		if tradeSkillWidthSaved == nil then
			tradeSkillWidthSaved = TradeSkillFrame:GetAttribute("UIPanelLayout-width")
		end
		TradeSkillFrame:SetAttribute("UIPanelLayout-width", 700)
	elseif tradeSkillWidthSaved ~= nil then
		TradeSkillFrame:SetAttribute("UIPanelLayout-width", tradeSkillWidthSaved)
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
	ApplyProfessions()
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
	plug:RegisterEvent("ADDON_LOADED", function(_, _, name)
		if name == "Blizzard_TradeSkillUI" and ES.IsRunning() then
			ApplyProfessions()
		end
	end)
end

if M.RegisterEvents then ES.AddEventRegistrar(M.RegisterEvents) end
