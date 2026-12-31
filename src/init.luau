--!strict

local Types = require(script.Types)
local Settings = require(script.Settings)
local Simulation = require(script.Simulation)
local WheelVisuals = require(script.WheelVisuals)

local Suspension = {
	WheelVisuals = WheelVisuals,
}

function Suspension.Init(initSettings: Types.InitSettings?)
	local mode = if initSettings then initSettings.SimulationMode else nil
	if mode == "Parallel" then
		error("Parallel simulation is not supported yet", 2)
	end
	if mode ~= nil and mode ~= "Serial" then
		error("SimulationMode must be Serial or Parallel", 2)
	end
	Simulation.init()
end

function Suspension.Deinit()
	Simulation.deinit()
end

function Suspension.NewSettings(): Types.Settings
	return Settings.new()
end

function Suspension.new(settings: Types.Settings, chassis: BasePart, wheels: { Types.WheelInput }): Types.VehicleData
	Settings.validate(settings)
	return Simulation.create(settings, chassis, wheels)
end

function Suspension.UpdateData(update: Types.UpdateData)
	Simulation.update(update)
end

function Suspension.GetWheelStates(id: number): { Types.WheelState }
	return Simulation.getWheelStates(id)
end

function Suspension.Destroy(vehicle: Types.VehicleData)
	Simulation.destroy(vehicle.ID)
end

return Suspension
