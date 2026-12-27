-- MLO - Faster Key Press in-page key editor
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local FKP = ns.FasterKeyPress or {}
ns.FasterKeyPress = FKP
local T, U, W = ns.Theme, ns.Util, ns.Widgets
local C = T.colors

local root
local helpRoot
local rows = {}
local scrollBar
local list
local controls
local plugin

local ROW_H = 24
local EDITOR_H = 280 - ROW_H * 3
local CONTROLS_W = 136
local LIST_GAP = 12
local LIST_PAD = 6
local CHIP_H = 18
local CHIP_PAD_X = 5
local NUM_ROWS = math.max(1, math.floor((EDITOR_H - LIST_PAD * 2) / ROW_H))
local MAX_CHIPS = 4
local HELP_WHITE = { 1, 1, 1, 1 }
local HELP_FONT = 13
local LISTEN_GREEN = { 0.35, 0.9, 0.45, 1 }
local ACCENT_DARK = 0.28

-- Listen state: nil | "add" | "remove"
local listenMode
local pendingBinding
local allModsOn = true

local addBtn, remBtn, listenBox, previewBox, previewText, doneBtn, allModsSwitch, clearAll, resetDef

local function MakeActionButton(parent, label, width, height, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetWidth(width)
	b:SetHeight(height)
	T.Backdrop(b, C.widget, C.border)
	b.text = T.Text(b, 11)
	b.text:SetPoint("CENTER", 0, 0)
	b.text:SetText(label)
	b:SetScript("OnEnter", function(self)
		if self.disabled then return end
		self:SetBackdropColor(unpack(C.widgetHover))
		T.OnAccent(self, function(s, r, g, bb) s:SetBackdropBorderColor(r, g, bb, 1) end)
	end)
	b:SetScript("OnLeave", function(self)
		self:SetBackdropColor(unpack(C.widget))
		T.OnAccent(self, function(s) s:SetBackdropBorderColor(unpack(C.border)) end)
	end)
	b:SetScript("OnClick", function(self)
		if self.disabled then return end
		PlaySound("igMainMenuOptionCheckBoxOn")
		onClick()
	end)
	return b
end

-- Done: accent fill when enabled, darkened accent when disabled.
local function MakeDoneButton(parent, width, height, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetWidth(width)
	b:SetHeight(height)
	T.Backdrop(b, C.widget, C.border)
	b.text = T.Text(b, 11)
	b.text:SetPoint("CENTER", 0, 0)
	b.text:SetText("Done")
	b.disabled = true
	function b:ApplyAccent(r, g, bb)
		if self.disabled then
			self:SetBackdropColor(r * ACCENT_DARK, g * ACCENT_DARK, bb * ACCENT_DARK, 1)
			self.text:SetTextColor(unpack(C.dim))
		else
			self:SetBackdropColor(r, g, bb, 1)
			self.text:SetTextColor(1, 1, 1, 1)
		end
		self:SetBackdropBorderColor(0, 0, 0, 1)
	end
	function b:SetDisabled(on)
		self.disabled = on and true or false
		local a = T.accent
		self:ApplyAccent(a[1], a[2], a[3])
	end
	T.OnAccent(b, function(self, r, g, bb) self:ApplyAccent(r, g, bb) end)
	b:SetScript("OnEnter", function(self)
		if self.disabled then return end
		local a = T.accent
		self:SetBackdropColor(math.min(a[1] + 0.08, 1), math.min(a[2] + 0.08, 1), math.min(a[3] + 0.08, 1), 1)
	end)
	b:SetScript("OnLeave", function(self)
		local a = T.accent
		self:ApplyAccent(a[1], a[2], a[3])
	end)
	b:SetScript("OnClick", function(self)
		if self.disabled then return end
		PlaySound("igMainMenuOptionCheckBoxOn")
		onClick()
	end)
	b:SetDisabled(true)
	return b
end

local function CreateChip(parent, fontSize)
	local chip = CreateFrame("Frame", nil, parent)
	chip:SetHeight(CHIP_H)
	T.Backdrop(chip, C.widget, C.border)
	chip.label = T.Text(chip, fontSize or 10, C.text)
	chip.label:SetPoint("LEFT", CHIP_PAD_X, 0)
	chip.label:SetPoint("RIGHT", -CHIP_PAD_X, 0)
	chip.label:SetJustifyH("CENTER")
	chip.label:SetWordWrap(false)
	return chip
end

local function SizeChip(chip, text)
	chip.label:SetText(text)
	local tw = (chip.label:GetStringWidth() or 8) + CHIP_PAD_X * 2
	if tw < 18 then tw = 18 end
	chip:SetWidth(tw)
	return tw
end

local function AppendText(parent, text, fontSize, color)
	local fs = T.Text(parent, fontSize or HELP_FONT, color or HELP_WHITE)
	fs:SetText(text)
	fs:SetWordWrap(false)
	return fs
end

local function PlaceAfter(frame, prev, gap)
	frame:ClearAllPoints()
	if prev then
		frame:SetPoint("LEFT", prev, "RIGHT", gap or 0, 0)
	else
		frame:SetPoint("LEFT", 0, 0)
	end
	return frame
end

local function CreateRow(parent)
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(ROW_H)
	row.chips = {}
	row.dashes = {}
	for i = 1, MAX_CHIPS do
		row.chips[i] = CreateChip(row)
		if i < MAX_CHIPS then
			local dash = T.Text(row, 11, C.dim)
			dash:SetText("-")
			dash:Hide()
			row.dashes[i] = dash
		end
	end
	return row
end

local function SetRowBinding(row, binding)
	if not binding then
		for i = 1, MAX_CHIPS do
			row.chips[i]:Hide()
			if row.dashes[i] then row.dashes[i]:Hide() end
		end
		return
	end
	local parts = FKP.SplitBinding(binding)
	local x = 0
	local n = #parts
	for i = 1, MAX_CHIPS do
		local chip = row.chips[i]
		local dash = row.dashes[i]
		if i <= n then
			local tw = SizeChip(chip, parts[i])
			chip:ClearAllPoints()
			chip:SetPoint("LEFT", row, "LEFT", x, 0)
			chip:Show()
			x = x + tw
			if dash then
				if i < n then
					dash:ClearAllPoints()
					dash:SetPoint("LEFT", row, "LEFT", x + 2, 0)
					dash:Show()
					x = x + (dash:GetStringWidth() or 4) + 4
				else
					dash:Hide()
				end
			end
		else
			chip:Hide()
			if dash then dash:Hide() end
		end
	end
end

local function RefreshList()
	if not root or not scrollBar then return end
	local keys = FKP.GetKeys()
	local n = #keys
	local maxOff = math.max(0, n - NUM_ROWS)
	local _, hi = scrollBar:GetMinMaxValues()
	if hi ~= maxOff then
		scrollBar:SetMinMaxValues(0, maxOff)
	end
	local offset = math.floor(scrollBar:GetValue() + 0.5)
	if offset > maxOff then
		offset = maxOff
		scrollBar:SetValue(offset)
	end
	for i = 1, NUM_ROWS do
		SetRowBinding(rows[i], keys[offset + i])
	end
	if root.count then
		root.count:SetText(n .. " keys accelerated.")
	end
end

local function AfterEdit()
	FKP.UpdateBindings()
	RefreshList()
end

local function UpdateDoneState()
	if not doneBtn then return end
	local ok = pendingBinding and pendingBinding ~= "" and not FKP.IsBlockedKey(pendingBinding)
	doneBtn:SetDisabled(not ok)
end

local function UpdateListenLayout()
	if not listenBox then return end
	if listenMode then
		listenBox:Show()
	else
		listenBox:Hide()
	end
end

local function SetCaptureKeyboard(on)
	local frames = { controls, addBtn, remBtn, listenBox, previewBox, doneBtn }
	for _, f in ipairs(frames) do
		if f and f.EnableKeyboard then
			f:EnableKeyboard(on and true or false)
		end
	end
end

local function StopListen()
	listenMode = nil
	pendingBinding = nil
	if addBtn then
		addBtn.text:SetText("Add")
		addBtn.text:SetTextColor(unpack(C.text))
	end
	if remBtn then
		remBtn.text:SetText("Remove")
		remBtn.text:SetTextColor(unpack(C.text))
	end
	if previewText then previewText:SetText("") end
	SetCaptureKeyboard(false)
	UpdateDoneState()
	UpdateListenLayout()
end

local function StartListen(mode)
	if listenMode == mode then
		StopListen()
		return
	end
	listenMode = mode
	pendingBinding = nil
	if previewText then previewText:SetText("") end

	addBtn.text:SetText(mode == "add" and "press keys" or "Add")
	if mode == "add" then
		addBtn.text:SetTextColor(unpack(LISTEN_GREEN))
	else
		addBtn.text:SetTextColor(unpack(C.text))
	end

	remBtn.text:SetText(mode == "remove" and "press keys" or "Remove")
	if mode == "remove" then
		remBtn.text:SetTextColor(unpack(LISTEN_GREEN))
	else
		remBtn.text:SetTextColor(unpack(C.text))
	end

	SetCaptureKeyboard(true)
	UpdateDoneState()
	UpdateListenLayout()
end

local function OnCapture(_, raw)
	if not listenMode then return end
	-- Escape cancels listen mode (not registered as an accelerated key).
	if raw == "ESCAPE" then
		StopListen()
		return
	end
	local key = FKP.NormalizeCaptureKey(raw)
	if not key then return end
	if IsShiftKeyDown() then key = "SHIFT-" .. key end
	if IsControlKeyDown() then key = "CTRL-" .. key end
	if IsAltKeyDown() then key = "ALT-" .. key end
	if FKP.IsBlockedKey(key) then return end
	pendingBinding = key
	if previewText then previewText:SetText(key) end
	UpdateDoneState()
end

local function CommitListen()
	if not listenMode or not pendingBinding or pendingBinding == "" then return end
	if FKP.IsBlockedKey(pendingBinding) then return end
	local base = FKP.BaseKey(pendingBinding)
	if allModsOn and base then
		for _, combo in ipairs(FKP.ModifierCombos()) do
			local full = combo .. base
			if listenMode == "add" then
				FKP.InsertKey(full)
			else
				FKP.RemoveKey(full)
			end
		end
	elseif listenMode == "add" then
		FKP.InsertKey(pendingBinding)
	else
		FKP.RemoveKey(pendingBinding)
	end
	AfterEdit()
	StopListen()
end

local function BuildHelp()
	helpRoot = CreateFrame("Frame", nil, UIParent)
	helpRoot:SetHeight(52)

	local line1 = CreateFrame("Frame", nil, helpRoot)
	line1:SetHeight(22)
	line1:SetPoint("TOPLEFT", 0, 0)
	line1:SetPoint("TOPRIGHT", 0, 0)
	PlaceAfter(AppendText(line1, "Click Add or Remove, then press a key (or mouse button)."), nil, 0)

	local line2 = CreateFrame("Frame", nil, helpRoot)
	line2:SetHeight(22)
	line2:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 0, -4)
	line2:SetPoint("TOPRIGHT", line1, "BOTTOMRIGHT", 0, -4)

	local t2 = PlaceAfter(AppendText(line2, "Hold "), nil, 0)
	local cAlt = PlaceAfter(CreateChip(line2, 11), t2, 4)
	SizeChip(cAlt, "ALT")
	local d1 = PlaceAfter(AppendText(line2, "/", HELP_FONT, HELP_WHITE), cAlt, 3)
	local cCtrl = PlaceAfter(CreateChip(line2, 11), d1, 3)
	SizeChip(cCtrl, "CTRL")
	local d2 = PlaceAfter(AppendText(line2, "/", HELP_FONT, HELP_WHITE), cCtrl, 3)
	local cShift = PlaceAfter(CreateChip(line2, 11), d2, 3)
	SizeChip(cShift, "SHIFT")
	PlaceAfter(AppendText(line2, " while pressing, or enable All mods for every combination."), cShift, 4)

	helpRoot:Hide()
end

local function Build()
	root = CreateFrame("Frame", nil, UIParent)
	root:SetHeight(EDITOR_H)

	controls = CreateFrame("Frame", nil, root)
	controls:SetWidth(CONTROLS_W)
	controls:SetPoint("TOPLEFT", 0, 0)
	controls:SetPoint("BOTTOMLEFT", 0, 0)
	controls:EnableKeyboard(false)
	controls:SetScript("OnKeyDown", OnCapture)

	addBtn = MakeActionButton(controls, "Add", CONTROLS_W, 24, function()
		StartListen("add")
	end)
	addBtn:SetPoint("TOPLEFT", 0, 0)
	addBtn:SetScript("OnKeyDown", OnCapture)
	addBtn:HookScript("OnEnter", function(self)
		T.Tooltip(self, "Add", "Click, then press a key. Click again to cancel.")
	end)
	addBtn:HookScript("OnLeave", T.HideTooltip)

	remBtn = MakeActionButton(controls, "Remove", CONTROLS_W, 24, function()
		StartListen("remove")
	end)
	remBtn:SetPoint("TOPLEFT", addBtn, "BOTTOMLEFT", 0, -4)
	remBtn:SetScript("OnKeyDown", OnCapture)
	remBtn:HookScript("OnEnter", function(self)
		T.Tooltip(self, "Remove", "Click, then press a key to remove. Click again to cancel.")
	end)
	remBtn:HookScript("OnLeave", T.HideTooltip)

	listenBox = CreateFrame("Frame", nil, controls)
	listenBox:SetWidth(CONTROLS_W)
	listenBox:SetHeight(74)
	listenBox:SetPoint("TOPLEFT", remBtn, "BOTTOMLEFT", 0, -8)

	-- Button (not Frame): RegisterForClicks / OnClick only exist on Buttons in 3.3.5.
	previewBox = CreateFrame("Button", nil, listenBox)
	previewBox:SetHeight(22)
	previewBox:SetPoint("TOPLEFT", 0, 0)
	previewBox:SetPoint("TOPRIGHT", 0, 0)
	T.Backdrop(previewBox, C.widget, C.border)
	previewText = T.Text(previewBox, 11, C.text)
	previewText:SetPoint("LEFT", 6, 0)
	previewText:SetPoint("RIGHT", -6, 0)
	previewText:SetJustifyH("LEFT")
	previewText:SetWordWrap(false)
	previewBox:RegisterForClicks("AnyUp")
	previewBox:EnableKeyboard(false)
	previewBox:SetScript("OnKeyDown", OnCapture)
	previewBox:SetScript("OnClick", function(self, button)
		if listenMode then OnCapture(self, button) end
	end)
	listenBox:EnableKeyboard(false)
	listenBox:SetScript("OnKeyDown", OnCapture)

	doneBtn = MakeDoneButton(listenBox, CONTROLS_W, 22, CommitListen)
	doneBtn:SetPoint("TOPLEFT", previewBox, "BOTTOMLEFT", 0, -6)
	doneBtn:SetScript("OnKeyDown", OnCapture)

	local allModsRow = CreateFrame("Frame", nil, listenBox)
	allModsRow:SetHeight(18)
	allModsRow:SetPoint("TOPLEFT", doneBtn, "BOTTOMLEFT", 0, -6)
	allModsRow:SetPoint("TOPRIGHT", doneBtn, "BOTTOMRIGHT", 0, -6)
	allModsSwitch = W.CreateSwitch(allModsRow)
	allModsSwitch:SetPoint("LEFT", 0, 0)
	allModsSwitch:SetChecked(true)
	allModsSwitch.onToggle = function(_, v) allModsOn = v and true or false end
	local allModsLabel = T.Text(allModsRow, 11, C.text)
	allModsLabel:SetPoint("LEFT", allModsSwitch, "RIGHT", 6, 0)
	allModsLabel:SetText("All mods")
	allModsRow:EnableMouse(true)
	allModsRow:SetScript("OnEnter", function()
		T.Tooltip(allModsRow, "All mods", "Apply every ALT/CTRL/SHIFT combination of the key.")
	end)
	allModsRow:SetScript("OnLeave", T.HideTooltip)

	-- Bottom-aligned: count, Clear All, Reset to Defaults
	resetDef = MakeActionButton(controls, "Reset to Defaults", CONTROLS_W, 22, function()
		if listenMode then return end
		FKP.ResetKeysToDefault()
		AfterEdit()
	end)
	resetDef:SetPoint("BOTTOMLEFT", 0, 0)

	clearAll = MakeActionButton(controls, "Clear All", CONTROLS_W, 22, function()
		if listenMode then return end
		FKP.ClearKeys()
		AfterEdit()
	end)
	clearAll:SetPoint("BOTTOMLEFT", resetDef, "TOPLEFT", 0, 4)

	root.count = T.Text(controls, 11, C.dim)
	root.count:SetPoint("BOTTOMLEFT", clearAll, "TOPLEFT", 0, 8)

	StopListen()

	list = CreateFrame("Frame", nil, root)
	list:SetPoint("TOPLEFT", controls, "TOPRIGHT", LIST_GAP, 0)
	list:SetPoint("BOTTOMRIGHT", -18, 0)
	T.Backdrop(list, C.panel, C.border)

	for i = 1, NUM_ROWS do
		local row = CreateRow(list)
		row:SetPoint("TOPLEFT", LIST_PAD, -LIST_PAD - (i - 1) * ROW_H)
		row:SetPoint("TOPRIGHT", -LIST_PAD, -LIST_PAD - (i - 1) * ROW_H)
		rows[i] = row
	end

	scrollBar = CreateFrame("Slider", nil, root)
	scrollBar:SetOrientation("VERTICAL")
	scrollBar:SetWidth(12)
	scrollBar:SetPoint("TOPLEFT", list, "TOPRIGHT", 4, 0)
	scrollBar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 4, 0)
	T.Backdrop(scrollBar, C.widget, C.border)
	local thumb = scrollBar:CreateTexture(nil, "OVERLAY")
	thumb:SetTexture(T.WHITE)
	thumb:SetWidth(10)
	thumb:SetHeight(24)
	thumb:SetVertexColor(0.5, 0.5, 0.55, 1)
	scrollBar:SetThumbTexture(thumb)
	T.OnAccent(scrollBar, function(self, r, g, b) thumb:SetVertexColor(r, g, b, 0.85) end)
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

	root:Hide()
