-- MLO - ui/Autocomplete.lua: spell name/id suggestions for edit boxes
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local T = ns.Theme

local A = {}
ns.Autocomplete = A

local C = T.colors
local MAX_ROWS = 6
local ROW_H = 18
local ICON_GAP = 4
local HIDE_DELAY = 0.4
local FOCUS_BG = { 32 / 255, 32 / 255, 32 / 255, 1 }
local FOCUS_BORDER = { 35 / 255, 35 / 255, 35 / 255, 1 }
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local attached = {}
local PlacePanel
local SetArrowCapture
local OnKey

local function Now()
	if type(GetTime) == "function" then return GetTime() end
	return 0
end

local function MouseOver(frame)
	if not frame then return false end
	if frame.IsMouseOver then
		local ok, over = pcall(frame.IsMouseOver, frame)
		if ok and over then return true end
	end
	return false
end

local function AlnumCount(text)
	if type(text) ~= "string" then return 0 end
	local _, n = string.gsub(text, "%w", "")
	return n or 0
end

local function Search(query)
	local db = ns.SpellDB
	if not db or type(db.search) ~= "function" then return {} end
	local ok, results = pcall(db.search, query)
	if not ok or type(results) ~= "table" then return {} end
	return results
end

local function ResultName(entry)
	local db = ns.SpellDB
	if type(entry) ~= "table" then return "" end
	if db and entry[db.NAME] then return tostring(entry[db.NAME]) end
	return tostring(entry[2] or "")
end

local function ResultId(entry)
	local db = ns.SpellDB
	if type(entry) ~= "table" then return "" end
	if db and entry[db.ID] then return tostring(entry[db.ID]) end
	return tostring(entry[1] or "")
end

local function StripRank(name)
	if type(name) ~= "string" then return "" end
	return (name:gsub("%s*%([Rr]ank %d+%)%s*$", ""))
end

