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
		{ type = "description", fontSize = "small", label = "Select a talent profile to link an action bar profile. When learned talents match that build, the linked bars restore after a short delay. This only works out of combat." },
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

local SWAP_DELAY = 0.4
local swapTimer
local settleTimer
local lastAppliedMatch
local lastLearnedKey
local settleKey
local loadQuiet = true
local swapAfterTalentChange = false
local pendingCombat = false
local incompleteRetry = false
local readyTries = 0
local settleTries = 0
local ScheduleLinkedBarSwap
local TryLinkedBarSwap
local ScheduleLoadSettle
local HandleLearnedTalentEvent

local function InCombat()
	return InCombatLockdown and InCombatLockdown() and true or false
end

local function CancelSwapTimer()
	if swapTimer and swapTimer.Cancel then swapTimer:Cancel() end
	swapTimer = nil
end

local function CancelSettleTimer()
	if settleTimer and settleTimer.Cancel then settleTimer:Cancel() end
	settleTimer = nil
end

local function LearnedKey()
	if not UTS.Talents or not UTS.Talents.ReadLearned then return nil end
	if UTS.Talents.TalentInfoReady and not UTS.Talents.TalentInfoReady() then return nil end
	local learned = UTS.Talents.ReadLearned()
	if not learned or type(learned.ranks) ~= "table" then return nil end
	local group = UTS.Talents.ActiveGroup and UTS.Talents.ActiveGroup() or 1
	local parts = { tostring(group) }
	local tab
	for tab = 1, 3 do
		local row = learned.ranks[tab]
		if type(row) == "table" then
			local i
			for i = 1, #row do
				parts[#parts + 1] = tostring(row[i] or 0)
			end
		end
		parts[#parts + 1] = "/"
	end
	return table.concat(parts, ",")
end

ScheduleLinkedBarSwap = function()
	CancelSwapTimer()
	if P and P.After then
		swapTimer = P:After(SWAP_DELAY, function()
			swapTimer = nil
			TryLinkedBarSwap()
		end)
	else
		TryLinkedBarSwap()
	end
end

ScheduleLoadSettle = function()
	CancelSettleTimer()
	loadQuiet = true
	if P and P.After then
		settleTimer = P:After(SWAP_DELAY, function()
			settleTimer = nil
			local key = LearnedKey()
			if not key then
				settleTries = settleTries + 1
				if settleTries < 25 then
					ScheduleLoadSettle()
				end
				return
			end
			settleTries = 0
			if settleKey ~= key then
				settleKey = key
				lastLearnedKey = key
				ScheduleLoadSettle()
				return
			end
			lastLearnedKey = key
			loadQuiet = false
		end)
	else
		lastLearnedKey = LearnedKey()
		settleKey = lastLearnedKey
		loadQuiet = false
	end
end

local function BeginLoadQuiet()
	CancelSwapTimer()
	swapAfterTalentChange = false
	pendingCombat = false
	incompleteRetry = false
	lastAppliedMatch = nil
	readyTries = 0
	settleTries = 0
	settleKey = nil
	ScheduleLoadSettle()
end

HandleLearnedTalentEvent = function()
	local key = LearnedKey()
	if loadQuiet then
		if key then
			if (lastLearnedKey and key ~= lastLearnedKey) or not settleTimer then
				settleKey = nil
				ScheduleLoadSettle()
			end
			lastLearnedKey = key
		end
		return
	end
	if not key then
		if swapAfterTalentChange or pendingCombat or incompleteRetry then
			ScheduleLinkedBarSwap()
		end
		return
	end
	if key == lastLearnedKey then
		return
	end
	lastLearnedKey = key
	swapAfterTalentChange = true
	incompleteRetry = false
	lastAppliedMatch = nil
	ScheduleLinkedBarSwap()
end

TryLinkedBarSwap = function()
	if not swapAfterTalentChange and not pendingCombat and not incompleteRetry then
		return
	end
	if not UTS.Talents or not UTS.Bars or not UTS.Store then return end
	if UTS.Talents.TalentInfoReady and not UTS.Talents.TalentInfoReady() then
		readyTries = readyTries + 1
		if readyTries < 10 then
			ScheduleLinkedBarSwap()
		end
		return
	end
	readyTries = 0
	local match = UTS.Talents.MatchingLearnedProfile and UTS.Talents.MatchingLearnedProfile()
	if not match then
		lastAppliedMatch = nil
		pendingCombat = false
		incompleteRetry = false
		swapAfterTalentChange = false
		return
	end
	if match == lastAppliedMatch and not pendingCombat and not incompleteRetry then
		swapAfterTalentChange = false
		return
	end
	local bar = UTS.Store.GetTalentBarLink and UTS.Store.GetTalentBarLink(match) or ""
	if type(bar) ~= "string" or bar == "" then
		lastAppliedMatch = match
		pendingCombat = false
		incompleteRetry = false
		swapAfterTalentChange = false
		return
	end
	if InCombat() then
		pendingCombat = true
		return
	end
	pendingCombat = false
	if not incompleteRetry then
		local active = UTS.Store.GetActive and UTS.Store.GetActive() or ""
		if type(active) == "string" and active ~= "" and UTS.Store.Get and UTS.Store.Get(active) then
			local savedOk = UTS.Bars.SaveProfile(active)
			if not savedOk then
				return
			end
		end
	end
	local ok, result = UTS.Bars.RestoreProfile(bar)
	if not ok then
		if InCombat() then
			pendingCombat = true
		end
		return
	end
	if type(result) == "number" and result > 0 and not incompleteRetry then
		incompleteRetry = true
		ScheduleLinkedBarSwap()
		return
	end
	incompleteRetry = false
	swapAfterTalentChange = false
	lastAppliedMatch = match
	if UTS.UI and UTS.UI.Refresh then UTS.UI.Refresh() end
	if MLO and MLO.Print then
		if type(result) == "number" and result > 0 then
			MLO:Print("Restored action bar profile " .. bar .. " for talents " .. match .. ", with " .. result .. " failed slot" .. (result == 1 and "" or "s") .. ".")
		else
			MLO:Print("Restored action bar profile " .. bar .. " for talents " .. match .. ".")
		end
	end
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
	self:RegisterEvent("SPELLS_CHANGED")
	watchTries = 0
	EnsureResetWatch()
	BeginLoadQuiet()
end

function def:OnDisable()
	CancelSwapTimer()
	CancelSettleTimer()
	loadQuiet = true
	lastLearnedKey = nil
	settleKey = nil
	settleTries = 0
	lastAppliedMatch = nil
	swapAfterTalentChange = false
	pendingCombat = false
	incompleteRetry = false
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
	if pendingCombat then
		ScheduleLinkedBarSwap()
	end
end

function def:PLAYER_TALENT_UPDATE()
	RefreshMounted()
	ScheduleResetCheck()
	HandleLearnedTalentEvent()
end

function def:CHARACTER_POINTS_CHANGED()
	RefreshMounted()
	ScheduleResetCheck()
	HandleLearnedTalentEvent()
end

function def:ACTIVE_TALENT_GROUP_CHANGED()
	RefreshMounted()
	if UTS.Talents and UTS.Talents.SnapshotResetWatch then
		UTS.Talents.SnapshotResetWatch()
	end
	HandleLearnedTalentEvent()
end

function def:SPELLS_CHANGED()
	if loadQuiet then return end
	if swapAfterTalentChange or pendingCombat or incompleteRetry then
		ScheduleLinkedBarSwap()
	end
end

function def:PLAYER_ENTERING_WORLD()
	watchTries = 0
	if UTS.Talents and UTS.Talents.SnapshotResetWatch then
		UTS.Talents.SnapshotResetWatch()
	end
	EnsureResetWatch()
	BeginLoadQuiet()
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
