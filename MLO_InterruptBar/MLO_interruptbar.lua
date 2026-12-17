-- MLO - Interrupt Bar plugin
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local IB = ns.InterruptBar
if not IB then return end

local P

local function LockEntry()
	return {
		type = "toggle",
		key = "lock",
		width = "half",
		label = "Lock bar",
		desc = "Hides the placement bar. Live cooldown icons still show. Unlocked, the placement bar shows while this page is open or the MLO window is minimized.",
	}
end

local function TestEntry()
	return {
		type = "execute",
		width = "half",
		align = "right",
		label = "Test mode",
		desc = "Unlocks the bar and shows enabled spells for 60 seconds. The window collapses to a Test mode button. Closing the window or locking the bar stops it.",
		func = function()
			if IB.Bar and IB.Bar.ToggleHoldTest then IB.Bar.ToggleHoldTest() end
		end,
	}
end

local function BarSettings()
	return {
		LockEntry(),
		TestEntry(),
		{ type = "range", key = "scale", label = "Scale", min = 0.5, max = 2.5, step = 0.05,
			desc = "Size of the bar and its icons." },
		{ type = "range", key = "opacity", label = "Opacity", min = 0.2, max = 1, step = 0.05, isPercent = true },
		{ type = "range", key = "rows", label = "Rows", min = 1, max = 5, step = 1,
			desc = "How many lines the bar uses. Icons past this many rows stay hidden." },
		{ type = "range", key = "perRow", label = "Icons per row", min = 1, max = 20, step = 1,
			infinity = true,
			desc = "How many icons pack along the grow direction before the next line. To select all spells, max the slider. They are split across the rows.",
			get = function(p)
				local v = p.db and tonumber(p.db.perRow)
				if v == 0 then return 21 end
				return v
			end,
			set = function(p, v)
				if tonumber(v) and v >= 21 then p:Set("perRow", 0) else p:Set("perRow", v) end
			end },
		{ type = "select", key = "grow", label = "Grow direction",
			values = { right = "Right", left = "Left", top = "Top", bottom = "Bottom" },
			sorting = { "right", "left", "top", "bottom" },
			desc = "Right and left wrap downward. Top and bottom wrap to the right." },
		{ type = "description", fontSize = "small",
			label = "Changing scale, opacity, rows, icons per row, or grow direction shows the enabled spells for 10 seconds. Drag the bar while it is unlocked." },
	}
end

local function SpellSettings()
	return {
		LockEntry(),
		TestEntry(),
		{
			type = "custom",
			height = 280,
			setup = function(host)
				if IB.List then IB.List.Mount(host) end
			end,
			refresh = function()
				if IB.List then IB.List.Refresh() end
			end,
			teardown = function()
				if IB.List then IB.List.Unmount() end
			end,
		},
	}
end

local def = {
	id = "interruptbar",
	name = "Interrupt Bar",
	version = "1.0",
	category = "Combat",
	desc = "Enemy interrupt and cooldown icons after a hostile player casts a tracked spell.",
	icon = "Interface\\Icons\\Ability_Kick",
	defaultEnabled = false,
	defaults = {
		lock = false,
		scale = 1,
		opacity = 1,
		rows = 1,
		perRow = 10,
		grow = "right",
		seeded = false,
		pos = { point = "CENTER", rel = "CENTER", x = 0, y = 0 },
		spells = {},
	},
	settings = {},
	settingsTabs = {
		{ id = "bar", label = "Bar", settings = BarSettings },
		{ id = "spells", label = "Spell list", settings = SpellSettings },
	},
}

function def:OnInitialize()
	P = self
	IB.Ensure(self.db)
	if IB.Bar then IB.Bar.Bind(self) end
	if IB.List then IB.List.Bind(self) end
end

function def:OnEnable()
	P = self
	IB.Ensure(self.db)
	if IB.Bar then IB.Bar.Enable(self) end
	if IB.List then IB.List.Bind(self) end
	if IB.Tracker then IB.Tracker.Enable(self) end
	self:RegisterMessage("MLO_WindowShown")
	self:RegisterMessage("MLO_WindowHidden")
	self:RegisterMessage("MLO_WindowPage")
	self:RegisterMessage("MLO_WindowCompact")
end

function def:OnDisable()
	if IB.Bar then IB.Bar.Disable() end
end

function def:OnSettingChanged(key, value)
	if not IB.Bar then return end
	if key == nil or key == "pos" then
		IB.Bar.Apply()
		return
	end
	if key == "lock" then
		if value and IB.Bar.StopHoldTest then
			IB.Bar.StopHoldTest(true)
		elseif value and IB.Bar.CancelTest then
			IB.Bar.CancelTest()
		end
		IB.Bar.Apply()
		return
	end
	IB.Bar.OnConfigChanged()
end

function def:OnProfileChanged()
	P = self
	IB.Ensure(self.db)
	if IB.Bar then
		IB.Bar.Bind(self)
		if self:IsRunning() then
			IB.Bar.Apply()
			IB.Bar.SyncWindow()
		end
	end
	if IB.List then
		IB.List.Bind(self)
		IB.List.Refresh()
	end
end

function def:MLO_WindowShown()
	if IB.Bar then IB.Bar.SyncWindow() end
end

function def:MLO_WindowHidden()
	if IB.Bar then IB.Bar.SyncWindow() end
end

function def:MLO_WindowPage(event, page)
	if IB.Bar then IB.Bar.SyncWindow(page) end
end

function def:MLO_WindowCompact()
	if IB.Bar then IB.Bar.SyncWindow() end
end

if _G.MLO and _G.MLO.RegisterPlugin then
	P = _G.MLO:RegisterPlugin(def) or P
end
