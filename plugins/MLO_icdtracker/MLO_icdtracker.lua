-- MLO - ICD Tracker plugin (register + settings)
-- Created by Sorcher @ Icecrown
--
-- Gear/bar overlays via LibInternalCooldowns; floating icons via aura + item DB
-- (TrinketCDs-style). Settings live under MLO AceDB profiles only.
local ADDON, ns = ...
local ICD = ns.ICDTracker or {}
ns.ICDTracker = ICD

local type, tonumber, tostring, ipairs, pairs, select = type, tonumber, tostring, ipairs, pairs, select
local strfind, strlower, strformat = string.find, string.lower, string.format

local P

local function Icons()
	return P and P.db and P.db.icons
end

local function Slot(id)
	local d = Icons()
	return d and d.slots and d.slots[id]
end

local function LayoutSlot()
	local d = Icons()
	return (d and d.layoutSlot) or 13
end

local function IconGet(key)
	return function()
		local d = Icons()
		return d and d[key]
	end
end

local function IconSet(key)
	return function(_, v)
		local d = Icons()
		if d then d[key] = v end
		if ICD.Icons then ICD.Icons.EnsureEnabled() end
	end
end

local function GlowGet(key)
	return function()
		local d = Icons()
		return d and d.glow and d.glow[key]
	end
end

local function GlowSet(key)
	return function(_, v)
		local d = Icons()
		if d and d.glow then d.glow[key] = v end
		if ICD.Icons then ICD.Icons.ApplySettings() end
	end
end

local function SlotGet(key)
	return function()
		local s = Slot(LayoutSlot())
		return s and s[key]
	end
end

local function SlotSet(key)
	return function(_, v)
		local s = Slot(LayoutSlot())
		if s then s[key] = v end
		if ICD.Icons then ICD.Icons.ApplySettings() end
	end
end

local function SlotShowGet(slotID)
	return function()
		local s = Slot(slotID)
		return s and s.show
	end
end

local function SlotShowSet(slotID)
	return function(_, v)
		local s = Slot(slotID)
		if s then s.show = v end
		if ICD.Icons then ICD.Icons.ApplySettings() end
	end
end

local function SlotGlowGet(slotID)
	return function()
		local s = Slot(slotID)
		return s and s.glow
	end
end

local function SlotGlowSet(slotID)
	return function(_, v)
		local s = Slot(slotID)
		if s then s.glow = v end
		if ICD.Icons then ICD.Icons.ApplySettings() end
	end
end

local SLOT_LABELS = {
	[13] = "Trinket 1", [14] = "Trinket 2", [11] = "Ring", [15] = "Cloak",
	[16] = "Main-hand Enchant", [17] = "Off-hand Enchant",
	[10] = "Hands", [8] = "Boots", [6] = "Belt",
}

local function LayoutSlotValues()
	local t = {}
	for _, id in ipairs(ICD.SORTED_SLOTS or {}) do
		t[id] = SLOT_LABELS[id] or tostring(id)
	end
	return t
end

local function FontValues()
	local t = { [ICD.DEFAULT_FONT] = "Emblem (bundled)", ["Fonts\\FRIZQT__.TTF"] = "Friz Quadrata" }
	local lsm = _G.LibStub and _G.LibStub("LibSharedMedia-3.0", true)
	if lsm and lsm.HashTable then
		local fonts = lsm:HashTable("font")
		if type(fonts) == "table" then
			for name, path in pairs(fonts) do
				t[path] = name
			end
		end
	end
	return t
end

local defaults = {
	gear = false, bars = false, macros = false, alpha = 0.8,
	sets = false, enchants = true, text = false, hideReal = true,
	icons = ICD.BuildIconDefaults and ICD.BuildIconDefaults() or {},
}

