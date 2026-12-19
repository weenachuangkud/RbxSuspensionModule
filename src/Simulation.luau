local RunService = game:GetService("RunService")
local Wheels = require(script.Parent.Wheels)

local Simulation = {}

local Collections = {}
local Running = false
local Connection

local function Update(DeltaTime)
	for _, Data in Collections do
		local Chassis = Data.Chassis
		if not Chassis or not Chassis.Parent then
			continue
		end

		for _, Wheel in Data.Wheels do
			Wheels.Update(Wheel, DeltaTime)
		end
	end
end

function Simulation.Register(WheelsID, Data)
	Collections[WheelsID] = Data
end

function Simulation.Unregister(WheelsID)
	Collections[WheelsID] = nil
end

function Simulation.Start()
	if Running then
		return
	end

	Running = true
	Connection = RunService.PreSimulation:Connect(Update)
end

function Simulation.Stop()
	if not Running then
		return
	end

	Running = false
	if Connection then
		Connection:Disconnect()
		Connection = nil
	end

	for _, Data in Collections do
		for _, Wheel in Data.Wheels do
			if Wheel.VectorForce.Parent then
				Wheel.VectorForce.Force = Vector3.zero
			end
		end
	end
end

function Simulation.IsRunning()
	return Running
end

return Simulation
