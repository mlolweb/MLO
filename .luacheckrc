-- WoW 3.3.5a (build 12340, Interface 30300, Lua 5.1).
-- Later-client APIs are omitted on purpose: using them must fail luacheck.
std = "lua51"
max_line_length = false
codes = true

exclude_files = {
   "**/libs/**",
   "dev/**",
}

-- Addon-defined globals. Named frames use the MLO prefix; bindings use
-- BINDING_NAME_*. Those names vary, so they are allowed by pattern below.
globals = {
   "MLO",
   "MLODB",
   "BINDING_HEADER_MLO",
}

ignore = {
   "111/MLO.*",
   "112/MLO.*",
   "113/MLO.*",
   "111/BINDING_NAME_.*",
   "112/BINDING_NAME_.*",
   "113/BINDING_NAME_.*",
}

local list = {
   -- Event dispatcher globals (removed from later clients).
   "this", "event",
   "arg1", "arg2", "arg3", "arg4", "arg5", "arg6", "arg7", "arg8", "arg9",

   -- Base helpers WoW adds on top of Lua 5.1.
   "format", "gmatch", "gsub", "strbyte", "strchar", "strfind", "strlen",
   "strlower", "strmatch", "strrep", "strrev", "strsub", "strupper",
   "strtrim", "strsplit", "strjoin", "strconcat",
   "tinsert", "tremove", "wipe", "getn", "foreach", "foreachi", "CopyTable",
   "getglobal", "setglobal", "geterrorhandler", "seterrorhandler",
   "debugstack", "message", "Round",
   "date", "time", "difftime", "bit",

   -- Frames and general UI.
   "CreateFrame", "CreateFont", "EnumerateFrames", "GetFramesRegisteredForEvent",
   "UIParent", "WorldFrame",
   "GetScreenWidth", "GetScreenHeight", "GetFramerate",
   "GetMouseFocus", "MouseIsOver", "IsMouseButtonDown",
   "IsModifierKeyDown", "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown",
   "ShowUIPanel", "HideUIPanel", "CloseAllWindows", "CloseMenus",
   "GetCursorPosition", "GetCursorInfo", "SetCursor", "ResetCursor",
   "GameFontNormal", "GameFontHighlight", "GameFontDisable",
   "GameFontNormalSmall", "GameFontHighlightSmall", "GameFontDisableSmall",
   "GameFontNormalLarge", "GameFontHighlightLarge",
   "NumberFontNormal", "NumberFontNormalLarge", "NumberFontNormalSmall",
   "ChatFontNormal", "GameTooltipHeader", "GameTooltipText", "GameTooltipTextSmall",
   "NORMAL_FONT_COLOR", "HIGHLIGHT_FONT_COLOR", "RED_FONT_COLOR",
   "GREEN_FONT_COLOR", "GRAY_FONT_COLOR", "YELLOW_FONT_COLOR",
   "WHITE_FONT_COLOR", "ORANGE_FONT_COLOR", "FONT_COLOR_CODE_CLOSE",
   "ITEM_QUALITY_COLORS",

   -- Tooltips, minimap, chat, slash commands, color picker.
   "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
   "GameTooltip_SetDefaultAnchor",
   "Minimap", "MinimapCluster", "GameTimeFrame",
   "DEFAULT_CHAT_FRAME", "UIErrorsFrame",
   "SendChatMessage", "ChatFrame_AddMessageEventFilter", "ChatFrame_RemoveMessageEventFilter",
   "OpacitySliderFrame", "ColorPickerOkayButton", "ColorPickerCancelButton",
   "PlaySound", "PlaySoundFile",

   -- Dropdowns, scroll frames, popups, options.
   "UIDropDownMenu_Initialize", "UIDropDownMenu_CreateInfo", "UIDropDownMenu_AddButton",
   "UIDropDownMenu_SetSelectedID", "UIDropDownMenu_SetSelectedValue",
   "UIDropDownMenu_SetSelectedName", "UIDropDownMenu_GetSelectedID",
   "UIDropDownMenu_GetSelectedValue", "UIDropDownMenu_SetText",
   "UIDropDownMenu_SetWidth", "UIDropDownMenu_JustifyText",
   "UIDropDownMenu_EnableDropDown", "UIDropDownMenu_DisableDropDown",
   "ToggleDropDownMenu", "CloseDropDownMenus", "EasyMenu",
   "UIDROPDOWNMENU_OPEN_MENU", "UIDROPDOWNMENU_MENU_LEVEL",
   "UIDROPDOWNMENU_MENU_VALUE", "UIDROPDOWNMENU_INIT_MENU",
   "FauxScrollFrame_Update", "FauxScrollFrame_GetOffset",
   "FauxScrollFrame_SetOffset", "FauxScrollFrame_OnVerticalScroll",
   "HybridScrollFrame_CreateButtons", "HybridScrollFrame_Update",
   "HybridScrollFrame_GetOffset", "HybridScrollFrame_SetOffset",
   "HybridScrollFrame_OnValueChanged", "HybridScrollFrame_OnMouseWheel",
   "StaticPopup_Show", "StaticPopup_Hide", "StaticPopup_Visible",
   "InterfaceOptions_AddCategory", "InterfaceOptionsFrame_OpenToCategory",
   "PanelTemplates_SetNumTabs", "PanelTemplates_SetTab",
   "PanelTemplates_GetSelectedTab", "PanelTemplates_Tab_OnClick",

   -- Secure handlers and cooldown display.
   "hooksecurefunc", "securecall", "issecure", "issecurevariable", "forceinsecure",
   "InCombatLockdown",
   "GetTime", "GetGameTime", "debugprofilestop",
   "CooldownFrame_SetTimer",

   -- Items, bags, inventory, paperdoll.
   "GetItemInfo", "GetItemCooldown", "GetItemCount", "GetItemQualityColor",
   "GetItemSpell", "GetItemGem", "IsEquippedItem", "IsEquippableItem", "IsUsableItem",
   "GetInventoryItemLink", "GetInventoryItemID", "GetInventoryItemCooldown",
   "GetInventoryItemTexture", "GetInventoryItemQuality", "GetInventoryItemDurability",
   "GetInventoryItemBroken", "GetInventorySlotInfo",
   "GetContainerNumSlots", "GetContainerItemInfo", "GetContainerItemLink",
   "GetContainerItemCooldown", "GetContainerNumFreeSlots",
   "NUM_BAG_SLOTS", "NUM_BANKBAGSLOTS",
   "BACKPACK_CONTAINER", "BANK_CONTAINER", "KEYRING_CONTAINER",
   "PaperDollItemSlotButton_Update", "PaperDollItemSlotButton_OnLoad",
   "PaperDollItemSlotButton_OnEnter",
   "PaperDollFrame", "CharacterFrame", "BankFrame",

   -- Actions, macros, spells, auras.
   "GetActionInfo", "GetActionCooldown", "GetActionTexture", "GetActionText",
   "GetActionCount", "HasAction", "IsUsableAction", "IsCurrentAction",
   "IsAutoRepeatAction", "IsConsumableAction", "IsAttackAction",
   "IsEquippedAction", "IsStackableAction", "IsActionInRange", "UseAction",
   "GetActionBarPage", "ChangeActionBarPage", "GetBonusBarOffset",
   "NUM_ACTIONBAR_BUTTONS", "NUM_MULTIBAR_BUTTONS", "NUM_ACTIONBAR_PAGES",
   "ActionButton_Update", "ActionButton_UpdateCooldown", "ActionButton_UpdateState",
   "ActionButton_UpdateUsable", "ActionButton_GetPagedID", "ActionButton_CalculateAction",
   "ActionButton_ShowGrid", "ActionButton_HideGrid",
   "GetMacroBody", "GetMacroInfo", "GetMacroIndexByName", "GetNumMacros",
   "GetMacroIconInfo", "GetMacroItemIconInfo", "CreateMacro", "EditMacro",
   "DeleteMacro", "PickupMacro",
   "GetSpellInfo", "GetSpellCooldown", "GetSpellTexture", "GetSpellLink",
   "GetSpellName", "GetSpellBookItemName", "GetSpellBookItemInfo",
   "GetSpellTabInfo", "GetNumSpellTabs", "BOOKTYPE_SPELL", "BOOKTYPE_PET",
   "IsUsableSpell", "IsSpellInRange", "IsPassiveSpell",
   "UnitAura", "UnitBuff", "UnitDebuff", "CancelUnitBuff",
   "GetWeaponEnchantInfo",
   "GetNumShapeshiftForms", "GetShapeshiftForm", "GetShapeshiftFormInfo",
   "GetShapeshiftFormCooldown",
   "GetTotemInfo", "GetTotemTimeLeft", "MAX_TOTEMS",
   "GetRuneCooldown", "GetRuneType",
   "GetPetActionInfo", "GetPetActionCooldown",
   "GetSpellCritChance", "GetSpellBonusDamage", "GetSpellBonusHealing",
   "GetCombatRating", "GetCombatRatingBonus", "GetCritChance", "GetRangedCritChance",
   "CR_WEAPON_SKILL", "CR_DEFENSE_SKILL", "CR_DODGE", "CR_PARRY", "CR_BLOCK",
   "CR_HIT_MELEE", "CR_HIT_RANGED", "CR_HIT_SPELL",
   "CR_CRIT_MELEE", "CR_CRIT_RANGED", "CR_CRIT_SPELL",
   "CR_HASTE_MELEE", "CR_HASTE_RANGED", "CR_HASTE_SPELL",
   "CR_EXPERTISE", "CR_ARMOR_PENETRATION",
   "SCHOOL_MASK_NONE", "SCHOOL_MASK_PHYSICAL", "SCHOOL_MASK_HOLY",
   "SCHOOL_MASK_FIRE", "SCHOOL_MASK_NATURE", "SCHOOL_MASK_FROST",
   "SCHOOL_MASK_SHADOW", "SCHOOL_MASK_ARCANE",

   -- Combat log (global args plus flag constants; no later helper).
   "CombatLog_Object_IsA",
   "COMBATLOG_OBJECT_AFFILIATION_MINE", "COMBATLOG_OBJECT_AFFILIATION_PARTY",
   "COMBATLOG_OBJECT_AFFILIATION_RAID", "COMBATLOG_OBJECT_AFFILIATION_OUTSIDER",
   "COMBATLOG_OBJECT_AFFILIATION_MASK",
   "COMBATLOG_OBJECT_REACTION_FRIENDLY", "COMBATLOG_OBJECT_REACTION_NEUTRAL",
   "COMBATLOG_OBJECT_REACTION_HOSTILE", "COMBATLOG_OBJECT_REACTION_MASK",
   "COMBATLOG_OBJECT_CONTROL_PLAYER", "COMBATLOG_OBJECT_CONTROL_NPC",
   "COMBATLOG_OBJECT_CONTROL_MASK",
   "COMBATLOG_OBJECT_TYPE_PLAYER", "COMBATLOG_OBJECT_TYPE_NPC",
   "COMBATLOG_OBJECT_TYPE_PET", "COMBATLOG_OBJECT_TYPE_GUARDIAN",
   "COMBATLOG_OBJECT_TYPE_OBJECT", "COMBATLOG_OBJECT_TYPE_MASK",
   "COMBATLOG_OBJECT_TARGET", "COMBATLOG_OBJECT_FOCUS",
   "COMBATLOG_OBJECT_MAINTANK", "COMBATLOG_OBJECT_MAINASSIST",
   "COMBATLOG_OBJECT_NONE",
   "COMBATLOG_OBJECT_RAIDTARGET1", "COMBATLOG_OBJECT_RAIDTARGET2",
   "COMBATLOG_OBJECT_RAIDTARGET3", "COMBATLOG_OBJECT_RAIDTARGET4",
   "COMBATLOG_OBJECT_RAIDTARGET5", "COMBATLOG_OBJECT_RAIDTARGET6",
   "COMBATLOG_OBJECT_RAIDTARGET7", "COMBATLOG_OBJECT_RAIDTARGET8",
   "COMBATLOG_OBJECT_RAIDTARGET_MASK", "COMBATLOG_OBJECT_SPECIAL_MASK",

   -- Units, group, zone.
   "UnitName", "GetUnitName", "UnitGUID", "UnitClass", "UnitLevel", "UnitRace",
   "UnitSex", "UnitFactionGroup", "UnitExists", "UnitIsPlayer", "UnitIsUnit",
   "UnitIsDead", "UnitIsGhost", "UnitIsDeadOrGhost", "UnitPlayerControlled",
   "UnitIsFriend", "UnitIsEnemy", "UnitCanAttack", "UnitIsConnected",
   "UnitOnTaxi", "UnitAffectingCombat", "UnitIsVisible", "UnitClassification",
   "UnitCreatureType", "UnitReaction", "UnitInParty", "UnitInRaid",
   "UnitIsPartyLeader", "UnitIsRaidOfficer", "UnitPlayerOrPetInParty",
   "UnitPlayerOrPetInRaid", "UnitCastingInfo", "UnitChannelInfo",
   "UnitHealth", "UnitHealthMax", "UnitPower", "UnitPowerMax", "UnitPowerType",
   "UnitMana", "UnitManaMax", "UnitThreatSituation", "UnitDetailedThreatSituation",
   "CheckInteractDistance", "GetComboPoints",
   "RAID_CLASS_COLORS", "CLASS_ICON_TCOORDS",
   "LOCALIZED_CLASS_NAMES_MALE", "LOCALIZED_CLASS_NAMES_FEMALE",
   "GetRealmName", "GetNumPartyMembers", "GetNumRaidMembers", "GetRaidRosterInfo",
   "IsPartyLeader", "IsRaidLeader", "IsRaidOfficer", "GetPartyLeaderIndex",
   "GetGuildInfo",
   "IsInInstance", "GetInstanceInfo", "GetRealZoneText", "GetZoneText",
   "GetSubZoneText", "GetMinimapZoneText", "GetZonePVPInfo",
   "GetCurrentMapAreaID", "GetCurrentMapContinent", "GetCurrentMapZone",
   "GetMapInfo", "GetPlayerMapPosition", "SetMapToCurrentZone",
   "GetBindLocation", "IsResting", "IsMounted", "IsFlying", "IsSwimming", "IsFalling",
   "IsStealthed", "IsIndoors", "IsOutdoors", "IsFlyableArea",

   -- Talents and glyphs (dual spec is talent groups, not specializations).
   "GetActiveTalentGroup", "GetNumTalentGroups", "GetTalentInfo",
   "GetNumTalentTabs", "GetTalentTabInfo", "GetNumTalents",
   "GetGlyphSocketInfo", "GetGlyphLink",

   -- Addons, bindings, client info.
   "LibStub",
   "GetAddOnMetadata", "IsAddOnLoaded", "GetAddOnInfo", "GetNumAddOns",
   "LoadAddOn", "GetAddOnDependencies", "IsAddOnLoadOnDemand",
   "EnableAddOn", "DisableAddOn",
   "GetBinding", "GetBindingKey", "GetBindingAction", "GetNumBindings",
   "SetBinding", "SetBindingClick", "SetBindingSpell", "SetBindingItem",
   "SetBindingMacro", "SaveBindings", "LoadBindings",
   "GetLocale", "GetBuildInfo", "GetCVar", "SetCVar", "GetCVarBool", "GetCVarDefault",
   "SendAddonMessage",
   "GetMoney", "GetNetStats",

   -- Default unit and action-bar frames.
   "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame",
   "BuffFrame", "TemporaryEnchantFrame",
   "MainMenuBar", "BonusActionBarFrame", "ShapeshiftBarFrame", "PossessBarFrame",
   "PetActionBarFrame",
   "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
   "MainMenuBarBackpackButton",

   -- Optional bar / cooldown addons. Read when present; this addon does not define them.
   "Bartender4", "Dominos", "ElvUI", "Tukui", "OmniCC",
}

