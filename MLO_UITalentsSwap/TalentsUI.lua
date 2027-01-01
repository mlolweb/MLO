-- MLO - UI & Talents Swap Talents page
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local Store = ns.UITswap
local Talents = ns.UITalentsSwap and ns.UITalentsSwap.Talents
if not Store or not Talents then return end

local UI = {}
ns.UITalentsSwap.TalentsUI = UI

local T = ns.Theme
local C = T.colors
local floor, max = math.floor, math.max
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local GameTooltip = _G.GameTooltip
local PlaySound = _G.PlaySound

local ROW_H, MAX_ROWS = 24, 8
local LIST_H = MAX_ROWS * ROW_H + 2
local HOST_H = 520
local APPLY_W = 52

local P
local root, left, right, list, scrollBar, emptyText
local editor, nameEdit, saveBtn, deleteBtn
local createEdit, createBtn, importBtn, exportBtn
local importPopup, exportPopup
local linkBox, linkText, linkDrop
local statusText, errorText
local rows = {}
local built = false
local selected
local refreshing = false
local statusMsg, statusErr
local lastLinkSelected

function UI.HostHeight()
	return HOST_H
end

local function InCombat()
	return InCombatLockdown and InCombatLockdown() and true or false
end

local function IdleStatus()
	local spec = Talents.LearnedSpec()
	local unspent = Talents.UnspentPoints()
	local spent = Talents.SpentPoints()
	if spent <= 0 and unspent > 0 then
		return "Current talents: " .. spec .. ". Apply a saved build, then click Learn."
	end
	if unspent > 0 then
		return "Current talents: " .. spec .. ". " .. unspent .. " unspent. Reset talents to Apply a saved build."
	end
	return "Current talents: " .. spec .. ". Reset talents to Apply a saved build."
end

local function SetStatus(msg, isError)
	statusMsg = msg
	statusErr = isError and true or false
	if not statusText then return end
	if not msg or msg == "" then
		statusText:SetText(IdleStatus())
		statusText:SetTextColor(unpack(C.dim))
		return
	end
	statusText:SetText(msg)
	if isError then
		statusText:SetTextColor(unpack(C.danger))
	else
		statusText:SetTextColor(unpack(C.dim))
	end
end

local function ShowErrors()
	if not errorText then return end
	local errs = Talents.LastErrors and Talents.LastErrors() or {}
	if #errs == 0 then
		errorText:SetText("")
		errorText:Hide()
		return
	end
	local lines = {}
	local i
	for i = 1, #errs do
		lines[i] = errs[i]
	end
	errorText:SetText(table.concat(lines, "\n"))
	errorText:Show()
end

local function HideTip()
	if GameTooltip then GameTooltip:Hide() end
end

local function CloseLinkPopup()
	if ns.Widgets and ns.Widgets.ClosePopup then
		ns.Widgets.ClosePopup()
	end
end

local function RefreshLinkBox()
	if not linkBox then return end
	if lastLinkSelected ~= selected then
		CloseLinkPopup()
		lastLinkSelected = selected
	end
	if not selected or not Store.TalentGet(selected) then
		CloseLinkPopup()
		linkBox:Hide()
		return
	end
	linkBox:Show()
	if linkText then
		linkText:SetText("When talents change to " .. selected .. " activate actionbar profile")
	end
	local names = Store.ListNames()
	local linked = Store.GetTalentBarLink and Store.GetTalentBarLink(selected) or ""
	if linked ~= "" then
		local found = false
		local i
		for i = 1, #names do
			if names[i] == linked then
				found = true
				break
			end
		end
		if not found then linked = "" end
	end
	local hasBars = #names > 0
	if linkDrop then
		linkDrop.value = linked
		linkDrop.text:SetText(linked ~= "" and linked or "None")
		linkDrop._disabled = not hasBars
		if hasBars then
			linkDrop:EnableMouse(true)
			linkDrop:SetAlpha(1)
			linkDrop.text:SetTextColor(unpack(C.text))
		else
			linkDrop:EnableMouse(false)
			linkDrop:SetAlpha(0.45)
			linkDrop.text:SetText("None")
			linkDrop.text:SetTextColor(unpack(C.dim))
			linkDrop.value = ""
		end
	end
