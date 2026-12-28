-- MLO - Cooldowns plugin (register + settings)
-- Created by Sorcher @ Icecrown
--
-- Gear internal-cooldown swipes via LibInternalCooldowns; floating icons via aura + item DB.
-- Cooldown numbers on bars, gear, icons, and auras come from CooldownText.
-- Settings live under MLO AceDB profiles only.
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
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

---------------------------------------------------------------------------
-- Trinket bag table + per-item overrides (inlined: separate Trinkets.lua
-- failed FrameXML load on this client).
---------------------------------------------------------------------------
do
	local Trinkets = ICD.Trinkets or {}
	ICD.Trinkets = Trinkets
	local T, W = ns.Theme, ns.Widgets
	local C = T.colors
	local _G = _G
	local sort = table.sort
	local floor, max = math.floor, math.max
	local GetItemInfo = _G.GetItemInfo
	local GetInventoryItemID = _G.GetInventoryItemID
	local GetInventoryItemLink = _G.GetInventoryItemLink
	local GetContainerNumSlots = _G.GetContainerNumSlots
	local GetContainerItemLink = _G.GetContainerItemLink
	local GetContainerItemID = _G.GetContainerItemID
	local CreateFrame = _G.CreateFrame
	local UIParent = _G.UIParent
	local PlaySound = _G.PlaySound
	local GameTooltip = _G.GameTooltip
	local ITEM_QUALITY_COLORS = _G.ITEM_QUALITY_COLORS
	local NUM_BAG_SLOTS = _G.NUM_BAG_SLOTS or 4

	local ROW_H, ICON_SZ, MAX_ROWS = 28, 20, 9
	local RIGHT_PAD, PROC_BTN_W, GLOW_GAP, SWITCH_W = 6, 92, 16, 30
	local scanCache, rows, watcher = {}, {}, nil
	local root, list, scrollBar, emptyText, colItem, colGlow, colProc

	local function Wipe(t)
		for k in pairs(t) do t[k] = nil end
	end

	local function ItemIDFromLink(link)
		if type(link) ~= "string" then return nil end
		return tonumber(link:match("item:(%d+)"))
	end

	local function ContainerItemID(bag, slot)
		if GetContainerItemID then
			local id = GetContainerItemID(bag, slot)
			if id then return id end
		end
		return ItemIDFromLink(GetContainerItemLink(bag, slot))
	end

	local function EquippedItemID(slot)
		if GetInventoryItemID then
			local id = GetInventoryItemID("player", slot)
			if id then return id end
		end
		return ItemIDFromLink(GetInventoryItemLink and GetInventoryItemLink("player", slot))
	end

	local function IconsDb()
		return P and P.db and P.db.icons
	end

	local function EnsureOv(itemID)
		local d = IconsDb()
		if not d then return nil end
		if type(d.trinketOverrides) ~= "table" then d.trinketOverrides = {} end
		if type(d.trinketOverrides[itemID]) ~= "table" then d.trinketOverrides[itemID] = {} end
		return d.trinketOverrides[itemID]
	end

	function ICD.TrinketWantSpellIcon(itemID)
		local d = IconsDb()
		if not d then return false end
		local ov = d.trinketOverrides and d.trinketOverrides[itemID]
		if ov and ov.procIcon == "spell" then return true end
		if ov and ov.procIcon == "item" then return false end
		-- Default for all trinkets: item icon (Icons > Show proc icon is for other slots).
		return false
	end

	function ICD.TrinketGlowOverride(itemID)
		local d = IconsDb()
		if not d or not itemID then return nil end
		local ov = d.trinketOverrides and d.trinketOverrides[itemID]
		if ov and ov.glow ~= nil then return ov.glow and true or false end
		return nil
	end

	local function NotifyIcons()
		if ICD.Icons and ICD.Icons.ApplySettings then ICD.Icons.ApplySettings() end
	end

	local function GlowChecked(itemID)
		local ov = ICD.TrinketGlowOverride(itemID)
		if ov ~= nil then return ov end
		local d = IconsDb()
		return d and d.glow and d.glow.enabled and true or false
	end

	local function ProcMode(itemID)
		return ICD.TrinketWantSpellIcon(itemID) and "spell" or "item"
	end

	local function IsTrinketItem(itemID)
		if not itemID then return false end
		if select(9, GetItemInfo(itemID)) == "INVTYPE_TRINKET" then return true end
		local db = ICD.Data
		if db then
			if db.TRINKET_PROC_ID and db.TRINKET_PROC_ID[itemID] then return true end
			if db.TRINKET_PROC_MULTIBUFF and db.TRINKET_PROC_MULTIBUFF[itemID] then return true end
			if db.TRINKET_PROC_CD and db.TRINKET_PROC_CD[itemID] then return true end
		end
		return false
	end

	local function AddTrinket(seen, itemID, force)
		if not itemID or seen[itemID] then return end
		if not force and not IsTrinketItem(itemID) then return end
		seen[itemID] = true
		local name, link, quality, _, _, _, _, _, _, texture = GetItemInfo(itemID)
		scanCache[#scanCache + 1] = {
			itemID = itemID,
			name = name or ("Item " .. tostring(itemID)),
			link = link,
			quality = quality or 1,
			texture = texture or "Interface\\Icons\\INV_Misc_QuestionMark",
		}
	end

	function Trinkets.ScanInventory()
		Wipe(scanCache)
		local seen = {}
		AddTrinket(seen, EquippedItemID(13), true)
		AddTrinket(seen, EquippedItemID(14), true)
		for bag = 0, NUM_BAG_SLOTS do
			local n = GetContainerNumSlots(bag) or 0
			for slot = 1, n do
				AddTrinket(seen, ContainerItemID(bag, slot), false)
			end
		end
		sort(scanCache, function(a, b)
			if a.name == b.name then return a.itemID < b.itemID end
			return a.name < b.name
		end)
		return scanCache
	end

	local function QualityColor(q)
		local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
		if c then return c.r, c.g, c.b end
		return 1, 1, 1
	end

	local function ShowItemTip(owner, itemID, link)
		if not GameTooltip or not itemID then return end
		GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
		GameTooltip:ClearLines()
		if link then
			GameTooltip:SetHyperlink(link)
		else
			GameTooltip:SetHyperlink("item:" .. tostring(itemID))
		end
		GameTooltip:Show()
	end

	local function MakeProcButton(parent)
		local b = CreateFrame("Button", nil, parent)
		b:SetWidth(PROC_BTN_W)
		b:SetHeight(20)
		T.Backdrop(b, C.widget, C.border)
		b.text = T.Text(b, 10)
		b.text:SetPoint("CENTER", 0, 0)
		b.text:SetText("show: item")
		b:SetScript("OnEnter", function(self)
			self:SetBackdropColor(unpack(C.widgetHover))
			T.OnAccent(self, function(s, r, g, bb) s:SetBackdropBorderColor(r, g, bb, 1) end)
			T.Tooltip(self, "Proc icon", "Show item or spell icon while this trinket's proc is active.")
		end)
		b:SetScript("OnLeave", function(self)
			self:SetBackdropColor(unpack(C.widget))
			T.OnAccent(self, function(s) s:SetBackdropBorderColor(unpack(C.border)) end)
			T.HideTooltip()
		end)
		b:SetScript("OnClick", function(self)
			if not self.itemID then return end
			PlaySound("igMainMenuOptionCheckBoxOn")
			local ov = EnsureOv(self.itemID)
			if not ov then return end
			local nextMode = (ProcMode(self.itemID) == "spell") and "item" or "spell"
			ov.procIcon = nextMode
			self.text:SetText("show: " .. nextMode)
			NotifyIcons()
		end)
		return b
	end

	local function CreateRow(parent, index)
		local row = CreateFrame("Frame", nil, parent)
		row:SetHeight(ROW_H)

		row.bg = T.Tex(row, "BACKGROUND", (index % 2 == 0) and { 1, 1, 1, 0.03 } or { 1, 1, 1, 0 })
		row.bg:SetAllPoints()

		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetWidth(ICON_SZ)
		row.icon:SetHeight(ICON_SZ)
		row.icon:SetPoint("LEFT", 6, 0)
		row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

		row.hit = CreateFrame("Button", nil, row)
		row.hit:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
		row.hit:SetPoint("RIGHT", row, "RIGHT", -(RIGHT_PAD + PROC_BTN_W + GLOW_GAP + SWITCH_W + 8), 0)
		row.hit:SetHeight(ROW_H)
		row.hit:RegisterForClicks("AnyUp")
		row.name = T.Text(row.hit, 11, C.text)
		row.name:SetPoint("LEFT", 0, 0)
		row.name:SetPoint("RIGHT", 0, 0)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.hit:SetScript("OnEnter", function(self)
			ShowItemTip(self, row.itemID, row.link)
		end)
		row.hit:SetScript("OnLeave", function()
			if GameTooltip then GameTooltip:Hide() end
		end)

		row.procBtn = MakeProcButton(row)
		row.procBtn:SetPoint("RIGHT", -RIGHT_PAD, 0)

		row.glowSwitch = W.CreateSwitch(row)
		row.glowSwitch:SetPoint("RIGHT", row, "RIGHT", -(RIGHT_PAD + PROC_BTN_W + GLOW_GAP), 0)
		row.glowSwitch.onToggle = function(_, v)
			if not row.itemID then return end
			local ov = EnsureOv(row.itemID)
			if ov then ov.glow = v and true or false; NotifyIcons() end
		end

		row:Hide()
		return row
	end

	local function SetRow(row, data)
		if not data then
			row:Hide()
			row.itemID, row.link = nil, nil
			return
		end
		row.itemID = data.itemID
		row.link = data.link
		row.icon:SetTexture(data.texture)
		row.name:SetText(data.name)
		row.name:SetTextColor(QualityColor(data.quality))
		row.glowSwitch:SetChecked(GlowChecked(data.itemID))
		row.procBtn.itemID = data.itemID
		row.procBtn.text:SetText("show: " .. ProcMode(data.itemID))
		row:Show()
	end

	local function RefreshList()
		if not root or not scrollBar then return end
		local ok, err = pcall(Trinkets.ScanInventory)
		if not ok then
			if ns.Util and ns.Util.ErrorHandler then ns.Util.ErrorHandler(err) end
			Wipe(scanCache)
		end
		local n = #scanCache
		if emptyText then
			if n == 0 then emptyText:Show() else emptyText:Hide() end
		end
		local maxOff = max(0, n - MAX_ROWS)
		scrollBar:SetMinMaxValues(0, maxOff)
		if maxOff > 0 then
			scrollBar:Show()
		else
			scrollBar:SetValue(0)
			scrollBar:Hide()
		end
		local offset = floor(scrollBar:GetValue() + 0.5)
		if offset > maxOff then
			offset = maxOff
			scrollBar:SetValue(offset)
		end
		for i = 1, MAX_ROWS do
			SetRow(rows[i], scanCache[offset + i])
		end
	end

	local function Build()
		root = CreateFrame("Frame", nil, UIParent)
		root:Hide()
		root:SetWidth(480)
		root:SetHeight(320)

		local hint = T.Text(root, 11, C.dim)
		hint:SetPoint("TOPLEFT", 0, 0)
		hint:SetWidth(460)
		hint:SetJustifyH("LEFT")
		hint:SetWordWrap(true)
		hint:SetText("Trinkets in bags and equipped. Per-item controls override Icons / Glow defaults.")

		local header = CreateFrame("Frame", nil, root)
		header:SetPoint("TOPLEFT", 0, -22)
		header:SetPoint("TOPRIGHT", -16, -22)
		header:SetHeight(18)
		T.Backdrop(header, C.header, C.border)

		colItem = T.Text(header, 10, C.dim)
		colItem:SetPoint("LEFT", 32, 0)
		colItem:SetText("Item")
		-- Center headers over the switch / button columns.
		colProc = T.Text(header, 10, C.dim)
		colProc:SetPoint("CENTER", header, "RIGHT", -(RIGHT_PAD + PROC_BTN_W / 2), 0)
		colProc:SetText("Proc icon")
		colGlow = T.Text(header, 10, C.dim)
		colGlow:SetPoint("CENTER", header, "RIGHT", -(RIGHT_PAD + PROC_BTN_W + GLOW_GAP + SWITCH_W / 2), 0)
		colGlow:SetText("Proc glow")

		list = CreateFrame("Frame", nil, root)
		list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
		list:SetPoint("BOTTOMRIGHT", -16, 0)
		T.Backdrop(list, C.panel, C.border)

		emptyText = T.Text(list, 12, C.dim)
		emptyText:SetPoint("CENTER", 0, 0)
		emptyText:SetText("No trinkets found in bags or equipped.")
		emptyText:Hide()

		Wipe(rows)
		for i = 1, MAX_ROWS do
			local row = CreateRow(list, i)
			row:SetPoint("TOPLEFT", 1, -1 - (i - 1) * ROW_H)
			row:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * ROW_H)
			rows[i] = row
		end

		scrollBar = CreateFrame("Slider", nil, root)
		scrollBar:SetOrientation("VERTICAL")
		scrollBar:SetWidth(12)
		scrollBar:SetPoint("TOPLEFT", list, "TOPRIGHT", 2, 0)
		scrollBar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 2, 0)
		T.Backdrop(scrollBar, C.widget, C.border)
		local thumb = scrollBar:CreateTexture(nil, "OVERLAY")
		thumb:SetTexture(T.WHITE)
		thumb:SetWidth(10)
		thumb:SetHeight(24)
		thumb:SetVertexColor(0.5, 0.5, 0.55, 1)
		scrollBar:SetThumbTexture(thumb)
		T.OnAccent(scrollBar, function(_, r, g, b) thumb:SetVertexColor(r, g, b, 0.85) end)
		scrollBar:SetMinMaxValues(0, 0)
		scrollBar:SetValue(0)
		scrollBar:SetValueStep(1)
		scrollBar:SetScript("OnValueChanged", function() RefreshList() end)
		scrollBar:EnableMouseWheel(true)
		scrollBar:SetScript("OnMouseWheel", function(_, delta)
			if ns.Widgets and ns.Widgets.InnerWheel then
				ns.Widgets.InnerWheel(scrollBar, delta, 1)
			else
				local lo, hi = scrollBar:GetMinMaxValues()
				local v = scrollBar:GetValue() - delta
				if v < lo then v = lo elseif v > hi then v = hi end
				scrollBar:SetValue(v)
			end
		end)

		list:EnableMouseWheel(true)
		list:SetScript("OnMouseWheel", function(_, delta)
			if ns.Widgets and ns.Widgets.InnerWheel then
				ns.Widgets.InnerWheel(scrollBar, delta, 1)
			else
				local lo, hi = scrollBar:GetMinMaxValues()
				local v = scrollBar:GetValue() - delta
				if v < lo then v = lo elseif v > hi then v = hi end
				scrollBar:SetValue(v)
			end
		end)
	end

	function Trinkets.Mount(host)
		if not host then return end
		if not root then
			local ok, err = pcall(Build)
			if not ok then
				root = nil
				Wipe(rows)
				list, scrollBar, emptyText = nil, nil, nil
				if ns.Util and ns.Util.ErrorHandler then ns.Util.ErrorHandler(err) end
				return
			end
		end
		root:SetParent(host)
		root:ClearAllPoints()
		root:SetAllPoints(host)
		root:Show()
		RefreshList()
	end

	function Trinkets.Refresh()
		if root and root:IsShown() then RefreshList() end
	end

	function Trinkets.Unmount()
		if not root then return end
		root:Hide()
		root:SetParent(UIParent)
		root:ClearAllPoints()
	end

	function Trinkets.EnsureWatcher()
		if watcher then return end
		watcher = CreateFrame("Frame")
		watcher:Hide()
		watcher:RegisterEvent("BAG_UPDATE")
		watcher:RegisterEvent("UNIT_INVENTORY_CHANGED")
		watcher:SetScript("OnEvent", function(_, event, unit)
			if event == "UNIT_INVENTORY_CHANGED" and unit ~= "player" then return end
			local R = ns.Renderer
			if not R or not R.Current then return end
			local cur = R.Current()
			if not cur or cur.id ~= "icdtracker" then return end
			local tab = R.GetActiveTabId and R.GetActiveTabId(cur)
			if tab ~= "trinkets" and tab ~= "internal/trinkets" then return end
			Trinkets.Refresh()
		end)
	end
