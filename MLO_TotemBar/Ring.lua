-- MLO - TotemBar rim overlays on Blizzard totem timer icons
-- Created by Sorcher @ Icecrown
--
-- TotemButtonTemplate: 37x37 button, 22x22 icon, 38x38 border frame with
-- Interface\CharacterFrame\TotemBorder. The tick ring occupies that rim.
-- Duration text under the icon is left alone. Buttons are not moved or resized.
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local TB = ns.TotemBar
if not TB then return end

local Ring = {}
TB.Ring = Ring

local tonumber, pairs, type = tonumber, pairs, type
local floor, max, cos, sin, pi = math.floor, math.max, math.cos, math.sin, math.pi

local MEDIA = "Interface\\AddOns\\MLO_TotemBar\\media\\"
local SEGMENTS = 64
local TWO_PI = pi * 2

local plugin
local overlays = {}
local pending = {}
local hiddenBorder = {}
local driver
local hooksInstalled = false
local activeCount = 0
local lastDotSize = 0
local lastR, lastG, lastB = 1, 1, 1

local slots = {} -- slot -> { name, start, duration, interval, kind, key, range, lastPulse, pulseGap }
local emptyAt = {}
local ownedTotem = {}
local summonStamp, summonName
local EMPTY_HOLD = 0.40

local function SameTotem(a, b)
	if type(a) ~= "string" or type(b) ~= "string" then return false end
	if a == b then return true end
	local ia, ib = TB.PulseFor(a), TB.PulseFor(b)
	return ia and ib and ia.key and ia.key == ib.key
end

local function WholeNumber(n)
	n = tonumber(n)
	if not n then return true end
	return n == floor(n)
end

-- 3.3.5 GetTotemInfo start times are whole seconds, so a recast in the same
-- second looks unchanged. Prefer the summon clock, then a precise API stamp.
local function DropClock(now, startTime, duration, timeLeft)
	if summonStamp and (now - summonStamp) <= 2 then
		return summonStamp
	end
	if startTime and not WholeNumber(startTime) then
		return startTime
	end
	if duration and duration > 0 and timeLeft then
		local elapsed = duration - timeLeft
		if elapsed < 0 then elapsed = 0 end
		return now - elapsed
	end
	return startTime or now
end

local function Enhanced()
	return plugin and plugin.db and plugin.db.enabled and TB.IsShaman()
end

local function Button(i)
	return _G["TotemFrameTotem" .. i]
end

local function FindBorder(btn)
	if not btn or not btn.GetChildren then return nil, nil end
	local name = btn.GetName and btn:GetName()
	local iconFrame = name and _G[name .. "Icon"]
	local borderFrame, borderTex
	local kids = { btn:GetChildren() }
	local i, r
	for i = 1, #kids do
		local child = kids[i]
		if child and child ~= iconFrame and child.GetRegions then
			local regions = { child:GetRegions() }
			for r = 1, #regions do
				local tex = regions[r]
				local path = tex and tex.GetTexture and tex:GetTexture()
				if type(path) == "string" and path:find("TotemBorder", 1, true) then
					return child, tex, iconFrame
				end
			end
			if not borderFrame and child ~= iconFrame then
				borderFrame = child
				borderTex = regions[1]
			end
		end
	end
	return borderFrame, borderTex, iconFrame
end

local function TintBorder(borderTex, oor)
	if not borderTex or not borderTex.SetVertexColor then return end
	if oor then
		local gray = TB.GRAY or { 0.62, 0.62, 0.62 }
		borderTex:SetVertexColor(gray[1], gray[2], gray[3])
	else
		borderTex:SetVertexColor(1, 1, 1)
	end
end

local function HideBorder(btn, borderTex)
	if not borderTex then return end
	if hiddenBorder[btn] == nil then
		hiddenBorder[btn] = borderTex:IsShown() and true or false
	end
	TintBorder(borderTex, false)
	borderTex:Hide()
end

local function RestoreBorder(btn, borderTex)
	if not borderTex then return end
	TintBorder(borderTex, false)
	if hiddenBorder[btn] then
		borderTex:Show()
	end
	hiddenBorder[btn] = nil
end

local function ShowDefaultBorder()
	local db = plugin and plugin.db
	return db and db.showDefaultBorder and true or false
end

-- Ring overlay is parented above the TotemBorder frame, so the countdown
-- stays visible on top when the default rim is left shown.
local function ApplyBorder(btn, borderTex)
	if ShowDefaultBorder() then
		if borderTex then borderTex:Show() end
		hiddenBorder[btn] = nil
		return
	end
	HideBorder(btn, borderTex)
end