end

local function OpenLinkDrop()
	if not linkDrop or linkDrop._disabled or not selected then return end
	if not (ns.Widgets and ns.Widgets.OpenPopup) then return end
	local names = Store.ListNames()
	if #names == 0 then return end
	local items = { { "", "None" } }
	local i
	for i = 1, #names do
		items[#items + 1] = { names[i], names[i] }
	end
	local current = linkDrop.value or ""
	if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
	ns.Widgets.OpenPopup(linkDrop, items, current, function(v)
		if not selected or not Store.TalentGet(selected) then return end
		local bar = (type(v) == "string" and v ~= "") and v or ""
		local ok = Store.SetTalentBarLink(selected, bar)
		if not ok then
			SetStatus("Could not save the action bar link.", true)
			RefreshLinkBox()
			return
		end
		RefreshLinkBox()
		local match = Talents.MatchingLearnedProfile and Talents.MatchingLearnedProfile()
		if match == selected and ns.UITalentsSwap and ns.UITalentsSwap.RequestLinkedBarSwap then
			ns.UITalentsSwap.RequestLinkedBarSwap(true)
		end
	end)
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
		if self._disabled then
			if self._tip and T.Tooltip then
				T.Tooltip(self, "Apply", self._tip)
			end
			return
		end
		self:SetBackdropColor(unpack(C.widgetHover))
	end)
	b:SetScript("OnLeave", function(self)
		self:SetBackdropColor(unpack(C.widget))
		HideTip()
	end)
	return b
end

local function SetButtonEnabled(btn, on, tip)
	if not btn then return end
	btn._disabled = not on
	btn._tip = tip
	if on then
		btn:Enable()
		btn.text:SetTextColor(unpack(C.text))
	else
		btn:Disable()
		btn.text:SetTextColor(unpack(C.dim))
	end
end

local function RefreshCreateSave()
	if not createBtn then return end
	local typed = createEdit and Store.ValidateName(createEdit:GetText())
	SetButtonEnabled(createBtn, typed ~= nil)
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
	e:SetMaxLetters(32)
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

local function ProfileIsActive(name)
	if Talents.SpentPoints() == 0 and Talents.PreviewSpent() == 0 then
		return false
	end
	if not (Talents.ProfileMatchesCurrent and Talents.ProfileMatchesCurrent(name)) then
		return false
	end
	local active = Store.GetTalentActive()
	if active ~= "" and Talents.ProfileMatchesCurrent(active) then
		return name == active
	end
	return true
end

local function RefreshApplyButtons()
	local i
	for i = 1, MAX_ROWS do
		local row = rows[i]
		if row and row.applyBtn and row.profileName then
			local why = Talents.ApplyBlockReason(row.profileName)
			SetButtonEnabled(row.applyBtn, why == nil, why)
		elseif row and row.applyBtn then
			SetButtonEnabled(row.applyBtn, false, nil)
		end
	end
	if InCombat() then
		SetStatus("You cannot apply talents while you are in combat.", true)
	elseif statusMsg == "You cannot apply talents while you are in combat." then
		SetStatus(nil, false)
	elseif not statusMsg or statusMsg == "" then
		SetStatus(nil, false)
	end
end

local function SelectProfile(name)
	selected = name
	if editor then
		if name then
			editor:Show()
			if nameEdit then nameEdit:SetText(name) end
		else
			editor:Hide()
		end
	end
end

local function AfterChange(keepName)
	if keepName and Store.TalentGet(keepName) then
		SelectProfile(keepName)
	elseif selected and not Store.TalentGet(selected) then
		SelectProfile(nil)
	end
	UI.Refresh()
end

