-- MLO - ui/Minimap.lua: custom draggable minimap button
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, T = ns.MLO, ns.Theme

local MM = {}
ns.Minimap = MM

local cos, sin, rad, deg, atan2, abs, max = math.cos, math.sin, math.rad, math.deg, math.atan2, math.abs, math.max
local insert = table.insert
local button, menu, catcher
local TITLE_H, ROW_H, PAD, MIN_W = 22, 20, 8, 128

local function G() return ns.db.profile.general end

function MM.Position()
	if not button then return end
	local angle = tonumber(G().minimap.angle) or 200
	local x, y = cos(rad(angle)), sin(rad(angle))
	local r = (Minimap:GetWidth() or 140) / 2 + 10
	local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
	if shape == "SQUARE" then
		local m = max(abs(x), abs(y))
		if m > 0 then x, y = x / m, y / m end
		r = (Minimap:GetWidth() or 140) / 2 + 4
	end
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", x * r, y * r)
end

local function OnDragUpdate()
	local mx, my = Minimap:GetCenter()
	local px, py = GetCursorPosition()
	local s = Minimap:GetEffectiveScale()
	px, py = px / s, py / s
	G().minimap.angle = deg(atan2(py - my, px - mx)) % 360
	MM.Position()
end

local function CloseMenu()
	if menu then menu:Hide() end
	if catcher then catcher:Hide() end
end

local function FavoriteIds()
	if ns.Features and ns.Features.FavoriteIds then
		return ns.Features.FavoriteIds()
	end
	return {}
end

local function DisplayName(id)
	if ns.Features and ns.Features.DisplayName then
		local n = ns.Features.DisplayName(id)
		if type(n) == "string" and n ~= "" then return n end
	end
	return id
end

local function CreateRow()
	local r = CreateFrame("Button", nil, menu)
	r:SetHeight(ROW_H)
	r.hl = T.Tex(r, "BACKGROUND", { 1, 1, 1, 0.07 })
	r.hl:SetAllPoints()
	r.hl:Hide()
	r.mark = T.Tex(r, "ARTWORK")
	r.mark:SetWidth(3)
	r.mark:SetPoint("TOPLEFT")
	r.mark:SetPoint("BOTTOMLEFT")
	T.OnAccent(r, function(self, cr, cg, cb) self.mark:SetVertexColor(cr, cg, cb, 1) end)
	r.text = T.Text(r, 12)
	r.text:SetWordWrap(false)
	r.text:SetPoint("LEFT", 10, 0)
	r.text:SetPoint("RIGHT", -6, 0)
	r:SetScript("OnEnter", function(self) self.hl:Show() end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() end)
	r:SetScript("OnClick", function(self)
		local id = self.fid
		CloseMenu()
		if id then MLO:OpenWindow(id) end
	end)
	return r
end

local function BuildMenu()
	if menu then return end
	catcher = CreateFrame("Button", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("FULLSCREEN_DIALOG")
	catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	catcher:Hide()
	catcher:SetScript("OnClick", CloseMenu)

	menu = CreateFrame("Frame", "MLOMinimapQuickMenu", UIParent)
	menu:SetFrameStrata("FULLSCREEN_DIALOG")
	menu:SetFrameLevel(catcher:GetFrameLevel() + 5)
	menu:SetClampedToScreen(true)
	menu:EnableMouse(true)
	T.Backdrop(menu, T.colors.panel, T.colors.border)
	menu.title = T.Text(menu, 12, T.colors.dim)
	menu.title:SetText("Quick access")
	menu.title:SetPoint("TOPLEFT", PAD, -6)
	menu.rows = {}
	menu:Hide()
	menu:SetScript("OnHide", function()
		if catcher then catcher:Hide() end
	end)
	if UISpecialFrames then
		insert(UISpecialFrames, "MLOMinimapQuickMenu")
	end
end

local function LayoutMenu()
	local ids = FavoriteIds()
	local n = #ids
	local i
	for i = 1, n do
		if not menu.rows[i] then menu.rows[i] = CreateRow() end
	end
	local width = MIN_W
	local titleW = (menu.title:GetStringWidth() or 0) + PAD * 2
	if titleW > width then width = titleW end
	for i = 1, n do
		local r = menu.rows[i]
		r.fid = ids[i]
		r.text:SetText(DisplayName(ids[i]))
		local w = (r.text:GetStringWidth() or 0) + 20
		if w > width then width = w end
	end
	for i = n + 1, #menu.rows do
		menu.rows[i].fid = nil
		menu.rows[i]:Hide()
	end
	menu:SetWidth(width)
	menu:SetHeight(6 + TITLE_H + n * ROW_H + 6)
	menu.title:ClearAllPoints()
	menu.title:SetPoint("TOPLEFT", PAD, -6)
	for i = 1, n do
		local r = menu.rows[i]
		local y = -(6 + TITLE_H) - (i - 1) * ROW_H
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 1, y)
		r:SetPoint("TOPRIGHT", -1, y)
		r:Show()
	end
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
end

function MM.ToggleQuickAccess()
	local ids = FavoriteIds()
	if #ids == 0 then
		CloseMenu()
		MLO:OpenWindow("__general")
		return
	end
	BuildMenu()
	if menu:IsShown() then
		CloseMenu()
		return
	end
	LayoutMenu()
	T.HideTooltip()
	catcher:Show()
	menu:Show()
end

local function Create()
	button = CreateFrame("Button", "MLOMinimapButton", Minimap)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:SetWidth(31); button:SetHeight(31)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton", "RightButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local overlay = button:CreateTexture(nil, "OVERLAY")
	overlay:SetWidth(53); overlay:SetHeight(53)
	overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	overlay:SetPoint("TOPLEFT")
	local bg = button:CreateTexture(nil, "BACKGROUND")
	bg:SetWidth(20); bg:SetHeight(20)
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetPoint("TOPLEFT", 7, -5)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetWidth(17); icon:SetHeight(17)
	icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	icon:SetPoint("TOPLEFT", 7, -6)
	button.icon = icon
	button:SetScript("OnClick", function(self, btn)
		if btn == "RightButton" then
			MM.ToggleQuickAccess()
		else
			CloseMenu()
			MLO:ToggleWindow()
		end
	end)
	button:SetScript("OnMouseDown", function(self) self.icon:SetTexCoord(0.12, 0.88, 0.12, 0.88) end)
	button:SetScript("OnMouseUp", function(self) self.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end)
	button:SetScript("OnDragStart", function(self)
		self:LockHighlight()
		self:SetScript("OnUpdate", OnDragUpdate)
		CloseMenu()
		T.HideTooltip()
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
		self:UnlockHighlight()
		self.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("|cff" .. ns.accentHex .. "MLO|r  v" .. MLO.version)
		GameTooltip:AddLine("Left-click: toggle window", 0.85, 0.85, 0.9)
		GameTooltip:AddLine("Right-click: Quick access", 0.85, 0.85, 0.9)
		GameTooltip:AddLine("Drag: move button", 0.85, 0.85, 0.9)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", T.HideTooltip)
end

function MM.Init()
	if not button then Create() end
	MM.Update()
end

function MM.Update()
	if not button or not ns.db then return end
	if G().minimap.hide then
		CloseMenu()
		button:Hide()
	else
		button:Show()
		MM.Position()
	end
end

function MM.Toggle()
	local m = G().minimap
	m.hide = not m.hide
	MM.Update()
	MLO:Print("Minimap button " .. (m.hide and "hidden. Type /mlo minimap to show it again." or "shown."))
	if ns.Window then ns.Window.RefreshAll() end
end
