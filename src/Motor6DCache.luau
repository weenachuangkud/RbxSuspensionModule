--!strict

local INITIAL_POOL_SIZE = 16

local root: Folder? = nil
local motorFolder: Folder? = nil
local wheelFolder: Folder? = nil
local pool: { Motor6D } = {}
local inUse: { [Motor6D]: boolean } = {}
local Motor6DCache = { WheelFolder = nil :: Folder? }

local function getFolders(): (Folder, Folder)
	if root and root.Parent == workspace.Terrain and motorFolder and motorFolder.Parent == root and wheelFolder and wheelFolder.Parent == root then
		return motorFolder, wheelFolder
	end
	root = nil
	motorFolder = nil
	wheelFolder = nil
	Motor6DCache.WheelFolder = nil
	table.clear(pool)

	root = Instance.new("Folder")
	root.Name = "SuspensionVisuals"
	root.Parent = workspace.Terrain

	motorFolder = Instance.new("Folder")
	motorFolder.Name = "Motors"
	motorFolder.Parent = root

	wheelFolder = Instance.new("Folder")
	wheelFolder.Name = "Wheels"
	wheelFolder.Parent = root
	Motor6DCache.WheelFolder = wheelFolder

	for _ = 1, INITIAL_POOL_SIZE do
		local motor = Instance.new("Motor6D")
		motor.Parent = motorFolder
		table.insert(pool, motor)
	end

	return motorFolder, wheelFolder
end


function Motor6DCache.Get(): Motor6D
	local folder = getFolders()
	local motor = table.remove(pool)
	if motor then
		local ok = pcall(function()
			motor.Parent = folder
		end)
		if not ok then
			motor = nil
		end
	end
	if not motor then
		motor = Instance.new("Motor6D")
		motor.Parent = folder
	end
	inUse[motor] = true
	return motor
end

function Motor6DCache.Return(motor: Motor6D)
	if not inUse[motor] then
		return
	end

	inUse[motor] = nil
	local ok = pcall(function()
		motor.Part0 = nil
		motor.Part1 = nil
		motor.C0 = CFrame.identity
		motor.C1 = CFrame.identity
		motor.Transform = CFrame.identity
		local folder = getFolders()
		motor.Parent = folder
	end)
	if ok then
		table.insert(pool, motor)
	end
end


return Motor6DCache
