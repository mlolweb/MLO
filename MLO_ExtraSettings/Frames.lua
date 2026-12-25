-- MLO Extra Settings - Manage frames, class colors, visibility
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings

local M = {}
ES.RegisterModule("Frames", M)

local dragFrames = {}
local unlocked = false
local origPoints = {}
local origScale = {}
local movingName
local moveWatch
local pendingApply
local resetHooks

local SCALE_MIN, SCALE_MAX, SCALE_STEP = 0.5, 2, 0.05

local MANAGE = {
	{ key = "FrmEnabled", frames = { "PlayerFrame", "TargetFrame" }, scales = { PlayerFrame = "FrmPlayerScale", TargetFrame = "FrmTargetScale" } },
	{ key = "ManageFocus", frames = { "FocusFrame" }, scales = { FocusFrame = "FocusFrameScale" } },
	{ key = "ManageBuffs", frames = { "BuffFrame", "ConsolidatedBuffs" }, scales = { BuffFrame = "BuffsScale", ConsolidatedBuffs = "BuffsScale" } },
	{ key = "ManageDeBuffs", frames = { "DebuffButton1" }, scales = { DebuffButton1 = "DebuffsScale" } },
	{ key = "ManageWidget", frames = { "WorldStateAlwaysUpFrame" }, scales = { WorldStateAlwaysUpFrame = "WidgetFrameScale" } },
	{ key = "ManageTimer", frames = { "MirrorTimer1" }, scales = { MirrorTimer1 = "TimerFrameScale" } },
	{ key = "ManageDurability", frames = { "DurabilityFrame" }, scales = { DurabilityFrame = "DurabilityFrameScale" } },
	{ key = "ManageVehicle", frames = { "VehicleSeatIndicator" }, scales = { VehicleSeatIndicator = "VehicleFrameScale" } },
	{ key = "ManageTracker", frames = { "WatchFrame" }, scales = { WatchFrame = "TrackerFrameScale" } },
}

local function InLockdown()
	return type(InCombatLockdown) == "function" and InCombatLockdown()
end

local function ClampScale(v)
	v = tonumber(v) or 1
	if v < SCALE_MIN then return SCALE_MIN end
	if v > SCALE_MAX then return SCALE_MAX end
	return math.floor(v / SCALE_STEP + 0.5) * SCALE_STEP
end

local function FramesDB()
	local db = ES.Get("Frames")
	if type(db) ~= "table" then
		db = {}
		ES.Set("Frames", db)
	end
	return db
end

local function ScaleKeyFor(name)
	local _, group
	for _, group in ipairs(MANAGE) do
		if group.scales and group.scales[name] then
			return group.scales[name]
		end
	end
	return nil
end

local function ScaleFor(name)
	local key = ScaleKeyFor(name)
	if key then
		local v = tonumber(ES.Get(key))
		if v then return ClampScale(v) end
	end
	local db = ES.Get("Frames")
	if type(db) == "table" and db[name] and tonumber(db[name].scale) then
		return ClampScale(db[name].scale)
	end
	return 1
end