local function add_numbered(prefix, count)
   for i = 1, count do
      list[#list + 1] = prefix .. i
   end
end

add_numbered("ActionButton", 12)
add_numbered("BonusActionButton", 12)
add_numbered("MultiBarBottomLeftButton", 12)
add_numbered("MultiBarBottomRightButton", 12)
add_numbered("MultiBarRightButton", 12)
add_numbered("MultiBarLeftButton", 12)
add_numbered("PetActionButton", 10)
add_numbered("StanceButton", 10)
add_numbered("PossessButton", 2)
add_numbered("PartyMemberFrame", 4)
add_numbered("ChatFrame", 10)

local character_slots = {
   "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard",
   "Wrist", "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1",
   "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged", "Ammo",
}
for _, slot in ipairs(character_slots) do
   list[#list + 1] = "Character" .. slot .. "Slot"
end
for bag = 0, 3 do
   list[#list + 1] = "CharacterBag" .. bag .. "Slot"
end

local function mutable()
   return {read_only = false, other_fields = true}
end

-- These Blizzard tables are read-only variables, but addons write keys into them.
list.SlashCmdList = mutable()
list.UISpecialFrames = mutable()
list.ColorPickerFrame = mutable()
list.StaticPopupDialogs = mutable()

read_globals = list
