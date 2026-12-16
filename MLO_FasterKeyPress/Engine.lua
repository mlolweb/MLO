-- MLO - Faster Key Press engine (press-to-activate binding overrides)
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local FKP = ns.FasterKeyPress or {}
ns.FasterKeyPress = FKP

local stringmatch, stringgsub = string.match, string.gsub
local pairs, ipairs, type, tostring, tonumber, select = pairs, ipairs, type, tostring, tonumber, select
local tinsert, tremove, wipe = table.insert, table.remove, wipe
local _G = _G

local plugin
local running = false
local dirty = false
local applyHooks = true
local hooksInstalled = false

local keysList = {}       -- active expanded keys (may be db.keys or seed cache)
local keySet = {}         -- key -> true
local seedCache           -- expanded defaults when db.keys is nil
local modifierCombos = {}

local overrideFrame = CreateFrame("Frame")
local buttonPool = {}     -- reusable SecureActionButtons
local buttonByKey = {}    -- key -> button while in use
local nextBtnId = 0

-- Snowfall accelerates via /click or clickbutton. /click fires OnClick only, so the
-- default ActionButtonDown PUSHED texture never runs — flash it ourselves.
local FLASH_HOLD = 0.12
local flashFrame = CreateFrame("Frame")
local flashQueue = {} -- button -> expire time
if flashFrame.Hide then flashFrame:Hide() end
if flashFrame.SetScript then
	flashFrame:SetScript("OnUpdate", function(self, elapsed)
		local now = GetTime and GetTime() or 0
		local any
		for btn, untilTime in pairs(flashQueue) do
			if now >= untilTime then
				flashQueue[btn] = nil
				if btn.GetButtonState and btn:GetButtonState() == "PUSHED" and btn.SetButtonState then
					btn:SetButtonState("NORMAL")
				end
			else
				any = true
			end
		end
		if not any and self.Hide then self:Hide() end
	end)
end

local function FlashActionButton(btn)
	if not btn or type(btn.SetButtonState) ~= "function" then return end
	btn:SetButtonState("PUSHED")
	flashQueue[btn] = (GetTime and GetTime() or 0) + FLASH_HOLD
	if flashFrame.Show then flashFrame:Show() end
end

local function FlashFromBindButton(self)
	local clickBtn = self:GetAttribute("clickbutton")
	if clickBtn then
		FlashActionButton(clickBtn)
		return
	end
	local macro = self:GetAttribute("macrotext")
	if type(macro) == "string" then
		local name = stringmatch(macro, "^/click%s+(%S+)")
		if name and _G[name] then
			FlashActionButton(_G[name])
		end
	end
end

local VEHICLE_MAX = VEHICLE_MAX_ACTIONBUTTONS or 6

local templates = {
	{ command = "^ACTIONBUTTON(%d+)$",          attributes = { { "type", "macro" }, { "actionbutton", "%1" } } },
	{ command = "^MULTIACTIONBAR1BUTTON(%d+)$", attributes = { { "type", "click" }, { "clickbutton", "MultiBarBottomLeftButton%1" } } },
	{ command = "^MULTIACTIONBAR2BUTTON(%d+)$", attributes = { { "type", "click" }, { "clickbutton", "MultiBarBottomRightButton%1" } } },
	{ command = "^MULTIACTIONBAR3BUTTON(%d+)$", attributes = { { "type", "click" }, { "clickbutton", "MultiBarRightButton%1" } } },
	{ command = "^MULTIACTIONBAR4BUTTON(%d+)$", attributes = { { "type", "click" }, { "clickbutton", "MultiBarLeftButton%1" } } },
	{ command = "^SHAPESHIFTBUTTON(%d+)$",      attributes = { { "type", "click" }, { "clickbutton", "ShapeshiftButton%1" } } },
	{ command = "^BONUSACTIONBUTTON(%d+)$",     attributes = { { "type", "click" }, { "clickbutton", "PetActionButton%1" } } },
	{ command = "^MULTICASTSUMMONBUTTON(%d+)$", attributes = { { "type", "click" }, { "multicastsummon", "%1" } } },
	{ command = "^MULTICASTRECALLBUTTON1$",     attributes = { { "type", "click" }, { "clickbutton", "MultiCastRecallSpellButton" } } },
	{ command = "^CLICK (.+):([^:]+)$",         attributes = { { "type", "click" }, { "clickbutton", "%1" } } },
	{ command = "^MACRO (.+)$",                 attributes = { { "type", "macro" }, { "macro", "%1" } } },
	{ command = "^SPELL (.+)$",                 attributes = { { "type", "spell" }, { "spell", "%1" } } },
	{ command = "^ITEM (.+)$",                  attributes = { { "type", "item" }, { "item", "%1" } } },
}

