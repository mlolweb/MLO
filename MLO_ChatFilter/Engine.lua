-- MLO Chat Filter - filter engine (normalize, parse, evaluate, log, import/export)
-- Ported from ChatFilterX for WoW 3.3.5a (Lua 5.1).
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local CF = ns.ChatFilter or {}
ns.ChatFilter = CF

local find, gsub, lower, sub, match, gmatch, format = string.find, string.gsub, string.lower, string.sub, string.match, string.gmatch, string.format
local tconcat, tremove = table.concat, table.remove
local floor = math.floor

local plugin
local running = false
local filtersRegistered = false

local spamlist = {}
local channels = {}
local recent = {}
local lastSweep = 0
local log = {}
local logPos = 0
local stats = { global = 0, buttons = {}, throttle = 0, faction = 0, ignore = 0, language = 0, total = 0 }
local trusted = {}
local trustedDirty = true
local trustedBuilt = nil
local TRUST_DEBOUNCE = 5
local playerName = ""
local playerLang = ""
local enemyLang
local inDalaran = false
local uidCounter = 0

local NEVER_EVENTS = {
	CHAT_MSG_GUILD = true, CHAT_MSG_OFFICER = true,
	CHAT_MSG_PARTY = true, CHAT_MSG_PARTY_LEADER = true,
	CHAT_MSG_RAID = true, CHAT_MSG_RAID_LEADER = true, CHAT_MSG_RAID_WARNING = true,
	CHAT_MSG_BATTLEGROUND = true, CHAT_MSG_BATTLEGROUND_LEADER = true,
	CHAT_MSG_WHISPER_INFORM = true,
}
local FILTER_EVENTS = { "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE", "CHAT_MSG_WHISPER" }

local GROUP_NAMES = {
	party = true, ["party leader"] = true, raid = true, ["raid leader"] = true,
	["raid warning"] = true, guild = true, officer = true,
}

local ALLIANCE_LANG = { common = true, darnassian = true, dwarvish = true, gnomish = true, draenei = true }
local HORDE_LANG = { orcish = true, gutterspeak = true, taurahe = true, troll = true, thalassian = true }
enemyLang = HORDE_LANG

local RAID_ICONS = {
	star = true, circle = true, diamond = true, triangle = true, moon = true,
	square = true, cross = true, x = true, skull = true,
}

local LEET = { ["0"] = "o", ["1"] = "i", ["3"] = "e", ["4"] = "a", ["5"] = "s" }
local SYMBOLS = { ["@"] = "a", ["$"] = "s" }
local CYRILLIC = {
	["\208\176"] = "a", ["\208\181"] = "e", ["\208\190"] = "o", ["\209\128"] = "p",
	["\209\129"] = "c", ["\209\131"] = "y", ["\209\133"] = "x", ["\209\150"] = "i",
	["\208\144"] = "a", ["\208\146"] = "b", ["\208\149"] = "e", ["\208\154"] = "k",
	["\208\156"] = "m", ["\208\157"] = "h", ["\208\158"] = "o", ["\208\160"] = "p",
	["\208\161"] = "c", ["\208\162"] = "t", ["\208\165"] = "x", ["\208\134"] = "i",
}

local function DB()
	return plugin and plugin.db
end

local function Cfg(key, fallback)
	local db = DB()
	if db and db[key] ~= nil then return db[key] end
	return fallback
end

local function Trim(s)
	s = tostring(s or "")
	s = gsub(s, "^%s+", "")
	s = gsub(s, "%s+$", "")
	return s
end
CF.Trim = Trim

local function Esc(s)
	return (gsub(tostring(s or ""), "|", "||"))
end
CF.Esc = Esc

local function NewUid()
	uidCounter = uidCounter + 1
	return uidCounter
end

local function Now()
	return GetTime and GetTime() or 0
end

local function NameKey(name)
	if type(name) ~= "string" or name == "" then return nil end
	name = gsub(name, "%-.*$", "")
	return lower(name)
end

---------------------------------------------------------------------------
-- Normalization
---------------------------------------------------------------------------
local function IconSpace(word)
	local w = lower(word)
	if RAID_ICONS[w] or find(w, "^rt[1-8]$") then return " " end
end

local function IconJoin(word)
	local w = lower(word)
	if RAID_ICONS[w] or find(w, "^rt[1-8]$") then return "" end
end

local function StripCodes(s, join)
	s = gsub(s, "|c%x%x%x%x%x%x%x%x", "")
	s = gsub(s, "|r", "")
	s = gsub(s, "|H.-|h(.-)|h", "%1")
	s = gsub(s, "|T.-|t", "")
	s = gsub(s, "{(%w+)}", join and IconJoin or IconSpace)
	return s
end

local function Clean(msg)
	local s = lower(StripCodes(tostring(msg or "")))
	s = gsub(s, "%s+", " ")
	return Trim(s)
end

