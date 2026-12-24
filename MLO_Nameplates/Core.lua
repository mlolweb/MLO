-- MLO - Nameplates: camera-zoom plate lift (from NameplatesX)
-- Created by Sorcher @ Icecrown
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end

local NP = ns.Nameplates or {}
ns.Nameplates = NP

local floor, abs = math.floor, math.abs
local pairs, type, select, tonumber, tostring, pcall, next = pairs, type, select, tonumber, tostring, pcall, next
local strlower = string.lower

local MIN_DIST     = 0
local HARD_CAP     = 50
local DEFAULT_DIST = 15

local CURVE_FULL = 40
local CURVE_END  = 60

local POINT_EPS      = 0.5
local SIZE_EPS       = 0.01
local OFFSET_LIMIT   = 100
local CLICK_PAD      = 12
local INSET_EPS      = 0.05
local PASS_FIRST     = 0.05
local PASS_GAP       = 0.3
local VERIFY_EVERY   = 1.0

local PLATE_TEXTURES = {
	["interface\\targetingframe\\ui-targetingframe-flash"] = true,
	["interface\\tooltips\\nameplate-border"] = true,
}

local plugin
local db
local active = false
local plates = setmetatable({}, { __mode = "k" })
local known  = setmetatable({}, { __mode = "k" })
local appliedOffset = 0
local zoomDist = DEFAULT_DIST
local hookCalls = 0
local errShown = false
local lastN = -1
local passes, passTimer = 0, nil
local verifyElapsed = 0
local lastSaved = nil
local hooksInstalled = false
local scanPending = false
NP.shiftCount = 0

local function loadingBusy()
	if LoadingScreenFrame and LoadingScreenFrame.IsShown then
		local ok, shown = pcall(LoadingScreenFrame.IsShown, LoadingScreenFrame)
		if ok and shown then return true end
	end
	return false
end

local function Print(msg)
	if plugin and plugin.Print then plugin:Print(tostring(msg)) end
end

local function Clamp(v, lo, hi)
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

local function Round(v)
	if v >= 0 then return floor(v + 0.5) end
	return -floor(-v + 0.5)
end

local function MaxDist()
	local m = tonumber(GetCVar("cameraDistanceMax")) or 15
	local f = tonumber(GetCVar("cameraDistanceMaxFactor")) or 1
	local d = m * f
	if d < 5 then d = 15 end
	return Clamp(d, 5, HARD_CAP)
end

-- offset = near + r*min(d,40) + (r/2)*clamp(d-40, 0, 20), r = (far-near)/50
local function CurveOffset(d, near, far)
	local span = CURVE_FULL + (CURVE_END - CURVE_FULL) / 2
	local r = (far - near) / span
	local full = d < CURVE_FULL and d or CURVE_FULL
	return near + r * full + (r / 2) * Clamp(d - CURVE_FULL, 0, CURVE_END - CURVE_FULL)
end

local function ComputeOffset()
	if not active or not db or not db.enabled then return 0 end
	return Round(CurveOffset(Clamp(zoomDist, MIN_DIST, MaxDist()), db.nearOffset, db.farOffset))
end

local function FOf(point)
	if not point then return 0.5 end
	if point:find("TOP", 1, true) then return 1 end
	if point:find("BOTTOM", 1, true) then return 0 end
	return 0.5
end

local function Capture(plate, o)
	local obj = o.obj
	local n = obj:GetNumPoints() or 0
	local pts, cur, any = {}, {}, false
	for i = 1, n do
		local point, rel, relPoint, x, y = obj:GetPoint(i)
		local shift = (rel == nil or rel == plate)
		pts[i] = { point, rel or plate, relPoint or point, x or 0, y or 0, shift, FOf(relPoint or point) }
		cur[i] = y or 0
		if shift then any = true end
	end
	o.pts, o.cur, o.n, o.any = pts, cur, n, any
	o.tgt = o.tgt or {}
end

