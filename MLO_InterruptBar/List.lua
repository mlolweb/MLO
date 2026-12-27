-- MLO - Interrupt Bar spell list
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local IB = ns.InterruptBar
if not IB then return end

local T = ns.Theme
local C = T.colors
local floor, max = math.floor, math.max
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local GameTooltip = _G.GameTooltip
local PlaySound = _G.PlaySound

local List = {}
IB.List = List

local P
local root, list, scrollBar, emptyText, statusText
local spellEdit
local rows = {}
local ROW_H, MAX_ROWS = 26, 8
local ICON_SZ = 18
local built = false

local HINT = "Disabled spells stay listed and are not tracked."

local function Db()
	return P and P.db
end

local function SetStatus(msg, isError)
	if not statusText then return end
	if not msg or msg == "" then
		statusText:SetText(HINT)
		statusText:SetTextColor(unpack(C.dim))
		return
	end
	statusText:SetText(msg)
	if isError then
		statusText:SetTextColor(unpack(C.danger))
	else
		statusText:SetTextColor(unpack(C.dim))
	end
end

local function Changed()
	if IB.Bar and P and P.IsRunning and P:IsRunning() then
		IB.Bar.OnConfigChanged()
	end
	List.Refresh()
end

local function ShowSpellTip(owner, spellId)
	if not GameTooltip or not spellId then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:ClearLines()
	GameTooltip:SetHyperlink("spell:" .. tostring(spellId))
	GameTooltip:Show()
end

local function HideTip()
	if GameTooltip then GameTooltip:Hide() end
end

local function MakeButton(parent, width, label)
	local b = CreateFrame("Button", nil, parent)
	b:SetWidth(width)
	b:SetHeight(20)
	T.Backdrop(b, C.widget, C.border)
	b.text = T.Text(b, 11)
	b.text:SetPoint("CENTER", 0, 0)
	b.text:SetJustifyH("CENTER")
	b.text:SetWordWrap(false)
	b.text:SetText(label or "")
	b:SetScript("OnEnter", function(self)
		self:SetBackdropColor(unpack(C.widgetHover))
	end)
	b:SetScript("OnLeave", function(self)
		self:SetBackdropColor(unpack(C.widget))
		HideTip()
	end)
	return b
end

local function MakeEdit(parent, width, numeric)
	local e = CreateFrame("EditBox", nil, parent)
	e:SetAutoFocus(false)
	e:SetWidth(width)
	e:SetHeight(22)
	e:SetFont(T.FONT, 12, "")
	e:SetTextColor(unpack(C.text))
	e:SetJustifyH("LEFT")
	e:SetTextInsets(6, 6, 0, 0)
	if numeric then e:SetNumeric(true) end
	e:SetMaxLetters(numeric and 3 or 48)
	T.Backdrop(e, C.widget, C.border)
	e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	e:SetScript("OnEditFocusGained", function(self)
		self.hasFocus = true
		self:HighlightText()
	end)
	e:SetScript("OnEditFocusLost", function(self)
		self.hasFocus = false
		self:HighlightText(0, 0)
	end)
	e:SetScript("OnEnter", function(self) self:SetBackdropColor(unpack(C.widgetHover)) end)
	e:SetScript("OnLeave", function(self) self:SetBackdropColor(unpack(C.widget)) end)
	return e
end

local function TryAdd()
	local db = Db()
	if not db or not spellEdit then return end
	local raw = spellEdit:GetText()
	local id = IB.Resolve(db, raw)
	local ok, err = IB.Add(db, raw)
	if not ok then
		SetStatus(err, true)
		return
	end
	spellEdit:SetText("")
	spellEdit:ClearFocus()
	SetStatus(nil, false)
	Changed()
	if not id or not scrollBar then return end
	local ordered = IB.Ordered(db)
	local i
	for i = 1, #ordered do
		if ordered[i].id == id then
			local lo, hi = scrollBar:GetMinMaxValues()
			local v = i - 1
			if v < lo then v = lo end
			if v > hi then v = hi end
			scrollBar:SetValue(v)
			return
		end
	end
end

