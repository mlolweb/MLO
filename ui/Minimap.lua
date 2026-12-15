-- MLO - ui/Minimap.lua: custom draggable minimap button
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U, T = ns.MLO, ns.Util, ns.Theme

local MM = {}
ns.Minimap = MM

local cos, sin, rad, deg, atan2, abs, max = math.cos, math.sin, math.rad, math.deg, math.atan2, math.abs, math.max
local button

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
		if btn == "RightButton" then MLO:OpenWindow("__general") else MLO:ToggleWindow() end
	end)
	button:SetScript("OnMouseDown", function(self) self.icon:SetTexCoord(0.12, 0.88, 0.12, 0.88) end)
	button:SetScript("OnMouseUp", function(self) self.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end)
	button:SetScript("OnDragStart", function(self)
		self:LockHighlight()
		self:SetScript("OnUpdate", OnDragUpdate)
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
		GameTooltip:AddLine("Right-click: General settings", 0.85, 0.85, 0.9)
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
	if G().minimap.hide then button:Hide() else button:Show(); MM.Position() end
end

function MM.Toggle()
	local m = G().minimap
	m.hide = not m.hide
	MM.Update()
	MLO:Print("Minimap button " .. (m.hide and "hidden. Type /mlo minimap to show it again." or "shown."))
	if ns.Window then ns.Window.RefreshAll() end
end