local allowedTypeAttributes = {
	actionbar = true, action = true, pet = true, multispell = true,
	spell = true, item = true, macro = true, cancelaura = true, stop = true,
	target = true, focus = true, assist = true, maintank = true, mainassist = true,
}

---------------------------------------------------------------------------
-- Modifier combos + key ordering
---------------------------------------------------------------------------
local function createModifierCombos(base, modifierNum, modifiers, out)
	local modifier = modifiers[modifierNum]
	if not modifier then
		tinsert(out, base)
		return
	end
	local nextNum = modifierNum + 1
	createModifierCombos(base, nextNum, modifiers, out)
	createModifierCombos(base .. modifier .. "-", nextNum, modifiers, out)
end

local function EnsureModifierCombos()
	if #modifierCombos > 0 then return end
	createModifierCombos("", 1, FKP.MODIFIERS or { "ALT", "CTRL", "SHIFT" }, modifierCombos)
end

local function keyLess(key1, key2)
	local comp1 = stringgsub(key1, "^.*%-(.+)", "%1", 1)
	local comp2 = stringgsub(key2, "^.*%-(.+)", "%1", 1)
	if comp1 < comp2 then return true end
	if comp1 > comp2 then return false end

	local a1, a2 = stringmatch(key1, "ALT%-"), stringmatch(key2, "ALT%-")
	if not a1 and a2 then return true end
	if a1 and not a2 then return false end

	local c1, c2 = stringmatch(key1, "CTRL%-"), stringmatch(key2, "CTRL%-")
	if not c1 and c2 then return true end
	if c1 and not c2 then return false end

	local s1, s2 = stringmatch(key1, "SHIFT%-"), stringmatch(key2, "SHIFT%-")
	if not s1 and s2 then return true end
	if s1 and not s2 then return false end
	return nil
end

local function InsertKey(list, key)
	local position = 0
	for k, v in ipairs(list) do
		local less = keyLess(key, v)
		if less == nil then return nil end
		if less == true then break end
		position = k
	end
	position = position + 1
	tinsert(list, position, key)
	return position
end

local function RemoveKey(list, key)
	for k, v in ipairs(list) do
		if key == v then
			tremove(list, k)
			return k
		end
	end
	return false
end

---------------------------------------------------------------------------
-- Expand seed keys into full modifier combinations
---------------------------------------------------------------------------
function FKP.ExpandSeed(into)
	EnsureModifierCombos()
	wipe(into)
	local seed = FKP.SEED_KEYS or {}
	for _, key in ipairs(seed) do
		if stringmatch(key, "-.") then
			InsertKey(into, stringmatch(key, "^-?(.*)$"))
		else
			for _, combo in ipairs(modifierCombos) do
				InsertKey(into, combo .. key)
			end
		end
	end
	return into
end

local function CopyList(src)
	local t = {}
	for i, v in ipairs(src) do t[i] = v end
	return t
end

local function RebuildKeySet()
	wipe(keySet)
	for _, k in ipairs(keysList) do keySet[k] = true end
end

local function SyncKeysListFromDb()
	if not plugin or not plugin.db then
		keysList = seedCache or FKP.ExpandSeed({})
		seedCache = keysList
		RebuildKeySet()
		return keysList
	end
	local db = plugin.db
	if db.keys == nil then
		if not seedCache then seedCache = FKP.ExpandSeed({}) end
		keysList = seedCache
	else
		keysList = db.keys
		if FKP.ScrubBlockedKeys then FKP.ScrubBlockedKeys(keysList) end
	end
	RebuildKeySet()
	return keysList
end

function FKP.GetKeys()
	return SyncKeysListFromDb()
end

function FKP.KeyCount()
	return #FKP.GetKeys()
end

