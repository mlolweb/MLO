-- MLO - core/Init.lua: hub table and message bus
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...

local MLO = {}
_G.MLO = MLO
ns.MLO = MLO

MLO.name = "MLO"
-- Set here, not from the TOC. 3.3.5 keeps the TOC version from client startup, so /reload would still print the old number.
MLO.version = "1.0"
MLO.author = "Sorcher @ Icecrown"

-- Message bus: MLO:RegisterMessage / UnregisterMessage / UnregisterAllMessages / SendMessage
MLO.callbacks = LibStub("CallbackHandler-1.0"):New(MLO, "RegisterMessage", "UnregisterMessage", "UnregisterAllMessages")

function MLO:SendMessage(message, ...)
	MLO.callbacks:Fire(message, ...)
end

-- Child feature addons (LoadOnDemand) share this private namespace.
function MLO.GetNamespace()
	return ns
end