local def = {
	id = "icdtracker",
	name = "ICD Tracker",
	version = "0.2.0",
	category = "Combat",
	desc = "Internal cooldowns on gear and action bars, plus floating trinket and enchant icons with proc duration, glow and layout.",
	icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
	defaultEnabled = false,
	defaults = defaults,
	settings = {}, -- filled from active settingsTabs tab by hub
	settingsTabs = {
		{
			id = "main",
			label = "#",
			settings = {
				{ type = "header", label = "Where to show" },
				{ type = "toggle", key = "gear", label = "Gear slots", desc = "Show the swipe on the Character frame gear slots." },
				{ type = "toggle", key = "bars", label = "Action bars", desc = "Show the swipe on action buttons holding an equipped proc item." },
				{ type = "toggle", key = "macros", label = "Trinket macros", desc = "Also show it on macros that /use 13, /use 14 or the item by name.",
					disabled = function(p) return not (p and p.db and p.db.bars) end },
				{ type = "header", label = "Look" },
				{ type = "range", key = "alpha", label = "Swipe opacity", min = 0.2, max = 1, step = 0.05 },
				{ type = "toggle", key = "text", label = "Countdown text", desc = "Show remaining seconds. Off leaves text to OmniCC if you use it." },
				{ type = "header", label = "Sources" },
				{ type = "toggle", key = "enchants", label = "Enchants and meta gems", desc = "Lightweave, Darkglow, Swordguard, Black Magic and meta gem procs." },
				{ type = "toggle", key = "sets", label = "Set bonuses", desc = "Tier set procs (shown on every equipped set piece)." },
				{ type = "toggle", key = "hideReal", label = "Real cooldown wins", desc = "Hide the ICD while the item's own use cooldown is running." },
				{ type = "execute", key = "test", label = "Test swipe", desc = "Shows a 10 second fake ICD on your equipped trinkets.",
					func = function() if ICD.Overlay then ICD.Overlay.TestSwipe() end end },
			},
		},
		{
			id = "icons",
			label = "Icons",
			settings = {
				{ type = "execute", label = "Toggle drag mode", desc = "Collapses to the title bar and unlocks icons for dragging.",
					hidden = function()
						local d = Icons()
						return not (d and d.enabled)
					end,
					func = function() if ICD.Controls then ICD.Controls.ToggleDrag() end end },
				{ type = "toggle", get = IconGet("enabled"), set = IconSet("enabled"), label = "Show movable icons",
					desc = "Show movable icons for equipped trinkets and tracked enchants." },
				{ type = "toggle", get = IconGet("combatOnly"), set = IconSet("combatOnly"), label = "Combat only",
					desc = "Hide movable icons while out of combat." },
				{ type = "toggle", get = IconGet("hideReady"), set = IconSet("hideReady"), label = "Hide when ready",
					desc = "Hide an icon while it has no active cooldown or proc swipe." },
				{ type = "toggle", get = IconGet("useOnClick"), set = IconSet("useOnClick"), label = "Use on click",
					desc = "Click a usable trinket icon to use it.", requiresReload = true },
				{ type = "toggle", get = IconGet("showDecimals"), set = IconSet("showDecimals"), label = "Decimal cooldown text",
					desc = "Built-in cooldown text shows tenths of a second (ignored if OmniCC is loaded)." },
				{ type = "toggle", get = IconGet("stacksBottom"), set = IconSet("stacksBottom"), label = "Stacks at bottom",
					desc = "Place stack count at the bottom of the icon." },
				{ type = "toggle", get = IconGet("force30"), set = IconSet("force30"), label = "Force 30s on equip swap",
					desc = "When swapping a proc item, start at most a 30 second ICD." },
				{ type = "toggle", get = IconGet("showProcIcon"), set = IconSet("showProcIcon"), label = "Show proc icon",
					desc = "While a proc buff is active, show the spell icon instead of the item icon." },
				{ type = "header", label = "Slots" },
				{ type = "toggle", width = "half", get = SlotShowGet(13), set = SlotShowSet(13), label = "Trinket 1" },
				{ type = "toggle", width = "half", get = SlotShowGet(14), set = SlotShowSet(14), label = "Trinket 2" },
				{ type = "toggle", width = "half", get = SlotShowGet(11), set = SlotShowSet(11), label = "Ring" },
				{ type = "toggle", width = "half", get = SlotShowGet(15), set = SlotShowSet(15), label = "Cloak" },
				{ type = "toggle", width = "half", get = SlotShowGet(16), set = SlotShowSet(16), label = "Main-hand Enchant" },
				{ type = "toggle", width = "half", get = SlotShowGet(17), set = SlotShowSet(17), label = "Off-hand Enchant" },
				{ type = "toggle", width = "half", get = SlotShowGet(10), set = SlotShowSet(10), label = "Hands" },
				{ type = "toggle", width = "half", get = SlotShowGet(8), set = SlotShowSet(8), label = "Boots" },
				{ type = "toggle", width = "half", get = SlotShowGet(6), set = SlotShowSet(6), label = "Belt" },
				{ type = "header", label = "Chicken swap" },
				{ type = "input", label = "Chicken item", desc = "Item link or id for Ctrl+Right-click swap (default Gnomish Battle Chicken).",
					get = function()
						local id = Icons() and Icons().chickenId
						if not id then return "" end
						local link = select(2, _G.GetItemInfo(id))
						return link or tostring(id)
					end,
					set = function(_, v)
						if ICD.Controls and ICD.Controls.SetChickenFromLink then
							if not ICD.Controls.SetChickenFromLink(v) and P then
								P:Print("Chicken item must be a trinket (link or id).")
							end
						end
					end },
				{ type = "description", label = "Ctrl+Left: re-equip to force CD. Shift+Left: swap trinket slots. Alt+Left: same-name ilvl swap. Ctrl+Right: chicken." },
			},
		},
		{
			id = "layout",
			label = "Layout",
			settings = {
				{ type = "execute", label = "Toggle drag mode", desc = "Collapses to the title bar and unlocks icons for dragging.",
					func = function() if ICD.Controls then ICD.Controls.ToggleDrag() end end },
				{ type = "description", label = "Click the header button (or /mlo icdtracker lock) when done. Blocked in combat." },
				{ type = "select", label = "Edit slot", values = LayoutSlotValues,
					get = function() return LayoutSlot() end,
					set = function(_, v)
						local d = Icons()
						if d then d.layoutSlot = tonumber(v) or v end
						if ns.Renderer then ns.Renderer.Rerender() end
					end },
				{ type = "range", label = "Size", min = 16, max = 80, step = 1, get = SlotGet("size"), set = SlotSet("size") },
				{ type = "range", label = "Position X", min = -800, max = 800, step = 1, get = SlotGet("x"), set = SlotSet("x") },
				{ type = "range", label = "Position Y", min = -600, max = 600, step = 1, get = SlotGet("y"), set = SlotSet("y") },
				{ type = "range", label = "Zoom %", min = 0, max = 40, step = 1, get = SlotGet("zoom"), set = SlotSet("zoom") },
				{ type = "range", label = "Border margin", min = 0, max = 20, step = 1, get = SlotGet("border"), set = SlotSet("border") },
				{ type = "range", label = "Edge size", min = 1, max = 24, step = 1, get = SlotGet("edge"), set = SlotSet("edge") },
				{ type = "toggle", label = "Show item level", get = SlotGet("showIlvl"), set = SlotSet("showIlvl") },
				{ type = "range", label = "CD text size %", min = 10, max = 100, step = 1, get = SlotGet("cdSize"), set = SlotSet("cdSize") },
				{ type = "range", label = "Stacks size %", min = 10, max = 100, step = 1, get = SlotGet("stacksSize"), set = SlotSet("stacksSize") },
				{ type = "range", label = "Ilvl size %", min = 10, max = 100, step = 1, get = SlotGet("ilvlSize"), set = SlotSet("ilvlSize") },
			},
		},
		{
			id = "glow",
			label = "Glow",
			settings = {
				{ type = "toggle", get = GlowGet("enabled"), set = GlowSet("enabled"), label = "Proc glow",
					desc = "Glow around the icon while a proc buff is active." },
				{ type = "select", label = "Glow style",
					values = { [1] = "Action Button", [2] = "Pixel", [3] = "Proc Glow" },
					get = GlowGet("style"), set = GlowSet("style") },
				{ type = "header", label = "Per icon" },
				{ type = "toggle", width = "half", get = SlotGlowGet(13), set = SlotGlowSet(13), label = "Trinket 1" },
				{ type = "toggle", width = "half", get = SlotGlowGet(14), set = SlotGlowSet(14), label = "Trinket 2" },
				{ type = "toggle", width = "half", get = SlotGlowGet(11), set = SlotGlowSet(11), label = "Ring" },
				{ type = "toggle", width = "half", get = SlotGlowGet(15), set = SlotGlowSet(15), label = "Cloak" },
				{ type = "toggle", width = "half", get = SlotGlowGet(16), set = SlotGlowSet(16), label = "Main-hand Enchant" },
				{ type = "toggle", width = "half", get = SlotGlowGet(17), set = SlotGlowSet(17), label = "Off-hand Enchant" },
				{ type = "toggle", width = "half", get = SlotGlowGet(10), set = SlotGlowSet(10), label = "Hands" },
				{ type = "toggle", width = "half", get = SlotGlowGet(8), set = SlotGlowSet(8), label = "Boots" },
				{ type = "toggle", width = "half", get = SlotGlowGet(6), set = SlotGlowSet(6), label = "Belt" },
			},
		},
		{
			id = "fonts",
			label = "Fonts",
			settings = {
				{ type = "select", label = "Font", values = FontValues,
					get = IconGet("fontFile"),
					set = function(_, v)
						local d = Icons()
						if d then d.fontFile = v end
						if ICD.Icons then ICD.Icons.ApplySettings() end
					end },
				{ type = "description", label = function()
					local d = Icons()
					local path = d and d.fontFile or ICD.DEFAULT_FONT
					return "Preview: |cffddddddThe quick brown fox 0123456789|r\n" .. tostring(path)
				end },
			},
		},
	},
}

