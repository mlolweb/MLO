-- MLO - Cooldowns / CooldownText.lua: cooldown numbers on bars, gear, icons, and auras
-- Created by Sorcher @ Icecrown
-- Display method adapted from OmniCC 3.0.4 (OmniCC / OmniCC_Config). No Classy, no OmniCC globals.
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ICD = ns.ICDTracker or {}
ns.ICDTracker = ICD
local CT = {}
ICD.CooldownText = CT

local _G = _G
local pairs, ipairs, type, tonumber, next = pairs, ipairs, type, tonumber, next
local floor, min = math.floor, math.min
local format, lower = string.format, string.lower
local GetTime = _G.GetTime
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local InCombatLockdown = _G.InCombatLockdown
local UnitBuff = _G.UnitBuff
local UnitDebuff = _G.UnitDebuff

local ICON_SIZE = 36
local DAY, HOUR, MINUTE = 86400, 3600, 60
local DAYISH, HOURISH, MINUTEISH, SOONISH = 3600 * 23.5, 60 * 59.5, 59.5, 5.5
local HALFDAYISH, HALFHOURISH, HALFMINUTEISH = DAY / 2 + 0.5, HOUR / 2 + 0.5, MINUTE / 2 + 0.5
local PULSE_SCALE, PULSE_DURATION = 3, 0.8

local P
local enabled = false
local hooked = false
local running = false
local timers = {}
local manual = {}
local auraTimers = {}
local pending = {}
local pulses = {}
local auraTicker
local auraFrame
local regenFrame
local AuraCooldownInfo
local AuraCooldownAllowed
local InitCooldown

local AURA_GROUPS = {
	{ prefix = "BuffButton", unit = "player", debuff = false, max = 40, key = "playerBuffs" },
	{ prefix = "DebuffButton", unit = "player", debuff = true, max = 40, key = "playerDebuffs" },
	{ prefix = "TargetFrameBuff", unit = "target", debuff = false, max = 40, key = "targetBuffs" },
	{ prefix = "TargetFrameDebuff", unit = "target", debuff = true, max = 40, key = "targetDebuffs" },
	{ prefix = "FocusFrameBuff", unit = "focus", debuff = false, max = 40, key = "focusBuffs" },
	{ prefix = "FocusFrameDebuff", unit = "focus", debuff = true, max = 40, key = "focusDebuffs" },
}

local function round(x)
	return floor(x + 0.5)
end

local function InCombat()
	return type(InCombatLockdown) == "function" and InCombatLockdown() and true or false
end

function CT.Defaults()
	return {
		enabled = true,
		minDuration = 3,
		scaleText = true,
		mmSSDuration = 0,
		playerBuffs = false,
		playerDebuffs = false,
		targetBuffs = false,
		targetDebuffs = false,
		focusBuffs = false,
		focusDebuffs = false,
		auraHide = {},
		effect = "pulse",
		minEffectDuration = 30,
		minFontSize = 10,
		fontFace = "Fonts\\FRIZQT__.TTF",
		fontSize = 15,
		fontOutline = "OUTLINE",
		styles = {
			soon = { r = 1, g = 0, b = 0, a = 1, scale = 1.5 },
			seconds = { r = 1, g = 1, b = 0, a = 1, scale = 1 },
			minutes = { r = 1, g = 1, b = 1, a = 1, scale = 1 },
			hours = { r = 0.7, g = 0.7, b = 0.7, a = 1, scale = 0.75 },
		},
	}
end

local function db()
	local d = P and P.db and P.db.cooldownText
	if type(d) ~= "table" then return CT.Defaults() end
	return d
end

local function TextOn()
	local d = db()
	return running and d.enabled ~= false
end

local function MinDuration()
	return tonumber(db().minDuration) or 3
end

local function Style(period)
	local styles = db().styles
	local s = styles and styles[period]
	if type(s) ~= "table" then
		s = CT.Defaults().styles[period]
	end
	return s
end

