-- MLO Chat Filter - settings editors (popup, button rows, test helpers)
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local CF = ns.ChatFilter or {}
ns.ChatFilter = CF
local T = ns.Theme
local C = T.colors

local RULE_HINT = "Commas separate rules. + = AND, | = OR, !word = NOT, =word = whole word. New lines work like commas."
CF.RULE_HINT = RULE_HINT

local EDIT_FONT_SIZE = 15
local UNDO_MAX = 40

local function ToEdit(text)
	return (string.gsub(tostring(text or ""), "|", "||"))
end
local function FromEdit(text)
	return (string.gsub(tostring(text or ""), "||", "|"))
end
CF.ToEdit = ToEdit
CF.FromEdit = FromEdit

local function MakeBtn(parent, label, width, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetWidth(width or 70)
	b:SetHeight(22)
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
		if onClick then onClick() end
	end)
	function b:SetDisabled(on)
		self.disabled = on and true or false
		self:SetAlpha(on and 0.45 or 1)
		self:EnableMouse(not on)
	end
	return b
end

---------------------------------------------------------------------------
-- Multiline text popup (larger font, undo/redo)
---------------------------------------------------------------------------
local popup, popupTitle, popupHint, popupEdit, popupScroll, popupSave
local undoBtn, redoBtn
local undoStack = {}
local undoPos = 0
local applyingHistory = false
local lastSnapshotText

local function RegisterSpecial(name)
	if type(UISpecialFrames) ~= "table" then return end
	for i = 1, #UISpecialFrames do
		if UISpecialFrames[i] == name then return end
	end
	table.insert(UISpecialFrames, name)
end

local function UpdateUndoButtons()
	if undoBtn then undoBtn:SetDisabled(undoPos <= 1) end
	if redoBtn then redoBtn:SetDisabled(undoPos >= #undoStack) end
end

local function ClearUndo()
	for i = #undoStack, 1, -1 do undoStack[i] = nil end
	undoPos = 0
	lastSnapshotText = nil
	UpdateUndoButtons()
end

local function PushSnapshot(force)
	if applyingHistory or not popupEdit then return end
	local text = popupEdit:GetText() or ""
	local cursor = popupEdit:GetCursorPosition() or 0
	if not force and lastSnapshotText == text then return end
	-- Drop redo branch
	for i = #undoStack, undoPos + 1, -1 do
		undoStack[i] = nil
	end
	-- Skip duplicate of current tip
	if undoPos > 0 and undoStack[undoPos] and undoStack[undoPos].text == text then
		undoStack[undoPos].cursor = cursor
		lastSnapshotText = text
		UpdateUndoButtons()
		return
	end
	undoPos = undoPos + 1
	undoStack[undoPos] = { text = text, cursor = cursor }
	while #undoStack > UNDO_MAX do
		table.remove(undoStack, 1)
		undoPos = undoPos - 1
	end
	lastSnapshotText = text
	UpdateUndoButtons()
end

local function ApplySnapshot(entry)
	if not entry or not popupEdit then return end
	applyingHistory = true
	popupEdit:SetText(entry.text or "")
	local cur = tonumber(entry.cursor) or 0
	local len = string.len(entry.text or "")
	if cur > len then cur = len end
	if cur < 0 then cur = 0 end
	popupEdit:SetCursorPosition(cur)
	lastSnapshotText = entry.text or ""
	applyingHistory = false
	UpdateUndoButtons()
end

local function DoUndo()
	if not popupEdit then return end
	PushSnapshot(true)
	if undoPos <= 1 then return end
	undoPos = undoPos - 1
	ApplySnapshot(undoStack[undoPos])
end

local function DoRedo()
	if not popupEdit then return end
	if undoPos >= #undoStack then return end
	undoPos = undoPos + 1
	ApplySnapshot(undoStack[undoPos])
end

local function EnsurePopup()
	if popup then return end
	popup = CreateFrame("Frame", "MLO_ChatFilterPopup", UIParent)
	popup:SetWidth(520)
	popup:SetHeight(340)
	popup:SetPoint("CENTER")
	popup:SetFrameStrata("DIALOG")
	popup:SetToplevel(true)
	popup:SetMovable(true)
	popup:SetResizable(true)
	popup:SetMinResize(380, 240)
	popup:SetMaxResize(960, 720)
	popup:SetClampedToScreen(true)
	popup:EnableMouse(true)
	T.Backdrop(popup, C.bg, C.border)
	popup:Hide()

	local titleBar = CreateFrame("Frame", nil, popup)
	titleBar:SetPoint("TOPLEFT", 8, -8)
	titleBar:SetPoint("TOPRIGHT", -8, -8)
	titleBar:SetHeight(24)
	titleBar:EnableMouse(true)
	titleBar:RegisterForDrag("LeftButton")
	titleBar:SetScript("OnDragStart", function() popup:StartMoving() end)
	titleBar:SetScript("OnDragStop", function() popup:StopMovingOrSizing() end)
	popupTitle = T.Text(titleBar, 13)
	popupTitle:SetPoint("LEFT", 4, 0)

	popupHint = T.Text(popup, 11, C.dim)
	popupHint:SetPoint("TOPLEFT", 12, -36)
	popupHint:SetWidth(490)
	popupHint:SetWordWrap(true)
	popupHint:SetJustifyH("LEFT")

	local editBg = CreateFrame("Frame", nil, popup)
	editBg:SetPoint("TOPLEFT", 12, -58)
	editBg:SetPoint("BOTTOMRIGHT", -12, 44)
	T.Backdrop(editBg, C.panel, C.border)

	popupScroll = CreateFrame("ScrollFrame", "MLO_ChatFilterPopupScroll", editBg, "UIPanelScrollFrameTemplate")
	popupScroll:SetPoint("TOPLEFT", 6, -6)
	popupScroll:SetPoint("BOTTOMRIGHT", -26, 6)

	popupEdit = CreateFrame("EditBox", "MLO_ChatFilterPopupEdit", popupScroll)
	popupEdit:SetMultiLine(true)
	popupEdit:SetAutoFocus(false)
	popupEdit:SetFont(T.FONT, EDIT_FONT_SIZE, "")
	popupEdit:SetMaxLetters(0)
	popupEdit:SetWidth(450)
	popupEdit:SetHeight(220)
	popupEdit:SetTextColor(1, 1, 1)
	popupEdit:SetTextInsets(4, 4, 4, 4)
	popupEdit:EnableMouse(true)
	popupEdit:EnableKeyboard(true)
	popupScroll:SetScrollChild(popupEdit)

	popupEdit:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
		popup:Hide()
	end)
	popupEdit:SetScript("OnCursorChanged", function(self, x, y, w, h)
		local top = popupScroll:GetVerticalScroll()
		local height = popupScroll:GetHeight()
		y = -(y or 0)
		if y < top then
			popupScroll:SetVerticalScroll(y)
		elseif y + (h or 0) > top + height then
			popupScroll:SetVerticalScroll(y + (h or 0) - height)
		end
	end)
	popupEdit:SetScript("OnTextChanged", function(self, userInput)
		if applyingHistory then return end
		-- userInput is true when the player typed; also snapshot programmatic edits from paste via delay
		if userInput then
			PushSnapshot(false)
		else
			-- Paste / SetText from outside history: keep tip in sync without flooding
			if lastSnapshotText ~= (self:GetText() or "") then
				PushSnapshot(true)
			end
		end
	end)
	popupEdit:SetScript("OnEditFocusGained", function(self)
		PushSnapshot(true)
	end)
	popupEdit:SetScript("OnKeyDown", function(self, key)
		if not IsControlKeyDown() then return end
		if key == "Z" then
			DoUndo()
		elseif key == "Y" then
			DoRedo()
		elseif key == "A" then
			self:HighlightText()
		elseif key == "S" and popup.onSave then
			local fn = popup.onSave
			local text = FromEdit(self:GetText())
			self:ClearFocus()
			popup:Hide()
			if fn then fn(text) end
		end
	end)
	editBg:EnableMouse(true)
	editBg:SetScript("OnMouseDown", function() popupEdit:SetFocus() end)

	local closeBtn = MakeBtn(popup, "Close", 80, function()
		popup:Hide()
	end)
	closeBtn:SetPoint("BOTTOMLEFT", 12, 12)

	popupSave = MakeBtn(popup, "Save", 80, function()
		local fn = popup.onSave
		local text = FromEdit(popupEdit:GetText())
		popupEdit:ClearFocus()
		popup:Hide()
		if fn then fn(text) end
	end)
	popupSave:SetPoint("LEFT", closeBtn, "RIGHT", 8, 0)

	undoBtn = MakeBtn(popup, "Undo", 60, function()
		DoUndo()
		popupEdit:SetFocus()
	end)
	undoBtn:SetPoint("LEFT", popupSave, "RIGHT", 12, 0)

	redoBtn = MakeBtn(popup, "Redo", 60, function()
		DoRedo()
		popupEdit:SetFocus()
	end)
	redoBtn:SetPoint("LEFT", undoBtn, "RIGHT", 6, 0)

	local grip = CreateFrame("Button", nil, popup)
	grip:SetWidth(16)
	grip:SetHeight(16)
	grip:SetPoint("BOTTOMRIGHT", -4, 4)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function() popup:StartSizing("BOTTOMRIGHT") end)
	grip:SetScript("OnMouseUp", function() popup:StopMovingOrSizing() end)
	popup:SetScript("OnSizeChanged", function(self, w)
		popupEdit:SetWidth(math.max(200, (w or 520) - 70))
		popupHint:SetWidth(math.max(200, (w or 520) - 30))
	end)
	popup:SetScript("OnHide", function()
		ClearUndo()
		if popupEdit then popupEdit:ClearFocus() end
	end)

	RegisterSpecial("MLO_ChatFilterPopup")
