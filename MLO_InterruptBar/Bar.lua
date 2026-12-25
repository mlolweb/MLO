-- MLO - Interrupt Bar icon frame, preview, and test mode
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local IB = ns.InterruptBar
if not IB then return end

local T = ns.Theme
local pairs, tostring = pairs, tostring
local floor = math.floor
local GetTime = _G.GetTime
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local STANDARD_TEXT_FONT = _G.STANDARD_TEXT_FONT

local Bar = {}
IB.Bar = Bar

local P
local bar
local pool = {}
local active = {}
local ticker
local testHandle
local testUntil = 0
local holdTest = false
local windowShown = false
local windowPage
local moving = false
local canDrag = false

local PLATE_BG = { 0.06, 0.06, 0.08, 0.82 }
local PLATE_EDGE = { 0.35, 0.35, 0.4, 1 }

local function Db()
	return P and P.db
end

local function Now()
	if GetTime then return GetTime() end
	return 0
end

local function Testing()
	return testUntil > Now()
end

local function Placement()
	local db = Db()
	if not db or db.lock then return false end
	return windowShown and windowPage == IB.PAGE
end

local function CountActive()
	local n, _ = 0
	for _ in pairs(active) do n = n + 1 end
	return n
end

local function CornerScreen(point)
	if not bar then return nil end
	if point == "TOPRIGHT" then return bar:GetRight(), bar:GetTop() end
	if point == "BOTTOMLEFT" then return bar:GetLeft(), bar:GetBottom() end
	if point == "BOTTOMRIGHT" then return bar:GetRight(), bar:GetBottom() end
	if point == "CENTER" then return bar:GetCenter() end
	return bar:GetLeft(), bar:GetTop()
end

-- How many screen pixels one SetPoint offset moves, and where UIParent center is.
local function ProbeOffset()
	bar:ClearAllPoints()
	bar:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	local ox, oy = bar:GetCenter()
	if not ox or not oy then return nil end
	bar:SetPoint("CENTER", UIParent, "CENTER", 100, 0)
	local nx = bar:GetCenter()
	local perX = (nx and nx ~= ox) and ((nx - ox) / 100) or 1
	bar:SetPoint("CENTER", UIParent, "CENTER", 0, 100)
	local _, ny = bar:GetCenter()
	local perY = (ny and ny ~= oy) and ((ny - oy) / 100) or 1
	return ox, oy, perX, perY
end

local function WritePos(point, x, y)
	local db = Db()
	if not db then return end
	if type(db.pos) ~= "table" then db.pos = {} end
	db.pos.point = point
	db.pos.rel = "CENTER"
	db.pos.x = x
	db.pos.y = y
end

-- Convert whatever anchor StartMoving left into the grow corner.
local function SavePosition()
	local db = Db()
	if not db or not bar or not bar.GetCenter then return end
	local point = IB.AnchorPoint(db.grow)
	local sx, sy = CornerScreen(point)
	if not sx or not sy then return end
	local ox, oy, perX, perY = ProbeOffset()
	if not ox then return end
	local x = (sx - ox) / perX
	local y = (sy - oy) / perY
	bar:SetPoint(point, UIParent, "CENTER", x, y)
	WritePos(point, x, y)
end

local function ApplyAnchor()
	local db = Db()
	if not db or not bar or moving then return end
	local pos = db.pos or {}
	bar:ClearAllPoints()
	bar:SetPoint(pos.point or "CENTER", UIParent, pos.rel or "CENTER", tonumber(pos.x) or 0, tonumber(pos.y) or 0)
end

