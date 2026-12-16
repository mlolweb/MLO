-- MLO - ICD Tracker / PoolCompat: CreateFramePool + SetSize for 3.3.5a
-- Created by Sorcher @ Icecrown

-- Region:SetSize / GetSize are post-WotLK; LibCustomGlow needs them.
do
	local function Patch(obj)
		if not obj then return end
		local meta = getmetatable(obj)
		local idx = meta and meta.__index
		if type(idx) ~= "table" then return end
		if not idx.SetSize then
			function idx:SetSize(w, h)
				self:SetWidth(w)
				self:SetHeight(h)
			end
		end
		if not idx.GetSize then
			function idx:GetSize()
				return self:GetWidth(), self:GetHeight()
			end
		end
	end
	local probe = CreateFrame("Frame")
	Patch(probe)
	Patch(probe:CreateTexture())
	Patch(probe:CreateFontString())
	probe:Hide()
end

if not CreateFramePool then
	local tinsert, tremove = table.insert, table.remove

	local function NewPool(createFunc, resetter)
		local pool = { inactive = {}, active = {} }

		function pool:Acquire()
			local obj = tremove(self.inactive)
			local isNew = false
			if not obj then
				obj = createFunc()
				isNew = true
			end
			self.active[obj] = true
			return obj, isNew
		end

		function pool:Release(obj)
			if not obj then return end
			if self.active[obj] then
				self.active[obj] = nil
			end
			if resetter then
				resetter(self, obj)
			end
			tinsert(self.inactive, obj)
		end

		return pool
	end

	function CreateTexturePool(parent, layer, subLayer, resetter)
		local function create()
			local tex = parent:CreateTexture(nil, layer)
			if tex.SetDrawLayer then
				tex:SetDrawLayer(layer, subLayer or 0)
			end
			return tex
		end
		return NewPool(create, resetter)
	end

	function CreateFramePool(frameType, parent, template, resetter)
		local function create()
			if template == "" then template = nil end
			return CreateFrame(frameType, nil, parent, template)
		end
		return NewPool(create, resetter)
	end
end

if not CreateTexturePool then
	local tinsert, tremove = table.insert, table.remove

	local function NewPool(createFunc, resetter)
		local pool = { inactive = {}, active = {} }

		function pool:Acquire()
			local obj = tremove(self.inactive)
			local isNew = false
			if not obj then
				obj = createFunc()
				isNew = true
			end
			self.active[obj] = true
			return obj, isNew
		end

		function pool:Release(obj)
			if not obj then return end
			if self.active[obj] then
				self.active[obj] = nil
			end
			if resetter then
				resetter(self, obj)
			end
			tinsert(self.inactive, obj)
		end

		return pool
	end

	function CreateTexturePool(parent, layer, subLayer, resetter)
		local function create()
			local tex = parent:CreateTexture(nil, layer)
			if tex.SetDrawLayer then
				tex:SetDrawLayer(layer, subLayer or 0)
			end
			return tex
		end
		return NewPool(create, resetter)
	end
end
