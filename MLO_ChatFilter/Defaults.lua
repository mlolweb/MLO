-- MLO Chat Filter - defaults, scopes, default button rules, ChatFilterXDB migration
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local CF = ns.ChatFilter or {}
ns.ChatFilter = CF

local lower, gsub, floor = string.lower, string.gsub, math.floor

CF.OLD_DEFAULT_TEXT = "LOD+boost, warmane+trade, is+recruiting, guild+latina"
CF.PREV_DEFAULT_TEXT = "LOD+boost, warmane+trade, is+recruiting, guild+latina, WTS+BOOSTING, WTB+GREEN, BANE+BOOST"
CF.DEFAULT_TEXT = "LOD+boost, warmane+trade, is+recruiting, guild+latina, guild+recruiting, new+guild+recruiting, new+guild+members, WTS+gold, WTB+gold, selling+gold, sell+gold, cheap+gold, gold+sale, gold+http, www+, .com+gold, WTS+account, WTB+account, selling+account, account+sell, sell+account, account+sale, powerlevel+gold, WTS+powerlevel, powerleveling, WTS+boost, WTS+BOOSTING, cheap+boost, WTB+GREEN, BANE+BOOST"
CF.TEXT_DEFAULTS_VERSION = 2
CF.DEFAULT_WINDOW = 5
CF.MAX_WINDOW = 30
CF.MAX_CHANNELS = 12
CF.LOG_SIZE = 50

-- Bump when shipped button filters change. Matching saved buttons (by name) are updated once.
CF.FILTER_DEFAULTS_VERSION = 5

-- Numbered forms are whole-word so "Flowers 10g" or "healers 10 man" are not hidden by "rs 10".
CF.DEFAULT_FILTERS = {
	["icc 10"] = "icc10, icc 10, icc(10), icc (10), icc-10, LF+bane+run, bane run, icc",
	["icc 25"] = "icc25, icc 25, icc(25), icc (25), icc-25, LF+bane+run, bane run, icc",
	["rs"] = "=rs10, =rs25, =rs 10, =rs 25, =rs(10), =rs(25), =rs (10), =rs (25), =rs-10, =rs-25",
	["toc"] = "=toc10, =toc25, =togc10, =togc25, =toc 10, =toc 25, =togc 10, =togc 25, =toc(10), =toc(25), =togc(10), =togc(25), =toc (10), =toc (25), =togc (10), =togc (25)",
	["voa"] = "=voa10, =voa25, =voa 10, =voa 25, =voa(10), =voa(25), =voa (10), =voa (25), =voa-10, =voa-25, =woa10, =woa25, =woa 10, =woa 25, =woa(10), =woa(25), =woa (10), =woa (25), =woa-10, =woa-25",
	["guild"] = "guild+latina, guild+dkp, guilde+discord, guild+apply+discord,gildia+discord, pve+guild+RUS, pve+guild, Berserk+recruiting, build+legends, heroic+incentives, BwWWRmz2hX",
	["chartrade"] = "WTB + warrior|paladin|hunter|rogue|rouge|priest|death knight|shaman|mage|warlock|druid|war|warr|pally|hunt|rog|priest|dk|shammy|mage|lock|ret, WTS + warrior|paladin|hunter|rogue|rouge|priest|death knight|shaman|mage|warlock|druid|war|warr|pally|hunt|rog|priest|dk|shammy|mage|lock|ret, WTB + human|hum|dwarf|dwar|dwf|gnome|gnom|night elf|nightelf|nelf|ne|draenei|draen|drae|orc|undead|ud|forsaken|fors|tauren|taur|troll|trol|blood elf|bloodelf|belf, WTS + human|hum|dwarf|dwar|dwf|gnome|gnom|night elf|nightelf|nelf|ne|draenei|draen|drae|orc|undead|ud|forsaken|fors|tauren|taur|troll|trol|blood elf|bloodelf|belf, WTB|WTS + BIS, Wts+Fwar, Penum+Gloren",
}

