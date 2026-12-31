-- MLO Extra Settings - System (graphics, loot, plates, destroy)
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ES = ns.ExtraSettings
local Timers = ns.Timers

local M = {}
ES.RegisterModule("System", M)

local lootTicker
local lootMute = false
local lootMuteUntil = 0
local lootMuteHooked = false
local lootTried = {}
local origErrOnEvent
local viewport
local hooksReady = false
local savedCVars = {} -- key -> value before we changed it
local platesSaved
local LOOT_MUTE_GRACE = 1

local function P() return ES.Plugin() end

local function Now()
	if type(GetTime) == "function" then return GetTime() end
	return 0
end

local function LootMuteActive()
	if lootMute then return true end
	return lootMuteUntil > 0 and Now() < lootMuteUntil
end

local function StopLoot()
	if lootTicker then lootTicker:Cancel(); lootTicker = nil end
	if lootMute then
		lootMute = false
		lootMuteUntil = Now() + LOOT_MUTE_GRACE
	end
end

local function IsAlreadyLooted(msg)
	if type(msg) ~= "string" or msg == "" then return false end
	if ERR_LOOT_GONE and msg == ERR_LOOT_GONE then return true end
	if ERR_LOOT_DIDNT_KILL and msg == ERR_LOOT_DIDNT_KILL then return true end
	local low = string.lower(msg)
	return string.find(low, "already looted", 1, true) ~= nil
end

local function ShouldHideLootError(event, msg)
	if not LootMuteActive() then return false end
	if event and event ~= "UI_ERROR_MESSAGE" and event ~= "UI_INFO_MESSAGE" then return false end
	return IsAlreadyLooted(msg)
end

-- 3.3.5 shows these through UIErrorsFrame OnEvent. Replacing AddMessage alone
-- does not catch that path, and the error can arrive after the loot window closes.
local function HookLootMute()
	if lootMuteHooked or not UIErrorsFrame then return end
	lootMuteHooked = true
	if UIErrorsFrame.GetScript then
		origErrOnEvent = UIErrorsFrame:GetScript("OnEvent")
	end
	if UIErrorsFrame.SetScript then
		UIErrorsFrame:SetScript("OnEvent", function(self, event, msg, ...)
			if ShouldHideLootError(event, msg) then return end
			if origErrOnEvent then
				return origErrOnEvent(self, event, msg, ...)
			end
			if type(self.AddMessage) == "function" and type(msg) == "string" then
				if event == "UI_INFO_MESSAGE" then
					self:AddMessage(msg, 1, 1, 0)
				else
					self:AddMessage(msg, 1, 0.1, 0.1)
				end
			end
		end)
	end
	if type(UIErrorsFrame.AddMessage) == "function" then
		local origAdd = UIErrorsFrame.AddMessage
		UIErrorsFrame.AddMessage = function(self, msg, ...)
			if LootMuteActive() and IsAlreadyLooted(msg) then return end
			return origAdd(self, msg, ...)
		end
	end
end

local function SlotHasLoot(index)
	if type(GetLootSlotType) == "function" then
		local slotType = GetLootSlotType(index)
		if slotType == LOOT_SLOT_MONEY or slotType == 2 then return true end
	end
	if type(GetLootSlotInfo) ~= "function" then return true end
	local _, name, quantity = GetLootSlotInfo(index)
	if type(name) ~= "string" or name == "" then return false end
	if quantity ~= nil and (tonumber(quantity) or 0) <= 0 then return false end
	return true
end

local function RememberCVar(name)
	if savedCVars[name] == nil then
		savedCVars[name] = GetCVar(name)
	end
end

local function RestoreCVar(name)
	local v = savedCVars[name]
	if v ~= nil then
		SetCVar(name, v)
		savedCVars[name] = nil
	end
end

