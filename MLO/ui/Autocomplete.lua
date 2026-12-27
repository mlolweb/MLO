-- MLO - ui/Autocomplete.lua: spell name/id suggestions for edit boxes
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local T = ns.Theme

local A = {}
ns.Autocomplete = A

local C = T.colors
local MAX_ROWS = 6
local ROW_H = 18
local HIDE_DELAY = 0.4
local attached = {}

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

local function CloseState(state)
	if not state then return end
	state.hideAt = nil
	state.hoveredAfterUpdate = false
	state.sel = 0
	if state.panel then state.panel:Hide() end
end

local function ApplyRow(state, index)
	local row = state.rows[index]
	if not row then return end
	if index == state.sel then
		row:SetBackdropColor(C.widgetHover[1], C.widgetHover[2], C.widgetHover[3], 1)
	else
		row:SetBackdropColor(C.panel[1], C.panel[2], C.panel[3], 1)
	end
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
	local i
	for i = 1, MAX_ROWS do
		local row = state.rows[i]
		local entry = state.results[i]
		if i <= n and entry then
			row.name:SetText(ResultName(entry))
			row.id:SetText(ResultId(entry))
			row:Show()
			ApplyRow(state, i)
		else
			row:Hide()
		end
	end
	if n <= 0 then
		state.panel:Hide()
		return
	end
	state.panel:SetHeight(n * ROW_H + 4)
	state.panel:Show()
end

local function UpdateResults(state)
	local text = state.edit:GetText() or ""
	if AlnumCount(text) < 3 then
		state.results = {}
		CloseState(state)
		return
	end
	state.results = Search(text)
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
		row.name = T.Text(row, 11, C.text)
		row.name:SetPoint("LEFT", row, "LEFT", 6, 0)
		row.name:SetPoint("RIGHT", row, "RIGHT", -48, 0)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.id = T.Text(row, 11, C.dim)
		row.id:SetPoint("RIGHT", row, "RIGHT", -6, 0)
		row.id:SetJustifyH("RIGHT")
		row.id:SetWordWrap(false)
		row:SetScript("OnEnter", function()
			state.hoveredAfterUpdate = true
			state.hideAt = nil
			state.sel = i
			ApplyRow(state, i)
		end)
		row:SetScript("OnLeave", function()
			if state.hoveredAfterUpdate then
				state.hideAt = Now() + HIDE_DELAY
			end
		end)
		row:SetScript("OnClick", function()
			SelectIndex(state, i)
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

local function PlacePanel(state)
	local panel = EnsurePanel(state)
	panel:ClearAllPoints()
	panel:SetPoint("TOPLEFT", state.edit, "BOTTOMLEFT", 0, -2)
	panel:SetWidth(math.max(state.edit:GetWidth() or 180, 180))
end

local function MoveSel(state, dir)
	local n = #state.results
	if n > MAX_ROWS then n = MAX_ROWS end
	if n <= 0 then return end
	local sel = (state.sel or 1) + dir
	if sel < 1 then sel = n end
	if sel > n then sel = 1 end
	state.sel = sel
	local i
	for i = 1, n do ApplyRow(state, i) end
end

local function OnKey(state, key)
	if not state.panel or not state.panel:IsShown() then return false end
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

	local prevLost = editBox.GetScript and editBox:GetScript("OnEditFocusLost")
	editBox:SetScript("OnEditFocusLost", function(self)
		if prevLost then prevLost(self) end
		if not MouseOver(state.panel) then
			CloseState(state)
		end
	end)

	-- 3.3.5 EditBox has no reliable OnKeyDown; poll arrows while the list is open.
	local keys = CreateFrame("Frame", nil, editBox)
	keys:SetScript("OnUpdate", function()
		if not state.panel or not state.panel:IsShown() then
			state.upHeld, state.downHeld = false, false
			return
		end
		if type(IsKeyDown) ~= "function" then return end
		local up = IsKeyDown("UP")
		local down = IsKeyDown("DOWN")
		if up and not state.upHeld then OnKey(state, "UP") end
		if down and not state.downHeld then OnKey(state, "DOWN") end
		state.upHeld = up and true or false
		state.downHeld = down and true or false
	end)
	state.keys = keys
	return state
end
