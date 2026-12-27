-- MLO - ui/Widgets.lua: pooled flat widgets (toggle, range, select, color, input, execute, header, description, linktext, custom)
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U, T = ns.MLO, ns.Util, ns.Theme

local W = {}
ns.Widgets = W

local C = T.colors
local type, pairs, ipairs, tostring, tonumber, floor, max, min, format, sort =
	type, pairs, ipairs, tostring, tonumber, math.floor, math.max, math.min, string.format, table.sort

local ROW_LABEL = 12

---------------------------------------------------------------------------
-- value access (entry.get/set override, otherwise adapter:Get/Set(key))
---------------------------------------------------------------------------
local function GetValue(w)
	local e, a = w.entry, w.adapter
	if type(e.get) == "function" then return U.Eval(e.get, a, e) end
	return a:Get(e.key)
end
local function SetValue(w, v)
	local e, a = w.entry, w.adapter
	local prev = GetValue(w)
	local ok
	if type(e.set) == "function" then ok = U.SafeCall(e.set, a, v, e)
	else ok = U.SafeCall(a.Set, a, e.key, v) end
	if ns.Renderer then ns.Renderer.OnValueSet(e, a, prev) end
	return ok
end
W.GetValue, W.SetValue = GetValue, SetValue

local function Label(e, a)
	local l = U.Eval(e.label, a)
	if l == nil then l = e.key end
	return tostring(l or "")
end

local function Hover(self)
	local e = self.entry
	if not e then return end
	local tip = U.Eval(e.desc, self.adapter)
	T.Tooltip(self, Label(e, self.adapter), tip, e.requiresReload and "Requires a UI reload" or nil)
end

local function ApplyDisabled(w, disabled)
	w.disabled = disabled and true or false
	w:SetAlpha(disabled and 0.45 or 1)
	if w.SetInteractive then w:SetInteractive(not disabled) end
end

-- Warning triangle at the end of a row. Tooltip is only on the icon.
local WARN_W = 18

local function EnsureWarn(f)
	local b = f.collision
	if b and b.icon then return b end
	b = CreateFrame("Button", nil, f)
	b:SetWidth(16)
	b:SetHeight(16)
	b:EnableMouse(true)
	b:SetFrameLevel((f:GetFrameLevel() or 1) + 6)
	b.icon = b:CreateTexture(nil, "OVERLAY")
	b.icon:SetAllPoints()
	b.icon:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
	b:SetScript("OnEnter", function(self)
		if not self.hint or self.hint == "" then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:ClearLines()
		GameTooltip:AddLine(self.hint, 1, 0.82, 0.2)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetScript("OnClick", function(self)
		if not self.hint or self.hint == "" then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:ClearLines()
		GameTooltip:AddLine(self.hint, 1, 0.82, 0.2)
		GameTooltip:Show()
	end)
	f.collision = b
	return b
end

local function ApplyCollision(f, place)
	local e = f.entry
	local text = e and U.Eval(e.collision, f.adapter) or nil
	local b = f.collision
	if type(text) ~= "string" or text == "" then
		if b then
			b.hint = nil
			b:Hide()
		end
		return 0
	end
	b = EnsureWarn(f)
	b.hint = text
	b:ClearAllPoints()
	if place == "topright" then
		b:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -1)
	else
		b:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	end
	b:Show()
	return WARN_W
end

