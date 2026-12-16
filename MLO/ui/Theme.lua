-- MLO - ui/Theme.lua: colours, fonts, backdrops, live accent
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U = ns.MLO, ns.Util

local T = {}
ns.Theme = T

local pairs, unpack, setmetatable = pairs, unpack, setmetatable

T.WHITE = "Interface\\Buttons\\WHITE8X8"
T.FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

T.colors = {
	bg          = { 0.055, 0.055, 0.065, 0.97 },
	header      = { 0.085, 0.085, 0.10, 1 },
	sidebar     = { 0.075, 0.075, 0.088, 1 },
	panel       = { 0.10, 0.10, 0.115, 1 },
	widget      = { 0.14, 0.14, 0.16, 1 },
	widgetHover = { 0.19, 0.19, 0.215, 1 },
	border      = { 0, 0, 0, 1 },
	line        = { 0.2, 0.2, 0.23, 1 },
	text        = { 0.93, 0.93, 0.95, 1 },
	dim         = { 0.58, 0.58, 0.63, 1 },
	danger      = { 1, 0.35, 0.35, 1 },
}
T.accent = { 0.25, 0.62, 1.0 }
ns.accentHex = U.Hex(0.25, 0.62, 1.0)

local accentHooks = setmetatable({}, { __mode = "k" })

-- fn(obj, r, g, b) is called now and on every accent change
function T.OnAccent(obj, fn)
	accentHooks[obj] = fn
	local a = T.accent
	fn(obj, a[1], a[2], a[3])
end

function T.SetAccent(r, g, b)
	local a = T.accent
	a[1], a[2], a[3] = r, g, b
	ns.accentHex = U.Hex(r, g, b)
	for obj, fn in pairs(accentHooks) do
		local ok, err = pcall(fn, obj, r, g, b)
		if not ok then U.ErrorHandler(err) end
	end
end

function T.AccentHex() return ns.accentHex end

local BACKDROP = {
	bgFile = T.WHITE, edgeFile = T.WHITE, edgeSize = 1,
	insets = { left = 1, right = 1, top = 1, bottom = 1 },
}
function T.Backdrop(f, bg, border)
	f:SetBackdrop(BACKDROP)
	f:SetBackdropColor(unpack(bg or T.colors.panel))
	f:SetBackdropBorderColor(unpack(border or T.colors.border))
end

function T.Text(parent, size, color, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	fs:SetFont(T.FONT, size or 12, "")
	fs:SetTextColor(unpack(color or T.colors.text))
	fs:SetJustifyH("LEFT")
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 0.7)
	return fs
end

function T.Tex(parent, layer, c)
	local t = parent:CreateTexture(nil, layer or "ARTWORK")
	t:SetTexture(T.WHITE)
	if c then t:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
	return t
end

function T.Tooltip(owner, title, text, extra, collision)
	if not title and not text and not collision then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:ClearLines()
	GameTooltip:AddLine(title or "", 1, 1, 1)
	if text and text ~= "" then GameTooltip:AddLine(text, 0.8, 0.8, 0.85, 1) end
	if collision and collision ~= "" then GameTooltip:AddLine(collision, 1, 0.35, 0.35, 1) end
	if extra then GameTooltip:AddLine(extra, 1, 0.4, 0.4, 1) end
	GameTooltip:Show()
end
function T.HideTooltip() GameTooltip:Hide() end

function T.ApplyGeneral()
	if not ns.db then return end
	local g = ns.db.profile.general
	local r, gg, b = U.ColorGet(g.accent)
	T.SetAccent(r, gg, b)
	if ns.Window then ns.Window.ApplyScale() end
	if ns.Minimap then ns.Minimap.Update() end
end

-- Confirmation popup (adds one entry to Blizzard's StaticPopupDialogs table)
StaticPopupDialogs["MLO_CONFIRM"] = {
	text = "%s",
	button1 = YES, button2 = NO,
	OnAccept = function(self, data) if type(data) == "function" then U.SafeCall(data) end end,
	timeout = 0, whileDead = 1, hideOnEscape = 1,
}
function ns.Confirm(text, fn)
	StaticPopup_Show("MLO_CONFIRM", text, nil, fn)
end
