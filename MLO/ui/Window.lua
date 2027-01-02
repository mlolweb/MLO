-- MLO - ui/Window.lua: main window (lazy), sidebar and content pane
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U, T, W = ns.MLO, ns.Util, ns.Theme, ns.Widgets

local Win = {}
ns.Window = Win

local C = T.colors
local type, ipairs, sort, tinsert, unpack = type, ipairs, table.sort, table.insert, unpack
local floor, min, max = math.floor, math.min, math.max

local WIDTH, HEIGHT, HEADER_H, SIDEBAR_W, ROW_H = 780, 520, 40, 200, 26
local COMPACT_H = HEADER_H + 4
local frame, header, side, content, hline, sline, sidebarPane, contentPane, banner
local compactBtn
local rows, catLabels = {}, {}
local selected = "__general"
local selectedFromFavorite = false
local dirty = false
local compact = false -- false | "drag" | "window"
local compactOnToggle -- function called when compact header / button is clicked (drag mode)
local compactDismiss -- function called when the compact window is closed (Esc / x) while compact
local combatHidden = false -- true if we auto-hid for combat and should restore out of combat
local headerDragged = false
local suppressHeaderClick = false
local lastHeaderClick = 0
local DBL_CLICK = 0.35
local favDrag

local function Adapter(id)
	if id == "__general" then return ns.Pages.General end
	if id == "__profiles" then return ns.Pages.Profiles end
	if ns.Features and ns.Features.GetAdapter then
		return ns.Features.GetAdapter(id)
	end
	return ns.Plugins.Find(id)
end

---------------------------------------------------------------------------
-- sidebar
---------------------------------------------------------------------------
local function IsFavoriteId(id)
	return ns.Features and ns.Features.IsFavorite and ns.Features.IsFavorite(id) and true or false
end

local function IsPrimaryRow(r)
	if not r or r.id ~= selected then return false end
	if not IsFavoriteId(r.id) then return true end
	if selectedFromFavorite then return r.isFavoriteRow and true or false end
	return not r.isFavoriteRow
end

local function CreateRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(ROW_H)
	r.bg = T.Tex(r, "BACKGROUND", { 1, 1, 1, 0 }); r.bg:SetAllPoints()
	r.bar = T.Tex(r, "ARTWORK"); r.bar:SetWidth(3)
	r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT")
	T.OnAccent(r, function(self, cr, cg, cb) self.bar:SetVertexColor(cr, cg, cb, 1) end)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetWidth(16); r.icon:SetHeight(16)
	r.icon:SetPoint("LEFT", 10, 0)
	r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	r.up = r:CreateTexture(nil, "OVERLAY")
	r.up:SetTexture("Interface\\Buttons\\Arrow-Up-Up")
	r.up:SetWidth(14)
	r.up:SetHeight(14)
	r.up:SetVertexColor(0.35, 0.85, 0.45, 1)
	r.up:SetPoint("LEFT", 8, 0)
	r.up:Hide()
	r.text = T.Text(r, 12)
	r.text:SetWordWrap(false)
	r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
	r.switch = W.CreateSwitch(r)
	r.switch:SetWidth(26); r.switch:SetHeight(14)
	r.switch.knob:SetWidth(10); r.switch.knob:SetHeight(10)
	r.switch:SetPoint("RIGHT", -6, 0)
	r.switch.onToggle = function(self, v)
		local feat = ns.Features and ns.Features.NeedsReload and ns.Features.NeedsReload(r.id)
		if feat and ns.Features.SetEnabled then
			ns.Features.SetEnabled(r.id, v)
		else
			local P = ns.Plugins and ns.Plugins.Find(r.id)
			if P then if v then P:Enable() else P:Disable() end end
		end
	end
	r.switch:SetScript("OnEnter", function(self)
		if r.liveToggle then
			T.Tooltip(self, "Enable / disable", "Turns this on or off now.")
		else
			T.Tooltip(self, "Enable / disable", "Requires a UI reload to load or unload the feature addon.")
		end
	end)
	r.switch:SetScript("OnLeave", T.HideTooltip)
	r:SetScript("OnEnter", function(self)
		if not IsPrimaryRow(self) then self.bg:SetVertexColor(1, 1, 1, 0.05) end
		local tip = self.tip or ""
		if self.updateTip and self.updateTip ~= "" then
			if tip ~= "" then tip = tip .. "\n\n" .. self.updateTip else tip = self.updateTip end
		end
		if tip ~= "" then T.Tooltip(self, self.text:GetText(), tip) end
	end)
	r:SetScript("OnLeave", function(self)
		if not IsPrimaryRow(self) then self.bg:SetVertexColor(1, 1, 1, 0) end
		T.HideTooltip()
	end)
	r:SetScript("OnClick", function(self)
		if self.suppressClick then
			self.suppressClick = nil
			return
		end
		PlaySound("igMainMenuOptionCheckBoxOn")
		Win.Select(self.id, self.isFavoriteRow)
	end)
	r:SetScript("OnDragStart", function(self)
		if self.isFavoriteRow then Win.BeginFavoriteDrag(self) end
	end)
	r:SetScript("OnDragStop", function(self)
		if favDrag and favDrag.row == self then Win.EndFavoriteDrag() end
	end)
	return r
end

local function PluginOn(id)
	local on = ns.Features and ns.Features.IsEnabled and ns.Features.IsEnabled(id)
	if on == nil then
		local P = ns.Plugins.Find(id)
		on = P and P:IsEnabled()
	end
	return on and true or false
end

local function StyleRow(r)
	local primary = IsPrimaryRow(r)
	local linked = r.id == selected and not primary
	if primary or linked then r.bar:Show() else r.bar:Hide() end
	r.bg:SetVertexColor(1, 1, 1, primary and 0.08 or 0)
	if r.isPlugin then
		local on = PluginOn(r.id)
		local present = true
		if ns.Features and ns.Features.NeedsReload and ns.Features.NeedsReload(r.id) and ns.Features.IsPresent then
			present = ns.Features.IsPresent(r.id) and true or false
		end
		r.switch:SetChecked(on)
		if r.isFavoriteRow then
			if on then r.switch:Hide() else r.switch:Show() end
		else
			r.switch:Show()
		end
		if not present then
			r.text:SetTextColor(unpack(C.dim))
		else
			r.text:SetTextColor(unpack(on and C.text or C.dim))
		end
	else
		r.switch:Hide()
		r.text:SetTextColor(unpack(C.text))
	end
	if primary then r.text:SetTextColor(1, 1, 1) end