function A.PrepareResults(results, opts)
	if type(results) ~= "table" then return {} end
	if not opts or not opts.distinct then return results end
	local db = ns.SpellDB
	local out, map = {}, {}
	local i
	for i = 1, #results do
		local entry = results[i]
		local name = ResultName(entry)
		local base = StripRank(name)
		local key = base:lower()
		local rec = map[key]
		if rec then
			if entry.ids then
				rec.ids = rec.ids .. "|" .. tostring(entry.ids)
			else
				rec.ids = rec.ids .. "|" .. ResultId(entry)
			end
		else
			local id = (db and entry[db.ID]) or entry[1]
			rec = {
				id,
				base,
				entry[db and db.DUR or 3],
				entry[db and db.DEB or 4],
				entry[db and db.EFF or 5],
				ids = entry.ids or tostring(id or ""),
			}
			map[key] = rec
			out[#out + 1] = rec
		end
	end
	return out
end

local function ResultHint(state, entry)
	if state.opts and state.opts.distinct then
		return ""
	end
	return ResultId(entry)
end

local function SpellIcon(entry)
	local id = tonumber(ResultId(entry))
	local name = ResultName(entry)
	if type(GetSpellInfo) == "function" then
		local icon
		if id then
			local _
			_, _, icon = GetSpellInfo(id)
		end
		if (type(icon) ~= "string" or icon == "") and name ~= "" then
			local _
			_, _, icon = GetSpellInfo(name)
		end
		if type(icon) == "string" and icon ~= "" then return icon end
	end
	return FALLBACK_ICON
end

-- Textures cannot be destroyed in 3.3.5. Clear the pooled icon so the client can drop it.
local function ClearIcon(row)
	if not row or not row.icon then return end
	row.icon:SetTexture(nil)
	row.icon:Hide()
end

local function ReleaseIcons(state)
	if not state or not state.rows then return end
	local i
	for i = 1, MAX_ROWS do ClearIcon(state.rows[i]) end
end

local function CloseState(state)
	if not state then return end
	state.hideAt = nil
	state.hoveredAfterUpdate = false
	state.sel = 0
	state.keyNav = false
	ReleaseIcons(state)
	if state.panel then state.panel:Hide() end
	if SetArrowCapture then SetArrowCapture(state, false) end
end

local function ApplyRow(state, index)
	local row = state.rows[index]
	if not row then return end
	if index == state.sel then
		row:SetBackdropColor(FOCUS_BG[1], FOCUS_BG[2], FOCUS_BG[3], 1)
		if row.SetBackdropBorderColor then
			row:SetBackdropBorderColor(FOCUS_BORDER[1], FOCUS_BORDER[2], FOCUS_BORDER[3], 1)
		end
		if row.name and row.name.SetTextColor then row.name:SetTextColor(1, 1, 1) end
		if row.mark then row.mark:Show() end
	else
		row:SetBackdropColor(C.panel[1], C.panel[2], C.panel[3], 1)
		if row.SetBackdropBorderColor then
			row:SetBackdropBorderColor(C.panel[1], C.panel[2], C.panel[3], 1)
		end
		if row.name and row.name.SetTextColor then
			row.name:SetTextColor(C.text[1], C.text[2], C.text[3])
		end
		if row.mark then row.mark:Hide() end
	end
end

local function HighlightSel(state)
	local n = #state.results
	if n > MAX_ROWS then n = MAX_ROWS end
	local i
	for i = 1, n do ApplyRow(state, i) end
end

local function SelectIndex(state, index)
	local entry = state.results[index]
	if not entry then return end
	local name = ResultName(entry)
	local id = ResultId(entry)
	local value = name
	if state.opts and state.opts.value == "id" then
		value = id
	elseif state.opts and type(state.opts.format) == "function" then
		value = state.opts.format(entry) or name
	end
	state.edit:SetText(value or "")
	state.lastText = tostring(value or "")
	if state.edit.SetCursorPosition then
		state.edit:SetCursorPosition(#tostring(value or ""))
	end
	CloseState(state)
	if state.opts and type(state.opts.onSelect) == "function" then
		pcall(state.opts.onSelect, entry, name, tonumber(id) or id)
	end
end

local function RefreshRows(state)
	local n = #state.results
	if n > MAX_ROWS then n = MAX_ROWS end
	ReleaseIcons(state)
	local nameLeft = 4 + ROW_H + ICON_GAP
	local i
	for i = 1, MAX_ROWS do
		local row = state.rows[i]
		local entry = state.results[i]
		if i <= n and entry then
			local hint = ResultHint(state, entry)
			row.name:SetText(ResultName(entry))
			row.id:SetText(hint)
			if row.icon then
				row.icon:SetTexture(SpellIcon(entry))
				row.icon:Show()
			end
			if row.name.ClearAllPoints then row.name:ClearAllPoints() end
			row.name:SetPoint("LEFT", row, "LEFT", nameLeft, 0)
			row.name:SetPoint("RIGHT", row, "RIGHT", (hint ~= "") and -48 or -6, 0)
			if hint == "" then row.id:Hide() else row.id:Show() end
			row:Show()
			ApplyRow(state, i)
		else
			row:Hide()
		end
	end
	if n <= 0 then
		state.panel:Hide()
		if SetArrowCapture then SetArrowCapture(state, false) end
		return
	end
	state.panel:SetHeight(n * ROW_H + 4)
	PlacePanel(state)
	state.panel:Show()
	if SetArrowCapture then SetArrowCapture(state, true) end
	HighlightSel(state)
end

local function UpdateResults(state)
	local text = state.edit:GetText() or ""
	state.lastText = text
	if AlnumCount(text) < 3 then
		state.results = {}
		CloseState(state)
		return
	end
	state.results = A.PrepareResults(Search(text), state.opts)
	state.sel = (#state.results > 0) and 1 or 0
	state.hoveredAfterUpdate = false
	state.hideAt = nil
	RefreshRows(state)
end

local function MaybeHide(state)
	if not state.panel or not state.panel:IsShown() then return end
	if MouseOver(state.panel) then
		state.hideAt = nil
		return
	end
	if state.edit.HasFocus and state.edit:HasFocus() then
		if state.hoveredAfterUpdate and not state.hideAt then
			state.hideAt = Now() + HIDE_DELAY
		end
		return
	end
	CloseState(state)
end

local function EnsurePanel(state)
	if state.panel then return state.panel end
	local panel = CreateFrame("Frame", nil, UIParent)
	panel:SetFrameStrata("TOOLTIP")
	panel:SetClampedToScreen(true)
	panel:EnableMouse(true)
	T.Backdrop(panel, C.panel, C.border)
	panel:Hide()
	state.panel = panel
	state.rows = {}
	local i
	for i = 1, MAX_ROWS do
		local row = CreateFrame("Button", nil, panel)
		row:SetHeight(ROW_H)
		row:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, -2 - (i - 1) * ROW_H)
		row:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -2, -2 - (i - 1) * ROW_H)
		T.Backdrop(row, C.panel, C.panel)
		row.mark = row:CreateTexture(nil, "ARTWORK")
		row.mark:SetTexture(T.WHITE)
		row.mark:SetWidth(3)
		row.mark:SetPoint("TOPLEFT", 1, -1)
		row.mark:SetPoint("BOTTOMLEFT", 1, 1)
		row.mark:SetVertexColor(T.accent[1], T.accent[2], T.accent[3], 1)
		row.mark:Hide()
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetWidth(ROW_H)
		row.icon:SetHeight(ROW_H)
		row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
		row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		row.icon:Hide()
		row.name = T.Text(row, 11, C.text)
		row.name:SetPoint("LEFT", row, "LEFT", 4 + ROW_H + ICON_GAP, 0)
		row.name:SetPoint("RIGHT", row, "RIGHT", -48, 0)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.id = T.Text(row, 11, C.dim)
		row.id:SetPoint("RIGHT", row, "RIGHT", -6, 0)
		row.id:SetJustifyH("RIGHT")
		row.id:SetWordWrap(false)
		local index = i
		row:SetScript("OnEnter", function()
			state.hoveredAfterUpdate = true
			state.hideAt = nil
			if state.keyNav then return end
			state.sel = index
			HighlightSel(state)
		end)
		row:SetScript("OnLeave", function()
			if state.hoveredAfterUpdate then
				state.hideAt = Now() + HIDE_DELAY
			end
		end)
		row:SetScript("OnClick", function()
			SelectIndex(state, index)
		end)
		row:Hide()
		state.rows[i] = row
	end
	panel:SetScript("OnEnter", function()
		state.hoveredAfterUpdate = true
		state.hideAt = nil
	end)
	panel:SetScript("OnLeave", function()
		if state.hoveredAfterUpdate then
			state.hideAt = Now() + HIDE_DELAY
		end
	end)
	panel:SetScript("OnUpdate", function()
		if not panel:IsShown() then return end
		if state.hideAt and Now() >= state.hideAt and not MouseOver(panel) then
			CloseState(state)
			return
		end
		if state.edit.HasFocus and not state.edit:HasFocus() and not MouseOver(panel) then
			CloseState(state)
		end
	end)
	return panel
end

PlacePanel = function(state)
	local panel = EnsurePanel(state)
	local edit = state.edit
	panel:ClearAllPoints()
	local placed = false
	if edit.GetLeft and edit.GetBottom then
		local left, bottom = edit:GetLeft(), edit:GetBottom()
		if left and bottom then
			local es = (edit.GetEffectiveScale and edit:GetEffectiveScale()) or 1
			local us = (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
			if us == 0 then us = 1 end
			panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (left * es) / us, ((bottom * es) / us) - 2)
			placed = true
		end
	end
	if not placed then
		panel:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 0, -2)
	end
	panel:SetWidth(math.max((edit.GetWidth and edit:GetWidth()) or 180, 180))
	if panel.SetFrameStrata then panel:SetFrameStrata("TOOLTIP") end
	if panel.Raise then panel:Raise() end
