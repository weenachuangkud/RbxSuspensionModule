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
	TireModel = "Simple",
	WheelInertia = nil,
	PeakSlipRatio = 0.12,
	PeakSlipAngle = math.rad(8),
	SlideGripRatio = 0.75,
	TireSubsteps = 8,
	Wheel = nil,
	ShowWheel = true,
	VisualWheelOffset = CFrame.identity,
	CastType = "Ray",
	CastRadius = nil,
	CastShape = nil,
	LateralFriction = 10,
	LongitudinalFriction = 0.5,
	LateralGrip = 1.2,
	LongitudinalGrip = 1.8,
	DriveTorque = 1000,
	BrakeTorque = 700,
	MaxSteerAngle = 30,
	MaxSpeed = 80,
	Debug = false,
	DebugForceScale = 500,
	DebugVelocityScale = 5,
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
		if key == "TireModel" then
			assert(value == "Simple" or value == "Slip", "TireModel override must be Simple or Slip")
		elseif key == "CastType" then
			assert(value == "Ray" or value == "Sphere" or value == "Shape", "CastType override must be Ray, Sphere or Shape")
		elseif key == "CastShape" then
			assert(value == nil or (typeof(value) == "Instance" and value:IsA("BasePart") and value.Archivable), "CastShape override must be an Archivable BasePart")
		elseif key == "Wheel" then
			assert(value == nil or (typeof(value) == "Instance" and (value:IsA("BasePart") or value:IsA("Model")) and value.Archivable), "Wheel override must be an Archivable BasePart or Model")
			if value and value:IsA("Model") then assert(value.PrimaryPart ~= nil, "Wheel Model must have a PrimaryPart") end
		elseif key == "VisualWheelOffset" then
			assert(typeof(value) == "CFrame", "VisualWheelOffset override must be a CFrame")
		elseif key == "Steered" or key == "Driven" or key == "LimitsEnabled" or key == "ShowWheel" then
			assert(type(value) == "boolean", key .. " override must be a boolean")
		elseif key == "Throttle" or key == "Steer" then
			validateNumber(key .. " override", value, -1, 1)
		elseif key == "Brake" then
			validateNumber(key .. " override", value, 0, 1)
		elseif key == "Stiffness" or key == "Damping" or key == "FreeLength" or key == "MinLength" or key == "MaxLength" or key == "MaxForce" or key == "WheelRadius" or key == "LateralGrip" or key == "LongitudinalGrip" or key == "DriveTorque" or key == "BrakeTorque" or key == "MaxSteerAngle" or key == "MaxSpeed" or key == "LateralFriction" or key == "LongitudinalFriction" or key == "CastRadius" then
			validateNumber(key .. " override", value, 0)
		elseif key == "WheelInertia" or key == "PeakSlipRatio" or key == "PeakSlipAngle" then
			validateNumber(key .. " override", value, 0)
			assert(value > 0, key .. " override must be positive")
		elseif key == "SlideGripRatio" then
			validateNumber(key .. " override", value, 0, 1)
		elseif key == "TireSubsteps" then
			validateNumber(key .. " override", value, 1)
			assert(value % 1 == 0, "TireSubsteps override must be an integer")
		else
			error("Unknown wheel override field: " .. tostring(key))
		end
	end
end

