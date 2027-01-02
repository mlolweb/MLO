-- MLO - ui/Renderer.lua: renders a settings schema into the content pane
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U, T, W = ns.MLO, ns.Util, ns.Theme, ns.Widgets

local R = {}
ns.Renderer = R

local C = T.colors
local type, ipairs, max = type, ipairs, math.max

local PAD, GAP, HALF_GAP, EXPAND_PAD, NESTED_INDENT = 18, 10, 16, 8, 22
local NESTED_RIGHT = 11
local MEDIA = "Interface\\AddOns\\MLO\\media\\"
local STAR_ICON = MEDIA .. "icon-star"
local STAR_FILL = MEDIA .. "icon-star-fill"
local pane, child, container, header, tabBar, nestedTabBar, parentDesc
local parentDescText = ""
local active = {}       -- { widget, entry }
local hiddenState = {}  -- entry -> hidden at render
local current           -- adapter being shown
local token = 0
local renderWidth = 0   -- content width the rows were built with
local activeTabId = {}  -- adapter.id -> tab id, or "parent/nested" (UI state only)
local reloadBaseline = {} -- setting id -> value when first changed this session
local reloadPending = {}  -- setting id -> true while differs from baseline
local expandBgs = {}    -- pooled sidebar-colored expand backgrounds
local scrollToExpand    -- expandParent key to scroll into view after next layout
local pendingScrollEntry -- entry table to scroll to (first newly shown)
local pendingEnsureKey  -- expandParent key retained across layout settle
local pendingEnsureEntry -- entry retained across layout settle

local function AdapterKey(adapter)
	return adapter and (adapter.id or adapter.name) or "?"
end

local function VersionPageKey(a)
	if not a then return nil end
	if a.id == "__general" then return "hub" end
	if a.isPlugin and a.id then return a.id end
	return nil
end

local function EvalSettingsList(settings, adapter)
	if type(settings) == "function" then
		local ok, res = pcall(settings, adapter)
		if not ok then
			U.ErrorHandler(res)
			return { { type = "description", label = "Settings failed to build. Check Bugsack / chat for the error." } }
		end
		if type(res) ~= "table" then
			return { { type = "description", label = "Settings builder returned nothing." } }
		end
		return res
	end
	return settings or {}
end

local function FindTab(tabs, id)
	if type(tabs) ~= "table" or id == nil then return nil end
	for _, t in ipairs(tabs) do
		if t.id == id then return t end
	end
	return nil
end

local function SplitTabId(stored)
	if type(stored) ~= "string" or stored == "" then return nil, nil end
	local parentId, nestedId = stored:match("^([^/]+)/(.+)$")
	if parentId then return parentId, nestedId end
	return stored, nil
end

local function ParentDesc(parent)
	local desc = parent and parent.desc
	if type(desc) == "string" then return desc end
	return ""
end

-- Old ICD tab ids were saved alone. Map them onto Internal cds.
local function MapLegacyTab(adapter, stored)
	if not adapter or adapter.id ~= "icdtracker" or type(stored) ~= "string" then return stored end
	if stored:find("/", 1, true) then return stored end
	local legacy = {
		main = true, icons = true, layout = true, glow = true, fonts = true, trinkets = true,
	}
	if legacy[stored] then return "internal/" .. stored end
	return stored
end

local function ResolveSettings(adapter)
	local tabs = adapter.settingsTabs
	if type(tabs) == "table" and #tabs > 0 then
		local key = AdapterKey(adapter)
		local want = MapLegacyTab(adapter, activeTabId[key])
		local parentId, nestedId = SplitTabId(want)
		local chosen = FindTab(tabs, parentId)
		if not chosen then
			-- Saved id may be a nested tab from before the parent row existed.
			for _, t in ipairs(tabs) do
				if type(t.tabs) == "table" and FindTab(t.tabs, parentId) then
					chosen = t
					nestedId = parentId
					break
				end
			end
		end
		if not chosen then chosen = tabs[1] end
		local nestedTabs, nestedChosen
		if chosen and type(chosen.tabs) == "table" and #chosen.tabs > 0 then
			nestedTabs = chosen.tabs
			nestedChosen = FindTab(nestedTabs, nestedId) or nestedTabs[1]
			if chosen.id and nestedChosen and nestedChosen.id then
				activeTabId[key] = tostring(chosen.id) .. "/" .. tostring(nestedChosen.id)
			end
			local settings = EvalSettingsList(nestedChosen and nestedChosen.settings, adapter)
			return settings, tabs, chosen and chosen.id, nestedTabs, nestedChosen and nestedChosen.id, ParentDesc(chosen)
		end
		if chosen and chosen.id then activeTabId[key] = chosen.id end
		return EvalSettingsList(chosen and chosen.settings, adapter), tabs, chosen and chosen.id, nil, nil
	end
	return EvalSettingsList(adapter.settings, adapter), nil, nil, nil, nil
end

function R.GetActiveTabId(adapter)
	adapter = adapter or current
	if not adapter then return nil end
	return activeTabId[AdapterKey(adapter)]
end