end

local function MoveSel(state, dir)
	local n = #state.results
	if n > MAX_ROWS then n = MAX_ROWS end
	if n <= 0 then return end
	local sel = (state.sel or 1) + dir
	if sel < 1 then sel = n end
	if sel > n then sel = 1 end
	state.sel = sel
	state.keyNav = true
	HighlightSel(state)
end

local function NormKey(key)
	if type(key) ~= "string" then return "" end
	return string.upper(key)
end

local function NudgeCursor(edit, key)
	if not edit or not edit.GetCursorPosition or not edit.SetCursorPosition then return end
	local pos = edit:GetCursorPosition() or 0
	local len = #(edit:GetText() or "")
	if key == "LEFT" then
		pos = pos - 1
	elseif key == "RIGHT" then
		pos = pos + 1
	elseif key == "HOME" then
		pos = 0
	elseif key == "END" then
		pos = len
	else
		return
	end
	if pos < 0 then pos = 0 end
	if pos > len then pos = len end
	edit:SetCursorPosition(pos)
end

SetArrowCapture = function(state, on)
	if not state or not state.edit then return end
	local edit = state.edit
	if on then
		if state.prevAltArrow == nil and edit.GetAltArrowKeyMode then
			state.prevAltArrow = edit:GetAltArrowKeyMode() and true or false
		end
		if edit.SetAltArrowKeyMode then edit:SetAltArrowKeyMode(true) end
		local host = state.keyHost
		if host and host.EnableKeyboard then
			host:EnableKeyboard(true)
			state.hostKeysOn = true
		end
	else
		if edit.SetAltArrowKeyMode then
			edit:SetAltArrowKeyMode(state.prevAltArrow and true or false)
		end
		state.prevAltArrow = nil
		if state.hostKeysOn and state.keyHost and state.keyHost.EnableKeyboard then
			state.keyHost:EnableKeyboard(false)
		end
		state.hostKeysOn = false
	end
