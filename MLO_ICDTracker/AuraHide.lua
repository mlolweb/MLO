-- MLO - Cooldowns / AuraHide.lua: names that never show aura cooldown text
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ICD = ns.ICDTracker or {}
ns.ICDTracker = ICD

local T = ns.Theme
local C = T.colors
local floor, max = math.floor, math.max
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local GameTooltip = _G.GameTooltip
local PlaySound = _G.PlaySound

local Hide = {}
ICD.AuraHide = Hide

local root, list, scrollBar, emptyText, statusText
local spellEdit, acState
local rows = {}
local ROW_H, MAX_ROWS = 26, 7
local ICON_SZ = 18
local built = false
local HINT = "Enter a buff or debuff name, or a spell id."
local unknownTimer

local function CT()
	return ICD.CooldownText
end

local function CancelUnknownTimer()
	if unknownTimer and unknownTimer.Cancel then unknownTimer:Cancel() end
	unknownTimer = nil
end

local function SetStatus(msg, isError)
	if not statusText then return end
	CancelUnknownTimer()
	if not msg or msg == "" then
		statusText:Show()
		statusText:SetText(HINT)
		statusText:SetTextColor(unpack(C.dim))
		return
	end
	statusText:Show()
	statusText:SetText(msg)
	if isError then
		statusText:SetTextColor(unpack(C.danger))
	else
		statusText:SetTextColor(unpack(C.dim))
	end
end

local function ShowUnknown(raw)
	if not statusText then return end
	CancelUnknownTimer()
	statusText:Show()
	statusText:SetText("Unknown spell: " .. tostring(raw or ""))
	statusText:SetTextColor(unpack(C.danger))
	if ns.Timers and ns.Timers.New then
		unknownTimer = ns.Timers.New(Hide, 3, function()
			unknownTimer = nil
			SetStatus(nil, false)
		end)
	end
end

local function ShowTip(owner, rec)
	if not GameTooltip or not rec then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:ClearLines()
	if rec.id then
		GameTooltip:SetHyperlink("spell:" .. tostring(rec.id))
	else
		GameTooltip:SetText(rec.name or "")
	end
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

local function SpellNameForHide(name, id)
	id = tonumber(id)
	if id and _G.GetSpellInfo then
		local n = _G.GetSpellInfo(id)
		if type(n) == "string" and n ~= "" then return n end
	end
	if type(name) ~= "string" then return "" end
	return (name:gsub("%s*%([Rr]ank %d+%)%s*$", ""))
end

local function TryAdd()
	local api = CT()
	if not api or not spellEdit then return end
	local raw = spellEdit:GetText() or ""
	local ok, err = api.AddHide(raw)
	if not ok then
		if type(err) == "string" and err:find("^Unknown spell:") then
			ShowUnknown((raw:gsub("^%s+", ""):gsub("%s+$", "")))
		else
			SetStatus(err, true)
		end
		return
	end
	spellEdit:SetText("")
	spellEdit:ClearFocus()
	SetStatus(nil, false)
	Hide.Refresh()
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
		local api = CT()
		if not row.listIndex or not api then return end
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		api.RemoveHide(row.listIndex)
		SetStatus(nil, false)
		Hide.Refresh()
	end)

	row.hit = CreateFrame("Button", nil, row)
	row.hit:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.hit:SetPoint("RIGHT", row.removeBtn, "LEFT", -6, 0)
	row.hit:SetHeight(ROW_H)
	row.name = T.Text(row.hit, 12, C.text)
	row.name:SetPoint("LEFT", 0, 0)
	row.name:SetPoint("RIGHT", -2, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.hit:SetScript("OnEnter", function(self) ShowTip(self, row.rec) end)
	row.hit:SetScript("OnLeave", HideTip)
	row.iconBtn = CreateFrame("Button", nil, row)
	row.iconBtn:SetWidth(ICON_SZ)
	row.iconBtn:SetHeight(ICON_SZ)
	row.iconBtn:SetPoint("CENTER", row.icon, "CENTER", 0, 0)
	row.iconBtn:SetScript("OnEnter", function(self) ShowTip(self, row.rec) end)
	row.iconBtn:SetScript("OnLeave", HideTip)

	row:Hide()
	return row
end

local function SetRow(row, rec, index)
	if not rec then
		row.rec = nil
		row.listIndex = nil
		row:Hide()
		return
	end
	row.rec = rec
	row.listIndex = index
	local api = CT()
	row.icon:SetTexture(api and api.HideIcon(rec) or "Interface\\Icons\\INV_Misc_QuestionMark")
	row.name:SetText(type(rec) == "table" and (rec.name or "") or tostring(rec))
	row:Show()
end

local refreshing = false

local function RefreshList()
	if refreshing or not root or not scrollBar then return end
	refreshing = true
	local api = CT()
	local ordered = (api and api.HideList()) or {}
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
		SetRow(rows[i], ordered[offset + i], offset + i)
	end
	refreshing = false
end

local function Build()
	root = CreateFrame("Frame", nil, UIParent)
	root:Hide()

	spellEdit = MakeEdit(root, 260)
	spellEdit:SetPoint("TOPLEFT", 0, 0)
	spellEdit:SetScript("OnEnterPressed", function()
		TryAdd()
	end)
	local attach = (ns.Widgets and ns.Widgets.AttachAutocomplete)
		or (ns.Autocomplete and ns.Autocomplete.AttachAutocomplete)
	if attach then
		local okAttach, stateOrErr = pcall(attach, spellEdit, {
			distinct = true,
			format = function(entry)
				local db = ns.SpellDB
				local name, id = "", nil
				if type(entry) == "table" then
					if db and entry[db.NAME] then
						name = tostring(entry[db.NAME])
					else
						name = tostring(entry[2] or "")
					end
					if db and entry[db.ID] then
						id = entry[db.ID]
					else
						id = entry[1]
					end
				end
				return SpellNameForHide(name, id)
			end,
		})
		if okAttach then
			acState = stateOrErr
		elseif ns.Util and ns.Util.ErrorHandler then
			ns.Util.ErrorHandler(stateOrErr)
		end
	end

	local addBtn = MakeButton(root, 64, "Add")
	addBtn:SetPoint("LEFT", spellEdit, "RIGHT", 6, 0)
	addBtn:SetHeight(22)
	addBtn:SetScript("OnClick", function()
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		TryAdd()
	end)
	addBtn:SetScript("OnEnter", function(self)
		self:SetBackdropColor(unpack(C.widgetHover))
		if T.Tooltip then T.Tooltip(self, "Add", "Buff or debuff name, or spell id.") end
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
	emptyText:SetText("No names in the list.")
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

function Hide.Mount(host)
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
	spellEdit:SetWidth(max(width - 78, 120))
	root:SetParent(host)
	root:ClearAllPoints()
	root:SetAllPoints(host)
	root:Show()
	Hide.Refresh()
end

function Hide.Refresh()
	if root and root:IsShown() then RefreshList() end
end

function Hide.Unmount()
	HideTip()
	CancelUnknownTimer()
	if acState and acState.panel then acState.panel:Hide() end
	if spellEdit then spellEdit:ClearFocus() end
	if not root then return end
	root:Hide()
	root:SetParent(UIParent)
	root:ClearAllPoints()
end