-- Pin the grow corner before a resize so the bar only extends in the grow direction.
local function RebaseAnchor(point, newW, newH)
	local db = Db()
	if not db or not bar or moving then return end
	if type(db.pos) ~= "table" then db.pos = {} end
	if db.pos.point == point then return end
	local sx, sy = CornerScreen(point)
	if sx and sy and bar:GetCenter() then
		local ox, oy, perX, perY = ProbeOffset()
		if ox then
			local x = (sx - ox) / perX
			local y = (sy - oy) / perY
			WritePos(point, x, y)
			bar:SetPoint(point, UIParent, "CENTER", x, y)
			return
		end
	end
	local scale = (bar.GetScale and bar:GetScale()) or 1
	if not scale or scale == 0 then scale = 1 end
	local cx = tonumber(db.pos.x) or 0
	local cy = tonumber(db.pos.y) or 0
	local hw = (newW or 0) * scale / 2
	local hh = (newH or 0) * scale / 2
	local x, y = cx, cy
	if point == "TOPLEFT" then
		x, y = cx - hw, cy + hh
	elseif point == "TOPRIGHT" then
		x, y = cx + hw, cy + hh
	elseif point == "BOTTOMLEFT" then
		x, y = cx - hw, cy - hh
	elseif point == "BOTTOMRIGHT" then
		x, y = cx + hw, cy - hh
	end
	WritePos(point, x, y)
end

local function CreateIcon()
	local b = CreateFrame("Frame", nil, bar)
	b:SetWidth(IB.ICON)
	b:SetHeight(IB.ICON)
	local tex = b:CreateTexture(nil, "BACKGROUND")
	tex:SetAllPoints(b)
	tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local cd = CreateFrame("Cooldown", nil, b)
	cd:SetAllPoints(b)
	cd.noCooldownCount = true
	cd.noomnicc = true
	local text = cd:CreateFontString(nil, "OVERLAY")
	text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
	text:SetPoint("CENTER", b, "CENTER", 0, 0)
	text:SetJustifyH("CENTER")
	b.tex, b.cd, b.text = tex, cd, text
	b:Hide()
	return b
end

