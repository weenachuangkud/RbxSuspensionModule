--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Motor6DCache = require(script.Parent.Motor6DCache)
local SettingsModule = require(script.Parent.Settings)
local Types = require(script.Parent.Types)

export type WheelModel = Types.WheelModel
export type VisualWheel = Types.VisualWheel

type PreparedWheel = {
	Attachment: Attachment,
	Wheel: WheelModel,
	Name: string,
	VisualWheelOffset: CFrame,
	Radius: number,
	Length: number,
	Steered: boolean,
	MaxSteerAngle: number,
}

type WheelState = {
	Attachment: Attachment,
	Clone: WheelModel,
	Motor: Motor6D,
	Radius: number,
	MaxLength: number,
	Length: number,
	Steered: boolean,
	MaxSteerAngle: number,
	VisualWheelOffset: CFrame,
	Spin: number,
}

type Controller = {
	Chassis: BasePart,
	Wheels: { WheelState },
	Steer: number,
	StepConnection: RBXScriptConnection?,
	AncestryConnection: RBXScriptConnection?,
	DestroyingConnection: RBXScriptConnection?,
	Destroyed: boolean,
	SetSteer: (self: Controller, value: number) -> (),
	Destroy: (self: Controller) -> (),
}

local WheelVisuals = {}
WheelVisuals.__index = WheelVisuals

local sharedMotorCache: any = nil

local function getMotorCache(): any
	if not sharedMotorCache then
		sharedMotorCache = Motor6DCache.new()
	end
	return sharedMotorCache
end

local function getEffective<T>(override: any, settings: any, key: string): T
	local value = override[key]
	if value == nil then
		value = settings[key]
	end
	return value :: T
end

local function getMainPart(wheel: WheelModel): BasePart
	if wheel:IsA("BasePart") then
		return wheel
	end

	assert(wheel:IsA("Model"), "Wheel must be a BasePart or Model")
	assert(wheel.PrimaryPart ~= nil, "Wheel Model must have a PrimaryPart")
	return wheel.PrimaryPart
end

