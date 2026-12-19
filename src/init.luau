local Wheels = require(script.Wheels)
local VehiclePhysics = require(script.VehiclePhysics)
local Simulation = require(script.Simulation)
local TypeDef = require(script.TypeDef)

type WheelConfig = TypeDef.WheelConfig
type WheelData = TypeDef.WheelData
type WheelConfigMap = TypeDef.WheelConfigMap
type CollectionConfig = TypeDef.CollectionConfig
type CollectionData = TypeDef.CollectionData
type WheelSelector = TypeDef.WheelSelector

local Suspension = {}

local Collections: {[number]: CollectionData} = {}
local NextWheelsID: number = 0
local ActiveMode: string? = nil
local DebugEnabled: boolean = false

local function GetCollection(WheelsID: number): CollectionData
	local Data: CollectionData? = Collections[WheelsID]
	assert(Data, "Invalid WheelsID")
	return Data
end

local function ResolveWheel(Data: CollectionData, Selector: WheelSelector): (WheelData?, number?)
	if type(Selector) == "number" then
		if Selector % 1 ~= 0 or Selector < 1 or Selector > Data.Count then
			return nil, nil
		end
		return Data.Wheels[Selector], Selector
	end

	if type(Selector) == "string" then
		for Index: number, WheelData: WheelData in Data.Wheels do
			if WheelData.Key == Selector then
				return WheelData, Index
			end
		end
	end

	return nil, nil
end

local function AddWheel(Data: CollectionData, Key: WheelSelector, Config: WheelConfig): number
	assert(type(Key) == "string" or (type(Key) == "number" and Key % 1 == 0),
		"Wheel key must be a string or integer")

	if type(Key) == "string" then
		for _, WheelData: WheelData in Data.Wheels do
			assert(WheelData.Key ~= Key, "A wheel with this key already exists")
		end
	end

	local NewWheel: WheelData = Wheels.Create(Data.Chassis, Config, Key)
	if DebugEnabled then
		Wheels.SetDebugEnabled(NewWheel, true)
	end
	Data.Wheels[#Data.Wheels + 1] = NewWheel
	Data.Count += 1

	return Data.Count
end

local function RemoveWheel(Data: CollectionData, Index: number): boolean
	local Target: WheelData? = Data.Wheels[Index]
	if not Target then
		return false
	end

	Wheels.Destroy(Target)

	local LastIndex: number = Data.Count
	if Index ~= LastIndex then
		local LastWheel: WheelData = Data.Wheels[LastIndex]
		Data.Wheels[Index] = LastWheel
	end

	Data.Wheels[LastIndex] = nil
	Data.Count -= 1

	return true
end

function Suspension.Init(): boolean
	if ActiveMode == "Serial" then
		return false
	end

	assert(ActiveMode == nil, "Suspension is already initialized in another simulation mode")

	Simulation.Start()
	ActiveMode = "Serial"
	return true
end

function Suspension.InitParallel(NumWorkers: number): never
	assert(type(NumWorkers) == "number" and NumWorkers >= 1 and NumWorkers % 1 == 0,
		"NumWorkers must be a positive integer")
	assert(ActiveMode == nil, "Call Suspension.DeInit() before changing simulation modes")

	error("Parallel simulation is not implemented yet; use Suspension.Init() for serial simulation", 2)
end

function Suspension.DeInit(): boolean
	if not ActiveMode then
		return false
	end

	Simulation.Stop()
	ActiveMode = nil
	return true
end

function Suspension.CreateWheels(Config: CollectionConfig): number
	assert(Config.Chassis and Config.Chassis:IsA("BasePart"), "Config.Chassis must be a BasePart")
	assert(type(Config.Wheels) == "table", "Config.Wheels must be a table")

	local Data: CollectionData = {
		Chassis = Config.Chassis,
		Wheels = {},
		Count = 0,
	}

	local Keys: {WheelSelector} = {}
	for Key: WheelSelector in Config.Wheels do
		Keys[#Keys + 1] = Key
	end

	table.sort(Keys, function(A: WheelSelector, B: WheelSelector): boolean
		if type(A) == type(B) then
			return A < B
		end
		return type(A) == "number"
	end)

	Data.Wheels = Wheels.CreateAll(Data.Chassis, Config.Wheels, Keys)
	Data.Count = #Data.Wheels

	if DebugEnabled then
		for _, Wheel: WheelData in Data.Wheels do
			Wheels.SetDebugEnabled(Wheel, true)
		end
	end

	NextWheelsID += 1
	local WheelsID: number = NextWheelsID
	Collections[WheelsID] = Data
	Simulation.Register(WheelsID, Data)

	return WheelsID
end

function Suspension.DeleteWheels(WheelsID: number): boolean
	local Data: CollectionData = GetCollection(WheelsID)

	for Index: number = Data.Count, 1, -1 do
		RemoveWheel(Data, Index)
	end

	Simulation.Unregister(WheelsID)
	Collections[WheelsID] = nil
	return true
end

function Suspension.CreateWheel(WheelsID: number, Key: WheelSelector, Config: WheelConfig): number
	return AddWheel(GetCollection(WheelsID), Key, Config)
end

function Suspension.DeleteWheel(WheelsID: number, Selector: WheelSelector): boolean
	local Data: CollectionData = GetCollection(WheelsID)
	local _, Index: number? = ResolveWheel(Data, Selector)
	if not Index then
		return false
	end
	return RemoveWheel(Data, Index)
end

function Suspension.UpdateWheel(WheelsID: number, Selector: WheelSelector, Config: WheelConfig): boolean
	local Data: CollectionData = GetCollection(WheelsID)
	local Target: WheelData? = ResolveWheel(Data, Selector)
	if not Target then
		return false
	end

	Wheels.UpdateConfig(Target, Config)
	return true
end

function Suspension.SetDebugEnabled(Enabled: boolean): ()
	DebugEnabled = Enabled

	for _, Collection: CollectionData in Collections do
		for _, Wheel: WheelData in Collection.Wheels do
			Wheels.SetDebugEnabled(Wheel, Enabled)
		end
	end
end

function Suspension.SetWheelDebugEnabled(WheelsID: number, Selector: WheelSelector, Enabled: boolean): boolean
	local Data: CollectionData = GetCollection(WheelsID)
	local Target: WheelData? = ResolveWheel(Data, Selector)
	if not Target then
		return false
	end

	Wheels.SetDebugEnabled(Target, Enabled)
	return true
end

function Suspension.SetWheelEnabled(WheelsID: number, Selector: WheelSelector, Enabled: boolean): boolean
	local Data: CollectionData = GetCollection(WheelsID)
	local Target: WheelData? = ResolveWheel(Data, Selector)
	if not Target then
		return false
	end

	Wheels.SetEnabled(Target, Enabled)
	return true
end

local WheelViews = setmetatable({}, {
	__index = function(_, WheelsID: number)
		local Data: CollectionData? = Collections[WheelsID]
		if not Data then
			return nil
		end

		return setmetatable({}, {
			__index = function(_, Selector: WheelSelector | string)
				if Selector == "WheelCount" then
					return Data.Count
				end

				local Target: WheelData? = ResolveWheel(Data, Selector :: WheelSelector)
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
Suspension.VehiclePhysics = VehiclePhysics

return Suspension