function Settings.validate(settings: Types.Settings)
	for _, key in { "Stiffness", "Damping", "FreeLength", "MinLength", "MaxLength", "MaxForce", "WheelRadius", "LateralFriction", "LongitudinalFriction", "LateralGrip", "LongitudinalGrip", "DriveTorque", "BrakeTorque", "MaxSteerAngle", "MaxSpeed" } do
		validateNumber(key, (settings :: any)[key], 0)
	end

	assert(settings.TireModel == "Simple" or settings.TireModel == "Slip", "TireModel must be Simple or Slip")
	assert(settings.CastType == "Ray" or settings.CastType == "Sphere" or settings.CastType == "Shape", "CastType must be Ray, Sphere or Shape")
	validateNumber("CastRadius", settings.CastRadius or settings.WheelRadius, 0, settings.WheelRadius)
	assert((settings.CastRadius or settings.WheelRadius) > 0, "CastRadius must be positive")
	assert(settings.CastShape == nil or (typeof(settings.CastShape) == "Instance" and settings.CastShape:IsA("BasePart") and settings.CastShape.Archivable), "CastShape must be an Archivable BasePart")
	assert(settings.Wheel == nil or (typeof(settings.Wheel) == "Instance" and (settings.Wheel:IsA("BasePart") or settings.Wheel:IsA("Model")) and settings.Wheel.Archivable), "Wheel must be an Archivable BasePart or Model")
	assert(type(settings.ShowWheel) == "boolean", "ShowWheel must be a boolean")
	if settings.Wheel and settings.Wheel:IsA("Model") then assert(settings.Wheel.PrimaryPart ~= nil, "Wheel Model must have a PrimaryPart") end
	assert(settings.VisualWheelOffset == nil or typeof(settings.VisualWheelOffset) == "CFrame", "VisualWheelOffset must be a CFrame")
	assert(settings.CastType ~= "Shape" or settings.CastShape ~= nil, "CastShape is required when CastType is Shape")
	assert(type(settings.LimitsEnabled) == "boolean", "LimitsEnabled must be a boolean")
	assert(type(settings.Debug) == "boolean", "Debug must be a boolean")
	validateNumber("DebugForceScale", settings.DebugForceScale, 0)
	assert(settings.DebugForceScale > 0, "DebugForceScale must be greater than zero")
	validateNumber("DebugVelocityScale", settings.DebugVelocityScale, 0)
	assert(settings.DebugVelocityScale > 0, "DebugVelocityScale must be greater than zero")
	if settings.WheelInertia ~= nil then validateNumber("WheelInertia", settings.WheelInertia, 0); assert(settings.WheelInertia > 0, "WheelInertia must be positive") end
	validateNumber("PeakSlipRatio", settings.PeakSlipRatio, 0)
	assert(settings.PeakSlipRatio > 0, "PeakSlipRatio must be positive")
	validateNumber("PeakSlipAngle", settings.PeakSlipAngle, 0)
	assert(settings.PeakSlipAngle > 0, "PeakSlipAngle must be positive")
	validateNumber("SlideGripRatio", settings.SlideGripRatio, 0, 1)
	validateNumber("TireSubsteps", settings.TireSubsteps, 1)
	assert(settings.TireSubsteps % 1 == 0, "TireSubsteps must be an integer")
	assert(type(settings.WheelOverrides) == "table", "WheelOverrides must be a table")
	assert(settings.MinLength <= settings.MaxLength, "MinLength cannot exceed MaxLength")

	for wheelName, override in settings.WheelOverrides do
		assert(type(wheelName) == "string", "WheelOverrides keys must be strings")
		assert(type(override) == "table", "WheelOverrides values must be tables")
		Settings.validateOverride(override)
		local wheelRadius = override.WheelRadius or settings.WheelRadius
		if override.WheelInertia ~= nil then assert(override.WheelInertia > 0, "WheelInertia override must be positive") end
		assert((override.PeakSlipRatio or settings.PeakSlipRatio) > 0, "PeakSlipRatio override must be positive")
		assert((override.PeakSlipAngle or settings.PeakSlipAngle) > 0, "PeakSlipAngle override must be positive")
		local castRadius = override.CastRadius or settings.CastRadius or wheelRadius
		assert(castRadius > 0 and castRadius <= wheelRadius, "CastRadius override must be positive and no larger than WheelRadius")
		local effectiveCastType = override.CastType or settings.CastType
		local effectiveCastShape = override.CastShape or settings.CastShape
		assert(effectiveCastType ~= "Shape" or (effectiveCastShape ~= nil and effectiveCastShape.Archivable), "CastShape must be an Archivable BasePart when CastType is Shape")
		local minLength = override.MinLength or settings.MinLength
		local maxLength = override.MaxLength or settings.MaxLength
		assert(minLength <= maxLength, "MinLength override cannot exceed MaxLength")
	end
end


return Settings