end

local function VersionKeyForRow(id, isPlugin)
	if isPlugin then return id end
	return nil
end

local function ApplyVersionMark(r, width)
	local key = VersionKeyForRow(r.id, r.isPlugin)
	local remote = nil
	if key and ns.VersionSync and ns.VersionSync.HasUpdate then
		local ok, has = pcall(ns.VersionSync.HasUpdate, key)
		if ok and has and ns.VersionSync.GetRemoteVersion then
			local okRemote, ver = pcall(ns.VersionSync.GetRemoteVersion, key)
			if okRemote then remote = ver end
		end
	end
	local shift = 0
	if type(remote) == "string" and remote ~= "" and r.up and r.icon then
		r.up:Show()
		r.icon:ClearAllPoints()
		r.icon:SetPoint("LEFT", 24, 0)
		r.updateTip = "New version available (v" .. remote .. ")"
		shift = 14
	else
		r.up:Hide()
		r.icon:ClearAllPoints()
		r.icon:SetPoint("LEFT", 10, 0)
		r.updateTip = nil
	end
	local switchOn = r.switch and r.switch:IsShown()
	r.text:SetWidth(width - (switchOn and 74 or 40) - shift)
end

local FAV_STEP = ROW_H + 2
local BAR_HOVER_DELAY = 0.2
local favMeta = { top = 0, count = 0, first = 0 }
local sideHover, sideHoverAt, barHeld = false, 0, false

local function SetRowY(r, y)
	r:ClearAllPoints()
	r:SetPoint("TOPLEFT", sidebarPane.child, "TOPLEFT", 0, -y)
end

local function CursorOnChild()
	local child = sidebarPane and sidebarPane.child
	if not child or not child.GetTop then return nil end
	local top = child:GetTop()
	if not top then return nil end
	local scale = child:GetEffectiveScale() or 1
	if scale == 0 then scale = 1 end
	local _, cy = GetCursorPosition()
	return top - (cy / scale)
end