end

local function TextDb()
	return P and P.db and P.db.cooldownText
end

local function ClampMmss(v)
	v = tonumber(v) or 0
	if v < 0 then return 0 end
	if v > 10 then return 10 end
	return v
end

local function TextGet(key)
	return function()
		local d = TextDb()
		local v
		if d and d[key] ~= nil then
			v = d[key]
		else
			local defs = ICD.CooldownText and ICD.CooldownText.Defaults and ICD.CooldownText.Defaults()
			v = defs and defs[key]
		end
		if key == "mmSSDuration" then return ClampMmss(v) end
		return v
	end
end

local function TextSet(key)
	return function(_, v)
		local d = TextDb()
		if key == "mmSSDuration" then v = ClampMmss(v) end
		if d then d[key] = v end
		if ICD.CooldownText then ICD.CooldownText.ApplySettings() end
	end
end

local function StyleGet(period, key)
	return function()
		local d = TextDb()
		local s = d and d.styles and d.styles[period]
		return s and s[key]
	end
end

local function StyleSet(period, key)
	return function(_, v)
		local d = TextDb()
		if not d then return end
		if type(d.styles) ~= "table" then d.styles = {} end
		if type(d.styles[period]) ~= "table" then d.styles[period] = {} end
		d.styles[period][key] = v
		if ICD.CooldownText then ICD.CooldownText.ApplySettings() end
	end