-- Defaults shipped before ChatFilterX 2.1.0 (upgrade only when text matches exactly).
local OLD_DEFAULT_FILTERS = {
	["icc 10"] = "icc10, icc 10, icc(10), icc (10), icc-10, LF+bane+run, bane run",
	["icc 25"] = "icc25, icc 25, icc(25), icc (25), icc-25, LF+bane+run, bane run",
	["rs"] = "rs10, rs25, rs 10, rs 25, rs(10), rs(25), rs (10), rs (25), rs-10, rs-25",
	["toc"] = "toc10, toc25, togc10, togc25, toc 10, toc 25, togc 10, togc 25,toc(10), toc(25), togc(10), togc(25), toc (10), toc (25), togc (10), togc (25)",
	["voa"] = "voa10, voa25, voa 10, voa 25, voa(10), voa(25), voa (10), voa (25), voa-10, voa-25, woa10, woa25, woa 10, woa 25, woa(10), woa(25), woa (10), woa (25), woa-10, woa-25",
}

CF.UPGRADE_TEXT = {}
for key, old in pairs(OLD_DEFAULT_FILTERS) do
	CF.UPGRADE_TEXT[old] = CF.DEFAULT_FILTERS[key]
end

CF.SCOPES = { "ALL", "TRADE", "GLOBAL", "GENERAL", "OTHER", "SAY", "WHISPER" }
CF.SCOPE_LABEL = {
	ALL = "All", TRADE = "Trade", GLOBAL = "Global", GENERAL = "General",
	OTHER = "LFG/Other", SAY = "Say/Yell", WHISPER = "Whispers",
}

local function ValidScope(s)
	s = string.upper(tostring(s or "ALL"))
	if CF.SCOPE_LABEL[s] then return s end
	return "ALL"
end
CF.ValidScope = ValidScope

local function ClampWindow(n)
	n = tonumber(n) or CF.DEFAULT_WINDOW
	n = floor(n)
	if n < 0 then n = 0 elseif n > CF.MAX_WINDOW then n = CF.MAX_WINDOW end
	return n
end
CF.ClampWindow = ClampWindow

local function Trim(s)
	s = tostring(s or "")
	s = gsub(s, "^%s+", "")
	s = gsub(s, "%s+$", "")
	return s
end

function CF.CopyChannelRow(row)
	return {
		order = row.order,
		name = row.name,
		text = row.text,
		on = row.on and true or false,
		scope = ValidScope(row.scope),
	}
end

function CF.DefaultChannels()
	local list = {
		{ order = 1, name = "ICC 10", text = CF.DEFAULT_FILTERS["icc 10"], on = false, scope = "ALL" },
		{ order = 2, name = "ICC 25", text = CF.DEFAULT_FILTERS["icc 25"], on = false, scope = "ALL" },
		{ order = 3, name = "RS", text = CF.DEFAULT_FILTERS["rs"], on = false, scope = "ALL" },
		{ order = 4, name = "ToC", text = CF.DEFAULT_FILTERS["toc"], on = false, scope = "ALL" },
		{ order = 5, name = "VOA", text = CF.DEFAULT_FILTERS["voa"], on = false, scope = "ALL" },
		{ order = 6, name = "Guild", text = CF.DEFAULT_FILTERS["guild"], on = false, scope = "ALL" },
		{ order = 7, name = "CharTrade", text = CF.DEFAULT_FILTERS["chartrade"], on = false, scope = "ALL" },
	}
	local out = {}
	for i = 1, #list do
		out[i] = CF.CopyChannelRow(list[i])
	end
	return out
end

function CF.UpgradeChannelDefaults(channels)
	if type(channels) ~= "table" then return end
	for i = 1, #channels do
		local row = channels[i]
		if type(row) == "table" and type(row.text) == "string" and CF.UPGRADE_TEXT[row.text] then
			row.text = CF.UPGRADE_TEXT[row.text]
		end
	end
end