local function CreateOverlay(btn)
	local ov = overlays[btn]
	if ov then return ov end
	if InCombatLockdown and InCombatLockdown() and btn.IsProtected and btn:IsProtected() then
		pending[btn] = true
		return nil
	end
	local borderFrame, borderTex, iconFrame = FindBorder(btn)
	local host = borderFrame or btn
	ov = CreateFrame("Frame", nil, host)
	ov:SetAllPoints(host)
	ov:SetFrameLevel((host.GetFrameLevel and host:GetFrameLevel() or 1) + 2)
	ov:EnableMouse(false)
	ov.btn = btn
	ov.borderTex = borderTex
	ov.iconFrame = iconFrame
	ov.dots = {}
	local i
	for i = 1, SEGMENTS do
		local t = ov:CreateTexture(nil, "OVERLAY")
		t:SetTexture(MEDIA .. "RingDot")
		t:Hide()
		ov.dots[i] = t
	end
	ov:Hide()
	overlays[btn] = ov
	pending[btn] = nil
	return ov
end

local function LayoutDots(ov)
	local w = ov:GetWidth() or 38
	local h = ov:GetHeight() or 38
	if w < 8 then w = 38 end
	if h < 8 then h = 38 end
	local icon = ov.iconFrame
	local iw = (icon and icon.GetWidth and icon:GetWidth()) or 22
	if iw < 8 then iw = 22 end
	local rim = max(2, (w - iw) / 2)
	local thickness = TB.Thickness(plugin and plugin.db)
	local radius = (iw / 2) + (rim / 2)
	local size = max(2, thickness * 0.72)
	ov.radius = radius
	ov.dotSize = size
	lastDotSize = size
	local i
	for i = 1, SEGMENTS do
		local dot = ov.dots[i]
		dot:SetWidth(size)
		dot:SetHeight(size)
	end
end

local function PaintRing(ov, fraction, r, g, b)
	LayoutDots(ov)
	fraction = TB.Fraction(fraction, 1)
	local shown = floor(fraction * SEGMENTS + 0.5)
	if shown < 0 then shown = 0 end
	if shown > SEGMENTS then shown = SEGMENTS end
	local radius = ov.radius or 15
	local i
	for i = 1, SEGMENTS do
		local dot = ov.dots[i]
		if i <= shown then
			-- Start at 12 o'clock, unwind clockwise as the tick runs down.
			local idx = SEGMENTS - i
			local ang = (idx / SEGMENTS) * TWO_PI
			local x = radius * sin(ang)
			local y = radius * cos(ang)
			dot:ClearAllPoints()
			dot:SetPoint("CENTER", ov, "CENTER", x, y)
			dot:SetVertexColor(r, g, b, 0.95)
			lastR, lastG, lastB = r, g, b
			dot:Show()
		else
			dot:Hide()
		end
	end
end

local function HideOverlay(btn)
	local ov = overlays[btn]
	if ov then ov:Hide() end
	local _, borderTex = FindBorder(btn)
	RestoreBorder(btn, borderTex)
end

local function HideAll()
	local i
	for i = 1, TB.MAX_TOTEMS do
		local btn = Button(i)
		if btn then HideOverlay(btn) end
	end
	activeCount = 0
	if driver then driver:Hide() end
end

local function SlotForButton(btn)
	if not btn then return nil end
	local slot = tonumber(btn.slot)
	if slot and slot >= 1 and slot <= 4 then return slot end
	return nil
end

local function TotemActive(have, name, startTime)
	startTime = tonumber(startTime) or 0
	if startTime > 0 then return true end
	if type(name) == "string" and name ~= "" then return true end
	return false
end

local function DropKey(name)
	local info = TB.PulseFor(name)
	if info and info.key then return info.key end
	if type(name) == "string" and name ~= "" then return name end
	return nil
end

