-- MLO - UI & Talents Swap profile store
-- Created by Sorcher @ Icecrown
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end

local Store = ns.UITswap or {}
ns.UITswap = Store
ns.UITalentsSwap = ns.UITalentsSwap or {}
ns.UITalentsSwap.Store = Store