local function FavoriteRows()
	local list = {}
	local i
	for i = favMeta.first, favMeta.first + favMeta.count - 1 do
		local r = rows[i]
		if r and r:IsShown() and r.isFavoriteRow then list[#list + 1] = r end
	end
	return list
end

function Win.BeginFavoriteDrag(row)
	if favDrag or not row or not row.isFavoriteRow or favMeta.count < 2 then return end
	local list = FavoriteRows()
	local index
	local i
	for i = 1, #list do
		if list[i] == row then index = i; break end
	end
	if not index then return end
	local cy = CursorOnChild()
	local rowY = favMeta.top + (index - 1) * FAV_STEP
	favDrag = {
		row = row,
		rows = list,
		index = index,
		target = index,
		grab = cy and (cy - rowY) or (ROW_H / 2),
		moved = false,
	}
	for i = 1, #list do
		list[i].dragY = favMeta.top + (i - 1) * FAV_STEP
	end
	row:SetFrameLevel((sidebarPane.child:GetFrameLevel() or 1) + 8)
	row.bg:SetVertexColor(1, 1, 1, 0.14)
	T.HideTooltip()
end

local function UpdateFavoriteDrag(elapsed)
	if not favDrag then return end
	local cy = CursorOnChild()
	if not cy then return end
	local y = cy - favDrag.grab
	local minY = favMeta.top
	local maxY = favMeta.top + (favMeta.count - 1) * FAV_STEP
	if y < minY then y = minY elseif y > maxY then y = maxY end
	if math.abs(y - (favMeta.top + (favDrag.index - 1) * FAV_STEP)) > 2 then
		favDrag.moved = true
	end
	SetRowY(favDrag.row, y)
	local target = floor((y - favMeta.top) / FAV_STEP + 0.5) + 1
	if target < 1 then target = 1 elseif target > favMeta.count then target = favMeta.count end
	favDrag.target = target
	local slot = 0
	local i
	local k = min(1, (elapsed or 0.02) * 18)
	for i = 1, #favDrag.rows do
		local r = favDrag.rows[i]
		if r ~= favDrag.row then
			slot = slot + 1
			if slot == target then slot = slot + 1 end
			local dest = favMeta.top + (slot - 1) * FAV_STEP
			r.dragY = (r.dragY or dest) + (dest - (r.dragY or dest)) * k
			SetRowY(r, r.dragY)
		end
	end
	local scroll = sidebarPane.scroll
	if scroll and scroll.GetTop and scroll.GetBottom then
		local top, bot = scroll:GetTop(), scroll:GetBottom()
		if top and bot then
			local scale = scroll:GetEffectiveScale() or 1
			if scale == 0 then scale = 1 end
			local _, cursorY = GetCursorPosition()
			cursorY = cursorY / scale
			local cur = sidebarPane:GetScroll() or 0
			if cursorY > top - 18 then
				sidebarPane:SetScroll(cur - 180 * (elapsed or 0.02))
			elseif cursorY < bot + 18 then
				sidebarPane:SetScroll(cur + 180 * (elapsed or 0.02))
			end
		end
	end
end

function Win.EndFavoriteDrag()
	if not favDrag then return end
	local drag = favDrag
	favDrag = nil
	drag.row.suppressClick = drag.moved and true or nil
	drag.row:SetFrameLevel(sidebarPane.child:GetFrameLevel() or 1)
	if drag.moved and drag.target ~= drag.index and ns.Features and ns.Features.SetFavoriteOrder then
		local ids = {}
		local i
		for i = 1, #drag.rows do ids[i] = drag.rows[i].id end
		local id = table.remove(ids, drag.index)
		table.insert(ids, drag.target, id)
		if not ns.Features.SetFavoriteOrder(ids) then Win.RefreshSidebar() end
	else
		Win.RefreshSidebar()
	end
end

local function CancelFavoriteDrag()
	if not favDrag then return end
	favDrag = nil
	if frame and frame:IsShown() then Win.RefreshSidebar() end
end

local function SidebarMouseOver()
	if not side or not side:IsShown() then return false end
	if barHeld and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
		barHeld = false
	end
	if barHeld then return true end
	return side.IsMouseOver and side:IsMouseOver() and true or false
end

local function UpdateSidebarChrome(elapsed)
	local over = SidebarMouseOver()
	if over ~= sideHover then
		sideHover = over
		sideHoverAt = GetTime()
	end
	if sidebarPane and sidebarPane.SetBarRevealed and (GetTime() - sideHoverAt) >= BAR_HOVER_DELAY then
		sidebarPane:SetBarRevealed(sideHover or barHeld)
	end
	if favDrag then UpdateFavoriteDrag(elapsed) end
end

function Win.RefreshSidebar()
	if not frame then return end
	if favDrag then favDrag = nil end
	local child = sidebarPane.child
	local width = SIDEBAR_W - 14
	local y, ri, ci = 8, 0, 0
	local function cat(name)
		ci = ci + 1
		local l = catLabels[ci]
		if not l then l = T.Text(child, 10, C.dim); l:SetWordWrap(false); catLabels[ci] = l end
		l:SetText(name:upper())
		l:SetWidth(width - 20)
		l:ClearAllPoints()
		l:SetPoint("TOPLEFT", child, "TOPLEFT", 10, -(y + 6))
		l:Show()
		y = y + 22
	end
	local function row(id, name, icon, isPlugin, tip, liveToggle, isFavoriteRow)
		ri = ri + 1
		local r = rows[ri]
		if not r then r = CreateRow(child); rows[ri] = r end
		r.id, r.isPlugin, r.tip = id, isPlugin, tip
		r.liveToggle = liveToggle and true or false
		r.isFavoriteRow = isFavoriteRow and true or false
		if r.isFavoriteRow then r:RegisterForDrag("LeftButton") else r:RegisterForDrag() end
		r:SetWidth(width)
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
		r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
		r.text:SetText(name)
		StyleRow(r)
		ApplyVersionMark(r, width)
		r:Show()
		y = y + ROW_H + 2
	end
	-- features from catalog (always listed); loaded plugins supply live adapters
	local cats, byCat, byIdRow = {}, {}, {}
	local function addFeature(id, name, icon, tip, category, liveToggle)
		local c = category or "Plugins"
		if not byCat[c] then byCat[c] = {}; cats[#cats + 1] = c end
		local entry = { id = id, name = name, icon = icon, tip = tip, liveToggle = liveToggle and true or false }
		tinsert(byCat[c], entry)
		byIdRow[id] = entry
	end
	local function DisplayOf(id, fallback)
		if ns.Features and ns.Features.DisplayName then
			local n = ns.Features.DisplayName(id)
			if type(n) == "string" and n ~= "" then return n end
		end
		return fallback
	end
	if ns.Features and ns.Features.Iterate then
		for _, f in ns.Features.Iterate() do
			local tip = f.desc or ""
			if not ns.Features.IsPresent(f.id) then
				tip = (tip ~= "" and (tip .. "\n\n") or "") .. "Addon folder missing: " .. tostring(f.addon)
			elseif not ns.Features.IsLoaded(f.id) then
				tip = (tip ~= "" and (tip .. "\n\n") or "") .. "Not loaded this session (enable and reload)."
			end
			addFeature(f.id, DisplayOf(f.id, f.name), f.icon, tip, f.category)
		end
		if ns.Features.IterateExtras then
			for _, f in ns.Features.IterateExtras() do
				if not (ns.Plugins and ns.Plugins.Find and ns.Plugins.Find(f.id)) then
					local tip = "Not loaded this session (enable and reload)."
					addFeature(f.id, DisplayOf(f.id, f.name), f.icon, tip, f.category)
				end
			end
		end
		if ns.Plugins and ns.Plugins.order then
			for _, P in ipairs(ns.Plugins.order) do
				if not ns.Features.Get(P.id) and type(P.ShowInMenu) == "function" then
					local okShow, show = pcall(P.ShowInMenu, P)
					if okShow and show then
						addFeature(P.id, DisplayOf(P.id, P.name), P.icon, P.desc, P.category, true)
					end
				end
			end
		end
	else
		for _, P in ipairs(ns.Plugins.order) do
			addFeature(P.id, DisplayOf(P.id, P.name), P.icon, P.desc, P.category)
		end
	end
	local favs = {}
	if ns.Features and ns.Features.FavoriteIds then
		local ids = ns.Features.FavoriteIds()
		local i
		for i = 1, #ids do
			local e = byIdRow[ids[i]]
			if e then favs[#favs + 1] = e end
		end
	end
	local firstCat = true
	favMeta.top, favMeta.count, favMeta.first = 0, 0, 0
	if #favs > 0 then
		cat("Favorites")
		favMeta.top = y
		favMeta.first = ri + 1
		favMeta.count = #favs
		for _, e in ipairs(favs) do row(e.id, e.name, e.icon, true, e.tip, e.liveToggle, true) end
		y = y + 10
		firstCat = false
	end
	local CAT_PRI = { General = 1, Combat = 2 }
	sort(cats, function(a, b)
		local pa, pb = CAT_PRI[a] or 100, CAT_PRI[b] or 100
		if pa ~= pb then return pa < pb end
		return a:lower() < b:lower()
	end)
	for _, c in ipairs(cats) do
		if not firstCat then y = y + 4 end
		firstCat = false
		cat(c)
		local list = byCat[c]
		sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
		for _, e in ipairs(list) do row(e.id, e.name, e.icon, true, e.tip, e.liveToggle) end
	end
	for i = ri + 1, #rows do rows[i]:Hide() end
	for i = ci + 1, #catLabels do catLabels[i]:Hide() end
	sidebarPane:SetContentHeight(y + 8)
end

local function StyleAllRows()
	for _, r in ipairs(rows) do if r:IsShown() then StyleRow(r) end end
end

---------------------------------------------------------------------------
-- window
---------------------------------------------------------------------------
-- Screen position of the title-bar corner, in UIParent coordinates.
local function ScreenTopLeft()
	local left, top = frame:GetLeft(), frame:GetTop()
	if not left or not top then return end
	local scale = frame:GetEffectiveScale() or 1
	local pScale = UIParent:GetEffectiveScale() or 1
	if pScale == 0 then pScale = 1 end
	return left * scale / pScale, top * scale / pScale
end

-- Re-anchor from the top-left so changing height keeps the title bar put.
-- Pass UIParent coords captured before SetUserPlaced(false); that call can restore the center anchor.
-- SetPoint offsets are in the window's own scale, so convert from UIParent space.
local function AnchorTopLeft(left, top)
	if not left or not top then
		left, top = ScreenTopLeft()
	end
	if not left or not top then return end
	local fs = frame:GetEffectiveScale() or 1
	local us = UIParent:GetEffectiveScale() or 1
	if fs == 0 then fs = 1 end
	frame:SetUserPlaced(false)
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * us / fs, top * us / fs)
end

local function SavePosition()
	local point, _, relPoint, x, y = frame:GetPoint(1)
	local w = ns.db.global.window
	w.point, w.relPoint, w.x, w.y = point, relPoint, x, y
end

local function RestorePosition()
	frame:ClearAllPoints()
	local w = ns.db and ns.db.global.window
	if w and w.point then
		frame:SetPoint(w.point, UIParent, w.relPoint or w.point, w.x or 0, w.y or 0)
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
	end
end

function Win.ResetPosition()
	local w = ns.db.global.window
	w.point, w.relPoint, w.x, w.y = nil, nil, nil, nil
	if frame then RestorePosition() end
end

function Win.ApplyScale()
	if frame and ns.db then
		local s = tonumber(ns.db.profile.general.scale) or 1
		if s < 0.5 then s = 0.5 elseif s > 2 then s = 2 end
		frame:SetScale(s)
	end
end

local function CloseButton(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetWidth(26); b:SetHeight(26)
	b.bg = T.Tex(b, "BACKGROUND", { 1, 1, 1, 0 }); b.bg:SetAllPoints()
	b.text = T.Text(b, 16, C.dim)
	b.text:SetPoint("CENTER", 0, 1)
	b.text:SetText("x")
	b:SetScript("OnEnter", function(self) self.bg:SetVertexColor(0.9, 0.25, 0.25, 0.8); self.text:SetTextColor(1, 1, 1) end)
	b:SetScript("OnLeave", function(self) self.bg:SetVertexColor(1, 1, 1, 0); self.text:SetTextColor(unpack(C.dim)) end)
	b:SetScript("OnClick", function() Win.Close() end)
	return b
end

-- Same as double-clicking the title bar: collapse to / expand from window-compact.
local function ToggleWindowCompact()
	if compact == "drag" then
		-- Drag mode: match single-click on the title bar (exit drag).
		if type(compactOnToggle) == "function" then
			PlaySound("igMainMenuOptionCheckBoxOn")
			U.SafeCall(compactOnToggle)
		end
		return
	end
	PlaySound("igMainMenuOptionCheckBoxOn")
	if compact == "window" then
		Win.SetCompactHeader(false)
	else
		Win.SetCompactHeader(true, { mode = "window" })
	end
end

local function MinimizeButton(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetWidth(26); b:SetHeight(26)
	b.bg = T.Tex(b, "BACKGROUND", { 1, 1, 1, 0 }); b.bg:SetAllPoints()
	b.text = T.Text(b, 16, C.dim)
	b.text:SetPoint("CENTER", 0, 2)
	b.text:SetText("_")
	b.glyph = CreateFrame("Frame", nil, b)
	b.glyph:SetWidth(9)
	b.glyph:SetHeight(9)
	b.glyph:SetPoint("CENTER", 0, 0)
	b.glyph:EnableMouse(false)
	b.glyph.edges = {
		T.Tex(b.glyph, "OVERLAY", C.dim),
		T.Tex(b.glyph, "OVERLAY", C.dim),
		T.Tex(b.glyph, "OVERLAY", C.dim),
		T.Tex(b.glyph, "OVERLAY", C.dim),
	}
	b.glyph.edges[1]:SetPoint("TOPLEFT"); b.glyph.edges[1]:SetPoint("TOPRIGHT"); b.glyph.edges[1]:SetHeight(1)
	b.glyph.edges[2]:SetPoint("BOTTOMLEFT"); b.glyph.edges[2]:SetPoint("BOTTOMRIGHT"); b.glyph.edges[2]:SetHeight(1)
	b.glyph.edges[3]:SetPoint("TOPLEFT"); b.glyph.edges[3]:SetPoint("BOTTOMLEFT"); b.glyph.edges[3]:SetWidth(1)
	b.glyph.edges[4]:SetPoint("TOPRIGHT"); b.glyph.edges[4]:SetPoint("BOTTOMRIGHT"); b.glyph.edges[4]:SetWidth(1)
	b.glyph:Hide()
	b:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(1, 1, 1, 0.12)
		self.text:SetTextColor(1, 1, 1)
		local i
		for i = 1, 4 do self.glyph.edges[i]:SetVertexColor(1, 1, 1, 1) end
		T.Tooltip(self, compact and "Expand" or "Minimize", "Collapse or expand the window (same as double-clicking the title bar).")
	end)
	b:SetScript("OnLeave", function(self)
		self.bg:SetVertexColor(1, 1, 1, 0)
		self.text:SetTextColor(unpack(C.dim))
		local i
		for i = 1, 4 do self.glyph.edges[i]:SetVertexColor(unpack(C.dim)) end
		T.HideTooltip()
	end)
	b:SetScript("OnClick", function()
		suppressHeaderClick = true
		ToggleWindowCompact()
	end)
	return b
end

local ABOUT_GEAR = "Interface\\AddOns\\MLO\\media\\icon-gear"
local PROFILES_BOOK = "Interface\\Icons\\INV_Misc_Book_09"
local TITLE_ICON_IDLE = { 0.62, 0.72, 0.82 }
local TITLE_ICON_HOVER = { 0.82, 0.88, 0.94 }

local function TitleIconButton(parent, texture, tipTitle, pageId, tint, crop)
	local b = CreateFrame("Button", nil, parent)
	b:SetWidth(22); b:SetHeight(22)
	b.pageId = pageId
	b.tipTitle = tipTitle
	b.bg = T.Tex(b, "BACKGROUND", { 1, 1, 1, 0 }); b.bg:SetAllPoints()
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetTexture(texture)
	b.icon:SetWidth(16); b.icon:SetHeight(16)
	b.icon:SetPoint("CENTER", 0, 0)
	if crop ~= false then
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	if tint then
		b.icon:SetVertexColor(tint[1], tint[2], tint[3], 1)
	end
	b.up = b:CreateTexture(nil, "OVERLAY")
	b.up:SetTexture("Interface\\Buttons\\Arrow-Up-Up")
	b.up:SetWidth(10); b.up:SetHeight(10)
	b.up:SetVertexColor(0.35, 0.85, 0.45, 1)
	b.up:SetPoint("TOPRIGHT", 2, 2)
	b.up:Hide()
	b:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(1, 1, 1, 0.12)
		if tint then
			self.icon:SetVertexColor(TITLE_ICON_HOVER[1], TITLE_ICON_HOVER[2], TITLE_ICON_HOVER[3], 1)
		else
			self.icon:SetVertexColor(1, 1, 1, 1)
		end
		local tip = self.updateTip
		T.Tooltip(self, self.tipTitle, tip)
	end)
	b:SetScript("OnLeave", function(self)
		if ns.Window and ns.Window.StyleTitleButtons then ns.Window.StyleTitleButtons() end
		T.HideTooltip()
	end)
	b:SetScript("OnClick", function(self)
		suppressHeaderClick = true
		PlaySound("igMainMenuOptionCheckBoxOn")
		if compact then Win.SetCompactHeader(false) end
		Win.Select(self.pageId)
	end)
	return b
end

function Win.StyleTitleButtons()
	if not header then return end
	local function style(btn, selectedPage)
		if not btn then return end
		local on = selected == selectedPage
		btn.bg:SetVertexColor(1, 1, 1, on and 0.14 or 0)
		if btn.tint then
			local c = on and TITLE_ICON_HOVER or TITLE_ICON_IDLE
			btn.icon:SetVertexColor(c[1], c[2], c[3], 1)
		else
			if on then btn.icon:SetVertexColor(1, 1, 1, 1) else btn.icon:SetVertexColor(0.85, 0.85, 0.88, 1) end
		end
	end
	style(header.aboutBtn, "__general")
	style(header.profilesBtn, "__profiles")
	if header.aboutBtn then
		local remote = nil
		if ns.VersionSync and ns.VersionSync.HasUpdate then
			local ok, has = pcall(ns.VersionSync.HasUpdate, "hub")
			if ok and has and ns.VersionSync.GetRemoteVersion then
				local okRemote, ver = pcall(ns.VersionSync.GetRemoteVersion, "hub")
				if okRemote then remote = ver end
			end
		end
		if type(remote) == "string" and remote ~= "" then
			header.aboutBtn.up:Show()
			header.aboutBtn.updateTip = "New version available (v" .. remote .. ")"
		else
			header.aboutBtn.up:Hide()
			header.aboutBtn.updateTip = nil
		end
	end
end

function Win.Build()
	if frame then return frame end
	frame = CreateFrame("Frame", "MLOMainFrame", UIParent)
	frame:Hide()
	frame:SetWidth(WIDTH); frame:SetHeight(HEIGHT)
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	T.Backdrop(frame, C.bg, C.border)

	-- Auto-hide while in combat; restore when combat ends (unless closed manually).
	frame:RegisterEvent("PLAYER_REGEN_DISABLED")
	frame:RegisterEvent("PLAYER_REGEN_ENABLED")
	frame:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			if frame:IsShown() then
				combatHidden = true
				frame:Hide()
				if ns.FasterKeyPress and ns.FasterKeyPress.CancelListen then
					ns.FasterKeyPress.CancelListen()
				end
			end
		elseif event == "PLAYER_REGEN_ENABLED" then
			if combatHidden then
				combatHidden = false
				frame:Show()
				if dirty then Win.RefreshAll() end
			end
		end
	end)

	local top = T.Tex(frame, "OVERLAY")
	top:SetHeight(2)
	top:SetPoint("TOPLEFT", 1, -1); top:SetPoint("TOPRIGHT", -1, -1)
	T.OnAccent(top, function(self, r, g, b) self:SetVertexColor(r, g, b, 1) end)

	-- header (drag handle; in compact mode, click also fires compactOnToggle)
	header = CreateFrame("Frame", nil, frame)
	header:SetPoint("TOPLEFT", 1, -3); header:SetPoint("TOPRIGHT", -1, -3)
	header:SetHeight(HEADER_H - 3)
	header.bg = T.Tex(header, "BACKGROUND", C.header); header.bg:SetAllPoints()
	header:EnableMouse(true)
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnDragStart", function()
		headerDragged = false
		frame:StartMoving()
	end)
	header:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		local left, top = ScreenTopLeft()
		AnchorTopLeft(left, top)
		headerDragged = true
		SavePosition()
	end)
	header:SetScript("OnMouseUp", function(self, button)
		if button ~= "LeftButton" then return end
		if headerDragged then
			headerDragged = false
			lastHeaderClick = 0
			return
		end
		if suppressHeaderClick then
			suppressHeaderClick = false
			lastHeaderClick = 0
			return
		end
		local now = GetTime()
		local isDbl = (now - lastHeaderClick) <= DBL_CLICK
		lastHeaderClick = isDbl and 0 or now
		if compact == "drag" then
			-- single click exits drag compact (button or title bar)
			if type(compactOnToggle) == "function" then
				PlaySound("igMainMenuOptionCheckBoxOn")
				U.SafeCall(compactOnToggle)
			end
			return
		end
		if not isDbl then return end
		ToggleWindowCompact()
	end)
	header.title = T.Text(header, 16)
	header.title:SetPoint("LEFT", 14, 0)
	T.OnAccent(header.title, function(self) self:SetText("|cff" .. ns.accentHex .. "MLO|r") end)
	header.version = T.Text(header, 11, C.dim)
	header.version:SetPoint("BOTTOMLEFT", header.title, "BOTTOMRIGHT", 8, 1)
	header.version:SetText("v" .. MLO.version .. "  -  by Sorcher @ Icecrown")
	header.close = CloseButton(header)
	header.close:SetPoint("RIGHT", -6, 0)
	header.minimize = MinimizeButton(header)
	header.minimize:SetPoint("RIGHT", header.close, "LEFT", 0, 0)
	header.profilesBtn = TitleIconButton(header, PROFILES_BOOK, "MLO Profiles", "__profiles")
	header.profilesBtn:SetPoint("RIGHT", header.minimize, "LEFT", -12, 0)
	header.aboutBtn = TitleIconButton(header, ABOUT_GEAR, "MLO Settings", "__general", TITLE_ICON_IDLE, false)
	header.aboutBtn.tint = true
	header.aboutBtn:SetPoint("RIGHT", header.profilesBtn, "LEFT", -2, 0)
	Win.StyleTitleButtons()

	compactBtn = CreateFrame("Button", nil, header)
	compactBtn:SetWidth(168); compactBtn:SetHeight(24)
	compactBtn:SetPoint("CENTER", header, "CENTER", 0, 0)
	T.Backdrop(compactBtn, C.widget, C.border)
	compactBtn.text = T.Text(compactBtn, 12)
	compactBtn.text:SetPoint("CENTER", 0, 0)
	compactBtn.text:SetText("Toggle drag mode")
	T.OnAccent(compactBtn, function(self, r, g, b) self:SetBackdropBorderColor(r, g, b, 1) end)
	compactBtn:SetScript("OnEnter", function(self)
		self:SetBackdropColor(unpack(C.widgetHover))
		T.Tooltip(self, self.tipTitle or "Drag mode", self.tipText or "Click to lock icon positions and restore the window. You can also click the title bar.")
	end)
	compactBtn:SetScript("OnLeave", function(self)
		self:SetBackdropColor(unpack(C.widget))
		T.HideTooltip()
	end)
	compactBtn:SetScript("OnClick", function()
		suppressHeaderClick = true
		PlaySound("igMainMenuOptionCheckBoxOn")
		if type(compactOnToggle) == "function" then U.SafeCall(compactOnToggle) end
	end)
	compactBtn:Hide()

	hline = T.Tex(frame, "ARTWORK", C.border)
	hline:SetHeight(1)
	hline:SetPoint("TOPLEFT", header, "BOTTOMLEFT"); hline:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT")

	-- sidebar
	side = CreateFrame("Frame", nil, frame)
	side:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -1)
	side:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
	side:SetWidth(SIDEBAR_W)
	side.bg = T.Tex(side, "BACKGROUND", C.sidebar); side.bg:SetAllPoints()
	sline = T.Tex(frame, "ARTWORK", C.border)
	sline:SetWidth(1)
	sline:SetPoint("TOPLEFT", side, "TOPRIGHT"); sline:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT")
	sidebarPane = W.CreateScrollPane(side)
	sidebarPane.scroll:SetPoint("TOPLEFT", 4, -2)
	sidebarPane.scroll:SetPoint("BOTTOMRIGHT", -10, 4)
	sidebarPane:SetAutoHideBar(true)
	sidebarPane.bar:HookScript("OnMouseDown", function() barHeld = true end)
	sidebarPane.bar:HookScript("OnMouseUp", function() barHeld = false end)
	side:EnableMouse(true)
	side:SetScript("OnUpdate", function(_, elapsed) UpdateSidebarChrome(elapsed) end)

	-- content
	content = CreateFrame("Frame", nil, frame)
	content:SetPoint("TOPLEFT", side, "TOPRIGHT", 1, 0)
	content:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
	content.bg = T.Tex(content, "BACKGROUND", C.panel); content.bg:SetAllPoints()
	contentPane = W.CreateScrollPane(content)
	contentPane.scroll:SetPoint("TOPLEFT", 0, -2)
	contentPane.scroll:SetPoint("BOTTOMRIGHT", -12, 2)

	-- bottom banner: settings reload, or conflict (disable other addon + reload)
	banner = CreateFrame("Frame", nil, content)
	banner:SetHeight(36)
	banner:SetPoint("BOTTOMLEFT", 0, 0); banner:SetPoint("BOTTOMRIGHT", 0, 0)
	banner:SetFrameLevel(content:GetFrameLevel() + 20)
	T.Backdrop(banner, { 0.25, 0.08, 0.08, 0.95 }, C.border)
	banner:EnableMouse(true)
	banner.mode = nil
	banner.conflictAddons = nil
	banner.text = T.Text(banner, 12)
	banner.text:SetPoint("LEFT", 12, 0)
	banner.text:SetPoint("RIGHT", -108, 0)
	banner.text:SetWordWrap(true)
	banner.text:SetJustifyH("LEFT")
	banner.text:SetText("Some changes need a UI reload to take effect.")
	local rb = CreateFrame("Button", nil, banner)
	banner.button = rb
	rb:SetWidth(90); rb:SetHeight(22)
	rb:SetPoint("RIGHT", -8, 0)
	T.Backdrop(rb, C.widget, C.border)
	rb.text = T.Text(rb, 12); rb.text:SetPoint("CENTER"); rb.text:SetText("Reload UI")
	rb:SetScript("OnEnter", function(self) self:SetBackdropColor(unpack(C.widgetHover)) end)
	rb:SetScript("OnLeave", function(self) self:SetBackdropColor(unpack(C.widget)) end)
	rb:SetScript("OnClick", function()
		Win.RememberForReload()
		if banner.mode == "conflict" and banner.conflictAddons then
			MLO.DisableAddonsAndReload(banner.conflictAddons)
		else
			ReloadUI()
		end
	end)
	banner:Hide()

	ns.Renderer.Init(contentPane)

	frame:SetScript("OnShow", function()
		PlaySound("igCharacterInfoOpen")
		if dirty then dirty = false; Win.RefreshAll() end
		MLO:SendMessage("MLO_WindowShown")
	end)
	frame:SetScript("OnHide", function()
		PlaySound("igCharacterInfoClose")
		W.ClosePopup()
		if W.CloseRenamePopup then W.CloseRenamePopup() end
		CancelFavoriteDrag()
		barHeld = false
		sideHover = false
		if sidebarPane and sidebarPane.SetBarRevealed then sidebarPane:SetBarRevealed(false) end
		T.HideTooltip()
		-- Combat auto-hide must not cancel drag-compact; restore after regen.
		if compact and not combatHidden then
			local dismiss = compactDismiss
			Win.SetCompactHeader(false)
			if type(dismiss) == "function" then U.SafeCall(dismiss) end
		end
		MLO:SendMessage("MLO_WindowHidden")
	end)
	tinsert(UISpecialFrames, "MLOMainFrame")

	RestorePosition()
	Win.ApplyScale()
	return frame
