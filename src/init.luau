local Wheels = require(script.Wheels)
local VehiclePhysics = require(script.VehiclePhysics)
local Simulation = require(script.Simulation)

local Suspension = {}

function Suspension.Init(): boolean
	return Simulation.Start()
end

function Suspension.InitParallel(NumWorkers: number): never
	assert(type(NumWorkers) == "number" and NumWorkers >= 1 and NumWorkers % 1 == 0,
		"NumWorkers must be a positive integer")
	assert(not Simulation.IsRunning(), "Call Suspension.DeInit() before changing simulation modes")

	error("Parallel simulation is not implemented yet; use Suspension.Init() for serial simulation", 2)
end

function Suspension.DeInit(): boolean
	return Simulation.Stop()
end

function Suspension.CreateWheels(Config)
	return Wheels.CreateWheels(Config)
end

function Suspension.DeleteWheels(WheelsID: number): boolean
	return Wheels.DeleteWheels(WheelsID)
end

function Suspension.CreateWheel(WheelsID: number, Key: string | number, Config): number
	return Wheels.CreateWheel(WheelsID, Key, Config)
end

function Suspension.DeleteWheel(WheelsID: number, Selector: string | number): boolean
	return Wheels.DeleteWheel(WheelsID, Selector)
end

function Suspension.UpdateWheel(WheelsID: number, Selector: string | number, Config): boolean
	return Wheels.UpdateWheel(WheelsID, Selector, Config)
end

function Suspension.SetDebugEnabled(Enabled: boolean)
	Wheels.SetAllDebugEnabled(Enabled)
end

function Suspension.SetWheelDebugEnabled(WheelsID: number, Selector: string | number, Enabled: boolean): boolean
	return Wheels.SetWheelDebugEnabled(WheelsID, Selector, Enabled)
end

function Suspension.SetWheelEnabled(WheelsID: number, Selector: string | number, Enabled: boolean): boolean
	return Wheels.SetWheelEnabled(WheelsID, Selector, Enabled)
end

Suspension.Wheels = Wheels.GetViews()
Suspension.VehiclePhysics = VehiclePhysics

return Suspension
