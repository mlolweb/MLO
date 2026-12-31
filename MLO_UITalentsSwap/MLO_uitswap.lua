-- MLO - UI & Talents Swap plugin
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local UTS = ns.UITalentsSwap
if not UTS or not UTS.Store or not UTS.Bars or not UTS.UI or not UTS.Talents or not UTS.TalentsUI then return end

local P

local function InfoTab()
	return {
		{ type = "header", label = "Actionbars" },
		{ type = "description", fontSize = "small", label = "Save the current bars as a named profile. Profiles are shared by every character of the same class." },
		{ type = "description", fontSize = "small", label = "Use restores a profile. This only works out of combat." },
		{ type = "description", fontSize = "small", label = "Click a profile name to save, rename, or delete it." },
		{ type = "description", fontSize = "small", label = "Restore puts back the highest known spell rank, items, macros, companions, and equipment sets. Items must be in your bags. Key bindings are not saved." },
		{ type = "description", fontSize = "small", label = "Recreate missing macros is on by default." },
		{ type = "description", fontSize = "small", label = "If ActionBarSaver is installed, enabling this feature imports those profiles once." },
		{ type = "header", label = "Talents" },
		{ type = "description", fontSize = "small", label = "Talents saves named talent builds for this class so you can switch to one after a talent reset." },
		{ type = "description", fontSize = "small", label = "Save stores the talents learned on the active spec. Profiles are shared by every character of the same class. Glyphs are not saved." },
		{ type = "description", fontSize = "small", label = "After you reset talents, this tab opens. Apply fills the preview. Click Learn in the talent window to use that build. Apply only works out of combat." },
		{ type = "description", fontSize = "small", label = "Import saves a build from a talent calculator or MLO export string. Export copies the selected profile." },
	}
end

local function ActionbarsTab()
	return {
		{
			type = "custom",
			height = UTS.UI.HostHeight and UTS.UI.HostHeight() or 520,
			setup = function(host)
				if UTS.UI then UTS.UI.Mount(host) end
			end,
			refresh = function()
				if UTS.UI then UTS.UI.Refresh() end
			end,
			teardown = function()
				if UTS.UI then UTS.UI.Unmount() end
			end,
		},
	}
end

local function TalentsTab()
	return {
		{
			type = "custom",
			height = UTS.TalentsUI.HostHeight and UTS.TalentsUI.HostHeight() or 520,
			setup = function(host)
				if UTS.TalentsUI then UTS.TalentsUI.Mount(host) end
			end,
			refresh = function()
				if UTS.TalentsUI then UTS.TalentsUI.Refresh() end
			end,
			teardown = function()
				if UTS.TalentsUI then UTS.TalentsUI.Unmount() end
			end,
		},
	}
end

local def = {
	id = "uitswap",
	name = "UI & Talents Swap",
	version = MLO.FeatureVersions and MLO.FeatureVersions.uitswap or "",
	category = "Interface",
	desc = "Save and restore action bar and talent profiles.",
	icon = "Interface\\Icons\\INV_Scroll_05",
	defaultEnabled = false,
	defaults = {},
	settings = {},
	settingsTabs = {
		{ id = "actionbars", label = "Actionbars", settings = ActionbarsTab },
		{ id = "talents", label = "Talents", settings = TalentsTab },
		{ id = "info", label = "Info", settings = InfoTab },
	},
}

local function RefreshMounted()
	if UTS.UI and UTS.UI.Refresh then UTS.UI.Refresh() end
	if UTS.TalentsUI and UTS.TalentsUI.OnTalentsChanged then
		UTS.TalentsUI.OnTalentsChanged()
	end
end

local resetCheck
local watchTries = 0

local function OpenTalentsAfterReset()
	if not UTS.Talents or not UTS.Talents.ConsumeTalentReset then return end
	if not UTS.Talents.ConsumeTalentReset() then return end
	if ns.Window and ns.Window.Open then
		ns.Window.Open("uitswap", "talents")
	end
end