---------------------------------------------------------------------------
-- Switch (used by toggle rows, sidebar and page header)
---------------------------------------------------------------------------
function W.CreateSwitch(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetWidth(30); b:SetHeight(16)
	T.Backdrop(b, C.widget, C.border)
	b.fill = T.Tex(b, "ARTWORK")
	b.fill:SetPoint("TOPLEFT", 1, -1); b.fill:SetPoint("BOTTOMRIGHT", -1, 1)
	b.knob = T.Tex(b, "OVERLAY", { 0.92, 0.92, 0.95, 1 })
	b.knob:SetWidth(12); b.knob:SetHeight(12)
	T.OnAccent(b, function(self, r, g, bb) self.fill:SetVertexColor(r, g, bb, 0.85) end)
	function b:SetChecked(v)
		self.checked = v and true or false
		self.knob:ClearAllPoints()
		if self.checked then
			self.knob:SetPoint("RIGHT", -2, 0); self.fill:Show()
		else
			self.knob:SetPoint("LEFT", 2, 0); self.fill:Hide()
		end
	end
	b:SetScript("OnClick", function(self)
		if self.disabled then return end
		local v = not self.checked
		self:SetChecked(v)
		PlaySound(v and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
		if self.onToggle then self.onToggle(self, v) end
	end)
	b:SetChecked(false)
	return b
end

---------------------------------------------------------------------------
-- shared dropdown popup
---------------------------------------------------------------------------
local popup
local POP_ROWS, POP_ROW_H = 10, 20
local function BuildPopup()
	local catcher = CreateFrame("Button", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("FULLSCREEN_DIALOG")
	catcher:Hide()
	popup = CreateFrame("Frame", nil, catcher)
	popup:SetFrameStrata("FULLSCREEN_DIALOG")
	popup:SetFrameLevel(catcher:GetFrameLevel() + 5)
	popup:SetClampedToScreen(true)
	popup:EnableMouse(true)
	popup:EnableMouseWheel(true)
	T.Backdrop(popup, C.panel, C.border)
	popup.catcher = catcher
	popup.rows = {}
	for i = 1, POP_ROWS do
		local r = CreateFrame("Button", nil, popup)
		r:SetHeight(POP_ROW_H)
		r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * POP_ROW_H)
		r:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * POP_ROW_H)
		r.hl = T.Tex(r, "BACKGROUND", { 1, 1, 1, 0.07 }); r.hl:SetAllPoints(); r.hl:Hide()
		r.mark = T.Tex(r, "ARTWORK"); r.mark:SetWidth(3); r.mark:SetPoint("TOPLEFT"); r.mark:SetPoint("BOTTOMLEFT")
		T.OnAccent(r, function(self, cr, cg, cb) self.mark:SetVertexColor(cr, cg, cb, 1) end)
		r.text = T.Text(r, 12); r.text:SetWordWrap(false); r.text:SetPoint("LEFT", 10, 0); r.text:SetPoint("RIGHT", -6, 0)
		r:SetScript("OnEnter", function(self) self.hl:Show() end)
		r:SetScript("OnLeave", function(self) self.hl:Hide() end)
		r:SetScript("OnClick", function(self)
			local cb, v = popup.onSelect, self.value
			W.ClosePopup()
			PlaySound("igMainMenuOptionCheckBoxOn")
			if cb then cb(v) end
		end)
		popup.rows[i] = r
	end
	catcher:SetScript("OnClick", function() W.ClosePopup() end)
	popup:SetScript("OnMouseWheel", function(self, delta)
		local n = #self.items
		local o = self.offset - delta
		if o > n - POP_ROWS then o = n - POP_ROWS end
		if o < 0 then o = 0 end
		if o ~= self.offset then self.offset = o; W.UpdatePopup() end
	end)
end

function W.UpdatePopup()
	for i = 1, POP_ROWS do
		local r = popup.rows[i]
		local item = popup.items[i + popup.offset]
		if item then
			r.value = item[1]
			r.text:SetText(item[2])
			if item[1] == popup.current then r.mark:Show(); r.text:SetTextColor(1, 1, 1) else r.mark:Hide(); r.text:SetTextColor(unpack(C.text)) end
			r:Show()
		else
			r.value = nil
			r:Hide()
		end
	end
end

function W.OpenPopup(owner, items, current, onSelect)
	if not popup then BuildPopup() end
	if popup.catcher:IsShown() and popup.owner == owner then W.ClosePopup() return end
	popup.owner, popup.items, popup.current, popup.onSelect = owner, items, current, onSelect
	popup.offset = 0
	for i, it in ipairs(items) do
		if it[1] == current and i > POP_ROWS then popup.offset = min(i - 1, #items - POP_ROWS) end
	end
	local n = min(#items, POP_ROWS)
	popup:SetScale(owner:GetEffectiveScale() / UIParent:GetEffectiveScale())
	popup:SetWidth(owner:GetWidth())
	popup:SetHeight(max(n, 1) * POP_ROW_H + 2)
	popup:ClearAllPoints()
	popup:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
	W.UpdatePopup()
	popup.catcher:Show()
end

function W.ClosePopup()
	if popup then
		popup.catcher:Hide()
		popup.owner, popup.onSelect, popup.items = nil, nil, {}
	end
end

---------------------------------------------------------------------------
-- widget types
---------------------------------------------------------------------------
local Types = {}
W.Types = Types

local function BaseRow(parent, isButton)
	local f = CreateFrame(isButton and "Button" or "Frame", nil, parent)
	f:EnableMouse(true)
	f:SetScript("OnEnter", Hover)
	f:SetScript("OnLeave", T.HideTooltip)
	return f
end

local function MakeLabel(f, size)
	local l = T.Text(f, size or ROW_LABEL)
	l:SetWordWrap(false)
	return l
end

-- toggle -------------------------------------------------------------------
Types.toggle = {
	create = function(parent)
		local f = BaseRow(parent, true)
		f:SetHeight(24)
		f.switch = W.CreateSwitch(f)
		f.switch:SetPoint("LEFT", 0, 0)
		f.switch:EnableMouse(false)
		f.label = MakeLabel(f)
		f.label:SetPoint("LEFT", f.switch, "RIGHT", 8, 0)
		f.hl = T.Tex(f, "BACKGROUND", { 1, 1, 1, 0.04 }); f.hl:SetAllPoints(); f.hl:Hide()
		f:SetScript("OnEnter", function(self) self.hl:Show(); Hover(self) end)
		f:SetScript("OnLeave", function(self) self.hl:Hide(); T.HideTooltip() end)
		f:SetScript("OnClick", function(self)
			if self.disabled then return end
			local v = not self.switch.checked
			self.switch:SetChecked(v)
			PlaySound(v and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
			SetValue(self, v)
		end)
		return f
	end,
	setup = function(f, width)
		f:SetWidth(width)
		local cw = ApplyCollision(f, "right")
		f.label:SetWidth(max(width - 40 - cw, 40))
		f.label:SetText(Label(f.entry, f.adapter))
	end,
	refresh = function(f)
		f.switch:SetChecked(GetValue(f))
		local w = f:GetWidth() or 200
		local cw = ApplyCollision(f, "right")
		if f.label then f.label:SetWidth(max(w - 40 - cw, 40)) end
	end,
}

-- range --------------------------------------------------------------------
local function Decimals(step)
	if not step or step >= 1 then return 0 end
	local s = format("%.6f", step):gsub("0+$", "")
	local d = s:match("%.(%d*)$")
	return d and #d or 0
end

local function RangeText(e, v)
	if v == nil then return "" end
	if e.isPercent then return format("%d%%", floor(v * 100 + 0.5)) end
	return format("%." .. Decimals(e.step) .. "f", v)
end

local INF_BLUE = { 0.25, 0.62, 1 }

local function RangeHi(e)
	local hi = e.max or 1
	if e.infinity then hi = hi + (e.step or 1) end
	return hi
end

local function RangeIsInfinite(e, v)
	if not e or not e.infinity then return false end
	local step = e.step or 1
	return tonumber(v) and v >= (RangeHi(e) - step * 0.5)
end

local function RangeSnap(e, v)
	local lo, hi, step = e.min or 0, RangeHi(e), e.step
	if step and step > 0 then v = lo + floor((v - lo) / step + 0.5) * step end
	v = floor(v * 10000 + 0.5) / 10000
	if v < lo then v = lo elseif v > hi then v = hi end
	return v
end
W.RangeSnap = RangeSnap

local function PaintInfinity(mark, lit)
	if not mark then return end
	if lit then
		mark:SetTextColor(INF_BLUE[1], INF_BLUE[2], INF_BLUE[3], 1)
	else
		mark:SetTextColor(unpack(C.dim))
	end
end

-- The 3.3.5 game font has no infinity glyph, so use a Windows symbol font when it is there.
local function MakeInfinity(parent)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(T.FONT, 16, "")
	local function tryFont(path)
		local ok, loaded = pcall(fs.SetFont, fs, path, 16, "")
		return ok and loaded
	end
	if not tryFont("C:\\Windows\\Fonts\\seguisym.ttf") and not tryFont("C:\\Windows\\Fonts\\segoeui.ttf") then
		fs:SetFont(T.FONT, 16, "")
	end
	fs:SetText("∞")
	fs:SetTextColor(unpack(C.dim))
	fs:Hide()
	return fs
end

local function LayoutSlider(f)
	local e = f.entry
	local s = f.slider
	s:ClearAllPoints()
	s:SetPoint("TOPLEFT", 0, -20)
	if e and e.infinity and f.inf then
		s:SetPoint("TOPRIGHT", -18, -20)
		f.inf:ClearAllPoints()
		f.inf:SetPoint("LEFT", s, "RIGHT", 4, 0)
		f.inf:Show()
	else
		s:SetPoint("TOPRIGHT", 0, -20)
		if f.inf then f.inf:Hide() end
	end
end

local function ShowRangeValue(f, v)
	local e = f.entry
	local infinite = RangeIsInfinite(e, v)
	if infinite then
		f.edit:Hide()
	else
		f.edit:Show()
		if not f.edit.hasFocus then f.edit:SetText(RangeText(e, v)) end
	end
	if f.inf then PaintInfinity(f.inf, infinite) end
end

Types.range = {
	create = function(parent)
		local f = BaseRow(parent)
		f:SetHeight(42)
		f.label = MakeLabel(f)
		f.label:SetPoint("TOPLEFT", 0, 0)
		f.edit = CreateFrame("EditBox", nil, f)
		f.edit:SetAutoFocus(false)
		f.edit:SetFont(T.FONT, 11, "")
		f.edit:SetJustifyH("RIGHT")
		f.edit:SetWidth(56); f.edit:SetHeight(16)
		f.edit:SetPoint("TOPRIGHT", 0, 1)
		f.edit:SetTextColor(unpack(C.dim))
		f.edit:SetScript("OnEscapePressed", function(self) self:ClearFocus(); Types.range.refresh(f) end)
		f.edit:SetScript("OnEditFocusGained", function(self) self.hasFocus = true; self:HighlightText() end)
		f.edit:SetScript("OnEditFocusLost", function(self) self.hasFocus = false; self:HighlightText(0, 0); if f.entry then Types.range.refresh(f) end end)
		f.edit:SetScript("OnEnterPressed", function(self)
			local e = f.entry
			local n = tonumber((self:GetText():gsub("%%", "")))
			if n then
				if e.isPercent then n = n / 100 end
				n = RangeSnap(e, n)
				SetValue(f, n)
			end
			self:ClearFocus()
			Types.range.refresh(f)
		end)
		local s = CreateFrame("Slider", nil, f)
		f.slider = s
		s:SetOrientation("HORIZONTAL")
		s:SetHeight(14)
		s:SetPoint("TOPLEFT", 0, -20)
		s:SetPoint("TOPRIGHT", 0, -20)
		s:EnableMouseWheel(false)
		f.inf = MakeInfinity(f)
		s.track = T.Tex(s, "BACKGROUND", C.widget)
		s.track:SetHeight(4); s.track:SetPoint("LEFT"); s.track:SetPoint("RIGHT")
		s.thumb = s:CreateTexture(nil, "OVERLAY")
		s.thumb:SetTexture(T.WHITE)
		s.thumb:SetWidth(8); s.thumb:SetHeight(14)
		s.thumb:SetVertexColor(0.92, 0.92, 0.95, 1)
		s:SetThumbTexture(s.thumb)
		s.fill = T.Tex(s, "ARTWORK")
		s.fill:SetHeight(4)
		s.fill:SetPoint("LEFT", s.track, "LEFT")
		s.fill:SetPoint("RIGHT", s.thumb, "CENTER")
		T.OnAccent(s, function(self, r, g, b) self.fill:SetVertexColor(r, g, b, 1) end)
		s:SetScript("OnEnter", function() Hover(f) end)
		s:SetScript("OnLeave", T.HideTooltip)
		s:SetScript("OnValueChanged", function(self, value)
			if f.lock or not f.entry then return end
			local e = f.entry
			local v = RangeSnap(e, value)
			ShowRangeValue(f, v)
			if e.live == false then f.pendingValue = v return end
			if v ~= f.lastValue then
				f.lastValue = v
				SetValue(f, v)
			end
		end)
		s:SetScript("OnMouseUp", function()
			local v = f.pendingValue
			if v ~= nil then
				f.pendingValue = nil
				if v ~= f.lastValue then f.lastValue = v; SetValue(f, v) end
			end
		end)
		function f:SetInteractive(on)
			self.slider:EnableMouse(on)
			self.edit:EnableMouse(on)
		end
		return f
	end,
	setup = function(f, width)
		local e = f.entry
		f:SetWidth(width)
		local cw = ApplyCollision(f, "topright")
		local gap = cw > 0 and (cw + 4) or 0
		f.edit:ClearAllPoints()
		f.edit:SetPoint("TOPRIGHT", -gap, 1)
		f.label:SetWidth(max(width - 64 - gap, 40))
		f.label:SetText(Label(e, f.adapter))
		LayoutSlider(f)
		f.lock = true
		f.slider:SetMinMaxValues(e.min or 0, RangeHi(e))
		f.slider:SetValueStep(e.step or 0.01)
		f.lock = false
	end,
	refresh = function(f)
		local e = f.entry
		local v = tonumber(GetValue(f)) or e.min or 0
		f.lastValue = v
		f.pendingValue = nil
		f.lock = true
		f.slider:SetValue(v)
		f.lock = false
		LayoutSlider(f)
		ShowRangeValue(f, v)
		local w = f:GetWidth() or 200
		local cw = ApplyCollision(f, "topright")
		local gap = cw > 0 and (cw + 4) or 0
		if f.edit then
			f.edit:ClearAllPoints()
			f.edit:SetPoint("TOPRIGHT", -gap, 1)
		end
		if f.label then f.label:SetWidth(max(w - 64 - gap, 40)) end
	end,
}

-- select -------------------------------------------------------------------
local function SelectItems(e, a)
	local values = U.Eval(e.values, a)
	local items = {}
	if type(values) ~= "table" then return items end
	local sorting = U.Eval(e.sorting, a)
	if type(sorting) == "table" then
		for _, k in ipairs(sorting) do
			if values[k] ~= nil then items[#items + 1] = { k, tostring(values[k]) } end
		end
	else
		for k, v in pairs(values) do items[#items + 1] = { k, tostring(v) } end
		sort(items, function(x, y) return x[2]:lower() < y[2]:lower() end)
	end
	return items
end
W.SelectItems = SelectItems

local function CreateBox(parent, isButton)
	local b = CreateFrame(isButton and "Button" or "EditBox", nil, parent)
	b:SetHeight(22)
	T.Backdrop(b, C.widget, C.border)
	b:HookScript("OnEnter", function(self) if not self.disabled then self:SetBackdropColor(unpack(C.widgetHover)) end end)
	b:HookScript("OnLeave", function(self) self:SetBackdropColor(unpack(C.widget)) end)
	return b
end

Types.select = {
	create = function(parent)
		local f = BaseRow(parent)
		f:SetHeight(42)
		f.label = MakeLabel(f)
		f.label:SetPoint("TOPLEFT", 0, 0)
		local b = CreateBox(f, true)
		f.button = b
		b:SetPoint("TOPLEFT", 0, -18)
		b.text = T.Text(b, 12)
		b.text:SetPoint("LEFT", 8, 0)
		b.text:SetPoint("RIGHT", -22, 0)
		b.text:SetWordWrap(false)
		b.arrow = b:CreateTexture(nil, "OVERLAY")
		b.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
		b.arrow:SetWidth(12); b.arrow:SetHeight(12)
		b.arrow:SetPoint("RIGHT", -6, -3)
		T.OnAccent(b, function(self, r, g, bb) self.arrow:SetVertexColor(r, g, bb, 1) end)
		b:SetScript("OnEnter", function() Hover(f) end)
		b:SetScript("OnLeave", T.HideTooltip)
		b:SetScript("OnClick", function(self)
			if f.disabled then return end
			PlaySound("igMainMenuOptionCheckBoxOn")
			W.OpenPopup(self, SelectItems(f.entry, f.adapter), GetValue(f), function(v)
				if f.entry then SetValue(f, v) end
				if f.entry then Types.select.refresh(f) end
			end)
		end)
		function f:SetInteractive(on) self.button:EnableMouse(on) end
		return f
	end,
	setup = function(f, width)
		f:SetWidth(width)
		local cw = ApplyCollision(f, "topright")
		f.label:SetWidth(max(width - cw, 40))
		f.label:SetText(Label(f.entry, f.adapter))
		f.button:SetWidth(min(width, 260))
	end,
	refresh = function(f)
		local cur = GetValue(f)
		local values = U.Eval(f.entry.values, f.adapter)
		local text = type(values) == "table" and values[cur]
		if text == nil then text = (cur ~= nil and tostring(cur)) or (f.entry.placeholder or "Select...") end
		f.button.text:SetText(text)
		local w = f:GetWidth() or 200
		local cw = ApplyCollision(f, "topright")
		if f.label then f.label:SetWidth(max(w - cw, 40)) end
	end,
}

-- color --------------------------------------------------------------------
local function OpenColorPicker(f)
	local e = f.entry
	local cur = GetValue(f)
	local r, g, b, a = U.ColorGet(cur)
	local hasAlpha = e.hasAlpha and true or false
	local function apply(nr, ng, nb, na)
		if not f.entry or f.entry ~= e then return end
		SetValue(f, U.ColorMake(cur, nr, ng, nb, hasAlpha and na or 1))
		if f.entry then Types.color.refresh(f) end
	end
	local function picked()
		local nr, ng, nb = ColorPickerFrame:GetColorRGB()
		local na = hasAlpha and (1 - OpacitySliderFrame:GetValue()) or 1
		apply(nr, ng, nb, na)
	end
	ColorPickerFrame:Hide()
	ColorPickerFrame.func, ColorPickerFrame.opacityFunc, ColorPickerFrame.cancelFunc = nil, nil, nil
	ColorPickerFrame.hasOpacity = hasAlpha
	ColorPickerFrame.opacity = 1 - a
	ColorPickerFrame.previousValues = { r, g, b, a }
	ColorPickerFrame:SetColorRGB(r, g, b)
	ColorPickerFrame.func = picked
	ColorPickerFrame.opacityFunc = picked
	ColorPickerFrame.cancelFunc = function(prev)
		prev = type(prev) == "table" and prev or ColorPickerFrame.previousValues
		if prev then apply(prev[1], prev[2], prev[3], prev[4]) end
	end
	ColorPickerFrame:Show()
end

Types.color = {
	create = function(parent)
		local f = BaseRow(parent, true)
		f:SetHeight(24)
		f.swatch = CreateFrame("Frame", nil, f)
		f.swatch:SetWidth(30); f.swatch:SetHeight(16)
		f.swatch:SetPoint("LEFT", 0, 0)
		T.Backdrop(f.swatch, C.widget, C.border)
		f.swatch.checker = f.swatch:CreateTexture(nil, "BACKGROUND")
		f.swatch.checker:SetTexture("Tileset\\Generic\\Checkers")
		f.swatch.checker:SetTexCoord(0, 0.25, 0, 0.25)
		f.swatch.checker:SetPoint("TOPLEFT", 1, -1); f.swatch.checker:SetPoint("BOTTOMRIGHT", -1, 1)
		f.swatch.color = T.Tex(f.swatch, "ARTWORK")
		f.swatch.color:SetPoint("TOPLEFT", 1, -1); f.swatch.color:SetPoint("BOTTOMRIGHT", -1, 1)
		f.label = MakeLabel(f)
		f.label:SetPoint("LEFT", f.swatch, "RIGHT", 8, 0)
		f.hl = T.Tex(f, "BACKGROUND", { 1, 1, 1, 0.04 }); f.hl:SetAllPoints(); f.hl:Hide()
		f:SetScript("OnEnter", function(self) self.hl:Show(); Hover(self) end)
		f:SetScript("OnLeave", function(self) self.hl:Hide(); T.HideTooltip() end)
		f:SetScript("OnClick", function(self)
			if self.disabled then return end
			PlaySound("igMainMenuOptionCheckBoxOn")
			OpenColorPicker(self)
		end)
		return f
	end,
	setup = function(f, width)
		f:SetWidth(width)
		f.label:SetWidth(width - 40)
		f.label:SetText(Label(f.entry, f.adapter))
	end,
	refresh = function(f)
		local r, g, b, a = U.ColorGet(GetValue(f))
		f.swatch.color:SetVertexColor(r, g, b, f.entry.hasAlpha and a or 1)
	end,
}

-- input --------------------------------------------------------------------
Types.input = {
	create = function(parent)
		local f = BaseRow(parent)
		f:SetHeight(42)
		f.label = MakeLabel(f)
		f.label:SetPoint("TOPLEFT", 0, 0)
		local eb = CreateBox(f, false)
		f.edit = eb
		eb:SetAutoFocus(false)
		eb:SetFont(T.FONT, 12, "")
		eb:SetTextColor(unpack(C.text))
		eb:SetTextInsets(7, 7, 0, 0)
		eb:SetPoint("TOPLEFT", 0, -18)
		eb.hint = T.Text(f, 10, C.dim)
		eb.hint:SetPoint("LEFT", eb, "RIGHT", 8, 0)
		eb.hint:SetText("Enter to save")
		eb.hint:Hide()
		eb:SetScript("OnEnter", function(self) self:SetBackdropColor(unpack(C.widgetHover)); Hover(f) end)
		eb:SetScript("OnLeave", function(self) self:SetBackdropColor(unpack(C.widget)); T.HideTooltip() end)
		eb:SetScript("OnEditFocusGained", function(self)
			self.hasFocus = true
			self:HighlightText()
			T.OnAccent(self, function(s, r, g, b) s:SetBackdropBorderColor(r, g, b, 1) end)
			self.hint:Show()
		end)
		eb:SetScript("OnEditFocusLost", function(self)
			self.hasFocus = false
			self:HighlightText(0, 0)
			T.OnAccent(self, function(s) s:SetBackdropBorderColor(unpack(C.border)) end)
			self.hint:Hide()
			if f.entry then Types.input.refresh(f) end
		end)
		eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		eb:SetScript("OnEnterPressed", function(self)
			local text = self:GetText()
			self:ClearFocus()
			if f.entry then SetValue(f, text); if f.entry then Types.input.refresh(f) end end
		end)
		function f:SetInteractive(on)
			self.edit:EnableMouse(on)
			if not on then self.edit:ClearFocus() end
		end
		return f
	end,
	setup = function(f, width)
		f:SetWidth(width)
		local cw = ApplyCollision(f, "topright")
		f.label:SetWidth(max(width - cw, 40))
		f.label:SetText(Label(f.entry, f.adapter))
		f.edit:SetWidth(min(width - 80, 260))
		f.edit:SetMaxLetters(f.entry.maxLetters or 0)
	end,
	refresh = function(f)
		if f.edit.hasFocus then return end
		local v = GetValue(f)
		f.edit:SetText(v ~= nil and tostring(v) or "")
		f.edit:SetCursorPosition(0)
		local w = f:GetWidth() or 200
		local cw = ApplyCollision(f, "topright")
		if f.label then f.label:SetWidth(max(w - cw, 40)) end
	end,
}

-- execute ------------------------------------------------------------------
Types.execute = {
	create = function(parent)
		local f = BaseRow(parent)
		f:SetHeight(26)
		local b = CreateBox(f, true)
		f.button = b
		b:SetHeight(24)
		b:SetPoint("TOPLEFT", 0, 0)
		b.text = T.Text(b, 12)
		b.text:SetPoint("CENTER", 0, 0)
		b:SetScript("OnEnter", function(self)
			if not f.disabled then
				self:SetBackdropColor(unpack(C.widgetHover))
				T.OnAccent(self, function(s, r, g, bb) s:SetBackdropBorderColor(r, g, bb, 1) end)
			end
			Hover(f)
		end)
		b:SetScript("OnLeave", function(self)
			self:SetBackdropColor(unpack(C.widget))
			T.OnAccent(self, function(s) s:SetBackdropBorderColor(unpack(C.border)) end)
			T.HideTooltip()
		end)
		b:SetScript("OnMouseDown", function(self) if not f.disabled then self.text:SetPoint("CENTER", 1, -1) end end)
		b:SetScript("OnMouseUp", function(self) self.text:SetPoint("CENTER", 0, 0) end)
		b:SetScript("OnClick", function()
			local e, a = f.entry, f.adapter
			if f.disabled or not e or type(e.func) ~= "function" then return end
			PlaySound("igMainMenuOptionCheckBoxOn")
			local function run()
				U.SafeCall(e.func, a, e)
				if ns.Renderer then ns.Renderer.OnValueSet(e) end
			end
			local confirm = U.Eval(e.confirm, a)
			if confirm then
				ns.Confirm(type(confirm) == "string" and confirm or (Label(e, a) .. "?"), run)
			else
				run()
			end
		end)
		function f:SetInteractive(on) self.button:EnableMouse(on) end
		return f
	end,
	setup = function(f, width)
		f:SetWidth(width)
		f.button.text:SetText(Label(f.entry, f.adapter))
		f.button:SetWidth(min(width, max(110, f.button.text:GetStringWidth() + 30)))
		f.button:ClearAllPoints()
		if f.entry and f.entry.align == "right" then
			f.button:SetPoint("TOPRIGHT", 0, 0)
		else
			f.button:SetPoint("TOPLEFT", 0, 0)
		end
	end,
	refresh = function() end,
}

-- header -------------------------------------------------------------------
Types.header = {
	create = function(parent)
		local f = CreateFrame("Frame", nil, parent)
		f:SetHeight(24)
		f.bg = T.Tex(f, "BACKGROUND", C.header)
		f.bg:SetAllPoints()
		f.label = T.Text(f, 13, C.text)
		f.label:SetWordWrap(false)
		f.label:SetJustifyH("CENTER")
		f.label:SetPoint("CENTER", f, "CENTER", 0, 0)
		f.line = T.Tex(f, "ARTWORK")
		f.line:SetHeight(1)
		f.line:SetPoint("BOTTOMLEFT", 0, 0)
		f.line:SetPoint("BOTTOMRIGHT", 0, 0)
		T.OnAccent(f, function(self, r, g, b) self.line:SetVertexColor(r, g, b, 0.5) end)
		return f
	end,
	setup = function(f, width)
		f:SetWidth(width)
		f.label:ClearAllPoints()
		local align = f.entry and f.entry.align
		if align == "left" then
			local pad = tonumber(f.entry.leftPad) or 6
			f.label:SetJustifyH("LEFT")
			f.label:SetPoint("LEFT", f, "LEFT", pad, 0)
			f.label:SetWidth(max(width - pad, 40))
		else
			f.label:SetJustifyH("CENTER")
			f.label:SetPoint("CENTER", f, "CENTER", 0, 0)
			f.label:SetWidth(width)
		end
		f.label:SetText(Label(f.entry, f.adapter))
	end,
	refresh = function() end,
	isStatic = true,
}

-- description (wrapping text: one TOPLEFT anchor, SetWidth, word wrap, no SetHeight) --
local DESC_SIZE = { small = 11, medium = 12, large = 14 }

local function DescFontSize(e)
	local fs = e and e.fontSize
	if type(fs) == "number" then return fs end
	return DESC_SIZE[fs] or 12
end

local function ApplyDescFont(f)
	local e = f.entry
	local size = DescFontSize(e)
	local path = U.Eval(e.fontFile, f.adapter)
	if type(path) ~= "string" or path == "" then path = T.FONT end
	local ok = f.text:SetFont(path, size, "")
	if not ok then
		f.text:SetFont(T.FONT, size, "")
	end
end

Types.description = {
	create = function(parent)
		local f = CreateFrame("Frame", nil, parent)
		f.text = T.Text(f, 12, C.dim)
		f.text:SetPoint("TOPLEFT", 0, 0)
		f.text:SetWordWrap(true)
		f.text:SetJustifyH("LEFT")
		f.text:SetJustifyV("TOP")
		return f
	end,
	setup = function(f, width)
		local e = f.entry
		f:SetWidth(width)
		ApplyDescFont(f)
		f.text:SetWidth(width)
		local s = U.Eval(e.label, f.adapter)
		if s == nil then s = U.Eval(e.text, f.adapter) end
		f.text:SetText(tostring(s or ""))
		Types.description.measure(f)
	end,
	measure = function(f)
		local h = f.text:GetHeight()
		if not h or h < 1 then h = 14 end
		f:SetHeight(h)
		return h
	end,
	refresh = function(f)
		local e = f.entry
		if not e then return end
		local oldH = f:GetHeight() or 0
		ApplyDescFont(f)
		local s = U.Eval(e.label, f.adapter)
		if s == nil then s = U.Eval(e.text, f.adapter) end
		f.text:SetText(tostring(s or ""))
		Types.description.measure(f)
		if ns.Renderer and math.abs((f:GetHeight() or 0) - oldH) > 1 then
			ns.Renderer.Layout()
		end
	end,
	isStatic = true,
}

-- linktext: prefix + accent clickable word + suffix (single baseline; About links)
local function LinkTextSize(e)
	local fs = e and e.fontSize
	if type(fs) == "number" then return fs end
	return DESC_SIZE[fs] or 13
end

Types.linktext = {
	create = function(parent)
		local f = CreateFrame("Frame", nil, parent)
		f.prefix = T.Text(f, 13, C.dim)
		f.prefix:SetWordWrap(false)
		f.prefix:SetJustifyV("MIDDLE")
		f.link = CreateFrame("Button", nil, f)
		f.link.label = T.Text(f.link, 13)
		f.link.label:SetWordWrap(false)
		f.link.label:SetJustifyV("MIDDLE")
		f.link.uline = T.Tex(f.link, "ARTWORK")
		f.link.uline:SetHeight(1)
		f.link.uline:SetPoint("BOTTOMLEFT", 0, 1)
		f.link.uline:SetPoint("BOTTOMRIGHT", 0, 1)
		f.link.uline:Hide()
		T.OnAccent(f.link, function(self, r, g, b)
			self.label:SetTextColor(r, g, b)
			self.uline:SetVertexColor(r, g, b, 1)
		end)
		f.link:SetScript("OnEnter", function(self)
			self.uline:Show()
			self.label:SetTextColor(1, 1, 1)
		end)
		f.link:SetScript("OnLeave", function(self)
			self.uline:Hide()
			local a = T.accent
			self.label:SetTextColor(a[1], a[2], a[3])
		end)
		f.link:SetScript("OnClick", function(self)
			local e = f.entry
			if e and type(e.onClick) == "function" then
				PlaySound("igMainMenuOptionCheckBoxOn")
				U.SafeCall(e.onClick, f.adapter, e)
			end
		end)
		f.suffix = T.Text(f, 13, C.dim)
		f.suffix:SetWordWrap(false)
		f.suffix:SetJustifyV("MIDDLE")
		return f
	end,
	setup = function(f, width)
		local e = f.entry
		local size = LinkTextSize(e)
		local h = size + 8
		local path = T.FONT
		f.prefix:SetFont(path, size, "")
		f.link.label:SetFont(path, size, "")
		f.suffix:SetFont(path, size, "")
		f.prefix:SetTextColor(unpack(C.dim))
		f.suffix:SetTextColor(unpack(C.dim))
		local a = T.accent
		f.link.label:SetTextColor(a[1], a[2], a[3])
		local pre = tostring(U.Eval(e.prefix, f.adapter) or "")
		local mid = tostring(U.Eval(e.link, f.adapter) or U.Eval(e.label, f.adapter) or "")
		local suf = tostring(U.Eval(e.suffix, f.adapter) or "")
		f.prefix:SetText(pre)
		f.link.label:SetText(mid)
		f.suffix:SetText(suf)
		-- Same parent LEFT + y=0 so prefix / link / suffix share one baseline
		local pw = f.prefix:GetStringWidth() or 0
		local mw = f.link.label:GetStringWidth() or 0
		f:SetWidth(width)
		f:SetHeight(h)
		f.link:SetWidth(max(mw, 1))
		f.link:SetHeight(h)
		f.prefix:ClearAllPoints()
		f.prefix:SetPoint("LEFT", f, "LEFT", 0, 0)
		f.link:ClearAllPoints()
		f.link:SetPoint("LEFT", f, "LEFT", pw, 0)
		f.link.label:ClearAllPoints()
		f.link.label:SetPoint("LEFT", f.link, "LEFT", 0, 0)
		f.suffix:ClearAllPoints()
		f.suffix:SetPoint("LEFT", f, "LEFT", pw + mw, 0)
	end,
	measure = function(f)
		return f:GetHeight() or 20
	end,
	refresh = function() end,
	isStatic = true,
}

-- custom (plugin-owned host frame in the scroll pane) --------------------------------
Types.custom = {
	create = function(parent)
		local f = CreateFrame("Frame", nil, parent)
		f:EnableMouse(false)
		return f
	end,
	setup = function(f, width)
		local e = f.entry
		local h = tonumber(U.Eval(e.height, f.adapter)) or 200
		if h < 1 then h = 1 end
		f:SetWidth(width)
		f:SetHeight(h)
		if type(e.setup) == "function" then
			U.SafeCall(e.setup, f, f.adapter, e)
		end
	end,
	refresh = function(f)
		local e = f.entry
		if type(e.refresh) == "function" then
			U.SafeCall(e.refresh, f, f.adapter, e)
		end
	end,
	isStatic = true,
}

---------------------------------------------------------------------------
-- Tab bar (in-page settings tabs)
---------------------------------------------------------------------------
local TAB_RADIUS = 3
local TAB_BORDER = { 42 / 255, 42 / 255, 42 / 255, 1 }
local TAB_IDLE = { 34 / 255, 34 / 255, 34 / 255, 1 }
local TAB_HOVER = { 40 / 255, 40 / 255, 40 / 255, 1 }
local TAB_ACTIVE = { 48 / 255, 48 / 255, 48 / 255, 1 }

local function AnchorTabEdges(t, menu)
	if not t then return end
	if t.edgeTop then
		t.edgeTop:ClearAllPoints()
		if menu then
			t.edgeTop:SetPoint("TOPLEFT")
			t.edgeTop:SetPoint("TOPRIGHT")
		else
			t.edgeTop:SetPoint("TOPLEFT", TAB_RADIUS, 0)
			t.edgeTop:SetPoint("TOPRIGHT", -TAB_RADIUS, 0)
		end
	end
	if t.edgeLeft then
		t.edgeLeft:ClearAllPoints()
		if menu then
			t.edgeLeft:SetPoint("TOPLEFT")
			t.edgeLeft:SetPoint("BOTTOMLEFT")
		else
			t.edgeLeft:SetPoint("TOPLEFT", 0, -TAB_RADIUS)
			t.edgeLeft:SetPoint("BOTTOMLEFT")
		end
	end
	if t.edgeRight then
		t.edgeRight:ClearAllPoints()
		if menu then
			t.edgeRight:SetPoint("TOPRIGHT")
			t.edgeRight:SetPoint("BOTTOMRIGHT")
		else
			t.edgeRight:SetPoint("TOPRIGHT", 0, -TAB_RADIUS)
			t.edgeRight:SetPoint("BOTTOMRIGHT")
		end
	end
end

local function PaintTab(bar, t, on)
	if not t then return end
	local menu = bar.style == "menu"
	if t.SetBackdrop then
		t:SetBackdrop(nil)
	end
	AnchorTabEdges(t, menu)
	if t.bg then t.bg:Show() end
	if t.edgeTop then t.edgeTop:Show() end
	if t.edgeLeft then t.edgeLeft:Show() end
	if t.edgeRight then t.edgeRight:Show() end
	if t.edgeBottom then
		if menu then t.edgeBottom:Show() else t.edgeBottom:Hide() end
	end
	if t.cornerTL then
		if menu then t.cornerTL:Hide() else t.cornerTL:Show() end
	end
	if t.cornerTR then
		if menu then t.cornerTR:Hide() else t.cornerTR:Show() end
	end
	if menu then
		if on then
			if t.bg then t.bg:SetVertexColor(TAB_ACTIVE[1], TAB_ACTIVE[2], TAB_ACTIVE[3], 1) end
			if t.edgeTop then t.edgeTop:SetVertexColor(0.42, 0.42, 0.44, 1) end
			if t.edgeLeft then t.edgeLeft:SetVertexColor(0.42, 0.42, 0.44, 1) end
			if t.edgeRight then t.edgeRight:SetVertexColor(0.12, 0.12, 0.13, 1) end
			if t.edgeBottom then t.edgeBottom:SetVertexColor(0.12, 0.12, 0.13, 1) end
			t.label:SetTextColor(1, 1, 1, 1)
		else
			local bg = t.hover and TAB_HOVER or TAB_IDLE
			if t.bg then t.bg:SetVertexColor(bg[1], bg[2], bg[3], 1) end
			if t.edgeTop then t.edgeTop:SetVertexColor(TAB_BORDER[1], TAB_BORDER[2], TAB_BORDER[3], 1) end
			if t.edgeLeft then t.edgeLeft:SetVertexColor(TAB_BORDER[1], TAB_BORDER[2], TAB_BORDER[3], 1) end
			if t.edgeRight then t.edgeRight:SetVertexColor(TAB_BORDER[1], TAB_BORDER[2], TAB_BORDER[3], 1) end
			if t.edgeBottom then t.edgeBottom:SetVertexColor(TAB_BORDER[1], TAB_BORDER[2], TAB_BORDER[3], 1) end
			t.label:SetTextColor(unpack(t.hover and C.text or C.dim))
		end
	else
		if on then
			if t.bg then t.bg:SetVertexColor(TAB_ACTIVE[1], TAB_ACTIVE[2], TAB_ACTIVE[3], 1) end
			t.label:SetTextColor(1, 1, 1, 1)
		else
			local bg = t.hover and TAB_HOVER or TAB_IDLE
			if t.bg then t.bg:SetVertexColor(bg[1], bg[2], bg[3], 1) end
			t.label:SetTextColor(unpack(C.text))
		end
		if t.edgeTop then t.edgeTop:SetVertexColor(TAB_BORDER[1], TAB_BORDER[2], TAB_BORDER[3], 1) end
		if t.edgeLeft then t.edgeLeft:SetVertexColor(TAB_BORDER[1], TAB_BORDER[2], TAB_BORDER[3], 1) end
		if t.edgeRight then t.edgeRight:SetVertexColor(TAB_BORDER[1], TAB_BORDER[2], TAB_BORDER[3], 1) end
		if t.cornerTL then t.cornerTL:SetVertexColor(TAB_BORDER[1], TAB_BORDER[2], TAB_BORDER[3], 1) end
		if t.cornerTR then t.cornerTR:SetVertexColor(TAB_BORDER[1], TAB_BORDER[2], TAB_BORDER[3], 1) end
	end
	if t.uline then t.uline:Hide() end
end

function W.CreateTabBar(parent)
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetHeight(26)
	bar.tabs = {}
	bar.activeId = nil
	bar.onSelect = nil
	bar.style = "tabs"

	local function Select(id)
		if bar.activeId == id then return end
		bar.activeId = id
		for _, t in ipairs(bar.tabs) do
			PaintTab(bar, t, t.id == id)
		end
		if bar.onSelect then bar.onSelect(id) end
	end
	bar.Select = Select

	function bar:SetStyle(style)
		self.style = (style == "menu") and "menu" or "tabs"
		self:SetHeight(26)
	end

	local function EnsureTab(bar, index)
		local t = bar.tabs[index]
		if t then return t end
		t = CreateFrame("Button", nil, bar)
		t:SetHeight(26)
		t.bg = T.Tex(t, "BACKGROUND")
		t.bg:SetAllPoints()
		t.edgeTop = T.Tex(t, "BORDER")
		t.edgeTop:SetHeight(1)
		t.edgeTop:SetPoint("TOPLEFT")
		t.edgeTop:SetPoint("TOPRIGHT")
		t.edgeBottom = T.Tex(t, "BORDER")
		t.edgeBottom:SetHeight(1)
		t.edgeBottom:SetPoint("BOTTOMLEFT")
		t.edgeBottom:SetPoint("BOTTOMRIGHT")
		t.edgeLeft = T.Tex(t, "BORDER")
		t.edgeLeft:SetWidth(1)
		t.edgeLeft:SetPoint("TOPLEFT")
		t.edgeLeft:SetPoint("BOTTOMLEFT")
		t.edgeRight = T.Tex(t, "BORDER")
		t.edgeRight:SetWidth(1)
		t.edgeRight:SetPoint("TOPRIGHT")
		t.edgeRight:SetPoint("BOTTOMRIGHT")
		t.cornerTL = T.Tex(t, "BORDER")
		t.cornerTL:SetWidth(1)
		t.cornerTL:SetHeight(1)
		t.cornerTL:SetPoint("TOPLEFT", 1, -1)
		t.cornerTL:Hide()
		t.cornerTR = T.Tex(t, "BORDER")
		t.cornerTR:SetWidth(1)
		t.cornerTR:SetHeight(1)
		t.cornerTR:SetPoint("TOPRIGHT", -1, -1)
		t.cornerTR:Hide()
		t.label = T.Text(t, 12, C.dim)
		t.label:SetWordWrap(false)
		t.uline = T.Tex(t, "ARTWORK")
		t.uline:SetHeight(2)
		t.uline:Hide()
		t:SetScript("OnClick", function(self)
			PlaySound("igMainMenuOptionCheckBoxOn")
			Select(self.id)
		end)
		t:SetScript("OnEnter", function(self)
			self.hover = true
			PaintTab(bar, self, self.id == bar.activeId)
		end)
		t:SetScript("OnLeave", function(self)
			self.hover = nil
			PaintTab(bar, self, self.id == bar.activeId)
		end)
		bar.tabs[index] = t
		return t
	end

	function bar:SetTabs(list, activeId)
		for _, t in ipairs(self.tabs) do t:Hide() end
		local menu = self.style == "menu"
		local x = 0
		local padL, extra, gap = menu and 10 or 12, menu and 18 or 20, menu and 6 or 4
		local labels = {}
		local total = 0
		local tabH = menu and 24 or 24
		self:SetHeight(menu and 26 or 26)
		for i, info in ipairs(list or {}) do
			local t = EnsureTab(self, i)
			t:SetHeight(tabH)
			labels[i] = tostring(info.label or info.id)
			t.label:SetText(labels[i])
			total = total + max((t.label:GetStringWidth() or 40) + extra, 36)
			if i > 1 then total = total + gap end
		end
		local host = self:GetParent()
		local avail = host and host.GetWidth and host:GetWidth() or 0
		if avail > 40 and total > (avail - 18) then
			padL, extra, gap = menu and 6 or 8, menu and 12 or 14, 3
		end
		for i, info in ipairs(list or {}) do
			local t = self.tabs[i]
			t.id = info.id
			t.label:ClearAllPoints()
			t.label:SetPoint("CENTER", 0, 0)
			local tw = (t.label:GetStringWidth() or 40) + extra
			t:SetWidth(max(tw, 36))
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", self, "TOPLEFT", x, 0)
			t:Show()
			x = x + t:GetWidth() + gap
		end
		self:SetWidth(max(x, 1))
		local pick = activeId
		if not pick and list and list[1] then pick = list[1].id end
		self.activeId = nil
		if pick then
			Select(pick)
		else
			for _, t in ipairs(self.tabs) do
				if t:IsShown() then PaintTab(self, t, false) end
			end
		end
	end

	function bar:GetActive() return self.activeId end
	function bar:HideTabs()
		for _, t in ipairs(self.tabs) do t:Hide() end
		self:Hide()
	end

	return bar
end

---------------------------------------------------------------------------
-- pools
---------------------------------------------------------------------------
local pools = {}

function W.Acquire(kind, parent, entry, adapter, width)
	local def = Types[kind]
	if not def then return nil end
	local pool = pools[kind]
	if not pool then pool = {}; pools[kind] = pool end
	local f = pool[#pool]
	if f then
		pool[#pool] = nil
		f:SetParent(parent)
	else
		f = def.create(parent)
		f.kind = kind
	end
	f.entry, f.adapter = entry, adapter
	def.setup(f, width)
	f:Show()
	return f
end

function W.Release(f)
	if f.kind == "custom" and f.entry and type(f.entry.teardown) == "function" then
		U.SafeCall(f.entry.teardown, f, f.adapter, f.entry)
	end
	f:Hide()
	f:ClearAllPoints()
	if f.edit and f.edit.ClearFocus then f.edit:ClearFocus() end
	if f.collision then
		f.collision.hint = nil
		f.collision:Hide()
	end
	f.entry, f.adapter, f.disabled = nil, nil, nil
	f:SetAlpha(1)
	local pool = pools[f.kind]
	pool[#pool + 1] = f
end

function W.Refresh(f)
	local def = Types[f.kind]
	local dis = U.Eval(f.entry.disabled, f.adapter) and true or false
	if not def.isStatic then ApplyDisabled(f, dis) end
	def.refresh(f)
end

function W.Measure(f)
	local def = Types[f.kind]
	if def.measure then return def.measure(f) end
	return f:GetHeight()
end

-- Inner lists keep the wheel until they cannot move further, then the feature page scrolls.
function W.InnerWheel(bar, delta, step)
	step = tonumber(step) or 1
	delta = tonumber(delta) or 0
	local function Pass()
		if ns.Renderer and ns.Renderer.ScrollBy then
			ns.Renderer.ScrollBy(delta)
		end
	end
	if not bar or not bar.GetMinMaxValues then
		Pass()
		return
	end
	local lo, hi = bar:GetMinMaxValues()
	lo = tonumber(lo) or 0
	hi = tonumber(hi) or 0
	local cur = (bar.GetValue and bar:GetValue()) or 0
	if hi <= lo then
		Pass()
		return
	end
	local nextv = cur - delta * step
	if nextv < lo then
		if cur <= lo then Pass() end
		bar:SetValue(lo)
		return
	end
	if nextv > hi then
		if cur >= hi then Pass() end
		bar:SetValue(hi)
		return
	end
	bar:SetValue(nextv)
end

if ns.Autocomplete and ns.Autocomplete.AttachAutocomplete then
	W.AttachAutocomplete = ns.Autocomplete.AttachAutocomplete
end

---------------------------------------------------------------------------
-- slim scroll pane
---------------------------------------------------------------------------
function W.CreateScrollPane(parent)
	local pane = {}
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetWidth(1); child:SetHeight(1)
	scroll:SetScrollChild(child)
	local bar = CreateFrame("Slider", nil, parent)
	bar:SetOrientation("VERTICAL")
	bar:SetWidth(4)
	bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 4, 0)
	bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 4, 0)
	bar.bg = T.Tex(bar, "BACKGROUND", { 1, 1, 1, 0.04 }); bar.bg:SetAllPoints()
	bar.thumb = bar:CreateTexture(nil, "OVERLAY")
	bar.thumb:SetTexture(T.WHITE)
	bar.thumb:SetWidth(4); bar.thumb:SetHeight(30)
	bar:SetThumbTexture(bar.thumb)
	T.OnAccent(bar, function(self, r, g, b) self.thumb:SetVertexColor(r, g, b, 0.7) end)
	bar:SetMinMaxValues(0, 0)
	bar:SetValue(0)
	bar:Hide()
	bar:SetScript("OnValueChanged", function(self, v) scroll:SetVerticalScroll(v) end)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local lo, hi = bar:GetMinMaxValues()
		if hi <= lo then return end
		local v = bar:GetValue() - delta * 40
		if v < lo then v = lo elseif v > hi then v = hi end
		bar:SetValue(v)
	end)
	pane.scroll, pane.child, pane.bar = scroll, child, bar
	pane.contentHeight = 1
	pane.autoHideBar = false
	pane.barRevealed = false
	function pane:Update()
		local h = self.contentHeight
		local sh = scroll:GetHeight() or 0
		child:SetWidth(max(scroll:GetWidth() or 1, 1))
		child:SetHeight(max(h, 1))
		local range = max(0, h - sh)
		if range <= 0 or sh <= 0 then
			bar:SetMinMaxValues(0, 0)
			bar:SetValue(0)
			bar:Hide()
			scroll:SetVerticalScroll(0)
		else
			bar:SetMinMaxValues(0, range)
			bar.thumb:SetHeight(max(20, sh * sh / h))
			if bar:GetValue() > range then bar:SetValue(range) end
			if self.autoHideBar and not self.barRevealed then
				bar:Hide()
			else
				bar:Show()
			end
		end
		scroll:UpdateScrollChildRect()
	end
	function pane:SetAutoHideBar(on)
		self.autoHideBar = on and true or false
		if not self.autoHideBar then self.barRevealed = true end
		self:Update()
	end
	function pane:SetBarRevealed(on)
		on = on and true or false
		if self.barRevealed == on then return end
		self.barRevealed = on
		self:Update()
	end
	function pane:SetContentHeight(h) self.contentHeight = h; self:Update() end
	function pane:GetScroll() return bar:GetValue() end
	function pane:SetScroll(v) local _, hi = bar:GetMinMaxValues(); bar:SetValue(min(max(v or 0, 0), hi)) end
	scroll:SetScript("OnSizeChanged", function() pane:Update() end)
	return pane
end

---------------------------------------------------------------------------
-- URL copy popup (Discord / CurseForge / version download)
---------------------------------------------------------------------------
local urlPopup

-- title, optional desc, url; hint defaults to Ctrl+C copy line
function W.ShowUrlPopup(title, desc, url)
	title = tostring(title or "")
	desc = (desc ~= nil and tostring(desc)) or ""
	url = tostring(url or "")
	if W.CloseRenamePopup then W.CloseRenamePopup() end
	if not urlPopup then
		local f = CreateFrame("Frame", nil, UIParent)
		f.mloUI = true
		f:SetFrameStrata("DIALOG")
		f:SetWidth(420)
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
		f:EnableMouse(true)
		T.Backdrop(f, C.bg, C.border)
		f.title = T.Text(f, 14)
		f.title:SetWordWrap(false)
		f.title:SetPoint("TOPLEFT", 14, -12)
		f.title:SetWidth(360)
		T.OnAccent(f.title, function(self, r, g, b) self:SetTextColor(r, g, b) end)
		f.close = CreateFrame("Button", nil, f)
		f.close:SetWidth(22)
		f.close:SetHeight(18)
		f.close:SetPoint("TOPRIGHT", -8, -8)
		T.Backdrop(f.close, C.widget, C.border)
		f.close.text = T.Text(f.close, 12, C.dim)
		f.close.text:SetPoint("CENTER", 0, 0)
		f.close.text:SetText("x")
		f.close:SetScript("OnClick", function()
			f:Hide()
			if f.edit then f.edit:ClearFocus() end
		end)
		f.close:SetScript("OnEnter", function(self)
			self:SetBackdropColor(unpack(C.widgetHover))
			self.text:SetTextColor(unpack(C.text))
		end)
		f.close:SetScript("OnLeave", function(self)
			self:SetBackdropColor(unpack(C.widget))
			self.text:SetTextColor(unpack(C.dim))
		end)
		f.desc = T.Text(f, 12, C.text)
		f.desc:SetWordWrap(true)
		f.desc:SetJustifyH("LEFT")
		f.desc:SetPoint("TOPLEFT", 14, -36)
		f.desc:SetWidth(392)
		f.edit = CreateFrame("EditBox", nil, f)
		f.edit:SetFont(T.FONT, 12, "")
		f.edit:SetTextColor(unpack(C.text))
		f.edit:SetAutoFocus(false)
		f.edit:SetHeight(24)
		f.edit:SetWidth(392)
		f.edit:SetTextInsets(8, 8, 0, 0)
		f.edit:SetJustifyH("LEFT")
		f.edit:SetMultiLine(false)
		T.Backdrop(f.edit, C.widget, C.border)
		f.edit:SetScript("OnEscapePressed", function(self)
			self:ClearFocus()
			f:Hide()
		end)
		f.edit:SetScript("OnEnterPressed", function(self)
			self:HighlightText()
		end)
		f.edit:SetScript("OnEditFocusGained", function(self)
			self:HighlightText()
		end)
		f.edit:SetScript("OnTextChanged", function(self)
			if self._lock then return end
			local want = f.url or ""
			if self:GetText() ~= want then
				self._lock = true
				self:SetText(want)
				self._lock = false
			end
			self:HighlightText()
		end)
		f.hint = T.Text(f, 11, C.dim)
		f.hint:SetWordWrap(false)
		f.hint:SetWidth(392)
		f.hint:SetText("Press Ctrl+C to copy the URL")
		f:SetScript("OnShow", function(self)
			self.edit:SetFocus()
			self.edit:HighlightText()
		end)
		urlPopup = f
	end
	local f = urlPopup
	f.url = url
	f.title:SetText(title)
	local y = -36
	if desc ~= "" then
		f.desc:SetText(desc)
		f.desc:Show()
		local dh = f.desc:GetStringHeight() or 14
		if dh < 14 then dh = 14 end
		y = -36 - dh - 10
	else
		f.desc:SetText("")
		f.desc:Hide()
		y = -40
	end
	f.edit:ClearAllPoints()
	f.edit:SetPoint("TOPLEFT", 14, y)
	f.hint:ClearAllPoints()
	f.hint:SetPoint("TOPLEFT", 14, y - 30)
	f:SetHeight((-y) + 54)
	f.edit._lock = true
	f.edit:SetText(url)
	f.edit._lock = false
	f:Show()
	f.edit:SetFocus()
	f.edit:HighlightText()
end

function W.ShowVersionDownload(version)
	version = tostring(version or "")
	local url = "https://www.curseforge.com/wow/addons/mlo"
	if ns.VersionSync and ns.VersionSync.GetDownloadUrl then
		local fromSync = ns.VersionSync.GetDownloadUrl()
		if type(fromSync) == "string" and fromSync ~= "" then url = fromSync end
	end
	W.ShowUrlPopup("Download version " .. version, nil, url)
end

---------------------------------------------------------------------------
-- rename feature display name
---------------------------------------------------------------------------
local renamePopup

local function MakePopupButton(parent, label, w)
	local b = CreateFrame("Button", nil, parent)
	b:SetWidth(w or 72); b:SetHeight(22)
	T.Backdrop(b, C.widget, C.border)
	b.text = T.Text(b, 12)
	b.text:SetPoint("CENTER", 0, 0)
	b.text:SetText(label)
	b:SetScript("OnEnter", function(self) self:SetBackdropColor(unpack(C.widgetHover)) end)
	b:SetScript("OnLeave", function(self) self:SetBackdropColor(unpack(C.widget)) end)
	return b
end

function W.CloseRenamePopup()
	if renamePopup then
		if renamePopup.edit then renamePopup.edit:ClearFocus() end
		renamePopup:Hide()
		renamePopup.featureId = nil
	end
end

function W.ShowRenamePopup(id)
	if type(id) ~= "string" or id == "" then return end
	if urlPopup then urlPopup:Hide() end
	if not renamePopup then
		local f = CreateFrame("Frame", nil, UIParent)
		f.mloUI = true
		f:SetFrameStrata("DIALOG")
		f:SetWidth(340)
		f:SetHeight(132)
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
		f:EnableMouse(true)
		T.Backdrop(f, C.bg, C.border)
		f.title = T.Text(f, 14)
		f.title:SetWordWrap(false)
		f.title:SetPoint("TOPLEFT", 14, -12)
		f.title:SetWidth(280)
		f.title:SetText("Change name")
		T.OnAccent(f.title, function(self, r, g, b) self:SetTextColor(r, g, b) end)
		f.close = CreateFrame("Button", nil, f)
		f.close:SetWidth(22)
		f.close:SetHeight(18)
		f.close:SetPoint("TOPRIGHT", -8, -8)
		T.Backdrop(f.close, C.widget, C.border)
		f.close.text = T.Text(f.close, 12, C.dim)
		f.close.text:SetPoint("CENTER", 0, 0)
		f.close.text:SetText("x")
		f.close:SetScript("OnClick", function() W.CloseRenamePopup() end)
		f.close:SetScript("OnEnter", function(self)
			self:SetBackdropColor(unpack(C.widgetHover))
			self.text:SetTextColor(unpack(C.text))
		end)
		f.close:SetScript("OnLeave", function(self)
			self:SetBackdropColor(unpack(C.widget))
			self.text:SetTextColor(unpack(C.dim))
		end)
		f.edit = CreateFrame("EditBox", nil, f)
		f.edit:SetFont(T.FONT, 12, "")
		f.edit:SetTextColor(unpack(C.text))
		f.edit:SetAutoFocus(false)
		f.edit:SetHeight(24)
		f.edit:SetWidth(312)
		f.edit:SetPoint("TOPLEFT", 14, -36)
		f.edit:SetTextInsets(8, 8, 0, 0)
		f.edit:SetJustifyH("LEFT")
		f.edit:SetMultiLine(false)
		f.edit:SetMaxLetters(24)
		T.Backdrop(f.edit, C.widget, C.border)
		f.err = T.Text(f, 11, C.danger)
		f.err:SetWordWrap(false)
		f.err:SetWidth(312)
		f.err:SetPoint("TOPLEFT", 14, -64)
		f.err:SetText("")
		f.reset = MakePopupButton(f, "Reset", 72)
		f.reset:SetPoint("BOTTOMLEFT", 14, 12)
		f.cancel = MakePopupButton(f, "Cancel", 72)
		f.cancel:SetPoint("BOTTOMRIGHT", -90, 12)
		f.save = MakePopupButton(f, "Save", 72)
		f.save:SetPoint("BOTTOMRIGHT", -14, 12)
		T.OnAccent(f.save, function(self, r, g, b) self:SetBackdropBorderColor(r, g, b, 1) end)
		local function DoSave()
			local fid = f.featureId
			if not fid or not ns.Features or not ns.Features.SetDisplayName then return end
			local ok, err = ns.Features.SetDisplayName(fid, f.edit:GetText())
			if not ok then
				f.err:SetText(err or "Invalid name.")
				f:SetHeight(148)
				return
			end
			W.CloseRenamePopup()
		end
		f.save:SetScript("OnClick", DoSave)
		f.cancel:SetScript("OnClick", function() W.CloseRenamePopup() end)
		f.reset:SetScript("OnClick", function()
			local fid = f.featureId
			if fid and ns.Features and ns.Features.ResetDisplayName then
				ns.Features.ResetDisplayName(fid)
			end
			W.CloseRenamePopup()
		end)
		f.edit:SetScript("OnEscapePressed", function() W.CloseRenamePopup() end)
		f.edit:SetScript("OnEnterPressed", DoSave)
		f.edit:SetScript("OnTextChanged", function()
			f.err:SetText("")
			f:SetHeight(132)
		end)
		f:SetScript("OnShow", function(self)
			self.edit:SetFocus()
			self.edit:HighlightText()
		end)
		renamePopup = f
	end
	local f = renamePopup
	f.featureId = id
	f.err:SetText("")
	f:SetHeight(132)
	local current = (ns.Features and ns.Features.DisplayName and ns.Features.DisplayName(id)) or ""
	f.edit:SetText(current)
	f:Show()
	f.edit:SetFocus()
	f.edit:HighlightText()
end
