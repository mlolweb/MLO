-- MLO - UI & Talents Swap Actionbars page
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local Store = ns.UITswap
local Bars = ns.UITalentsSwap and ns.UITalentsSwap.Bars
if not Store or not Bars then return end

local UI = {}
ns.UITalentsSwap.UI = UI

local T = ns.Theme
local C = T.colors
local floor, max = math.floor, math.max
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local GameTooltip = _G.GameTooltip
local PlaySound = _G.PlaySound

local ROW_H, MAX_ROWS = 24, 8
local LIST_H = MAX_ROWS * ROW_H + 2
local HOST_H = 520

local P
local root, left, right, list, scrollBar, emptyText
local editor, nameEdit, saveBtn, deleteBtn
local createEdit, createBtn
local statusText, errorText
local macroToggle, macroCheck
local rows = {}
local built = false
local selected
local refreshing = false
local statusMsg, statusErr
local combatLock = false

function UI.HostHeight()
	return HOST_H
end

local function InCombat()
	return InCombatLockdown and InCombatLockdown() and true or false
end

local function SetStatus(msg, isError)
	statusMsg = msg
	statusErr = isError and true or false
	if not statusText then return end
	if not msg or msg == "" then
		statusText:SetText("Click a profile to edit it, or Use to restore it.")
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

local function ShowErrors()
	if not errorText then return end
	local errs = Bars.LastErrors and Bars.LastErrors() or {}
	if #errs == 0 then
		errorText:SetText("")
		errorText:Hide()
		return
	end
	local lines = {}
	local i
	for i = 1, #errs do
		lines[i] = errs[i]
	end
	errorText:SetText(table.concat(lines, "\n"))
	errorText:Show()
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
		if self._disabled then return end
		self:SetBackdropColor(unpack(C.widgetHover))
	end)
	b:SetScript("OnLeave", function(self)
		self:SetBackdropColor(unpack(C.widget))
		HideTip()
	end)
	return b
end

local function SetButtonEnabled(btn, on)
	if not btn then return end
	btn._disabled = not on
	if on then
		btn:Enable()
		btn.text:SetTextColor(unpack(C.text))
	else
		btn:Disable()
		btn.text:SetTextColor(unpack(C.dim))
	end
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
	e:SetMaxLetters(32)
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

local function RefreshMacroToggle()
	if not macroCheck then return end
	if Store.GetRecreateMacros() then
		macroCheck:SetText("x")
		macroCheck:SetTextColor(unpack(C.text))
	else
		macroCheck:SetText("")
	end
end

local function RefreshUseButtons()
	combatLock = InCombat()
	local i
	for i = 1, MAX_ROWS do
		if rows[i] and rows[i].useBtn then
			SetButtonEnabled(rows[i].useBtn, not combatLock)
		end
	end
	if combatLock then
		SetStatus("You cannot restore action bars while you are in combat.", true)
	elseif statusMsg == "You cannot restore action bars while you are in combat." then
		SetStatus(nil, false)
	end
end

local function SelectProfile(name)
	selected = name
	if editor then
		if name then
			editor:Show()
			if nameEdit then nameEdit:SetText(name) end
		else
			editor:Hide()
		end
	end
end

local function AfterChange(keepName)
	if keepName and Store.Get(keepName) then
		SelectProfile(keepName)
	elseif selected and not Store.Get(selected) then
		SelectProfile(nil)
	end
	UI.Refresh()
end

local function DoSaveSelected()
	if not selected or not nameEdit then return end
	local typed, err = Store.ValidateName(nameEdit:GetText())
	if not typed then
		SetStatus(err, true)
		return
	end
	local old = selected
	local active = Store.GetActive()

	local function writeBars(target)
		local ok, saved = Bars.SaveProfile(target)
		if not ok then
			SetStatus(saved, true)
			return
		end
		SetStatus("Saved profile " .. saved .. ".", false)
		ShowErrors()
		AfterChange(saved)
	end

	if typed == old then
		if old == active then
			writeBars(old)
			return
		end
		ns.Confirm("Are you sure you want to overwrite this profile?", function()
			writeBars(old)
		end)
		return
	end

	if Store.Get(typed) then
		ns.Confirm("Are you sure you want to overwrite this profile?", function()
			Store.Delete(typed)
			local ok, renamed = Store.Rename(old, typed)
			if not ok then
				SetStatus(renamed, true)
				return
			end
			writeBars(typed)
		end)
		return
	end

	local ok, renamed = Store.Rename(old, typed)
	if not ok then
		SetStatus(renamed, true)
		return
	end
	writeBars(typed)
