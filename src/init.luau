local Wheel = require(script.Wheel)
local Simulation = require(script.Simulation)

local Suspension = {}

local Collections = {}
local NextWheelsID = 0
local ActiveMode = nil

local function GetCollection(WheelsID)
	local Data = Collections[WheelsID]
	assert(Data, "Invalid WheelsID")
	return Data
end

function Suspension.Init()
	if ActiveMode == "Serial" then
		return false
	end

	assert(ActiveMode == nil, "Suspension is already initialized in another simulation mode")

	Simulation.Start()
	ActiveMode = "Serial"
	return true
end

function Suspension.InitParallel(NumWorkers)
	assert(type(NumWorkers) == "number" and NumWorkers >= 1 and NumWorkers % 1 == 0,
		"NumWorkers must be a positive integer")
	assert(ActiveMode == nil, "Call Suspension.DeInit() before changing simulation modes")

	error("Parallel simulation is not implemented yet; use Suspension.Init() for serial simulation", 2)
end

function Suspension.DeInit()
	if not ActiveMode then
		return false
	end

	Simulation.Stop()
	ActiveMode = nil
	return true
end

function Suspension.CreateWheels(Config)
	local Data = Wheel.CreateCollection(Config)
	NextWheelsID += 1

	local WheelsID = NextWheelsID
	Collections[WheelsID] = Data
	Simulation.Register(WheelsID, Data)

	return WheelsID
end

function Suspension.DeleteWheels(WheelsID)
	local Data = GetCollection(WheelsID)

	for Index = 1, Data.Count do
		local VectorForce = Data.VectorForces[Index]
		if VectorForce.Parent then
			VectorForce.Force = Vector3.zero
		end
		Wheel.ResetAnimator(Data, Index)
	end

	Simulation.Unregister(WheelsID)
	Collections[WheelsID] = nil
	return true
end

function Suspension.CreateWheel(WheelsID, Key, Config)
	return Wheel.Create(GetCollection(WheelsID), Key, Config)
end

function Suspension.DeleteWheel(WheelsID, Selector)
	return Wheel.Delete(GetCollection(WheelsID), Selector)
end

function Suspension.UpdateWheel(WheelsID, Selector, Config)
	return Wheel.UpdateConfig(GetCollection(WheelsID), Selector, Config)
end

function Suspension.SetWheelEnabled(WheelsID, Selector, Enabled)
	return Wheel.SetEnabled(GetCollection(WheelsID), Selector, Enabled)
end

local WheelViews = setmetatable({}, {
	__index = function(_, WheelsID)
		local Data = Collections[WheelsID]
		if not Data then
			return nil
		end

		return setmetatable({}, {
			__index = function(_, Selector)
				if Selector == "WheelCount" then
					return Data.Count
				end
				return Wheel.Read(Data, Selector)
			end,
			__newindex = function()
				error("Suspension wheel views are read-only", 2)
			end,
			__metatable = "ReadOnlyWheelCollection",
		})
	end,
	__newindex = function()
		error("Suspension.Wheels is read-only", 2)
	end,
	__metatable = "ReadOnlyWheels",
})

Suspension.Wheels = WheelViews

return Suspension