local function LeetToken(tok)
	if not find(tok, "%a") or not find(tok, "[01345]") then return tok end
	local out, n, i = {}, #tok, 1
	while i <= n do
		local c = sub(tok, i, i)
		if find(c, "[01345]") then
			local j = i
			while j < n and find(sub(tok, j + 1, j + 1), "[01345]") do j = j + 1 end
			local before = i > 1 and sub(tok, i - 1, i - 1) or ""
			local after = j < n and sub(tok, j + 1, j + 1) or ""
			if find(before, "^%a$") and find(after, "^%a$") then
				for k = i, j do out[#out + 1] = LEET[sub(tok, k, k)] end
			else
				out[#out + 1] = sub(tok, i, j)
			end
			i = j + 1
		else
			out[#out + 1] = c
			i = i + 1
		end
	end
	return tconcat(out)
end

local function MergeSpaced(s)
	local toks, seps = {}, {}
	for sep, tok in gmatch(s, "(%s*)(%S+)") do
		toks[#toks + 1] = tok
		seps[#seps + 1] = sep
	end
	local out = {}
	local i, n = 1, #toks
	while i <= n do
		if #toks[i] == 1 then
			local j = i
			while j < n and #toks[j + 1] == 1 and seps[j + 1] == " " do j = j + 1 end
			if j - i + 1 >= 3 then
				out[#out + 1] = tconcat(toks, "", i, j)
			else
				for k = i, j do out[#out + 1] = toks[k] end
			end
			i = j + 1
		else
			out[#out + 1] = toks[i]
			i = i + 1
		end
	end
	return tconcat(out, " ")
end

local function FoldRepeats(s)
	local n
	repeat
		s, n = gsub(s, "(%a)%1%1", "%1%1")
	until n == 0
	return s
end

local function Normalize(msg)
	local s = StripCodes(tostring(msg or ""), true)
	s = gsub(s, "[\208\209][\128-\191]", CYRILLIC)
	s = lower(s)
	s = gsub(s, "[@%$]", SYMBOLS)
	s = gsub(s, "[%.%-_%*'`~]", "")
	s = gsub(s, "%p", " ")
	s = MergeSpaced(s)
	s = gsub(s, "%S+", LeetToken)
	s = FoldRepeats(s)
	s = gsub(s, "%s+", " ")
	return Trim(s)
end

local function DupKey(norm, clean)
	local key = gsub(norm, "[^%w\128-\255]", "")
	if key == "" then key = gsub(clean, "%s", "") end
	return key
end

CF.Clean = Clean
CF.Normalize = Normalize

---------------------------------------------------------------------------
-- Rule parsing
---------------------------------------------------------------------------
local function WordPattern(s)
	local esc = gsub(s, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
	local first, last = sub(s, 1, 1), sub(s, -1)
	local pre, post = "", ""
	if find(first, "%a") then pre = "%f[%a]"
	elseif find(first, "%d") then pre = "%f[%d]" end
	if find(last, "%a") then post = "%f[%A]"
	elseif find(last, "%d") then post = "%f[%D]" end
	return pre .. esc .. post
end

local function CompileAlt(alt)
	alt = Trim(alt)
	local whole = false
	if sub(alt, 1, 1) == "=" then
		whole = true
		alt = Trim(sub(alt, 2))
	end
	local quoted = match(alt, '^"(.*)"$')
	if quoted then
		whole = true
		alt = Trim(quoted)
	end
	alt = lower(alt)
	if alt == "" then return nil end
	local norm = Normalize(alt)
	if not whole and #alt <= 3 and find(alt, "^%w+$") then whole = true end
	-- ".com" folds to "com"; substring "com" would also hit become / welcome.
	if not whole and norm ~= "" and norm ~= alt then whole = true end
	local a = { raw = alt, norm = norm, whole = whole }
	if whole then
		a.rawPat = WordPattern(alt)
		if norm ~= "" then a.normPat = WordPattern(norm) end
	end
	return a
end

local function Parse(text)
	local list = {}
	text = gsub(tostring(text or ""), "||", "|")
	text = gsub(text, "[\r\n]+", ",")
	for entry in gmatch(text, "[^,]+") do
		local label = Trim(entry)
		local terms = {}
		local positives = 0
		for termText in gmatch(label, "[^+]+") do
			termText = Trim(termText)
			local neg = false
			if sub(termText, 1, 1) == "!" then
				neg = true
				termText = sub(termText, 2)
			end
			local alts = {}
			for altText in gmatch(termText, "[^|]+") do
				local a = CompileAlt(altText)
				if a then alts[#alts + 1] = a end
			end
			if #alts > 0 then
				terms[#terms + 1] = { neg = neg, alts = alts }
				if not neg then positives = positives + 1 end
			end
		end
		if positives > 0 then
			list[#list + 1] = { label = label, terms = terms }
		end
	end
	return list
end
CF.Parse = Parse

local function AltHit(a, hay, norm)
	if a.whole then
		if find(hay, a.rawPat) then return true end
		return a.normPat ~= nil and find(norm, a.normPat) ~= nil
	end
	if find(hay, a.raw, 1, true) then return true end
	return a.norm ~= "" and find(norm, a.norm, 1, true) ~= nil
end

local function RuleHit(rule, hay, norm)
	local terms = rule.terms
	for i = 1, #terms do
		local t = terms[i]
		local hit = false
		for j = 1, #t.alts do
			if AltHit(t.alts[j], hay, norm) then hit = true break end
		end
		if hit == t.neg then return false end
	end
	return true
end

local function FirstHit(rules, hay, norm)
	for i = 1, #rules do
		if RuleHit(rules[i], hay, norm) then return rules[i].label end
	end
	return nil
end

---------------------------------------------------------------------------
-- Whitelist / place / scope
---------------------------------------------------------------------------
local function AddTrusted(t, name)
	local key = NameKey(name)
	if key then t[key] = true end
end

local function RebuildTrusted()
	local t = {}
	local waiting = false
	if GetNumFriends and GetFriendInfo then
		for i = 1, (GetNumFriends() or 0) do AddTrusted(t, (GetFriendInfo(i))) end
	end
	if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
		local count = GetNumGuildMembers(true) or 0
		if count == 0 then waiting = true end
		for i = 1, count do AddTrusted(t, (GetGuildRosterInfo(i))) end
	end
	if GetNumPartyMembers then
		for i = 1, (GetNumPartyMembers() or 0) do AddTrusted(t, (UnitName("party" .. i))) end
	end
	if GetNumRaidMembers then
		for i = 1, (GetNumRaidMembers() or 0) do AddTrusted(t, (UnitName("raid" .. i))) end
	end
	trusted = t
	trustedDirty = waiting
	trustedBuilt = Now()
end

local function IsTrusted(name)
	local key = NameKey(name)
	if not key then return false end
	if trustedDirty then
		local now = Now()
		if trustedBuilt == nil or now - trustedBuilt >= TRUST_DEBOUNCE then
			RebuildTrusted()
		end
	end
	return trusted[key] == true
end

local function IsSelf(name)
	if playerName == "" and UnitName then
		playerName = lower(UnitName("player") or "")
	end
	local key = NameKey(name)
	return key ~= nil and key == playerName
end

local function RefreshPlace()
	if UnitFactionGroup and UnitFactionGroup("player") == "Horde" then
		enemyLang = ALLIANCE_LANG
	else
		enemyLang = HORDE_LANG
	end
	if GetDefaultLanguage then
		playerLang = lower(GetDefaultLanguage("player") or "")
	end
	inDalaran = GetRealZoneText and GetRealZoneText() == "Dalaran" or false
end

local function OppositeFaction(language)
	if not Cfg("hideOpposite", false) or not inDalaran then return false end
	local lang = lower(language or "")
	return lang ~= "" and lang ~= playerLang and enemyLang[lang] == true
end

local function GroupChannelName(text)
	if type(text) ~= "string" then return false end
	local name = lower(Trim(text))
	name = gsub(name, "^%d+%.%s*", "")
	return GROUP_NAMES[name] == true
end

local function MessageScope(event, channelLine, channelName)
	if event == "CHAT_MSG_WHISPER" then return "WHISPER" end
	if event ~= "CHAT_MSG_CHANNEL" then return "SAY" end
	local name = lower(Trim(channelName ~= nil and channelName ~= "" and channelName or channelLine or ""))
	name = gsub(name, "^%d+%.%s*", "")
	if find(name, "^trade") then return "TRADE"
	elseif find(name, "^general") then return "GENERAL"
	elseif find(name, "^global") or find(name, "^world") then return "GLOBAL" end
	return "OTHER"
end

local function ScopeCovers(scope, msgScope)
	return scope == "ALL" or scope == msgScope
end

---------------------------------------------------------------------------
-- Account-wide soft-ignore (silent; beyond Blizzard ignore list)
---------------------------------------------------------------------------
local function EmptyLifetimeStats()
	return {
		total = 0,
		global = 0,
		throttle = 0,
		faction = 0,
		ignore = 0,
		language = 0,
		buttons = {},
	}
end

local function ChatFilterGlobal()
	if not ns.db or not ns.db.global then return nil end
	local g = ns.db.global.chatfilter
	if type(g) ~= "table" then
		ns.db.global.chatfilter = { softIgnore = {}, lifetime = EmptyLifetimeStats() }
		g = ns.db.global.chatfilter
	end
	return g
end

local function SoftIgnoreTable()
	local g = ChatFilterGlobal()
	if not g then return nil end
	if type(g.softIgnore) ~= "table" then
		g.softIgnore = {}
	end
	return g.softIgnore
end

local function LifetimeTable()
	local g = ChatFilterGlobal()
	if not g then return nil end
	local lt = g.lifetime
	if type(lt) ~= "table" then
		g.lifetime = EmptyLifetimeStats()
		lt = g.lifetime
	end
	if type(lt.buttons) ~= "table" then lt.buttons = {} end
	if lt.total == nil then lt.total = 0 end
	if lt.global == nil then lt.global = 0 end
	if lt.throttle == nil then lt.throttle = 0 end
	if lt.faction == nil then lt.faction = 0 end
	if lt.ignore == nil then lt.ignore = 0 end
	if lt.language == nil then lt.language = 0 end
	return lt
end

local function IsSoftIgnored(author)
	local key = NameKey(author)
	if not key then return false end
	local t = SoftIgnoreTable()
	return t and t[key] ~= nil
end

function CF.GetSoftIgnoreList()
	local t = SoftIgnoreTable()
	local out = {}
	if not t then return out end
	for key, display in pairs(t) do
		out[#out + 1] = type(display) == "string" and display ~= "" and display or key
	end
	table.sort(out, function(a, b) return lower(a) < lower(b) end)
	return out
end

function CF.AddSoftIgnore(name)
	name = Trim(name)
	name = gsub(name, "^|c%x%x%x%x%x%x%x%x", "")
	name = gsub(name, "|r$", "")
	name = gsub(name, "%-.*$", "")
	local key = NameKey(name)
	if not key then return false, "Enter a character name." end
	local t = SoftIgnoreTable()
	if not t then return false, "Not ready." end
	local display = Trim(name)
	if display == "" then display = key end
	t[key] = display
	return true, display
end

function CF.RemoveSoftIgnore(name)
	local key = NameKey(name)
	if not key then return false end
	local t = SoftIgnoreTable()
	if not t or t[key] == nil then return false end
	t[key] = nil
	return true
end

function CF.IsSoftIgnored(name)
	return IsSoftIgnored(name)
end

-- Soft-ignore is managed from the Ignore tab and /mlo chatfilter ignore.
-- Do not add items to Blizzard UnitPopup / UIDropDownMenu: any addon
-- UIDropDownMenu_AddButton on the FRIEND menu taints Target (friends list,
-- chat names, etc.) on 3.3.5a.
CF.SOFT_IGNORE_BUTTON = "MLO_CF_SOFTIGNORE"

function CF.EnsureSoftIgnoreMenu()
	return true
end

---------------------------------------------------------------------------
-- Language detection (Russian Cyrillic / Latin America Spanish+Portuguese)
--
-- Russian: count real Cyrillic letters (UTF-8 U+0400–04FF). Need enough
-- letters that a single pasted glyph cannot false-trigger.
--
-- Latin / French / Bulgarian / Hungarian / Lithuanian / Iranian / Turkish /
-- Czech+Slovak: share the Latin alphabet with English. A message matches only
-- when it contains two or more distinct lexicon words, so one casual word
-- ("hola", "bonjour", "szia", "labas", "salam", "merhaba", "ahoj") is kept.
---------------------------------------------------------------------------
local RU_MIN_LETTERS = 3
local RU_MIN_RATIO = 0.35 -- of letters that are Cyrillic, when mixed
local LANG_MIN_WORDS = 2

local function StripChatCodes(s)
	s = tostring(s or "")
	s = gsub(s, "|c%x%x%x%x%x%x%x%x", "")
	s = gsub(s, "|r", "")
	s = gsub(s, "|H.-|h%[(.-)%]|h", " %1 ")
	s = gsub(s, "|T.-|t", "")
	s = gsub(s, "|n", " ")
	return s
end

-- Walk UTF-8; classify letters. Returns cyrCount, latinCount, strongLatAm, weakAccent.
local function ScanScripts(s)
	local cyr, latin, strong, weak = 0, 0, 0, 0
	local i, n = 1, #s
	while i <= n do
		local b = string.byte(s, i)
		if not b then break end
		if b < 0x80 then
			-- ASCII letter
			if (b >= 65 and b <= 90) or (b >= 97 and b <= 122) then
				latin = latin + 1
			end
			i = i + 1
		elseif b < 0xE0 then
			local b2 = string.byte(s, i + 1) or 0
			if b >= 0xD0 and b <= 0xD3 and b2 >= 0x80 and b2 <= 0xBF then
				-- Cyrillic (and a little extended). Exclude combining-only edge cases.
				cyr = cyr + 1
			elseif b == 0xC2 then
				-- ¡ ¿
				if b2 == 0xA1 or b2 == 0xBF then strong = strong + 1 end
			elseif b == 0xC3 and b2 >= 0x80 and b2 <= 0xBF then
				-- Latin-1 Supplement accented letters
				-- Strong LatAm-only-ish: ñÑ ãÃ õÕ çÇ
				if b2 == 0xB1 or b2 == 0x91
					or b2 == 0xA3 or b2 == 0x83
					or b2 == 0xB5 or b2 == 0x95
					or b2 == 0xA7 or b2 == 0x87 then
					strong = strong + 1
					latin = latin + 1
				else
					-- áéíóúü and friends — common in ES/PT, also in FR/DE
					weak = weak + 1
					latin = latin + 1
				end
			end
			i = i + 2
		elseif b < 0xF0 then
			i = i + 3
		else
			i = i + 4
		end
	end
	return cyr, latin, strong, weak
end

local function FoldLatAm(s)
	s = lower(s)
	-- Latin-1 Supplement (C3): áéíóúüñç… and ö (Hungarian / German)
	s = gsub(s, "\195[\128-\191]", function(ch)
		local b2 = string.byte(ch, 2)
		local map = {
			[0xA1] = "a", [0x81] = "a", [0xA0] = "a", [0x80] = "a",
			[0xA2] = "a", [0x82] = "a", [0xA3] = "a", [0x83] = "a",
			[0xA4] = "a", [0x84] = "a", -- äÄ
			[0xA9] = "e", [0x89] = "e", [0xA8] = "e", [0x88] = "e",
			[0xAA] = "e", [0x8A] = "e",
			[0xAD] = "i", [0x8D] = "i", [0xAC] = "i", [0x8C] = "i",
			[0xAE] = "i", [0x8E] = "i",
			[0xB3] = "o", [0x93] = "o", [0xB2] = "o", [0x92] = "o",
			[0xB4] = "o", [0x94] = "o", [0xB5] = "o", [0x95] = "o",
			[0xB6] = "o", [0x96] = "o", -- öÖ (Hungarian)
			[0xBA] = "u", [0x9A] = "u", [0xB9] = "u", [0x99] = "u",
			[0xBB] = "u", [0x9B] = "u", [0xBC] = "u", [0x9C] = "u",
			[0xBD] = "y", [0x9D] = "y", -- ýÝ (Czech / Slovak)
			[0xB1] = "n", [0x91] = "n",
			[0xA7] = "c", [0x87] = "c",
		}
		return map[b2] or " "
	end)
	-- Latin Extended-A (C4): Lithuanian ąčęėį, Turkish ğğıİ, Czech/Slovak ďěľĺ
	s = gsub(s, "\196[\128-\191]", function(ch)
		local b2 = string.byte(ch, 2)
		local map = {
			[0x85] = "a", [0x84] = "a", -- ąĄ
			[0x8D] = "c", [0x8C] = "c", -- čČ
			[0x8F] = "d", [0x8E] = "d", -- ďĎ
			[0x9B] = "e", [0x9A] = "e", -- ěĚ
			[0x99] = "e", [0x98] = "e", -- ęĘ
			[0x97] = "e", [0x96] = "e", -- ėĖ
			[0x9F] = "g", [0x9E] = "g", -- ğĞ (Turkish)
			[0xAF] = "i", [0xAE] = "i", -- įĮ
			[0xB1] = "i", [0xB0] = "i", -- ıİ (Turkish)
			[0xBE] = "l", [0xBD] = "l", -- ľĽ
			[0xBA] = "l", [0xB9] = "l", -- ĺĹ
		}
		return map[b2] or " "
	end)
	-- Latin Extended-A (C5): Hungarian őű, Lithuanian šųūž, Turkish ş, Czech/Slovak ňťůřŕ
	s = gsub(s, "\197[\128-\191]", function(ch)
		local b2 = string.byte(ch, 2)
		local map = {
			[0x88] = "n", [0x87] = "n", -- ňŇ
			[0x91] = "o", [0x90] = "o", -- őŐ
			[0x9F] = "s", [0x9E] = "s", -- şŞ (Turkish)
			[0x99] = "r", [0x98] = "r", -- řŘ
			[0x95] = "r", [0x94] = "r", -- ŕŔ
			[0xB1] = "u", [0xB0] = "u", -- űŰ
			[0xAF] = "u", [0xAE] = "u", -- ůŮ
			[0xA1] = "s", [0xA0] = "s", -- šŠ
			[0xA5] = "t", [0xA4] = "t", -- ťŤ
			[0xB3] = "u", [0xB2] = "u", -- ųŲ
			[0xAB] = "u", [0xAA] = "u", -- ūŪ
			[0xBE] = "z", [0xBD] = "z", -- žŽ
		}
		return map[b2] or " "
	end)
	s = gsub(s, "\194[\161\191]", " ")
	return s
end

-- Weighted lexicon (ASCII-folded). Avoid English-shared tokens (dps, tank, heal…).
-- 3 = very strong ES/PT chat, 2 = strong, 1 = supportive (needs company).
local LATAM_WEIGHT = {
	hola = 3, buenas = 2, saluda = 2, saludos = 2, amistad = 2,
	busco = 3, buscando = 3, necesito = 3, necesitamos = 3, alguien = 3, alguein = 3, alguin = 3, quien = 2,
	donde = 2, cuando = 2, tambien = 2, gracias = 3, porfa = 3, porfis = 2, porfavor = 2,
	favor = 1, ayuda = 2, rapido = 1, urgente = 1,
	tengo = 2, tenemos = 2, vendo = 2, vende = 2, vendemos = 2, compro = 2, compramos = 2, compra = 1,
	quiero = 3, kiero = 3, queremos = 3, nuevo = 2, nueva = 2, oro = 2, poco = 2, poquito = 2,
	dona = 2, donar = 2, doname = 3, donacion = 2, montura = 3, monturas = 3,
	maestro = 2, hermana = 2, hermano = 2, hermanos = 2, hermandad = 3,
	grupo = 2, nivel = 1, equipo = 2, guilde = 2, guilda = 2, recluta = 3, reclutando = 3,
	reclutamos = 3, reclutan = 3, recluto = 2, reclutamiento = 3,
	buscamos = 3, buscan = 2, busca = 2,
	jugador = 3, jugadores = 3, jugadora = 3, jugadoras = 3,
	nuestros = 2, nuestras = 2, nuestro = 1, nuestra = 1,
	horario = 3, horarios = 3, manana = 1, noche = 1,
	espana = 3, espanola = 3, espanoles = 3, espanolas = 3,
	activos = 2, activo = 2, activas = 2, activa = 1,
	comprometidos = 3, comprometido = 3, comprometidas = 3, comprometida = 3,
	ganas = 2, interesados = 2, interesado = 2,
	progresar = 3, progreso = 2, progresando = 2, progresamos = 2, progresion = 2,
	bienvenidos = 3, bienvenido = 2, bienvenidas = 3, bienvenida = 2,
	unete = 3, unirse = 2, unanse = 2, invitamos = 2,
	comunidad = 2, miembros = 2, miembro = 2,
	experiencia = 2, experimentados = 2, experimentado = 2,
	somos = 2, estamos = 2, pueden = 1, podemos = 2,
	escribeme = 2, escribenos = 2, contactame = 2, mensaje = 2,
	tanke = 2, tanque = 2, sanador = 2, sanadores = 2, dpsero = 2, dpsera = 2,
	hardmode = 1, hermode = 1, -- often paired with ES words on Icecrown
	ayude = 2, foso = 2, heler = 2, -- Icecrown Spanish LFG: "heler que me ayude en far foso"
	novatos = 2, novato = 2, serios = 2, serio = 1,
	-- Portuguese (recruitment spam often uses BR slang: pra, recrutando)
	procuro = 3, obrigado = 3, obrigada = 3, alguem = 3, voces = 2, voce = 2,
	jogador = 3, jogadores = 3,
	quero = 2, queremos = 3, tenho = 2, temos = 2, preciso = 3, aqui = 1, agora = 1,
	recrutando = 3, recrutamos = 3, recrutamento = 3, recuta = 2,
	procuramos = 3, procurando = 3, precisamos = 3,
	maior = 2, maiores = 2, melhor = 3, melhores = 3,
	nossa = 2, nosso = 2, nossos = 2, nossas = 2,
	prontos = 2, pronto = 2, prontas = 2, pronta = 2,
	evoluir = 3, evoluindo = 3, evolucao = 2, progredir = 2,
	pra = 2, venha = 2, venham = 2, junte = 2, juntar = 2, juntos = 2,
	interessados = 3, interessado = 2, desejamos = 2, segundo = 1,
	bemvindo = 3, bemvindos = 3, bemvinda = 2, bemvindas = 3,
	galera = 3, pessoal = 2, comunidade = 2, membros = 2, membro = 2,
	vagas = 3, vaga = 2, chama = 2, chamar = 2, mensagem = 2,
	estamos = 2, somos = 2, tambem = 2, amanha = 1, hoje = 1,
	irmaos = 2, irmao = 2, irmandade = 3, amizade = 2, familia = 1,
	informacoes = 2, informacao = 2, participar = 2, participe = 2,
	ativos = 2, ativo = 2, valeu = 2, pfv = 2, bora = 2,
	-- Common Icecrown LatAm LFG / guild spam stems
	latam = 2, latina = 2, latino = 2, latinos = 2, espanol = 3, spanish = 1,
	brasileiro = 3, brasileira = 3, brasileiros = 3, brasileiras = 3, brasil = 2,
	invitando = 3, convidando = 3, ajudando = 2, ajudar = 2, ajudamos = 2,
	equiparem = 2, equipar = 2, equipando = 2, abertos = 2, aberto = 2, abertas = 2,
	queiram = 2, queira = 2, aprender = 2, raiddar = 2, raidar = 2,
	argentina = 2, mexico = 1, chile = 1,
	colombia = 2, peru = 1, venezuela = 2, uruguay = 1,
}

-- Bulgarian recruitment spam on Icecrown is usually Latin transliteration, not Cyrillic.
local BG_WEIGHT = {
	bulgarski = 3, balgarski = 3, bulgariya = 3, bulgaria = 2, bulgari = 2,
	tursi = 3, tursim = 3, tarsi = 3, tarsim = 3, tyrsi = 3, tursyat = 3,
	igrachi = 3, igracha = 3, igrach = 3, igraem = 3, igraeme = 3,
	poznanie = 3, poznaniya = 3, poznaniyata = 3,
	svoite = 2, geroi = 3, geroite = 3,
	raidove = 3, raidovete = 3, reidove = 3,
	aktivni = 2, aktiven = 2, aktivna = 2, opit = 2, opitni = 3,
	nabor = 3, nabira = 3, nabirame = 3, nabirat = 3,
	seriozni = 3, seriozen = 3, seriozna = 3,
	vsichki = 2, vsichkite = 2, napredak = 2, napredyk = 2,
	gildiya = 3, gildiyata = 3, gildii = 2,
	obshtnost = 3, obshtnostta = 3, otbor = 2, otborat = 2,
	chlenove = 3, chlen = 2, chlenovete = 3,
	priemame = 3, priemat = 2, priema = 2,
	pokanvame = 3, pokana = 2,
	novi = 2, novite = 2, nov = 1, nova = 1,
	iskame = 3, iskam = 2, iskate = 2,
	imame = 2, tryabva = 2, trqbva = 2, mozhe = 2, moje = 2,
	pishete = 2, napishete = 2, pishi = 2,
	vecher = 2, vecherta = 2, sedmica = 2, sedmichno = 2,
	progres = 2, progresirame = 3, razvitie = 2,
	priyatelska = 3, priqtelni = 2, organizirani = 2, redovni = 2,
	blagodarya = 2, molya = 2, moli = 1,
	zdraveyte = 1, zdrasti = 1,
}

-- French recruitment spam. Skip short function words and one-off greetings.
local FR_WEIGHT = {
	recrute = 3, recrutons = 3, recrutement = 3, recruter = 3, recrutant = 3,
	joueurs = 3, joueur = 2, joueuses = 3, joueuse = 2,
	cherchons = 3, cherchent = 3, cherche = 2, recherchons = 3, recherche = 2, rechercher = 2,
	bienvenus = 3, bienvenues = 3, bienvenue = 2,
	ambiance = 3, serieux = 3, serieuse = 3, serieuses = 3,
	semaine = 2, semaines = 2, horaires = 2, soiree = 2, soirs = 1,
	objectif = 3, objectifs = 3,
	progresser = 3, progression = 2,
	ensemble = 2,
	francais = 3, francaise = 3, francaises = 3, francophones = 3, francophone = 3,
	guilde = 2, guildes = 2,
	membres = 2, membre = 2, communaute = 3,
	rejoindre = 3, rejoignez = 3, rejoins = 2,
	besoin = 2, avons = 1, sommes = 2,
	soigneurs = 2, soigneur = 2, niveau = 2,
	actifs = 2, actif = 2, experimentes = 2, experimente = 2,
	contactez = 2, contacter = 2, chuchote = 2, chuchoter = 2,
	ecrivez = 2, ecrire = 2, renseignements = 2, renseignement = 2,
	merci = 2, serveur = 2,
	bonjour = 1, salut = 1, coucou = 1,
}

-- Hungarian recruitment spam (Global / Trade). Skip one-off greetings ("szia").
local HU_WEIGHT = {
	eleged = 3, elegem = 3, elege = 2,
	pugolas = 3, pugolasbol = 3, pugolni = 3, pugolunk = 3,
	szetesik = 3, szetesnek = 3,
	csapat = 3, csapatot = 3, csapattal = 3, csapatunk = 3,
	szeretnel = 3, szeretnenk = 3, szeretne = 2, szeretnek = 2,
	osszetarto = 3, osszetartas = 3, osszetartok = 3,
	kozosseg = 3, kozosseget = 3, kozossegi = 3, kozossege = 3,
	tagja = 2, tagjak = 2, tagokat = 3, tagjait = 2,
	helyed = 3, helyunk = 3, helye = 2,
	celunk = 3, celunkra = 3, celja = 2,
	epitese = 3, epiteni = 3, epites = 3, epitunk = 3,
	tovabbi = 2, tovabbra = 2,
	infokert = 2, infoert = 2, infot = 1,
	keresunk = 3, keressuk = 3,
	jatekos = 3, jatekosokat = 3, jatekosok = 3,
	csatlakozz = 3, csatlakozni = 3, csatlakoznal = 3, csatlakozzatok = 3,
	jelentkezz = 3, jelentkezni = 3, jelentkezes = 3,
	magyar = 3, magyarok = 3, magyarul = 3, magyarorszag = 2,
	baratsagos = 3, barati = 2,
	hangulat = 2, tapasztalat = 2, tapasztalattal = 2,
	varunk = 2, varunkra = 2,
	elott = 2, elotte = 2,
	whispeld = 2, whisperelj = 2, irj = 1, irjatok = 2,
	guildunk = 2, guildbe = 2, guildunkbe = 2,
	raidelunk = 2, raidek = 2, raidunk = 2,
	lenni = 1, akkor = 1,
	toborzunk = 3, toborzas = 3, toboroz = 2,
	keressetek = 2, erdekel = 2, erdekelne = 2,
	aktiv = 2, aktivak = 2, tapasztalt = 2,
	komoly = 2, komolyan = 2,
	heti = 2, hetente = 2,
	jatszunk = 2, jatszani = 2,
	szerver = 2, ujonc = 2, ujoncok = 2,
	koszi = 2, koszonom = 2, kerlek = 2,
	uzenj = 2, uzenjetek = 2, uzenet = 2,
	vagyunk = 2, vagyok = 1, leszunk = 2,
	mindenki = 2, mindenkit = 2,
	fejlodni = 2, fejlodes = 2,
	sziasztok = 1,
	szia = 1,
}

-- Lithuanian recruitment spam (often without diacritics: iesko, zaideju).
local LT_WEIGHT = {
	lietuvos = 3, lietuva = 3, lietuviu = 3, lietuviskai = 3, lietuviams = 3,
	guildas = 3, gildija = 3, gildijos = 3,
	iesko = 3, ieskome = 3, ieskom = 3, ieskoma = 3,
	nauju = 3, naujus = 3, naujas = 2, nauja = 1, nauji = 2,
	patyrusiu = 3, patyrusius = 3, patyre = 2, patyrusiems = 3,
	zaideju = 3, zaidejus = 3, zaidejas = 3, zaidejai = 3, zaidejams = 3,
	kvieciame = 3, kviecia = 3, kvieciu = 2,
	prisijunk = 3, prisijunkite = 3, prisijungti = 3,
	nariu = 2, narius = 2, nariai = 2,
	aktyviu = 2, aktyvus = 2, aktyviems = 2,
	raidui = 2, raidams = 2,
	progressui = 2, progressas = 1,
	sveiki = 1, labas = 1,
	norintys = 2, norincius = 2, norime = 2, noriu = 2,
	rasome = 2, rasykite = 2, parasykite = 2,
	whisperiu = 2, whisperinkite = 2,
	ieskau = 3,
	reikia = 2, reikalingi = 3, reikalingas = 2,
	musu = 2, esame = 2, turime = 2, galite = 2,
	komanda = 2, komandos = 2, bendruomene = 3,
	zaidziame = 2, zaisti = 2, zaidimas = 2,
	patirtis = 2, patirties = 2, patirtimi = 2,
	informacija = 2, informacijai = 2,
	laukiame = 3, susisiekite = 2,
	draugiski = 2, draugiska = 2, bendruomenes = 2,
	tikslas = 2, kartu = 2, daugiau = 1,
	reidas = 2, reidai = 2, reidu = 2,
	aciu = 2, prasau = 2, prasome = 2,
	vakarais = 2, vakaras = 1,
}

-- Iranian / Farsi recruitment spam in Latin script (Finglish). Skip "salam".
local IR_WEIGHT = {
	irani = 3, iran = 3, iranian = 2, farsi = 3, persian = 1,
	baraye = 3, baray = 2, bara = 2,
	kardane = 3, kardan = 2, konid = 2, konam = 1, mikonim = 2,
	haye = 2, hayee = 2,
	khod = 2, khodemun = 2, khodemon = 2, khodemoon = 2,
	mipazirad = 3, mipazire = 3, mipazirim = 3, mipaziram = 2,
	etelaate = 3, etelaat = 3, etela = 2, ettelaat = 3, ettelaate = 3,
	bishtar = 3, bishtare = 2,
	bedin = 3, bedid = 3, bedeh = 2, bedein = 3,
	wissp = 1, wisper = 1, wisp = 1,
	mikhaym = 3, mikhahim = 3, mikham = 2, mikhad = 2, mikhan = 2,
	lotfan = 2, mamnoon = 2, tashakor = 2,
	niaz = 2, niazmand = 2,
	darim = 2, hastim = 2, hastam = 1,
	dustan = 2, doostan = 2, doost = 2,
	begid = 2, begu = 1, begoo = 1,
	ozv = 3, aza = 2, azaye = 3,
	jadid = 3, jadida = 2,
	tajrobe = 3, tajrobi = 2, tajrobeh = 2,
	pishraft = 3, faal = 2,
	guildamun = 2, guildemon = 2, guildemun = 2,
	inja = 2, alan = 1, emruz = 2, farda = 2,
	hafte = 2, haftei = 2,
	befrestid = 2, befrestin = 2, benevisid = 2, beporsid = 2,
	mikone = 2, mikonam = 2, mikonan = 2, daram = 2, dare = 1,
	lazem = 2, lazim = 2, lazeme = 2,
	khahesh = 2, bebakhshid = 2,
	iraniha = 3, iraniyan = 3, farsizaban = 3, zaban = 2,
	khubi = 1, chetori = 2,
	salam = 1,
}

-- Turkish recruitment spam (often written without diacritics: ariyor, icin).
-- Skip one-off greetings ("merhaba", "selam").
local TR_WEIGHT = {
	klanimiz = 3, klanimizdan = 3, klanimiza = 3,
	birlikte = 3,
	ilerleyecek = 3, ilerliyoruz = 3, ilerlemek = 2, ilerleyen = 2,
	uyelerini = 3, uyeler = 3, uyeleri = 3, uyemiz = 2, uyelerimiz = 3,
	ariyor = 3, ariyoruz = 3, ariyorum = 2, araniyor = 3,
	saygili = 3, saygi = 2,
	oyundan = 3,
	keyif = 3,
	oyunculari = 3, oyuncu = 3, oyuncular = 3, oyuncularimizi = 3,
	aramizda = 3, aramiza = 2,
	gormekten = 3,
	mutluluk = 3,
	duyariz = 3,
	adimizin = 3, adimiz = 2,
	aksine = 3,
	dramadan = 3,
	eglenceli = 3, eglence = 2,
	duzenli = 3,
	topluluguz = 3, topluluk = 3, toplulugumuz = 3,
	katilmak = 3, katilin = 3, katiliniz = 3, katil = 2,
	bilgi = 2,
	icin = 2,
	turkce = 3, turkiye = 3, turkler = 3, turk = 2,
	guildimiz = 2, guildimizde = 2,
	lonca = 3, loncamiz = 3, loncamiza = 3, loncamizda = 3,
	bekliyoruz = 3, bekleriz = 2,
	yaziniz = 2, yazin = 2,
	yeni = 2, aktif = 2, tecrube = 2, tecrubeli = 3, deneyimli = 2, deneyim = 2,
	istiyoruz = 3, istiyorum = 2, istiyor = 2,
	aramaktayiz = 3, aramaktadir = 3,
	basvuru = 2, basvurun = 3, basvur = 2,
	detay = 2, detaylar = 2, detayli = 2,
	iletisim = 2, ulasin = 2, mesaj = 2,
	hosgeldiniz = 2, hosgeldin = 2,
	beraber = 2, hepimiz = 2, herkes = 2, herkesi = 2,
	arkadas = 2, arkadaslar = 2, arkadasca = 2,
	kardes = 2, kardesler = 2, aile = 1,
	samimi = 2, ortam = 2, ortamimiz = 2,
	ilerleme = 2, gelisim = 2, gelismek = 2, gelisiyoruz = 3,
	ciddi = 2, ciddiyet = 2, keyifli = 2,
	hafta = 2, haftada = 2, haftalik = 2, aksam = 2, aksamlari = 2,
	sunucu = 2, lutfen = 2, tesekkur = 2, tesekkurler = 2,
	sosyal = 2, nasilsin = 2,
	merhaba = 1, selam = 1,
}

-- Czech / Slovak recruitment spam (often written without háčky: hrace, pondeli).
-- Skip one-off greetings ("ahoj", "cau", "nazdar").
local CS_WEIGHT = {
	gilda = 3, gildy = 3, gilde = 2, guilda = 2,
	hleda = 3, hledame = 3, hledaji = 3, hledam = 2,
	hlada = 3, hladame = 3, hladaju = 3, hladam = 2,
	hrace = 3, hraci = 3, hracu = 3, hracov = 3, hrac = 2,
	aktivni = 2, aktivnich = 2, aktivny = 2, aktivnych = 2,
	pohodovy = 3, pohodova = 2, pohodove = 2, pohoda = 2,
	kolektiv = 2, kolektivu = 2,
	nutnosti = 3, nutnost = 2, nutnostou = 2,
	potrebujeme = 3, potrebuju = 2, potrebujem = 2,
	prijmeme = 3, prijmame = 3, prijmout = 2,
	clenove = 3, cleny = 2, clenu = 2, clenov = 2,
	raidy = 2, raidu = 2,
	dny = 2,
	pondeli = 2, utery = 2, streda = 2, ctvrtek = 2, patek = 2, sobota = 2, nedele = 2,
	pondelok = 2, utorok = 2, stvrtok = 2, piatok = 2, nedela = 2,
	cesky = 3, ceska = 3, ceske = 2, cesko = 3, cesi = 3,
	slovensky = 3, slovenska = 3, slovenske = 2, slovensko = 3, slovaci = 3,
	cz = 2, sk = 2, czsk = 3,
	jsme = 2, jsem = 2, jsou = 2, jste = 2, mame = 2, muzete = 2, muzeme = 2, muzes = 2,
	sme = 1, mozete = 2, mozeme = 2,
	prosim = 2, dekuji = 2, diky = 2, dakujem = 2,
	napiste = 2, ozvete = 2,
	pripojte = 3, pripojit = 2,
	vitejte = 2, vitame = 2,
	zkusenosti = 2, zkuseny = 2, zkuseni = 2, zkusene = 2, zkusenych = 2,
	skuseny = 2, skuseni = 2, skusene = 2, skusenych = 2,
	novy = 2, novych = 2,
	kamaradi = 2, parta = 2,
	vecer = 2, zitra = 2, tyden = 2,
	hrajeme = 2, hraju = 2,
	ahoj = 1, cau = 1, nazdar = 1,
}

local function WordListScore(folded, weights)
	local score, hits = 0, 0
	local seen = {}
	for word in gmatch(folded, "[%a][%a]+") do
		local w = weights[word]
		if w and not seen[word] then
			seen[word] = true
			score = score + w
			hits = hits + 1
		end
	end
	return score, hits
end

local function RussianHit(cyr, latin)
	if not cyr or cyr < RU_MIN_LETTERS then return false end
	local letters = cyr + latin
	if letters <= 0 then return false end
	if cyr >= 8 then return true end
	return (cyr / letters) >= RU_MIN_RATIO
end

-- Latin transliteration used on Icecrown (Набор -> Ha6op / nabor, игроков -> igrokov).
local RU_TRANSLIT = {
	nabor = 1, habop = 2, nabore = 2,
	igrokov = 3, igrok = 2, igroki = 2, urpokob = 3,
	opytnih = 3, opytnyh = 3, opytom = 3, onbitom = 3,
	vedet = 2, aktubhbix = 3, taktuk = 2, znahuem = 2,
	drakonom = 2, achivami = 2, peug = 2, kueb = 2, muhck = 2,
}

local function FoldRuTranslit(s)
	s = lower(s)
	s = gsub(s, "6", "b")
	s = gsub(s, "3", "z")
	return s
end

local function RussianTranslitHit(msg)
	local folded = FoldRuTranslit(StripChatCodes(msg))
	local _, hits = WordListScore(folded, RU_TRANSLIT)
	return hits >= LANG_MIN_WORDS
end

local function WordListHit(folded, weights)
	local _, hits = WordListScore(folded, weights)
	return hits >= LANG_MIN_WORDS
end

local function IsRussianText(msg)
	local raw = StripChatCodes(msg)
	local cyr, latin = ScanScripts(raw)
	return RussianHit(cyr, latin) or RussianTranslitHit(raw)
end

local function IsWordListText(msg, weights)
	return WordListHit(FoldLatAm(StripChatCodes(msg)), weights)
end

local function IsBulgarianText(msg)
	return IsWordListText(msg, BG_WEIGHT)
end

local function IsFrenchText(msg)
	return IsWordListText(msg, FR_WEIGHT)
end

local function IsHungarianText(msg)
	return IsWordListText(msg, HU_WEIGHT)
end

local function IsLithuanianText(msg)
	return IsWordListText(msg, LT_WEIGHT)
end

local function IsIranianText(msg)
	return IsWordListText(msg, IR_WEIGHT)
end

local function IsTurkishText(msg)
	return IsWordListText(msg, TR_WEIGHT)
end

local function IsCzechText(msg)
	return IsWordListText(msg, CS_WEIGHT)
end

local function IsLatinAmericaText(msg)
	local raw = StripChatCodes(msg)
	local cyr, latin = ScanScripts(raw)
	local letters = cyr + latin
	if cyr >= RU_MIN_LETTERS and (latin == 0 or (letters > 0 and (cyr / letters) >= RU_MIN_RATIO)) then
		return false
	end
	return WordListHit(FoldLatAm(raw), LATAM_WEIGHT)
end

-- Fine-grained channel key for language filters (never party/raid/guild).
local function LanguageChannelKey(event, channelLine, channelName)
	if event == "CHAT_MSG_WHISPER" then return "WHISPER" end
	if event == "CHAT_MSG_SAY" then return "SAY" end
	if event == "CHAT_MSG_YELL" then return "YELL" end
	if event == "CHAT_MSG_EMOTE" or event == "CHAT_MSG_TEXT_EMOTE" then return "EMOTE" end
	if event ~= "CHAT_MSG_CHANNEL" then return nil end
	local name = lower(Trim(channelName ~= nil and channelName ~= "" and channelName or channelLine or ""))
	name = gsub(name, "^%d+%.%s*", "")
	if find(name, "^trade") then return "TRADE" end
	if find(name, "^general") then return "GENERAL" end
	if find(name, "^localdefense") or find(name, "^localdefence")
		or find(name, "^local%s*defense") or find(name, "^local%s*defence")
		or find(name, "^worlddefense") or find(name, "^worlddefence") then
		return "LOCALDEFENSE"
	end
	if find(name, "^global") or find(name, "^world%s*$") or find(name, "^world%s+")
		or name == "world" then
		return "GLOBAL"
	end
	return "OTHER"
end

local function LanguageChannelEnabled(prefix, channelKey)
	if not channelKey then return false end
	local defOn = CF.LANG_CHANNEL_DEFAULT_ON and CF.LANG_CHANNEL_DEFAULT_ON[channelKey]
	local key = prefix .. "_" .. channelKey
	local v = Cfg(key, defOn)
	return v and true or false
end

local function LanguageBlocked(event, msg, channelLine, channelName)
	local channelKey = LanguageChannelKey(event, channelLine, channelName)
	if not channelKey then return false end

	local ru = Cfg("langRussian", false) and LanguageChannelEnabled("langRussian", channelKey)
	local bg = Cfg("langBulgarian", false) and LanguageChannelEnabled("langBulgarian", channelKey)
	local fr = Cfg("langFrench", false) and LanguageChannelEnabled("langFrench", channelKey)
	local hu = Cfg("langHungarian", false) and LanguageChannelEnabled("langHungarian", channelKey)
	local lt = Cfg("langLithuanian", false) and LanguageChannelEnabled("langLithuanian", channelKey)
	local ir = Cfg("langIranian", false) and LanguageChannelEnabled("langIranian", channelKey)
	local tr = Cfg("langTurkish", false) and LanguageChannelEnabled("langTurkish", channelKey)
	local cs = Cfg("langCzech", false) and LanguageChannelEnabled("langCzech", channelKey)
	local la = Cfg("langLatin", false) and LanguageChannelEnabled("langLatin", channelKey)
	if not (ru or bg or fr or hu or lt or ir or tr or cs or la) then return false end

	-- One strip, one script scan, one fold, shared by every enabled language.
	local raw = StripChatCodes(msg)
	local cyr, latin
	if ru or la then
		cyr, latin = ScanScripts(raw)
	end
	if ru and (RussianHit(cyr, latin) or RussianTranslitHit(raw)) then
		return true, "Russian"
	end

	local folded
	if bg or fr or hu or lt or ir or tr or cs or la then
		folded = FoldLatAm(raw)
	end
	if bg and WordListHit(folded, BG_WEIGHT) then return true, "Bulgarian" end
	if fr and WordListHit(folded, FR_WEIGHT) then return true, "French" end
	if hu and WordListHit(folded, HU_WEIGHT) then return true, "Hungarian" end
	if lt and WordListHit(folded, LT_WEIGHT) then return true, "Lithuanian" end
	if ir and WordListHit(folded, IR_WEIGHT) then return true, "Iranian" end
	if tr and WordListHit(folded, TR_WEIGHT) then return true, "Turkish" end
	if cs and WordListHit(folded, CS_WEIGHT) then return true, "Czech" end
	if la then
		local letters = (cyr or 0) + (latin or 0)
		local mostlyCyr = (cyr or 0) >= RU_MIN_LETTERS and ((latin or 0) == 0 or (letters > 0 and (cyr / letters) >= RU_MIN_RATIO))
		if not mostlyCyr and WordListHit(folded, LATAM_WEIGHT) then
			return true, "Latin"
		end
	end
	return false
end

CF.IsRussianText = IsRussianText
CF.IsBulgarianText = IsBulgarianText
CF.IsFrenchText = IsFrenchText
CF.IsHungarianText = IsHungarianText
CF.IsLithuanianText = IsLithuanianText
CF.IsIranianText = IsIranianText
CF.IsTurkishText = IsTurkishText
CF.IsCzechText = IsCzechText
CF.IsLatinAmericaText = IsLatinAmericaText
CF.LanguageChannelKey = LanguageChannelKey

---------------------------------------------------------------------------
-- Duplicate throttle
---------------------------------------------------------------------------
local function Sweep(now)
	local window = Cfg("throttleWindow", CF.DEFAULT_WINDOW)
	for k, t in pairs(recent) do
		if now - t >= window then recent[k] = nil end
	end
	lastSweep = now
end

local function MaybeSweep(now)
	if now - lastSweep >= 30 then Sweep(now) end
end

local function ThrottleKey(dupKey, author)
	return (NameKey(author) or "?") .. "\31" .. dupKey
end

local function TooShortToThrottle(dupKey, clean)
	if #dupKey <= 3 then return true end
	return not find(clean, " ", 1, true) and #dupKey <= 6
end

---------------------------------------------------------------------------
-- Evaluate / chat filter
---------------------------------------------------------------------------
local function Evaluate(event, msg, author, language, channelLine, channelName, dry, flags)
	if NEVER_EVENTS[event] or type(msg) ~= "string" or msg == "" then
		return false, "always allowed channel"
	end
	if not running then
		return false, "filters are turned off"
	end
	if flags == "GM" or flags == "DEV" then
		return false, "GM / developer message"
	end
	if IsSelf(author) then
		return false, "your own message"
	end
	-- Soft-ignore wins over whitelist (explicit account-wide mute).
	if IsSoftIgnored(author) then
		return true, "soft-ignore", "ignore"
	end
	if Cfg("whitelist", true) and IsTrusted(author) then
		return false, "friend / guild / group member"
	end
	if OppositeFaction(language) then
		return true, "opposite faction (Dalaran)", "faction"
	end
	local langHit, langName = LanguageBlocked(event, msg, channelLine, channelName)
	if langHit then
		return true, "language (" .. langName .. ")", "language"
	end
	local now = Now()
	local clean = Clean(msg)
	local norm = Normalize(msg)
	local dupKey = DupKey(norm, clean)
	local isWhisper = event == "CHAT_MSG_WHISPER"
	local groupChan = event == "CHAT_MSG_CHANNEL" and (GroupChannelName(channelLine) or GroupChannelName(channelName))
	local useThrottle = Cfg("throttleDupes", true) and Cfg("throttleWindow", CF.DEFAULT_WINDOW) > 0
		and not isWhisper and not groupChan and not TooShortToThrottle(dupKey, clean)
	local tkey = ThrottleKey(dupKey, author)
	if not dry then MaybeSweep(now) end
	if useThrottle then
		local seen = recent[tkey]
		if seen and now - seen < Cfg("throttleWindow", CF.DEFAULT_WINDOW) then
			return true, "duplicate within " .. Cfg("throttleWindow", CF.DEFAULT_WINDOW) .. "s", "throttle"
		end
	end
	local scope = MessageScope(event, channelLine, channelName)
	if not (isWhisper and not Cfg("filterWhispers", true)) then
		if ScopeCovers(Cfg("globalScope", "ALL"), scope) then
			local label = FirstHit(spamlist, clean, norm)
			if label then
				return true, "global rule '" .. label .. "'", "global"
			end
		end
		local blockedBy, blockedRule
		for i = 1, #channels do
			local ch = channels[i]
			if ScopeCovers(ch.scope, scope) then
				local label = FirstHit(ch.rules, clean, norm)
				if label then
					if ch.on then
						blockedBy = nil
						break
					end
					if not blockedBy then
						blockedBy, blockedRule = ch.name, label
					end
				end
			end
		end
		if blockedBy then
			return true, "button " .. blockedBy .. " rule '" .. blockedRule .. "'", "button", blockedBy
		end
	end
	if useThrottle and not dry then recent[tkey] = now end
	return false, "no rule matched"
end
CF.Evaluate = Evaluate

local function BumpStats(bucket, kind, button)
	if type(bucket) ~= "table" then return end
	bucket.total = (bucket.total or 0) + 1
	if kind == "button" and button then
		if type(bucket.buttons) ~= "table" then bucket.buttons = {} end
		bucket.buttons[button] = (bucket.buttons[button] or 0) + 1
	elseif kind and bucket[kind] ~= nil then
		bucket[kind] = (bucket[kind] or 0) + 1
	end
end

local function Record(event, msg, author, channelName, reason, kind, button)
	BumpStats(stats, kind, button)
	BumpStats(LifetimeTable(), kind, button)
	logPos = logPos % CF.LOG_SIZE + 1
	local where = gsub(tostring(event or ""), "^CHAT_MSG_", "")
	if channelName and channelName ~= "" then where = channelName end
	log[logPos] = {
		time = date and date("%H:%M:%S") or "",
		sender = tostring(author or "?"),
		channel = lower(where),
		text = Clean(msg),
		reason = reason,
	}
end

local function IsCombatLog(frame)
	return frame ~= nil and (frame == _G.ChatFrame2 or frame == _G.COMBATLOG or frame.isCombatLog == true)
end
CF.IsCombatLog = IsCombatLog

local group = { key = nil, lineID = nil, time = nil, frames = {}, result = false }

local function ChatEventFilter(frame, event, msg, author, language, channelLine, a5, flags, a7, a8, channelName, a10, lineID)
	if not running then return false end
	if IsCombatLog(frame) then return false end
	local key = tostring(event) .. "\31" .. tostring(author) .. "\31" .. tostring(msg)
	local now = Now()
	local hasId = type(lineID) == "number" and lineID ~= 0
	if group.key == key then
		if hasId then
			if group.lineID == lineID then
				group.frames[frame] = true
				return group.result
			end
		elseif group.lineID == nil and group.time == now and not group.frames[frame] then
			group.frames[frame] = true
			return group.result
		end
	end
	local blocked, reason, kind, button = Evaluate(event, msg, author, language, channelLine, channelName, false, flags)
	if blocked then Record(event, msg, author, channelName, reason, kind, button) end
	group = { key = key, lineID = hasId and lineID or nil, time = now, frames = { [frame] = true }, result = blocked and true or false }
	return group.result
end
CF.ChatEventFilter = ChatEventFilter

---------------------------------------------------------------------------
-- Apply DB -> runtime channels / spamlist
---------------------------------------------------------------------------
local function StoreChannels()
	local db = DB()
	if not db then return end
	local clean = {}
	for i = 1, #channels do
		clean[i] = CF.CopyChannelRow(channels[i])
	end
	db.channels = clean
end

function CF.ApplyDb()
	local db = DB()
	if not db then return end
	if type(db.text) ~= "string" then db.text = CF.DEFAULT_TEXT end
	db.globalScope = CF.ValidScope(db.globalScope)
	db.throttleWindow = CF.ClampWindow(db.throttleWindow)
	if db.throttleDupes == nil then db.throttleDupes = true end
	if db.whitelist == nil then db.whitelist = true end
	if db.filterWhispers == nil then db.filterWhispers = true end
	if db.hideOpposite == nil then db.hideOpposite = false end
	if db.buttonsVisible == nil then db.buttonsVisible = true end
	spamlist = Parse(db.text)
	channels = {}
	local src = db.channels
	if type(src) ~= "table" then
		src = {}
		db.channels = src
	end
	-- AceDB may leave a sparse / mixed table; only accept sequential rows with names.
	local i
	for i = 1, math.min(#src, CF.MAX_CHANNELS) do
		local row = src[i]
		if type(row) == "table" then
			local name = gsub(Trim(row.name), "[|%c]", "")
			if name ~= "" then
				local order = floor(tonumber(row.order) or (#channels + 1))
				if order < 1 then order = 1 elseif order > 99 then order = 99 end
				local text = tostring(row.text or "")
				channels[#channels + 1] = {
					order = order, name = name, text = text,
					on = row.on and true or false, scope = CF.ValidScope(row.scope),
					rules = Parse(text), uid = NewUid(),
				}
			end
		end
	end
	-- First-time / wiped settings: seed shipped buttons so the editor is never empty by accident.
	if #channels == 0 and db.importedFromCfx ~= true then
		db.channels = CF.DefaultChannels()
		db.importedFromCfx = true
		for i = 1, #db.channels do
			local row = db.channels[i]
			channels[#channels + 1] = {
				order = row.order, name = row.name, text = row.text,
				on = row.on and true or false, scope = CF.ValidScope(row.scope),
				rules = Parse(row.text), uid = NewUid(),
			}
		end
	end
	StoreChannels()
end

function CF.GetRuntimeChannels()
	return channels
end

function CF.GetSpamlistCount()
	return #spamlist
end

---------------------------------------------------------------------------
-- Public channel / text API
---------------------------------------------------------------------------
function CF.GetText()
	local db = DB()
	return (db and db.text) or CF.DEFAULT_TEXT
end

function CF.SaveText(text)
	local db = DB()
	if not db then return 0 end
	text = gsub(tostring(text or ""), "||", "|")
	text = gsub(text, "%s*[\r\n]+%s*", ", ")
	text = gsub(text, ",%s*,", ",")
	db.text = Trim(gsub(Trim(text), "^,%s*", ""))
	spamlist = Parse(db.text)
	return #spamlist
end

function CF.AddRule(rule)
	rule = Trim(gsub(tostring(rule or ""), "||", "|"))
	if rule == "" then return false end
	local text = Trim(CF.GetText())
	if text ~= "" then text = text .. ", " .. rule else text = rule end
	CF.SaveText(text)
	return true
end

function CF.NextScope(s)
	s = CF.ValidScope(s)
	for i = 1, #CF.SCOPES do
		if CF.SCOPES[i] == s then
			return CF.SCOPES[i % #CF.SCOPES + 1]
		end
	end
	return "ALL"
end

function CF.ScopeLabel(s)
	return CF.SCOPE_LABEL[CF.ValidScope(s)]
end

function CF.GetChannels()
	local out = {}
	for i = 1, #channels do
		local ch = channels[i]
		out[i] = {
			index = i, uid = ch.uid, order = ch.order, name = ch.name,
			text = ch.text, on = ch.on and true or false, scope = ch.scope,
		}
	end
	table.sort(out, function(a, b)
		if a.order == b.order then return a.index < b.index end
		return a.order < b.order
	end)
	return out
end

function CF.IndexOfUid(uid)
	if uid == nil then return nil end
	for i = 1, #channels do
		if channels[i].uid == uid then return i end
	end
	return nil
end

function CF.SetChannelScope(index, scope)
	local row = index and channels[index]
	if not row then return false end
	row.scope = CF.ValidScope(scope)
	StoreChannels()
	return true
end

function CF.ToggleChannel(index)
	local row = index and channels[index]
	if not row then return false end
	row.on = not row.on
	StoreChannels()
	return row.on
end

function CF.SetButtonsVisible(on)
	on = on and true or false
	-- Prefer plugin:Set so the settings toggle and MLO_SettingChanged stay in sync.
	if plugin and type(plugin.Set) == "function" then
		plugin:Set("buttonsVisible", on)
		return
	end
	local db = DB()
	if not db then return end
	db.buttonsVisible = on
end

function CF.ButtonsVisible()
	return Cfg("buttonsVisible", true) and true or false
end

function CF.GetBarOffset()
	local db = DB()
	local x = db and tonumber(db.barX)
	local y = db and tonumber(db.barY)
	if x == nil then x = 0 end
	if y == nil then y = 30 end
	return x, y
end

function CF.SaveBarOffset(x, y)
	local db = DB()
	if not db then return end
	db.barX = tonumber(x) or 0
	db.barY = tonumber(y) or 30
end

local function NextOrder()
	local n = 0
	for i = 1, #channels do
		if channels[i].order > n then n = channels[i].order end
	end
	return n >= 99 and 99 or n + 1
end

local function CleanOrder(orderText)
	local n = tonumber(orderText)
	if not n then return NextOrder() end
	n = floor(n)
	if n < 1 then n = 1 elseif n > 99 then n = 99 end
	return n
end

function CF.SaveChannel(index, orderText, nameText, wordText, scope)
	local name = gsub(Trim(nameText), "[|%c]", "")
	if name == "" then
		if index and channels[index] then
			tremove(channels, index)
			StoreChannels()
			if CF.RebuildButtons then CF.RebuildButtons() end
			return "deleted"
		end
		if Trim(orderText) ~= "" or Trim(wordText) ~= "" then return "need" end
		return nil
	end
	local text = Trim(gsub(gsub(tostring(wordText or ""), "||", "|"), "%s*[\r\n]+%s*", ", "))
	local order = CleanOrder(orderText)
	if index and channels[index] then
		local row = channels[index]
		row.order, row.name, row.text, row.rules = order, name, text, Parse(text)
		if scope then row.scope = CF.ValidScope(scope) end
	else
		if #channels >= CF.MAX_CHANNELS then return "full" end
		channels[#channels + 1] = {
			order = order, name = name, text = text, on = false,
			scope = CF.ValidScope(scope), rules = Parse(text), uid = NewUid(),
		}
	end
	StoreChannels()
	if CF.RebuildButtons then CF.RebuildButtons() end
	return "saved"
end

function CF.ResetDefaults()
	local db = DB()
	if not db then return end
	db.hideOpposite = false
	db.throttleDupes = true
	db.throttleWindow = CF.DEFAULT_WINDOW
	db.whitelist = true
	db.filterWhispers = true
	db.globalScope = "ALL"
	db.buttonsVisible = true
	db.barX = 0
	db.barY = 30
	db.text = CF.DEFAULT_TEXT
	db.channels = CF.DefaultChannels()
	db.importedFromCfx = true
	-- Language toggles + per-channel defaults (soft-ignore is account-wide — not cleared).
	if CF.defaults then
		local k, v
		for k, v in pairs(CF.defaults) do
			if type(k) == "string" and find(k, "^lang") then
				db[k] = v
			end
		end
	end
	recent = {}
	CF.ApplyDb()
	if CF.RebuildButtons then CF.RebuildButtons() end
end

local TEST_PLACES = {
	{ "TRADE", "CHAT_MSG_CHANNEL", "Trade - City" },
	{ "GLOBAL", "CHAT_MSG_CHANNEL", "Global" },
	{ "GENERAL", "CHAT_MSG_CHANNEL", "General - City" },
	{ "OTHER", "CHAT_MSG_CHANNEL", "LookingForGroup" },
	{ "SAY", "CHAT_MSG_SAY", nil },
	{ "WHISPER", "CHAT_MSG_WHISPER", nil },
}

function CF.Test(text)
	text = gsub(tostring(text or ""), "||", "|")
	if Trim(text) == "" then return false, "Type a chat line first." end
	local saved = running
	running = true
	local where, firstReason = {}, nil
	for i = 1, #TEST_PLACES do
		local p = TEST_PLACES[i]
		local line = p[3] and ("2. " .. p[3]) or ""
		local blocked, reason = Evaluate(p[2], text, "MLOChatFilterTest", "", line, p[3] or "", true)
		if blocked then
			where[#where + 1] = CF.SCOPE_LABEL[p[1]]
			firstReason = firstReason or reason
		end
	end
	running = saved
	if #where > 0 then
		local msg = "BLOCKED by " .. firstReason .. " [" .. (#where == #TEST_PLACES and "all channels" or tconcat(where, ", ")) .. "]"
		if not saved then msg = msg .. " (filters are off, so it is shown right now)" end
		return true, msg
	end
	return false, "ALLOWED (no rule matched in any channel)"
end

function CF.GetLog()
	local out = {}
	for i = 0, CF.LOG_SIZE - 1 do
		local idx = ((logPos - 1 - i) % CF.LOG_SIZE) + 1
		local e = log[idx]
		if e then out[#out + 1] = e end
	end
	return out
end

function CF.LogText()
	local entries = CF.GetLog()
	if #entries == 0 then return "Nothing blocked yet this session." end
	local lines = {}
	for i = 1, #entries do
		local e = entries[i]
		lines[#lines + 1] = format("%s [%s] %s: %s  -- %s", e.time, e.channel, e.sender, e.text, e.reason)
	end
	return tconcat(lines, "\n")
end

function CF.GetStats()
	return stats
end

function CF.GetLifetimeStats()
	return LifetimeTable() or EmptyLifetimeStats()
end

function CF.ResetLifetimeStats()
	local g = ChatFilterGlobal()
	if not g then return false end
	g.lifetime = EmptyLifetimeStats()
	return true
end

-- Ordered categories for Stats UI / text dump.
CF.STAT_CATEGORIES = {
	{ key = "global", label = "Global List" },
	{ key = "throttle", label = "Duplicates" },
	{ key = "faction", label = "Opposite Faction" },
	{ key = "ignore", label = "Soft-Ignore" },
	{ key = "language", label = "Languages" },
}

-- Button rows for a stats bucket: current buttons first, then retired names.
function CF.StatsButtonRows(bucket)
	local out = {}
	local seen = {}
	local list = CF.GetChannels and CF.GetChannels() or {}
	local buttons = (bucket and bucket.buttons) or {}
	local i
	for i = 1, #list do
		local name = list[i].name
		if type(name) == "string" and name ~= "" and not seen[name] then
			seen[name] = true
			out[#out + 1] = {
				name = name,
				count = buttons[name] or 0,
				on = list[i].on and true or false,
			}
		end
	end
	local orphans = {}
	for name, count in pairs(buttons) do
		if type(name) == "string" and name ~= "" and not seen[name] then
			orphans[#orphans + 1] = { name = name, count = count or 0, on = false, retired = true }
		end
	end
	table.sort(orphans, function(a, b) return lower(a.name) < lower(b.name) end)
	for i = 1, #orphans do
		out[#out + 1] = orphans[i]
	end
	return out
end

function CF.StatsLines(bucket, title)
	bucket = bucket or stats
	title = title or "Hidden This Session"
	local lines = {
		format("%s: %d", title, bucket.total or 0),
		format("  Global List: %d, Duplicates: %d, Opposite Faction: %d",
			bucket.global or 0, bucket.throttle or 0, bucket.faction or 0),
		format("  Soft-Ignore: %d, Languages: %d", bucket.ignore or 0, bucket.language or 0),
	}
	local rows = CF.StatsButtonRows(bucket)
	local btnTotal = 0
	local i
	for i = 1, #rows do
		btnTotal = btnTotal + (rows[i].count or 0)
	end
	lines[#lines + 1] = format("  Buttons: %d", btnTotal)
	for i = 1, #rows do
		lines[#lines + 1] = format("    %s: %d", rows[i].name, rows[i].count or 0)
	end
	return lines
end

local function EncodeName(s)
	return (gsub(s, "[;%%%c|]", function(c)
		return format("%%%02X", string.byte(c))
	end))
end

local function DecodeName(s)
	return (gsub(s, "%%(%x%x)", function(h)
		return string.char(tonumber(h, 16))
	end))
end

function CF.Export()
	local db = DB()
	local lines = {
		"ChatFilterX export v3",
		"global=" .. ((db and db.text) or ""),
		"globalscope=" .. Cfg("globalScope", "ALL"),
	}
	local list = CF.GetChannels()
	for i = 1, #list do
		local c = list[i]
		lines[#lines + 1] = format("button2=%d;%s;%s;%d;%s", c.order, EncodeName(c.name), c.scope, c.on and 1 or 0, c.text)
	end
	return tconcat(lines, "\n")
end

function CF.Import(text)
	text = gsub(tostring(text or ""), "||", "|")
	local global, gscope
	local rows = {}
	for line in gmatch(text, "[^\r\n]+") do
		line = Trim(line)
		local g = match(line, "^global=(.*)$")
		local gs = match(line, "^globalscope=(.*)$")
		local o, n, s, on, t = match(line, "^button2=(%d+);([^;]*);([^;]*);([01]);(.*)$")
		local encoded = true
		if not o then
			o, n, s, on, t = match(line, "^button=(%d+);([^;]*);([^;]*);([01]);(.*)$")
			encoded = false
		end
		if g then
			global = g
		elseif gs then
			gscope = gs
		elseif o and #rows < CF.MAX_CHANNELS then
			local name = Trim(gsub(encoded and DecodeName(n) or n, "[|%c]", ""))
			if name ~= "" then
				rows[#rows + 1] = { order = tonumber(o), name = name, scope = CF.ValidScope(s), on = on == "1", text = t }
			end
		end
	end
	if not global and #rows == 0 then
		return false, "No Chat Filter data found."
	end
	local db = DB()
	if not db then return false, "Not ready." end
	if global then db.text = global end
	if gscope then db.globalScope = CF.ValidScope(gscope) end
	if #rows > 0 then db.channels = rows end
	CF.ApplyDb()
	if CF.RebuildButtons then CF.RebuildButtons() end
	return true, format("Imported %d global rules and %d buttons.", #spamlist, #channels)
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------
function CF.Bind(P)
	plugin = P
	local enableFromCfx = CF.MigrateFromChatFilterX(P)
	if P and P.db and P.db.importedFromCfx then
		CF.SyncDefaultButtonFilters(P.db)
		CF.SyncDefaultGlobalText(P.db)
	end
	if enableFromCfx ~= nil and ns.db and ns.db.profile and ns.db.profile.plugins and not CF._cfxEnableApplied then
		local rec = ns.db.profile.plugins[P.id]
		if rec then
			rec.enabled = enableFromCfx and true or false
			CF._cfxEnableApplied = true
		end
	end
	CF.ApplyDb()
end

function CF.Plugin()
	return plugin
end

function CF.IsRunning()
	return running
end

local function RegisterFilters()
	if filtersRegistered or not ChatFrame_AddMessageEventFilter then return end
	for i = 1, #FILTER_EVENTS do
		ChatFrame_AddMessageEventFilter(FILTER_EVENTS[i], ChatEventFilter)
	end
	filtersRegistered = true
end

local function UnregisterFilters()
	if not filtersRegistered or not ChatFrame_RemoveMessageEventFilter then return end
	for i = 1, #FILTER_EVENTS do
		ChatFrame_RemoveMessageEventFilter(FILTER_EVENTS[i], ChatEventFilter)
	end
	filtersRegistered = false
end

local function OnZoneOrTrust(self, event)
	if event == "PLAYER_ENTERING_WORLD" or find(event, "^ZONE_CHANGED") then
		RefreshPlace()
	end
	if event ~= "ZONE_CHANGED" and event ~= "ZONE_CHANGED_INDOORS" and event ~= "ZONE_CHANGED_NEW_AREA" then
		trustedDirty = true
	end
	if event == "PLAYER_ENTERING_WORLD" and CF.AttachBar then
		CF.AttachBar()
	end
end

function CF.Enable()
	if running then return end
	running = true
	playerName = lower(UnitName and UnitName("player") or "")
	CF.ApplyDb()
	RefreshPlace()
	trustedDirty = true
	RegisterFilters()
	if plugin then
		plugin:RegisterEvent("PLAYER_ENTERING_WORLD", OnZoneOrTrust)
		plugin:RegisterEvent("ZONE_CHANGED_NEW_AREA", OnZoneOrTrust)
		plugin:RegisterEvent("ZONE_CHANGED", OnZoneOrTrust)
		plugin:RegisterEvent("ZONE_CHANGED_INDOORS", OnZoneOrTrust)
		plugin:RegisterEvent("FRIENDLIST_UPDATE", OnZoneOrTrust)
		plugin:RegisterEvent("GUILD_ROSTER_UPDATE", OnZoneOrTrust)
		plugin:RegisterEvent("PARTY_MEMBERS_CHANGED", OnZoneOrTrust)
		plugin:RegisterEvent("RAID_ROSTER_UPDATE", OnZoneOrTrust)
		plugin:RegisterEvent("PLAYER_GUILD_UPDATE", OnZoneOrTrust)
	end
	if ShowFriends then ShowFriends() end
	if IsInGuild and IsInGuild() and GuildRoster then GuildRoster() end
	if CF.HookTabs then CF.HookTabs() end
	if CF.RebuildButtons then CF.RebuildButtons() end
end

function CF.Disable()
	if not running then return end
	running = false
	UnregisterFilters()
	recent = {}
	if CF.HideBar then CF.HideBar() end
end

function CF.OnSettingChanged(key, value)
	if key == "text" then
		spamlist = Parse(Cfg("text", CF.DEFAULT_TEXT))
	elseif key == "throttleDupes" and not value then
		recent = {}
	elseif key == "throttleWindow" then
		local db = DB()
		if db then db.throttleWindow = CF.ClampWindow(value) end
	elseif key == "globalScope" then
		local db = DB()
		if db then db.globalScope = CF.ValidScope(value) end
	elseif key == "buttonsVisible" then
		if CF.RebuildButtons then CF.RebuildButtons() end
	end
	if key == "channels" then
		CF.ApplyDb()
		if CF.RebuildButtons then CF.RebuildButtons() end
	end
end

-- Test hooks (offline mocks).
CF._internal = {
	IsTrusted = IsTrusted,
	RebuildTrusted = RebuildTrusted,
	RefreshPlace = RefreshPlace,
	MessageScope = MessageScope,
	DupKey = DupKey,
	InDalaran = function() return inDalaran end,
	Stats = function() return stats end,
	Spamlist = function() return spamlist end,
	Channels = function() return channels end,
}