end

local function DoDelete()
	if not selected then return end
	local name = selected
	ns.Confirm("Are you sure you want to delete this profile?", function()
		Store.Delete(name)
		SetStatus("Deleted profile " .. name .. ".", false)
		SelectProfile(nil)
		UI.Refresh()
	end)
end

local function DoCreate()
	if not createEdit then return end
	local typed, err = Store.ValidateName(createEdit:GetText())
	if not typed then
		SetStatus(err, true)
		return
	end
	local function writeNew()
		local ok, saved = Bars.SaveProfile(typed)
		if not ok then
			SetStatus(saved, true)
			return
		end
		createEdit:SetText("")
		createEdit:ClearFocus()
		SetStatus("Saved profile " .. saved .. ".", false)
		AfterChange(saved)
	end
	if Store.Get(typed) then
		ns.Confirm("Are you sure you want to overwrite this profile?", writeNew)
		return
	end
	writeNew()
end

local function DoUse(name)
	if InCombat() then
		SetStatus("You cannot restore action bars while you are in combat.", true)
		RefreshUseButtons()
		return
	end
	local ok, result = Bars.RestoreProfile(name)
	if not ok then
		SetStatus(result, true)
		ShowErrors()
		return
	end
	SelectProfile(name)
	if result and result > 0 then
		SetStatus("Restored " .. name .. ", with " .. result .. " slot" .. (result == 1 and "" or "s") .. " that could not be placed.", true)
		if MLO and MLO.Print then
			MLO:Print("Restored profile " .. name .. ", with " .. result .. " failed slot" .. (result == 1 and "" or "s") .. ".")
		end
	else
		SetStatus("Restored profile " .. name .. ".", false)
		if MLO and MLO.Print then
			MLO:Print("Restored profile " .. name .. ".")
		end
	end
	ShowErrors()
	UI.Refresh()
end

local function CreateRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(ROW_H)
	row.bg = T.Tex(row, "BACKGROUND", (index % 2 == 0) and { 1, 1, 1, 0.03 } or { 1, 1, 1, 0 })
	row.bg:SetAllPoints()

	row.useBtn = MakeButton(row, 40, "Use")
	row.useBtn:SetPoint("RIGHT", -4, 0)
	row.useBtn:SetScript("OnClick", function()
		if row.profileName then
			if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
			DoUse(row.profileName)
		end
	end)

	row.hit = CreateFrame("Button", nil, row)
	row.hit:SetPoint("LEFT", 4, 0)
	row.hit:SetPoint("RIGHT", row.useBtn, "LEFT", -4, 0)
	row.hit:SetHeight(ROW_H)
	row.name = T.Text(row.hit, 12, C.text)
	row.name:SetPoint("LEFT", 2, 0)
	row.name:SetPoint("RIGHT", -2, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.hit:SetScript("OnClick", function()
		if not row.profileName then return end
		SelectProfile(row.profileName)
		UI.Refresh()
	end)
	row.hit:SetScript("OnEnter", function(self)
		if row.profileName and T.Tooltip then
			T.Tooltip(self, row.profileName, "Click to edit this profile.")
		end
	end)
	row.hit:SetScript("OnLeave", HideTip)

	row:Hide()
	return row
end

local function SetRow(row, name)
	if not name then
		row.profileName = nil
		row:Hide()
		return
	end
	row.profileName = name
	local active = Store.GetActive()
	local showActive = name == active
	local Talents = ns.UITalentsSwap and ns.UITalentsSwap.Talents
	if showActive and Talents and Talents.SpentPoints and Talents.SpentPoints() == 0 then
		showActive = false
	end
	if name == selected then
		row.bg:SetVertexColor(0.25, 0.62, 1.0, 0.18)
	elseif showActive then
		row.bg:SetVertexColor(0.25, 0.62, 1.0, 0.10)
	else
		row.bg:SetVertexColor(1, 1, 1, 0.03)
	end
	if showActive then
		row.name:SetText(name .. "  |cff3f9effactive|r")
	else
		row.name:SetText(name)
	end
	row.name:SetTextColor(unpack(C.text))
	SetButtonEnabled(row.useBtn, not InCombat())
	row:Show()
end

local function RefreshList()
	if refreshing or not root or not scrollBar then return end
	refreshing = true
	local names = Store.ListNames()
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
	refreshing = false
end

local function Layout(width)
	if not root then return end
	width = tonumber(width) or root:GetWidth() or 540
	if width < 200 then width = 540 end
	local gap = 10
	local half = floor((width - gap) / 2)
	left:SetWidth(half)
	right:SetWidth(half)
	list:SetWidth(max(half - 16, 80))
	if nameEdit then nameEdit:SetWidth(max(half - 8, 80)) end
	if createEdit then createEdit:SetWidth(max(half - 8, 80)) end
	if statusText then statusText:SetWidth(max(width - 4, 80)) end
	if errorText then errorText:SetWidth(max(width - 4, 80)) end
	if macroToggle then macroToggle:SetWidth(max(width - 4, 80)) end
end

local function LayoutBelow()
	if not root or not macroToggle or not statusText or not errorText then return end
	local anchor = left
	if selected and editor and editor:IsShown() then
		anchor = editor
	end
	macroToggle:ClearAllPoints()
	macroToggle:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -10)
	statusText:ClearAllPoints()
	statusText:SetPoint("TOPLEFT", macroToggle, "BOTTOMLEFT", 0, -8)
	errorText:ClearAllPoints()
	errorText:SetPoint("TOPLEFT", statusText, "BOTTOMLEFT", 0, -4)