local function RememberOrig(name)
	if origPoints[name] then return end
	local f = _G[name]
	if not f or not f.GetPoint then return end
	local pts = {}
	local n = 1
	if f.GetNumPoints then n = f:GetNumPoints() or 1 end
	local i
	for i = 1, n do
		local p, rel, rp, x, y = f:GetPoint(i)
		if p then
			pts[#pts + 1] = { p, rel, rp, x, y }
		end
	end
	origPoints[name] = pts
	origScale[name] = (f.GetScale and f:GetScale()) or 1
end

local function RestoreOrig(name)
	local f = _G[name]
	local pts = origPoints[name]
	if not f or not pts then return end
	if f.SetScale then f:SetScale(origScale[name] or 1) end
	if f.ClearAllPoints then f:ClearAllPoints() end
	local i
	for i = 1, #pts do
		local e = pts[i]
		if e[1] then
			f:SetPoint(e[1], e[2], e[3], e[4], e[5])
		end
	end
end

local function ApplyScaleExtras(name, scale)
	if name == "TargetFrame" and ComboFrame and ComboFrame.SetScale then
		ComboFrame:SetScale(scale)
	elseif name == "BuffFrame" then
		if TemporaryEnchantFrame and TemporaryEnchantFrame.SetScale then
			TemporaryEnchantFrame:SetScale(scale)
		end
	elseif name == "DebuffButton1" then
		local i
		for i = 1, 16 do
			local b = _G["DebuffButton" .. i]
			if b and b.SetScale then b:SetScale(scale) end
		end
	elseif name == "MirrorTimer1" then
		local i
		for i = 2, 3 do
			local t = _G["MirrorTimer" .. i]
			if t and t.SetScale then t:SetScale(scale) end
		end
	end
end

local function SaveFrame(name)
	local f = _G[name]
	if not f or not f.GetPoint then return end
	local db = FramesDB()
	local point, _, relative, x, y = f:GetPoint(1)
	db[name] = {
		point = point,
		relative = relative,
		x = x,
		y = y,
		scale = ScaleFor(name),
	}
	ES.Set("Frames", db)
end

local function RestoreFrame(name)
	local f = _G[name]
	if not f then return end
	RememberOrig(name)
	local scale = ScaleFor(name)
	if f.SetScale then f:SetScale(scale) end
	ApplyScaleExtras(name, scale)
	if f.SetMovable then f:SetMovable(true) end
	if f.SetUserPlaced then f:SetUserPlaced(true) end
	if f.SetClampedToScreen then f:SetClampedToScreen(true) end
	local db = ES.Get("Frames")
	local e = type(db) == "table" and db[name]
	if e and e.point and e.x then
		f:ClearAllPoints()
		f:SetPoint(e.point, UIParent, e.relative or e.point, e.x, e.y)
	end
end

local function SizeDrag(name)
	local f = _G[name]
	local drag = dragFrames[name]
	if not f or not drag then return end
	drag:ClearAllPoints()
	local function CoverButtons(from, to, prefix)
		local minL, minB, maxR, maxT
		local i
		for i = from, to do
			local b = _G[prefix .. i]
			if b and b.IsShown and b:IsShown() and b.GetLeft then
				local l, bt, r, t = b:GetLeft(), b:GetBottom(), b:GetRight(), b:GetTop()
				if l and bt and r and t then
					local es = (b.GetEffectiveScale and b:GetEffectiveScale()) or 1
					local us = (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
					if us == 0 then us = 1 end
					l, bt, r, t = l * es / us, bt * es / us, r * es / us, t * es / us
					if not minL or l < minL then minL = l end
					if not minB or bt < minB then minB = bt end
					if not maxR or r > maxR then maxR = r end
					if not maxT or t > maxT then maxT = t end
				end
			end
		end
		if minL and maxR and maxT and minB then
			drag:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", minL, minB)
			drag:SetWidth(math.max(40, maxR - minL))
			drag:SetHeight(math.max(24, maxT - minB))
			return true
		end
		return false
	end
	if name == "BuffFrame" and CoverButtons(0, 31, "BuffButton") then
		return
	elseif name == "DebuffButton1" and CoverButtons(1, 16, "DebuffButton") then
		return
	end
	drag:SetAllPoints(f)
	local w = f.GetWidth and f:GetWidth() or 0
	local h = f.GetHeight and f:GetHeight() or 0
	if (not w or w < 24) or (not h or h < 16) then
		drag:SetWidth(math.max(w or 0, 120))
		drag:SetHeight(math.max(h or 0, 32))
	end
end

local function StopFrameMove()
	if not movingName then
		if moveWatch then moveWatch:Hide() end
		return
	end
	local name = movingName
	movingName = nil
	local f = _G[name]
	if f and f.StopMovingOrSizing then f:StopMovingOrSizing() end
	SaveFrame(name)
	RestoreFrame(name)
	SizeDrag(name)
	if moveWatch then moveWatch:Hide() end
end

local function StartMoveWatch()
	if not moveWatch then
		moveWatch = CreateFrame("Frame")
		moveWatch:Hide()
		moveWatch:SetScript("OnUpdate", function()
			if not movingName then
				moveWatch:Hide()
				return
			end
			if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then
				StopFrameMove()
			end
		end)
	end
	moveWatch:Show()
end

local function SetManagedScale(name, scale)
	scale = ClampScale(scale)
	local key = ScaleKeyFor(name)
	if key then ES.Set(key, scale) end
	local f = _G[name]
	if f and f.SetScale then f:SetScale(scale) end
	ApplyScaleExtras(name, scale)
	SaveFrame(name)
	SizeDrag(name)
end

local function MakeDrag(name)
	local f = _G[name]
	if not f or dragFrames[name] then return dragFrames[name] end
	RememberOrig(name)
	if f.SetMovable then f:SetMovable(true) end
	if f.SetClampedToScreen then f:SetClampedToScreen(true) end
	-- Overlay sits on UIParent so a zero-size parent cannot swallow the hit box.
	-- OnMouseDown/Up is more reliable than RegisterForDrag on plain Frames in 3.3.5.
	local drag = CreateFrame("Frame", nil, UIParent)
	drag:SetFrameStrata("MEDIUM")
	drag:SetFrameLevel(80)
	drag:EnableMouse(true)
	drag:EnableMouseWheel(true)
	drag:SetClampedToScreen(true)
	drag:Hide()
	drag:SetScript("OnMouseDown", function(_, btn)
		if btn ~= "LeftButton" then return end
		if InLockdown() then return end
		movingName = name
		if f.SetMovable then f:SetMovable(true) end
		f:StartMoving()
		StartMoveWatch()
	end)
	drag:SetScript("OnMouseUp", function(_, btn)
		if btn == "LeftButton" then StopFrameMove() end
	end)
	drag:SetScript("OnMouseWheel", function(_, delta)
		if InLockdown() then return end
		local cur = f.GetScale and f:GetScale() or ScaleFor(name)
		SetManagedScale(name, cur + ((delta or 0) > 0 and SCALE_STEP or -SCALE_STEP))
	end)
	drag.bg = drag:CreateTexture(nil, "BACKGROUND")
	drag.bg:SetAllPoints()
	drag.bg:SetTexture(0, 0.6, 1, 0.25)
	dragFrames[name] = drag
	SizeDrag(name)
	return drag
end

local function ShowHandles(show)
	local _, group
	for _, group in ipairs(MANAGE) do
		local name
		for _, name in ipairs(group.frames) do
			local d = dragFrames[name]
			if d then
				if show and ES.Get(group.key) and _G[name] then
					SizeDrag(name)
					d:Show()
				else
					d:Hide()
				end
			end
		end
	end
end

function ES.SetFrameUnlock(on)
	unlocked = on and true or false
	if unlocked and InLockdown() then
		ShowHandles(false)
		return
	end
	local _, group
	for _, group in ipairs(MANAGE) do
		if ES.Get(group.key) then
			local name
			for _, name in ipairs(group.frames) do
				MakeDrag(name)
			end
		end
	end
	ShowHandles(unlocked)
end

local function EnsureResetHooks()
	if resetHooks then return end
	resetHooks = true
	if type(hooksecurefunc) ~= "function" then return end
	local function Reapply(key, name)
		return function()
			if movingName then return end
			if not ES.IsRunning() or not ES.Get(key) then return end
			if InLockdown() then pendingApply = true; return end
			RestoreFrame(name)
			if unlocked then SizeDrag(name) end
		end
	end
	if BuffFrame_Update then hooksecurefunc("BuffFrame_Update", Reapply("ManageBuffs", "BuffFrame")) end
	if PlayerFrame_Update then hooksecurefunc("PlayerFrame_Update", Reapply("FrmEnabled", "PlayerFrame")) end
	if TargetFrame_Update then hooksecurefunc("TargetFrame_Update", Reapply("FrmEnabled", "TargetFrame")) end
	if FocusFrame_Update then hooksecurefunc("FocusFrame_Update", Reapply("ManageFocus", "FocusFrame")) end
end

local function ApplyPositions()
	EnsureResetHooks()
	if InLockdown() then
		pendingApply = true
		return
	end
	pendingApply = nil
	local _, group
	for _, group in ipairs(MANAGE) do
		local name
		if ES.IsRunning() and ES.Get(group.key) then
			for _, name in ipairs(group.frames) do
				RestoreFrame(name)
				MakeDrag(name)
			end
		else
			for _, name in ipairs(group.frames) do
				if origPoints[name] then RestoreOrig(name) end
				ApplyScaleExtras(name, origScale[name] or 1)
			end
		end
	end
	ShowHandles(unlocked and not InLockdown())
end

local classHooked
local function ApplyClassColors()
	if not ES.Get("ClassColFrames") then return end
	if classHooked then return end
	classHooked = true
	local function ColorFrame(unit, frame)
		if not frame then return end
		if not UnitIsPlayer(unit) then return end
		local _, class = UnitClass(unit)
		local c = class and RAID_CLASS_COLORS[class]
		if not c then return end
		if frame.healthbar then
			frame.healthbar:SetStatusBarColor(c.r, c.g, c.b)
		end
	end
	hooksecurefunc("TargetFrame_CheckFaction", function(self)
		if not ES.IsRunning() or not ES.Get("ClassColFrames") or not ES.Get("ClassColTarget") then return end
		ColorFrame("target", self)
	end)
	hooksecurefunc("UnitFrameHealthBar_Update", function(statusbar, unit)
		if not ES.IsRunning() or not ES.Get("ClassColFrames") then return end
		if unit == "player" and ES.Get("ClassColPlayer") then
			local _, class = UnitClass("player")
			local c = class and RAID_CLASS_COLORS[class]
			if c and statusbar then statusbar:SetStatusBarColor(c.r, c.g, c.b) end
		end
	end)
end

local alertHooked
local stanceHost
local stanceParent

local STANCE_EVENTS = {
	"PLAYER_ENTERING_WORLD",
	"UPDATE_SHAPESHIFT_FORMS",
	"UPDATE_SHAPESHIFT_USABLE",
	"UPDATE_SHAPESHIFT_COOLDOWN",
	"UPDATE_SHAPESHIFT_FORM",
	"ACTIONBAR_PAGE_CHANGED",
}

local function HideStanceBar()
	if not ShapeshiftBarFrame then return end
	if not stanceHost then
		stanceHost = CreateFrame("Frame", nil, UIParent)
		stanceHost:Hide()
	end
	if not stanceParent then
		stanceParent = ShapeshiftBarFrame:GetParent()
	end
	ShapeshiftBarFrame:UnregisterAllEvents()
	ShapeshiftBarFrame:SetParent(stanceHost)
	ShapeshiftBarFrame:Hide()
end

local function ShowStanceBar()
	if not ShapeshiftBarFrame then return end
	if stanceParent then
		ShapeshiftBarFrame:SetParent(stanceParent)
	end
	local i
	for i = 1, #STANCE_EVENTS do
		ShapeshiftBarFrame:RegisterEvent(STANCE_EVENTS[i])
	end
	if ShapeshiftBar_Update then
		ShapeshiftBar_Update()
	end
end

local function ApplyVisibility()
	local hideGryph = ES.IsRunning() and ES.Get("NoGryphons")
	if MainMenuBarLeftEndCap then
		if hideGryph then MainMenuBarLeftEndCap:Hide() else MainMenuBarLeftEndCap:Show() end
	end
	if MainMenuBarRightEndCap then
		if hideGryph then MainMenuBarRightEndCap:Hide() else MainMenuBarRightEndCap:Show() end
	end

	-- Parent onto a hidden frame so the game cannot Show() it back.
	-- Off: restore the original parent and let ShapeshiftBar_Update decide visibility.
	if ES.IsRunning() and ES.Get("NoClassBar") then
		HideStanceBar()
	else
		ShowStanceBar()
	end

	local hideAlerts = ES.IsRunning() and ES.Get("NoAlerts")
	if AlertFrame then
		if hideAlerts then
			AlertFrame:Hide()
			if not alertHooked then
				alertHooked = true
				hooksecurefunc(AlertFrame, "Show", function()
					if ES.IsRunning() and ES.Get("NoAlerts") then
						AlertFrame:Hide()
					end
				end)
			end
		else
			AlertFrame:Show()
		end
	end
end

function M:Apply()
	ApplyPositions()
	ApplyClassColors()
	ApplyVisibility()
end

function M:Refresh()
	self:Apply()
end

function M:Enable()
	self:Apply()
end

function M:Disable()
	StopFrameMove()
	ES.SetFrameUnlock(false)
	local _, group
	for _, group in ipairs(MANAGE) do
		local name
		for _, name in ipairs(group.frames) do
			if origPoints[name] then RestoreOrig(name) end
			ApplyScaleExtras(name, origScale[name] or 1)
		end
	end
	ApplyVisibility()
end

function M.RegisterEvents(plug)
	plug:RegisterEvent("PLAYER_ENTERING_WORLD", function()
		if ES.IsRunning() then M:Apply() end
	end)
	plug:RegisterEvent("PLAYER_LOGIN", function()
		if ES.IsRunning() then M:Apply() end
	end)
	plug:RegisterEvent("PLAYER_REGEN_DISABLED", function()
		StopFrameMove()
		ShowHandles(false)
	end)
	plug:RegisterEvent("PLAYER_REGEN_ENABLED", function()
		if not ES.IsRunning() then return end
		if pendingApply then ApplyPositions() end
		ShowHandles(unlocked)
	end)
	plug:RegisterEvent("UNIT_ENTERED_VEHICLE", function()
		if ES.IsRunning() then ApplyPositions() end
	end)
	plug:RegisterEvent("UNIT_EXITED_VEHICLE", function()
		if ES.IsRunning() then ApplyPositions() end
	end)
end

if M.RegisterEvents then ES.AddEventRegistrar(M.RegisterEvents) end