function R.SetActiveTabId(adapterOrId, tabId)
	local key
	local adapter
	if type(adapterOrId) == "table" then
		adapter = adapterOrId
		key = AdapterKey(adapterOrId)
	else
		key = tostring(adapterOrId or "")
		adapter = { id = key }
	end
	if key ~= "" and key ~= "?" then
		activeTabId[key] = MapLegacyTab(adapter, tabId) or tabId
	end
end

local EXPAND_BORDER = { 12 / 255, 12 / 255, 12 / 255, 1 }

local function HideExpandBgs()
	local i
	for i = 1, #expandBgs do
		expandBgs[i]:Hide()
		if expandBgs[i].edge then expandBgs[i].edge:Hide() end
	end
end

-- Texture on the scroll child (not a Frame): parent textures always paint behind
-- child frames, so expand bands cannot cover the setting rows.
local function AcquireExpandBg(index)
	local bg = expandBgs[index]
	if not bg then
		bg = child:CreateTexture(nil, "BACKGROUND")
		bg:SetTexture(T.WHITE)
		local c = C.sidebar
		bg:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
		bg.edge = child:CreateTexture(nil, "BORDER")
		bg.edge:SetTexture(T.WHITE)
		bg.edge:SetVertexColor(EXPAND_BORDER[1], EXPAND_BORDER[2], EXPAND_BORDER[3], EXPAND_BORDER[4])
		bg.edge:SetHeight(1)
		expandBgs[index] = bg
	end
	return bg
end

local function SettingIndent(e)
	local indent = tonumber(e and e.indent) or 0
	if indent < 0 then indent = 0 end
	-- Nested expand rows use the same left inset as Chat Filter language channels.
	if indent == 0 and e and e.expandParent then
		indent = NESTED_INDENT
	end
	return indent
end

local function SettingBaseWidth(e, pageW, parentWidths)
	if e and e.expandParent and parentWidths and type(parentWidths[e.expandParent]) == "number" then
		return parentWidths[e.expandParent]
	end
	return pageW
end

local function SettingInnerWidth(e, pageW, parentWidths)
	local indent = SettingIndent(e)
	local inner = SettingBaseWidth(e, pageW, parentWidths) - indent
	if e and e.expandParent then
		inner = inner - NESTED_RIGHT
	end
	return indent, max(inner, 80)
end

-- Scroll so topWidget is visible; if lastWidget is set, prefer keeping the whole band in view.
local function EnsureWidgetsVisible(topWidget, lastWidget)
	if not pane or not topWidget or not child then return end
	pane:Update()
	local cTop = child:GetTop()
	local wTop = topWidget:GetTop()
	local botW = lastWidget or topWidget
	local wBot = botW:GetBottom()
	if not cTop or not wTop or not wBot then return end
	local sh = pane.scroll:GetHeight() or 0
	local cur = pane:GetScroll() or 0
	local topDist = cTop - wTop
	local botDist = cTop - wBot
	local newScroll = cur
	if topDist - PAD < cur then
		newScroll = topDist - PAD
	elseif botDist + PAD > cur + sh then
		newScroll = botDist + PAD - sh
		if topDist - PAD < newScroll then
			newScroll = topDist - PAD
		end
	end
	if newScroll < 0 then newScroll = 0 end
	pane:SetScroll(newScroll)
end