end

local function Build()
	root = CreateFrame("Frame", nil, UIParent)
	root:Hide()
	root:SetHeight(HOST_H)

	left = CreateFrame("Frame", nil, root)
	left:SetPoint("TOPLEFT", 0, 0)
	left:SetHeight(LIST_H + 22)
	local leftTitle = T.Text(left, 12, C.text)
	leftTitle:SetPoint("TOPLEFT", 0, 0)
	leftTitle:SetText("Saved profiles")

	list = CreateFrame("Frame", nil, left)
	list:SetPoint("TOPLEFT", 0, -20)
	list:SetHeight(LIST_H)
	T.Backdrop(list, C.panel, C.border)

	emptyText = T.Text(list, 12, C.dim)
	emptyText:SetPoint("CENTER", 0, 0)
	emptyText:SetText("No saved profiles.")
	emptyText:Hide()

	local i
	for i = 1, MAX_ROWS do
		local row = CreateRow(list, i)
		row:SetPoint("TOPLEFT", 1, -1 - (i - 1) * ROW_H)
		row:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * ROW_H)
		rows[i] = row
	end

	scrollBar = CreateFrame("Slider", nil, left)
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
	local function wheel(_, delta)
		if ns.Widgets and ns.Widgets.InnerWheel then
			ns.Widgets.InnerWheel(scrollBar, delta, 1)
		else
			local v = (scrollBar:GetValue() or 0) - delta
			local lo, hi = scrollBar:GetMinMaxValues()
			if v < lo then v = lo end
			if v > hi then v = hi end
			scrollBar:SetValue(v)
		end
	end
	scrollBar:EnableMouseWheel(true)
	scrollBar:SetScript("OnMouseWheel", wheel)
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", wheel)

	right = CreateFrame("Frame", nil, root)
	right:SetPoint("TOPRIGHT", 0, 0)
	right:SetHeight(LIST_H + 22)
	local rightTitle = T.Text(right, 12, C.text)
	rightTitle:SetPoint("TOPLEFT", 0, 0)
	rightTitle:SetText("New profile")

	createEdit = MakeEdit(right, 180)
	createEdit:SetPoint("TOPLEFT", 0, -24)
	createEdit:SetScript("OnEnterPressed", function()
		DoCreate()
	end)

	createBtn = MakeButton(right, 64, "Save")
	createBtn:SetPoint("TOPLEFT", createEdit, "BOTTOMLEFT", 0, -8)
	createBtn:SetHeight(22)
	createBtn:SetScript("OnClick", function()
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		DoCreate()
	end)

	editor = CreateFrame("Frame", nil, root)
	editor:SetPoint("TOPLEFT", left, "BOTTOMLEFT", 0, -10)
	editor:SetPoint("TOPRIGHT", left, "BOTTOMRIGHT", 0, -10)
	editor:SetHeight(78)
	editor:Hide()

	nameEdit = MakeEdit(editor, 180)
	nameEdit:SetPoint("TOPLEFT", 0, 0)
	nameEdit:SetScript("OnEnterPressed", function()
		DoSaveSelected()
	end)

	saveBtn = MakeButton(editor, 64, "Save")
	saveBtn:SetPoint("TOPLEFT", nameEdit, "BOTTOMLEFT", 0, -8)
	saveBtn:SetHeight(22)
	saveBtn:SetScript("OnClick", function()
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		DoSaveSelected()
	end)

	deleteBtn = MakeButton(editor, 100, "Delete profile")
	deleteBtn:SetPoint("LEFT", saveBtn, "RIGHT", 6, 0)
	deleteBtn:SetHeight(22)
	deleteBtn:SetScript("OnClick", function()
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		DoDelete()
	end)

	macroToggle = CreateFrame("Button", nil, root)
	macroToggle:SetHeight(22)
	macroToggle:SetPoint("TOPLEFT", left, "BOTTOMLEFT", 0, -10)
	local box = CreateFrame("Frame", nil, macroToggle)
	box:SetWidth(16)
	box:SetHeight(16)
	box:SetPoint("LEFT", 0, 0)
	T.Backdrop(box, C.widget, C.border)
	macroCheck = T.Text(box, 12, C.text)
	macroCheck:SetPoint("CENTER", 0, 0)
	macroCheck:SetJustifyH("CENTER")
	local macroLabel = T.Text(macroToggle, 12, C.text)
	macroLabel:SetPoint("LEFT", box, "RIGHT", 6, 0)
	macroLabel:SetText("Recreate missing macros")
	macroToggle:SetScript("OnClick", function()
		Store.SetRecreateMacros(not Store.GetRecreateMacros())
		RefreshMacroToggle()
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
	end)
	macroToggle:SetScript("OnEnter", function(self)
		if T.Tooltip then
			T.Tooltip(self, "Recreate missing macros", "When restoring a profile, recreate macros that no longer exist. Uses character macro slots first, then global slots.")
		end
	end)
	macroToggle:SetScript("OnLeave", HideTip)

	statusText = T.Text(root, 11, C.dim)
	statusText:SetPoint("TOPLEFT", macroToggle, "BOTTOMLEFT", 0, -8)
	statusText:SetWidth(536)
	statusText:SetJustifyH("LEFT")
	statusText:SetWordWrap(true)
	SetStatus(nil, false)

	errorText = T.Text(root, 11, C.danger)
	errorText:SetPoint("TOPLEFT", statusText, "BOTTOMLEFT", 0, -4)
	errorText:SetWidth(536)
	errorText:SetJustifyH("LEFT")
	errorText:SetWordWrap(true)
	errorText:Hide()

	built = true
end

function UI.Bind(plugin)
	P = plugin
end

function UI.Mount(host)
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
	Store.Ensure()
	if Store.TryImportFromABS then Store.TryImportFromABS() end
	root:SetParent(host)
	root:ClearAllPoints()
	root:SetAllPoints(host)
	root:Show()
	Layout(host:GetWidth())
	UI.Refresh()
end

function UI.Refresh()
	if not root or not root:IsShown() then return end
	RefreshList()
	RefreshMacroToggle()
	RefreshUseButtons()
	if selected and Store.Get(selected) then
		if editor then editor:Show() end
		if nameEdit and not nameEdit.hasFocus then
			nameEdit:SetText(selected)
		end
	elseif editor then
		editor:Hide()
	end
	LayoutBelow()
	ShowErrors()
end

function UI.OnCombatChanged()
	RefreshUseButtons()
end

function UI.Unmount()
	HideTip()
	if not root then return end
	root:Hide()
	root:SetParent(UIParent)
	root:ClearAllPoints()
end