end

local function StyleColorGet(period)
	return function()
		local d = TextDb()
		local s = d and d.styles and d.styles[period]
		if not s then return { r = 1, g = 1, b = 1, a = 1 } end
		return { r = s.r or 1, g = s.g or 1, b = s.b or 1, a = s.a or 1 }
	end
end

local function StyleColorSet(period)
	return function(_, v)
		local d = TextDb()
		if not d or type(v) ~= "table" then return end
		if type(d.styles) ~= "table" then d.styles = {} end
		if type(d.styles[period]) ~= "table" then d.styles[period] = {} end
		local s = d.styles[period]
		s.r = v.r or v[1] or 1
		s.g = v.g or v[2] or 1
		s.b = v.b or v[3] or 1
		s.a = v.a or v[4] or 1
		if ICD.CooldownText then ICD.CooldownText.ApplySettings() end
	end
end

local defaults = {
	gear = true, sets = false, enchants = true, hideReal = true,
	cooldownsRev = 0,
	icons = ICD.BuildIconDefaults and ICD.BuildIconDefaults() or {},
	cooldownText = ICD.CooldownText and ICD.CooldownText.Defaults and ICD.CooldownText.Defaults() or {},
}

local def = {
	id = "icdtracker",
	name = "Cooldowns",
	version = MLO.FeatureVersions and MLO.FeatureVersions.icdtracker or "",
	category = "Combat",
	desc = "Show internal cooldowns on gear and floating slot icons, and cooldown text on action bars, gear, and buffs.",
	icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
	defaultEnabled = false,
	defaults = defaults,
	settings = {}, -- filled from active settingsTabs tab by hub
	settingsTabs = {
		{
			id = "internal",
			label = "Internal cds",
			desc = "Show icons of gear slots like trinkets, cloak, gloves, ring or boots enchants; anywhere on the screen with cooldown timers, glow on proc and be aware of invisible internal cooldowns.",
			tabs = {
		{
			id = "main",
			label = "#",
			settings = {
				{ type = "execute", label = "Toggle drag mode", desc = "Unlock the icons so you can drag them. The window collapses while you move them.",
					hidden = function()
						local d = Icons()
						return not (d and d.enabled)
					end,
					func = function() if ICD.Controls then ICD.Controls.ToggleDrag() end end },
				{ type = "toggle", get = IconGet("enabled"), set = IconSet("enabled"), label = "Show movable icons",
					desc = "Show separate icons for equipped trinkets and tracked enchants." },
				{ type = "toggle", get = IconGet("combatOnly"), set = IconSet("combatOnly"), label = "Combat only",
					desc = "Hide the movable icons while you are out of combat." },
				{ type = "toggle", get = IconGet("hideReady"), set = IconSet("hideReady"), label = "Hide when ready",
					desc = "Hide an icon when it has no cooldown or active proc." },
				{ type = "toggle", get = IconGet("useOnClick"), set = IconSet("useOnClick"), label = "Use on click",
					desc = "Click a usable trinket icon to use that trinket.", requiresReload = true },
				{ type = "toggle", get = IconGet("stacksBottom"), set = IconSet("stacksBottom"), label = "Stacks at bottom",
					desc = "Show stack count at the bottom of the icon." },
				{ type = "toggle", get = IconGet("force30"), set = IconSet("force30"), label = "Force 30s on equip swap",
					desc = "When you swap a proc item, start at most a 30-second internal cooldown." },
				{ type = "toggle", get = IconGet("showProcIcon"), set = IconSet("showProcIcon"), label = "Show proc icon",
					desc = "While a proc buff is up on non-trinket slots, show the spell icon. Trinkets stay on the item icon unless you change them on the Trinkets tab." },
				{ type = "execute", label = "Test swipe", desc = "Show a 10-second fake internal cooldown on your equipped trinkets.",
					func = function() if ICD.Overlay then ICD.Overlay.TestSwipe() end end },
			},
		},
		{
			id = "icons",
			label = "Icons",
			settings = {
				{ type = "execute", label = "Toggle drag mode", desc = "Unlock the icons so you can drag them. The window collapses while you move them.",
					hidden = function()
						local d = Icons()
						return not (d and d.enabled)
					end,
					func = function() if ICD.Controls then ICD.Controls.ToggleDrag() end end },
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
				{ type = "input", label = "Chicken item", desc = "Trinket used for Ctrl+Right-click swap. Paste an item link or id (default: Gnomish Battle Chicken).",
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
				{ type = "description", label = "Icon clicks: Ctrl+Left forces a cooldown. Shift+Left swaps trinket slots. Alt+Left swaps same-name item levels. Ctrl+Right equips the chicken." },
			},
		},
		{
			id = "layout",
			label = "Layout",
			settings = {
				{ type = "execute", label = "Toggle drag mode", desc = "Unlock the icons so you can drag them. Not available in combat.",
					func = function() if ICD.Controls then ICD.Controls.ToggleDrag() end end },
				{ type = "description", label = "When you are done moving icons, lock them again from the header button or with /mlo icdtracker lock." },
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
				{ type = "range", label = "Stacks size %", min = 10, max = 100, step = 1, get = SlotGet("stacksSize"), set = SlotSet("stacksSize") },
				{ type = "range", label = "Ilvl size %", min = 10, max = 100, step = 1, get = SlotGet("ilvlSize"), set = SlotSet("ilvlSize") },
			},
		},
		{
			id = "glow",
			label = "Glow",
			settings = {
				{ type = "toggle", get = GlowGet("enabled"), set = GlowSet("enabled"), label = "Proc glow",
					desc = "Draw a glow around the icon while its proc buff is active." },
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
				{ type = "description", label = "This font is used for stack counts and item level. Cooldown numbers use Actionbars, Style." },
				{ type = "select", label = "Font", values = FontValues,
					get = IconGet("fontFile"),
					set = function(_, v)
						local d = Icons()
						if d then d.fontFile = v end
						if ICD.Icons then ICD.Icons.ApplySettings() end
					end },
				{ type = "description", label = "The quick brown fox 0123456789",
					fontSize = 16,
					fontFile = function()
						local d = Icons()
						return d and d.fontFile or ICD.DEFAULT_FONT
					end },
				{ type = "description", fontSize = "small", label = function()
					local d = Icons()
					return tostring(d and d.fontFile or ICD.DEFAULT_FONT)
				end },
			},
		},
		{
			id = "trinkets",
			label = "Trinkets",
			settings = {
				{
					type = "custom",
					height = 320,
					setup = function(host)
						if ICD.Trinkets then ICD.Trinkets.Mount(host) end
					end,
					refresh = function()
						if ICD.Trinkets then ICD.Trinkets.Refresh() end
					end,
					teardown = function()
						if ICD.Trinkets then ICD.Trinkets.Unmount() end
					end,
				},
			},
		},
			},
		},
		{
			id = "actionbars",
			label = "Actionbars",
			desc = "Show cooldown text on action bars, gear slots, and buff and debuff icons.",
			tabs = {
				{
					id = "main",
					label = "#",
					settings = {
						{ type = "toggle", get = TextGet("enabled"), set = TextSet("enabled"), label = "Show the duration countdowns",
							desc = "Show remaining time on action bars, gear slots, and floating icons." },
						{ type = "toggle", get = TextGet("scaleText"), set = TextSet("scaleText"), label = "Scale text to fit inside frames",
							desc = "Shrink or grow the number with the size of the button." },
						{ type = "range", get = TextGet("minDuration"), set = TextSet("minDuration"), label = "Minimum cooldown duration to display text",
							min = 0, max = 30, step = 0.5,
							desc = "Cooldowns shorter than this do not show a number. Default 3 seconds hides the global cooldown." },
						{ type = "range", get = TextGet("mmSSDuration"), set = TextSet("mmSSDuration"), label = "MM:SS from",
							min = 0, max = 10, step = 0.1,
							desc = "Show one decimal when the remaining time is below this many seconds. 0 keeps whole seconds." },
						{ type = "range", get = TextGet("minFontSize"), set = TextSet("minFontSize"), label = "Minimum font size for showing countdown numbers",
							min = 2, max = 64, step = 1,
							desc = "Hide the number when the scaled text would be smaller than this." },
					},
				},
				{
					id = "style",
					label = "Style",
					settings = {
						{ type = "select", label = "Font", values = FontValues,
							get = TextGet("fontFace"), set = TextSet("fontFace") },
						{ type = "range", get = TextGet("fontSize"), set = TextSet("fontSize"), label = "Base size",
							min = 2, max = 48, step = 1 },
						{ type = "select", get = TextGet("fontOutline"), set = TextSet("fontOutline"), label = "Outline",
							values = { NONE = "None", OUTLINE = "Thin", THICKOUTLINE = "Thick" } },
						{ type = "select", get = TextGet("effect"), set = TextSet("effect"), label = "Finish effect",
							values = { none = "None", pulse = "Pulse" },
							desc = "Flash the icon when a long cooldown finishes." },
						{ type = "range", get = TextGet("minEffectDuration"), set = TextSet("minEffectDuration"), label = "Minimum duration for finish effect",
							min = 0, max = 60, step = 1,
							desc = "Only play the finish effect for cooldowns at least this long." },
						{ type = "header", label = "Soon" },
						{ type = "color", width = "half", label = "Soon colour", get = StyleColorGet("soon"), set = StyleColorSet("soon") },
						{ type = "range", width = "half", label = "Soon scale", min = 0.5, max = 2, step = 0.05,
							get = StyleGet("soon", "scale"), set = StyleSet("soon", "scale") },
						{ type = "header", label = "Seconds" },
						{ type = "color", width = "half", label = "Seconds colour", get = StyleColorGet("seconds"), set = StyleColorSet("seconds") },
						{ type = "range", width = "half", label = "Seconds scale", min = 0.5, max = 2, step = 0.05,
							get = StyleGet("seconds", "scale"), set = StyleSet("seconds", "scale") },
						{ type = "header", label = "Minutes" },
						{ type = "color", width = "half", label = "Minutes colour", get = StyleColorGet("minutes"), set = StyleColorSet("minutes") },
						{ type = "range", width = "half", label = "Minutes scale", min = 0.5, max = 2, step = 0.05,
							get = StyleGet("minutes", "scale"), set = StyleSet("minutes", "scale") },
						{ type = "header", label = "Hours" },
						{ type = "color", width = "half", label = "Hours colour", get = StyleColorGet("hours"), set = StyleColorSet("hours") },
						{ type = "range", width = "half", label = "Hours scale", min = 0.5, max = 2, step = 0.05,
							get = StyleGet("hours", "scale"), set = StyleSet("hours", "scale") },
					},
				},
				{
					id = "auras",
					label = "Buffs & Debuffs",
					settings = {
						{ type = "description", label = "Show or hide the remaining time drawn on aura icons." },
						{ type = "header", label = "Player", align = "left", leftPad = 6 },
						{ type = "toggle", width = "half", get = TextGet("playerBuffs"), set = TextSet("playerBuffs"), label = "Player buffs" },
						{ type = "toggle", width = "half", get = TextGet("playerDebuffs"), set = TextSet("playerDebuffs"), label = "Player debuffs" },
						{ type = "header", label = "Target", align = "left", leftPad = 6 },
						{ type = "toggle", width = "half", get = TextGet("targetBuffs"), set = TextSet("targetBuffs"), label = "Target buffs" },
						{ type = "toggle", width = "half", get = TextGet("targetDebuffs"), set = TextSet("targetDebuffs"), label = "Target debuffs" },
						{ type = "header", label = "Focus", align = "left", leftPad = 6 },
						{ type = "toggle", width = "half", get = TextGet("focusBuffs"), set = TextSet("focusBuffs"), label = "Focus buffs" },
						{ type = "toggle", width = "half", get = TextGet("focusDebuffs"), set = TextSet("focusDebuffs"), label = "Focus debuffs" },
						{ type = "header", label = "Blacklist: dont show cooldown numbers on listed spells" },
						{ type = "description", label = "Matching buffs and debuffs stay on the unit frame, without a cooldown number." },
						{
							type = "custom",
							height = 268,
							setup = function(host)
								if ICD.AuraHide then ICD.AuraHide.Mount(host) end
							end,
							refresh = function()
								if ICD.AuraHide then ICD.AuraHide.Refresh() end
							end,
							teardown = function()
								if ICD.AuraHide then ICD.AuraHide.Unmount() end
							end,
						},
					},
				},
			},
		},
	},
}

local function CopyMissing(dst, src)
	if type(dst) ~= "table" or type(src) ~= "table" then return end
	for k, v in pairs(src) do
		if dst[k] == nil then
			if type(v) == "table" then
				local copy = {}
				CopyMissing(copy, v)
				dst[k] = copy
			else
				dst[k] = v
			end
		elseif type(v) == "table" and type(dst[k]) == "table" then
			CopyMissing(dst[k], v)
		end
	end
end

local function SlotFullyOffScreen(cfg)
	local x, y = tonumber(cfg.x), tonumber(cfg.y)
	if not x or not y then return true end
	local size = tonumber(cfg.size) or 30
	local sw = (_G.UIParent and _G.UIParent.GetWidth and _G.UIParent:GetWidth()) or 0
	local sh = (_G.UIParent and _G.UIParent.GetHeight and _G.UIParent:GetHeight()) or 0
	if sw < 1 or sh < 1 then return false end
	local halfW, halfH = sw / 2, sh / 2
	local left = halfW + x - size / 2
	local right = halfW + x + size / 2
	local bottom = halfH + y - size / 2
	local top = halfH + y + size / 2
	return right < 0 or left > sw or top < 0 or bottom > sh
end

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
		local defSlot = defs[id]
		if defSlot then
			if type(slots[id]) ~= "table" then
				local copy = {}
				for k, v in pairs(defSlot) do copy[k] = v end
				slots[id] = copy
			else
				CopyMissing(slots[id], defSlot)
				if SlotFullyOffScreen(slots[id]) then
					slots[id].x = defSlot.x
					slots[id].y = defSlot.y
				end
			end
		end
	end
	if type(db.icons.trinketOverrides) ~= "table" then
		db.icons.trinketOverrides = {}
	end
end

local function EnsureCooldownDefaults(db)
	if not db then return end
	local defs = ICD.CooldownText and ICD.CooldownText.Defaults and ICD.CooldownText.Defaults() or defaults.cooldownText
	if type(db.cooldownText) ~= "table" then
		local copy = {}
		CopyMissing(copy, defs)
		db.cooldownText = copy
	else
		CopyMissing(db.cooldownText, defs)
	end
end

-- AceDB keeps a saved false even after the Lua default changes to true.
local function MigrateDb(db)
	if type(db) ~= "table" then return end
	if db.cooldownsRev ~= 1 then
		db.gear = true
		db.bars = nil
		db.macros = nil
		db.text = nil
		db.alpha = nil
		db.cooldownsRev = 1
	end
	EnsureSlotDefaults(db)
	EnsureCooldownDefaults(db)
	if db.cooldownsRev ~= 2 then
		local ct = db.cooldownText
		if type(ct) == "table" then
			if ct.playerBuffs == true then ct.playerBuffs = false end
			if ct.playerDebuffs == true then ct.playerDebuffs = false end
			if ct.targetBuffs == true then ct.targetBuffs = false end
			if ct.targetDebuffs == true then ct.targetDebuffs = false end
			if ct.focusBuffs == true then ct.focusBuffs = false end
			if ct.focusDebuffs == true then ct.focusDebuffs = false end
			if ct.fontSize == 18 then ct.fontSize = 15 end
			if ct.minFontSize == 9 then ct.minFontSize = 10 end
			ct.tenthsDuration = nil
		end
		db.cooldownsRev = 2
	end
end

function def:OnInitialize()
	P = self
	ICD.plugin = self
	MigrateDb(self.db)
	if ICD.Overlay then ICD.Overlay.Bind(self) end
end

function def:OnEnable()
	P = self
	ICD.plugin = self
	MigrateDb(self.db)
	if ICD.CooldownText then ICD.CooldownText.OnEnable(self) end
	if ICD.Overlay then ICD.Overlay.OnEnable(self) end
	if ICD.Icons then ICD.Icons.OnEnable(self) end
	if ICD.Trinkets and ICD.Trinkets.EnsureWatcher then ICD.Trinkets.EnsureWatcher() end
end

function def:OnDisable()
	if ICD.Controls and ICD.Controls.OnDisable then ICD.Controls.OnDisable() end
	if ICD.Icons then ICD.Icons.OnDisable() end
	if ICD.Overlay then ICD.Overlay.OnDisable(self) end
	if ICD.CooldownText then ICD.CooldownText.OnDisable() end
end

function def:OnSettingChanged(key)
	if ICD.Overlay then ICD.Overlay.ApplySettings() end
	if ICD.CooldownText then ICD.CooldownText.ApplySettings() end
	if key == nil or key == "icons" or type(key) ~= "string" then
		if ICD.Icons then ICD.Icons.EnsureEnabled() end
	end
end

function def:OnProfileChanged()
	MigrateDb(self.db)
	if ICD.Overlay then ICD.Overlay.ApplySettings() end
	if ICD.CooldownText then ICD.CooldownText.ApplySettings() end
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
		local active, listening = 0, false
		if ICD.Overlay and ICD.Overlay.GetStatus then
			active, listening = ICD.Overlay.GetStatus()
		end
		local icons = ICD.Icons and ICD.Icons.GetFrameCount and ICD.Icons.GetFrameCount() or 0
		self:Print(strformat("active ICDs: %d, icons: %d, listening: %s. Commands: test, status, drag",
			active, icons, tostring(listening)))
	end
end

if _G.MLO and _G.MLO.RegisterPlugin then
	P = _G.MLO:RegisterPlugin(def) or P
	ICD.plugin = P
end