local function FontInfo(timer)
	local d = db()
	local font = d.fontFace or "Fonts\\FRIZQT__.TTF"
	local size = tonumber(d.fontSize) or 18
	local outline = d.fontOutline or "OUTLINE"
	if d.scaleText ~= false and timer and timer.GetWidth then
		local w = timer:GetWidth() or ICON_SIZE
		if w > 0 then size = size * (w / ICON_SIZE) end
	end
	return font, size, outline
end

local function PeriodStyle(remain)
	if remain < SOONISH then return "soon" end
	if remain < MINUTEISH then return "seconds" end
	if remain < HOURISH then return "minutes" end
	return "hours"
end

local function TimeText(remain)
	local mmss = tonumber(db().mmSSDuration) or 0
	if mmss > 10 then mmss = 10 end
	if mmss < 0 then mmss = 0 end
	if mmss > 0 and remain <= mmss and remain < MINUTEISH then
		if remain <= 0 then return "", remain end
		return format("%.1f", remain), 0.1
	elseif remain < MINUTEISH then
		local seconds = round(remain)
		if seconds == 0 then return "", remain end
		local nextUpdate = remain - (seconds - 0.51)
		if mmss > 0 and remain > mmss then
			local untilTenths = remain - mmss
			if untilTenths < nextUpdate then nextUpdate = untilTenths end
		end
		return tostring(seconds), nextUpdate
	elseif mmss > 0 and remain < mmss then
		local seconds = round(remain)
		return format("%d:%02d", floor(seconds / MINUTE), seconds % MINUTE), remain - (seconds - 0.51)
	elseif remain < HOURISH then
		local minutes = round(remain / MINUTE)
		local nextUpdate = minutes > 1 and (remain - (minutes * MINUTE - HALFMINUTEISH)) or (remain - MINUTEISH)
		return minutes .. "m", nextUpdate
	elseif remain < DAYISH then
		local hours = round(remain / HOUR)
		local nextUpdate = hours > 1 and (remain - (hours * HOUR - HALFHOURISH)) or (remain - HOURISH)
		return hours .. "h", nextUpdate
	end
	local days = round(remain / DAY)
	local nextUpdate = days > 1 and (remain - (days * DAY - HALFDAYISH)) or (remain - DAYISH)
	return days .. "d", nextUpdate
end

local function ShouldShow(timer)
	if timer.aura then
		if not running then return false end
	elseif not TextOn() then
		return false
	end
	if not (timer.enabled and timer.visible) then return false end
	if (timer.fontSize or 0) < (tonumber(db().minFontSize) or 10) then return false end
	if (timer.duration or 0) < MinDuration() then return false end
	return true
end

local function UpdateShown(timer)
	if ShouldShow(timer) then timer:Show() else timer:Hide() end
end

local function UpdateFont(timer)
	local font, size, outline = FontInfo(timer)
	if size > 0 and timer.text then
		local ok = timer.text:SetFont(font, size, outline)
		if not ok then
			timer.text:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, outline)
		end
	end
	timer.fontSize = size
	UpdateShown(timer)
end

local function SizeTimer(timer, width, height)
	if width and height then timer:SetWidth(width); timer:SetHeight(height) end
	UpdateFont(timer)
end

local function IconTexture(frame)
	if not frame then return nil end
	if frame.icon and frame.icon.GetTexture then return frame.icon end
	if frame.texture and frame.texture.GetTexture then return frame.texture end
	local name = frame.GetName and frame:GetName()
	if name then
		local icon = _G[name .. "Icon"] or _G[name .. "IconTexture"]
		if icon and icon.GetTexture then return icon end
	end
	return nil
end