local function IsOurs(o)
	local obj = o.obj
	if (obj:GetNumPoints() or 0) ~= o.n then return false end
	for i = 1, o.n do
		local point, _, _, x, y = obj:GetPoint(i)
		local p = o.pts[i]
		if point ~= p[1] or abs((x or 0) - p[4]) > POINT_EPS or abs((y or 0) - o.cur[i]) > POINT_EPS then
			return false
		end
	end
	return true
end

local function ApplyObj(plate, o, off, dh, fixed)
	if not IsOurs(o) then Capture(plate, o) end
	if not o.any then return end
	local pts, cur, tgt = o.pts, o.cur, o.tgt
	local changed = false
	for i = 1, o.n do
		local p = pts[i]
		local y = p[5]
		if p[6] then y = y + off - (p[7] - fixed) * dh end
		tgt[i] = y
		if abs(y - cur[i]) > 0.001 then changed = true end
	end
	if not changed then return end
	local obj = o.obj
	obj:ClearAllPoints()
	for i = 1, o.n do
		local p = pts[i]
		obj:SetPoint(p[1], p[2], p[3], p[4], tgt[i])
		cur[i] = tgt[i]
	end
end

local function SyncSize(plate, st, want)
	local cur = plate:GetHeight() or 0
	if cur <= 0 then return 0 end
	if st.hSet and abs(cur - st.hSet) > SIZE_EPS then
		st.h0, st.hSet = cur, nil
	elseif not st.hSet then
		st.h0 = cur
	end
	local target = st.h0 + want
	if abs(target - cur) > SIZE_EPS and not InCombatLockdown() then
		plate:SetHeight(target)
		st.hSet = (want > 0) and target or nil
		cur = plate:GetHeight() or cur
	end
	return cur - st.h0
end

local function Unclamp(plate, st)
	if not st.clamped then return end
	plate:SetClampRectInsets(0, 0, 0, 0)
	plate:SetClampedToScreen(st.clamp0 and true or false)
	st.clamped, st.ins = false, nil
end

local function Lift(plate, st, lift)
	local point, rel, relPoint, _, y = plate:GetPoint(1)
	if lift <= 0 or not point or not st.h0 then Unclamp(plate, st) return false end
	local ref = 0
	rel = rel or plate:GetParent()
	if rel and rel.GetBottom then
		local b, t = rel:GetBottom(), rel:GetTop()
		if b and t then
			ref = (b + FOf(relPoint or point) * (t - b)) * (rel:GetEffectiveScale() or 1) / (plate:GetEffectiveScale() or 1)
		end
	end
	local bottom = ref + (y or 0) - FOf(point) * st.h0 + lift
	if bottom <= 0 then Unclamp(plate, st) return false end
	-- Bottom inset creates the camera lift. Left/right/top use the signs that let
	-- that edge leave the screen (positive left/bottom, negative right/top).
	local w, h = plate:GetWidth() or 0, plate:GetHeight() or 0
	local left, right, top, bot = w, -w, -h, -bottom
	local ins = st.ins
	if not st.clamped then
		st.clamp0 = plate:IsClampedToScreen()
		plate:SetClampedToScreen(true)
		st.clamped = true
	end
	if not ins
		or abs(ins[1] - left) > INSET_EPS or abs(ins[2] - right) > INSET_EPS
		or abs(ins[3] - top) > INSET_EPS or abs(ins[4] - bot) > INSET_EPS then
		plate:SetClampRectInsets(left, right, top, bot)
		st.ins = { left, right, top, bot }
	end
	return true
end

local function Layout(plate, st, off)
	local lift = off > 0 and off or 0
	local want = (lift > 0 and db and db.clickArea) and CLICK_PAD or 0
	local dh = SyncSize(plate, st, want)
	plate.NameplateTopPad = dh or 0   -- extra click height above the visible plate
	local lifted = Lift(plate, st, lift)
	st.mode, st.lift, st.dh = lifted, lift, dh
	local shift = lifted and 0 or off
	local fixed = lifted and 0 or FOf(plate:GetPoint(1))
	local objs = st.objs
	for i = 1, #objs do ApplyObj(plate, objs[i], shift, dh, fixed) end
end

