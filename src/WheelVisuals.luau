--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

type WheelConfig = {
	Attachment: Attachment,
	Motor: Motor6D,
	Radius: number,
	Steered: boolean?,
	MaxSteerAngle: number?,
	MaxLength: number?,
}

type WheelState = {
	Attachment: Attachment,
	Motor: Motor6D,
	Radius: number,
	Steered: boolean,
	MaxSteerAngle: number,
	MaxLength: number,
	Length: number,
	Spin: number,
}

type Controller = {
	Chassis: BasePart,
	Wheels: { WheelState },
	Steer: number,
	Connection: RBXScriptConnection?,
	SetSteer: (self: Controller, value: number) -> (),
	Destroy: (self: Controller) -> (),
}

local WheelVisuals = {}
WheelVisuals.__index = WheelVisuals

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
	local chassis = self.Chassis :: BasePart
	if not chassis.Parent then
		self:Destroy()
		return
	end

	local up = chassis.CFrame.UpVector
	local down = -up
	local params = getRaycastParams(chassis)

	for _, wheel: WheelState in self.Wheels do
		local attachment = wheel.Attachment
		local motor = wheel.Motor
		if not attachment.Parent or not motor.Parent then
			if motor.Parent then
				motor.Transform = CFrame.identity
			end
			continue
		end

		local origin = attachment.WorldPosition
		local result = workspace:Raycast(origin, down * (wheel.MaxLength + wheel.Radius), params)
		local targetLength = if result then math.clamp(result.Distance - wheel.Radius, 0, wheel.MaxLength) else wheel.MaxLength
		local alpha = 1 - math.exp(-18 * deltaTime)
		wheel.Length += (targetLength - wheel.Length) * alpha

		local steerAngle = if wheel.Steered then -self.Steer * math.rad(wheel.MaxSteerAngle) else 0
		local forward = CFrame.fromAxisAngle(up, steerAngle):VectorToWorldSpace(chassis.CFrame.LookVector)
		local groundSpeed = chassis:GetVelocityAtPosition(origin):Dot(forward)
		wheel.Spin += -groundSpeed / wheel.Radius * deltaTime

		motor.Transform = CFrame.new(0, -wheel.Length, 0)
			* CFrame.Angles(0, steerAngle, 0)
			* CFrame.Angles(wheel.Spin, 0, 0)
	end
end

function WheelVisuals.new(chassis: BasePart, wheels: { WheelConfig }): Controller
	assert(RunService:IsClient(), "WheelVisuals can only be created on the client")
	assert(typeof(chassis) == "Instance" and chassis:IsA("BasePart"), "chassis must be a BasePart")
	assert(type(wheels) == "table" and #wheels > 0, "at least one wheel is required")

	local prepared: { WheelState } = {}
	for _, config in wheels do
		assert(type(config) == "table", "each wheel must be a wheel config")
		local attachment = config.Attachment
		local motor = config.Motor
		assert(typeof(attachment) == "Instance" and attachment:IsA("Attachment"), "wheel Attachment must be an Attachment")
		assert(typeof(motor) == "Instance" and motor:IsA("Motor6D"), "wheel Motor must be a Motor6D")
		assert(motor.Part0 == chassis, "wheel Motor.Part0 must be the chassis")
		assert(motor.Part1 ~= nil, "wheel Motor.Part1 must be set to the wheel visual part")
		assert(motor.C0 == attachment.CFrame, "wheel Motor.C0 must match Attachment.CFrame")
		assert(motor.C1 == CFrame.identity, "wheel Motor.C1 must be identity")
		assert(type(config.Radius) == "number" and config.Radius > 0 and config.Radius == config.Radius, "wheel Radius must be a positive number")
		assert(config.Steered == nil or type(config.Steered) == "boolean", "wheel Steered must be a boolean")
		local maxSteerAngle = if config.MaxSteerAngle ~= nil then config.MaxSteerAngle else 30
		local maxLength = if config.MaxLength ~= nil then config.MaxLength else 3
		assert(type(maxSteerAngle) == "number" and maxSteerAngle >= 0 and maxSteerAngle == maxSteerAngle, "wheel MaxSteerAngle must be a non-negative number")
		assert(type(maxLength) == "number" and maxLength >= 0 and maxLength == maxLength, "wheel MaxLength must be a non-negative number")

		table.insert(prepared, {
			Attachment = attachment,
			Motor = motor,
			Radius = config.Radius,
			Steered = config.Steered == true,
			MaxSteerAngle = maxSteerAngle,
			MaxLength = maxLength,
			Length = maxLength,
			Spin = 0,
		})
	end

	local self = setmetatable({
		Chassis = chassis,
		Wheels = prepared,
		Steer = 0,
		Connection = nil,
	}, WheelVisuals) :: Controller

	self.Connection = RunService.PreSimulation:Connect(function(deltaTime)
		step(self, deltaTime)
	end)

	return self
end

function WheelVisuals.SetSteer(self: Controller, value: number)
	assert(type(value) == "number" and value == value and math.abs(value) <= 1, "Steer must be between -1 and 1")
	self.Steer = value
end

function WheelVisuals.Destroy(self: Controller)
	if self.Connection then
		self.Connection:Disconnect()
		self.Connection = nil
	end
	for _, wheel: WheelState in self.Wheels do
		if wheel.Motor.Parent then
			wheel.Motor.Transform = CFrame.identity
		end
	end
	table.clear(self.Wheels)
end

return WheelVisuals