end

local function HandleNavKey(state, key)
	key = NormKey(key)
	if not state.panel or not state.panel:IsShown() then return false end
	if key == "UP" or key == "DOWN" then
		OnKey(state, key)
		return true
	end
	if key == "LEFT" or key == "RIGHT" or key == "HOME" or key == "END" then
		NudgeCursor(state.edit, key)
		return true
	end
	return false
end

local function ScriptSupported(frame, scriptName)
	if not frame or type(frame.HasScript) ~= "function" then return false end
	local ok, has = pcall(frame.HasScript, frame, scriptName)
	return ok and has and true or false
end

local function BindScript(frame, scriptName, makeHandler)
	if not ScriptSupported(frame, scriptName) or type(frame.SetScript) ~= "function" then
		return false
	end
	local prev
	if type(frame.GetScript) == "function" then
		local ok, script = pcall(frame.GetScript, frame, scriptName)
		if ok then prev = script end
	end
	local ok = pcall(frame.SetScript, frame, scriptName, makeHandler(prev))
	return ok and true or false
end

OnKey = function(state, key)
	if not state.panel or not state.panel:IsShown() then return false end
	local now = Now()
	if state.lastNavAt and (now - state.lastNavAt) < 0.05 and state.lastNavKey == key then
		return true
	end
	state.lastNavAt = now
	state.lastNavKey = key
	if key == "UP" then
		MoveSel(state, -1)
		return true
	end
	if key == "DOWN" then
		MoveSel(state, 1)
		return true
	end
	if key == "ENTER" then
		if state.sel and state.sel > 0 then
			SelectIndex(state, state.sel)
			return true
		end
	end
	if key == "ESCAPE" then
		CloseState(state)
		return true
	end
	return false
end