function R.Init(parentPane)
	pane = parentPane
	child = pane.child
	header = {}
	header.title = T.Text(child, 18, C.text)
	header.title:SetWordWrap(false)
	header.title:SetPoint("TOPLEFT", PAD, -PAD)
	header.version = T.Text(child, 11, C.dim)
	header.version:SetWordWrap(false)
	header.version:SetPoint("BOTTOMLEFT", header.title, "BOTTOMRIGHT", 8, 2)
	header.updateBtn = CreateFrame("Button", nil, child)
	header.updateBtn:SetHeight(18)
	header.updateBtn:Hide()
	T.Backdrop(header.updateBtn, C.widget, C.border)
	T.OnAccent(header.updateBtn, function(self, r, g, b)
		self:SetBackdropBorderColor(r, g, b, 1)
	end)
	header.updateBtn.text = T.Text(header.updateBtn, 11)
	header.updateBtn.text:SetPoint("CENTER", 0, 0)
	header.updateBtn.text:SetText("New version available")
	header.updateBtn:SetScript("OnClick", function()
		local key = VersionPageKey(current)
		local remote = key and ns.VersionSync and ns.VersionSync.GetRemoteVersion and ns.VersionSync.GetRemoteVersion(key)
		if type(remote) ~= "string" or remote == "" then return end
		PlaySound("igMainMenuOptionCheckBoxOn")
		if W.ShowVersionDownload then W.ShowVersionDownload(remote) end
	end)
	header.updateBtn:SetScript("OnEnter", function(self)
		self:SetBackdropColor(unpack(C.widgetHover))
		local remote = self.remote
		T.Tooltip(self, "New version available", remote and ("Download v" .. remote) or nil)
	end)
	header.updateBtn:SetScript("OnLeave", function(self)
		self:SetBackdropColor(unpack(C.widget))
		T.HideTooltip()
	end)
	header.desc = T.Text(child, 12, C.dim)
	header.desc:SetWordWrap(true)
	header.desc:SetJustifyH("LEFT")
	header.desc:SetPoint("TOPLEFT", header.title, "BOTTOMLEFT", 0, -6)
	header.switch = W.CreateSwitch(child)
	header.switch:SetPoint("TOPRIGHT", child, "TOPRIGHT", -PAD, -PAD - 2)
	header.switch.onToggle = function(self, v)
		if current and current.isPlugin then
			if ns.Features and ns.Features.NeedsReload and ns.Features.NeedsReload(current.id) then
				ns.Features.SetEnabled(current.id, v)
			elseif v then
				current:Enable()
			else
				current:Disable()
			end
		end
	end
	header.switch:SetScript("OnEnter", function(self)
		local live = current and current.isPlugin and not (ns.Features and ns.Features.NeedsReload and ns.Features.NeedsReload(current.id))
		if live then
			T.Tooltip(self, "Enabled", "Turns this on or off now.")
		else
			T.Tooltip(self, "Enabled", "Turn this feature on or off. Requires a UI reload to load or unload the addon.")
		end
	end)
	header.switch:SetScript("OnLeave", T.HideTooltip)
	header.star = CreateFrame("Button", nil, child)
	header.star:SetWidth(18); header.star:SetHeight(18)
	header.star.icon = header.star:CreateTexture(nil, "ARTWORK")
	header.star.icon:SetTexture(STAR_ICON)
	header.star.icon:SetAllPoints()
	header.star:Hide()
	header.star:SetScript("OnEnter", function(self)
		R.PaintStar(true)
		local fav = current and ns.Features and ns.Features.IsFavorite and ns.Features.IsFavorite(current.id)
		T.Tooltip(self, fav and "Remove from Favorites" or "Add to Favorites")
	end)
	header.star:SetScript("OnLeave", function()
		R.PaintStar(false)
		T.HideTooltip()
	end)
	header.star:SetScript("OnClick", function()
		if not current or not current.isPlugin then return end
		PlaySound("igMainMenuOptionCheckBoxOn")
		if ns.Features and ns.Features.ToggleFavorite then
			ns.Features.ToggleFavorite(current.id)
		end
	end)
	header.pencil = CreateFrame("Button", nil, child)
	header.pencil:SetWidth(18); header.pencil:SetHeight(18)
	header.pencil.icon = header.pencil:CreateTexture(nil, "ARTWORK")
	header.pencil.icon:SetTexture(MEDIA .. "icon-edit")
	header.pencil.icon:SetAllPoints()
	header.pencil.icon:SetVertexColor(0.72, 0.78, 0.86, 1)
	header.pencil:Hide()
	header.pencil:SetScript("OnEnter", function(self)
		self.icon:SetVertexColor(1, 1, 1, 1)
		T.Tooltip(self, "Change name")
	end)
	header.pencil:SetScript("OnLeave", function(self)
		self.icon:SetVertexColor(0.72, 0.78, 0.86, 1)
		T.HideTooltip()
	end)
	header.pencil:SetScript("OnClick", function()
		if not current or not current.isPlugin then return end
		PlaySound("igMainMenuOptionCheckBoxOn")
		if W.ShowRenamePopup then W.ShowRenamePopup(current.id) end
	end)
	header.alert = CreateFrame("Frame", nil, child)
	header.alert:SetPoint("TOPLEFT", child, "TOPLEFT", PAD, -PAD)
	header.alert:Hide()
	T.Backdrop(header.alert, { 0.32, 0.20, 0.05, 0.96 }, { 0.62, 0.42, 0.08, 1 })
	header.alert.icon = header.alert:CreateTexture(nil, "ARTWORK")
	header.alert.icon:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
	header.alert.icon:SetWidth(16)
	header.alert.icon:SetHeight(16)
	header.alert.icon:SetPoint("TOPLEFT", 8, -8)
	header.alert.text = T.Text(header.alert, 12, { 1, 0.88, 0.45, 1 })
	header.alert.text:SetPoint("TOPLEFT", 30, -8)
	header.alert.text:SetJustifyH("LEFT")
	header.alert.text:SetWordWrap(true)
	header.line = T.Tex(child, "ARTWORK", C.line)
	header.line:SetHeight(1)
	tabBar = W.CreateTabBar(child)
	tabBar:Hide()
	tabBar.onSelect = function(id)
		if not current then return end
		local parent = FindTab(current.settingsTabs, id)
		local stored = id
		if parent and type(parent.tabs) == "table" and parent.tabs[1] and parent.tabs[1].id then
			stored = tostring(id) .. "/" .. tostring(parent.tabs[1].id)
		end
		activeTabId[AdapterKey(current)] = stored
		if ns.db and ns.db.global and ns.db.global.window then
			ns.db.global.window.lastTab = stored
			ns.db.global.window.lastPage = current.id
		end
		R.Render(current, false)
	end
	parentDesc = T.Text(child, 12, C.dim)
	parentDesc:SetWordWrap(true)
	parentDesc:SetJustifyH("LEFT")
	parentDesc:Hide()
	nestedTabBar = W.CreateTabBar(child)
	nestedTabBar:Hide()
	nestedTabBar.onSelect = function(id)
		if not current then return end
		local parentId = SplitTabId(activeTabId[AdapterKey(current)])
		local stored = id
		if parentId then stored = tostring(parentId) .. "/" .. tostring(id) end
		activeTabId[AdapterKey(current)] = stored
		if ns.db and ns.db.global and ns.db.global.window then
			ns.db.global.window.lastTab = stored
			ns.db.global.window.lastPage = current.id
		end
		R.Render(current, false)
	end
	container = CreateFrame("Frame", nil, child)
	container:SetPoint("TOPLEFT", header.line, "BOTTOMLEFT", 0, -14)
	container:SetWidth(1); container:SetHeight(1)