local function EnsureSlotDefaults(db)
	if not db or type(db.icons) ~= "table" then return end
	local slots = db.icons.slots
	if type(slots) ~= "table" then
		db.icons.slots = {}
		slots = db.icons.slots
	end
	local defs = ICD.SlotDefaults
	if not defs then return end
	for _, id in ipairs(ICD.SORTED_SLOTS or {}) do
		if type(slots[id]) ~= "table" and defs[id] then
			local copy = {}
			for k, v in pairs(defs[id]) do copy[k] = v end
			slots[id] = copy
		end
	end
end

function def:OnInitialize()
	P = self
	ICD.plugin = self
	EnsureSlotDefaults(self.db)
	if ICD.Overlay then ICD.Overlay.Bind(self) end
end

function def:OnEnable()
	P = self
	ICD.plugin = self
	if ICD.Overlay then ICD.Overlay.OnEnable(self) end
	if ICD.Icons then ICD.Icons.OnEnable(self) end
end

function def:OnDisable()
	if ICD.Controls and ICD.Controls.OnDisable then ICD.Controls.OnDisable() end
	if ICD.Icons then ICD.Icons.OnDisable() end
	if ICD.Overlay then ICD.Overlay.OnDisable(self) end
end

function def:OnSettingChanged(key)
	if ICD.Overlay then ICD.Overlay.ApplySettings() end
	if key == nil or key == "icons" or type(key) ~= "string" then
		if ICD.Icons then ICD.Icons.EnsureEnabled() end
	end
