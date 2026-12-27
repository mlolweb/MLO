-- MLO - ICD Tracker / Controls.lua: drag mode, chicken swap, modifier clicks
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ICD = ns.ICDTracker or {}
ns.ICDTracker = ICD
local Controls = {}
ICD.Controls = Controls

local _G = _G
local floor = math.floor
local InCombatLockdown = _G.InCombatLockdown
local IsControlKeyDown = _G.IsControlKeyDown
local IsShiftKeyDown = _G.IsShiftKeyDown
local IsAltKeyDown = _G.IsAltKeyDown
local IsModifierKeyDown = _G.IsModifierKeyDown
local EquipItemByName = _G.EquipItemByName
local PickupInventoryItem = _G.PickupInventoryItem
local PutItemInBackpack = _G.PutItemInBackpack
local PutItemInBag = _G.PutItemInBag
local GetContainerNumFreeSlots = _G.GetContainerNumFreeSlots
local GetItemInfo = _G.GetItemInfo
local UIParent = _G.UIParent
local CONTAINER_BAG_OFFSET = _G.CONTAINER_BAG_OFFSET or 19

Controls.dragUnlock = false

local function DismissDragOnly()
	if not Controls.dragUnlock then return end
	Controls.dragUnlock = false
	if ICD.Icons and ICD.Icons.ApplyDragMode then
		ICD.Icons.ApplyDragMode(false)
	end
end

local function SetDragMode(on)
	Controls.dragUnlock = on and true or false
	if ICD.Icons and ICD.Icons.ApplyDragMode then
		ICD.Icons.ApplyDragMode(Controls.dragUnlock)
	end
	local Win = ns.Window
	if Controls.dragUnlock then
		if Win and Win.SetCompactHeader then
			Win.SetCompactHeader(true, {
				mode = "drag",
				label = "Toggle drag mode",
				onToggle = function() Controls.ToggleDrag() end,
				onDismiss = DismissDragOnly,
			})
		end
	else
		if Win and Win.SetCompactHeader then
			Win.SetCompactHeader(false)
		end
		local MLO = _G.MLO
		if MLO and MLO.OpenPlugin then
			MLO:OpenPlugin("icdtracker")
		elseif Win and Win.Open then
			Win.Open("icdtracker")
		end
	end
end

function Controls.GetChickenId()
	local P = ICD.plugin
	local id = P and P.db and P.db.icons and P.db.icons.chickenId
	return tonumber(id) or ICD.DEFAULT_CHICKEN or 10725
end

function Controls.SetChickenFromLink(link)
	local P = ICD.plugin
	if not (P and P.db and P.db.icons) then return false end
	if type(link) ~= "string" or link == "" then
		P.db.icons.chickenId = ICD.DEFAULT_CHICKEN
		return true
	end
	local id = tonumber(link:match("item:(%d+)")) or tonumber(link)
	if not id then return false end
	local equipLoc = select(9, GetItemInfo(id))
	if equipLoc and equipLoc ~= "INVTYPE_TRINKET" then return false end
	P.db.icons.chickenId = id
	return true
end

local function OnDragStart(self)
	if InCombatLockdown() or not Controls.dragUnlock then return end
	self:StartMoving()
	self.isMoving = true
end

local function OnDragStop(self)
	if not self.isMoving then return end
	self:StopMovingOrSizing()
	self.isMoving = false
	local scale = self:GetEffectiveScale()
	local uiScale = UIParent:GetEffectiveScale()
	local cx, cy = self:GetCenter()
	local ux, uy = UIParent:GetCenter()
	local posX = (cx * scale - ux * uiScale) / uiScale
	local posY = (cy * scale - uy * uiScale) / uiScale
	local cfg = self:GetSlotCfg()
	if cfg then
		cfg.x = floor(posX + 0.5)
		cfg.y = floor(posY + 0.5)
	end
	if ICD.plugin and ICD.plugin.SendMessage then
		ICD.plugin:SendMessage("MLO_SettingChanged", "icdtracker", "icons", nil)
	end
	if ns.Renderer then ns.Renderer.RefreshStates() end
end

function Controls.SetupDrag(frame)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", OnDragStart)
	frame:SetScript("OnDragStop", OnDragStop)
end

function Controls.OnMouseDown(self, button)
	self = self.parent or self
	if Controls.dragUnlock then return end
	if InCombatLockdown() then
		if IsModifierKeyDown() and ICD.plugin then
			ICD.plugin:Print("Leave combat to swap items.")
		end
		return
	end
	if not self.item then return end
	local slotID = self.itemSlot or self.slotID
	local chicken = Controls.GetChickenId()
	if button == "LeftButton" then
		if IsControlKeyDown() then
			self.swapBackItemId = self.item.ID
			for i = 0, 4 do
				local free, bagType = GetContainerNumFreeSlots(i)
				if bagType == 0 and free > 0 then
					PickupInventoryItem(slotID)
					if i == 0 then PutItemInBackpack() else PutItemInBag(i + CONTAINER_BAG_OFFSET) end
					return
				end
			end
		elseif IsShiftKeyDown() then
			if slotID == 13 then
				EquipItemByName(self.item.ID, 14)
			elseif slotID == 14 then
				EquipItemByName(self.item.ID, 13)
			end
		elseif IsAltKeyDown() then
			local name = GetItemInfo(self.item.ID)
			if name then EquipItemByName(name, slotID) end
		end
	elseif button == "RightButton" and IsControlKeyDown() then
		if self.item.ID == chicken then
			if self.itemIdBeforeSwap then EquipItemByName(self.itemIdBeforeSwap, slotID) end
		else
			EquipItemByName(chicken, slotID)
		end
	end
end

function Controls.ToggleDrag()
	local P = ICD.plugin
	if InCombatLockdown() then
		if P then P:Print("Cannot toggle drag mode in combat.") end
		return
	end
	SetDragMode(not Controls.dragUnlock)
	if P then
		if Controls.dragUnlock then
			P:Print("Drag mode on — drag icons to move. Click the header button (or the title bar) when done.")
		else
			P:Print("Drag mode off — positions saved.")
		end
	end
end

function Controls.IsDragUnlock()
	return Controls.dragUnlock
end

function Controls.OnDisable()
	DismissDragOnly()
	if ns.Window and ns.Window.IsCompactHeader and ns.Window.IsCompactHeader() then
		ns.Window.SetCompactHeader(false)
	end
end