local function CreateRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(ROW_H)
	row.bg = T.Tex(row, "BACKGROUND", (index % 2 == 0) and { 1, 1, 1, 0.03 } or { 1, 1, 1, 0 })
	row.bg:SetAllPoints()

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetWidth(ICON_SZ)
	row.icon:SetHeight(ICON_SZ)
	row.icon:SetPoint("LEFT", 4, 0)
	row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

	row.removeBtn = MakeButton(row, 58, "Remove")
	row.removeBtn:SetPoint("RIGHT", -4, 0)
	row.removeBtn:SetScript("OnClick", function()
		local db = Db()
		if not row.spellId or not db then return end
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		IB.Remove(db, row.spellId)
		SetStatus(nil, false)
		Changed()
	end)

	row.toggleBtn = MakeButton(row, 70, "Disable")
	row.toggleBtn:SetPoint("RIGHT", row.removeBtn, "LEFT", -4, 0)
	row.toggleBtn:SetScript("OnClick", function()
		local db = Db()
		local rec = db and db.spells and db.spells[row.spellId]
		if not rec then return end
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		IB.SetEnabled(db, row.spellId, not rec.enabled)
		SetStatus(nil, false)
		Changed()
	end)

	row.dur = T.Text(row, 12, C.text)
	row.dur:SetWidth(44)
	row.dur:SetJustifyH("RIGHT")
	row.dur:SetWordWrap(false)
	row.dur:SetPoint("RIGHT", row.toggleBtn, "LEFT", -8, 0)

	row.hit = CreateFrame("Button", nil, row)
	row.hit:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.hit:SetPoint("RIGHT", row.dur, "LEFT", -6, 0)
	row.hit:SetHeight(ROW_H)
	row.name = T.Text(row.hit, 12, C.text)
	row.name:SetPoint("LEFT", 0, 0)
	row.name:SetPoint("RIGHT", -2, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.hit:SetScript("OnEnter", function(self)
		ShowSpellTip(self, row.spellId)
	end)
	row.hit:SetScript("OnLeave", HideTip)
	row.iconBtn = CreateFrame("Button", nil, row)
	row.iconBtn:SetWidth(ICON_SZ)
	row.iconBtn:SetHeight(ICON_SZ)
	row.iconBtn:SetPoint("CENTER", row.icon, "CENTER", 0, 0)
	row.iconBtn:SetScript("OnEnter", function(self) ShowSpellTip(self, row.spellId) end)
	row.iconBtn:SetScript("OnLeave", HideTip)

	row:Hide()
	return row
end

local function SetRow(row, data)
	if not data then
		row.spellId = nil
		row:Hide()
		return
	end
	row.spellId = data.id
	row.icon:SetTexture(IB.IconTexture(data.id))
	if row.icon.SetDesaturated then
		row.icon:SetDesaturated(not data.enabled)
	end
	if data.enabled then
		row.icon:SetVertexColor(1, 1, 1, 1)
		row.name:SetTextColor(unpack(C.text))
		row.dur:SetTextColor(unpack(C.text))
		row.toggleBtn.text:SetText("Disable")
	else
		row.icon:SetVertexColor(0.45, 0.45, 0.45, 1)
		row.name:SetTextColor(unpack(C.dim))
		row.dur:SetTextColor(unpack(C.dim))
		row.toggleBtn.text:SetText("Enable")
	end
	row.name:SetText(IB.DisplayName(data.id))
	row.dur:SetText(tostring(data.duration))
	row:Show()
end

local refreshing = false

local function RefreshList()
	if refreshing or not root or not scrollBar then return end
	refreshing = true
	local db = Db()
	local ordered = (db and IB.Ordered(db)) or {}
	local n = #ordered
	if emptyText then
		if n == 0 then emptyText:Show() else emptyText:Hide() end
	end
	local maxOff = n - MAX_ROWS
	if maxOff < 0 then maxOff = 0 end
	scrollBar:SetMinMaxValues(0, maxOff)
	if maxOff > 0 then scrollBar:Show() else scrollBar:Hide() end
	local offset = floor((scrollBar:GetValue() or 0) + 0.5)
	if offset > maxOff then
		offset = maxOff
		scrollBar:SetValue(offset)
	end
	local i
	for i = 1, MAX_ROWS do
		SetRow(rows[i], ordered[offset + i])
	end
	refreshing = false
end

local function Build()
	root = CreateFrame("Frame", nil, UIParent)
	root:Hide()

	spellEdit = MakeEdit(root, 260, false)
	spellEdit:SetPoint("TOPLEFT", 0, 0)
	spellEdit:SetScript("OnEnterPressed", function(self)
		TryAdd()
	end)
	spellEdit:SetScript("OnEnter", function(self)
		self:SetBackdropColor(unpack(C.widgetHover))
		if T.Tooltip then T.Tooltip(self, "Spell", "Enter spell name or ID") end
	end)
	spellEdit:SetScript("OnLeave", function(self)
		self:SetBackdropColor(unpack(C.widget))
		if T.HideTooltip then T.HideTooltip() end
	end)

	local addBtn = MakeButton(root, 64, "Add")
	addBtn:SetPoint("LEFT", spellEdit, "RIGHT", 6, 0)
	addBtn:SetHeight(22)
	addBtn:SetScript("OnClick", function()
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		TryAdd()
	end)
	addBtn:SetScript("OnEnter", function(self)
		self:SetBackdropColor(unpack(C.widgetHover))
		if T.Tooltip then T.Tooltip(self, "Add spell", "Spell name or id. The cooldown comes from the spell list, or from the spell tooltip.") end
	end)

	local restoreBtn = MakeButton(root, 148, "Restore defaults")
	restoreBtn:SetPoint("TOPRIGHT", 0, 0)
	restoreBtn:SetHeight(22)
	restoreBtn:SetScript("OnClick", function()
		local db = Db()
		if not db then return end
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		IB.RestoreDefaults(db)
		SetStatus(nil, false)
		Changed()
	end)
	restoreBtn:SetScript("OnEnter", function(self)
		self:SetBackdropColor(unpack(C.widgetHover))
		if T.Tooltip then
			T.Tooltip(self, "Restore defaults", "Puts back default spells you removed. Custom spells and enable switches stay as they are.")
		end
	end)

	statusText = T.Text(root, 11, C.dim)
	statusText:SetPoint("TOPLEFT", spellEdit, "BOTTOMLEFT", 0, -6)
	statusText:SetWidth(420)
	statusText:SetJustifyH("LEFT")
	statusText:SetWordWrap(true)
	SetStatus(nil, false)

	list = CreateFrame("Frame", nil, root)
	list:SetPoint("TOPLEFT", statusText, "BOTTOMLEFT", 0, -8)
	list:SetWidth(400)
	list:SetHeight(MAX_ROWS * ROW_H + 2)
	T.Backdrop(list, C.panel, C.border)

	emptyText = T.Text(list, 12, C.dim)
	emptyText:SetPoint("CENTER", 0, 0)
	emptyText:SetText("No spells in the list.")
	emptyText:Hide()

	local i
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
	if T.OnAccent then
		T.OnAccent(scrollBar, function(_, r, g, b) thumb:SetVertexColor(r, g, b, 0.85) end)
	end
	scrollBar:SetMinMaxValues(0, 0)
	scrollBar:SetValue(0)
	scrollBar:SetValueStep(1)
	scrollBar:SetScript("OnValueChanged", function()
		if not refreshing then RefreshList() end
	end)
	scrollBar:EnableMouseWheel(true)
	scrollBar:SetScript("OnMouseWheel", function(_, delta)
		if ns.Widgets and ns.Widgets.InnerWheel then
			ns.Widgets.InnerWheel(scrollBar, delta, 1)
		else
			local v = (scrollBar:GetValue() or 0) - delta
			local lo, hi = scrollBar:GetMinMaxValues()
			if v < lo then v = lo end
			if v > hi then v = hi end
			scrollBar:SetValue(v)
		end
	end)
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta)
		if ns.Widgets and ns.Widgets.InnerWheel then
			ns.Widgets.InnerWheel(scrollBar, delta, 1)
		else
			local v = (scrollBar:GetValue() or 0) - delta
			local lo, hi = scrollBar:GetMinMaxValues()
			if v < lo then v = lo end
			if v > hi then v = hi end
			scrollBar:SetValue(v)
		end
	end)
	built = true
end

function List.Bind(plugin)
	P = plugin
end

function List.Mount(host)
	if not host then return end
	if not built then
		local ok, err = pcall(Build)
		if not ok then
			root = nil
			built = false
			if ns.Util and ns.Util.ErrorHandler then ns.Util.ErrorHandler(err) end
			return
		end
	end
	local width = host:GetWidth() or 420
	if width < 80 then width = 420 end
	statusText:SetWidth(max(width - 8, 80))
	if list then list:SetWidth(max(width - 16, 80)) end
	root:SetParent(host)
	root:ClearAllPoints()
	root:SetAllPoints(host)
	root:Show()
	List.Refresh()
end

function List.Refresh()
	if root and root:IsShown() then RefreshList() end
end

function List.Unmount()
	HideTip()
	if not root then return end
	root:Hide()
	root:SetParent(UIParent)
	root:ClearAllPoints()
end
