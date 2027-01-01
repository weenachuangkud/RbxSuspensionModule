--!strict

local INITIAL_POOL_SIZE = 16

type Cache = {
	Pool: { Motor6D },
	InUse: { [Motor6D]: boolean },
	Get: (self: Cache) -> Motor6D,
	Return: (self: Cache, motor: Motor6D) -> (),
}

local Motor6DCache = {}
Motor6DCache.__index = Motor6DCache

function Motor6DCache.new(): Cache
	local self = setmetatable({
		Pool = {},
		InUse = {},
	}, Motor6DCache) :: Cache

	for _ = 1, INITIAL_POOL_SIZE do
		table.insert(self.Pool, Instance.new("Motor6D"))
	end

	return self
end

function Motor6DCache.Get(self: Cache): Motor6D
	local motor = table.remove(self.Pool)
	if not motor then
		motor = Instance.new("Motor6D")
	end
	self.InUse[motor] = true
	return motor
end

function Motor6DCache.Return(self: Cache, motor: Motor6D)
	if not self.InUse[motor] then
		return
	end

	self.InUse[motor] = nil
	motor.Parent = nil
	motor.Part0 = nil
	motor.Part1 = nil
	motor.C0 = CFrame.identity
	motor.C1 = CFrame.identity
	motor.Transform = CFrame.identity
	table.insert(self.Pool, motor)
end

return Motor6DCache
