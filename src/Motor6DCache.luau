--!strict

local INITIAL_POOL_SIZE = 16

local root: Folder? = nil
local motorFolder: Folder? = nil
local wheelFolder: Folder? = nil
local pool: { Motor6D } = {}
local inUse: { [Motor6D]: boolean } = {}

local function getFolders(): (Folder, Folder)
	if root then
		return motorFolder :: Folder, wheelFolder :: Folder
	end

	root = Instance.new("Folder")
	root.Name = "SuspensionVisuals"
	root.Parent = workspace.Terrain

	motorFolder = Instance.new("Folder")
	motorFolder.Name = "Motors"
	motorFolder.Parent = root

	wheelFolder = Instance.new("Folder")
	wheelFolder.Name = "Wheels"
	wheelFolder.Parent = root

	for _ = 1, INITIAL_POOL_SIZE do
		local motor = Instance.new("Motor6D")
		motor.Parent = motorFolder
		table.insert(pool, motor)
	end

	return motorFolder, wheelFolder
end

local Motor6DCache = {}

function Motor6DCache.Get(): Motor6D
	local folder = getFolders()
	local motor = table.remove(pool)
	if not motor then
		motor = Instance.new("Motor6D")
	end
	inUse[motor] = true
	motor.Parent = folder
	return motor
end

function Motor6DCache.Return(motor: Motor6D)
	if not inUse[motor] then
		return
	end

	inUse[motor] = nil
	motor.Part0 = nil
	motor.Part1 = nil
	motor.C0 = CFrame.identity
	motor.C1 = CFrame.identity
	motor.Transform = CFrame.identity
	motor.Parent = motorFolder
	table.insert(pool, motor)
end

function Motor6DCache.GetWheelFolder(): Folder
	local _, folder = getFolders()
	return folder
end

return Motor6DCache
