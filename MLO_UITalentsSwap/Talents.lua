-- MLO - UI & Talents Swap talent save and preview apply
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local Store = ns.UITswap
if not Store then return end

local Talents = {}
ns.UITalentsSwap = ns.UITalentsSwap or {}
ns.UITalentsSwap.Talents = Talents

local tonumber, type, pairs = tonumber, type, pairs
local function GetTalentInfo(...)
	return _G.GetTalentInfo(...)
end
local function GetTalentTabInfo(...)
	return _G.GetTalentTabInfo(...)
end
local function GetNumTalentTabs(...)
	return _G.GetNumTalentTabs(...)
end
local function GetNumTalents(...)
	return _G.GetNumTalents(...)
end
local function GetUnspentTalentPoints(...)
	return _G.GetUnspentTalentPoints(...)
end
local function GetGroupPreviewTalentPointsSpent(...)
	return _G.GetGroupPreviewTalentPointsSpent(...)
end
local function GetActiveTalentGroup(...)
	return _G.GetActiveTalentGroup(...)
end
local function AddPreviewTalentPoints(...)
	return _G.AddPreviewTalentPoints(...)
end
local function ResetGroupPreviewTalentPoints(...)
	return _G.ResetGroupPreviewTalentPoints(...)
end
local function SetCVar(...)
	return _G.SetCVar(...)
end
local function LoadAddOn(...)
	return _G.LoadAddOn(...)
end
local function ShowUIPanel(...)
	return _G.ShowUIPanel(...)
end
local function InCombatLockdown(...)
	return _G.InCombatLockdown(...)
end

local SAVE_WARN = "You need to activate/save talent tree first"
local lastErrors = {}

local function Wipe(t)
	for k in pairs(t) do t[k] = nil end
	return t
end