function A.AttachAutocomplete(editBox, opts)
	if not editBox or type(editBox.GetText) ~= "function" then return nil end
	if attached[editBox] then return attached[editBox] end
	local state = {
		edit = editBox,
		opts = opts or {},
		results = {},
		sel = 0,
		hoveredAfterUpdate = false,
		upHeld = false,
		downHeld = false,
		lastText = editBox:GetText() or "",
	}
	attached[editBox] = state
	EnsurePanel(state)

	local prevChanged = editBox.GetScript and editBox:GetScript("OnTextChanged")
	editBox:SetScript("OnTextChanged", function(self, userInput)
		if prevChanged then prevChanged(self, userInput) end
		if userInput == false then return end
		PlacePanel(state)
		UpdateResults(state)
	end)

	-- This client has no EditBox OnArrowPressed. While the list is open, arrows
	-- are released with SetAltArrowKeyMode and handled here or on the parent.
	local function ArrowHandler(prev)
		return function(self, key)
			if prev then prev(self, key) end
			HandleNavKey(state, key)
		end
	end
	if not BindScript(editBox, "OnArrowPressed", ArrowHandler) then
		BindScript(editBox, "OnKeyDown", ArrowHandler)
	end
	if editBox.EnableKeyboard then editBox:EnableKeyboard(true) end

	local host = editBox.GetParent and editBox:GetParent()
	if host and host ~= UIParent then
		state.keyHost = host
		local prevHostKey = host.GetScript and host:GetScript("OnKeyDown")
		host:SetScript("OnKeyDown", function(self, key)
			if prevHostKey then prevHostKey(self, key) end
			if state.edit and state.edit.HasFocus and state.edit:HasFocus() then
				HandleNavKey(state, key)
			end
		end)
	end

	local prevEscape = editBox.GetScript and editBox:GetScript("OnEscapePressed")
	editBox:SetScript("OnEscapePressed", function(self)
		if state.panel and state.panel:IsShown() then
			CloseState(state)
			return
		end
		if prevEscape then prevEscape(self) end
	end)

	local prevEnter = editBox.GetScript and editBox:GetScript("OnEnterPressed")
	editBox:SetScript("OnEnterPressed", function(self)
		if state.panel and state.panel:IsShown() and state.sel and state.sel > 0 then
			SelectIndex(state, state.sel)
			return
		end
		if prevEnter then prevEnter(self) end
	end)

	local prevGained = editBox.GetScript and editBox:GetScript("OnEditFocusGained")
	editBox:SetScript("OnEditFocusGained", function(self)
		if prevGained then prevGained(self) end
		PlacePanel(state)
		UpdateResults(state)
	end)

	local prevLost = editBox.GetScript and editBox:GetScript("OnEditFocusLost")
	editBox:SetScript("OnEditFocusLost", function(self)
		if prevLost then prevLost(self) end
		if not MouseOver(state.panel) then
			CloseState(state)
		end
	end)

	-- Poll from UIParent so typing and arrows still work if EditBox child OnUpdate is skipped.
	if not A._watch then
		local watch = CreateFrame("Frame", nil, UIParent)
		watch:SetScript("OnUpdate", function()
			for _, st in pairs(attached) do
				local edit = st.edit
				local focused = edit and edit.HasFocus and edit:HasFocus()
				if focused then
					local text = edit:GetText() or ""
					if text ~= st.lastText then
						PlacePanel(st)
						UpdateResults(st)
					end
				end
				if not st.panel or not st.panel:IsShown() then
					st.upHeld, st.downHeld = false, false
				elseif type(IsKeyDown) == "function" and focused then
					local up = IsKeyDown("UP")
					local down = IsKeyDown("DOWN")
					if up and not st.upHeld then HandleNavKey(st, "UP") end
					if down and not st.downHeld then HandleNavKey(st, "DOWN") end
					st.upHeld = up and true or false
					st.downHeld = down and true or false
				end
				if st.keyNav and st.cursorX then
					local x, y = GetCursorPosition()
					if x ~= st.cursorX or y ~= st.cursorY then
						st.keyNav = false
					end
				end
				if focused and st.panel and st.panel:IsShown() and GetCursorPosition then
					st.cursorX, st.cursorY = GetCursorPosition()
				end
			end
		end)
		A._watch = watch
	end
	state.keys = A._watch
	return state
end

function A.MouseOverPanel(editBox)
	local state = editBox and attached[editBox]
	return state and MouseOver(state.panel) or false
end
