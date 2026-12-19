local RunService = game:GetService("RunService")
local Wheels = require(script.Parent.Wheels)

local Simulation = {}

local Running = false
local Connection: RBXScriptConnection? = nil

local function Update(DeltaTime: number)
	Wheels.UpdateCollections(DeltaTime)
end

function Simulation.Start(): boolean
	if Running then
		return false
	end

	Running = true
	Connection = RunService.PreSimulation:Connect(Update)
	return true
end

function Simulation.Stop(): boolean
	if not Running then
		return false
	end

	Running = false
	if Connection then
		Connection:Disconnect()
		Connection = nil
	end

	Wheels.ClearForces()
	return true
end

function Simulation.IsRunning(): boolean
	return Running
end

return Simulation