local function DoSaveSelected()
	if not selected or not nameEdit then return end
	local typed, err = Store.ValidateName(nameEdit:GetText())
	if not typed then
		SetStatus(err, true)
		return
	end
	local old = selected
	local active = Store.GetTalentActive()

	local function writeTalents(target)
		local ok, saved = Talents.SaveProfile(target)
		if not ok then
			SetStatus(saved, true)
			return
		end
		SetStatus("Saved profile " .. saved .. ".", false)
		ShowErrors()
		AfterChange(saved)
	end

	if typed == old then
		if old == active or ProfileIsActive(old) then
			writeTalents(old)
			return
		end
		ns.Confirm("Are you sure you want to overwrite this profile?", function()
			writeTalents(old)
		end)
		return
	end

	if Store.TalentGet(typed) then
		ns.Confirm("Are you sure you want to overwrite this profile?", function()
			Store.TalentDelete(typed)
			local ok, renamed = Store.TalentRename(old, typed)
			if not ok then
				SetStatus(renamed, true)
				return
			end
			writeTalents(typed)
		end)
		return
	end

	local ok, renamed = Store.TalentRename(old, typed)
	if not ok then
		SetStatus(renamed, true)
		return
	end
	writeTalents(typed)
end

local function DoDelete()
	if not selected then return end
	local name = selected
	ns.Confirm("Are you sure you want to delete this profile?", function()
		Store.TalentDelete(name)
		SetStatus("Deleted profile " .. name .. ".", false)
		SelectProfile(nil)
		UI.Refresh()
	end)
end

local function ClosePopups()
	if importPopup then
		if importPopup.edit then importPopup.edit:ClearFocus() end
		importPopup:Hide()
	end
	if exportPopup then
		if exportPopup.edit then exportPopup.edit:ClearFocus() end
		exportPopup:Hide()
	end
end

local function MakePopupButton(parent, width, label)
	local b = MakeButton(parent, width, label)
	b:SetHeight(22)
	return b
end

local function SaveImported(name, build)
	local function writeNew()
		local ok, saved = Talents.ImportBuild(name, build)
		if not ok then
			SetStatus(saved, true)
			return
		end
		if createEdit then
			createEdit:SetText("")
			createEdit:ClearFocus()
		end
		RefreshCreateSave()
		SetStatus("Imported profile " .. saved .. ".", false)
		AfterChange(saved)
	end
	if Store.TalentGet(name) then
		ns.Confirm("Are you sure you want to overwrite this profile?", writeNew)
		return
	end
	writeNew()
end

local function DoImportText()
	if not importPopup or not importPopup.edit then return end
	local parsed, err = Talents.ParseImport(importPopup.edit:GetText())
	if not parsed then
		SetStatus(err or "Could not read that talent string.", true)
		return
	end
	local name = Talents.DefaultImportName(parsed)
	local cleaned, nameErr = Store.ValidateName(name)
	if not cleaned then
		SetStatus(nameErr, true)
		return
	end
	ClosePopups()
	SaveImported(cleaned, parsed)
end

