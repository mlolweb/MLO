-- MLO - ui/Renderer.lua: renders a settings schema into the content pane
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...
local MLO, U, T, W = ns.MLO, ns.Util, ns.Theme, ns.Widgets

local R = {}
ns.Renderer = R

local C = T.colors
local type, ipairs, max = type, ipairs, math.max

local PAD, GAP, HALF_GAP = 18, 10, 16
local pane, child, container, header, tabBar
local active = {}       -- { widget, entry }
local hiddenState = {}  -- entry -> hidden at render
local current           -- adapter being shown
local token = 0
local renderWidth = 0   -- content width the rows were built with
local activeTabId = {}  -- adapter.id -> tab id (UI state only)
local reloadBaseline = {} -- setting id -> value when first changed this session
local reloadPending = {}  -- setting id -> true while differs from baseline

local function AdapterKey(adapter)
	return adapter and (adapter.id or adapter.name) or "?"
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

local function ResolveSettings(adapter)
	local tabs = adapter.settingsTabs
	if type(tabs) == "table" and #tabs > 0 then
		local key = AdapterKey(adapter)
		local want = activeTabId[key]
		local chosen = tabs[1]
		for _, t in ipairs(tabs) do
			if t.id == want then chosen = t; break end
		end
		if chosen and chosen.id then activeTabId[key] = chosen.id end
		return EvalSettingsList(chosen and chosen.settings, adapter), tabs, chosen and chosen.id
	end
	return EvalSettingsList(adapter.settings, adapter), nil, nil
end

function R.GetActiveTabId(adapter)
	adapter = adapter or current
	if not adapter then return nil end
	return activeTabId[AdapterKey(adapter)]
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
	header.desc = T.Text(child, 12, C.dim)
	header.desc:SetWordWrap(true)
	header.desc:SetJustifyH("LEFT")
	header.desc:SetPoint("TOPLEFT", header.title, "BOTTOMLEFT", 0, -6)
	header.switch = W.CreateSwitch(child)
	header.switch:SetPoint("TOPRIGHT", child, "TOPRIGHT", -PAD, -PAD - 2)
	header.switch.onToggle = function(self, v)
		if current and current.isPlugin then
			if v then current:Enable() else current:Disable() end
		end
	end
	header.switch:SetScript("OnEnter", function(self) T.Tooltip(self, "Enabled", "Turn this plugin on or off. No reload needed.") end)
	header.switch:SetScript("OnLeave", T.HideTooltip)
	header.line = T.Tex(child, "ARTWORK", C.line)
	header.line:SetHeight(1)
	tabBar = W.CreateTabBar(child)
	tabBar:Hide()
	tabBar.onSelect = function(id)
		if not current then return end
		activeTabId[AdapterKey(current)] = id
		R.Render(current, false)
	end
	container = CreateFrame("Frame", nil, child)
	container:SetPoint("TOPLEFT", header.line, "BOTTOMLEFT", 0, -14)
	container:SetWidth(1); container:SetHeight(1)
end

local function ContentWidth()
	return max((pane.scroll:GetWidth() or 500) - PAD * 2, 200)
end

local function ReleaseAll()
	for i = #active, 1, -1 do
		W.Release(active[i].widget)
		active[i] = nil
	end
	for k in pairs(hiddenState) do hiddenState[k] = nil end
end

function R.Current() return current end

function R.UpdateHeader()
	if not current then return end
	local a = current
	local v = a.version and a.version ~= "" and ("v" .. a.version) or ""
	if a.isPlugin then
		local on = a:IsEnabled()
		header.switch:SetChecked(on)
		header.switch:Show()
		if not on then v = v .. (v ~= "" and "  " or "") .. "|cffff6060disabled|r" end
	else
		header.switch:Hide()
	end
	header.version:SetText(v)
end

