-- MLO - core/Init.lua: hub table and message bus
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...

local MLO = {}
_G.MLO = MLO
ns.MLO = MLO

MLO.name = "MLO"
MLO.version = GetAddOnMetadata(ADDON, "Version") or "0.1.0"
MLO.author = "Sorcher @ Icecrown"

-- Message bus: MLO:RegisterMessage / UnregisterMessage / UnregisterAllMessages / SendMessage
MLO.callbacks = LibStub("CallbackHandler-1.0"):New(MLO, "RegisterMessage", "UnregisterMessage", "UnregisterAllMessages")

function MLO:SendMessage(message, ...)
	MLO.callbacks:Fire(message, ...)
end
