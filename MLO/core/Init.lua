-- MLO - core/Init.lua: hub table and message bus
-- Created by Sorcher @ Icecrown
local ADDON, ns = ...

local MLO = {}
_G.MLO = MLO
ns.MLO = MLO

MLO.name = "MLO"
-- Placeholder until MLO.lua assigns FeatureVersions.hub (TOC Version is stale across /reload on 3.3.5).
MLO.version = "0.0"
MLO.FeatureVersions = MLO.FeatureVersions or {}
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