-- Positions the rows; safe to call again when text heights settle.
function R.Layout()
	if not current then return end
	local width = ContentWidth()
	-- title auto-width (capped) so the version label sits right after the text, not at the far edge
	header.title:SetWidth(0)
	local tw = header.title:GetStringWidth() or 0
	header.title:SetWidth(math.min(tw + 4, width - 160))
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
	header.line:SetPoint("TOPLEFT", child, "TOPLEFT", PAD, -(PAD + titleH + dh + 10))
	header.line:SetWidth(width)
	if tabBar:IsShown() then
		tabBar:ClearAllPoints()
		tabBar:SetPoint("TOPLEFT", header.line, "BOTTOMLEFT", 0, -8)
		tabH = 28 + 8
	end
	container:ClearAllPoints()
	if tabBar:IsShown() then
		container:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -10)
	else
		container:SetPoint("TOPLEFT", header.line, "BOTTOMLEFT", 0, -14)
	end
	container:SetWidth(width)

	local half = (width - HALF_GAP) / 2
	local y, rowH, col = 0, 0, 0
	for i, rec in ipairs(active) do
		local w, e = rec.widget, rec.entry
		local isHalf = e.width == "half" and e.type ~= "header" and e.type ~= "description"
		if isHalf and col == 1 then
			w:ClearAllPoints()
			w:SetPoint("TOPLEFT", container, "TOPLEFT", half + HALF_GAP, -y)
			rowH = max(rowH, W.Measure(w))
			col = 0
			y = y + rowH + GAP
			rowH = 0
		else
			if col == 1 then y = y + rowH + GAP; rowH = 0; col = 0 end
			if e.type == "header" and i > 1 then y = y + 8 end
			w:ClearAllPoints()
			w:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -y)
			local h = W.Measure(w)
			if isHalf then
				col = 1
				rowH = h
			else
				y = y + h + GAP
			end
		end
	end
	if col == 1 then y = y + rowH + GAP end
	container:SetHeight(max(y, 1))
	local belowLine = (tabBar:IsShown() and (tabH + 10) or 14)
	pane:SetContentHeight(PAD + titleH + dh + 10 + 1 + belowLine + y + PAD)
end

function R.Render(adapter, keepScroll)
	if not pane or not adapter then return end
	local scrollPos = keepScroll and pane:GetScroll() or 0
	W.ClosePopup()
	ReleaseAll()
	current = adapter
	token = token + 1
	header.title:SetText(adapter.name or "")
	header.desc:SetText(adapter.desc or "")
	R.UpdateHeader()
	local width = ContentWidth()
	renderWidth = width
	local half = (width - HALF_GAP) / 2
	local settings, tabs, tabId = ResolveSettings(adapter)
	if tabs then
		-- rebuild tab bar without recursive onSelect during SetTabs
		local prev = tabBar.onSelect
		tabBar.onSelect = nil
		tabBar:SetTabs(tabs, tabId)
		tabBar.onSelect = prev
		tabBar:Show()
	else
		tabBar:HideTabs()
		tabBar:Hide()
	end
	for _, e in ipairs(settings) do
		if type(e) == "table" then
			local hidden = U.Eval(e.hidden, adapter) and true or false
			hiddenState[e] = hidden
			if not hidden then
				local kind = e.type
				if W.Types[kind] then
					local isHalf = e.width == "half" and kind ~= "header" and kind ~= "description" and kind ~= "custom"
					local w = W.Acquire(kind, container, e, adapter, isHalf and half or width)
					W.Refresh(w)
					active[#active + 1] = { widget = w, entry = e }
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
	pane:SetScroll(scrollPos)
	-- font metrics can settle a frame later in 3.3.5: lay out once more
	local my = token
	MLO:After(0, function()
		if my == token and current == adapter then
			-- 3.3.5 may report a 0 width before the first frame: rebuild rows at the real width
			if math.abs(ContentWidth() - renderWidth) > 1 then
				R.Render(adapter, true)
			else
				R.Layout()
				pane:SetScroll(scrollPos)
			end
		end
	end)
end

-- Re-evaluate values and disabled states; re-render if a hidden() result changed.
function R.RefreshStates()
	if not current then return end
	R.UpdateHeader()
	local changed = false
	for e, wasHidden in pairs(hiddenState) do
		if (U.Eval(e.hidden, current) and true or false) ~= wasHidden then changed = true break end
	end
	if changed then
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
	current = nil
	token = token + 1
end