local function Acquire()
	local b = pool[#pool]
	if b then
		pool[#pool] = nil
		return b
	end
	return CreateIcon()
end

local function ReleaseIcon(b)
	if not b then return end
	b.key = nil
	b.sec = nil
	b:Hide()
	b:ClearAllPoints()
	if b.cd then b.cd:Hide() end
	if b.text then b.text:SetText("") end
	pool[#pool + 1] = b
end

local function Paint(t, remain)
	local sec = floor(remain + 0.5)
	if sec < 1 then sec = 0 end
	if t.sec == sec then return end
	t.sec = sec
	if not t.icon or not t.icon.text then return end
	if sec < 1 then
		t.icon.text:SetText("")
		return
	end
	t.icon.text:SetText(tostring(sec))
	if sec < 6 then
		t.icon.text:SetTextColor(1, 0, 0, 1)
	else
		t.icon.text:SetTextColor(1, 1, 0, 1)
	end
end

local function StopKey(key)
	local t = active[key]
	if not t then return end
	active[key] = nil
	ReleaseIcon(t.icon)
	t.icon = nil
end

local function EnsureTicker()
	if ticker or not P then return end
	ticker = P:NewTicker(0.1, function()
		if not P or not P:IsRunning() then return end
		local now = Now()
		local gone, n, key, t = {}, 0
		for key, t in pairs(active) do
			local remain = t.start + t.duration - now
			if remain <= 0 then
				n = n + 1
				gone[n] = key
			else
				Paint(t, remain)
			end
		end
		local i
		for i = 1, n do StopKey(gone[i]) end
		if n > 0 then Bar.Layout() end
		if not next(active) and testUntil <= now then
			if ticker then ticker:Cancel() end
			ticker = nil
		end
	end)
end

local function SortList()
	local list, n, _, t = {}, 0
	for _, t in pairs(active) do
		local show = true
		if not t.test and IB.Duel and IB.Duel.Active and IB.Duel.Active() then
			show = IB.Duel.Shows(t.guid, t.owner, t.name)
		end
		if show then
			n = n + 1
			list[n] = t
		elseif t.icon then
			t.icon:Hide()
		end
	end
	table.sort(list, function(a, b)
		if a.sort == b.sort then
			if a.test ~= b.test then return not a.test end
			return tostring(a.guid) < tostring(b.guid)
		end
		return a.sort < b.sort
	end)
	return list, n
end

local function ShowPlate(on)
	if not bar then return end
	if on then
		if T and T.Backdrop then
			T.Backdrop(bar, PLATE_BG, PLATE_EDGE)
		end
	elseif bar.SetBackdrop then
		bar:SetBackdrop(nil)
	end
end

function Bar.Layout()
	if not bar or not P then return end
	local db = Db()
	if not db then return end
	local running = P:IsRunning()
	local nIcons
	local list
	list, nIcons = SortList()
	local placement = running and Placement()
	local testing = running and Testing()
	local show = running and (placement or testing or nIcons > 0)
	if not show then
		if moving then
			bar:StopMovingOrSizing()
			moving = false
			SavePosition()
		end
		canDrag = false
		bar:Hide()
		bar:EnableMouse(false)
		return
	end
	local per = IB.IconsPerRow(db, IB.SpellCount(db))
	local grow = db.grow
	local cap = db.rows * per
	if cap < 1 then cap = 1 end
	if cap > IB.MAX_ICONS then cap = IB.MAX_ICONS end
	local shown = nIcons
	if shown > cap then shown = cap end
	local slots = shown
	if placement or testing then slots = cap end
	if slots < 1 then slots = 1 end
	local w, h = IB.GridSize(slots, per, grow, IB.ICON, IB.GAP)
	RebaseAnchor(IB.AnchorPoint(grow), w, h)
	bar:SetScale(db.scale)
	bar:SetAlpha(db.opacity)
	bar:SetWidth(w)
	bar:SetHeight(h)
	local strata = (placement or testing) and "DIALOG" or "MEDIUM"
	if bar:GetFrameStrata() ~= strata then
		bar:SetFrameStrata(strata)
		bar:SetFrameLevel(20)
	end
	ShowPlate(placement or testing)
	canDrag = placement or (testing and not db.lock)
	if moving and not canDrag then
		bar:StopMovingOrSizing()
		moving = false
		SavePosition()
	end
	bar:EnableMouse(canDrag and true or false)
	ApplyAnchor()
	local i, t, x, y
	for i = 1, nIcons do
		t = list[i]
		if t.icon then
			if i <= shown then
				x, y = IB.Slot(i, slots, per, grow, IB.ICON, IB.GAP)
				t.icon:ClearAllPoints()
				t.icon:SetPoint("TOPLEFT", bar, "TOPLEFT", x, y)
				t.icon:Show()
			else
				t.icon:Hide()
			end
		end
	end
	bar:Show()
end

local function Arm(t)
	local icon = t.icon or Acquire()
	t.icon = icon
	icon.key = t.key
	icon.tex:SetTexture(IB.IconTexture(t.spellId))
	icon.cd:Show()
	icon.cd:SetCooldown(t.start, t.duration)
	icon.sec = nil
	Paint(t, t.start + t.duration - Now())
	EnsureTicker()
end

function Bar.Start(guid, spellId, duration, isTest, name, owner)
	if not P or not P:IsRunning() or not bar then return end
	spellId = tonumber(spellId)
	duration = tonumber(duration)
	if not spellId or not guid or not duration or duration <= 0 then return end
	if CountActive() >= IB.MAX_ICONS and not active[(isTest and "test:" or "live:") .. tostring(guid) .. ":" .. spellId] then
		return
	end
	local key = (isTest and "test:" or "live:") .. tostring(guid) .. ":" .. spellId
	local t = active[key]
	local entry = IB.Entry(spellId)
	local rec = Db() and Db().spells and Db().spells[spellId]
	local sort = (type(rec) == "table" and tonumber(rec.sort)) or (entry and entry.sort) or (100000 + spellId)
	if not t then
		t = {
			key = key,
			guid = guid,
			spellId = spellId,
			test = isTest and true or false,
			sort = sort,
		}
		active[key] = t
	end
	t.start = Now()
	t.duration = duration
	t.sort = sort
	t.name = name
	t.owner = owner or guid
	Arm(t)
	Bar.Layout()
end

local function ClearKind(wantTest)
	local gone, n, key, t = {}, 0
	for key, t in pairs(active) do
		if t.test == wantTest then
			n = n + 1
			gone[n] = key
		end
	end
	local i
	for i = 1, n do StopKey(gone[i]) end
	if n > 0 then Bar.Layout() end
end

function Bar.ClearReal()
	ClearKind(false)
end

local function LiveSpell(spellId)
	local _, t
	for _, t in pairs(active) do
		if not t.test and t.spellId == spellId then return true end
	end
	return false
end

local function SyncLive()
	local db = Db()
	if not db then return end
	local spells = db.spells or {}
	local gone, n, key, t = {}, 0
	for key, t in pairs(active) do
		if not t.test then
			local rec = spells[t.spellId]
			if type(rec) ~= "table" or rec.enabled == false then
				n = n + 1
				gone[n] = key
			else
				local dur = tonumber(rec.duration)
				if dur and dur > 0 and dur ~= t.duration then
					t.duration = dur
					t.sec = nil
					if t.icon and t.icon.cd then
						t.icon.cd:SetCooldown(t.start, dur)
					end
				end
				local entry = IB.Entry(t.spellId)
				if entry then t.sort = entry.sort end
			end
		end
	end
	local i
	for i = 1, n do StopKey(gone[i]) end
end

local function IconCap()
	local db = Db()
	if not db then return 1 end
	local per = IB.IconsPerRow(db, IB.SpellCount(db))
	local cap = (tonumber(db.rows) or 1) * per
	if cap < 1 then cap = 1 end
	if (tonumber(db.perRow) or 1) >= 1 and cap > IB.MAX_ICONS then cap = IB.MAX_ICONS end
	return cap
end

local function EnsureTestIcons()
	local db = Db()
	if not db then return end
	local rows = IB.BySort(db)
	local live = 0
	local _, t
	for _, t in pairs(active) do
		if not t.test then live = live + 1 end
	end
	local room = IconCap() - live
	if room < 0 then room = 0 end
	local infinite = (tonumber(db.perRow) or 1) < 1
	local want, n, i = {}, 0
	for i = 1, #rows do
		local row = rows[i]
		if (infinite or row.enabled) and row.duration > 0 and not LiveSpell(row.id) then
			n = n + 1
			if n > room then break end
			want[row.id] = row
		end
	end
	local gone, g, key, t = {}, 0
	for key, t in pairs(active) do
		if t.test then
			local row = want[t.spellId]
			if not row then
				g = g + 1
				gone[g] = key
			else
				want[t.spellId] = nil
				if t.duration ~= row.duration then
					t.duration = row.duration
					t.sec = nil
					if t.icon and t.icon.cd then
						t.icon.cd:SetCooldown(t.start, row.duration)
					end
				end
				t.sort = row.sort
			end
		end
	end
	for i = 1, g do StopKey(gone[i]) end
	local id, row
	for id, row in pairs(want) do
		Bar.Start("test", id, row.duration, true)
	end
end

local function LeaveHoldCompact()
	local Win = ns.Window
	if not Win or not Win.IsCompactHeader or not Win.IsCompactHeader() then return end
	if Win.GetCompactMode and Win.GetCompactMode() ~= "drag" then return end
	Win.SetCompactHeader(false)
end

local function EndTest()
	testHandle = nil
	local wait = testUntil - Now()
	if wait > 0.05 then
		if P then testHandle = P:After(wait, EndTest) end
		return
	end
	testUntil = 0
	local wasHold = holdTest
	holdTest = false
	ClearKind(true)
	if wasHold then LeaveHoldCompact() end
end

local function ArmTest(seconds)
	testUntil = Now() + seconds
	if testHandle then testHandle:Cancel() end
	if P then testHandle = P:After(seconds, EndTest) end
	EnsureTestIcons()
	EnsureTicker()
	Bar.Layout()
end

function Bar.CancelTest()
	testUntil = 0
	if testHandle then
		testHandle:Cancel()
		testHandle = nil
	end
	ClearKind(true)
end

function Bar.StopHoldTest(restore)
	local was = holdTest
	holdTest = false
	Bar.CancelTest()
	if restore and was then LeaveHoldCompact() end
end

function Bar.IsHoldTest()
	return holdTest and true or false
end

function Bar.StartHoldTest()
	if not P or not P:IsRunning() then return end
	holdTest = true
	if P.db and P.db.lock and P.Set then P:Set("lock", false) end
	ArmTest(IB.TEST_HOLD_SECONDS or 60)
	local Win = ns.Window
	if Win and Win.SetCompactHeader then
		Win.SetCompactHeader(true, {
			mode = "drag",
			label = "Test mode",
			tipTitle = "Test mode",
			tipText = "Click to stop the preview and restore the window. You can also click the title bar.",
			onToggle = function() Bar.StopHoldTest(true) end,
			onDismiss = function() Bar.StopHoldTest(false) end,
		})
	end
end

function Bar.ToggleHoldTest()
	if holdTest then
		Bar.StopHoldTest(true)
		return
	end
	Bar.StartHoldTest()
end

function Bar.PokeTest()
	if not P or not P:IsRunning() or holdTest then return end
	ArmTest(IB.TEST_SECONDS)
end

function Bar.Apply()
	if not P then return end
	IB.Sanitize(P.db)
	SyncLive()
	if Testing() then EnsureTestIcons() end
	Bar.Layout()
end

function Bar.OnConfigChanged()
	Bar.Apply()
	Bar.PokeTest()
end

function Bar.SyncWindow(page)
	if page ~= nil then
		windowPage = page
	elseif ns.db and ns.db.global and ns.db.global.window then
		windowPage = ns.db.global.window.lastPage
	end
	windowShown = ns.Window and ns.Window.IsShown and ns.Window.IsShown() and true or false
	Bar.Layout()
end

local function Build()
	if bar then return end
	bar = CreateFrame("Frame", nil, UIParent)
	bar:SetFrameStrata("MEDIUM")
	bar:SetFrameLevel(20)
	bar:SetClampedToScreen(true)
	bar:SetMovable(true)
	bar:SetWidth(IB.ICON)
	bar:SetHeight(IB.ICON)
	bar:Hide()
	bar:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" or not canDrag then return end
		moving = true
		self:StartMoving()
	end)
	bar:SetScript("OnMouseUp", function(self, button)
		if button ~= "LeftButton" then return end
		if moving then
			self:StopMovingOrSizing()
			moving = false
			SavePosition()
		end
	end)
end

function Bar.Bind(plugin)
	P = plugin
end

function Bar.Enable(plugin)
	P = plugin
	IB.Ensure(plugin.db)
	Build()
	holdTest = false
	testUntil = 0
	Bar.SyncWindow()
	Bar.Apply()
end

function Bar.Disable()
	local wasHold = holdTest
	holdTest = false
	testUntil = 0
	if testHandle then testHandle:Cancel() end
	testHandle = nil
	if ticker then ticker:Cancel() end
	ticker = nil
	local key
	for key in pairs(active) do StopKey(key) end
	moving = false
	canDrag = false
	if bar then
		bar:EnableMouse(false)
		bar:Hide()
	end
	if wasHold then LeaveHoldCompact() end
end