-- Once per FILTER_DEFAULTS_VERSION: replace filter text on buttons whose name matches a shipped default.
-- Custom button names are left alone. Later edits stick until the version is bumped again.
function CF.SyncDefaultButtonFilters(db)
	if type(db) ~= "table" then return end
	local ver = tonumber(db.filterDefaultsVersion) or 0
	if ver >= CF.FILTER_DEFAULTS_VERSION then return end
	local channels = db.channels
	if type(channels) == "table" then
		local i
		for i = 1, #channels do
			local row = channels[i]
			if type(row) == "table" then
				local key = lower(Trim(row.name))
				local text = CF.DEFAULT_FILTERS[key]
				if text then
					row.text = text
				end
			end
		end
	end
	db.filterDefaultsVersion = CF.FILTER_DEFAULTS_VERSION
end

local function SplitRules(text)
	local out = {}
	for entry in string.gmatch(tostring(text or "") .. ",", "([^,]*),") do
		local rule = Trim(entry)
		if rule ~= "" then out[#out + 1] = rule end
	end
	return out
end

local function JoinRules(list)
	return table.concat(list, ", ")
end

local function HasRule(list, rule)
	local want = lower(rule)
	local i
	for i = 1, #list do
		if lower(list[i]) == want then return true end
	end
	return false
end

-- Once per TEXT_DEFAULTS_VERSION: refresh the shipped global list when it is still an old default,
-- otherwise tighten weak rules and append any new shipped rules that are not already present.
function CF.SyncDefaultGlobalText(db)
	if type(db) ~= "table" then return end
	local ver = tonumber(db.textDefaultsVersion) or 0
	if ver >= CF.TEXT_DEFAULTS_VERSION then return end
	local text = db.text
	if type(text) ~= "string" or text == "" or text == CF.OLD_DEFAULT_TEXT or text == CF.PREV_DEFAULT_TEXT then
		db.text = CF.DEFAULT_TEXT
	else
		local list = SplitRules(text)
		local i
		for i = 1, #list do
			if lower(list[i]) == "new+guild" then
				list[i] = "new+guild+recruiting"
			end
		end
		local shipped = SplitRules(CF.DEFAULT_TEXT)
		for i = 1, #shipped do
			if not HasRule(list, shipped[i]) then
				list[#list + 1] = shipped[i]
			end
		end
		db.text = JoinRules(list)
	end
	db.textDefaultsVersion = CF.TEXT_DEFAULTS_VERSION
end

-- Language filter channel keys (party/raid/guild are never filtered).
CF.LANG_CHANNELS = {
	"GENERAL", "TRADE", "LOCALDEFENSE", "GLOBAL",
	"SAY", "YELL", "WHISPER", "EMOTE", "OTHER",
}
CF.LANG_CHANNEL_LABEL = {
	GENERAL = "General",
	TRADE = "Trade",
	LOCALDEFENSE = "Local Defense",
	GLOBAL = "Global",
	SAY = "Say",
	YELL = "Yell",
	WHISPER = "Whisper",
	EMOTE = "Emote",
	OTHER = "Other channels",
}
-- Default on for city/world spam channels; off for personal/local chat.
CF.LANG_CHANNEL_DEFAULT_ON = {
	GENERAL = true,
	TRADE = true,
	LOCALDEFENSE = true,
	GLOBAL = true,
	SAY = false,
	YELL = false,
	WHISPER = false,
	EMOTE = false,
	OTHER = false,
}

local function LangDefaults(prefix)
	local t = { [prefix] = false }
	for i = 1, #CF.LANG_CHANNELS do
		local ch = CF.LANG_CHANNELS[i]
		t[prefix .. "_" .. ch] = CF.LANG_CHANNEL_DEFAULT_ON[ch] and true or false
	end
	return t
end

-- channels stays empty in AceDB defaults so CopyDefaults cannot re-fill deleted slots.
CF.defaults = {
	hideOpposite = false,
	throttleDupes = true,
	throttleWindow = CF.DEFAULT_WINDOW,
	whitelist = true,
	filterWhispers = true,
	globalScope = "ALL",
	buttonsVisible = true,
	barX = 0,
	barY = 30, -- offset of bar BOTTOMLEFT from chat frame TOPLEFT
	text = CF.DEFAULT_TEXT,
	channels = {},
	importedFromCfx = false,
}

-- Merge language defaults into CF.defaults.
do
	local ru = LangDefaults("langRussian")
	local bg = LangDefaults("langBulgarian")
	local fr = LangDefaults("langFrench")
	local hu = LangDefaults("langHungarian")
	local lt = LangDefaults("langLithuanian")
	local ir = LangDefaults("langIranian")
	local tr = LangDefaults("langTurkish")
	local cs = LangDefaults("langCzech")
	local la = LangDefaults("langLatin")
	for k, v in pairs(ru) do CF.defaults[k] = v end
	for k, v in pairs(bg) do CF.defaults[k] = v end
	for k, v in pairs(fr) do CF.defaults[k] = v end
	for k, v in pairs(hu) do CF.defaults[k] = v end
	for k, v in pairs(lt) do CF.defaults[k] = v end
	for k, v in pairs(ir) do CF.defaults[k] = v end
	for k, v in pairs(tr) do CF.defaults[k] = v end
	for k, v in pairs(cs) do CF.defaults[k] = v end
	for k, v in pairs(la) do CF.defaults[k] = v end
end

local function SeedChannels(db)
	if type(db.channels) ~= "table" then db.channels = {} end
	if #db.channels == 0 then
		db.channels = CF.DefaultChannels()
	end
end

-- One-time import of ChatFilterXDB into this profile's chatfilter settings.
-- Returns: nil (nothing to map), true (enable plugin), false (keep disabled).
function CF.MigrateFromChatFilterX(P)
	local db = P and P.db
	if not db or db.importedFromCfx then
		return nil
	end

	local src = _G.ChatFilterXDB
	local enablePlugin = nil
	if type(src) == "table" then
		enablePlugin = src.enabled ~= false
		if type(src.text) == "string" then db.text = src.text end
		if src.hideOpposite ~= nil then db.hideOpposite = src.hideOpposite and true or false end
		if src.throttleDupes ~= nil then db.throttleDupes = src.throttleDupes and true or false end
		if src.throttleWindow ~= nil then db.throttleWindow = ClampWindow(src.throttleWindow) end
		if src.whitelist ~= nil then db.whitelist = src.whitelist and true or false end
		if src.filterWhispers ~= nil then db.filterWhispers = src.filterWhispers and true or false end
		if src.globalScope ~= nil then db.globalScope = ValidScope(src.globalScope) end
		if src.buttonsVisible ~= nil then db.buttonsVisible = src.buttonsVisible and true or false end
		if type(src.channels) == "table" and #src.channels > 0 then
			local clean = {}
			for i = 1, #src.channels do
				local row = src.channels[i]
				if type(row) == "table" then
					local name = gsub(Trim(row.name), "|", "")
					if name ~= "" then
						clean[#clean + 1] = CF.CopyChannelRow({
							order = row.order,
							name = name,
							text = tostring(row.text or ""),
							on = row.on,
							scope = row.scope,
						})
					end
				end
			end
			if #clean > 0 then
				db.channels = clean
				local ver = tonumber(src.dbVersion) or 0
				if ver < 3 then CF.UpgradeChannelDefaults(db.channels) end
			end
		end
	end

	SeedChannels(db)
	CF.SyncDefaultButtonFilters(db)
	CF.SyncDefaultGlobalText(db)
	db.importedFromCfx = true
	db.globalScope = ValidScope(db.globalScope)
	db.throttleWindow = ClampWindow(db.throttleWindow)
	return enablePlugin
end

function CF.DefaultFilterForName(name)
	return CF.DEFAULT_FILTERS[lower(Trim(name))]
end