local function ShowImportPopup()
	ClosePopups()
	if not importPopup then
		local f = CreateFrame("Frame", nil, UIParent)
		f:SetFrameStrata("DIALOG")
		f:SetWidth(460)
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
		f:EnableMouse(true)
		T.Backdrop(f, C.bg, C.border)
		f.title = T.Text(f, 14)
		f.title:SetPoint("TOPLEFT", 14, -12)
		f.title:SetText("Import talents")
		T.OnAccent(f.title, function(self, r, g, b) self:SetTextColor(r, g, b) end)
		f.edit = CreateFrame("EditBox", nil, f)
		f.edit:SetAutoFocus(false)
		f.edit:SetPoint("TOPLEFT", 14, -40)
		f.edit:SetWidth(432)
		f.edit:SetHeight(24)
		f.edit:SetFont(T.FONT, 12, "")
		f.edit:SetTextColor(unpack(C.text))
		f.edit:SetJustifyH("LEFT")
		f.edit:SetTextInsets(8, 8, 0, 0)
		f.edit:SetMaxLetters(500)
		T.Backdrop(f.edit, C.widget, C.border)
		f.edit:SetScript("OnEscapePressed", function()
			ClosePopups()
		end)
		f.edit:SetScript("OnEnterPressed", function()
			DoImportText()
		end)
		f.sourcesTitle = T.Text(f, 12, C.text)
		f.sourcesTitle:SetPoint("TOPLEFT", f.edit, "BOTTOMLEFT", 0, -10)
		f.sourcesTitle:SetWidth(432)
		f.sourcesTitle:SetWordWrap(true)
		f.sourcesTitle:SetJustifyH("LEFT")
		f.sourcesTitle:SetText("Accepted talent calculators")
		f.sources = T.Text(f, 11, C.dim)
		f.sources:SetPoint("TOPLEFT", f.sourcesTitle, "BOTTOMLEFT", 0, -4)
		f.sources:SetWidth(432)
		f.sources:SetWordWrap(true)
		f.sources:SetJustifyH("LEFT")
		f.sources:SetText("Wowhead share link or WHML\nWarcraft Tavern\nWotLKDB, EvoWoW, Rising Gods\nBlizzard talent calculator\nMLO Export string")
		local listH = f.sources:GetStringHeight() or 70
		if listH < 70 then listH = 70 end
		f:SetHeight(40 + 24 + 10 + 16 + 4 + listH + 12 + 22 + 14)
		f.importBtn = MakePopupButton(f, 72, "Import")
		f.importBtn:SetPoint("BOTTOMRIGHT", -90, 12)
		f.importBtn:SetScript("OnClick", function()
			if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
			DoImportText()
		end)
		f.cancelBtn = MakePopupButton(f, 72, "Cancel")
		f.cancelBtn:SetPoint("LEFT", f.importBtn, "RIGHT", 6, 0)
		f.cancelBtn:SetScript("OnClick", function()
			ClosePopups()
		end)
		importPopup = f
	end
	importPopup.edit:SetText("")
	importPopup:Show()
	importPopup.edit:SetFocus()
end

local function ShowExportPopup()
	local build
	if selected then
		build = Store.TalentGet(selected)
	end
	if not build then
		SetStatus("Select a profile to export.", true)
		return
	end
	local text, err = Talents.ExportString(build)
	if not text then
		SetStatus(err or "Could not export that profile.", true)
		return
	end
	ClosePopups()
	if not exportPopup then
		local f = CreateFrame("Frame", nil, UIParent)
		f:SetFrameStrata("DIALOG")
		f:SetWidth(460)
		f:SetHeight(132)
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
		f:EnableMouse(true)
		T.Backdrop(f, C.bg, C.border)
		f.title = T.Text(f, 14)
		f.title:SetPoint("TOPLEFT", 14, -12)
		f.title:SetText("Export talents")
		T.OnAccent(f.title, function(self, r, g, b) self:SetTextColor(r, g, b) end)
		f.edit = CreateFrame("EditBox", nil, f)
		f.edit:SetAutoFocus(false)
		f.edit:SetPoint("TOPLEFT", 14, -40)
		f.edit:SetWidth(432)
		f.edit:SetHeight(24)
		f.edit:SetFont(T.FONT, 12, "")
		f.edit:SetTextColor(unpack(C.text))
		f.edit:SetJustifyH("LEFT")
		f.edit:SetTextInsets(8, 8, 0, 0)
		f.edit:SetMaxLetters(500)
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
			local want = f.exportText or ""
			if self:GetText() ~= want then
				self._lock = true
				self:SetText(want)
				self._lock = false
			end
			self:HighlightText()
		end)
		f.hint = T.Text(f, 11, C.dim)
		f.hint:SetPoint("TOPLEFT", 14, -70)
		f.hint:SetText("Press Ctrl+C to copy")
		f.closeBtn = MakePopupButton(f, 72, "Close")
		f.closeBtn:SetPoint("BOTTOMRIGHT", -12, 12)
		f.closeBtn:SetScript("OnClick", function()
			ClosePopups()
		end)
		f:SetScript("OnShow", function(self)
			self.edit:SetFocus()
			self.edit:HighlightText()
		end)
		exportPopup = f
	end
	exportPopup.exportText = text
	exportPopup.edit._lock = true
	exportPopup.edit:SetText(text)
	exportPopup.edit._lock = false
	exportPopup:Show()
	exportPopup.edit:SetFocus()
	exportPopup.edit:HighlightText()