end

function FKP.CancelListen()
	if listenMode then StopListen() end
end

function FKP.HelpMount(host)
	if not helpRoot then BuildHelp() end
	helpRoot:SetParent(host)
	helpRoot:ClearAllPoints()
	helpRoot:SetAllPoints(host)
	helpRoot:Show()
end

function FKP.HelpUnmount()
	if not helpRoot then return end
	helpRoot:Hide()
	helpRoot:SetParent(UIParent)
	helpRoot:ClearAllPoints()
end

function FKP.EditorMount(host, P)
	plugin = P
	if not root then
		local ok, err = pcall(Build)
		if not ok then
			root = nil
			controls, list, scrollBar = nil, nil, nil
			addBtn, remBtn, listenBox, previewBox, previewText, doneBtn, allModsSwitch = nil, nil, nil, nil, nil, nil, nil
			clearAll, resetDef = nil, nil
			U.ErrorHandler(err)
			return
		end
	end
	StopListen()
	root:SetParent(host)
	root:ClearAllPoints()
	root:SetAllPoints(host)
	root:Show()
	RefreshList()
end

function FKP.EditorRefresh(P)
	if P then plugin = P end
	if root and root:IsShown() then RefreshList() end
end

function FKP.EditorUnmount()
	if not root then return end
	StopListen()
	root:Hide()
	root:SetParent(UIParent)
	root:ClearAllPoints()
end
