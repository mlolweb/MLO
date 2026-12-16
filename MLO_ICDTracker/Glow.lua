-- MLO - ICD Tracker / Glow.lua: proc glow wrappers (LibCustomGlow)
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ICD = ns.ICDTracker or {}
ns.ICDTracker = ICD
local Glow = {}
ICD.Glow = Glow

local LibStub = _G.LibStub
local LCG = LibStub and LibStub("LibCustomGlow-1.0", true)

local GLOW_STYLE_BUTTON, GLOW_STYLE_PIXEL, GLOW_STYLE_PROC = 1, 2, 3
local GLOW_FREQUENCY, GLOW_FRAMELEVEL = 0.25, 8
local PIXEL_KEY, PIXEL_LINES, PIXEL_LENGTH, PIXEL_THICKNESS = "MLOICD", 8, 10, 1

local function IconsDb()
	local P = ICD.plugin
	return P and P.db and P.db.icons
end

local function SlotGlowEnabled(frame)
	local d = IconsDb()
	if not d then return false end
	local itemID = frame.item and frame.item.ID
	-- Per-trinket override (Trinkets tab) wins over Glow > Proc glow and per-slot toggles.
	if itemID and ICD.TrinketGlowOverride then
		local ov = ICD.TrinketGlowOverride(itemID)
		if ov ~= nil then return ov end
	end
	if not d.glow or not d.glow.enabled then return false end
	local slot = d.slots and d.slots[frame.slotID]
	if slot and slot.glow == false then return false end
	return true
end

local function ButtonGlow_Update(r)
	local f = r and r._ButtonGlow
	if not f then return end
	local width, height = r:GetWidth(), r:GetHeight()
	f:SetFrameLevel(r:GetFrameLevel() + GLOW_FRAMELEVEL)
	f:SetWidth(width * 1.4)
	f:SetHeight(height * 1.4)
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", r, "TOPLEFT", -width * 0.2, height * 0.2)
	f:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", width * 0.2, -height * 0.2)
	if f.ants then
		f.ants:SetWidth(width * 1.4 * 0.85)
		f.ants:SetHeight(height * 1.4 * 0.85)
	end
	f.throttle = (GLOW_FREQUENCY > 0) and (0.25 / GLOW_FREQUENCY * 0.01) or 0.01
end

function Glow.Stop(frame)
	if not (LCG and frame and frame._mlo_glow_active) then return end
	local style = frame._mlo_glow_style
	if style == GLOW_STYLE_PIXEL then
		if LCG.PixelGlow_Stop then LCG.PixelGlow_Stop(frame, PIXEL_KEY) end
	elseif style == GLOW_STYLE_PROC then
		if LCG.ProcGlow_Stop then LCG.ProcGlow_Stop(frame, PIXEL_KEY) end
	else
		if LCG.ButtonGlow_Stop then LCG.ButtonGlow_Stop(frame) end
	end
	frame._mlo_glow_active = false
	frame._mlo_glow_style = nil
end

function Glow.Start(frame)
	if not (LCG and frame and frame.item and frame.item.applied and SlotGlowEnabled(frame)) then return end
	local d = IconsDb()
	local style = (d and d.glow and d.glow.style) or GLOW_STYLE_BUTTON
	if style == GLOW_STYLE_PIXEL then
		if LCG.PixelGlow_Start then
			LCG.PixelGlow_Start(frame, nil, PIXEL_LINES, GLOW_FREQUENCY, PIXEL_LENGTH, PIXEL_THICKNESS, 0, 0, nil, PIXEL_KEY, GLOW_FRAMELEVEL)
		end
	elseif style == GLOW_STYLE_PROC then
		if LCG.ProcGlow_Start then
			LCG.ProcGlow_Start(frame, {
				color = nil, startAnim = true, duration = 1, key = PIXEL_KEY,
				frameLevel = GLOW_FRAMELEVEL, xOffset = 0, yOffset = 0,
			})
		end
	else
		if LCG.ButtonGlow_Start then
			LCG.ButtonGlow_Start(frame, nil, GLOW_FREQUENCY, GLOW_FRAMELEVEL)
		end
	end
	frame._mlo_glow_active = true
	frame._mlo_glow_style = style
end

function Glow.ShowProc(frame, procSpellID)
	local d = IconsDb()
	local want = frame.item and frame.item.applied and SlotGlowEnabled(frame)
	local style = (d and d.glow and d.glow.style) or GLOW_STYLE_BUTTON
	if LCG and want then
		if (not frame._mlo_glow_active) or (frame._mlo_glow_style ~= style) then
			Glow.Stop(frame)
			Glow.Start(frame)
		elseif style == GLOW_STYLE_BUTTON then
			ButtonGlow_Update(frame)
		end
	else
		Glow.Stop(frame)
	end
	local itemID = frame.item and frame.item.ID
	local wantSpell = false
	if itemID and ICD.TrinketWantSpellIcon then
		wantSpell = ICD.TrinketWantSpellIcon(itemID)
	else
		wantSpell = d and d.showProcIcon and true or false
	end
	if wantSpell and procSpellID then
		local icon = select(3, _G.GetSpellInfo(procSpellID))
		if icon then
			frame.texture:SetTexture(icon)
			return
		end
	end
	if frame.item and frame.item.texture then
		frame.texture:SetTexture(frame.item.texture)
	end
end

function Glow.HideProc(frame)
	Glow.Stop(frame)
	if frame.item and frame.item.texture then
		frame.texture:SetTexture(frame.item.texture)
	end
end

function Glow.OnResize(frame)
	if frame._mlo_glow_active and frame._mlo_glow_style == GLOW_STYLE_BUTTON then
		ButtonGlow_Update(frame)
	end
end
