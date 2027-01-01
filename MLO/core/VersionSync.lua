-- MLO - core/VersionSync.lua
-- Created by Sorcher @ Icecrown
-- Wire IDs are append-only. Never renumber or insert. New features get the next free ID.
local ADDON, ns = ...
local MLO = ns.MLO

local VS = {}
ns.VersionSync = VS

local CHANNEL_NAME = "MLOv1"
local PREFIX = "MLOv1"
local CMD_VERSION = "V"
local SEND_GAP = 0.5
local JOIN_RETRY = 1.5
local CHECK_EVERY = 10
local ANNOUNCE_COOLDOWN = 20
local READY_WAIT = 2
local MUTE_AFTER = 2
local CHANNEL_LEVEL = 19
local DOWNLOAD_URL = "https://www.curseforge.com/wow/addons/mlo"

-- Stable wire IDs. Independent of sidebar / catalog order.
local WIRE = {
	{ id = 1, key = "hub" },
	{ id = 2, key = "chatfilter" },
	{ id = 3, key = "extrasettings" },
	{ id = 4, key = "icdtracker" },
	{ id = 5, key = "fasterkeypress" },
	{ id = 6, key = "interruptbar" },
	{ id = 7, key = "nameplates" },
	{ id = 8, key = "platebuffs" },
	{ id = 9, key = "totembar" },
	{ id = 10, key = "uitswap" },
	{ id = 11, key = "bags" },
}

local idToKey = {}
local keyKnown = {}
local wireIndex
for wireIndex = 1, #WIRE do
	idToKey[WIRE[wireIndex].id] = WIRE[wireIndex].key
	keyKnown[WIRE[wireIndex].key] = true
end

local frame
local running = false
local filterInstalled = false
local listHookInstalled = false
local channelId = nil
local joinElapsed = 0
local checkElapsed = 0
local lastSendAt = 0
local lastAnnounceAt = 0
local pendingAnnounce = false
local pendingReady = false
local pendingWorld = false
local awaitingWorld = false
local replyAt = nil
local remoteNewer = {}
local seenNotice = {}
local unknownIds = {}
local newFeature = false
local noticesLoaded = false
local versionGreater
local seenPayload = {}
local joining = false
local hiding = false
local listenerReady = false
local joinedAt = nil
local enteredWorld = false
local sawFrame = false
local hiddenId = nil
local rejoinWait = 0
local muteUntil = 0
local peers = {}
local preferLocal = false
local legacyBroadcast = nil
local legacyUnknown = nil

local function featureKey(id)
	if id == "__general" or id == "hub" then return "hub" end
	if type(id) ~= "string" or id == "" then return nil end
	if not keyKnown[id] then return nil end
	return id
end

function VS.GetDownloadUrl()
	return DOWNLOAD_URL
end

-- The local listener calls this after it joins MLOv1 so the ready ping is not sent too early.
function VS.ListenerReady()
	listenerReady = true
end

local function localVersion(key)
	local fv = MLO and MLO.FeatureVersions
	local ver = fv and fv[key]
	if type(ver) ~= "string" or ver == "" then return nil end
	return ver
end

local function liveNotice(key)
	if not key or not keyKnown[key] then return nil end
	local localVer = localVersion(key)
	if not localVer then return nil end
	local ver = remoteNewer[key]
	if type(ver) ~= "string" or ver == "" then return nil end
	if not versionGreater or not versionGreater(ver, localVer) then return nil end
	return ver
end

-- Sidebar arrow: update exists and this page has not been opened for that remote version.
function VS.HasUpdate(id)
	local key = featureKey(id)
	local ver = liveNotice(key)
	if not ver then return false end
	return seenNotice[key] ~= ver
end

function VS.GetRemoteVersion(id)
	return liveNotice(featureKey(id))
end

-- Page button stays until the installed MLO versions catch up.
function VS.ShowHeaderUpdate(id)
	return liveNotice(featureKey(id)) ~= nil
end

function VS.HasNewFeature()
	return newFeature and true or false
