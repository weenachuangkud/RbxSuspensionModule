local RunService = game:GetService("RunService")
local Wheels = require(script.Parent.Wheels)
local TypeDef = require(script.Parent.TypeDef)

type WheelData = TypeDef.WheelData
type CollectionData = TypeDef.CollectionData

local Simulation = {}

local Collections: {[number]: CollectionData} = {}
local Running: boolean = false
local Connection: RBXScriptConnection? = nil

local function Update(DeltaTime: number)
	for _, Data: CollectionData in Collections do
		local Chassis: BasePart = Data.Chassis
		if not Chassis or not Chassis.Parent then
			continue
		end

		Wheels.UpdateAll(Data.Wheels, DeltaTime)
	end
end

function Simulation.Register(WheelsID: number, Data: CollectionData)
	Collections[WheelsID] = Data
end

function Simulation.Unregister(WheelsID: number)
	Collections[WheelsID] = nil
end

function Simulation.Start(): ()
	if Running then
		return
	end

	Running = true
	Connection = RunService.PreSimulation:Connect(Update)
end

function Simulation.Stop(): ()
	if not Running then
		return
	end

	Running = false
	if Connection then
		Connection:Disconnect()
		Connection = nil
	end

	for _, Data: CollectionData in Collections do
		for _, Wheel: WheelData in Data.Wheels do
			if Wheel.VectorForce.Parent then
				Wheel.VectorForce.Force = Vector3.zero
			end
		end
	end
end

function Simulation.IsRunning(): boolean
	return Running
end

return Simulation