end

local function DoCreate()
	if not createEdit then return end
	if createBtn and createBtn._disabled then return end
	local typed, err = Store.ValidateName(createEdit:GetText())
	if not typed then
		SetStatus(err, true)
		RefreshCreateSave()
		return
	end
	local function writeNew()
		local ok, saved = Talents.SaveProfile(typed)
		if not ok then
			SetStatus(saved, true)
			return
		end
		createEdit:SetText("")
		createEdit:ClearFocus()
		RefreshCreateSave()
		SetStatus("Saved profile " .. saved .. ".", false)
		AfterChange(saved)
	end
	if Store.TalentGet(typed) then
		ns.Confirm("Are you sure you want to overwrite this profile?", writeNew)
		return
	end
	writeNew()
end

local function DoApply(name)
	local why = Talents.ApplyBlockReason(name)
	if why then
		SetStatus(why, true)
		RefreshApplyButtons()
		return
	end
	local ok, result = Talents.ApplyProfile(name)
	if not ok then
		SetStatus(result, true)
		ShowErrors()
		return
	end
	SelectProfile(name)
	SetStatus("Preview filled. Click Learn in the talent window to activate.", false)
	if MLO and MLO.Print then
		MLO:Print("Preview filled for " .. name .. ". Click Learn in the talent window to activate.")
	end
	ShowErrors()
	UI.Refresh()
end

local function SpecLabel(name)
	local build = Store.TalentGet(name)
	local spec = build and build.spec or "0/0/0"
	return "<" .. spec .. ">"
end