end

function def:OnProfileChanged()
	EnsureSlotDefaults(self.db)
	if ICD.Overlay then ICD.Overlay.ApplySettings() end
	if ICD.Icons then ICD.Icons.EnsureEnabled() end
end

function def:slash(msg)
	msg = strlower(msg or "")
	if strfind(msg, "^%s*test") then
		if ICD.Overlay then ICD.Overlay.TestSwipe() end
	elseif strfind(msg, "^%s*drag") or strfind(msg, "^%s*lock") or strfind(msg, "^%s*unlock") or strfind(msg, "^%s*move") then
		if ICD.Controls then ICD.Controls.ToggleDrag() end
	elseif strfind(msg, "^%s*$") then
		if _G.MLO and _G.MLO.OpenPlugin then _G.MLO:OpenPlugin(self.id) end
	else
		local buttons, active, listening = 0, 0, false
		if ICD.Overlay and ICD.Overlay.GetStatus then
			buttons, active, listening = ICD.Overlay.GetStatus()
		end
		local icons = ICD.Icons and ICD.Icons.GetFrameCount and ICD.Icons.GetFrameCount() or 0
		self:Print(strformat("buttons tracked: %d, active ICDs: %d, icons: %d, listening: %s. Commands: test, status, drag",
			buttons, active, icons, tostring(listening)))
	end
end

if _G.MLO and _G.MLO.RegisterPlugin then
	P = _G.MLO:RegisterPlugin(def) or P
	ICD.plugin = P
end