local function PulseOn(parent)
	if not parent then return end
	local pulse = pulses[parent]
	if not pulse then
		pulse = CreateFrame("Frame", nil, parent)
		pulse:SetAllPoints(parent)
		pulse:Hide()
		pulse.icon = pulse:CreateTexture(nil, "OVERLAY")
		pulse.icon:SetAllPoints(pulse)
		pulse.icon:SetBlendMode("ADD")
		local anim = pulse:CreateAnimationGroup()
		anim:SetLooping("NONE")
		anim:SetScript("OnFinished", function()
			if pulse:IsShown() then pulse:Hide() end
		end)
		local grow = anim:CreateAnimation("Scale")
		grow:SetScale(PULSE_SCALE, PULSE_SCALE)
		grow:SetOrigin("CENTER", 0, 0)
		grow:SetDuration(PULSE_DURATION / 2)
		grow:SetOrder(1)
		local shrink = anim:CreateAnimation("Scale")
		shrink:SetScale(-PULSE_SCALE, -PULSE_SCALE)
		shrink:SetOrigin("CENTER", 0, 0)
		shrink:SetDuration(PULSE_DURATION / 2)
		shrink:SetOrder(2)
		pulse.animation = anim
		pulse:SetScript("OnHide", function(self)
			if self.animation then self.animation:Finish() end
		end)
		pulses[parent] = pulse
	end
	local texture = IconTexture(parent)
	if not texture or not pulse.animation then return end
	if pulse.animation:IsPlaying() then return end
	pulse.icon:SetTexture(texture:GetTexture())
	pulse.icon:SetVertexColor(1, 1, 1, 0.7)
	pulse:Show()
	pulse.animation:Play()
end

local function TriggerEffect(timer)
	local d = db()
	if d.effect ~= "pulse" then return end
	if (timer.duration or 0) < (tonumber(d.minEffectDuration) or 30) then return end
	if timer.text and not timer.text:IsShown() then return end
	local parent = timer.effectParent or (timer.cooldown and timer.cooldown:GetParent()) or timer:GetParent()
	PulseOn(parent)
end

local function UpdateText(timer, forceStyle)
	if not timer.start or not timer.duration then
		timer:Hide()
		return
	end
	local remain = timer.duration - (GetTime() - timer.start)
	if remain > 0 then
		local minSize = tonumber(db().minFontSize) or 10
		local uiScale = (UIParent and UIParent.GetScale and UIParent:GetScale()) or 1
		if uiScale == 0 then uiScale = 1 end
		local shownSize = ((timer.GetEffectiveScale and timer:GetEffectiveScale()) or 1) * (timer.fontSize or 0) / uiScale
		if shownSize < minSize then
			if timer.text then timer.text:Hide() end
			timer.nextUpdate = 1
		else
			local text, nextUpdate = TimeText(remain)
			if timer.text then
				timer.text:SetText(text)
				timer.text:Show()
			end
			local period = PeriodStyle(remain)
			if period ~= timer.textStyle or forceStyle then
				timer.textStyle = period
				local style = Style(period)
				if timer.text then
					timer.text:SetTextColor(style.r or 1, style.g or 1, style.b or 1, style.a or 1)
				end
				timer:SetScale(style.scale or 1)
			end
			timer.nextUpdate = nextUpdate or 0.1
		end
	else
		TriggerEffect(timer)
		timer.start = nil
		timer.duration = nil
		timer.enabled = nil
		timer.visible = nil
		timer.textStyle = nil
		timer.nextUpdate = nil
		timer:Hide()
	end
end

local function OnTimerUpdate(self, elapsed)
	if self.nextUpdate and self.nextUpdate > 0 then
		self.nextUpdate = self.nextUpdate - (elapsed or 0)
	else
		UpdateText(self)
	end
end

local function NewTimer(parent, anchor)
	local timer = CreateFrame("Frame", nil, parent or UIParent)
	timer:Hide()
	if anchor then
		timer:SetFrameLevel((anchor.GetFrameLevel and anchor:GetFrameLevel() or 1) + 5)
		timer:SetPoint("CENTER", anchor, "CENTER", 0, 0)
		local w = (anchor.GetWidth and anchor:GetWidth()) or ICON_SIZE
		local h = (anchor.GetHeight and anchor:GetHeight()) or ICON_SIZE
		timer:SetWidth(w > 0 and w or ICON_SIZE)
		timer:SetHeight(h > 0 and h or ICON_SIZE)
	else
		timer:SetWidth(ICON_SIZE)
		timer:SetHeight(ICON_SIZE)
	end
	local text = timer:CreateFontString(nil, "OVERLAY")
	text:SetPoint("CENTER", 0, 0)
	text:SetJustifyH("CENTER")
	timer.text = text
	timer.visible = true
	timer:SetScript("OnUpdate", OnTimerUpdate)
	UpdateFont(timer)
	return timer