local function AddError(msg)
	lastErrors[#lastErrors + 1] = msg
end

local function Num(v)
	return tonumber(v) or 0
end

function Talents.LastErrors()
	return lastErrors
end

function Talents.SaveWarning()
	return SAVE_WARN
end

function Talents.ActiveGroup()
	if GetActiveTalentGroup then
		return GetActiveTalentGroup(false, false) or 1
	end
	return 1
end

function Talents.SpentPoints()
	if not GetTalentTabInfo then return 0 end
	local group = Talents.ActiveGroup()
	local n = GetNumTalentTabs and GetNumTalentTabs(false, false) or 3
	local total = 0
	local i
	for i = 1, n do
		local spent = select(3, GetTalentTabInfo(i, false, false, group))
		total = total + Num(spent)
	end
	return total
end

function Talents.UnspentPoints()
	if not GetUnspentTalentPoints then return 0 end
	return Num(GetUnspentTalentPoints(false, false, Talents.ActiveGroup()))
end

function Talents.PreviewSpent()
	if not GetGroupPreviewTalentPointsSpent then return 0 end
	return Num(GetGroupPreviewTalentPointsSpent(false, Talents.ActiveGroup()))
end

function Talents.LearnedSpec()
	if not GetTalentTabInfo then return "0/0/0" end
	local group = Talents.ActiveGroup()
	local a = Num(select(3, GetTalentTabInfo(1, false, false, group)))
	local b = Num(select(3, GetTalentTabInfo(2, false, false, group)))
	local c = Num(select(3, GetTalentTabInfo(3, false, false, group)))
	return a .. "/" .. b .. "/" .. c
end

local function ReadRanks(usePreview)
	if not GetTalentInfo or not GetNumTalents then return nil end
	local group = Talents.ActiveGroup()
	local ranks = {}
	local tab
	for tab = 1, 3 do
		ranks[tab] = {}
		local n = GetNumTalents(tab, false, false) or 0
		local i
		for i = 1, n do
			local learned = Num(select(5, GetTalentInfo(tab, i, false, false, group)))
			if usePreview then
				local preview = select(9, GetTalentInfo(tab, i, false, false, group))
				ranks[tab][i] = preview ~= nil and Num(preview) or learned
			else
				ranks[tab][i] = learned
			end
		end
	end
	return ranks
end

function Talents.ReadLearned()
	local ranks = ReadRanks(false)
	if not ranks then return nil end
	return {
		spec = Talents.LearnedSpec(),
		ranks = ranks,
	}
end

function Talents.ReadPreview()
	local ranks = ReadRanks(true)
	if not ranks then return nil end
	return {
		spec = Talents.LearnedSpec(),
		ranks = ranks,
	}
end

function Talents.CurrentRanks()
	if Talents.PreviewSpent() > 0 then
		local preview = Talents.ReadPreview()
		return preview and preview.ranks or nil
	end
	local learned = Talents.ReadLearned()
	return learned and learned.ranks or nil
end

local function RankAt(row, i)
	if type(row) ~= "table" then return 0 end
	return tonumber(row[i] or row[tostring(i)]) or 0
end

local function RowLen(row)
	if type(row) ~= "table" then return 0 end
	local n = #row
	local k
	for k in pairs(row) do
		local i = tonumber(k)
		if i and i > n then n = i end
	end
	return n
end

local function RankCount(build)
	if type(build) ~= "table" or type(build.ranks) ~= "table" then return 0 end
	local total = 0
	local tab
	for tab = 1, 3 do
		local row = build.ranks[tab]
		if type(row) == "table" then
			local i
			for i = 1, RowLen(row) do
				total = total + RankAt(row, i)
			end
		end
	end
	return total
end

function Talents.RanksEqual(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	local tab
	for tab = 1, 3 do
		local ra = a[tab]
		local rb = b[tab]
		if type(ra) ~= "table" or type(rb) ~= "table" then return false end
		local n = RowLen(ra)
		local m = RowLen(rb)
		if m > n then n = m end
		local i
		for i = 1, n do
			if RankAt(ra, i) ~= RankAt(rb, i) then
				return false
			end
		end
	end
	return true
end

function Talents.ProfileMatchesCurrent(name)
	local build = Store.TalentGet(name)
	if not build or type(build.ranks) ~= "table" then return false end
	local current = Talents.CurrentRanks()
	if not current then return false end
	return Talents.RanksEqual(current, build.ranks)
end

function Talents.CanSave()
	if Talents.UnspentPoints() > 0 then return false, SAVE_WARN end
	if Talents.PreviewSpent() > 0 then return false, SAVE_WARN end
	if Talents.SpentPoints() <= 0 then return false, SAVE_WARN end
	return true
end

function Talents.SaveProfile(name)
	local cleaned, err = Store.ValidateName(name)
	if not cleaned then return false, err end
	local ok, warn = Talents.CanSave()
	if not ok then return false, warn end
	local build = Talents.ReadLearned()
	if not build then return false, SAVE_WARN end
	local putOk, saved = Store.TalentPut(cleaned, build)
	if not putOk then return false, saved end
	return true, saved
end

local function MatchRanks(ranks)
	if type(ranks) ~= "table" then return nil end
	local probe = { ranks = ranks }
	if RankCount(probe) <= 0 then return nil end
	local names = Store.TalentListNames()
	local active = Store.GetTalentActive()
	if active ~= "" then
		local build = Store.TalentGet(active)
		if build and Talents.RanksEqual(ranks, build.ranks) then
			return active
		end
	end
	local i
	for i = 1, #names do
		local name = names[i]
		local build = Store.TalentGet(name)
		if build and Talents.RanksEqual(ranks, build.ranks) then
			return name
		end
	end
	return nil
end

function Talents.MatchingProfile()
	return MatchRanks(Talents.CurrentRanks())
end

function Talents.MatchingLearnedProfile()
	local learned = Talents.ReadLearned()
	return MatchRanks(learned and learned.ranks or nil)
end

function Talents.SyncActiveFromLearned()
	local active = Store.GetTalentActive()
	if active ~= "" and not Store.TalentGet(active) then
		Store.SetTalentActive("")
		return ""
	end
	return active
end

local function BuildFits(build)
	if type(build) ~= "table" or type(build.ranks) ~= "table" then
		return false, "That talent profile is incomplete."
	end
	if not GetNumTalents or not GetTalentInfo then
		return false, "Talent data is not available."
	end
	local group = Talents.ActiveGroup()
	local tab
	for tab = 1, 3 do
		local row = build.ranks[tab]
		if type(row) ~= "table" then
			return false, "That talent profile is incomplete."
		end
		local n = GetNumTalents(tab, false, false) or 0
		if #row > n then
			return false, "That talent profile does not fit this class."
		end
		local i
		for i = 1, #row do
			local want = tonumber(row[i]) or 0
			local maxRank = Num(select(6, GetTalentInfo(tab, i, false, false, group)))
			if want < 0 or want > maxRank then
				return false, "That talent profile does not fit this class."
			end
		end
	end
	return true
end

function Talents.BuildFits(build)
	return BuildFits(build)
end

function Talents.ApplyBlockReason(name)
	if InCombatLockdown and InCombatLockdown() then
		return "You cannot apply talents while you are in combat."
	end
	local build = Store.TalentGet(name)
	if not build then
		return "No profile with that name exists."
	end
	if Talents.SpentPoints() > 0 or Talents.UnspentPoints() <= 0 then
		return "Reset your talents first."
	end
	local need = RankCount(build)
	if Talents.UnspentPoints() < need then
		return "You do not have enough talent points for that profile."
	end
	local fits, why = BuildFits(build)
	if not fits then return why end
	return nil
end

local function PreviewRank(tab, index, group)
	return Num(select(9, GetTalentInfo(tab, index, false, false, group)))
end

local function FillPreview(build, group)
	if not AddPreviewTalentPoints or not GetTalentInfo then
		return false, "Talent preview is not available."
	end
	local guard = 0
	while true do
		guard = guard + 1
		if guard > 80 then
			return false, "Could not preview that talent build."
		end
		local missing, progressed = false, false
		local tab
		for tab = 1, 3 do
			local row = build.ranks[tab]
			local i
			for i = 1, #row do
				local want = tonumber(row[i]) or 0
				local have = PreviewRank(tab, i, group)
				if have < want then
					AddPreviewTalentPoints(tab, i, want - have, false, group)
					local now = PreviewRank(tab, i, group)
					if now < want then
						missing = true
					elseif now > have then
						progressed = true
					end
				end
			end
		end
		if not missing then
			return true
		end
		if not progressed then
			return false, "Could not preview that talent build."
		end
	end
end

local function ShowTalentFrame()
	if LoadAddOn then LoadAddOn("Blizzard_TalentUI") end
	local frame = _G.PlayerTalentFrame
	if not frame then return end
	if ShowUIPanel then
		ShowUIPanel(frame)
	elseif frame.Show then
		frame:Show()
	end
end

function Talents.ApplyProfile(name)
	Wipe(lastErrors)
	name = Store.ValidateName(name)
	if not name then
		return false, "No profile with that name exists."
	end
	local why = Talents.ApplyBlockReason(name)
	if why then
		AddError(why)
		return false, why
	end
	local build = Store.TalentGet(name)
	local group = Talents.ActiveGroup()
	if SetCVar then SetCVar("previewTalents", "1") end
	ShowTalentFrame()
	if ResetGroupPreviewTalentPoints then
		ResetGroupPreviewTalentPoints(false, group)
	end
	local ok, err = FillPreview(build, group)
	if not ok then
		if ResetGroupPreviewTalentPoints then
			ResetGroupPreviewTalentPoints(false, group)
		end
		AddError(err)
		return false, err
	end
	Store.SetTalentActive(name)
	return true, name
end

local lastGroup, lastSpent, resetReady

function Talents.TalentInfoReady()
	if not GetTalentTabInfo then return false end
	local name = GetTalentTabInfo(1, false, false, Talents.ActiveGroup())
	return type(name) == "string" and name ~= ""
end

function Talents.ResetWatchReady()
	return resetReady and true or false
end

function Talents.SnapshotResetWatch()
	if not Talents.TalentInfoReady() then
		resetReady = false
		return false
	end
	lastGroup = Talents.ActiveGroup()
	lastSpent = Talents.SpentPoints()
	resetReady = true
	return true
end

-- True only when the active spec just went from spent talents to a full reset.
-- Login, level-up, Learn, and dual-spec swaps do not count.
function Talents.ConsumeTalentReset()
	if not Talents.TalentInfoReady() then
		return false
	end
	local group = Talents.ActiveGroup()
	local spent = Talents.SpentPoints()
	local unspent = Talents.UnspentPoints()
	if not resetReady then
		if spent > 0 then
			lastGroup, lastSpent, resetReady = group, spent, true
		end
		return false
	end
	if group ~= lastGroup then
		lastGroup, lastSpent = group, spent
		return false
	end
	-- Spent can clear a frame before unspent points update. Keep lastSpent until
	-- the reset is confirmed so the next check can still see the drop.
	if lastSpent > 0 and spent == 0 and unspent <= 0 then
		return false
	end
	local reset = lastSpent > 0 and spent == 0 and unspent > 0
	lastSpent = spent
	return reset and true or false
end
