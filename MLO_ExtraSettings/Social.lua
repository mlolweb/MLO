-- MLO Extra Settings - Social blocks and invites
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings

local M = {}
ES.RegisterModule("Social", M)

local function OnDuel(_, event, name)
	if not ES.Get("NoDuelRequests") then return end
	if ES.FriendCheck(name) then return end
	CancelDuel()
	StaticPopup_Hide("DUEL_REQUESTED")
end

local function OnPartyInvite(_, event, name)
	if ES.Get("AcceptPartyFriends") and ES.FriendCheck(name) then
		-- accept unless in BG queue (simple check)
		if GetBattlefieldStatus and GetBattlefieldStatus(1) == "queued" then return end
		AcceptGroup()
		local i
		for i = 1, STATICPOPUP_NUMDIALOGS do
			local f = _G["StaticPopup" .. i]
			if f and (f.which == "PARTY_INVITE" or f.which == "PARTY_INVITE_XREALM") then
				f.inviteAccepted = 1
				StaticPopup_Hide(f.which)
				break
			end
		end
		return
	end
	if ES.Get("NoPartyInvites") and not ES.FriendCheck(name) then
		DeclineGroup()
		StaticPopup_Hide("PARTY_INVITE")
		StaticPopup_Hide("PARTY_INVITE_XREALM")
	end
end

local function OnGuildInvite(_, event, name)
	if not ES.Get("NoGuildInvites") then return end
	if ES.FriendCheck(name) then return end
	DeclineGuild()
	StaticPopup_Hide("GUILD_INVITE")
end

local function OnWhisper(_, event, msg, sender)
	if not ES.Get("InviteFromWhisper") then return end
	local key = string.lower(tostring(ES.Get("InvKey") or "inv"):gsub("^%s+", ""):gsub("%s+$", ""))
	local body = string.lower(tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", ""))
	if body ~= key then return end
	if GetNumPartyMembers() > 0 or GetNumRaidMembers() > 0 then
		if not IsPartyLeader() and not IsRaidLeader() and not IsRaidOfficer() then return end
	end
	if ES.Get("InviteFriendsOnly") and not ES.FriendCheck(sender) then return end
	InviteUnit(sender)
end

function M:Enable() end
function M:Disable() end
function M:Apply() end
function M:Refresh() end

function M.RegisterEvents(plug)
	plug:RegisterEvent("DUEL_REQUESTED", OnDuel)
	plug:RegisterEvent("PARTY_INVITE_REQUEST", OnPartyInvite)
	plug:RegisterEvent("GUILD_INVITE_REQUEST", OnGuildInvite)
	plug:RegisterEvent("CHAT_MSG_WHISPER", OnWhisper)
end

if M.RegisterEvents then ES.AddEventRegistrar(M.RegisterEvents) end