local function CreateRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(ROW_H)
	row.bg = T.Tex(row, "BACKGROUND", (index % 2 == 0) and { 1, 1, 1, 0.03 } or { 1, 1, 1, 0 })
	row.bg:SetAllPoints()

	row.applyBtn = MakeButton(row, APPLY_W, "Apply")
	row.applyBtn:SetPoint("RIGHT", -4, 0)
	row.applyBtn:SetScript("OnClick", function()
		if row.profileName then
			if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
			DoApply(row.profileName)
		end
	end)

	row.hit = CreateFrame("Button", nil, row)
	row.hit:SetPoint("LEFT", 4, 0)
	row.hit:SetPoint("RIGHT", row.applyBtn, "LEFT", -4, 0)
	row.hit:SetHeight(ROW_H)
	row.name = T.Text(row.hit, 12, C.text)
	row.name:SetPoint("LEFT", 2, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.spec = T.Text(row.hit, 10, { 1, 0.5, 0 })
	row.spec:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
	row.spec:SetJustifyH("LEFT")
	row.spec:SetWordWrap(false)
	row.active = T.Text(row.hit, 12)
	row.active:SetPoint("LEFT", row.spec, "RIGHT", 6, 0)
	row.active:SetJustifyH("LEFT")
	row.active:SetWordWrap(false)
	row.active:SetText("|cff3f9effactive|r")
	row.active:Hide()
	row.hit:SetScript("OnClick", function()
		if not row.profileName then return end
		SelectProfile(row.profileName)
		UI.Refresh()
	end)
	row.hit:SetScript("OnEnter", function(self)
		if row.profileName and T.Tooltip then
			T.Tooltip(self, row.profileName .. "  " .. SpecLabel(row.profileName), "Click to edit this profile.")
		end
	end)
	row.hit:SetScript("OnLeave", HideTip)

	row:Hide()
	return row
end

local function SetRow(row, name)
	if not name then
		row.profileName = nil
		row:Hide()
		return
	end
	row.profileName = name
	local active = ProfileIsActive(name)
	if name == selected then
		row.bg:SetVertexColor(0.25, 0.62, 1.0, 0.18)
	elseif active then
		row.bg:SetVertexColor(0.25, 0.62, 1.0, 0.10)
	else
		row.bg:SetVertexColor(1, 1, 1, 0.03)
	end
	row.name:SetText(name)
	row.name:SetTextColor(unpack(C.text))
	row.spec:SetText(SpecLabel(name))
	row.spec:SetTextColor(1, 0.5, 0)
	local function LabelWidth(fs, fallback)
		local w = (fs.GetStringWidth and fs:GetStringWidth()) or 0
		if w < 1 then w = fallback end
		fs:SetWidth(max(w, 1))
		return w
	end
	local nameW = LabelWidth(row.name, max(#name * 7, 20))
	local specW = LabelWidth(row.spec, 48)
	local extra = specW + 8
	if active then
		row.active:Show()
		extra = extra + 6 + LabelWidth(row.active, 36)
	else
		row.active:Hide()
	end
	local hitW = row.hit:GetWidth() or 0
	if hitW > 20 then
		local maxName = max(hitW - 4 - extra, 20)
		if nameW > maxName then
			row.name:SetWidth(maxName)
		end
	end
	local why = Talents.ApplyBlockReason(name)
	SetButtonEnabled(row.applyBtn, why == nil, why)
	row:Show()
end

local function RefreshList()
	if refreshing or not root or not scrollBar then return end
	refreshing = true
	local names = Store.TalentListNames()
	local n = #names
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
		SetRow(rows[i], names[offset + i])
	end
	refreshing = false
end

local function Layout(width)
	if not root then return end
	width = tonumber(width) or root:GetWidth() or 540
	if width < 200 then width = 540 end
	local gap = 10
	local leftW = floor((width - gap) * 0.65)
	local rightW = width - gap - leftW
	left:SetWidth(leftW)
	right:SetWidth(rightW)
	list:SetWidth(max(leftW - 16, 80))
	if nameEdit then nameEdit:SetWidth(max(leftW - 8, 80)) end
	if createEdit then createEdit:SetWidth(max(rightW - 8, 80)) end
	if statusText then statusText:SetWidth(max(width - 4, 80)) end
	if errorText then errorText:SetWidth(max(width - 4, 80)) end
	if linkBox and createEdit then
		local boxW = createEdit:GetWidth() or max(rightW - 8, 80)
		linkBox:SetWidth(boxW)
		if linkText then linkText:SetWidth(max(boxW - 10, 40)) end
		if linkDrop then linkDrop:SetWidth(max(boxW - 10, 40)) end
	end
end

local function LayoutBelow()
	if not root or not statusText or not errorText then return end
	local anchor = left
	if selected and editor and editor:IsShown() then
		anchor = editor
	end
	statusText:ClearAllPoints()
	statusText:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -10)
	errorText:ClearAllPoints()
	errorText:SetPoint("TOPLEFT", statusText, "BOTTOMLEFT", 0, -4)
end

local function Build()
	root = CreateFrame("Frame", nil, UIParent)
	root:Hide()
	root:SetHeight(HOST_H)

	left = CreateFrame("Frame", nil, root)
	left:SetPoint("TOPLEFT", 0, 0)
	left:SetHeight(LIST_H + 22)
	local leftTitle = T.Text(left, 12, C.text)
	leftTitle:SetPoint("TOPLEFT", 0, 0)
	leftTitle:SetText("Saved profiles")

	list = CreateFrame("Frame", nil, left)
	list:SetPoint("TOPLEFT", 0, -20)
	list:SetHeight(LIST_H)
	T.Backdrop(list, C.panel, C.border)

	emptyText = T.Text(list, 12, C.dim)
	emptyText:SetPoint("CENTER", 0, 0)
	emptyText:SetText("No saved profiles.")
	emptyText:Hide()

	local i
	for i = 1, MAX_ROWS do
		local row = CreateRow(list, i)
		row:SetPoint("TOPLEFT", 1, -1 - (i - 1) * ROW_H)
		row:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * ROW_H)
		rows[i] = row
	end

	scrollBar = CreateFrame("Slider", nil, left)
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
	local function wheel(_, delta)
		if ns.Widgets and ns.Widgets.InnerWheel then
			ns.Widgets.InnerWheel(scrollBar, delta, 1)
		else
			local v = (scrollBar:GetValue() or 0) - delta
			local lo, hi = scrollBar:GetMinMaxValues()
			if v < lo then v = lo end
			if v > hi then v = hi end
			scrollBar:SetValue(v)
		end
	end
	scrollBar:EnableMouseWheel(true)
	scrollBar:SetScript("OnMouseWheel", wheel)
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", wheel)

	right = CreateFrame("Frame", nil, root)
	right:SetPoint("TOPRIGHT", 0, 0)
	right:SetHeight(LIST_H + 22)
	local rightTitle = T.Text(right, 12, C.text)
	rightTitle:SetPoint("TOPLEFT", 0, 0)
	rightTitle:SetText("New profile")

	createEdit = MakeEdit(right, 180)
	createEdit:SetPoint("TOPLEFT", 0, -24)
	createEdit:SetScript("OnEnterPressed", function()
		DoCreate()
	end)
	createEdit:SetScript("OnTextChanged", function()
		RefreshCreateSave()
	end)

	createBtn = MakeButton(right, 64, "Save")
	createBtn:SetPoint("TOPLEFT", createEdit, "BOTTOMLEFT", 0, -8)
	createBtn:SetHeight(22)
	createBtn:SetScript("OnClick", function()
		if createBtn._disabled then return end
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		DoCreate()
	end)
	RefreshCreateSave()

	importBtn = MakeButton(right, 64, "Import")
	importBtn:SetPoint("TOPLEFT", createBtn, "BOTTOMLEFT", 0, -6)
	importBtn:SetHeight(22)
	importBtn:SetScript("OnClick", function()
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		ShowImportPopup()
	end)

	linkBox = CreateFrame("Frame", nil, right)
	linkBox:SetHeight(80)
	linkBox:SetWidth(172)
	linkBox:SetPoint("TOPLEFT", createEdit, "BOTTOMLEFT", 0, -83)
	T.Backdrop(linkBox, { 16 / 255, 16 / 255, 16 / 255, 1 }, C.border)
	linkBox:Hide()

	linkText = T.Text(linkBox, 11, C.text)
	linkText:SetPoint("TOPLEFT", 5, -5)
	linkText:SetWidth(160)
	linkText:SetWordWrap(true)
	linkText:SetJustifyH("LEFT")
	linkText:SetText("When talents change to  activate actionbar profile")

	linkDrop = CreateFrame("Button", nil, linkBox)
	linkDrop:SetHeight(20)
	linkDrop:SetPoint("BOTTOMLEFT", 5, 5)
	T.Backdrop(linkDrop, C.widget, C.border)
	linkDrop.text = T.Text(linkDrop, 11, C.text)
	linkDrop.text:SetPoint("LEFT", 6, 0)
	linkDrop.text:SetPoint("RIGHT", -18, 0)
	linkDrop.text:SetJustifyH("LEFT")
	linkDrop.text:SetWordWrap(false)
	linkDrop.text:SetText("None")
	linkDrop.arrow = linkDrop:CreateTexture(nil, "OVERLAY")
	linkDrop.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
	linkDrop.arrow:SetWidth(12)
	linkDrop.arrow:SetHeight(12)
	linkDrop.arrow:SetPoint("RIGHT", -4, -2)
	if T.OnAccent then
		T.OnAccent(linkDrop, function(self, r, g, b) self.arrow:SetVertexColor(r, g, b, 1) end)
	end
	linkDrop:SetScript("OnEnter", function(self)
		if self._disabled then return end
		self:SetBackdropColor(unpack(C.widgetHover))
		if T.Tooltip then
			T.Tooltip(self, "Action bar profile", "When learned talents match this talent profile, restore the chosen action bar profile.")
		end
	end)
	linkDrop:SetScript("OnLeave", function(self)
		self:SetBackdropColor(unpack(C.widget))
		HideTip()
	end)
	linkDrop:SetScript("OnClick", function()
		OpenLinkDrop()
	end)
	linkDrop.value = ""

	editor = CreateFrame("Frame", nil, root)
	editor:SetPoint("TOPLEFT", left, "BOTTOMLEFT", 0, -10)
	editor:SetPoint("TOPRIGHT", left, "BOTTOMRIGHT", 0, -10)
	editor:SetHeight(78)
	editor:Hide()

	nameEdit = MakeEdit(editor, 180)
	nameEdit:SetPoint("TOPLEFT", 0, 0)
	nameEdit:SetScript("OnEnterPressed", function()
		DoSaveSelected()
	end)

	saveBtn = MakeButton(editor, 64, "Save")
	saveBtn:SetPoint("TOPLEFT", nameEdit, "BOTTOMLEFT", 0, -8)
	saveBtn:SetHeight(22)
	saveBtn:SetScript("OnClick", function()
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		DoSaveSelected()
	end)

	deleteBtn = MakeButton(editor, 100, "Delete profile")
	deleteBtn:SetPoint("LEFT", saveBtn, "RIGHT", 6, 0)
	deleteBtn:SetHeight(22)
	deleteBtn:SetScript("OnClick", function()
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		DoDelete()
	end)

	exportBtn = MakeButton(editor, 64, "Export")
	exportBtn:SetPoint("LEFT", deleteBtn, "RIGHT", 6, 0)
	exportBtn:SetHeight(22)
	exportBtn:SetScript("OnClick", function()
		if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
		ShowExportPopup()
	end)

	statusText = T.Text(root, 11, C.dim)
	statusText:SetPoint("TOPLEFT", left, "BOTTOMLEFT", 0, -10)
	statusText:SetWidth(536)
	statusText:SetJustifyH("LEFT")
	statusText:SetWordWrap(true)
	SetStatus(nil, false)

	errorText = T.Text(root, 11, C.danger)
	errorText:SetPoint("TOPLEFT", statusText, "BOTTOMLEFT", 0, -4)
	errorText:SetWidth(536)
	errorText:SetJustifyH("LEFT")
	errorText:SetWordWrap(true)
	errorText:Hide()

	built = true
end

function UI.Bind(plugin)
	P = plugin
end

function UI.Mount(host)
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
	Store.Ensure()
	Talents.SyncActiveFromLearned()
	root:SetParent(host)
	root:ClearAllPoints()
	root:SetAllPoints(host)
	root:Show()
	Layout(host:GetWidth())
	UI.Refresh()
end

function UI.Refresh()
	if not root or not root:IsShown() then return end
	Talents.SyncActiveFromLearned()
	RefreshList()
	RefreshApplyButtons()
	RefreshCreateSave()
	if selected and Store.TalentGet(selected) then
		if editor then editor:Show() end
		if nameEdit and not nameEdit.hasFocus then
			nameEdit:SetText(selected)
		end
	elseif editor then
		editor:Hide()
	end
	RefreshLinkBox()
	LayoutBelow()
	ShowErrors()
end

function UI.OnCombatChanged()
	RefreshApplyButtons()
end

function UI.OnTalentsChanged()
	if not root or not root:IsShown() then return end
	if Talents.PreviewSpent() == 0 and statusMsg and statusMsg:find("Preview filled", 1, true) then
		SetStatus(nil, false)
	end
	UI.Refresh()
end

function UI.Unmount()
	HideTip()
	ClosePopups()
	CloseLinkPopup()
	if not root then return end
	root:Hide()
	root:SetParent(UIParent)
	root:ClearAllPoints()
end