local function ApplyCVars()
	if not ES.IsRunning() then
		RestoreCVar("ffxGlow")
		RestoreCVar("ffxDeath")
		RestoreCVar("ffxNetherWorld")
		RestoreCVar("weatherDensity")
		RestoreCVar("cameraDistanceMaxFactor")
		RestoreCVar("Sound_EnableEmoteSounds")
		return
	end

	if ES.Get("NoScreenGlow") then
		RememberCVar("ffxGlow")
		SetCVar("ffxGlow", "0")
	else
		RestoreCVar("ffxGlow")
	end

	if ES.Get("NoScreenEffects") then
		RememberCVar("ffxDeath")
		RememberCVar("ffxNetherWorld")
		SetCVar("ffxDeath", "0")
		SetCVar("ffxNetherWorld", "0")
	else
		RestoreCVar("ffxDeath")
		RestoreCVar("ffxNetherWorld")
	end

	if ES.Get("SetWeatherDensity") then
		RememberCVar("weatherDensity")
		SetCVar("weatherDensity", tostring(tonumber(ES.Get("WeatherLevel")) or 3))
	else
		RestoreCVar("weatherDensity")
	end

	-- 3.3.5a: cameraDistanceMaxFactor
	if ES.Get("MaxCameraZoom") then
		RememberCVar("cameraDistanceMaxFactor")
		SetCVar("cameraDistanceMaxFactor", "4")
	else
		RestoreCVar("cameraDistanceMaxFactor")
	end

	if ES.Get("NoRestedEmotes") then
		RememberCVar("Sound_EnableEmoteSounds")
		SetCVar("Sound_EnableEmoteSounds", "0")
	else
		RestoreCVar("Sound_EnableEmoteSounds")
	end
end

local function ApplyViewport()
	if not ES.IsRunning() or not ES.Get("ViewPortEnable") then
		if viewport then viewport:Hide() end
		if WorldFrame then
			WorldFrame:ClearAllPoints()
			WorldFrame:SetAllPoints(UIParent)
		end
		return
	end
	if not viewport then
		viewport = CreateFrame("Frame", "MLOESViewport", UIParent)
		viewport:SetFrameStrata("BACKGROUND")
		viewport.top = viewport:CreateTexture(nil, "BACKGROUND")
		viewport.top:SetTexture(0, 0, 0, 1)
		viewport.bottom = viewport:CreateTexture(nil, "BACKGROUND")
		viewport.bottom:SetTexture(0, 0, 0, 1)
	end
	local top = tonumber(ES.Get("ViewPortTop")) or 0
	local bottom = tonumber(ES.Get("ViewPortBottom")) or 0
	WorldFrame:ClearAllPoints()
	WorldFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -top)
	WorldFrame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, bottom)
	viewport.top:ClearAllPoints()
	viewport.top:SetPoint("TOPLEFT", UIParent, "TOPLEFT")
	viewport.top:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT")
	viewport.top:SetHeight(math.max(top, 0.1))
	viewport.bottom:ClearAllPoints()
	viewport.bottom:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT")
	viewport.bottom:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT")
	viewport.bottom:SetHeight(math.max(bottom, 0.1))
	viewport:Show()
end

local function OnLootOpened()
	if not ES.Get("FasterLooting") then return end
	StopLoot()
	HookLootMute()
	lootMute = true
	lootMuteUntil = 0
	wipe(lootTried)
	local plug = P()
	local n = 0
	lootTicker = Timers.New(plug, 0, function(t)
		n = n + 1
		if n > 50 or not LootFrame or not LootFrame:IsShown() then
			t:Cancel(); lootTicker = nil
			StopLoot()
			return
		end
		local i
		for i = GetNumLootItems(), 1, -1 do
			-- Slot info can stay filled until the server ack, so retrying LootSlot
			-- is what prints "Already looted".
			if not lootTried[i] and SlotHasLoot(i) then
				lootTried[i] = true
				LootSlot(i)
			end
		end
	end, 0.05)
end

local function OnLootClosed()
	StopLoot()
end

