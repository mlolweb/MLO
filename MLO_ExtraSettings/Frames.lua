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

local MANAGE = {
	{ key = "FrmEnabled", frames = { "PlayerFrame", "TargetFrame" } },
	{ key = "ManageFocus", frames = { "FocusFrame" } },
	{ key = "ManageBuffs", frames = { "BuffFrame" } },
	{ key = "ManageDeBuffs", frames = { "DebuffButton1" } },
	{ key = "ManageWidget", frames = { "UIWidgetTopCenterContainerFrame", "WorldStateAlwaysUpFrame" } },
	{ key = "ManageTimer", frames = { "MirrorTimer1" } },
	{ key = "ManageDurability", frames = { "DurabilityFrame" } },
	{ key = "ManageVehicle", frames = { "VehicleSeatIndicator" } },
	{ key = "ManageTracker", frames = { "WatchFrame" } },
}

local function SaveFrame(name)
	local f = _G[name]
	if not f then return end
	local db = ES.Get("Frames")
	if type(db) ~= "table" then db = {}; ES.Set("Frames", db) end
	local point, _, relative, x, y = f:GetPoint(1)
	db[name] = {
		point = point,
		relative = relative,
		x = x,
		y = y,
		scale = f:GetScale() or 1,
	}
	ES.Set("Frames", db)
end

local function RestoreFrame(name)
	local db = ES.Get("Frames")
	if type(db) ~= "table" or not db[name] then return end
	local f = _G[name]
	if not f then return end
	local e = db[name]
	f:SetScale(tonumber(e.scale) or 1)
	if e.point and e.x then
		f:ClearAllPoints()
		f:SetPoint(e.point, UIParent, e.relative or e.point, e.x, e.y)
	end
end

local function MakeDrag(name)
	local f = _G[name]
	if not f or dragFrames[name] then return end
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	local drag = CreateFrame("Frame", nil, f)
	drag:SetAllPoints()
	drag:EnableMouse(true)
	drag:RegisterForDrag("LeftButton")
	drag:SetFrameLevel(f:GetFrameLevel() + 5)
	drag:Hide()
	drag:SetScript("OnDragStart", function()
		if InCombatLockdown() then return end
		f:StartMoving()
	end)
	drag:SetScript("OnDragStop", function()
		f:StopMovingOrSizing()
		SaveFrame(name)
	end)
	drag.bg = drag:CreateTexture(nil, "BACKGROUND")
	drag.bg:SetAllPoints()
	drag.bg:SetTexture(0, 0.6, 1, 0.25)
	dragFrames[name] = drag
end

function ES.SetFrameUnlock(on)
	unlocked = on and true or false
	local _, group
	for _, group in ipairs(MANAGE) do
		if ES.Get(group.key) then
			local name
			for _, name in ipairs(group.frames) do
				MakeDrag(name)
				local d = dragFrames[name]
				if d then
					if unlocked then d:Show() else d:Hide() end
				end
			end
		end
	end
end

local function ApplyPositions()
	local _, group
	for _, group in ipairs(MANAGE) do
		if ES.Get(group.key) then
			local name
			for _, name in ipairs(group.frames) do
				RestoreFrame(name)
			end
		end
	end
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
	ES.SetFrameUnlock(false)
	ApplyVisibility()
end

function M.RegisterEvents(plug)
	plug:RegisterEvent("PLAYER_ENTERING_WORLD", function()
		if ES.IsRunning() then M:Apply() end
	end)
	plug:RegisterEvent("PLAYER_LOGIN", function()
		if ES.IsRunning() then M:Apply() end
	end)
end

if M.RegisterEvents then ES.AddEventRegistrar(M.RegisterEvents) end