end

local function ContentWidth()
	return max((pane.scroll:GetWidth() or 500) - PAD * 2, 200)
end

local function NestedPad()
	if nestedTabBar and nestedTabBar.IsShown and nestedTabBar:IsShown() then
		return 6
	end
	return 0
end

function R.ScrollBy(delta)
	if not pane or not pane.bar then return end
	local bar = pane.bar
	local lo, hi = bar:GetMinMaxValues()
	if (hi or 0) <= (lo or 0) then return end
	local v = (bar:GetValue() or 0) - (tonumber(delta) or 0) * 40
	if v < lo then v = lo elseif v > hi then v = hi end
	bar:SetValue(v)
end

local function ReleaseAll()
	for i = #active, 1, -1 do
		W.Release(active[i].widget)
		active[i] = nil
	end
	for k in pairs(hiddenState) do hiddenState[k] = nil end
	HideExpandBgs()
end

function R.Current() return current end

local function DisplayNameOf(a)
	if a and a.isPlugin and a.id and ns.Features and ns.Features.DisplayName then
		local n = ns.Features.DisplayName(a.id)
		if type(n) == "string" and n ~= "" then return n end
	end
	return a and (a.name or "") or ""
end

local function PluginIsOn(a)
	if not a or not a.isPlugin then return false end
	if a.IsEnabled then return a:IsEnabled() and true or false end
	if ns.Features and ns.Features.IsEnabled then return ns.Features.IsEnabled(a.id) and true or false end
	return false
end

local function ShowPencil(a)
	if not a or not a.isPlugin then return false end
	if PluginIsOn(a) then return true end
	return ns.Features and ns.Features.HasCustomName and ns.Features.HasCustomName(a.id) and true or false
end

function R.PaintStar(hover)
	if not header or not header.star or not header.star.icon then return end
	local fav = current and current.isPlugin and ns.Features and ns.Features.IsFavorite and ns.Features.IsFavorite(current.id)
	local filled = fav or hover
	if filled then
		header.star.icon:SetTexture(STAR_FILL)
	else
		header.star.icon:SetTexture(STAR_ICON)
	end
	header.star.icon:SetVertexColor(1, 1, 1, 1)
end

local function PageTitle(a)
	if a and a.id == "extrasettings" then
		local display = DisplayNameOf(a)
		if ns.ExtraSettings and ns.ExtraSettings.RefreshDisplayName then
			ns.ExtraSettings.RefreshDisplayName(a)
		end
		local n
		if ns.ExtraSettings and ns.ExtraSettings.CountSettings and a.settingsTabs then
			n = ns.ExtraSettings.CountSettings(a.settingsTabs)
		elseif type(a.pageTitle) == "string" then
			n = tonumber(a.pageTitle:match("^(%d+)"))
		end
		if n then return tostring(n) .. " " .. display end
		return display
	end
	if a and a.isPlugin then
		return DisplayNameOf(a)
	end
	return a and (a.pageTitle or a.name or "") or ""
end

local FKP_ELVUI_WARN = "ElvUI detected: only enable this if the similar feature in ElvUI > Keybinds window is disabled."

local function AlertHeight(width)
	local show = current and current.id == "fasterkeypress"
		and MLO.IsAddonEnabled and MLO.IsAddonEnabled("ElvUI")
	if not show then
		header.alert:Hide()
		return 0
	end
	local textW = max(width - 46, 80)
	header.alert:SetWidth(width)
	header.alert.text:SetWidth(textW)
	header.alert.text:SetText(FKP_ELVUI_WARN)
	local th = header.alert.text:GetStringHeight() or 16
	if th < 16 then th = 16 end
	header.alert:SetHeight(th + 16)
	header.alert:Show()
	return th + 16 + 8
end

