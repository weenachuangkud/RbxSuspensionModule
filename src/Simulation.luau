local RunService = game:GetService("RunService")

local Wheel = require(script.Parent.Wheel)
local WheelAnimator = require(script.Parent.WheelAnimator)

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

		for Index = 1, Data.Count do
			Wheel.Step(Data, Index)
			WheelAnimator.Update(
				Data,
				Index,
				Chassis,
				Data.Attachments[Index],
				Data.Compressions[Index],
				DeltaTime
			)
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
		for Index = 1, Data.Count do
			local VectorForce = Data.VectorForces[Index]
			if VectorForce.Parent then
				VectorForce.Force = Vector3.zero
			end
		end
	end
end

function Simulation.IsRunning()
	return Running
end

return Simulation