local function ReadSlot(slot, now)
	local have, name, startTime, duration = GetTotemInfo(slot)
	if not TotemActive(have, name, startTime) then
		local rec = slots[slot]
		if rec or (TB.HasDrop and TB.HasDrop(slot)) then
			if not emptyAt[slot] then emptyAt[slot] = now end
			if (now - emptyAt[slot]) < EMPTY_HOLD then
				return rec
			end
		end
		slots[slot] = nil
		emptyAt[slot] = nil
		if TB.ClearDrop then TB.ClearDrop(slot) end
		return nil
	end
	emptyAt[slot] = nil
	if type(name) ~= "string" or name == "" then
		-- Name can be empty until the client sees the creature. Keep the drop.
		return slots[slot]
	end
	local info = TB.PulseFor(name)
	local rec = slots[slot]
	local apiLeft = TB.TimeLeft(slot, startTime, duration, now)
	local reset = (not rec) or rec.name ~= name or rec.totemStart ~= startTime
	if rec and apiLeft and rec.apiLeft and apiLeft > (rec.apiLeft + 0.6) then
		reset = true
	end
	local recast = false
	if summonStamp and (not rec or rec.summonStamp ~= summonStamp) then
		if not summonName or SameTotem(name, summonName) then
			reset = true
			recast = true
		end
	end
	if reset then
		local dropAt = DropClock(now, startTime, duration, apiLeft)
		local prevKey = rec and rec.key
		rec = {
			name = name,
			totemStart = startTime,
			pulseStart = dropAt,
			dropAt = dropAt,
			summonStamp = summonStamp,
			duration = duration,
			interval = info and info.interval or 0,
			kind = info and info.kind or nil,
			key = info and info.key or nil,
			range = info and info.range or nil,
			lastPulse = nil,
			pulseGap = TB.SEARING_FALLBACK,
			apiLeft = apiLeft,
		}
		slots[slot] = rec
		if TB.NoteDrop then
			local key = DropKey(name)
			local replace = recast or (not TB.HasDrop(slot)) or (prevKey and key and prevKey ~= key) or (TB.DropKey and TB.DropKey(slot) ~= key)
			TB.NoteDrop(slot, key, replace)
		end
	else
		rec.duration = duration
		rec.interval = info and info.interval or rec.interval
		rec.kind = info and info.kind or rec.kind
		rec.key = info and info.key or rec.key
		rec.range = info and info.range or rec.range
		rec.apiLeft = apiLeft
		if TB.NoteDrop and TB.HasDrop and not TB.HasDrop(slot) then
			TB.NoteDrop(slot, DropKey(name), true)
		end
	end
	if rec.dropAt and duration and duration > 0 then
		rec.timeLeft = max(0, rec.dropAt + duration - now)
	else
		rec.timeLeft = apiLeft
	end
	return rec
end

local function RefreshButton(btn, now)
	if not btn then return false end
	if not Enhanced() or not btn.IsShown or not btn:IsShown() then
		HideOverlay(btn)
		return false
	end
	local slot = SlotForButton(btn)
	if not slot then
		HideOverlay(btn)
		return false
	end
	local rec = ReadSlot(slot, now)
	if not rec or not rec.kind or not TB.IsTracked(rec.key, plugin and plugin.db) then
		HideOverlay(btn)
		return false
	end
	local remaining, span
	if rec.kind == "searing" then
		remaining, span = TB.SearingWindow(rec.lastPulse, rec.pulseGap, now, rec.timeLeft)
		if not remaining then
			HideOverlay(btn)
			return false
		end
	else
		remaining, span = TB.TickWindow(rec.pulseStart or rec.totemStart, rec.interval, now, rec.timeLeft)
		if not remaining then
			HideOverlay(btn)
			return false
		end
	end
	local ov = overlays[btn] or CreateOverlay(btn)
	if not ov then return false end
	local _, borderTex = FindBorder(btn)
	ApplyBorder(btn, borderTex)
	local col = TB.SLOT_COLOR[slot] or TB.SLOT_COLOR[1]
	local r, g, b = col[1], col[2], col[3]
	local db = plugin and plugin.db
	local oor = db and db.grayOutOfRange ~= false and rec.range and TB.IsOutOfRange and TB.IsOutOfRange(slot, rec.range)
	if oor then
		local gray = TB.GRAY or { 0.62, 0.62, 0.62 }
		r, g, b = gray[1], gray[2], gray[3]
	end
	if ShowDefaultBorder() then
		TintBorder(borderTex, oor)
	end
	PaintRing(ov, TB.Fraction(remaining, span), r, g, b)
	ov:Show()
	return true
end

local function RefreshAll()
	if not Enhanced() then
		HideAll()
		return
	end
	if UnitInVehicle and UnitInVehicle("player") then
		HideAll()
		return
	end
	local now = GetTime()
	if TB.RefreshPlayerPos then TB.RefreshPlayerPos() end
	local n = 0
	local i
	for i = 1, TB.MAX_TOTEMS do
		if RefreshButton(Button(i), now) then n = n + 1 end
	end
	activeCount = n
	if driver then
		if n > 0 then driver:Show() else driver:Hide() end
	end
end

local function FlushPending()
	if InCombatLockdown and InCombatLockdown() then return end
	local btn
	for btn in pairs(pending) do
		pending[btn] = nil
		CreateOverlay(btn)
	end
	RefreshAll()
end