function R.UpdateHeader()
	if not current then return end
	local a = current
	header.title:SetText(PageTitle(a))
	local v = a.version and a.version ~= "" and ("v" .. a.version) or ""
	if a.isPlugin then
		local on = PluginIsOn(a)
		header.switch:SetChecked(on)
		if on then header.switch:Hide() else header.switch:Show() end
		if not on then v = v .. (v ~= "" and "  " or "") .. "|cffff6060disabled|r" end
		header.star:Show()
		R.PaintStar(false)
		if ShowPencil(a) then header.pencil:Show() else header.pencil:Hide() end
	else
		header.switch:Hide()
		header.star:Hide()
		header.pencil:Hide()
	end
	header.version:SetText(v)
	local key = VersionPageKey(a)
	local remote = nil
	local showUpdate = false
	if key and ns.VersionSync then
		local ok, shown = pcall(function()
			if ns.VersionSync.ShowHeaderUpdate then
				return ns.VersionSync.ShowHeaderUpdate(key)
			end
			if ns.VersionSync.HasUpdate then
				return ns.VersionSync.HasUpdate(key)
			end
			return false
		end)
		showUpdate = ok and shown and true or false
	end
	if showUpdate and ns.VersionSync and ns.VersionSync.GetRemoteVersion then
		local okRemote, ver = pcall(ns.VersionSync.GetRemoteVersion, key)
		if okRemote then remote = ver end
	end
	if type(remote) == "string" and remote ~= "" and header.updateBtn then
		header.updateBtn.remote = remote
		header.updateBtn:Show()
	elseif header.updateBtn then
		header.updateBtn.remote = nil
		header.updateBtn:Hide()
	end
end

function R.RefreshVersion()
	if not current or not header then return end
	if current.id == "__general" then
		R.Rerender()
		return
	end
	R.UpdateHeader()
	R.Layout()
end

