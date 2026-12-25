-- MLO - Interrupt Bar combat log
-- Created by Sorcher @ Icecrown
--
-- 3.3.5 COMBAT_LOG_EVENT_UNFILTERED:
-- timestamp, subevent, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId
-- Instant casts use SPELL_CAST_SUCCESS. Cast-time spells such as Hex use
-- SPELL_AURA_APPLIED or SPELL_MISSED when the cast finishes.
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local IB = ns.InterruptBar
if not IB then return end

local Tracker = {}
IB.Tracker = Tracker

function Tracker.OnCombat(plugin, event, timestamp, subevent, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId)
	if not plugin or not plugin:IsRunning() then return end
	if subevent == "SPELL_SUMMON" and IB.Duel then
		IB.Duel.NoteSummon(srcGUID, dstGUID)
		return
	end
	if subevent == "UNIT_DIED" and IB.Duel and IB.Duel.Active() then
		if IB.Duel.IsFoePlayer(dstGUID, dstName, dstFlags) then IB.Duel.Finish() end
		return
	end
	if IB.Duel then IB.Duel.NoteCast(srcGUID, srcName, srcFlags) end
	local allow = IB.Duel and IB.Duel.Active() and IB.Duel.IsSource(srcGUID, srcName, srcFlags)
	local id, dur = IB.AcceptCast(subevent, srcFlags, spellId, plugin.db, allow)
	if not id or not srcGUID or srcGUID == "" then return end
	local owner = (IB.Duel and IB.Duel.OwnerOf(srcGUID)) or srcGUID
	if IB.Bar then IB.Bar.Start(srcGUID, id, dur, false, srcName, owner) end
end

function Tracker.OnEnter(plugin)
	if not plugin or not plugin:IsRunning() then return end
	if IB.Bar then IB.Bar.ClearReal() end
	if IB.Duel then IB.Duel.Finish() end
end

function Tracker.Enable(plugin)
	plugin:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED", Tracker.OnCombat)
	plugin:RegisterEvent("PLAYER_ENTERING_WORLD", Tracker.OnEnter)
	if IB.Duel then IB.Duel.Enable(plugin) end
end
