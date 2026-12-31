--!strict

local Types = require(script.Parent.Types)

local Settings = {}

local DEFAULTS: Types.Settings = {
	Stiffness = 2200,
	Damping = 220,
	FreeLength = 2,
	LimitsEnabled = false,
	MinLength = 0.5,
	MaxLength = 3,
	MaxForce = math.huge,
	WheelRadius = 1,
	LateralFriction = 10,
	LongitudinalFriction = 0.5,
	LateralGrip = 1.2,
	LongitudinalGrip = 1.8,
	DriveTorque = 1000,
	BrakeTorque = 700,
	MaxSteerAngle = 30,
	MaxSpeed = 80,
	Debug = false,
	WheelOverrides = {},
}

local function copyOverrides(overrides: { [string]: Types.WheelOverride }): { [string]: Types.WheelOverride }
	local result: { [string]: Types.WheelOverride } = {}
	for name, override in overrides do
		result[name] = table.clone(override)
	end
	return result
end

function Settings.new(): Types.Settings
	local result = table.clone(DEFAULTS)
	result.WheelOverrides = {}
	return result
end

function Settings.copy(settings: Types.Settings): Types.Settings
	local result = table.clone(settings)
	result.WheelOverrides = copyOverrides(settings.WheelOverrides)
	return result
end

local function validateNumber(name: string, value: any, minimum: number?, maximum: number?)
	assert(type(value) == "number" and value == value, name .. " must be a number")
	if minimum ~= nil then
		assert(value >= minimum, name .. " must be at least " .. tostring(minimum))
	end
	if maximum ~= nil then
		assert(value <= maximum, name .. " must be at most " .. tostring(maximum))
	end
end

function Settings.validateOverride(override: Types.WheelOverride)
	for key, value in override do
		if key == "Steered" or key == "Driven" or key == "LimitsEnabled" then
			assert(type(value) == "boolean", key .. " override must be a boolean")
		elseif key == "Throttle" or key == "Steer" then
			validateNumber(key .. " override", value, -1, 1)
		elseif key == "Brake" then
			validateNumber(key .. " override", value, 0, 1)
		elseif key == "Stiffness" or key == "Damping" or key == "FreeLength" or key == "MinLength" or key == "MaxLength" or key == "MaxForce" or key == "WheelRadius" or key == "LateralGrip" or key == "LongitudinalGrip" or key == "DriveTorque" or key == "BrakeTorque" or key == "MaxSteerAngle" or key == "MaxSpeed" or key == "LateralFriction" or key == "LongitudinalFriction" then
			validateNumber(key .. " override", value, 0)
		else
			error("Unknown wheel override field: " .. tostring(key))
		end
	end
end

function Settings.validate(settings: Types.Settings)
	for _, key in { "Stiffness", "Damping", "FreeLength", "MinLength", "MaxLength", "MaxForce", "WheelRadius", "LateralFriction", "LongitudinalFriction", "LateralGrip", "LongitudinalGrip", "DriveTorque", "BrakeTorque", "MaxSteerAngle", "MaxSpeed" } do
		validateNumber(key, (settings :: any)[key], 0)
	end

	assert(type(settings.LimitsEnabled) == "boolean", "LimitsEnabled must be a boolean")
	assert(type(settings.Debug) == "boolean", "Debug must be a boolean")
	assert(type(settings.WheelOverrides) == "table", "WheelOverrides must be a table")
	assert(settings.MinLength <= settings.MaxLength, "MinLength cannot exceed MaxLength")

	for wheelName, override in settings.WheelOverrides do
		assert(type(wheelName) == "string", "WheelOverrides keys must be strings")
		assert(type(override) == "table", "WheelOverrides values must be tables")
		Settings.validateOverride(override)
		local minLength = override.MinLength or settings.MinLength
		local maxLength = override.MaxLength or settings.MaxLength
		assert(minLength <= maxLength, "MinLength override cannot exceed MaxLength")
	end
end

function Settings.mergeOverride(current: Types.WheelOverride, update: Types.WheelOverride): Types.WheelOverride
	local result = table.clone(current)
	for key, value in update do
		(result :: any)[key] = value
	end
	return result
end

return Settings