local function OnRegenDisabled()
	if not ES.Get("CombatPlates") then return end
	if platesSaved == nil then
		platesSaved = GetCVar("nameplateShowEnemies")
	end
	SetCVar("nameplateShowEnemies", 1)
end

local function OnRegenEnabled()
	if not ES.Get("CombatPlates") then return end
	SetCVar("nameplateShowEnemies", 0)
end

local function RestoreCombatPlates()
	if platesSaved ~= nil then
		SetCVar("nameplateShowEnemies", platesSaved)
		platesSaved = nil
	end
end

local function SetupHooks()
	if hooksReady then return end
	hooksReady = true
	hooksecurefunc("StaticPopup_Show", function(which)
		if not ES.IsRunning() or not ES.Get("EasyItemDestroy") then return end
		if which == "DELETE_GOOD_ITEM" or which == "DELETE_ITEM" then
			local i
			for i = 1, STATICPOPUP_NUMDIALOGS do
				local f = _G["StaticPopup" .. i]
				if f and f:IsShown() and f.which == which and f.editBox then
					f.editBox:SetText(DELETE_ITEM_CONFIRM_STRING or "DELETE")
				end
			end
		end
	end)
end

function M:Apply()
	ApplyCVars()
	ApplyViewport()
	SetupHooks()
	if ES.IsRunning() and ES.Get("CombatPlates") then
		if not InCombatLockdown() then
			if platesSaved == nil then platesSaved = GetCVar("nameplateShowEnemies") end
			SetCVar("nameplateShowEnemies", 0)
		end
	else
		RestoreCombatPlates()
	end
end

function M:Refresh(key)
	if not key or key == "NoScreenGlow" or key == "NoScreenEffects" or key == "SetWeatherDensity"
		or key == "WeatherLevel" or key == "MaxCameraZoom" or key == "NoRestedEmotes" then
		ApplyCVars()
	end
	if not key or key == "ViewPortEnable" or key == "ViewPortTop" or key == "ViewPortBottom" then
		ApplyViewport()
	end
	if key == "CombatPlates" then
		if not ES.Get("CombatPlates") then
			RestoreCombatPlates()
		elseif not InCombatLockdown() then
			if platesSaved == nil then platesSaved = GetCVar("nameplateShowEnemies") end
			SetCVar("nameplateShowEnemies", 0)
		end
	end
end

function M:Enable()
	self:Apply()
end

function M:Disable()
	StopLoot()
	ApplyCVars()
	ApplyViewport()
	RestoreCombatPlates()
end

local function ReapplyWorldSettings()
	if not ES.IsRunning() then return end
	ApplyCVars()
	ApplyViewport()
end

function M.RegisterEvents(plug)
	plug:RegisterEvent("LOOT_OPENED", OnLootOpened)
	plug:RegisterEvent("LOOT_CLOSED", OnLootClosed)
	plug:RegisterEvent("PLAYER_REGEN_DISABLED", OnRegenDisabled)
	plug:RegisterEvent("PLAYER_REGEN_ENABLED", OnRegenEnabled)
	-- Login can apply CVars before the world camera/weather is ready; re-apply
	-- when the player is actually in the world, then once more after settle.
	plug:RegisterEvent("PLAYER_LOGIN", ReapplyWorldSettings)
	plug:RegisterEvent("PLAYER_ENTERING_WORLD", function()
		ReapplyWorldSettings()
		if plug and plug.After then
			plug:After(0.5, ReapplyWorldSettings)
			plug:After(2, ReapplyWorldSettings)
		end
	end)
end

if MovieFrame then
	MovieFrame:HookScript("OnKeyDown", function(self, key)
		if not ES.IsRunning() or not ES.Get("FasterMovieSkip") then return end
		if key == "ESCAPE" and self:IsShown() then
			MovieFrame_StopMovie(self)
		end
	end)
end

if M.RegisterEvents then ES.AddEventRegistrar(M.RegisterEvents) end
