-- MLO - Interrupt Bar duel filter
-- Created by Sorcher @ Icecrown
--
-- Countdown text matches the working duelinit checks: system chat
-- "Duel starting: 3" and the client DUEL_COUNTDOWN string.
-- Cooldowns keep running for everyone. While a duel is active the bar
-- shows only the duel opponent (and that opponent's summoned pet).
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local IB = ns.InterruptBar
if not IB then return end

local type, tonumber, tostring = type, tonumber, tostring
local lower, find, match, gsub = string.lower, string.find, string.match, string.gsub
local band = bit.band

local Duel = {}
IB.Duel = Duel

local TYPE_PLAYER = 0x00000400
local P
local active = false
local foeName
local foeGuid
local foeUnit
local owners = {}
local watch

local function ShortName(name)
	if type(name) ~= "string" or name == "" then return nil end
	local short = match(name, "^([^%-]+)") or name
	short = gsub(short, "^%s+", "")
	short = gsub(short, "%s+$", "")
	if short == "" then return nil end
	return lower(short)
end

local function StripChat(msg)
	msg = gsub(msg, "|c%x%x%x%x%x%x%x%x", "")
	msg = gsub(msg, "|r", "")
	msg = gsub(msg, "|T.-|t", "")
	msg = gsub(msg, "|H.-|h", "")
	msg = gsub(msg, "|h", "")
	return msg
end

local function NormalizeMsg(msg)
	local plain = lower(StripChat(tostring(msg or "")))
	plain = gsub(plain, "%s+", " ")
	plain = gsub(plain, "^%s+", "")
	plain = gsub(plain, "%s+$", "")
	plain = gsub(plain, "[%!%.]+$", "")
	return plain
end

function Duel.IsCountdown(msg)
	if type(msg) ~= "string" or msg == "" then return false end
	local plain = NormalizeMsg(msg)
	if plain == "" then return false end
	if find(plain, "duel starting", 1, true) then return true end
	if find(plain, "duel begins", 1, true) then return true end
	local fmt = _G.DUEL_COUNTDOWN
	if type(fmt) == "string" and fmt ~= "" then
		local prefix = match(fmt, "^(.-)%%")
		if prefix and prefix ~= "" then
			prefix = NormalizeMsg(prefix)
			prefix = gsub(prefix, "[%s:%-]+$", "")
			if prefix ~= "" and find(plain, prefix, 1, true) then return true end
		end
	end
	if find(plain, "duel", 1, true) then
		if find(plain, "start", 1, true) then return true end
		if match(plain, "duel[^%d]*%d") then return true end
	end
	return false
end

local function UnitNameOf(unit)
	if not unit or not _G.UnitExists or not _G.UnitExists(unit) then return nil end
	if _G.UnitIsPlayer and not _G.UnitIsPlayer(unit) then return nil end
	return _G.UnitName and _G.UnitName(unit)
end

local function GuidOf(unit)
	if not unit or not _G.UnitGUID or not _G.UnitExists or not _G.UnitExists(unit) then return nil end
	return _G.UnitGUID(unit)
end

local function RememberUnit(unit)
	local name = UnitNameOf(unit)
	if not name then return false end
	local key = ShortName(name)
	if not key then return false end
	if foeName and key ~= foeName then return false end
	foeName = key
	foeGuid = GuidOf(unit) or foeGuid
	foeUnit = unit
	return true
end

local function ResolveFoe()
	if foeUnit and RememberUnit(foeUnit) then return end
	local units = { "target", "focus" }
	local i
	for i = 1, #units do
		if RememberUnit(units[i]) then return end
	end
end

local function PlayerDead()
	if _G.UnitIsDeadOrGhost and _G.UnitIsDeadOrGhost("player") then return true end
	if _G.UnitIsDead and _G.UnitIsDead("player") then return true end
	return false
end

local function FoeDead()
	if foeUnit and _G.UnitExists and _G.UnitExists(foeUnit) then
		local name = UnitNameOf(foeUnit)
		if name and ShortName(name) == foeName then
			if _G.UnitIsDeadOrGhost and _G.UnitIsDeadOrGhost(foeUnit) then return true end
			if _G.UnitIsDead and _G.UnitIsDead(foeUnit) then return true end
		end
	end
	return false
end

local function StopWatch()
	if watch then
		watch:Cancel()
		watch = nil
	end
end

local function RefreshBar()
	if IB.Bar and IB.Bar.Layout then IB.Bar.Layout() end
end

function Duel.Active()
	return active and true or false
end

function Duel.NoteSummon(ownerGuid, petGuid)
	if type(ownerGuid) ~= "string" or ownerGuid == "" then return end
	if type(petGuid) ~= "string" or petGuid == "" then return end
	owners[petGuid] = ownerGuid
end

function Duel.OwnerOf(guid)
	if type(guid) ~= "string" then return nil end
	return owners[guid]
end

function Duel.NoteCast(guid, name, flags)
	if not active then return end
	flags = tonumber(flags) or 0
	if band(flags, TYPE_PLAYER) == 0 then return end
	local key = ShortName(name)
	if foeName and key and key ~= foeName then return end
	if not foeName and not foeGuid then
		if key and type(guid) == "string" and guid ~= "" then
			foeName = key
			foeGuid = guid
		end
		return
	end
	if key then foeName = key end
	if type(guid) == "string" and guid ~= "" then foeGuid = guid end
end

function Duel.IsFoePlayer(guid, name, flags)
	if not active then return false end
	flags = tonumber(flags) or 0
	if flags ~= 0 and band(flags, TYPE_PLAYER) == 0 then return false end
	if foeGuid and guid == foeGuid then return true end
	if foeName and ShortName(name) == foeName then return true end
	return false
end

function Duel.Shows(guid, ownerGuid, name)
	if not active then return true end
	if foeGuid then
		if guid == foeGuid or ownerGuid == foeGuid then return true end
		if owners[guid] == foeGuid then return true end
	end
	if foeName and ShortName(name) == foeName then return true end
	return false
end

function Duel.IsSource(guid, name, flags)
	if not active then return false end
	flags = tonumber(flags) or 0
	local owner = owners[guid]
	if foeGuid and (guid == foeGuid or owner == foeGuid) then return true end
	if band(flags, TYPE_PLAYER) ~= 0 and foeName and ShortName(name) == foeName then return true end
	return false
end

local function End()
	if not active and not foeName and not foeGuid then
		StopWatch()
		return
	end
	active = false
	foeName = nil
	foeGuid = nil
	foeUnit = nil
	StopWatch()
	RefreshBar()
end

local function CheckDeath()
	if not active then return end
	ResolveFoe()
	if PlayerDead() or FoeDead() then End() end
end

local function StartWatch()
	StopWatch()
	if P and P.NewTicker then
		watch = P:NewTicker(0.2, CheckDeath)
	end
end

function Duel.Begin()
	ResolveFoe()
	active = true
	StartWatch()
	RefreshBar()
end

function Duel.Finish()
	End()
end

function Duel.RememberName(name)
	local key = ShortName(name)
	if not key then return end
	foeName = key
	foeGuid = nil
	foeUnit = nil
end

local function ChatMessage(event, a1, a2)
	if event == "CHAT_MSG_SYSTEM" then return a1 end
	if type(a2) == "string" and a2 ~= "" then return a2 end
	if type(a1) == "string" and a1 ~= "" then return a1 end
	return nil
end

function Duel.OnEvent(plugin, event, a1, a2)
	if not plugin or not plugin:IsRunning() then return end
	if event == "DUEL_REQUESTED" then
		Duel.RememberName(a1)
		return
	end
	if event == "DUEL_FINISHED" or event == "PLAYER_DEAD" or event == "PLAYER_ENTERING_WORLD" then
		if event == "PLAYER_ENTERING_WORLD" then
			foeName = nil
			foeGuid = nil
			foeUnit = nil
		end
		End()
		return
	end
	if event == "UNIT_HEALTH" or event == "UNIT_TARGET" then
		if active then CheckDeath() end
		return
	end
	if not Duel.IsCountdown(ChatMessage(event, a1, a2)) then return end
	Duel.Begin()
end

local function HookStartDuel()
	if type(_G.StartDuel) ~= "function" or _G.MLOIB_STARTDUEL_HOOKED then return end
	_G.MLOIB_STARTDUEL_HOOKED = true
	local orig = _G.StartDuel
	_G.StartDuel = function(name, ...)
		if P and P.IsRunning and P:IsRunning() then
			local who = name
			if type(who) ~= "string" or who == "" or who == "target" then
				who = _G.UnitName and _G.UnitName("target")
			end
			Duel.RememberName(who)
		end
		return orig(name, ...)
	end
end

function Duel.Enable(plugin)
	P = plugin
	End()
	HookStartDuel()
	plugin:RegisterEvent("DUEL_REQUESTED", Duel.OnEvent)
	plugin:RegisterEvent("DUEL_FINISHED", Duel.OnEvent)
	plugin:RegisterEvent("CHAT_MSG_SYSTEM", Duel.OnEvent)
	plugin:RegisterEvent("UI_INFO_MESSAGE", Duel.OnEvent)
	plugin:RegisterEvent("UI_ERROR_MESSAGE", Duel.OnEvent)
	plugin:RegisterEvent("PLAYER_DEAD", Duel.OnEvent)
	plugin:RegisterEvent("UNIT_HEALTH", Duel.OnEvent)
end

function Duel.Disable()
	End()
	P = nil
end
