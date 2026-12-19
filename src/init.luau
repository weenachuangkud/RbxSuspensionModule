local Wheels = require(script.Wheels)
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

local function ResolveWheel(Data, Selector)
	if type(Selector) == "number" then
		if Selector % 1 ~= 0 or Selector < 1 or Selector > Data.Count then
			return nil
		end
		return Data.Wheels[Selector], Selector
	end

	if type(Selector) == "string" then
		for Index, WheelData in Data.Wheels do
			if WheelData.Key == Selector then
				return WheelData, Index
			end
		end
	end

	return nil
end

local function AddWheel(Data, Key, Config)
	assert(type(Key) == "string" or (type(Key) == "number" and Key % 1 == 0),
		"Wheel key must be a string or integer")

	if type(Key) == "string" then
		for _, WheelData in Data.Wheels do
			assert(WheelData.Key ~= Key, "A wheel with this key already exists")
		end
	end

	local NewWheel = Wheels.Create(Data.Chassis, Config, Key)
	Data.Wheels[#Data.Wheels + 1] = NewWheel
	Data.Count += 1

	return Data.Count
end

local function RemoveWheel(Data, Index)
	local Target = Data.Wheels[Index]
	if not Target then
		return false
	end

	Wheels.Destroy(Target)

	local LastIndex = Data.Count
	if Index ~= LastIndex then
		local LastWheel = Data.Wheels[LastIndex]
		Data.Wheels[Index] = LastWheel
	end

	Data.Wheels[LastIndex] = nil
	Data.Count -= 1

	return true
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
	assert(type(Config) == "table", "Config must be a table")
	assert(Config.Chassis and Config.Chassis:IsA("BasePart"), "Config.Chassis must be a BasePart")
	assert(type(Config.Wheels) == "table", "Config.Wheels must be a table")

	local Data = {
		Chassis = Config.Chassis,
		Wheels = {},
		Count = 0,
	}

	local Keys = {}
	for Key in Config.Wheels do
		Keys[#Keys + 1] = Key
	end

	table.sort(Keys, function(A, B)
		if type(A) == type(B) then
			return A < B
		end
		return type(A) == "number"
	end)

	Data.Wheels = Wheels.CreateAll(Data.Chassis, Config.Wheels, Keys)
	Data.Count = #Data.Wheels

	NextWheelsID += 1
	local WheelsID = NextWheelsID
	Collections[WheelsID] = Data
	Simulation.Register(WheelsID, Data)

	return WheelsID
end

function Suspension.DeleteWheels(WheelsID)
	local Data = GetCollection(WheelsID)

	for Index = Data.Count, 1, -1 do
		RemoveWheel(Data, Index)
	end

	Simulation.Unregister(WheelsID)
	Collections[WheelsID] = nil
	return true
end

function Suspension.CreateWheel(WheelsID, Key, Config)
	return AddWheel(GetCollection(WheelsID), Key, Config)
end

function Suspension.DeleteWheel(WheelsID, Selector)
	local Data = GetCollection(WheelsID)
	local _, Index = ResolveWheel(Data, Selector)
	if not Index then
		return false
	end
	return RemoveWheel(Data, Index)
end

function Suspension.UpdateWheel(WheelsID, Selector, Config)
	local Data = GetCollection(WheelsID)
	local Target = ResolveWheel(Data, Selector)
	if not Target then
		return false
	end

	Wheels.UpdateConfig(Target, Config)
	return true
end

function Suspension.SetWheelEnabled(WheelsID, Selector, Enabled)
	local Data = GetCollection(WheelsID)
	local Target = ResolveWheel(Data, Selector)
	if not Target then
		return false
	end

	Wheels.SetEnabled(Target, Enabled)
	return true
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

				local Target = ResolveWheel(Data, Selector)
				return Target and Wheels.Read(Target) or nil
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