end

local function FormatConflictText(names)
	local bold = {}
	for i, name in ipairs(names) do
		bold[i] = "|cffffffff" .. tostring(name) .. "|r"
	end
	local joined
	if #bold == 1 then
		joined = bold[1]
	elseif #bold == 2 then
		joined = bold[1] .. " and " .. bold[2]
	else
		joined = table.concat(bold, ", ", 1, #bold - 1) .. ", and " .. bold[#bold]
	end
	return "This feature replaces " .. joined .. ", please click reload UI to disable it:"
end

local function UpdateBanner()
	if not banner or compact then return end
	local a = Adapter(selected)
	local enabled = a and a.isPlugin and ((a.IsEnabled and a:IsEnabled()) or (ns.Features and ns.Features.IsEnabled(a.id)))
	local running = a and a.isPlugin and a.IsRunning and a:IsRunning()
	local conflicts = (enabled or running) and a and MLO.GetPluginConflictAddons(a.id)
	if conflicts and #conflicts > 0 then
		banner.mode = "conflict"
		banner.conflictAddons = conflicts
		banner.text:SetText(FormatConflictText(conflicts))
		banner:Show()
		return
	end
	banner.conflictAddons = nil
	if ns.needsReload then
		banner.mode = "reload"
		banner.text:SetText("Some changes need a UI reload to take effect.")
		banner:Show()
	else
		banner.mode = nil
		banner:Hide()
	end
end

function Win.ShowReloadBanner()
	ns.needsReload = true
	UpdateBanner()
end

function Win.UpdateReloadBanner()
	UpdateBanner()
end

function Win.RememberForReload()
	if not ns.db then return end
	local w = ns.db.global.window
	local page = selected
	local cur = ns.Renderer and ns.Renderer.Current and ns.Renderer.Current()
	if cur and cur.id then page = cur.id end
	w.lastPage = page or w.lastPage or "__general"
	if ns.Renderer and ns.Renderer.GetActiveTabId then
		local a = Adapter(w.lastPage)
		w.lastTab = (a and ns.Renderer.GetActiveTabId(a)) or nil
	end
	-- Use 1 (not true): AceDB strips values that equal defaults; default is false
	w.restoreOpen = 1
end

function Win.TryRestoreAfterReload()
	if not ns.db then return end
	local w = ns.db.global.window
	if not w.restoreOpen then return end
	w.restoreOpen = false
	local page = w.lastPage or "__general"
	local tab = w.lastTab
	Win.Open(page, tab)
end

function Win.Select(id, fromFavorite)
	if not frame then return end
	local a = Adapter(id)
	if not a then id = "__general"; a = ns.Pages.General end
	selected = id
	if fromFavorite ~= nil then
		selectedFromFavorite = fromFavorite and true or false
	else
		selectedFromFavorite = IsFavoriteId(id)
	end
	if ns.db then
		ns.db.global.window.lastPage = id
		if ns.Renderer and ns.Renderer.GetActiveTabId then
			ns.db.global.window.lastTab = ns.Renderer.GetActiveTabId(a)
		end
	end
	StyleAllRows()
	Win.StyleTitleButtons()
	ns.Renderer.Render(a)
	UpdateBanner()
	if id and ns.VersionSync and ns.VersionSync.MarkSeen then
		pcall(ns.VersionSync.MarkSeen, id)
	end
	MLO:SendMessage("MLO_WindowPage", selected)
end

function Win.Open(id, tabId)
	if not ns.db then return end
	Win.Build()
	if compact then Win.SetCompactHeader(false) end
	local first = not frame:IsShown()
	combatHidden = false
	frame:Show()
	Win.RefreshSidebar()
	local page = id or (first and (ns.db.global.window.lastPage or selected)) or nil
	if page then
		if tabId and ns.Renderer and ns.Renderer.SetActiveTabId then
			ns.Renderer.SetActiveTabId(page, tabId)
		end
		Win.Select(page)
	else
		UpdateBanner()
	end
end

function Win.Close()
	combatHidden = false
	if frame then frame:Hide() end
end

function Win.Toggle()
	if frame and frame:IsShown() then Win.Close() else Win.Open() end
end

function Win.IsShown() return frame and frame:IsShown() or false end

function Win.IsCompactHeader()
	return compact and true or false
end

function Win.GetCompactMode()
	return compact
end

local DRAG_TIP = "Click to lock icon positions and restore the window. You can also click the title bar."

local function ShowDragButton(opts, already)
	if not compactBtn then return end
	opts = opts or {}
	if opts.label then
		compactBtn.text:SetText(opts.label)
	elseif not already then
		compactBtn.text:SetText("Toggle drag mode")
	end
	if opts.tipTitle or not already then
		compactBtn.tipTitle = opts.tipTitle or "Drag mode"
		compactBtn.tipText = opts.tipText or DRAG_TIP
	end
	compactBtn:Show()
end

-- Collapse to the top title bar. opts.mode = "drag" | "window" (default "drag").
-- Drag mode: centered toggle button; single-click title/button calls opts.onToggle.
-- Window mode: title stays; double-click title bar expands (no button).
-- opts.onDismiss runs if Esc / x closes while compact.
-- opts.label, opts.tipTitle and opts.tipText replace the center button text.
function Win.SetCompactHeader(on, opts)
	Win.Build()
	opts = opts or {}
	local mode = opts.mode or "drag"
	local want = on and mode or false
	if on then
		compactOnToggle = opts.onToggle
		compactDismiss = opts.onDismiss
	else
		compactOnToggle = nil
		compactDismiss = nil
	end
	if compact == want then
		if want == "drag" then ShowDragButton(opts, true) end
		return
	end
	compact = want
	if want then
		side:Hide()
		content:Hide()
		sline:Hide()
		hline:Hide()
		if banner then banner:Hide() end
		if want == "drag" then
			header.title:Hide()
			header.version:Hide()
			ShowDragButton(opts, false)
		else
			header.title:Show()
			header.version:Show()
			compactBtn:Hide()
		end
		local left, top = ScreenTopLeft()
		AnchorTopLeft(left, top)
		frame:SetHeight(COMPACT_H)
		frame:Show()
	else
		compactBtn:Hide()
		header.title:Show()
		header.version:Show()
		side:Show()
		content:Show()
		sline:Show()
		hline:Show()
		local left, top = ScreenTopLeft()
		AnchorTopLeft(left, top)
		frame:SetHeight(HEIGHT)
		UpdateBanner()
	end
	MLO:SendMessage("MLO_WindowCompact", compact or false)
	if header and header.minimize then
		local collapsed = compact and true or false
		if collapsed then
			header.minimize.text:Hide()
			header.minimize.glyph:Show()
		else
			header.minimize.text:Show()
			header.minimize.glyph:Hide()
		end
	end
	if ns.db then SavePosition() end
end

function Win.RefreshAll()
	if not frame then return end
	if not frame:IsShown() then dirty = true return end
	Win.RefreshSidebar()
	if not Adapter(selected) then selected = "__general" end
	Win.StyleTitleButtons()
	ns.Renderer.Render(Adapter(selected), true)
	UpdateBanner()
end

function Win.OnPluginsChanged()
	if not frame then return end
	if not frame:IsShown() then dirty = true return end
	Win.RefreshSidebar()
	UpdateBanner()
end

function Win.OnVersionsChanged()
	if not frame then return end
	-- A notice that arrives while this page is open has been seen.
	if frame:IsShown() and selected and ns.VersionSync and ns.VersionSync.MarkSeen then
		pcall(ns.VersionSync.MarkSeen, selected)
	end
	Win.RefreshSidebar()
	Win.StyleTitleButtons()
	if ns.Renderer and ns.Renderer.RefreshVersion then
		ns.Renderer.RefreshVersion()
	end
end

function Win.OnPluginStateChanged(P)
	if not frame or not frame:IsShown() then return end
	Win.RefreshSidebar()
	local cur = ns.Renderer.Current()
	if cur == P then ns.Renderer.RefreshStates() end
	UpdateBanner()
end

-- keep the open page in sync with changes made elsewhere (slash, plugin code)
local listener = {}
function listener:OnSetting(event, id)
	if not frame or not frame:IsShown() then return end
	local cur = ns.Renderer.Current()
	if cur and cur.id == id then ns.Renderer.RefreshStates() end
end
function listener:OnState(event, id)
	local a = Adapter(id)
	if a then Win.OnPluginStateChanged(a) end
end
function listener:OnProfile()
	-- Profile copy/switch/reset needs Reload UI; do not clear a pending banner.
	if ns.needsReload then
		UpdateBanner()
	end
end
MLO.RegisterMessage(listener, "MLO_SettingChanged", "OnSetting")
MLO.RegisterMessage(listener, "MLO_PluginEnabled", "OnState")
MLO.RegisterMessage(listener, "MLO_PluginDisabled", "OnState")
MLO.RegisterMessage(listener, "MLO_ProfileChanged", "OnProfile")

local function MouseOver(obj)
	if not obj or not obj.IsMouseOver then return false end
	local ok, over = pcall(obj.IsMouseOver, obj)
	return ok and over and true or false
end

local function BelongsToMLO(obj)
	local guard = 0
	while obj and guard < 40 do
		if obj == frame or obj.mloUI then return true end
		local name = obj.GetName and obj:GetName()
		if name == "MLOMainFrame" or (type(name) == "string" and name:find("^MLO") == 1) then
			return true
		end
		obj = obj.GetParent and obj:GetParent()
		guard = guard + 1
	end
	return false
end

function Win.ClearEditFocusIfClickOutside()
	if type(GetCurrentKeyBoardFocus) ~= "function" then return end
	local edit = GetCurrentKeyBoardFocus()
	if not edit or not edit.ClearFocus or not edit.HasFocus then return end
	if not edit:HasFocus() then return end
	if not BelongsToMLO(edit) then return end
	if MouseOver(edit) then return end
	if ns.Autocomplete and ns.Autocomplete.MouseOverPanel and ns.Autocomplete.MouseOverPanel(edit) then
		return
	end
	edit:ClearFocus()
end

local focusWatch = CreateFrame("Frame")
local mouseWasDown = false
focusWatch:SetScript("OnUpdate", function()
	if type(IsMouseButtonDown) ~= "function" then return end
	local down = IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")
	if down and not mouseWasDown then
		Win.ClearEditFocusIfClickOutside()
	end
	mouseWasDown = down and true or false
end)