-- Slide the whole plate right so a class icon can sit on its left.
-- Blizzard writes the plate anchor each frame; put the icon gap back on top of that.
local function ApplyIconShift(plate, st)
	if not plate or not plate.GetPoint then return end
	local point, rel, relPoint, x, y = plate:GetPoint(1)
	if not point then return end
	x = x or 0
	local shift = st.iconShift or 0
	local applied = st.appliedShift or 0
	local base = st.baseX
	if base == nil then
		base = x - applied
		st.baseX = base
	else
		local expected = base + applied
		if abs(x - expected) > 0.5 then
			base = x
			st.baseX = base
		end
	end
	local want = base + shift
	st.appliedShift = shift
	if abs(x - want) > 0.5 then
		plate:SetPoint(point, rel or plate:GetParent(), relPoint or point, want, y)
	end
end

function NP.NoteShift(st, shift)
	if not st then return end
	shift = shift or 0
	local prev = st.iconShift
	if prev == nil then prev = 0 end
	if prev == shift then
		st.iconShift = shift
		return
	end
	if prev ~= 0 then NP.shiftCount = NP.shiftCount - 1 end
	if shift ~= 0 then NP.shiftCount = NP.shiftCount + 1 end
	if NP.shiftCount < 0 then NP.shiftCount = 0 end
	st.iconShift = shift
end

function NP.ApplyIconShift(plate, st)
	ApplyIconShift(plate, st)
end

local function SafeLayout(plate, st, off)
	local ok, err = pcall(Layout, plate, st, off)
	if not ok and not errShown then
		errShown = true
		Print("layout error (shown once): " .. tostring(err))
	end
end

function NP.Reflow(plate, st)
	if not active or not plate or not st or not st.objs then return end
	SafeLayout(plate, st, appliedOffset)
end

local function ApplyAll()
	if not db then return end
	local off = ComputeOffset()
	appliedOffset = off
	for plate, st in pairs(plates) do
		if plate:IsShown() then SafeLayout(plate, st, off) end
	end
end

local function RequestPass()
	passes = 2
	if not passTimer or passTimer > PASS_FIRST then passTimer = PASS_FIRST end
end

local function IsNameplate(f)
	for i = 1, (f:GetNumRegions() or 0) do
		local r = select(i, f:GetRegions())
		if r and r.GetObjectType and r:GetObjectType() == "Texture" then
			local tex = r:GetTexture()
			if type(tex) == "string" then
				tex = strlower(tex):gsub("/", "\\")
				if PLATE_TEXTURES[tex] then return true end
			end
		end
	end
	return false
end