end

local function StartTimer(timer, start, duration)
	timer.start = start
	timer.duration = duration
	timer.enabled = true
	timer.visible = true
	timer.textStyle = nil
	timer.nextUpdate = 0
	UpdateShown(timer)
end

local function StopTimer(timer)
	if not timer then return end
	timer.start = nil
	timer.duration = nil
	timer.enabled = nil
	timer.textStyle = nil
	timer.nextUpdate = nil
	timer:Hide()
end

local function HideAllTimers()
	for _, timer in pairs(timers) do StopTimer(timer) end
	for _, timer in pairs(manual) do StopTimer(timer) end
	for _, timer in pairs(auraTimers) do StopTimer(timer) end
end

local function RefreshAllTimers()
	for _, timer in pairs(timers) do
		if timer.enabled then
			UpdateFont(timer)
			UpdateText(timer, true)
		end
	end
	for _, timer in pairs(manual) do
		if timer.enabled then
			UpdateFont(timer)
			UpdateText(timer, true)
		end
	end
	for _, timer in pairs(auraTimers) do
		if timer.enabled then
			UpdateFont(timer)
			UpdateText(timer, true)
		end
	end
end

local function QueuePending(cooldown, start, duration)
	pending[#pending + 1] = { cooldown = cooldown, start = start, duration = duration }
end

local function EnsureCooldownTimer(cooldown)
	local timer = timers[cooldown]
	if timer then return timer end
	if InCombat() then
		return nil
	end
	local parent = cooldown:GetParent() or cooldown
	timer = NewTimer(parent, cooldown)
	timer.cooldown = cooldown
	timer.effectParent = parent
	if AuraCooldownInfo and AuraCooldownInfo(cooldown) then
		timer.aura = true
	end
	timers[cooldown] = timer
	return timer
end

local function ApplyCooldown(cooldown, start, duration)
	if not cooldown then return end
	local auraKey = AuraCooldownInfo and AuraCooldownInfo(cooldown)
	start = tonumber(start) or 0
	duration = tonumber(duration) or 0
	if auraKey then
		cooldown.mloCdStart = start
		cooldown.mloCdDuration = duration
		if not running or not AuraCooldownAllowed or not AuraCooldownAllowed(cooldown) then
			StopTimer(timers[cooldown])
			return
		end
	elseif not TextOn() then
		StopTimer(timers[cooldown])
		return
	end
	if cooldown.noCooldownCount then
		StopTimer(timers[cooldown])
		return
	end
	if start > 0 and duration >= MinDuration() then
		if InitCooldown then InitCooldown(cooldown) end
		local timer = EnsureCooldownTimer(cooldown)
		if not timer then
			QueuePending(cooldown, start, duration)
			return
		end
		timer.visible = cooldown.IsShown and cooldown:IsShown() and true or false
		if not timer.visible then timer.visible = true end
		StartTimer(timer, start, duration)
	else
		StopTimer(timers[cooldown])
	end
end

local function CooldownOnShow(self)
	local timer = timers[self]
	if timer then
		timer.visible = true
		UpdateShown(timer)
	end
end

local function CooldownOnHide(self)
	local timer = timers[self]
	if timer then
		timer.visible = nil
		UpdateShown(timer)
	end
end

local function CooldownOnSize(self, width, height)
	local timer = timers[self]
	if timer then SizeTimer(timer, width, height) end
end

InitCooldown = function(self)
	if self.mloCdInit then return end
	self.mloCdInit = true
	if self.HookScript then
		self:HookScript("OnShow", CooldownOnShow)
		self:HookScript("OnHide", CooldownOnHide)
		self:HookScript("OnSizeChanged", CooldownOnSize)
	end
end

local function OnSetCooldown(self, start, duration)
	if not running then return end
	self.mloCdStart = start
	self.mloCdDuration = duration
	local auraKey = AuraCooldownInfo and AuraCooldownInfo(self)
	if auraKey then
		if not AuraCooldownAllowed or not AuraCooldownAllowed(self) then
			StopTimer(timers[self])
			return
		end
	elseif not TextOn() then
		StopTimer(timers[self])
		return
	end
	InitCooldown(self)
	ApplyCooldown(self, start, duration)
end

local function CooldownIndex()
	local sample = _G.ActionButton1Cooldown
	if type(sample) ~= "table" then
		sample = CreateFrame("Cooldown", nil, UIParent)
		if sample.Hide then sample:Hide() end
	end
	local mt = sample and getmetatable(sample)
	local index = mt and mt.__index
	if type(index) == "table" then return index end
	return nil
end

local function OmniCCLoaded()
	if type(_G.IsAddOnLoaded) == "function" and _G.IsAddOnLoaded("OmniCC") then return true end
	local occ = _G.OmniCC
	-- The real addon exposes OmniCC as a frame with config methods.
	if type(occ) == "table" and type(occ.GetFontInfo) == "function" then return true end
	return false
end

local function InstallHook()
	if hooked then return end
	if OmniCCLoaded() then return end
	local index = CooldownIndex()
	if not index or type(_G.hooksecurefunc) ~= "function" then return end
	_G.hooksecurefunc(index, "SetCooldown", OnSetCooldown)
	hooked = true
end

local function FlushPending()
	if InCombat() then return end
	local list = pending
	pending = {}
	for i = 1, #list do
		local item = list[i]
		ApplyCooldown(item.cooldown, item.start, item.duration)
	end
end

local function AuraInfo(unit, index, debuff)
	if debuff then
		if not UnitDebuff then return nil end
		local name, _, _, _, _, duration, expiration, _, _, _, spellId = UnitDebuff(unit, index)
		return name, duration, expiration, spellId
	end
	if not UnitBuff then return nil end
	local name, _, _, _, _, duration, expiration, _, _, _, spellId = UnitBuff(unit, index)
	return name, duration, expiration, spellId
end

local function AuraGroupOn(key)
	local d = db()
	if not key then return true end
	return d[key] == true
end

local function AuraHidden(name, spellId)
	local list = db().auraHide
	if type(list) ~= "table" or not name then return false end
	local want = lower(name)
	local i
	for i = 1, #list do
		local rec = list[i]
		if type(rec) == "table" then
			if spellId and rec.id and rec.id == spellId then return true end
			if type(rec.name) == "string" and lower(rec.name) == want then return true end
		elseif type(rec) == "string" and lower(rec) == want then
			return true
		end
	end
	return false
end

local AURA_UNITS = {
	player = { buff = "playerBuffs", debuff = "playerDebuffs" },
	target = { buff = "targetBuffs", debuff = "targetDebuffs" },
	focus = { buff = "focusBuffs", debuff = "focusDebuffs" },
}

local function BlizzardAuraInfo(name)
	if type(name) ~= "string" then return nil end
	local index = name:match("^BuffButton(%d+)$")
	if index then return "playerBuffs", "player", false, tonumber(index) end
	index = name:match("^DebuffButton(%d+)$")
	if index then return "playerDebuffs", "player", true, tonumber(index) end
	index = name:match("^TargetFrameBuff(%d+)$")
	if index then return "targetBuffs", "target", false, tonumber(index) end
	index = name:match("^TargetFrameDebuff(%d+)$")
	if index then return "targetDebuffs", "target", true, tonumber(index) end
	index = name:match("^FocusFrameBuff(%d+)$")
	if index then return "focusBuffs", "focus", false, tonumber(index) end
	index = name:match("^FocusFrameDebuff(%d+)$")
	if index then return "focusDebuffs", "focus", true, tonumber(index) end
	return nil
end

local function FrameUnit(frame)
	local hops = 0
	while frame and hops < 8 do
		local unit = frame.partyid
		if type(unit) == "string" and AURA_UNITS[unit] then
			return unit, frame
		end
		frame = frame.GetParent and frame:GetParent()
		hops = hops + 1
	end
	return nil
end

-- Cooldown frames on Blizzard and XPerl aura buttons. Other cooldowns return nil.
AuraCooldownInfo = function(cooldown)
	if not cooldown or not cooldown.GetParent then return nil end
	local button = cooldown:GetParent()
	if not button then return nil end
	local name = button.GetName and button:GetName()
	local key, unit, debuff, index = BlizzardAuraInfo(name)
	if key then return key, unit, debuff, index end
	if type(name) ~= "string" or not name:match("^XPerlBuff%d+$") then
		return nil
	end
	unit = FrameUnit(button)
	local keys = unit and AURA_UNITS[unit]
	if not keys then return nil end
	local host = button.GetParent and button:GetParent()
	local unitFrame = host and host.GetParent and host:GetParent()
	debuff = button.border ~= nil or (unitFrame and unitFrame.debuffFrame and host == unitFrame.debuffFrame)
	index = button.GetID and button:GetID() or nil
	key = debuff and keys.debuff or keys.buff
	return key, unit, debuff and true or false, index
end

AuraCooldownAllowed = function(cooldown)
	local key, unit, debuff, index = AuraCooldownInfo(cooldown)
	if not key then return true end
	if not AuraGroupOn(key) then return false end
	if unit and index then
		local auraName, _, _, spellId = AuraInfo(unit, index, debuff)
		if auraName and AuraHidden(auraName, spellId) then return false end
	end
	return true
end

function CT.AuraCooldownAllowed(cooldown)
	return AuraCooldownAllowed(cooldown)
end

function CT.CooldownTimerShown(cooldown)
	local timer = cooldown and timers[cooldown]
	return timer and timer.enabled and timer:IsShown() and true or false
end

local function AnyAuraShown()
	for _, timer in pairs(auraTimers) do
		if timer.enabled and timer:IsShown() then return true end
	end
	return false
end

local function StopAuraTicker()
	if auraTicker then
		auraTicker:Cancel()
		auraTicker = nil
	end
end

local function EnsureAuraTicker()
	if auraTicker or not P or not P.NewTicker then return end
	if not AnyAuraShown() then return end
	auraTicker = P:NewTicker(0.1, function()
		for _, timer in pairs(auraTimers) do
			if timer.enabled then UpdateText(timer) end
		end
		if not AnyAuraShown() then StopAuraTicker() end
	end)
end

local function UpdateAuraButton(btn, unit, index, debuff, groupKey)
	if not btn then return end
	local name, duration, expiration, spellId = AuraInfo(unit, index, debuff)
	local timer = auraTimers[btn]
	if not running or not AuraGroupOn(groupKey) or not name or AuraHidden(name, spellId) or not duration or duration <= 0 or not expiration then
		StopTimer(timer)
		return
	end
	local remain = expiration - GetTime()
	if remain <= 0 or duration < MinDuration() then
		StopTimer(timer)
		return
	end
	if not timer then
		if InCombat() then return end
		timer = NewTimer(btn, btn)
		timer.effectParent = btn
		timer.aura = true
		auraTimers[btn] = timer
	end
	local start = expiration - duration
	if timer.start ~= start or timer.duration ~= duration then
		StartTimer(timer, start, duration)
	end
	EnsureAuraTicker()
end

local function AuraQueryReady(debuff)
	if debuff then return _G.UnitDebuff ~= nil end
	return _G.UnitBuff ~= nil
end

local function ApplyAuraCooldown(cd, unit, index, debuff)
	if not cd then return end
	if cd.IsShown and not cd:IsShown() then
		StopTimer(timers[cd])
		return
	end
	local name, duration, expiration = AuraInfo(unit, index, debuff)
	if name and duration and duration > 0 and expiration then
		ApplyCooldown(cd, expiration - duration, duration)
	elseif AuraQueryReady(debuff) then
		StopTimer(timers[cd])
	elseif cd.mloCdStart and cd.mloCdDuration then
		ApplyCooldown(cd, cd.mloCdStart, cd.mloCdDuration)
	else
		StopTimer(timers[cd])
	end
end

local function ScanXPerlList(list, unit, debuff)
	if type(list) ~= "table" then return end
	local i = 1
	while list[i] do
		local btn = list[i]
		local cd = btn and btn.cooldown
		if cd then
			if btn.IsShown and btn:IsShown() then
				local index = btn.GetID and btn:GetID()
				ApplyAuraCooldown(cd, unit, index, debuff)
			else
				StopTimer(timers[cd])
			end
		end
		i = i + 1
	end
end

local function ScanXPerlAuras(unit)
	local frames = {
		{ frame = _G.XPerl_Player, unit = "player" },
		{ frame = _G.XPerl_Target, unit = "target" },
		{ frame = _G.XPerl_Focus, unit = "focus" },
	}
	for _, info in ipairs(frames) do
		if not unit or info.unit == unit then
			local frame = info.frame
			local buffFrame = type(frame) == "table" and frame.buffFrame
			if type(buffFrame) == "table" then
				ScanXPerlList(buffFrame.buff, info.unit, false)
				ScanXPerlList(buffFrame.debuff, info.unit, true)
			end
		end
	end
end

local function RestoreAuraCooldowns()
	for cooldown, timer in pairs(timers) do
		if AuraCooldownInfo and AuraCooldownInfo(cooldown) and AuraCooldownAllowed(cooldown) and not timer.enabled then
			local start = cooldown.mloCdStart
			local duration = cooldown.mloCdDuration
			if start and duration and (cooldown.IsShown == nil or cooldown:IsShown()) then
				ApplyCooldown(cooldown, start, duration)
			end
		end
	end
end

local function ScanAuras(unit)
	for _, group in ipairs(AURA_GROUPS) do
		if not unit or group.unit == unit then
			for i = 1, group.max do
				local btn = _G[group.prefix .. i]
				if btn then
					UpdateAuraButton(btn, group.unit, i, group.debuff, group.key)
					local cd = btn.cooldown
					if not cd and btn.GetName then
						local bname = btn:GetName()
						if bname then cd = _G[bname .. "Cooldown"] end
					end
					if btn.IsShown and btn:IsShown() then
						ApplyAuraCooldown(cd, group.unit, i, group.debuff)
					elseif cd then
						StopTimer(timers[cd])
					end
				end
			end
		end
	end
	ScanXPerlAuras(unit)
	RestoreAuraCooldowns()
end

function CT.ShowOn(parent, start, duration)
	if not parent or not TextOn() then
		CT.HideOn(parent)
		return
	end
	start = tonumber(start) or 0
	duration = tonumber(duration) or 0
	if start <= 0 or duration < MinDuration() then
		CT.HideOn(parent)
		return
	end
	local timer = manual[parent]
	if not timer then
		if InCombat() then return end
		timer = NewTimer(parent, parent)
		timer.effectParent = parent
		manual[parent] = timer
	end
	if timer.start ~= start or timer.duration ~= duration then
		StartTimer(timer, start, duration)
	end
end

function CT.HideOn(parent)
	if not parent then return end
	StopTimer(manual[parent])
end

function CT.ApplySettings()
	if not running then return end
	for cooldown, timer in pairs(timers) do
		if AuraCooldownInfo and AuraCooldownInfo(cooldown) and not AuraCooldownAllowed(cooldown) then
			StopTimer(timer)
		end
	end
	if TextOn() then
		RefreshAllTimers()
	else
		for _, timer in pairs(timers) do
			if not timer.aura then StopTimer(timer) end
		end
		for _, timer in pairs(manual) do StopTimer(timer) end
		for _, timer in pairs(timers) do
			if timer.aura and timer.enabled then
				UpdateFont(timer)
				UpdateText(timer, true)
			end
		end
	end
	ScanAuras()
end

function CT.OnEnable(plugin)
	P = plugin
	running = true
	InstallHook()
	if not regenFrame then
		regenFrame = CreateFrame("Frame")
		regenFrame:Hide()
		regenFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
		regenFrame:SetScript("OnEvent", function()
			FlushPending()
			ScanAuras()
		end)
	end
	regenFrame:Show()
	if not auraFrame then
		auraFrame = CreateFrame("Frame")
		auraFrame:Hide()
		auraFrame:RegisterEvent("UNIT_AURA")
		auraFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
		auraFrame:RegisterEvent("PLAYER_FOCUS_CHANGED")
		auraFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
		auraFrame:SetScript("OnEvent", function(_, event, unit)
			if not running then return end
			if event == "UNIT_AURA" then
				if unit == "player" or unit == "target" or unit == "focus" then
					ScanAuras(unit)
				end
			else
				ScanAuras()
			end
		end)
	end
	auraFrame:Show()
	ScanAuras()
end

function CT.OnDisable()
	running = false
	HideAllTimers()
	StopAuraTicker()
	pending = {}
	if auraFrame then auraFrame:Hide() end
	if regenFrame then regenFrame:Hide() end
end

-- Exposed for the offline test.
function CT.FormatRemaining(remain)
	return TimeText(remain)
end

function CT.IsHooked()
	return hooked
end

local function HideDb()
	local plugin = P or ICD.plugin
	local d = plugin and plugin.db and plugin.db.cooldownText
	if type(d) ~= "table" then return nil end
	if type(d.auraHide) ~= "table" then d.auraHide = {} end
	return d.auraHide
end

local function Trim(s)
	if type(s) ~= "string" then return "" end
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function CT.HideList()
	return HideDb() or {}
end

function CT.HideIcon(rec)
	if type(rec) == "table" and type(rec.icon) == "string" and rec.icon ~= "" then
		return rec.icon
	end
	if type(rec) == "table" and rec.id and _G.GetSpellInfo then
		local _, _, icon = _G.GetSpellInfo(rec.id)
		if icon then return icon end
	end
	if type(rec) == "table" and rec.name and _G.GetSpellInfo then
		local _, _, icon = _G.GetSpellInfo(rec.name)
		if icon then return icon end
	end
	return "Interface\\Icons\\INV_Misc_QuestionMark"
end

function CT.AddHide(raw)
	local list = HideDb()
	if not list then return false, "Cooldowns is not ready." end
	raw = Trim(raw)
	if raw == "" then return false, "Enter a buff or debuff name." end
	local id = tonumber(raw)
	local name, rank, icon
	local function SpellInfo(query)
		if not query or not _G.GetSpellInfo then return nil end
		local n, r, ic = _G.GetSpellInfo(query)
		if type(n) == "string" and n ~= "" then return n, r, ic end
		return nil
	end
	if id then
		name, rank, icon = SpellInfo(id)
	end
	if not name then
		name, rank, icon = SpellInfo(raw)
	end
	if not name then
		local stripped = raw:gsub("%s*%([Rr]ank %d+%)%s*$", "")
		if stripped ~= raw then
			name, rank, icon = SpellInfo(stripped)
		end
	end
	if not name and ns.SpellDB then
		local db = ns.SpellDB
		local entry
		if id and db.getById then
			entry = db.getById(id)
		end
		if not entry and db.search then
			local hits = db.search(raw)
			local want = lower(raw)
			local i
			for i = 1, #(hits or {}) do
				local hit = hits[i]
				local hitName = hit and hit[db.NAME]
				if type(hitName) == "string" and lower(hitName) == want then
					entry = hit
					break
				end
				local strippedHit = type(hitName) == "string" and hitName:gsub("%s*%([Rr]ank %d+%)%s*$", "") or ""
				if strippedHit ~= "" and lower(strippedHit) == want then
					entry = hit
					break
				end
			end
		end
		if entry then
			id = id or entry[db.ID]
			name, rank, icon = SpellInfo(id)
			if not name then
				name = entry[db.NAME]
				if type(name) == "string" then
					name = name:gsub("%s*%([Rr]ank %d+%)%s*$", "")
				end
			end
		end
	end
	if not name or name == "" then
		return false, "Unknown spell: " .. raw
	end
	local want = lower(name)
	local i
	for i = 1, #list do
		local rec = list[i]
		local recName = type(rec) == "table" and rec.name or rec
		if type(recName) == "string" and lower(recName) == want then
			return false, "That name is already on the list."
		end
		if id and type(rec) == "table" and rec.id == id then
			return false, "That name is already on the list."
		end
	end
	list[#list + 1] = { name = name, id = id, icon = icon }
	CT.ApplySettings()
	return true
end

function CT.RemoveHide(index)
	local list = HideDb()
	index = tonumber(index)
	if not list or not index or not list[index] then return false end
	table.remove(list, index)
	CT.ApplySettings()
	return true
end