end

local function stripEscapes(text)
	if type(text) ~= "string" then return text end
	text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
	text = string.gsub(text, "|r", "")
	text = string.gsub(text, "|H.-|h(.-)|h", "%1")
	text = string.gsub(text, "|T.-|t", "")
	text = string.gsub(text, "|n", "")
	text = string.gsub(text, "[\r\n]", "")
	return text
end

local function normalizePayload(msg)
	if type(msg) ~= "string" then return nil end
	msg = stripEscapes(msg)
	local hashAt = string.find(msg, PREFIX .. "#", 1, true)
	local pipeAt = string.find(msg, PREFIX .. "|", 1, true)
	local at = hashAt
	if not at or (pipeAt and pipeAt < at) then
		at = pipeAt
	end
	if not at then return nil end
	msg = string.sub(msg, at)
	local pipeHead = PREFIX .. "|"
	if string.sub(msg, 1, #pipeHead) == pipeHead then
		msg = string.gsub(msg, "|", "#")
	end
	return msg
end

-- Lua 5.1 patterns cannot repeat a capture, so "1.10" is checked by a scan.
local function validVersion(text)
	if type(text) ~= "string" or text == "" or #text > 16 then return false end
	local i, n = 1, #text
	local expectDigit = true
	while i <= n do
		local c = string.sub(text, i, i)
		if c >= "0" and c <= "9" then
			expectDigit = false
		elseif c == "." then
			if expectDigit then return false end
			expectDigit = true
		else
			return false
		end
		i = i + 1
	end
	return not expectDigit
end

local function parseToken(token)
	if type(token) ~= "string" then return nil end
	local colon = string.find(token, ":", 1, true)
	if not colon or colon < 2 then return nil end
	local idText = string.sub(token, 1, colon - 1)
	local ver = string.sub(token, colon + 1)
	if not string.match(idText, "^%d+$") or not validVersion(ver) then return nil end
	local id = tonumber(idText)
	if not id or id < 1 or id > 999 or tostring(id) ~= idText then return nil end
	return id, ver
end

local function parseAnnounce(msg)
	local raw = normalizePayload(msg)
	if not raw then return nil end
	if string.sub(raw, 1, #PREFIX + 1) ~= (PREFIX .. "#") then return nil end
	local rest = string.sub(raw, #PREFIX + 2)
	local cmd, body = string.match(rest, "^([^#]+)#(.*)$")
	if not cmd then
		cmd = rest
		body = ""
	end
	if cmd ~= CMD_VERSION then return nil end
	local list = {}
	if body ~= "" then
		local token
		for token in string.gmatch(body, "[^#]+") do
			local id, ver = parseToken(token)
			if id then
				list[#list + 1] = { id, ver }
			end
		end
	end
	return list
end

local function splitVersion(text)
	if not validVersion(text) then return nil end
	local parts = {}
	local part
	for part in string.gmatch(text, "%d+") do
		parts[#parts + 1] = tonumber(part) or 0
	end
	if #parts == 0 then return nil end
	return parts
end

versionGreater = function(remote, localVer)
	local remoteParts = splitVersion(remote)
	local localParts = splitVersion(localVer)
	if not remoteParts or not localParts then return false end
	local n = #remoteParts
	if #localParts > n then n = #localParts end
	local i
	for i = 1, n do
		local rv = remoteParts[i] or 0
		local lv = localParts[i] or 0
		if rv ~= lv then return rv > lv end
	end
	return false
end

function VS.BuildAnnounce()
	local fv = MLO.FeatureVersions
	if type(fv) ~= "table" then return nil end
	local parts = { PREFIX, CMD_VERSION }
	local i
	for i = 1, #WIRE do
		local ver = fv[WIRE[i].key]
		if validVersion(ver) then
			parts[#parts + 1] = tostring(WIRE[i].id) .. ":" .. ver
		end
	end
	if #parts < 3 then return nil end
	return table.concat(parts, "#")
end

local function notifyUI()
	if ns.Window and ns.Window.OnVersionsChanged then
		pcall(ns.Window.OnVersionsChanged)
		return
	end
	if ns.Renderer and ns.Renderer.RefreshVersion then
		pcall(ns.Renderer.RefreshVersion)
	end
end

local function noticesDB()
	if not ns.db or type(ns.db.global) ~= "table" then return nil end
	local g = ns.db.global
	if type(g.versionNotices) ~= "table" then
		g.versionNotices = {}
	end
	return g.versionNotices
end

local function installedString()
	local parts = {}
	local i
	for i = 1, #WIRE do
		local ver = localVersion(WIRE[i].key)
		if ver and validVersion(ver) then
			parts[#parts + 1] = tostring(WIRE[i].id) .. ":" .. ver
		end
	end
	return table.concat(parts, "#")
end

local function mapString(map)
	local parts = {}
	local i
	for i = 1, #WIRE do
		local ver = map[WIRE[i].key]
		if type(ver) == "string" and validVersion(ver) then
			parts[#parts + 1] = tostring(WIRE[i].id) .. ":" .. ver
		end
	end
	return table.concat(parts, "#")
end

local function parseVersionMap(text)
	local map = {}
	if type(text) ~= "string" or text == "" then return map end
	local token
	for token in string.gmatch(text, "[^#]+") do
		local id, ver = parseToken(token)
		local key = id and idToKey[id]
		if key and ver then
			map[key] = ver
		end
	end
	return map
end

local function mergeHighest(dst, key, ver)
	if not keyKnown[key] or type(ver) ~= "string" or not validVersion(ver) then return end
	local prev = dst[key]
	if not prev or versionGreater(ver, prev) then
		dst[key] = ver
	end
end

local function packPeer(rec)
	local parts = {}
	local i
	for i = 1, #WIRE do
		local ver = rec.vers[WIRE[i].key]
		if type(ver) == "string" and validVersion(ver) then
			parts[#parts + 1] = tostring(WIRE[i].id) .. ":" .. ver
		end
	end
	local id, ver
	for id, ver in pairs(rec.unknown) do
		if type(id) == "number" and type(ver) == "string" and validVersion(ver) then
			parts[#parts + 1] = tostring(id) .. ":" .. ver
		end
	end
	return table.concat(parts, "#")
end

local function unpackPeer(text)
	local rec = { vers = {}, unknown = {} }
	if type(text) ~= "string" or text == "" then return rec end
	local token
	for token in string.gmatch(text, "[^#]+") do
		local id, ver = parseToken(token)
		local key = id and idToKey[id]
		if key and ver then
			rec.vers[key] = ver
		elseif id and ver then
			rec.unknown[id] = ver
		end
	end
	return rec
end

local function recomputeNotices()
	remoteNewer = {}
	unknownIds = {}
	newFeature = false
	if preferLocal then
		legacyBroadcast = nil
		legacyUnknown = nil
	else
		local who, rec, key, ver, id
		local anyPeer = false
		for who, rec in pairs(peers) do
			anyPeer = true
			if type(rec) == "table" and type(rec.vers) == "table" then
				for key, ver in pairs(rec.vers) do
					local localVer = localVersion(key)
					if keyKnown[key] and localVer and type(ver) == "string" and versionGreater(ver, localVer) then
						mergeHighest(remoteNewer, key, ver)
					end
				end
			end
			if type(rec) == "table" and type(rec.unknown) == "table" then
				for id, ver in pairs(rec.unknown) do
					id = tonumber(id)
					if id and not idToKey[id] and type(ver) == "string" then
						local prev = unknownIds[id]
						if not prev or versionGreater(ver, prev) then
							unknownIds[id] = ver
						end
						newFeature = true
					end
				end
			end
		end
		-- Old saves only stored the highest heard string. Keep that until a peer packet replaces it.
		if not anyPeer and type(legacyBroadcast) == "table" then
			for key, ver in pairs(legacyBroadcast) do
				local localVer = localVersion(key)
				if keyKnown[key] and localVer and type(ver) == "string" and versionGreater(ver, localVer) then
					remoteNewer[key] = ver
				end
			end
		end
		if not anyPeer and type(legacyUnknown) == "table" then
			for id, ver in pairs(legacyUnknown) do
				id = tonumber(id)
				if id and not idToKey[id] and type(ver) == "string" then
					unknownIds[id] = ver
					newFeature = true
				end
			end
		end
	end
	local key, ver
	for key, ver in pairs(seenNotice) do
		if remoteNewer[key] ~= ver then
			seenNotice[key] = nil
		end
	end
end

local function saveNotices()
	local n = noticesDB()
	if not n then return end
	local visited, unknown, savedPeers = {}, {}, {}
	local key, ver, id, who, rec
	for key, ver in pairs(remoteNewer) do
		if seenNotice[key] == ver then
			visited[key] = ver
		end
	end
	for id, ver in pairs(unknownIds) do
		unknown[id] = ver
	end
	for who, rec in pairs(peers) do
		if type(who) == "string" and who ~= "" and type(rec) == "table" then
			savedPeers[who] = packPeer(rec)
		end
	end
	-- installed = this copy. broadcast = highest version each peer is advertising now.
	n.installed = installedString()
	n.broadcast = mapString(remoteNewer)
	n.visited = visited
	n.unknown = unknown
	n.peers = savedPeers
	n.known = nil
	n.seen = nil
	n.newFeature = newFeature and true or nil
	n.newFeatureSeen = nil
end

function VS.LoadNotices()
	if noticesLoaded then return end
	local n = noticesDB()
	if not n then return end
	noticesLoaded = true
	remoteNewer = {}
	seenNotice = {}
	unknownIds = {}
	newFeature = false
	peers = {}
	legacyBroadcast = nil
	legacyUnknown = nil
	local heard = parseVersionMap(n.broadcast)
	-- Older saves kept per-feature tables. Fold those into the broadcast map once.
	if type(n.known) == "table" then
		local key, ver
		for key, ver in pairs(n.known) do
			mergeHighest(heard, key, ver)
		end
	end
	local hasPeer = false
	if type(n.peers) == "table" then
		local who, text
		for who, text in pairs(n.peers) do
			if type(who) == "string" and who ~= "" and type(text) == "string" then
				peers[who] = unpackPeer(text)
				hasPeer = true
			end
		end
	end
	if not hasPeer then
		legacyBroadcast = heard
		if type(n.unknown) == "table" then
			legacyUnknown = n.unknown
		end
	end
	local visited = {}
	if type(n.visited) == "table" then
		visited = n.visited
	elseif type(n.seen) == "table" then
		visited = n.seen
	end
	recomputeNotices()
	local key, ver
	for key, ver in pairs(remoteNewer) do
		if visited[key] == ver then
			seenNotice[key] = ver
		end
	end
	-- A new copy of MLO changes the installed string. Notices that are no longer newer are dropped above.
	saveNotices()
end

-- Opening the page hides the sidebar arrow. The page button stays until MLO is updated.
function VS.MarkSeen(id)
	VS.LoadNotices()
	local key = featureKey(id)
	if not key then return end
	local ver = liveNotice(key)
	if not ver or seenNotice[key] == ver then return end
	seenNotice[key] = ver
	saveNotices()
	notifyUI()
end

-- The local copy with the listener is the latest. Do not show update marks here.
function VS.PreferLocalVersions()
	preferLocal = true
	if noticesLoaded then
		remoteNewer = {}
		unknownIds = {}
		newFeature = false
		saveNotices()
		notifyUI()
	end
end

local function peerRecord(who)
	local rec = peers[who]
	if type(rec) ~= "table" then
		rec = { vers = {}, unknown = {} }
		peers[who] = rec
	end
	if type(rec.vers) ~= "table" then rec.vers = {} end
	if type(rec.unknown) ~= "table" then rec.unknown = {} end
	return rec
end

-- A new packet from the same character replaces that character's previous versions.
local function applyPeerPacket(who, list)
	if type(who) ~= "string" or who == "" or type(list) ~= "table" then return false end
	local rec = peerRecord(who)
	local changed = false
	local i
	for i = 1, #list do
		local id = list[i][1]
		local ver = list[i][2]
		local key = idToKey[id]
		if key then
			if rec.vers[key] ~= ver then
				rec.vers[key] = ver
				changed = true
			end
		elseif rec.unknown[id] ~= ver then
			rec.unknown[id] = ver
			changed = true
		end
	end
	legacyBroadcast = nil
	legacyUnknown = nil
	local before = mapString(remoteNewer)
	local beforeNew = newFeature
	recomputeNotices()
	if changed or before ~= mapString(remoteNewer) or beforeNew ~= newFeature then
		saveNotices()
		return true
	end
	return false
end

local function requestAnnounce()
	pendingAnnounce = true
end

local function scheduleReply()
	-- The ready or loading-screen ping already answers anyone who spoke first.
	if pendingReady or pendingWorld then return end
	local now = (type(GetTime) == "function" and GetTime()) or 0
	if lastAnnounceAt <= 0 then
		if not pendingAnnounce then requestAnnounce() end
		return
	end
	local due = lastAnnounceAt + ANNOUNCE_COOLDOWN
	if now >= due then
		replyAt = nil
		requestAnnounce()
	elseif not replyAt or due < replyAt then
		replyAt = due
	end
end

local function shortName(sender)
	if type(sender) ~= "string" or sender == "" then return nil end
	return string.match(sender, "^([^%-]+)") or sender
end

local function isSelf(sender)
	local short = shortName(sender)
	if not short or type(UnitName) ~= "function" then return false end
	local mine = UnitName("player")
	if type(mine) ~= "string" or mine == "" then return false end
	return short == mine
end

local function forgetPeers()
	seenPayload = {}
	replyAt = nil
end

function VS.Ingest(msg, sender)
	if isSelf(sender) then return false end
	VS.LoadNotices()
	local list = parseAnnounce(msg)
	if not list then return false end
	local who = shortName(sender)
	local changed = applyPeerPacket(who, list)
	if changed then notifyUI() end
	-- Reply only when this player is new, or their versions changed.
	-- Answering every packet makes two players repeat the same list forever.
	local raw = normalizePayload(msg)
	if who and raw and seenPayload[who] ~= raw then
		seenPayload[who] = raw
		scheduleReply()
	end
	return true
end

local function isSyncChannel(channelString, channelName)
	if channelName == CHANNEL_NAME or channelString == CHANNEL_NAME then
		return true
	end
	if type(channelString) ~= "string" then return false end
	local suffix = " " .. CHANNEL_NAME
	if string.sub(channelString, -#suffix) == suffix then return true end
	suffix = "." .. CHANNEL_NAME
	return string.sub(channelString, -#suffix) == suffix
end

local function suppressChannelMessage(msg, channelString, channelName)
	if isSyncChannel(channelString, channelName) then return true end
	return normalizePayload(msg) ~= nil
end

local function readFilterArgs(...)
	local a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11 = ...
	if type(a2) == "string" and string.sub(a2, 1, 8) == "CHAT_MSG" then
		return a3, a4, a6, a11
	end
	return a1, a2, a4, a9
end

local function installFilter()
	if filterInstalled or type(ChatFrame_AddMessageEventFilter) ~= "function" then
		return
	end
	filterInstalled = true
	ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL", function(...)
		local msg, sender, channelString, channelName = readFilterArgs(...)
		if running then
			VS.Ingest(msg, sender)
		end
		if suppressChannelMessage(msg, channelString, channelName) then
			return true
		end
	end)
end

local function readChannelId()
	if type(GetChannelName) ~= "function" then return nil end
	local a, b = GetChannelName(CHANNEL_NAME)
	if type(a) == "number" and a > 0 then return a end
	if type(b) == "number" and b > 0 then return b end
	return nil
end

-- The options list is built from every joined channel. Drop MLOv1 so the row is not shown.
local function hideChannelListRow()
	local list = CHAT_CONFIG_CHANNEL_LIST
	if type(list) ~= "table" then return end
	local kept = {}
	local i
	for i = 1, #list do
		local row = list[i]
		local name = row and row.channelName
		if type(name) ~= "string" or string.lower(name) ~= "mlov1" then
			kept[#kept + 1] = row
		end
	end
	CHAT_CONFIG_CHANNEL_LIST = kept
end

local function installChannelListHook()
	if listHookInstalled or type(hooksecurefunc) ~= "function" then return end
	if type(CreateChatChannelList) ~= "function" then return end
	listHookInstalled = true
	hooksecurefunc("CreateChatChannelList", hideChannelListRow)
end

local function loadingScreenVisible()
	if LoadingScreenFrame and LoadingScreenFrame.IsShown then
		local ok, shown = pcall(LoadingScreenFrame.IsShown, LoadingScreenFrame)
		if ok and shown then return true end
	end
	return false
end

-- The loading screen pumps OnUpdate with elapsed 0. Joining or hiding a channel
-- there can keep the client from finishing login.
local function worldOpen()
	if loadingScreenVisible() then return false end
	return enteredWorld or sawFrame
end

local function hideChannel()
	if hiding then return end
	hiding = true
	local windows = NUM_CHAT_WINDOWS or 7
	local i
	for i = 1, windows do
		if type(RemoveChatWindowChannel) == "function" then
			pcall(RemoveChatWindowChannel, i, CHANNEL_NAME)
		end
		local chat = _G["ChatFrame" .. i]
		if chat and type(ChatFrame_RemoveChannel) == "function" then
			pcall(ChatFrame_RemoveChannel, chat, CHANNEL_NAME)
		end
	end
	hiding = false
end

local function namedChannel(name)
	if type(GetChannelName) ~= "function" then return nil end
	local a, b = GetChannelName(name)
	if type(a) == "number" and a > 0 then return a end
	if type(b) == "number" and b > 0 then return b end
	return nil
end

local function addonChannelName(name)
	if type(name) ~= "string" or name == "" then return false end
	local low = string.lower(name)
	return low == "mlov1" or low == "gsxv1"
end

local function otherChannelReady()
	if namedChannel("General") or namedChannel("Trade") or namedChannel("LocalDefense") then
		return true
	end
	if type(GetChannelList) ~= "function" then return false end
	local list = { GetChannelList() }
	local i = 1
	while i <= #list do
		local a = list[i]
		local b = list[i + 1]
		local id, name
		if type(a) == "number" then
			id = a
			name = b
			i = i + 2
		else
			name = a
			i = i + 1
		end
		-- GSXv1 / MLOv1 do not count. Joining beside them would still take slot 1 or 2.
		if type(name) == "string" and name ~= "" and not addonChannelName(name) then
			if (type(id) == "number" and id > 0) or namedChannel(name) then
				return true
			end
		end
	end
	return false
end

-- The client blocks channel writes below level 19.
local function canUseChannels()
	if type(UnitLevel) ~= "function" then return true end
	local level = tonumber(UnitLevel("player"))
	if not level or level < 1 then return false end
	return level >= CHANNEL_LEVEL
end

-- Joining before another numbered channel exists makes MLOv1 channel 1 or 2.
-- City channels are the usual case. GetChannelList covers instances that have a channel.
local function joinAllowed()
	if not canUseChannels() then return false end
	if not worldOpen() then return false end
	if rejoinWait > 0 then return false end
	return otherChannelReady()
end

local function restoreSay(id)
	local boxes = { _G.ChatFrameEditBox, _G.ChatFrame1EditBox }
	local i
	for i = 1, #boxes do
		local box = boxes[i]
		if box and box ~= boxes[i - 1] then
			local kind, target
			if box.GetAttribute then
				kind = box:GetAttribute("chatType")
				target = box:GetAttribute("channelTarget")
			end
			if kind == nil then
				kind = box.chatType
				target = box.channelTarget
			end
			local n = tonumber(target)
			if kind == "CHANNEL" and (n == id or target == id or target == CHANNEL_NAME) then
				if box.SetAttribute then
					pcall(box.SetAttribute, box, "chatType", "SAY")
					pcall(box.SetAttribute, box, "channelTarget", nil)
				end
				box.chatType = "SAY"
				box.channelTarget = nil
				if type(ChatEdit_UpdateHeader) == "function" then
					pcall(ChatEdit_UpdateHeader, box)
				end
			end
		end
	end
end

local function settleChannel()
	local id = readChannelId()
	if not id then return end
	channelId = id
	if not joinedAt then
		joinedAt = (type(GetTime) == "function" and GetTime()) or 0
	end
	if hiddenId ~= id then
		hideChannel()
		hiddenId = id
	end
	restoreSay(id)
end

local function joinChannel()
	if joining then return end
	-- Already in the channel: settle only. Joining again can drop and rejoin in a loop.
	if readChannelId() then
		settleChannel()
		return
	end
	if not joinAllowed() then return end
	joining = true
	if type(JoinTemporaryChannel) == "function" then
		pcall(JoinTemporaryChannel, CHANNEL_NAME)
	end
	if not readChannelId() and type(JoinChannelByName) == "function" then
		pcall(JoinChannelByName, CHANNEL_NAME)
	end
	if not readChannelId() then
		channelId = nil
		joining = false
		return
	end
	settleChannel()
	joining = false
end

local function sendNow(text)
	if not canUseChannels() then return false end
	local id = readChannelId()
	if not id then
		channelId = nil
		return false
	end
	channelId = id
	if type(SendChatMessage) ~= "function" then return false end
	return pcall(SendChatMessage, text, "CHANNEL", nil, channelId)
end

local function isWaitError(text)
	if type(text) ~= "string" then return false end
	local low = string.lower(text)
	return string.find(low, "you must wait", 1, true) ~= nil
		and string.find(low, "speaking again", 1, true) ~= nil
end

-- 3.3.5 throttle does not throw. A wait error right after our send means the announce was dropped.
local function onWaitError(text)
	if not isWaitError(text) then return end
	local now = (type(GetTime) == "function" and GetTime()) or 0
	if lastSendAt <= 0 or (now - lastSendAt) > MUTE_AFTER then return end
	pendingAnnounce = true
	muteUntil = now + MUTE_AFTER
end

local function pumpSend()
	if not channelId then return end
	if not pendingReady and not pendingWorld and not pendingAnnounce then return end
	if ns.ChatGuard and ns.ChatGuard.HoldAddonChat and ns.ChatGuard.HoldAddonChat() then
		return
	end
	local now = (type(GetTime) == "function" and GetTime()) or 0
	if muteUntil > 0 and now < muteUntil then return end
	-- Hold the first ready ping briefly so the local listener can join and hear it.
	if pendingReady and not listenerReady then
		if not joinedAt or (now - joinedAt) < READY_WAIT then return end
	end
	if now - lastSendAt < SEND_GAP then return end
	local text = VS.BuildAnnounce()
	if not text then
		pendingReady = false
		pendingWorld = false
		pendingAnnounce = false
		return
	end
	if sendNow(text) then
		if pendingReady then
			pendingReady = false
		elseif pendingWorld then
			pendingWorld = false
		else
			pendingAnnounce = false
		end
		-- A ready or world ping already carries the current version list.
		if not pendingReady and not pendingWorld then
			pendingAnnounce = false
		end
		lastSendAt = now
		lastAnnounceAt = now
		replyAt = nil
	end
end

-- Manual version send. If the channel or chat throttle is not ready, queue the normal announce.
function VS.RequestAnnounce()
	if not running then return false end
	requestAnnounce()
	return true
end

local function onNotice(...)
	local notice, _, _, channelString, _, _, _, _, channelName = ...
	if notice ~= "YOU_JOINED" and notice ~= "YOU_CHANGED" and notice ~= "YOU_LEFT" then
		return
	end
	if not isSyncChannel(channelString, channelName) then return end
	if notice == "YOU_LEFT" then
		channelId = nil
		hiddenId = nil
		joinedAt = nil
		forgetPeers()
		pendingWorld = true
		-- Rejoin later. Joining again from this notice can loop if hide left the channel.
		rejoinWait = JOIN_RETRY
		return
	end
	if joining or hiding then return end
	-- Hiding the channel during the loading screen can stall enter-world.
	if not worldOpen() then return end
	settleChannel()
end

local function onEvent(self, event, ...)
	if event == "PLAYER_LOGOUT" then
		VS.Stop()
		return
	end
	if event == "CHAT_MSG_CHANNEL" then
		if not running then return end
		local msg, sender = ...
		VS.Ingest(msg, sender)
		return
	end
	if event == "UI_ERROR_MESSAGE" or event == "CHAT_MSG_SYSTEM" then
		if running then onWaitError(...) end
		return
	end
	if not running then return end
	if event == "CHAT_MSG_CHANNEL_NOTICE" then
		onNotice(...)
		return
	end
	if event == "PLAYER_ENTERING_WORLD" then
		enteredWorld = true
		awaitingWorld = true
		return
	end
	if event == "PLAYER_LEVEL_UP" then
		if canUseChannels() then
			joinElapsed = JOIN_RETRY
			pendingWorld = true
		end
	end
end

local function onUpdate(self, elapsed)
	if not running then return end
	elapsed = elapsed or 0
	-- Loading-screen pumps use elapsed 0. Do no channel work until a real frame.
	if elapsed <= 0 then return end
	sawFrame = true
	if rejoinWait > 0 then
		rejoinWait = rejoinWait - elapsed
		if rejoinWait < 0 then rejoinWait = 0 end
	end
	if not worldOpen() then return end
	if awaitingWorld then
		awaitingWorld = false
		pendingWorld = true
	end
	if not channelId then
		joinElapsed = joinElapsed + elapsed
		if joinElapsed >= JOIN_RETRY then
			joinElapsed = 0
			joinChannel()
		end
	else
		checkElapsed = checkElapsed + elapsed
		if checkElapsed >= CHECK_EVERY then
			checkElapsed = 0
			if not readChannelId() then
				channelId = nil
				hiddenId = nil
				forgetPeers()
				pendingWorld = true
				joinChannel()
			end
		end
	end
	if replyAt and type(GetTime) == "function" and GetTime() >= replyAt then
		replyAt = nil
		requestAnnounce()
	end
	pumpSend()
end

function VS.Start()
	if running then return end
	if type(CreateFrame) ~= "function" then return end
	VS.LoadNotices()
	running = true
	forgetPeers()
	pendingReady = true
	pendingWorld = false
	awaitingWorld = false
	listenerReady = false
	joinedAt = nil
	installFilter()
	installChannelListHook()
	if not frame then frame = CreateFrame("Frame") end
	frame:SetScript("OnEvent", onEvent)
	frame:SetScript("OnUpdate", onUpdate)
	frame:RegisterEvent("CHAT_MSG_CHANNEL")
	frame:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:RegisterEvent("PLAYER_LEVEL_UP")
	frame:RegisterEvent("PLAYER_LOGOUT")
	frame:RegisterEvent("UI_ERROR_MESSAGE")
	frame:RegisterEvent("CHAT_MSG_SYSTEM")
	joinElapsed = JOIN_RETRY
	if worldOpen() then
		awaitingWorld = true
	end
end

function VS.Stop()
	if not running and not channelId then return end
	running = false
	pendingAnnounce = false
	pendingReady = false
	pendingWorld = false
	awaitingWorld = false
	replyAt = nil
	seenPayload = {}
	rejoinWait = 0
	hiddenId = nil
	joining = false
	hiding = false
	joinedAt = nil
	muteUntil = 0
	if channelId and type(LeaveChannelByName) == "function" then
		pcall(LeaveChannelByName, CHANNEL_NAME)
	end
	channelId = nil
end