-- Positions the rows; safe to call again when text heights settle.
function R.Layout()
	if not current then return end
	local width = ContentWidth()
	local nestedPad = NestedPad()
	local pageW = max(width - nestedPad, 80)
	local alertH = AlertHeight(width)
	header.title:ClearAllPoints()
	header.title:SetPoint("TOPLEFT", child, "TOPLEFT", PAD, -(PAD + alertH))
	header.switch:ClearAllPoints()
	header.switch:SetPoint("TOPRIGHT", child, "TOPRIGHT", -PAD, -(PAD + alertH + 2))
	local iconY = -(PAD + alertH + 1)
	local right = -PAD
	if header.switch and header.switch:IsShown() then
		right = right - 36
	end
	if header.star then
		header.star:ClearAllPoints()
		if header.star:IsShown() then
			header.star:SetPoint("TOPRIGHT", child, "TOPRIGHT", right, iconY)
			right = right - 22
		end
	end
	if header.pencil then
		header.pencil:ClearAllPoints()
		if header.pencil:IsShown() then
			header.pencil:SetPoint("TOPRIGHT", child, "TOPRIGHT", right, iconY)
		end
	end
	-- title auto-width (capped) so the version label sits right after the text, not at the far edge
	header.title:SetWidth(0)
	local tw = header.title:GetStringWidth() or 0
	local reserve = 100 -- room for version / disabled label after the title
	if header.switch and header.switch:IsShown() then reserve = reserve + 40 end
	if header.star and header.star:IsShown() then reserve = reserve + 22 end
	if header.pencil and header.pencil:IsShown() then reserve = reserve + 22 end
	local cap = width - reserve
	if header.updateBtn and header.updateBtn:IsShown() then
		local bw = (header.updateBtn.text:GetStringWidth() or 130) + 24
		cap = cap - bw
	end
	if cap < 80 then cap = 80 end
	header.title:SetWidth(math.min(tw + 4, cap))
	if header.updateBtn then
		header.updateBtn:ClearAllPoints()
		if header.updateBtn:IsShown() then
			local bw = (header.updateBtn.text:GetStringWidth() or 130) + 16
			if bw < 120 then bw = 120 end
			header.updateBtn:SetWidth(bw)
			local anchor = header.version
			local vtext = header.version:GetText()
			if not vtext or vtext == "" then anchor = header.title end
			header.updateBtn:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT", 8, -1)
		end
	end
	header.desc:SetWidth(width)
	local dh = 0
	if header.desc:GetText() and header.desc:GetText() ~= "" then
		header.desc:Show()
		dh = header.desc:GetHeight() + 6
	else
		header.desc:Hide()
	end
	local titleH = max(header.title:GetHeight() or 18, 18)
	local tabH = 0
	header.line:ClearAllPoints()
	header.line:SetPoint("TOPLEFT", child, "TOPLEFT", PAD, -(PAD + alertH + titleH + dh + 10))
	header.line:SetWidth(width)
	if tabBar:IsShown() then
		tabBar:ClearAllPoints()
		tabBar:SetPoint("TOPLEFT", header.line, "BOTTOMLEFT", 0, -8)
		tabH = (tabBar:GetHeight() or 28) + 8
	end
	local descH = 0
	if parentDesc and parentDescText ~= "" then
		parentDesc:ClearAllPoints()
		parentDesc:SetWidth(width)
		parentDesc:SetText(parentDescText)
		if tabBar:IsShown() then
			parentDesc:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -6)
		else
			parentDesc:SetPoint("TOPLEFT", header.line, "BOTTOMLEFT", 0, -8)
		end
		parentDesc:Show()
		descH = (parentDesc:GetHeight() or 14) + 6
		if nestedTabBar and nestedTabBar:IsShown() then
			descH = descH + 10
		end
		tabH = tabH + descH
	elseif parentDesc then
		parentDesc:Hide()
	end
	if nestedTabBar and nestedTabBar:IsShown() then
		nestedTabBar:ClearAllPoints()
		if parentDesc and parentDesc:IsShown() then
			nestedTabBar:SetPoint("TOPLEFT", parentDesc, "BOTTOMLEFT", 0, -18)
		elseif tabBar:IsShown() then
			nestedTabBar:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -8)
		else
			nestedTabBar:SetPoint("TOPLEFT", header.line, "BOTTOMLEFT", 0, -8)
		end
		tabH = tabH + (nestedTabBar:GetHeight() or 28) + 8
	end
	-- Extra space between a bordered tab row and the settings under it.
	local tabGap = 10
	if nestedTabBar and nestedTabBar:IsShown() then
		tabGap = 16
	elseif tabBar:IsShown() and tabBar.style ~= "menu" then
		tabGap = 16
	end
	container:ClearAllPoints()
	if nestedTabBar and nestedTabBar:IsShown() then
		container:SetPoint("TOPLEFT", nestedTabBar, "BOTTOMLEFT", nestedPad, -tabGap)
	elseif tabBar:IsShown() then
		container:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -tabGap)
	else
		container:SetPoint("TOPLEFT", header.line, "BOTTOMLEFT", 0, -14)
	end
	container:SetWidth(pageW)

	local y, rowH, col = 0, 0, 0
	local rowBottom = 0
	local widgetY = {} -- index -> top y in container
	local widgetH = {}
	local widgetX = {}
	local parentWidths = {}
	local i
	for i, rec in ipairs(active) do
		if rec.entry and rec.entry.key and rec.widget then
			parentWidths[rec.entry.key] = rec.widget:GetWidth() or pageW
		end
	end
	local function RowMetrics(e)
		local indent, inner = SettingInnerWidth(e, pageW, parentWidths)
		local innerHalf = (inner - HALF_GAP) / 2
		return indent, innerHalf
	end
	local function CloseHalfRow()
		y = y + rowH + GAP + rowBottom
		rowH, rowBottom, col = 0, 0, 0
	end
	for i, rec in ipairs(active) do
		local w, e = rec.widget, rec.entry
		local isHalf = e.width == "half" and e.type ~= "header" and e.type ~= "description" and e.type ~= "linktext"
		local indent, innerHalf = RowMetrics(e)
		local bot = tonumber(e.bottomPadding) or 0
		if isHalf and col == 1 then
			w:ClearAllPoints()
			w:SetPoint("TOPLEFT", container, "TOPLEFT", indent + innerHalf + HALF_GAP, -y)
			widgetX[i] = indent + innerHalf + HALF_GAP
			widgetY[i] = y
			rowH = max(rowH, W.Measure(w))
			widgetH[i] = rowH
			if bot > rowBottom then rowBottom = bot end
			CloseHalfRow()
		else
			if col == 1 then CloseHalfRow() end
			if e.type == "header" and i > 1 then y = y + 8 end
			-- topPadding insets the row inside an expand band; bg top stays put (see groups).
			local topPad = tonumber(e.topPadding) or 0
			if topPad > 0 then y = y + topPad end
			w:ClearAllPoints()
			w:SetPoint("TOPLEFT", container, "TOPLEFT", indent, -y)
			widgetX[i] = indent
			widgetY[i] = y
			local h = W.Measure(w)
			widgetH[i] = h
			if isHalf then
				col = 1
				rowH = h
				rowBottom = bot
			else
				y = y + h + GAP + bot
			end
		end
	end
	if col == 1 then CloseHalfRow() end
	container:SetHeight(max(y, 1))

	-- Expand groups: sidebar-coloured bands the same width as the parent setting
	HideExpandBgs()
	local groups, orderKeys = {}, {}
	for i, rec in ipairs(active) do
		local key = rec.entry and rec.entry.expandParent
		if key then
			local e = rec.entry
			local pad = tonumber(e.topPadding) or 0
			local g = groups[key]
			if not g then
				-- Pad is inside the band: pull bg top up so it stays where it was without margin.
				g = { first = i, last = i, top = (widgetY[i] or 0) - pad, bottom = (widgetY[i] or 0) + (widgetH[i] or 0) }
				groups[key] = g
				orderKeys[#orderKeys + 1] = key
			else
				g.last = i
				local top = (widgetY[i] or 0) - pad
				local bottom = (widgetY[i] or 0) + (widgetH[i] or 0)
				if top < g.top then g.top = top end
				if bottom > g.bottom then g.bottom = bottom end
			end
		end
	end
	local belowGap = 14
	if nestedTabBar and nestedTabBar:IsShown() then
		belowGap = 16
	elseif tabBar:IsShown() then
		belowGap = (tabBar.style ~= "menu") and 16 or 10
	end
	local belowLine = ((tabBar:IsShown() or (nestedTabBar and nestedTabBar:IsShown())) and (tabH + belowGap) or 14)
	pane:SetContentHeight(PAD + titleH + dh + 10 + 1 + belowLine + y + PAD)

	local parentIndex = {}
	for i, rec in ipairs(active) do
		if rec.entry and rec.entry.key then
			parentIndex[rec.entry.key] = i
		end
	end
	local bi = 0
	for _, key in ipairs(orderKeys) do
		local g = groups[key]
		bi = bi + 1
		local bg = AcquireExpandBg(bi)
		local h = (g.bottom - g.top) + EXPAND_PAD * 2
		local yOff = -(g.top - EXPAND_PAD)
		local xOff = 0
		local bandW = pageW
		local pi = parentIndex[key]
		if pi then
			xOff = widgetX[pi] or 0
			bandW = (active[pi].widget and active[pi].widget:GetWidth()) or pageW
		end
		bg:ClearAllPoints()
		bg:SetPoint("TOPLEFT", container, "TOPLEFT", xOff, yOff)
		bg:SetWidth(max(bandW, 1))
		bg:SetHeight(max(h, 1))
		bg:Show()
		if bg.edge then
			bg.edge:ClearAllPoints()
			bg.edge:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
			bg.edge:SetPoint("TOPRIGHT", bg, "TOPRIGHT", 0, 0)
			bg.edge:SetHeight(1)
			bg.edge:Show()
		end
	end

	-- Remember expand/entry scroll targets (applied after layout settles in Render)
	if scrollToExpand then
		pendingEnsureKey = scrollToExpand
		scrollToExpand = nil
		pendingEnsureEntry = nil
	elseif pendingScrollEntry then
		pendingEnsureEntry = pendingScrollEntry
		pendingScrollEntry = nil
		pendingEnsureKey = nil
	end
end

local function ApplyPendingEnsureVisible()
	local firstW, lastW
	if pendingEnsureKey then
		local key = pendingEnsureKey
		pendingEnsureKey = nil
		for _, rec in ipairs(active) do
			if rec.entry and rec.entry.expandParent == key then
				if not firstW then firstW = rec.widget end
				lastW = rec.widget
			end
		end
	elseif pendingEnsureEntry then
		local want = pendingEnsureEntry
		pendingEnsureEntry = nil
		for _, rec in ipairs(active) do
			if rec.entry == want then
				firstW, lastW = rec.widget, rec.widget
				break
			end
		end
	end
	if firstW then
		EnsureWidgetsVisible(firstW, lastW)
		return true
	end
	return false
end

function R.Render(adapter, keepScroll)
	if not pane or not adapter then return end
	local scrollPos = keepScroll and pane:GetScroll() or 0
	W.ClosePopup()
	if current and adapter and current.id ~= adapter.id and W.CloseRenamePopup then
		W.CloseRenamePopup()
	end
	ReleaseAll()
	current = adapter
	token = token + 1
	header.title:SetText(PageTitle(adapter))
	header.desc:SetText(adapter.desc or "")
	R.UpdateHeader()
	local width = ContentWidth()
	renderWidth = width
	local settings, tabs, tabId, nestedTabs, nestedId, descText = ResolveSettings(adapter)
	if nestedTabs then
		width = max(width - 6, 80)
	end
	parentDescText = descText or ""
	if tabs then
		-- rebuild tab bar without recursive onSelect during SetTabs
		local prev = tabBar.onSelect
		tabBar.onSelect = nil
		if tabBar.SetStyle then
			tabBar:SetStyle(nestedTabs and "menu" or "tabs")
		end
		tabBar:SetTabs(tabs, tabId)
		tabBar.onSelect = prev
		tabBar:Show()
	else
		tabBar:HideTabs()
		tabBar:Hide()
	end
	if nestedTabBar then
		if nestedTabs then
			local prevNested = nestedTabBar.onSelect
			nestedTabBar.onSelect = nil
			if nestedTabBar.SetStyle then nestedTabBar:SetStyle("tabs") end
			nestedTabBar:SetTabs(nestedTabs, nestedId)
			nestedTabBar.onSelect = prevNested
			nestedTabBar:Show()
		else
			nestedTabBar:HideTabs()
			nestedTabBar:Hide()
		end
	end
	local parentWidths = {}
	for _, e in ipairs(settings) do
		if type(e) == "table" then
			local hidden = U.Eval(e.hidden, adapter) and true or false
			hiddenState[e] = hidden
			if not hidden then
				local kind = e.type
				if W.Types[kind] then
					local indent, inner = SettingInnerWidth(e, width, parentWidths)
					local innerHalf = (inner - HALF_GAP) / 2
					local isHalf = e.width == "half" and kind ~= "header" and kind ~= "description" and kind ~= "linktext" and kind ~= "custom"
					local useW = isHalf and innerHalf or inner
					local w = W.Acquire(kind, container, e, adapter, useW)
					W.Refresh(w)
					active[#active + 1] = { widget = w, entry = e }
					if e.key then parentWidths[e.key] = useW end
				else
					U.ErrorHandler("MLO: unknown settings type '" .. tostring(kind) .. "' in " .. tostring(adapter.id))
				end
			end
		end
	end
	if #settings == 0 then
		local e = { type = "description", label = "This plugin has no settings." }
		local w = W.Acquire("description", container, e, adapter, width)
		active[#active + 1] = { widget = w, entry = e }
	end
	R.Layout()
	local wantEnsure = pendingEnsureKey or pendingEnsureEntry
	if not wantEnsure then
		pane:SetScroll(scrollPos)
	end
	-- font metrics can settle a frame later in 3.3.5: lay out once more
	local my = token
	MLO:After(0, function()
		if my ~= token or current ~= adapter then return end
		-- 3.3.5 may report a 0 width before the first frame: rebuild rows at the real width
		if math.abs(ContentWidth() - renderWidth) > 1 then
			R.Render(adapter, not wantEnsure)
			return
		end
		R.Layout()
		if wantEnsure then
			ApplyPendingEnsureVisible()
		else
			pane:SetScroll(scrollPos)
		end
	end)
end

-- Re-evaluate values and disabled states; re-render if a hidden() result changed.
function R.RefreshStates()
	if not current then return end
	R.UpdateHeader()
	R.Layout()
	local changed = false
	local revealParent, revealEntry
	for e, wasHidden in pairs(hiddenState) do
		local nowHidden = U.Eval(e.hidden, current) and true or false
		if nowHidden ~= wasHidden then
			changed = true
			if wasHidden and not nowHidden then
				if e.expandParent then
					revealParent = e.expandParent
				end
				if not revealEntry then revealEntry = e end
			end
		end
	end
	if changed then
		if revealParent then
			scrollToExpand = revealParent
		elseif revealEntry then
			pendingScrollEntry = revealEntry
		end
		local a, my = current, token
		MLO:After(0, function() if my == token and current == a then R.Render(a, true) end end)
		return
	end
	for _, rec in ipairs(active) do W.Refresh(rec.widget) end
end

function R.Rerender()
	if current then R.Render(current, true) end
end

local function ReloadId(adapter, entry)
	if not adapter or not entry then return nil end
	if entry.key then
		return tostring(adapter.id) .. ":" .. tostring(entry.key)
	end
	-- Schema entries without key (get/set closures): identity of the entry table.
	return tostring(adapter.id) .. ":" .. tostring(entry)
end

-- Treat nil/false the same for toggle-style values.
local function ValuesMatch(a, b)
	if a == b then return true end
	if type(a) == "boolean" or type(b) == "boolean" or a == nil or b == nil then
		return (a and true or false) == (b and true or false)
	end
	return false
end

local function SyncReloadBanner()
	ns.needsReload = next(reloadPending) ~= nil
	if ns.Window and ns.Window.UpdateReloadBanner then
		ns.Window.UpdateReloadBanner()
	elseif ns.Window and ns.needsReload then
		ns.Window.ShowReloadBanner()
	end
end

-- prev = value before this change (from Widgets.SetValue). Reverting to the
-- session baseline clears that setting from the reload banner.
function R.OnValueSet(entry, adapter, prev)
	if entry and entry.requiresReload then
		adapter = adapter or current
		local id = ReloadId(adapter, entry)
		if id then
			local cur
			if type(entry.get) == "function" then
				cur = U.Eval(entry.get, adapter, entry)
			elseif entry.key and adapter and type(adapter.Get) == "function" then
				cur = adapter:Get(entry.key)
			else
				cur = nil
			end
			if reloadBaseline[id] == nil then
				reloadBaseline[id] = prev
			end
			if ValuesMatch(cur, reloadBaseline[id]) then
				reloadPending[id] = nil
			else
				reloadPending[id] = true
			end
			SyncReloadBanner()
		elseif ns.Window then
			ns.Window.ShowReloadBanner()
		else
			ns.needsReload = true
		end
	end
	R.RefreshStates()
end

function R.OnProfileNeedsReload()
	reloadPending.profile = true
	SyncReloadBanner()
end

-- Feature enable/disable: same baseline/revert rules as requiresReload settings.
function R.OnPluginEnabledSet(pluginId, prev, cur)
	if type(pluginId) ~= "string" or pluginId == "" then return end
	local id = "plugin:" .. pluginId .. ":enabled"
	prev = prev and true or false
	cur = cur and true or false
	if reloadBaseline[id] == nil then
		reloadBaseline[id] = prev
	end
	if ValuesMatch(cur, reloadBaseline[id]) then
		reloadPending[id] = nil
	else
		reloadPending[id] = true
	end
	SyncReloadBanner()
end

function R.ClearReloadPending()
	for k in pairs(reloadBaseline) do reloadBaseline[k] = nil end
	for k in pairs(reloadPending) do reloadPending[k] = nil end
	ns.needsReload = false
	if ns.Window and ns.Window.UpdateReloadBanner then
		ns.Window.UpdateReloadBanner()
	end
end

function R.Clear()
	ReleaseAll()
	if tabBar then tabBar:HideTabs(); tabBar:Hide() end
	if nestedTabBar then nestedTabBar:HideTabs(); nestedTabBar:Hide() end
	if parentDesc then parentDesc:Hide() end
	parentDescText = ""
	current = nil
	token = token + 1
end