local function validate(chassis: BasePart, settings: Types.Settings, wheels: { VisualWheel }): { PreparedWheel }
	assert(RunService:IsClient(), "WheelVisuals can only be created on the client")
	assert(typeof(chassis) == "Instance" and chassis:IsA("BasePart"), "chassis must be a BasePart")
	SettingsModule.validate(settings)
	assert(type(wheels) == "table" and #wheels > 0, "at least one visual wheel is required")

	local prepared: { PreparedWheel } = {}
	local seenAttachments: { [Attachment]: boolean } = {}
	local seenWheels: { [Instance]: boolean } = {}

	for _, config in wheels do
		assert(type(config) == "table", "each wheel must be a VisualWheel")
		local attachment = config.Attachment
		local wheel = config.Wheel

		assert(typeof(attachment) == "Instance" and attachment:IsA("Attachment"), "wheel Attachment must be an Attachment")
		assert(attachment:IsDescendantOf(chassis), "wheel Attachment must be inside the chassis")
		assert(not seenAttachments[attachment], "the same wheel Attachment cannot be used more than once")
		seenAttachments[attachment] = true

		assert(typeof(wheel) == "Instance" and (wheel:IsA("BasePart") or wheel:IsA("Model")), "Wheel must be a BasePart or Model")
		assert(wheel.Archivable, "Wheel must be Archivable so it can be cloned")
		assert(not seenWheels[wheel], "the same Wheel cannot be used more than once")
		seenWheels[wheel] = true
		getMainPart(wheel)
		for _, descendant in wheel:GetDescendants() do
			if descendant:IsA("BasePart") then
				assert(descendant.Archivable, "every BasePart inside a Wheel Model must be Archivable")
			end
		end

		assert(config.Name == nil or (type(config.Name) == "string" and config.Name ~= ""), "wheel Name must be a non-empty string")
		assert(config.VisualWheelOffset == nil or typeof(config.VisualWheelOffset) == "CFrame", "VisualWheelOffset must be a CFrame")

		local name = config.Name or attachment.Name
		local override = settings.WheelOverrides[name] or {}
		local radius = getEffective<number>(override, settings, "WheelRadius")
		local limitsEnabled = getEffective<boolean>(override, settings, "LimitsEnabled")
		local length = if limitsEnabled
			then getEffective<number>(override, settings, "MaxLength")
			else getEffective<number>(override, settings, "FreeLength")
		local steered = getEffective<boolean>(override, settings, "Steered")
		local maxSteerAngle = getEffective<number>(override, settings, "MaxSteerAngle")

		assert(type(radius) == "number" and radius > 0 and radius == radius, "effective WheelRadius must be positive")
		assert(type(length) == "number" and length >= 0 and length == length, "effective wheel length must be non-negative")
		assert(type(limitsEnabled) == "boolean", "effective LimitsEnabled must be a boolean")
		assert(type(steered) == "boolean", "effective Steered must be a boolean")
		assert(type(maxSteerAngle) == "number" and maxSteerAngle >= 0 and maxSteerAngle == maxSteerAngle, "effective MaxSteerAngle must be non-negative")

		table.insert(prepared, {
			Attachment = attachment,
			Wheel = wheel,
			Name = name,
			VisualWheelOffset = config.VisualWheelOffset or CFrame.identity,
			Radius = radius,
			Length = length,
			Steered = steered,
			MaxSteerAngle = maxSteerAngle,
		})
	end

	return prepared
end

local function prepareClone(wheel: WheelModel): (WheelModel, BasePart)
	local clone = wheel:Clone() :: WheelModel
	local cloneMain = if clone:IsA("BasePart") then clone else clone.PrimaryPart :: BasePart
	assert(cloneMain ~= nil, "cloned Wheel Model has no PrimaryPart")

	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") then
			descendant:Destroy()
		end
	end

	local parts: { BasePart } = {}
	if clone:IsA("BasePart") then
		table.insert(parts, clone)
	end
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end

	for _, part in parts do
		part.Anchored = false
		part.Massless = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false

		if part ~= cloneMain then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = cloneMain
			weld.Part1 = part
			weld.Parent = cloneMain
		end
	end

	return clone, cloneMain
end

local function getRaycastParams(chassis: BasePart): RaycastParams
	local excluded: { Instance } = { chassis }
	local model = chassis:FindFirstAncestorOfClass("Model")
	if model then
		table.insert(excluded, model)
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			table.insert(excluded, character)
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	params.RespectCanCollide = true
	return params
end

local function step(self: Controller, deltaTime: number)
	local chassis = self.Chassis
	if not chassis.Parent then
		self:Destroy()
		return
	end

	local up = chassis.CFrame.UpVector
	local down = -up
	local params = getRaycastParams(chassis)

	for _, wheel in self.Wheels do
		local origin = wheel.Attachment.WorldPosition
		local rayLength = wheel.Radius + wheel.MaxLength
		local result = workspace:Raycast(origin, down * rayLength, params)
		local targetLength = if result
			then math.clamp(result.Distance - wheel.Radius, 0, wheel.MaxLength)
			else wheel.MaxLength

		local alpha = 1 - math.exp(-18 * deltaTime)
		wheel.Length += (targetLength - wheel.Length) * alpha

		local steerAngle = if wheel.Steered then -self.Steer * math.rad(wheel.MaxSteerAngle) else 0
		local forward = CFrame.fromAxisAngle(up, steerAngle):VectorToWorldSpace(chassis.CFrame.LookVector)
		local groundSpeed = chassis:GetVelocityAtPosition(origin):Dot(forward)
		wheel.Spin += -groundSpeed / wheel.Radius * deltaTime

		wheel.Motor.Transform = CFrame.new(0, -wheel.Length, 0)
			* CFrame.Angles(0, steerAngle, 0)
			* CFrame.Angles(wheel.Spin, 0, 0)
			* wheel.VisualWheelOffset
	end
end

function WheelVisuals.new(chassis: BasePart, settings: Types.Settings, wheels: { VisualWheel }): Controller
	local prepared = validate(chassis, settings, wheels)
	local cache = getMotorCache()
	local created: { WheelState } = {}
	local stagedClones: { WheelModel } = {}
	local stagedMotors: { Motor6D } = {}

	local success, result = pcall(function()
		for _, config in prepared do
			local clone, mainPart = prepareClone(config.Wheel)
			table.insert(stagedClones, clone)
			clone.Parent = chassis

			local motor = cache:Get()
			table.insert(stagedMotors, motor)
			motor.Name = "WheelVisualMotor_" .. config.Name
			motor.Part0 = chassis
			motor.Part1 = mainPart
			motor.C0 = config.Attachment.CFrame
			motor.C1 = CFrame.identity
			motor.Parent = chassis

			table.insert(created, {
				Attachment = config.Attachment,
				Clone = clone,
				Motor = motor,
				Radius = config.Radius,
				MaxLength = config.Length,
				Length = config.Length,
				Steered = config.Steered,
				MaxSteerAngle = config.MaxSteerAngle,
				VisualWheelOffset = config.VisualWheelOffset,
				Spin = 0,
			})
		end
	end)

	if not success then
		for _, motor in stagedMotors do
			cache:Return(motor)
		end
		for _, clone in stagedClones do
			clone:Destroy()
		end
		error(result, 0)
	end

	local self = setmetatable({
		Chassis = chassis,
		Wheels = created,
		Steer = 0,
		StepConnection = nil,
		AncestryConnection = nil,
		DestroyingConnection = nil,
		Destroyed = false,
	}, WheelVisuals) :: Controller

	self.StepConnection = RunService.PreSimulation:Connect(function(deltaTime)
		step(self, deltaTime)
	end)
	self.AncestryConnection = chassis.AncestryChanged:Connect(function()
		if not chassis:IsDescendantOf(game) then
			self:Destroy()
		end
	end)
	self.DestroyingConnection = chassis.Destroying:Connect(function()
		self:Destroy()
	end)

	return self
end

function WheelVisuals.SetSteer(self: Controller, value: number)
	assert(type(value) == "number" and value == value and value >= -1 and value <= 1, "Steer must be between -1 and 1")
	self.Steer = value
end

function WheelVisuals.Destroy(self: Controller)
	if self.Destroyed then
		return
	end
	self.Destroyed = true

	if self.StepConnection then
		self.StepConnection:Disconnect()
		self.StepConnection = nil
	end
	if self.AncestryConnection then
		self.AncestryConnection:Disconnect()
		self.AncestryConnection = nil
	end
	if self.DestroyingConnection then
		self.DestroyingConnection:Disconnect()
		self.DestroyingConnection = nil
	end

	local cache = getMotorCache()
	for _, wheel in self.Wheels do
		cache:Return(wheel.Motor)
		wheel.Clone:Destroy()
	end
	table.clear(self.Wheels)
end

return WheelVisuals