local function EnsureResetWatch()
	if not UTS.Talents or not UTS.Talents.SnapshotResetWatch then return end
	if UTS.Talents.ResetWatchReady and UTS.Talents.ResetWatchReady() then return end
	if UTS.Talents.SnapshotResetWatch() then
		watchTries = 0
		return
	end
	watchTries = watchTries + 1
	if watchTries < 25 and P and P.After then
		P:After(0.1, EnsureResetWatch)
	end
end

local function ScheduleResetCheck()
	-- Do not snapshot a tree that is already empty: that would hide the reset.
	if UTS.Talents and not (UTS.Talents.ResetWatchReady and UTS.Talents.ResetWatchReady()) then
		if UTS.Talents.SpentPoints and UTS.Talents.SpentPoints() > 0 then
			EnsureResetWatch()
		end
	end
	if resetCheck and resetCheck.Cancel then resetCheck:Cancel() end
	if P and P.After then
		resetCheck = P:After(0.05, function()
			resetCheck = nil
			if UTS.Talents and not (UTS.Talents.ResetWatchReady and UTS.Talents.ResetWatchReady()) then
				if UTS.Talents.SpentPoints and UTS.Talents.SpentPoints() > 0 then
					EnsureResetWatch()
				end
			end
			OpenTalentsAfterReset()
		end)
	else
		OpenTalentsAfterReset()
	end
end

function def:OnInitialize()
	P = self
	if UTS.Store.Ensure then UTS.Store.Ensure() end
	if UTS.UI then UTS.UI.Bind(self) end
	if UTS.TalentsUI then UTS.TalentsUI.Bind(self) end
end

function def:OnEnable()
	P = self
	if UTS.Store.Ensure then UTS.Store.Ensure() end
	if UTS.Store.TryImportFromABS then UTS.Store.TryImportFromABS() end
	if UTS.UI then UTS.UI.Bind(self) end
	if UTS.TalentsUI then UTS.TalentsUI.Bind(self) end
	self:RegisterEvent("PLAYER_REGEN_DISABLED")
	self:RegisterEvent("PLAYER_REGEN_ENABLED")
	self:RegisterEvent("PLAYER_TALENT_UPDATE")
	self:RegisterEvent("CHARACTER_POINTS_CHANGED")
	self:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
	self:RegisterEvent("PREVIEW_TALENT_POINTS_CHANGED")
	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	watchTries = 0
	EnsureResetWatch()
end

function def:OnDisable()
	if UTS.UI then UTS.UI.Unmount() end
	if UTS.TalentsUI then UTS.TalentsUI.Unmount() end
end

function def:PLAYER_REGEN_DISABLED()
	if UTS.UI and UTS.UI.OnCombatChanged then UTS.UI.OnCombatChanged() end
	if UTS.TalentsUI and UTS.TalentsUI.OnCombatChanged then UTS.TalentsUI.OnCombatChanged() end
end

function def:PLAYER_REGEN_ENABLED()
	if UTS.UI and UTS.UI.OnCombatChanged then UTS.UI.OnCombatChanged() end
	if UTS.TalentsUI and UTS.TalentsUI.OnCombatChanged then UTS.TalentsUI.OnCombatChanged() end
end

function def:PLAYER_TALENT_UPDATE()
	RefreshMounted()
	ScheduleResetCheck()
end

function def:CHARACTER_POINTS_CHANGED()
	RefreshMounted()
	ScheduleResetCheck()
end

function def:ACTIVE_TALENT_GROUP_CHANGED()
	RefreshMounted()
	if UTS.Talents and UTS.Talents.SnapshotResetWatch then
		UTS.Talents.SnapshotResetWatch()
	end
end

function def:PLAYER_ENTERING_WORLD()
	watchTries = 0
	if UTS.Talents and UTS.Talents.SnapshotResetWatch then
		UTS.Talents.SnapshotResetWatch()
	end
	EnsureResetWatch()
	if P and P.After then
		P:After(0.2, function()
			if UTS.Talents and UTS.Talents.SnapshotResetWatch then
				UTS.Talents.SnapshotResetWatch()
			end
		end)
	end
end

function def:PREVIEW_TALENT_POINTS_CHANGED()
	RefreshMounted()
end

if _G.MLO and _G.MLO.RegisterPlugin then
	P = _G.MLO:RegisterPlugin(def) or P
end
