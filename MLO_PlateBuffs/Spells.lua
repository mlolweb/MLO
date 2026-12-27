-- MLO PlateBuffs specific spell list
-- Created by Sorcher @ Icecrown
local ADDON, core = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns or not core then return end

local PB = ns.PlateBuffs or {}
ns.PlateBuffs = PB
PB.core = core

local T = ns.Theme
local C = T.colors
local floor, max = math.floor, math.max
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local GameTooltip = _G.GameTooltip
local PlaySound = _G.PlaySound

local Spells = {}
PB.Spells = Spells

local root, list, scrollBar, emptyText, statusText, detail
local spellEdit, scaleEdit
local selected
local rows = {}
local ROW_H, MAX_ROWS = 26, 8
local ICON_SZ = 18
local built = false
local refreshing = false

local HINT = "The number is the icon size multiplier. Disabled spells stay listed and are not shown."

local SHOW_LABEL = {
	[1] = "Always",
	[2] = "Mine only",
	[3] = "Never",
	[4] = "Only Friend",
	[5] = "Only Enemy",
}

local function Profile()
	return core:Profile()
end

local function Listed()
	local p = Profile()
	local out = {}
	if not p or type(p.spellOpts) ~= "table" then return out end
	core:RestoreDisabledDefaults()
	core:PruneInvalidSpells()
	for name in pairs(p.spellOpts) do
		out[#out + 1] = name
	end
	table.sort(out)
	return out
end

local function SpellIcon(name, data)
	local spellID = data and data.spellID
	if type(spellID) == "number" then
		local icon = select(3, GetSpellInfo(spellID))
		if icon then return icon end
	end
	if name then
		local icon = select(3, GetSpellInfo(name))
		if icon then return icon end
	end
	return "Interface\\Icons\\Inv_misc_questionmark"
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

local function ShowSpellTip(owner, spellID)
	if not GameTooltip or type(spellID) ~= "number" then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:ClearLines()
	GameTooltip:SetHyperlink("spell:" .. tostring(spellID))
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

local function MakeEdit(parent, width)
	local e = CreateFrame("EditBox", nil, parent)
	e:SetAutoFocus(false)
	e:SetWidth(width)
	e:SetHeight(22)
	e:SetFont(T.FONT, 12, "")
	e:SetTextColor(unpack(C.text))
	e:SetJustifyH("LEFT")
	e:SetTextInsets(6, 6, 0, 0)
	e:SetMaxLetters(48)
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

local function ResolveInput(text)
	text = ns.Util.Trim(text or "")
	if text == "" then return nil, nil, "Enter a spell name or spell ID." end
	local spellName, spellID = core:LookupSpell(text)
	if spellName then return spellName, spellID end
	if tonumber(text) then
		return nil, nil, "No spell with that ID."
	end
	return nil, nil, "No spell with that name."
end

local function PlatesChanged()
	if not core.running then return end
	if core.RefreshAuraDisplay then
		core:RefreshAuraDisplay()
	else
		core:ResetAllPlateIcons()
		core:ShowAllKnownSpells()
	end
end

local function RefreshDetail()
	if not detail then return end
	local p = Profile()
	local data = selected and p and p.spellOpts and p.spellOpts[selected]
	if not data then
		detail:Hide()
		return
	end
	detail:Show()
	detail.icon:SetTexture(SpellIcon(selected, data))
	local enabled = core:IsSpellEnabled(selected)
	if enabled then
		detail.icon:SetVertexColor(1, 1, 1, 1)
		detail.title:SetTextColor(unpack(C.text))
	else
		detail.icon:SetVertexColor(0.45, 0.45, 0.45, 1)
		detail.title:SetTextColor(unpack(C.dim))
	end
	if detail.icon.SetDesaturated then detail.icon:SetDesaturated(not enabled) end
	detail.title:SetText(selected)
	detail.showBtn.text:SetText(SHOW_LABEL[data.show or 1] or "Always")
	scaleEdit:SetText(tostring(data.increase or (p and p.increase) or 1))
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

	row.toggleBtn = MakeButton(row, 70, "Disable")
	row.toggleBtn:SetPoint("RIGHT", -4, 0)
	row.toggleBtn:SetScript("OnClick", function()
		if not row.spellName then return end
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		core:SetSpellEnabled(row.spellName, not core:IsSpellEnabled(row.spellName))
		SetStatus(nil, false)
		Spells.Refresh()
		PlatesChanged()
	end)

	row.scale = T.Text(row, 12, C.text)
	row.scale:SetWidth(36)
	row.scale:SetJustifyH("RIGHT")
	row.scale:SetWordWrap(false)
	row.scale:SetPoint("RIGHT", row.toggleBtn, "LEFT", -8, 0)

	row.hit = CreateFrame("Button", nil, row)
	row.hit:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.hit:SetPoint("RIGHT", row.scale, "LEFT", -6, 0)
	row.hit:SetHeight(ROW_H)
	row.name = T.Text(row.hit, 12, C.text)
	row.name:SetPoint("LEFT", 0, 0)
	row.name:SetPoint("RIGHT", -2, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.hit:SetScript("OnClick", function()
		if not row.spellName then return end
		selected = row.spellName
		Spells.Refresh()
	end)
	row.hit:SetScript("OnEnter", function(self)
		local data = row.spellName and Profile() and Profile().spellOpts and Profile().spellOpts[row.spellName]
		ShowSpellTip(self, data and data.spellID)
	end)
	row.hit:SetScript("OnLeave", HideTip)

	row.iconBtn = CreateFrame("Button", nil, row)
	row.iconBtn:SetWidth(ICON_SZ)
	row.iconBtn:SetHeight(ICON_SZ)
	row.iconBtn:SetPoint("CENTER", row.icon, "CENTER", 0, 0)
	row.iconBtn:SetScript("OnClick", function()
		if not row.spellName then return end
		selected = row.spellName
		Spells.Refresh()
	end)
	row.iconBtn:SetScript("OnEnter", function(self)
		local data = row.spellName and Profile() and Profile().spellOpts and Profile().spellOpts[row.spellName]
		ShowSpellTip(self, data and data.spellID)
	end)
	row.iconBtn:SetScript("OnLeave", HideTip)

	row:Hide()
	return row
end

local function SetRow(row, name)
	if not name then
		row.spellName = nil
		row:Hide()
		return
	end
	local p = Profile()
	local data = p and p.spellOpts and p.spellOpts[name]
	local enabled = core:IsSpellEnabled(name)
	local scale = data and (data.increase or (p and p.increase) or 1) or 1
	row.spellName = name
	row.icon:SetTexture(SpellIcon(name, data))
	if row.icon.SetDesaturated then row.icon:SetDesaturated(not enabled) end
	if enabled then
		row.icon:SetVertexColor(1, 1, 1, 1)
		row.name:SetTextColor(unpack(C.text))
		row.scale:SetTextColor(unpack(C.text))
		row.toggleBtn.text:SetText("Disable")
	else
		row.icon:SetVertexColor(0.45, 0.45, 0.45, 1)
		row.name:SetTextColor(unpack(C.dim))
		row.scale:SetTextColor(unpack(C.dim))
		row.toggleBtn.text:SetText("Enable")
	end
	if selected == name then
		row.bg:SetVertexColor(1, 1, 1, 0.08)
	else
		row.bg:SetVertexColor(1, 1, 1, (row.bg._alt and 0.03) or 0)
	end
	row.name:SetText(name)
	row.scale:SetText(tostring(scale))
	row:Show()
end

local function RefreshList()
	if refreshing or not root or not scrollBar then return end
	refreshing = true
	local names = Listed()
	local n = #names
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
		SetRow(rows[i], names[offset + i])
	end
	if selected and not (Profile() and Profile().spellOpts and Profile().spellOpts[selected]) then
		selected = nil
	end
	RefreshDetail()
	refreshing = false
end

local function TryAdd()
	local spellName, spellID, err = ResolveInput(spellEdit:GetText())
	if not spellName then
		SetStatus(err or "Enter a spell name or spell ID.", true)
		return
	end
	if not core:AddNewSpell(spellName, spellID) then
		SetStatus("No spell with that name or ID.", true)
		return
	end
	selected = spellName
	spellEdit:SetText("")
	spellEdit:ClearFocus()
	SetStatus(nil, false)
	Spells.Refresh()
	if core.running then
		if core.RefreshAuraDisplay then core:RefreshAuraDisplay() else core:UpdateAllPlates() end
	end
	if not scrollBar then return end
	local names = Listed()
	local i
	for i = 1, #names do
		if names[i] == spellName then
			local lo, hi = scrollBar:GetMinMaxValues()
			local v = i - 1
			if v < lo then v = lo end
			if v > hi then v = hi end
			scrollBar:SetValue(v)
			return
		end
	end
end

local function Build()
	root = CreateFrame("Frame", nil, UIParent)
	root:Hide()

	spellEdit = MakeEdit(root, 260)
	spellEdit:SetPoint("TOPLEFT", 0, 0)
	spellEdit:SetScript("OnEnterPressed", function()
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
		if T.Tooltip then T.Tooltip(self, "Add spell", "Spell name or ID. Adding a disabled spell turns it back on.") end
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
		row.bg._alt = (i % 2 == 0)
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

	detail = CreateFrame("Frame", nil, root)
	detail:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -8)
	detail:SetPoint("RIGHT", root, "RIGHT", -16, 0)
	detail:SetHeight(28)
	detail:Hide()

	detail.icon = detail:CreateTexture(nil, "ARTWORK")
	detail.icon:SetWidth(22)
	detail.icon:SetHeight(22)
	detail.icon:SetPoint("LEFT", 0, 0)
	detail.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

	detail.title = T.Text(detail, 12)
	detail.title:SetPoint("LEFT", detail.icon, "RIGHT", 6, 0)
	detail.title:SetWordWrap(false)

	detail.showBtn = MakeButton(detail, 100, "Always")
	detail.showBtn:SetPoint("LEFT", detail.title, "RIGHT", 8, 0)
	detail.showBtn:SetScript("OnClick", function()
		local p = Profile()
		local data = selected and p and p.spellOpts[selected]
		if not data then return end
		local show = (data.show or 1) + 1
		if show > 5 then show = 1 end
		data.show = show
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		Spells.Refresh()
		PlatesChanged()
	end)
	detail.showBtn:SetScript("OnEnter", function(self)
		self:SetBackdropColor(unpack(C.widgetHover))
		if T.Tooltip then T.Tooltip(self, "Show", "Always, Mine only, Never, Only Friend, or Only Enemy.") end
	end)

	detail.sizeLabel = T.Text(detail, 11, C.dim)
	detail.sizeLabel:SetPoint("LEFT", detail.showBtn, "RIGHT", 10, 0)
	detail.sizeLabel:SetText("Size")

	scaleEdit = MakeEdit(detail, 48)
	scaleEdit:SetPoint("LEFT", detail.sizeLabel, "RIGHT", 6, 0)
	scaleEdit:SetMaxLetters(4)
	local function ApplyScale(self)
		local p = Profile()
		local data = selected and p and p.spellOpts[selected]
		local n = tonumber(self:GetText())
		if data and n then
			if n < 1 then n = 1 elseif n > 3 then n = 3 end
			data.increase = n
			if core.running then
				core:ResetDurationSizes()
				core:ResetStackSizes()
				core:ResetIconSizes()
			end
		end
		self:ClearFocus()
		Spells.Refresh()
	end
	scaleEdit:SetScript("OnEnterPressed", ApplyScale)
	scaleEdit:SetScript("OnEditFocusLost", ApplyScale)
	scaleEdit:SetScript("OnEnter", function(self)
		self:SetBackdropColor(unpack(C.widgetHover))
		if T.Tooltip then T.Tooltip(self, "Icon size", "Multiplier for this spell's icon. 1.2 means 1.2 times the normal icon size.") end
	end)

	built = true
end

function Spells.Mount(host)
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
	Spells.Refresh()
end

function Spells.Refresh()
	if root and root:IsShown() then RefreshList() end
end

function Spells.Unmount()
	HideTip()
	selected = nil
	if not root then return end
	root:Hide()
	root:SetParent(UIParent)
	root:ClearAllPoints()
end

function Spells.IsOpen()
	return root and root:IsShown() and true or false
end

function core:SpellsChanged()
	if Spells.Refresh then Spells.Refresh() end
end