end

function CF.OpenPopup(mode, titleText, hint, text, onSave)
	EnsurePopup()
	popup.mode = mode
	popup.onSave = onSave
	popupTitle:SetText(titleText or "")
	popupHint:SetText(hint or "")
	ClearUndo()
	applyingHistory = true
	popupEdit:SetText("")
	popupEdit:SetText(ToEdit(text))
	popupEdit:SetCursorPosition(0)
	applyingHistory = false
	PushSnapshot(true)
	popupScroll:SetVerticalScroll(0)
	if onSave then
		popupSave.text:SetText(mode == "import" and "Import" or "Save")
		popupSave:Show()
		undoBtn:Show()
		redoBtn:Show()
	else
		popupSave:Hide()
		-- Read-only modes still allow undo of accidental edits while viewing
		undoBtn:Show()
		redoBtn:Show()
	end
	UpdateUndoButtons()
	popup:Show()
	popupEdit:SetWidth(math.max(200, (popup:GetWidth() or 520) - 70))
	if mode == "export" or mode == "log" then
		popupEdit:HighlightText()
	end
	popupEdit:SetFocus()
end

function CF.EditGlobalList()
	CF.OpenPopup("global", "Global filter list", RULE_HINT, CF.GetText(), function(text)
		local n = CF.SaveText(text)
		local P = CF.Plugin()
		if P then P:Print("global filter list saved (" .. n .. " rules).") end
		if ns.Window and ns.Window.RefreshAll then ns.Window.RefreshAll() end
	end)
end

function CF.ShowLogPopup()
	CF.OpenPopup("log", "Hidden lines (newest first)", "Last 50 hidden lines this session.", CF.LogText())
end