function Ring.NotePulse(slot, now, gap)
	local rec = slots[slot]
	if not rec then return end
	now = now or GetTime()
	if rec.kind == "searing" then
		if rec.lastPulse then
			local dt = now - rec.lastPulse
			if dt >= 1.5 and dt <= 4 then rec.pulseGap = dt end
		end
		rec.lastPulse = now
	elseif rec.kind == "pulse" and rec.interval and rec.interval > 0 then
		-- Snap the clock so the next window starts now.
		rec.pulseStart = now
	end
	RefreshAll()
end

function Ring.FindSlotByName(spellName)
	if type(spellName) ~= "string" then return nil end
	local slot
	for slot = 1, 4 do
		local rec = slots[slot]
		if rec and SameTotem(rec.name, spellName) then return slot, rec end
		local have, name = GetTotemInfo(slot)
		if have and SameTotem(name, spellName) then return slot, slots[slot] end
	end
	return nil
end

function Ring.OnCombat(timestamp, subevent, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId, spellName)
	if not Enhanced() then return end
	if subevent == "SPELL_SUMMON" then
		if dstGUID and (TB.IsMine(srcFlags) or (UnitGUID and srcGUID == UnitGUID("player"))) then
			ownedTotem[dstGUID] = true
			summonStamp = GetTime()
			summonName = dstName
			if TB.NotePendingDrop then TB.NotePendingDrop() end
		end
		RefreshAll()
		return
	end
	if not TB.IsMine(srcFlags) and not (srcGUID and ownedTotem[srcGUID]) then return end
	if subevent == "UNIT_DIED" or subevent == "PARTY_KILL" then
		if srcGUID then ownedTotem[srcGUID] = nil end
		return
	end
	if subevent == "SWING_DAMAGE" then
		local i
		for i = 1, 4 do
			local r = slots[i]
			if r and r.kind == "searing" then
				Ring.NotePulse(i, GetTime())
				return
			end
		end
		return
	end
	if not TB.IsPulseEvent(subevent) then return end
	spellName = spellName or (spellId and GetSpellInfo and GetSpellInfo(spellId))
	local now = GetTime()
	local playerGUID = UnitGUID and UnitGUID("player")
	-- Player dropping a totem is not a pulse.
	if srcGUID and playerGUID and srcGUID == playerGUID and subevent == "SPELL_CAST_SUCCESS" then
		return
	end
	local slot, rec = Ring.FindSlotByName(spellName)
	if not slot then slot, rec = Ring.FindSlotByName(srcName) end
	if not slot and spellName then
		local i
		for i = 1, 4 do
			local r = slots[i]
			if r and r.kind == "searing" and TB.IsSearingHit and TB.IsSearingHit(spellId, spellName) then
				slot, rec = i, r
				break
			end
			if r and r.kind == "pulse" and r.name and spellName:find(r.name, 1, true) then
				slot, rec = i, r
				break
			end
			if r and r.kind == "pulse" and r.name and SameTotem(r.name, spellName) then
				slot, rec = i, r
				break
			end
		end
	end
	if not slot or not rec then return end
	Ring.NotePulse(slot, now)
end

function Ring.Refresh()
	RefreshAll()
end

local function EnsureDriver()
	if driver then return driver end
	driver = CreateFrame("Frame")
	driver:Hide()
	driver:SetScript("OnUpdate", function()
		if not Enhanced() then
			HideAll()
			return
		end
		RefreshAll()
	end)
	return driver
end

local function InstallHooks()
	if hooksInstalled then return end
	hooksInstalled = true
	if TotemFrame_Update then
		hooksecurefunc("TotemFrame_Update", function()
			if Enhanced() then RefreshAll() end
		end)
	end
	if TotemButton_Update then
		hooksecurefunc("TotemButton_Update", function()
			if Enhanced() then RefreshAll() end
		end)
	end
end

function Ring.Bind(p)
	plugin = p
end

function Ring.Start()
	TB.BuildNames()
	InstallHooks()
	EnsureDriver()
	RefreshAll()
end

function Ring.Stop()
	HideAll()
	local slot
	for slot = 1, 4 do
		slots[slot] = nil
		emptyAt[slot] = nil
	end
	ownedTotem = {}
	summonStamp, summonName = nil, nil
	if TB.ClearAllDrops then TB.ClearAllDrops() end
end

function Ring.OnRegen()
	FlushPending()
end

function Ring.ActiveCount()
	return activeCount
end

function Ring.SlotState(slot)
	return slots[slot]
end

function Ring.DotSize()
	return lastDotSize
end

function Ring.LastColor()
	return lastR, lastG, lastB
end