local function Register(f)
	local tries = known[f]
	if tries == true or tries == false then return end
	if f:GetName() then known[f] = false return end
	known[f] = (tries or 0) + 1
	if not IsNameplate(f) then return end

	local st = { objs = {}, dh = 0, lift = 0 }
	local function add(obj)
		local o = { obj = obj }
		Capture(f, o)
		st.objs[#st.objs + 1] = o
	end
	for i = 1, (f:GetNumRegions() or 0) do
		local r = select(i, f:GetRegions())
		if r then add(r) end
	end
	local function relayout()
		if db and active then
			SafeLayout(f, st, appliedOffset)
			RequestPass()
		end
	end
	for i = 1, (f:GetNumChildren() or 0) do
		local c = select(i, f:GetChildren())
		if c and c.GetObjectType and c:GetObjectType() == "StatusBar" then
			add(c)
			st.bar = st.bar or c
			pcall(c.HookScript, c, "OnShow", relayout)
		end
	end

	known[f] = true
	plates[f] = st
	pcall(f.HookScript, f, "OnShow", relayout)
	if f:IsShown() then relayout() end
end

local function Scan(force)
	if not WorldFrame or not WorldFrame.GetChildren then return end
	local kids = { WorldFrame:GetChildren() }
	for i = 1, #kids do
		local f = kids[i]
		local k = known[f]
		if k == nil or (force and type(k) == "number") then Register(f) end
	end
end

local function ForceRescan()
	if not active then return end
	-- Login calls this while the loading screen is still up. Scanning and
	-- moving plates there can keep the client from finishing enter-world.
	if loadingBusy() then
		scanPending = true
		return
	end
	scanPending = false
	lastN = -1
	Scan(true)
	if db then ApplyAll() end
	RequestPass()
end

local function UpdateLifts()
	for plate, st in pairs(plates) do
		if st.lift > 0 and plate:IsShown() then
			local ok, lifted = pcall(Lift, plate, st, st.lift)
			if ok and lifted ~= st.mode then SafeLayout(plate, st, st.lift) end
		end
	end
end

local SyncSavedDistance

local function OnScannerUpdate(_, elapsed)
	if not active or not WorldFrame then return end
	-- The loading screen calls OnUpdate with elapsed 0 in a loop until the UI
	-- stops changing. Scanning or moving plates there never lets login finish.
	if not elapsed or elapsed <= 0 then return end
	if scanPending or loadingBusy() then
		if loadingBusy() then return end
		ForceRescan()
		if NP.Style and NP.Style.Refresh then NP.Style.Refresh() end
	end
	local n = WorldFrame:GetNumChildren()
	if n ~= lastN then
		lastN = n
		Scan(false)
		RequestPass()
	end
	if passTimer then
		passTimer = passTimer - elapsed
		if passTimer <= 0 then
			Scan(true)
			ApplyAll()
			passes = passes - 1
			passTimer = (passes > 0) and PASS_GAP or nil
		end
	end
	verifyElapsed = verifyElapsed + elapsed
	if verifyElapsed >= VERIFY_EVERY then
		verifyElapsed = 0
		SyncSavedDistance(false)
		Scan(true)
		if next(plates) then ApplyAll() end
	end
	if appliedOffset > 0 and next(plates) then UpdateLifts() end
	if NP.Style and NP.Style.Tick then NP.Style.Tick(elapsed, plates) end
	if (NP.shiftCount or 0) > 0 then
		for plate, st in pairs(plates) do
			if (st.iconShift or 0) ~= 0 and plate:IsShown() then ApplyIconShift(plate, st) end
		end
	end
end

local scannerBusy = false
local scanner = CreateFrame("Frame")
scanner:Hide()
scanner:SetScript("OnUpdate", function(self, elapsed)
	if scannerBusy then return end
	scannerBusy = true
	local ok, err = pcall(OnScannerUpdate, self, elapsed)
	scannerBusy = false
	if not ok and not errShown then
		errShown = true
		Print("update error (shown once): " .. tostring(err))
	end
end)

local function ZoomChanged()
	if ComputeOffset() ~= appliedOffset then ApplyAll() end
end

local function SetZoom(d)
	d = Clamp(d, MIN_DIST, MaxDist())
	if d ~= zoomDist then
		zoomDist = d
		ZoomChanged()
	end
end

local function ResetZoomEstimate()
	if not active then return end
	SetZoom(DEFAULT_DIST)
end

function SyncSavedDistance(initial)
	local saved = tonumber(GetCVar("cameraSavedDistance"))
	if not saved or saved <= 0 then return end
	if (initial and hookCalls == 0) or (lastSaved and abs(saved - lastSaved) > 0.05) then SetZoom(saved) end
	lastSaved = saved
end

local function InstallHooks()
	if hooksInstalled then return end
	hooksInstalled = true
	hooksecurefunc("CameraZoomIn", function(inc)
		if not active then return end
		hookCalls = hookCalls + 1
		SetZoom(zoomDist - (tonumber(inc) or 1))
	end)
	hooksecurefunc("CameraZoomOut", function(inc)
		if not active then return end
		hookCalls = hookCalls + 1
		SetZoom(zoomDist + (tonumber(inc) or 1))
	end)
	for _, name in pairs({ "SetView", "ResetView", "NextView", "PrevView" }) do
		if type(_G[name]) == "function" then hooksecurefunc(name, ResetZoomEstimate) end
	end
	hooksecurefunc("SetCVar", function(name)
		if not active then return end
		if type(name) == "string" and strlower(name):find("nameplate", 1, true) then ForceRescan() end
	end)
	for _, name in pairs({ "ShowNameplates", "HideNameplates", "ShowFriendNameplates", "HideFriendNameplates" }) do
		if type(_G[name]) == "function" then
			hooksecurefunc(name, function()
				if active then ForceRescan() end
			end)
		end
	end
end

local function StandDownLite()
	local fn = _G.NameplatesXLite_StandDown
	if type(fn) == "function" then fn() end
end

local function OnEvent(self, event, arg1)
	if not active then return end
	if event == "ADDON_LOADED" then
		if arg1 == "NameplatesX-Lite" then StandDownLite() end
		return
	elseif event == "CVAR_UPDATE" then
		if type(arg1) == "string" and strlower(arg1):find("nameplate", 1, true) then ForceRescan() end
	else
		if event ~= "PLAYER_REGEN_ENABLED" then SyncSavedDistance(true) end
		ForceRescan()
	end
end

local function Normalize()
	if type(db.enabled) ~= "boolean" then db.enabled = true end
	if type(db.clickArea) ~= "boolean" then db.clickArea = true end
	if type(db.styleEnabled) ~= "boolean" then db.styleEnabled = false end
	if type(db.classIcon) ~= "boolean" then db.classIcon = true end
	if type(db.iconEnemies) ~= "boolean" then db.iconEnemies = true end
	db.nearOffset = Clamp(Round(tonumber(db.nearOffset) or 0), -OFFSET_LIMIT, OFFSET_LIMIT)
	db.farOffset = Clamp(Round(tonumber(db.farOffset) or 0), -OFFSET_LIMIT, OFFSET_LIMIT)
	local size = Round(tonumber(db.iconSize) or 20)
	if size < 12 then size = 12 elseif size > 40 then size = 40 end
	db.iconSize = size
end

local function EnsureEvents()
	if not plugin or not plugin.RegisterEvent then return end
	if plugin.IsEventRegistered and plugin:IsEventRegistered("PLAYER_ENTERING_WORLD") then return end
	plugin:RegisterEvent("ADDON_LOADED", OnEvent)
	plugin:RegisterEvent("VARIABLES_LOADED", OnEvent)
	plugin:RegisterEvent("PLAYER_LOGIN", OnEvent)
	plugin:RegisterEvent("PLAYER_ENTERING_WORLD", OnEvent)
	plugin:RegisterEvent("PLAYER_REGEN_ENABLED", OnEvent)
	plugin:RegisterEvent("CVAR_UPDATE", OnEvent)
end

function NP.Bind(p)
	plugin = p
	db = p and p.db
	if db then Normalize() end
	if NP.Style and NP.Style.Bind then NP.Style.Bind(db) end
end

function NP.Start()
	if not plugin or not db then return end
	Normalize()
	active = true
	InstallHooks()
	StandDownLite()
	EnsureEvents()
	SyncSavedDistance(true)
	scanner:Show()
	if NP.Style then
		if NP.Style.Watch then NP.Style.Watch(plates) end
		if NP.Style.Bind then NP.Style.Bind(db) end
	end
	if loadingBusy() then
		scanPending = true
		return
	end
	ForceRescan()
	if NP.Style and NP.Style.Refresh then NP.Style.Refresh() end
end

function NP.Stop()
	active = false
	if NP.Style and NP.Style.Stop then NP.Style.Stop() end
	if db then
		appliedOffset = 0
		for plate, st in pairs(plates) do
			SafeLayout(plate, st, 0)
		end
	end
	scanner:Hide()
end

function NP.Apply(key)
	if not active or not db then return end
	if key == "nearOffset" or key == "farOffset" then
		db[key] = Clamp(Round(tonumber(db[key]) or 0), -OFFSET_LIMIT, OFFSET_LIMIT)
	end
	if key == "iconSize" or key == nil then
		local size = Round(tonumber(db.iconSize) or 20)
		if size < 12 then size = 12 elseif size > 40 then size = 40 end
		db.iconSize = size
	end
	ApplyAll()
	RequestPass()
	if NP.Style and NP.Style.Refresh then NP.Style.Refresh() end
end