function CF.ShowStatsPopup()
	local session = CF.StatsLines(CF.GetStats(), "Hidden This Session")
	local life = CF.StatsLines(CF.GetLifetimeStats(), "Hidden All Time")
	local lines = {}
	local i
	for i = 1, #session do lines[#lines + 1] = session[i] end
	lines[#lines + 1] = ""
	for i = 1, #life do lines[#lines + 1] = life[i] end
	CF.OpenPopup("log", "Filter stats", "Hidden counts for this session and all time.", table.concat(lines, "\n"))
end

function CF.ShowExportPopup()
	CF.OpenPopup("export", "Export", "Copy this text (Ctrl+C) to back up or share your filters.", CF.Export())
end

function CF.ShowImportPopup()
	CF.OpenPopup("import", "Import", "Paste export text here. This replaces your global list and, if the text includes them, your buttons.", "", function(text)
		local ok, msg = CF.Import(text)
		local P = CF.Plugin()
		if P then P:Print(msg) end
		if ok and ns.Window and ns.Window.RefreshAll then ns.Window.RefreshAll() end
	end)
end

function CF.SummaryText()
	local text = CF.GetText() or ""
	local short = text
	if string.len(short) > 90 then short = string.sub(short, 1, 87) .. "..." end
	return CF.GetSpamlistCount() .. " rules: |cffbbbbbb" .. ToEdit(short) .. "|r"
end

---------------------------------------------------------------------------
-- Button rows custom host (own root so tab switches hide cleanly)
-- 3.3.5: SetText on a hidden EditBox often shows blank after Show — always
-- Show + size the row before writing text.
---------------------------------------------------------------------------
local buttonsFrame
local btnHost
local rowPool = {}
local ROW_H = 26
local refreshQueued

local function EnsureButtonsFrame()
	if buttonsFrame then return end
	buttonsFrame = CreateFrame("Frame", "MLO_ChatFilterButtonsEditor", UIParent)
	buttonsFrame:Hide()
	buttonsFrame:EnableMouse(false)
end

local function ClearFocus(holder)
	if not holder then return end
	if holder.order and holder.order.ClearFocus then holder.order:ClearFocus() end
	if holder.name and holder.name.ClearFocus then holder.name:ClearFocus() end
end

local function MakeEdit(parent, width, numeric)
	local eb = CreateFrame("EditBox", nil, parent)
	eb:SetAutoFocus(false)
	eb:SetFont(T.FONT, 11, "")
	eb:SetTextColor(unpack(C.text))
	eb:SetWidth(width)
	eb:SetHeight(20)
	eb:SetMaxLetters(numeric and 2 or 24)
	if numeric then eb:SetNumeric(true) end
	eb:SetTextInsets(5, 5, 0, 0)
	eb:SetJustifyH("LEFT")
	T.Backdrop(eb, C.widget, C.border)
	return eb
end

local function SaveChatRow(holder)
	if not holder or not holder.name or not holder.order then return end
	local nameText = holder.name:GetText() or ""
	local index = holder.uid and CF.IndexOfUid(holder.uid) or nil
	local status = CF.SaveChannel(index, holder.order:GetText(), nameText, holder.filterText or "", holder.scope)
	ClearFocus(holder)
	local P = CF.Plugin()
	if status == "saved" then
		holder.dirty = false
		if P then P:Print(CF.Esc(nameText) .. " filter saved.") end
	elseif status == "deleted" then
		holder.dirty = false
		if P then P:Print("chat button removed.") end
	elseif status == "need" then
		if P then P:Print("enter a name (what you typed is kept).") end
	elseif status == "full" then
		if P then P:Print("12 chat buttons max.") end
	end
	CF.ButtonsEditorRefresh()
end

local function CreateRow(parent)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetHeight(ROW_H)
	holder:EnableMouse(false)

	local orderEdit = MakeEdit(holder, 28, true)
	orderEdit:SetPoint("LEFT", 0, 0)

	local nameEdit = MakeEdit(holder, 80, false)
	nameEdit:SetPoint("LEFT", orderEdit, "RIGHT", 6, 0)

	local filterBtn = MakeBtn(holder, "Filter..", 60, function()
		local text = holder.filterText or ""
		if text == "" then
			text = CF.DefaultFilterForName(nameEdit:GetText() or "") or ""
		end
		local label = nameEdit:GetText() or ""
		CF.OpenPopup("button", "Filter: " .. (label ~= "" and label or "new button"), RULE_HINT, text, function(newText)
			holder.filterText = tostring(newText or "")
			holder.dirty = true
			SaveChatRow(holder)
		end)
	end)
	filterBtn:SetPoint("LEFT", nameEdit, "RIGHT", 6, 0)

	local scopeBtn
	scopeBtn = MakeBtn(holder, "All", 72, function()
		holder.scope = CF.NextScope(holder.scope)
		scopeBtn.text:SetText(CF.ScopeLabel(holder.scope))
		holder.dirty = true
	end)
	scopeBtn:SetPoint("LEFT", filterBtn, "RIGHT", 4, 0)
	scopeBtn:SetScript("OnEnter", function(self)
		self:SetBackdropColor(unpack(C.widgetHover))
		T.Tooltip(self, "Channel scope", "Click to cycle: All, Trade, Global, General, LFG/Other, Say/Yell, Whispers. Press Save to keep it.")
	end)
	scopeBtn:SetScript("OnLeave", function(self)
		self:SetBackdropColor(unpack(C.widget))
		T.HideTooltip()
	end)

	local saveBtn = MakeBtn(holder, "Save", 48, function()
		SaveChatRow(holder)
	end)
	saveBtn:SetPoint("LEFT", scopeBtn, "RIGHT", 4, 0)

	local function markDirty()
		if holder.loading then return end
		holder.dirty = true
	end
	orderEdit:SetScript("OnEscapePressed", function() ClearFocus(holder) end)
	nameEdit:SetScript("OnEscapePressed", function() ClearFocus(holder) end)
	orderEdit:SetScript("OnTextChanged", markDirty)
	nameEdit:SetScript("OnTextChanged", markDirty)
	orderEdit:SetScript("OnEnterPressed", function() SaveChatRow(holder) end)
	nameEdit:SetScript("OnEnterPressed", function() SaveChatRow(holder) end)
	orderEdit:SetScript("OnEditFocusGained", function(self)
		T.OnAccent(self, function(s, r, g, b) s:SetBackdropBorderColor(r, g, b, 1) end)
	end)
	orderEdit:SetScript("OnEditFocusLost", function(self)
		T.OnAccent(self, function(s) s:SetBackdropBorderColor(unpack(C.border)) end)
	end)
	nameEdit:SetScript("OnEditFocusGained", function(self)
		T.OnAccent(self, function(s, r, g, b) s:SetBackdropBorderColor(r, g, b, 1) end)
	end)
	nameEdit:SetScript("OnEditFocusLost", function(self)
		T.OnAccent(self, function(s) s:SetBackdropBorderColor(unpack(C.border)) end)
	end)

	holder.order = orderEdit
	holder.name = nameEdit
	holder.scopeBtn = scopeBtn
	holder.filterBtn = filterBtn
	holder.saveBtn = saveBtn
	return holder
end

local function LoadRow(row, data, pending)
	if not row or not data then return end
	row.uid = data.uid
	row.loading = true

	local orderText, nameText, filterText, scope, dirty
	-- Keep in-progress edits only when they still have a name (never clobber saved
	-- rows with a blank pending state from a failed previous paint).
	if pending and type(pending.name) == "string" and pending.name ~= "" then
		orderText = pending.order or ""
		nameText = pending.name
		filterText = pending.filterText or ""
		scope = pending.scope or "ALL"
		dirty = true
	else
		orderText = (data.order == nil or data.order == "") and "" or tostring(data.order)
		nameText = tostring(data.name or "")
		filterText = tostring(data.text or "")
		scope = data.scope or "ALL"
		dirty = false
	end

	row.filterText = filterText
	row.scope = CF.ValidScope(scope)
	row.order:SetText(orderText)
	row.name:SetText(nameText)
	row.scopeBtn.text:SetText(CF.ScopeLabel(row.scope))
	row.dirty = dirty
	row.loading = false
end

function CF.ButtonsEditorMount(host)
	if not host then return end
	EnsureButtonsFrame()
	btnHost = host
	host:EnableMouse(false)
	buttonsFrame:SetParent(host)
	buttonsFrame:ClearAllPoints()
	buttonsFrame:SetAllPoints(host)
	buttonsFrame:Show()
	-- Runtime channels can lag a fresh enable; re-apply before painting.
	if CF.ApplyDb then CF.ApplyDb() end
	CF.ButtonsEditorRefresh()
	-- Width is often 0 on the first frame in 3.3.5; paint again next frame.
	if not refreshQueued and ns.MLO and ns.MLO.After then
		refreshQueued = true
		ns.MLO:After(0, function()
			refreshQueued = false
			if btnHost and buttonsFrame and buttonsFrame:IsShown() then
				CF.ButtonsEditorRefresh()
			end
		end)
	end
end

function CF.ButtonsEditorUnmount()
	btnHost = nil
	if not buttonsFrame then return end
	local i
	for i = 1, #rowPool do
		ClearFocus(rowPool[i])
		rowPool[i].dirty = false
		rowPool[i]:Hide()
	end
	buttonsFrame:Hide()
	buttonsFrame:SetParent(UIParent)
	buttonsFrame:ClearAllPoints()
end

function CF.ButtonsEditorRefresh()
	if not buttonsFrame or not btnHost then return end
	if not buttonsFrame:IsShown() then return end
	EnsureButtonsFrame()

	local pending = {}
	local i
	for i = 1, #rowPool do
		local r = rowPool[i]
		if r and r:IsShown() and r.dirty then
			local key = r.uid or ("new:" .. i)
			local name = r.name and r.name:GetText() or ""
			-- Ignore blank dirty state for existing uids (failed paint / late OnTextChanged).
			if name ~= "" or r.uid == nil then
				pending[key] = {
					order = r.order and r.order:GetText() or "",
					name = name,
					filterText = r.filterText,
					scope = r.scope,
				}
			end
		end
	end

	local list = CF.GetChannels()
	if type(list) ~= "table" then list = {} end
	-- If runtime is empty but DB still has rows, re-apply once.
	if #list == 0 and CF.ApplyDb then
		CF.ApplyDb()
		list = CF.GetChannels() or {}
	end

	local n = #list
	local maxCh = tonumber(CF.MAX_CHANNELS) or 12
	if n < maxCh then
		n = n + 1
		list[n] = { order = "", name = "", text = "", scope = "ALL" }
	end

	local width = buttonsFrame:GetWidth() or 0
	if width < 50 and btnHost.GetWidth then
		width = btnHost:GetWidth() or 0
	end
	if width < 50 then width = 400 end

	local y = 0
	for i = 1, n do
		local row = rowPool[i]
		if not row then
			row = CreateRow(buttonsFrame)
			rowPool[i] = row
		elseif row:GetParent() ~= buttonsFrame then
			row:SetParent(buttonsFrame)
		end
		local data = list[i] or { order = "", name = "", text = "", scope = "ALL" }
		local p = pending[data.uid or ("new:" .. i)]
		-- Layout + Show first (required for SetText to stick on 3.3.5).
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", buttonsFrame, "TOPLEFT", 0, -y)
		row:SetWidth(width)
		row:Show()
		LoadRow(row, data, p)
		y = y + ROW_H + 4
	end
	for i = n + 1, #rowPool do
		ClearFocus(rowPool[i])
		rowPool[i].dirty = false
		rowPool[i]:Hide()
	end
end

---------------------------------------------------------------------------
-- Test line helpers (own root so tab switches hide cleanly)
---------------------------------------------------------------------------
local testFrame
local testHost
local testEdit, testResult, testBtn

local function EnsureTestFrame()
	if testFrame then return end
	testFrame = CreateFrame("Frame", "MLO_ChatFilterTestEditor", UIParent)
	testFrame:Hide()
	testFrame:EnableMouse(false)

	testEdit = CreateFrame("EditBox", nil, testFrame)
	testEdit:SetAutoFocus(false)
	testEdit:SetFont(T.FONT, 12, "")
	testEdit:SetTextColor(unpack(C.text))
	testEdit:SetHeight(22)
	testEdit:SetTextInsets(6, 6, 0, 0)
	T.Backdrop(testEdit, C.widget, C.border)
	testEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	testEdit:SetScript("OnEnterPressed", function()
		CF.RunTestLine()
	end)
	testEdit:SetScript("OnEditFocusGained", function(self)
		T.OnAccent(self, function(s, r, g, b) s:SetBackdropBorderColor(r, g, b, 1) end)
	end)
	testEdit:SetScript("OnEditFocusLost", function(self)
		T.OnAccent(self, function(s) s:SetBackdropBorderColor(unpack(C.border)) end)
	end)

	testBtn = MakeBtn(testFrame, "Test", 60, function()
		CF.RunTestLine()
	end)
	testBtn:SetPoint("TOPRIGHT", testFrame, "TOPRIGHT", 0, 0)
	testEdit:SetPoint("TOPLEFT", testFrame, "TOPLEFT", 0, 0)
	testEdit:SetPoint("RIGHT", testBtn, "LEFT", -8, 0)

	testResult = T.Text(testFrame, 11, C.dim)
	testResult:SetPoint("TOPLEFT", testEdit, "BOTTOMLEFT", 0, -8)
	testResult:SetWidth(360)
	testResult:SetWordWrap(true)
	testResult:SetJustifyH("LEFT")
	testResult:SetText(" ")
end

function CF.TestEditorMount(host)
	EnsureTestFrame()
	testHost = host
	host:EnableMouse(false)
	testFrame:SetParent(host)
	testFrame:ClearAllPoints()
	testFrame:SetAllPoints(host)
	testFrame:Show()
	CF.TestEditorRefresh()
end

function CF.TestEditorUnmount()
	testHost = nil
	if not testFrame then return end
	if testEdit then testEdit:ClearFocus() end
	testFrame:Hide()
	testFrame:SetParent(UIParent)
	testFrame:ClearAllPoints()
end

function CF.TestEditorRefresh()
	if not testFrame or not testHost or not testFrame:IsShown() then return end
	local w = testFrame:GetWidth() or testHost:GetWidth() or 400
	if testResult then testResult:SetWidth(math.max(120, w - 8)) end
end

function CF.RunTestLine()
	if not testEdit then return end
	local blocked, result = CF.Test(FromEdit(testEdit:GetText()))
	if testResult then
		if blocked then
			testResult:SetText("|cffff6060" .. ToEdit(result) .. "|r")
		else
			testResult:SetText("|cff60ff60" .. ToEdit(result) .. "|r")
		end
	end
	testEdit:ClearFocus()
end

function CF.ConfirmResetDefaults()
	ns.Confirm("Restore Chat Filter default rules and buttons? Your current rules and buttons will be replaced.", function()
		CF.ResetDefaults()
		local P = CF.Plugin()
		if P then P:Print("settings restored to defaults.") end
		if ns.Window and ns.Window.RefreshAll then ns.Window.RefreshAll() end
	end)
end

---------------------------------------------------------------------------
-- Soft-ignore list editor (account-wide)
-- Uses a plain ScrollFrame + MLO slim bar (not UIPanelScrollFrameTemplate),
-- because Blizzard's OnScrollRangeChanged keeps re-showing its scrollbar.
---------------------------------------------------------------------------
local ignoreFrame, ignoreHost, ignoreEdit, ignoreAdd, ignoreList, ignoreScroll, ignoreBar
local ignoreRowPool = {}
local ignoreHostWidth
local IGNORE_ROW_H = 22
local IGNORE_ADD_W = 70
local IGNORE_ADD_GAP = 6
local IGNORE_REMOVE_W = 28
local IGNORE_BAR_W = 4
local IGNORE_BAR_GAP = 6

local function UpdateIgnoreScrollBar()
	if not ignoreScroll or not ignoreList or not ignoreBar then return end
	local viewH = ignoreScroll:GetHeight() or 0
	local contentH = ignoreList:GetHeight() or 0
	local range = contentH - viewH
	if viewH < 1 or range <= 1 then
		ignoreBar:SetMinMaxValues(0, 0)
		ignoreBar:SetValue(0)
		ignoreBar:Hide()
		ignoreScroll:SetVerticalScroll(0)
		ignoreScroll:ClearAllPoints()
		ignoreScroll:SetPoint("TOPLEFT", 0, -28)
		ignoreScroll:SetPoint("BOTTOMRIGHT", 0, 0)
		return
	end
	ignoreScroll:ClearAllPoints()
	ignoreScroll:SetPoint("TOPLEFT", 0, -28)
	ignoreScroll:SetPoint("BOTTOMRIGHT", -(IGNORE_BAR_W + IGNORE_BAR_GAP), 0)
	ignoreBar:SetMinMaxValues(0, range)
	local thumbH = math.max(20, viewH * viewH / contentH)
	if ignoreBar.thumb then ignoreBar.thumb:SetHeight(thumbH) end
	local cur = ignoreBar:GetValue() or 0
	if cur > range then ignoreBar:SetValue(range) end
	ignoreBar:Show()
end

local function EnsureIgnoreFrame()
	if ignoreFrame then return end
	ignoreFrame = CreateFrame("Frame", "MLO_ChatFilterIgnoreEditor", UIParent)
	ignoreFrame:Hide()
	ignoreFrame:EnableMouse(false)

	ignoreEdit = CreateFrame("EditBox", nil, ignoreFrame)
	ignoreEdit:SetAutoFocus(false)
	ignoreEdit:SetFont(T.FONT, 12, "")
	ignoreEdit:SetTextColor(unpack(C.text))
	ignoreEdit:SetHeight(22)
	ignoreEdit:SetWidth(120)
	ignoreEdit:SetMaxLetters(24)
	ignoreEdit:SetTextInsets(6, 6, 0, 0)
	ignoreEdit:SetJustifyH("LEFT")
	T.Backdrop(ignoreEdit, C.widget, C.border)
	ignoreEdit:SetPoint("TOPLEFT", 0, 0)
	ignoreEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	ignoreEdit:SetScript("OnEnterPressed", function()
		CF.IgnoreEditorAdd()
	end)

	ignoreAdd = MakeBtn(ignoreFrame, "Add", IGNORE_ADD_W, function()
		CF.IgnoreEditorAdd()
	end)
	ignoreAdd:SetPoint("LEFT", ignoreEdit, "RIGHT", IGNORE_ADD_GAP, 0)

	ignoreScroll = CreateFrame("ScrollFrame", "MLO_ChatFilterIgnoreScroll", ignoreFrame)
	ignoreScroll:SetPoint("TOPLEFT", 0, -28)
	ignoreScroll:SetPoint("BOTTOMRIGHT", 0, 0)
	ignoreScroll:EnableMouseWheel(true)

	ignoreList = CreateFrame("Frame", nil, ignoreScroll)
	ignoreList:SetWidth(200)
	ignoreList:SetHeight(1)
	ignoreScroll:SetScrollChild(ignoreList)

	ignoreBar = CreateFrame("Slider", nil, ignoreFrame)
	ignoreBar:SetOrientation("VERTICAL")
	ignoreBar:SetWidth(IGNORE_BAR_W)
	ignoreBar:SetPoint("TOPLEFT", ignoreScroll, "TOPRIGHT", IGNORE_BAR_GAP, 0)
	ignoreBar:SetPoint("BOTTOMLEFT", ignoreScroll, "BOTTOMRIGHT", IGNORE_BAR_GAP, 0)
	ignoreBar.bg = T.Tex(ignoreBar, "BACKGROUND", { 1, 1, 1, 0.04 })
	ignoreBar.bg:SetAllPoints()
	ignoreBar.thumb = ignoreBar:CreateTexture(nil, "OVERLAY")
	ignoreBar.thumb:SetTexture(T.WHITE)
	ignoreBar.thumb:SetWidth(IGNORE_BAR_W)
	ignoreBar.thumb:SetHeight(30)
	ignoreBar:SetThumbTexture(ignoreBar.thumb)
	T.OnAccent(ignoreBar, function(self, r, g, b)
		self.thumb:SetVertexColor(r, g, b, 0.7)
	end)
	ignoreBar:SetMinMaxValues(0, 0)
	ignoreBar:SetValue(0)
	ignoreBar:Hide()
	ignoreBar:SetScript("OnValueChanged", function(self, v)
		ignoreScroll:SetVerticalScroll(v or 0)
	end)
	ignoreScroll:SetScript("OnMouseWheel", function(self, delta)
		if ns.Widgets and ns.Widgets.InnerWheel then
			ns.Widgets.InnerWheel(ignoreBar, delta, 40)
			return
		end
		if not ignoreBar:IsShown() then return end
		local lo, hi = ignoreBar:GetMinMaxValues()
		local v = (ignoreBar:GetValue() or 0) - delta * 40
		if v < lo then v = lo elseif v > hi then v = hi end
		ignoreBar:SetValue(v)
	end)
	ignoreScroll:SetScript("OnSizeChanged", function()
		UpdateIgnoreScrollBar()
	end)
end

local function AcquireIgnoreRow(i)
	local row = ignoreRowPool[i]
	if row then return row end
	row = CreateFrame("Frame", nil, ignoreList)
	row:SetHeight(IGNORE_ROW_H)
	row.name = T.Text(row, 11)
	row.name:SetPoint("LEFT", 4, 0)
	row.name:SetJustifyH("LEFT")
	row.remove = MakeBtn(row, " x ", IGNORE_REMOVE_W, function()
		if row._name then
			CF.RemoveSoftIgnore(row._name)
			local P = CF.Plugin()
			if P then P:Print("removed soft-ignore: " .. CF.Esc(row._name)) end
			CF.IgnoreEditorRefresh()
		end
	end)
	row.remove:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
	ignoreRowPool[i] = row
	return row
end

function CF.IgnoreEditorAdd()
	if not ignoreEdit then return end
	local text = CF.Trim(ignoreEdit:GetText())
	local ok, result = CF.AddSoftIgnore(text)
	local P = CF.Plugin()
	if ok then
		ignoreEdit:SetText("")
		ignoreEdit:ClearFocus()
		if P then P:Print("soft-ignore added: " .. CF.Esc(result) .. " (account-wide)") end
		CF.IgnoreEditorRefresh()
	elseif P then
		P:Print(tostring(result or "could not add."))
	end
end

function CF.IgnoreEditorIsOpen()
	return ignoreEdit ~= nil
		and ignoreFrame ~= nil
		and ignoreFrame:IsShown()
		and ignoreEdit:IsVisible()
end

-- Fill the soft-ignore name box (used by Shift+click player links in chat).
function CF.IgnoreEditorSetName(name)
	if not CF.IgnoreEditorIsOpen() then return false end
	name = tostring(name or "")
	name = string.gsub(name, "^|c%x%x%x%x%x%x%x%x", "")
	name = string.gsub(name, "|r$", "")
	name = string.gsub(name, "%-.*$", "")
	name = CF.Trim(name)
	if name == "" then return false end
	ignoreEdit:SetText(name)
	ignoreEdit:SetFocus()
	ignoreEdit:HighlightText(0, -1)
	return true
end

-- Blizzard SetItemRef: Shift+click player while Add Ignore / Add Friend is open
-- fills that dialog. Mirror that for our soft-ignore box when the Ignore tab is up.
-- Use hooksecurefunc (do not replace SetItemRef — that taints the combat log).
local softIgnoreLinkHooked = false
function CF.EnsureSoftIgnoreLinkHook()
	if softIgnoreLinkHooked or type(hooksecurefunc) ~= "function" then
		return softIgnoreLinkHooked
	end
	softIgnoreLinkHooked = true
	hooksecurefunc("SetItemRef", function(link)
		if type(IsShiftKeyDown) ~= "function" or not IsShiftKeyDown() then return end
		if not CF.IgnoreEditorIsOpen() then return end
		local name = string.match(tostring(link or ""), "^player:([^:]+)")
		if not name or name == "" then return end
		CF.IgnoreEditorSetName(name)
	end)
	return true
end

function CF.IgnoreEditorMount(host)
	if not host then return end
	EnsureIgnoreFrame()
	ignoreHost = host
	local hw = host:GetWidth() or 0
	if hw >= 80 then ignoreHostWidth = hw end
	host:EnableMouse(false)
	ignoreFrame:SetParent(host)
	ignoreFrame:ClearAllPoints()
	ignoreFrame:SetAllPoints(host)
	ignoreFrame:Show()
	CF.IgnoreEditorRefresh()
end

function CF.IgnoreEditorUnmount()
	ignoreHost = nil
	ignoreHostWidth = nil
	if not ignoreFrame then return end
	if ignoreEdit then ignoreEdit:ClearFocus() end
	ignoreFrame:Hide()
	ignoreFrame:SetParent(UIParent)
	ignoreFrame:ClearAllPoints()
end

function CF.IgnoreEditorRefresh()
	if not ignoreFrame or not ignoreHost or not ignoreFrame:IsShown() then return end
	-- Use the width captured when the page was built. Reading GetWidth() here
	-- follows the list contents, so the name box changed size on every remove.
	local w = ignoreHostWidth
	if not w or w < 80 then
		w = ignoreHost:GetWidth() or 360
		if w >= 80 then ignoreHostWidth = w end
	end
	local oldFull = math.max(80, w - IGNORE_ADD_W - IGNORE_ADD_GAP)
	local editW = math.max(80, math.floor(oldFull * 0.35 + 0.5))
	if ignoreEdit then
		ignoreEdit:ClearAllPoints()
		ignoreEdit:SetPoint("TOPLEFT", 0, 0)
		ignoreEdit:SetWidth(editW)
	end
	if ignoreAdd then
		ignoreAdd:ClearAllPoints()
		ignoreAdd:SetPoint("LEFT", ignoreEdit, "RIGHT", IGNORE_ADD_GAP, 0)
	end

	local scrollReserve = (ignoreBar and ignoreBar:IsShown()) and (IGNORE_BAR_W + IGNORE_BAR_GAP) or 0
	local listW = math.max(120, w - scrollReserve - 4)
	ignoreList:SetWidth(listW)

	local names = CF.GetSoftIgnoreList() or {}
	local i
	for i = 1, math.max(#names, #ignoreRowPool) do
		local row = AcquireIgnoreRow(i)
		local name = names[i]
		if name then
			row._name = name
			row.name:SetText(name)
			local tw = row.name:GetStringWidth() or 0
			if tw < 1 then tw = 7 * #name end
			row.name:SetWidth(tw + 4)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -((i - 1) * IGNORE_ROW_H))
			row:SetWidth(tw + IGNORE_REMOVE_W + 18)
			row:Show()
		else
			row._name = nil
			row:Hide()
		end
	end
	ignoreList:SetHeight(math.max(1, #names * IGNORE_ROW_H))
	if ignoreScroll.UpdateScrollChildRect then
		ignoreScroll:UpdateScrollChildRect()
	end
	UpdateIgnoreScrollBar()
	scrollReserve = (ignoreBar and ignoreBar:IsShown()) and (IGNORE_BAR_W + IGNORE_BAR_GAP) or 0
	listW = math.max(120, w - scrollReserve - 4)
	ignoreList:SetWidth(listW)
end

---------------------------------------------------------------------------
-- Stats tab (This Session + All Time)
---------------------------------------------------------------------------
local statsFrame, statsHost, statsHostWidth
local statsSections = {}
local STAT_CHIP_BACKDROP = {
	bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 8,
	insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

local function PaintStatChip(btn, on)
	if on then
		btn:SetBackdropColor(0.12, 0.42, 0.16, 0.95)
		btn:SetBackdropBorderColor(0.45, 0.85, 0.45, 1)
		btn.label:SetTextColor(1, 1, 1)
	else
		btn:SetBackdropColor(0.28, 0.28, 0.28, 0.9)
		btn:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
		btn.label:SetTextColor(0.78, 0.78, 0.78)
	end
end

-- Values are left-anchored at a fixed X and given width so digits grow right
-- (9 -> 99 -> 999) instead of shifting left or sitting flush after short labels.
local STAT_LABEL_W = 120
local STAT_HDR_LABEL_W = 64
local STAT_VALUE_GAP = 10
local STAT_VALUE_W = 80
local STAT_INDENT = 14
local STAT_BTN_INDENT = 28
local STAT_CHIP_MAX_W = 120
local STAT_CHIP_COUNT_GAP = 8

local function AcquireCatRow(sec, i)
	local row = sec.catRows[i]
	if row then return row end
	row = CreateFrame("Frame", nil, sec)
	row:SetHeight(18)
	row.label = T.Text(row, 11, C.dim)
	row.label:SetPoint("LEFT", 0, 0)
	row.label:SetJustifyH("LEFT")
	row.label:SetWidth(STAT_LABEL_W)
	row.value = T.Text(row, 11, C.text)
	row.value:SetJustifyH("LEFT")
	row.value:SetWidth(STAT_VALUE_W)
	-- Fixed column (not after text length) so every row starts at the same X.
	row.value:SetPoint("LEFT", row, "LEFT", STAT_LABEL_W + STAT_VALUE_GAP, 0)
	sec.catRows[i] = row
	return row
end

local function AcquireBtnRow(sec, i)
	local row = sec.btnRows[i]
	if row then return row end
	row = CreateFrame("Frame", nil, sec)
	row:SetHeight(22)
	row.chip = CreateFrame("Button", nil, row)
	row.chip:EnableMouse(false)
	row.chip:SetHeight(20)
	row.chip:SetBackdrop(STAT_CHIP_BACKDROP)
	row.chip.label = row.chip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.chip.label:SetPoint("CENTER", 0, 0)
	row.chip:SetPoint("LEFT", 0, 0)
	row.count = T.Text(row, 12, C.text)
	row.count:SetJustifyH("LEFT")
	row.count:SetWidth(STAT_VALUE_W)
	sec.btnRows[i] = row
	return row
end

local function EnsureStatsSection(index)
	local sec = statsSections[index]
	if sec then return sec end
	sec = CreateFrame("Frame", nil, statsFrame)
	sec.title = T.Text(sec, 13, C.text)
	sec.title:SetPoint("TOPLEFT", 0, 0)
	sec.totalLabel = T.Text(sec, 11, C.dim)
	sec.totalLabel:SetPoint("TOPLEFT", 0, -22)
	sec.totalLabel:SetJustifyH("LEFT")
	sec.totalLabel:SetWidth(STAT_HDR_LABEL_W)
	sec.totalLabel:SetText("Hidden")
	sec.totalValue = T.Text(sec, 16, C.text)
	sec.totalValue:SetJustifyH("LEFT")
	sec.totalValue:SetWidth(STAT_VALUE_W)
	sec.totalValue:SetPoint("TOPLEFT", STAT_HDR_LABEL_W + STAT_VALUE_GAP, -20)
	sec.btnHeader = T.Text(sec, 11, C.dim)
	sec.btnHeader:SetJustifyH("LEFT")
	sec.btnHeader:SetWidth(STAT_HDR_LABEL_W)
	sec.btnHeader:SetText("Buttons")
	sec.btnTotal = T.Text(sec, 16, C.text)
	sec.btnTotal:SetJustifyH("LEFT")
	sec.btnTotal:SetWidth(STAT_VALUE_W)
	sec.emptyHint = T.Text(sec, 11, C.dim)
	sec.emptyHint:SetText("No button hits yet.")
	sec.catRows = {}
	sec.btnRows = {}
	statsSections[index] = sec
	return sec
end

local function ChipWidthForName(name)
	name = tostring(name or "")
	-- Approximate; refined after SetText when the fontstring exists.
	local guess = (#name * 7) + 16
	if guess < 28 then guess = 28 elseif guess > STAT_CHIP_MAX_W then guess = STAT_CHIP_MAX_W end
	return guess
end

local function LayoutStatsSection(sec, yTop, width, title, bucket)
	sec:ClearAllPoints()
	sec:SetPoint("TOPLEFT", statsFrame, "TOPLEFT", 0, -yTop)
	sec:SetWidth(width)
	sec:Show()
	sec.title:SetText(title)
	sec.totalValue:SetText(tostring((bucket and bucket.total) or 0))

	local y = 46
	local cats = CF.STAT_CATEGORIES or {}
	local i
	local catRowW = STAT_LABEL_W + STAT_VALUE_GAP + STAT_VALUE_W
	for i = 1, math.max(#cats, #sec.catRows) do
		local cat = cats[i]
		local row = AcquireCatRow(sec, i)
		if cat then
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", STAT_INDENT, -y)
			row:SetWidth(catRowW)
			row.label:SetText(cat.label)
			row.value:ClearAllPoints()
			row.value:SetPoint("LEFT", row, "LEFT", STAT_LABEL_W + STAT_VALUE_GAP, 0)
			row.value:SetJustifyH("LEFT")
			row.value:SetWidth(STAT_VALUE_W)
			row.value:SetText(tostring((bucket and bucket[cat.key]) or 0))
			row:Show()
			y = y + 17
		else
			row:Hide()
		end
	end

	local brows = CF.StatsButtonRows and CF.StatsButtonRows(bucket) or {}
	local btnTotal = 0
	local maxChipW = 28
	for i = 1, #brows do
		btnTotal = btnTotal + (brows[i].count or 0)
	end

	y = y + 10
	sec.btnHeader:ClearAllPoints()
	sec.btnHeader:SetPoint("TOPLEFT", 0, -y)
	sec.btnHeader:Show()
	sec.btnTotal:ClearAllPoints()
	sec.btnTotal:SetPoint("TOPLEFT", STAT_HDR_LABEL_W + STAT_VALUE_GAP, -y + 2)
	sec.btnTotal:SetText(tostring(btnTotal))
	sec.btnTotal:Show()
	y = y + 22

	-- First pass: measure chip widths so counts share one left edge and grow right.
	for i = 1, #brows do
		local row = AcquireBtnRow(sec, i)
		local info = brows[i]
		row.chip.label:SetText(info.name)
		local tw = row.chip.label:GetStringWidth() or 0
		local guess = ChipWidthForName(info.name)
		if tw < guess then tw = guess end
		if tw < 28 then tw = 28 elseif tw > STAT_CHIP_MAX_W then tw = STAT_CHIP_MAX_W end
		row.chip:SetWidth(tw)
		if tw > maxChipW then maxChipW = tw end
	end
	local countX = maxChipW + STAT_CHIP_COUNT_GAP
	local btnRowW = countX + STAT_VALUE_W

	for i = 1, math.max(#brows, #sec.btnRows) do
		local info = brows[i]
		local row = AcquireBtnRow(sec, i)
		if info then
			PaintStatChip(row.chip, info.on and not info.retired)
			row.count:ClearAllPoints()
			row.count:SetPoint("LEFT", row, "LEFT", countX, 0)
			row.count:SetJustifyH("LEFT")
			row.count:SetWidth(STAT_VALUE_W)
			row.count:SetText(tostring(info.count or 0))
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", STAT_BTN_INDENT, -y)
			row:SetWidth(btnRowW)
			row:Show()
			y = y + 24
		else
			row:Hide()
		end
	end
	if #brows == 0 then
		sec.emptyHint:ClearAllPoints()
		sec.emptyHint:SetPoint("TOPLEFT", STAT_BTN_INDENT, -y)
		sec.emptyHint:Show()
		y = y + 18
	else
		sec.emptyHint:Hide()
	end

	sec:SetHeight(math.max(1, y))
	return yTop + y + 18
end

local function EnsureStatsFrame()
	if statsFrame then return end
	statsFrame = CreateFrame("Frame", "MLO_ChatFilterStatsEditor", UIParent)
	statsFrame:Hide()
	statsFrame:EnableMouse(false)
end

local statsRefreshTimer
local STATS_REFRESH_SEC = 5

local function StopStatsAutoRefresh()
	if statsRefreshTimer then
		statsRefreshTimer:Cancel()
		statsRefreshTimer = nil
	end
end

local function StartStatsAutoRefresh()
	StopStatsAutoRefresh()
	if not ns.Timers or not ns.Timers.New then return end
	local owner = (CF.Plugin and CF.Plugin()) or ns.MLO or CF
	statsRefreshTimer = ns.Timers.New(owner, STATS_REFRESH_SEC, function()
		if not statsFrame or not statsHost or not statsFrame:IsShown() then
			StopStatsAutoRefresh()
			return
		end
		CF.StatsEditorRefresh()
	end, true)
end

function CF.StatsEditorMount(host)
	if not host then return end
	EnsureStatsFrame()
	statsHost = host
	local hw = host:GetWidth() or 0
	if hw >= 80 then statsHostWidth = hw end
	host:EnableMouse(false)
	statsFrame:SetParent(host)
	statsFrame:ClearAllPoints()
	statsFrame:SetAllPoints(host)
	statsFrame:Show()
	CF.StatsEditorRefresh()
	StartStatsAutoRefresh()
end

function CF.StatsEditorUnmount()
	StopStatsAutoRefresh()
	statsHost = nil
	statsHostWidth = nil
	if not statsFrame then return end
	statsFrame:Hide()
	statsFrame:SetParent(UIParent)
	statsFrame:ClearAllPoints()
end

function CF.StatsEditorRefresh()
	if not statsFrame or not statsHost or not statsFrame:IsShown() then return end
	local w = statsHostWidth
	if not w or w < 80 then
		w = statsHost:GetWidth() or 360
		if w >= 80 then statsHostWidth = w end
	end
	statsFrame:SetWidth(w)

	local y = 0
	local session = EnsureStatsSection(1)
	y = LayoutStatsSection(session, y, w, "This Session", CF.GetStats and CF.GetStats() or nil)

	local life = EnsureStatsSection(2)
	LayoutStatsSection(life, y, w, "All Time", CF.GetLifetimeStats and CF.GetLifetimeStats() or nil)
end