function FKP.EnsureMutableKeys()
	if not plugin or not plugin.db then return keysList end
	local db = plugin.db
	if db.keys == nil then
		if not seedCache then seedCache = FKP.ExpandSeed({}) end
		db.keys = CopyList(seedCache)
	end
	keysList = db.keys
	RebuildKeySet()
	return keysList
end

function FKP.InsertKey(key)
	if not key or FKP.IsBlockedKey(key) then return nil end
	local list = FKP.EnsureMutableKeys()
	local pos = InsertKey(list, key)
	if pos then RebuildKeySet() end
	return pos
end

function FKP.RemoveKey(key)
	local list = FKP.EnsureMutableKeys()
	local pos = RemoveKey(list, key)
	if pos then RebuildKeySet() end
	return pos
end

function FKP.ClearKeys()
	if not plugin or not plugin.db then return end
	plugin.db.keys = {}
	keysList = plugin.db.keys
	RebuildKeySet()
end

function FKP.ResetKeysToDefault()
	if not plugin or not plugin.db then return end
	plugin.db.keys = nil
	seedCache = FKP.ExpandSeed({})
	keysList = seedCache
	RebuildKeySet()
end

function FKP.ModifierCombos()
	EnsureModifierCombos()
	return modifierCombos
end

---------------------------------------------------------------------------
-- Secure button pool
---------------------------------------------------------------------------
local function ReleaseAllButtons()
	for key, btn in pairs(buttonByKey) do
		btn._fkpInUse = false
		btn._fkpKey = nil
		buttonByKey[key] = nil
	end
end

local function AcquireButton(key)
	local existing = buttonByKey[key]
	if existing then return existing end
	for _, btn in ipairs(buttonPool) do
		if not btn._fkpInUse then
			btn._fkpInUse = true
			btn._fkpKey = key
			buttonByKey[key] = btn
			return btn
		end
	end
	nextBtnId = nextBtnId + 1
	local name = "MLO_FKP_Btn" .. nextBtnId
	local btn = CreateFrame("Button", name, nil, "SecureActionButtonTemplate")
	btn:RegisterForClicks("AnyDown")
	if SecureHandlerSetFrameRef and VehicleMenuBar and BonusActionBarFrame and MultiCastSummonSpellButton then
		SecureHandlerSetFrameRef(btn, "VehicleMenuBar", VehicleMenuBar)
		SecureHandlerSetFrameRef(btn, "BonusActionBarFrame", BonusActionBarFrame)
		SecureHandlerSetFrameRef(btn, "MultiCastSummonSpellButton", MultiCastSummonSpellButton)
		SecureHandlerExecute(btn, [[
			VehicleMenuBar = self:GetFrameRef("VehicleMenuBar");
			BonusActionBarFrame = self:GetFrameRef("BonusActionBarFrame");
			MultiCastSummonSpellButton = self:GetFrameRef("MultiCastSummonSpellButton");
		]])
	end
	-- Insecure PostClick: show the same PUSHED flash ActionButtonDown would.
	btn:HookScript("PostClick", FlashFromBindButton)
	btn._fkpInUse = true
	btn._fkpKey = key
	buttonPool[#buttonPool + 1] = btn
	buttonByKey[key] = btn
	return btn
end

local function isSecureButton(x)
	return not not (
		type(x) == "table"
		and type(x.IsObjectType) == "function"
		and issecurevariable(x, "IsObjectType")
		and x:IsObjectType("Button")
		and select(2, x:IsProtected())
	)
end

local function accelerateKey(key, command)
	local mouseButton, harmButton, helpButton
	local mouseType, harmType, helpType
	local clickButtonName, clickButton

	for _, template in ipairs(templates) do
		if stringmatch(command, template.command) then
			if not template.attributes then return end

			clickButtonName, mouseButton = stringmatch(command, "^CLICK (.+):([^:]+)$")
			if clickButtonName then
				clickButton = _G[clickButtonName]
				if not isSecureButton(clickButton) or clickButton:GetAttribute("", "downbutton", mouseButton) then
					return
				end
				harmButton = SecureButton_GetModifiedAttribute(clickButton, "harmbutton", mouseButton)
				helpButton = SecureButton_GetModifiedAttribute(clickButton, "helpbutton", mouseButton)
				mouseType = SecureButton_GetModifiedAttribute(clickButton, "type", mouseButton)
				harmType = SecureButton_GetModifiedAttribute(clickButton, "type", harmButton)
				helpType = SecureButton_GetModifiedAttribute(clickButton, "type", helpButton)
				if (mouseType and not allowedTypeAttributes[mouseType])
					or (harmType and not allowedTypeAttributes[harmType])
					or (helpType and not allowedTypeAttributes[helpType]) then
					return
				end
			else
				mouseButton = "LeftButton"
			end

			local bindButton = AcquireButton(key)
			if SecureHandlerUnwrapScript then
				SecureHandlerUnwrapScript(bindButton, "OnClick")
			end

			for _, attribute in ipairs(template.attributes) do
				local attributeName = attribute[1]
				local attributeValue = stringgsub(command, template.command, attribute[2], 1)

				if attributeName == "clickbutton" then
					bindButton:SetAttribute(attributeName, _G[attributeValue])
				elseif attributeName == "actionbutton" then
					SecureHandlerWrapScript(bindButton, "OnClick", bindButton,
						[[
							local clickMacro = "/click ActionButton]] .. attributeValue .. [[";
							if (VehicleMenuBar:IsProtected() and VehicleMenuBar:IsShown() and ]] .. tostring(tonumber(attributeValue) <= VEHICLE_MAX) .. [[) then
								clickMacro = "/click VehicleMenuBarActionButton]] .. attributeValue .. [[";
							elseif (BonusActionBarFrame:IsProtected() and BonusActionBarFrame:IsShown()) then
								clickMacro = "/click BonusActionButton]] .. attributeValue .. [[";
							end
							self:SetAttribute("macrotext", clickMacro);
						]]
					)
				elseif attributeName == "multicastsummon" then
					SecureHandlerWrapScript(bindButton, "OnClick", bindButton,
						[[
							lastID = MultiCastSummonSpellButton:GetID();
							MultiCastSummonSpellButton:SetID(]] .. attributeValue .. [[);
						]],
						[[
							MultiCastSummonSpellButton:SetID(lastID);
						]]
					)
					bindButton:SetAttribute("clickbutton", MultiCastSummonSpellButton)
				else
					bindButton:SetAttribute(attributeName, attributeValue)
				end
			end

			applyHooks = false
			SetOverrideBindingClick(overrideFrame, true, key, bindButton:GetName(), mouseButton)
			applyHooks = true
			return
		end
	end
end

---------------------------------------------------------------------------
-- Refresh overrides
---------------------------------------------------------------------------
local function updateBindings()
	if InCombatLockdown() then
		dirty = true
		return
	end
	dirty = false

	applyHooks = false
	ClearOverrideBindings(overrideFrame)
	applyHooks = true
	ReleaseAllButtons()

	if not running then return end

	SyncKeysListFromDb()
	for _, key in ipairs(keysList) do
		if not FKP.IsBlockedKey(key) then
			local command = GetBindingAction(key, true)
			if command and command ~= "" then
				accelerateKey(key, command)
			end
		end
	end
end

function FKP.UpdateBindings()
	updateBindings()
end

---------------------------------------------------------------------------
-- Override hooks (installed once; early-out when disabled)
---------------------------------------------------------------------------
local function setOverrideBindingHook(_, _, overrideKey)
	if not applyHooks or not running or InCombatLockdown() then return end
	if not keySet[overrideKey] then return end

	applyHooks = false
	SetOverrideBinding(overrideFrame, false, overrideKey, nil)
	applyHooks = true
	local command = GetBindingAction(overrideKey, true)
	if command and command ~= "" then
		accelerateKey(overrideKey, command)
	end
end

local function clearOverrideBindingsHook()
	if not applyHooks or not running then return end
	updateBindings()
end

local function InstallHooks()
	if hooksInstalled then return end
	hooksInstalled = true
	hooksecurefunc("SetOverrideBinding", setOverrideBindingHook)
	hooksecurefunc("SetOverrideBindingSpell", setOverrideBindingHook)
	hooksecurefunc("SetOverrideBindingClick", setOverrideBindingHook)
	hooksecurefunc("SetOverrideBindingItem", setOverrideBindingHook)
	hooksecurefunc("SetOverrideBindingMacro", setOverrideBindingHook)
	hooksecurefunc("ClearOverrideBindings", clearOverrideBindingsHook)
	-- Keep Blizzard keybind UI from scanning our CLICK overrides as "now unbound"
	hooksecurefunc("ShowUIPanel", function()
		if KeyBindingFrame then KeyBindingFrame.mode = nil end
	end)
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------
local function OnEvent(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		if not dirty then
			overrideFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
			return
		end
		if running then
			updateBindings()
		else
			dirty = false
			if not InCombatLockdown() then
				applyHooks = false
				ClearOverrideBindings(overrideFrame)
				applyHooks = true
				ReleaseAllButtons()
			end
		end
		if not running then
			overrideFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
		end
	elseif event == "UPDATE_BINDINGS" then
		updateBindings()
	end
end

function FKP.Bind(P)
	plugin = P
	SyncKeysListFromDb()
end

function FKP.Enable()
	InstallHooks()
	running = true
	overrideFrame:SetScript("OnEvent", OnEvent)
	overrideFrame:RegisterEvent("UPDATE_BINDINGS")
	overrideFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
	updateBindings()
end

function FKP.Disable()
	running = false
	overrideFrame:UnregisterEvent("UPDATE_BINDINGS")
	if not InCombatLockdown() then
		dirty = false
		overrideFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
		applyHooks = false
		ClearOverrideBindings(overrideFrame)
		applyHooks = true
		ReleaseAllButtons()
	else
		-- Clear after combat; keep PLAYER_REGEN_ENABLED until then
		dirty = true
		overrideFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
	end
end

function FKP.IsRunning()
	return running
end

-- Base key token after stripping ALT-/CTRL-/SHIFT- prefixes (key may be "-").
function FKP.BaseKey(binding)
	if type(binding) ~= "string" then return nil end
	local rest = binding
	while true do
		local rem = stringmatch(rest, "^ALT%-(.+)$")
			or stringmatch(rest, "^CTRL%-(.+)$")
			or stringmatch(rest, "^SHIFT%-(.+)$")
		if rem then rest = rem else break end
	end
	return rest
end

-- Left/right click, Print Screen, and Escape are never accelerated (capture + insert blocked).
-- Escape does not usefully drive action binds and would steal cancel / menu behavior.
local BLOCKED_BASE = {
	BUTTON1 = true,
	BUTTON2 = true,
	PRINTSCREEN = true,
	ESCAPE = true,
}

function FKP.IsBlockedKey(binding)
	local base = FKP.BaseKey(binding)
	return base and BLOCKED_BASE[base] and true or false
end

function FKP.ScrubBlockedKeys(list)
	if type(list) ~= "table" then return false end
	local removed = false
	for i = #list, 1, -1 do
		if FKP.IsBlockedKey(list[i]) then
			tremove(list, i)
			removed = true
		end
	end
	return removed
end

-- Split "ALT-CTRL-A" into { "ALT", "CTRL", "A" } (base key may be "-").
function FKP.SplitBinding(binding)
	local parts = {}
	local rest = binding
	while true do
		local mod, rem = stringmatch(rest, "^(ALT)%-(.+)$")
		if not mod then mod, rem = stringmatch(rest, "^(CTRL)%-(.+)$") end
		if not mod then mod, rem = stringmatch(rest, "^(SHIFT)%-(.+)$") end
		if mod then
			parts[#parts + 1] = mod
			rest = rem
		else
			break
		end
	end
	parts[#parts + 1] = rest
	return parts
end

-- Normalize a raw OnKeyDown / OnClick button name into a binding key token.
function FKP.NormalizeCaptureKey(key)
	if not key or key == "UNKNOWN"
		or key == "LSHIFT" or key == "RSHIFT"
		or key == "LCTRL" or key == "RCTRL"
		or key == "LALT" or key == "RALT"
		or key == "PRINTSCREEN" then
		return nil
	end
	if key == "LeftButton" or key == "BUTTON1" then
		return nil
	elseif key == "RightButton" or key == "BUTTON2" then
		return nil
	elseif key == "MiddleButton" then
		key = "BUTTON3"
	else
		key = stringgsub(key, "^Button(%d+)$", "BUTTON%1")
	end
	if BLOCKED_BASE[key] then return nil end
	return key
end
