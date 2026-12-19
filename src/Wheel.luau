local WheelAnimator = require(script.Parent.WheelAnimator)

local Wheel = {}
Wheel.__index = Wheel

local function ValidateConfig(Config)
	assert(type(Config) == "table", "Wheel config must be a table")
	assert(Config.Attachment and Config.Attachment:IsA("Attachment"), "Wheel config requires an Attachment")
	assert(Config.VectorForce and Config.VectorForce:IsA("VectorForce"), "Wheel config requires a VectorForce")
end

function Wheel.new(Chassis, Config, Key)
	assert(Chassis and Chassis:IsA("BasePart"), "Chassis must be a BasePart")
	ValidateConfig(Config)

	local RaycastParamsObject = Config.RaycastParams
	if not RaycastParamsObject then
		RaycastParamsObject = RaycastParams.new()
		RaycastParamsObject.FilterType = Enum.RaycastFilterType.Exclude
		RaycastParamsObject.FilterDescendantsInstances = { Chassis }
	end

	local FreeLength = math.max(Config.FreeLength or 2, 0)
	local MinLength = math.clamp(Config.MinLength or 0, 0, FreeLength)

	local self = setmetatable({
		Key = Key,
		Chassis = Chassis,
		Attachment = Config.Attachment,
		VectorForce = Config.VectorForce,
		RaycastParams = RaycastParamsObject,
		Direction = (Config.Direction and Config.Direction.Magnitude > 0)
			and Config.Direction.Unit or Vector3.new(0, -1, 0),

		FreeLength = FreeLength,
		MinLength = MinLength,
		MaxLength = math.clamp(Config.MaxLength or FreeLength, MinLength, FreeLength),
		GroundCheckHeight = math.max(Config.GroundCheckHeight or 0.1, 0.1),
		Stiffness = math.max(Config.Stiffness or 4000, 0),
		Damping = math.max(Config.Damping or 600, 0),
		MaxForce = math.max(Config.MaxForce or math.huge, 0),
		Enabled = Config.Enabled ~= false,

		IsGrounded = false,
		Compression = 0,
		Length = FreeLength,
		Force = Vector3.zero,
		GroundResult = nil,
		Destroyed = false,
	}, Wheel)

	WheelAnimator.Create(self, Config)
	return self
end

function Wheel:Step()
	if self.Destroyed then
		return
	end

	local Attachment = self.Attachment
	local VectorForce = self.VectorForce

	if not self.Enabled or not Attachment.Parent or not VectorForce.Parent
		or not self.Chassis.Parent then
		if VectorForce.Parent then
			VectorForce.Force = Vector3.zero
		end
		self.IsGrounded = false
		self.Compression = 0
		self.Length = self.FreeLength
		self.Force = Vector3.zero
		self.GroundResult = nil
		return
	end

	local Chassis = self.Chassis
	local Direction = Chassis.CFrame:VectorToWorldSpace(self.Direction).Unit
	local Origin = Attachment.WorldPosition
	local Result = workspace:Raycast(
		Origin,
		Direction * (self.FreeLength + self.GroundCheckHeight),
		self.RaycastParams
	)

	self.GroundResult = Result

	if not Result then
		self.IsGrounded = false
		self.Compression = 0
		self.Length = self.FreeLength
		self.Force = Vector3.zero
		VectorForce.Force = Vector3.zero
		return
	end

	local EffectiveLength = math.clamp(
		Result.Distance - self.GroundCheckHeight,
		self.MinLength,
		self.MaxLength
	)
	local Compression = math.clamp(
		self.FreeLength - EffectiveLength,
		0,
		self.FreeLength - self.MinLength
	)

	local SuspensionUp = -Direction
	local PointVelocity = Chassis:GetVelocityAtPosition(Origin)
	local SuspensionVelocity = PointVelocity:Dot(SuspensionUp)
	local SpringForce = Compression * self.Stiffness
	local DampingForce = SuspensionVelocity * self.Damping
	local ForceMagnitude = math.clamp(SpringForce - DampingForce, 0, self.MaxForce)
	local Force = SuspensionUp * ForceMagnitude

	self.IsGrounded = true
	self.Compression = Compression
	self.Length = EffectiveLength
	self.Force = Force
	VectorForce.Force = Force
end

function Wheel:Update(DeltaTime)
	self:Step()
	WheelAnimator.Update(self, DeltaTime)
end

function Wheel:UpdateConfig(Config)
	assert(type(Config) == "table", "Config must be a table")

	for Key, Value in Config do
		if Key == "Stiffness" then
			self.Stiffness = math.max(Value, 0)
		elseif Key == "Damping" then
			self.Damping = math.max(Value, 0)
		elseif Key == "FreeLength" then
			self.FreeLength = math.max(Value, 0)
			self.MinLength = math.min(self.MinLength, self.FreeLength)
			self.MaxLength = math.clamp(self.MaxLength, self.MinLength, self.FreeLength)
		elseif Key == "MinLength" then
			self.MinLength = math.clamp(Value, 0, self.FreeLength)
		elseif Key == "MaxLength" then
			self.MaxLength = math.clamp(Value, self.MinLength, self.FreeLength)
		elseif Key == "GroundCheckHeight" then
			self.GroundCheckHeight = math.max(Value, 0.1)
		elseif Key == "MaxForce" then
			self.MaxForce = math.max(Value, 0)
		elseif Key == "Direction" and typeof(Value) == "Vector3" and Value.Magnitude > 0 then
			self.Direction = Value.Unit
		elseif Key == "RaycastParams" then
			self.RaycastParams = Value
		elseif Key == "Enabled" then
			self:SetEnabled(Value)
		end
	end

	WheelAnimator.UpdateConfig(self, Config)
end

function Wheel:SetEnabled(Enabled)
	self.Enabled = Enabled
	if not Enabled then
		if self.VectorForce.Parent then
			self.VectorForce.Force = Vector3.zero
		end
		self.IsGrounded = false
		self.Compression = 0
		self.Length = self.FreeLength
		self.Force = Vector3.zero
		self.GroundResult = nil
	end
end

function Wheel:Read()
	return table.freeze({
		Key = self.Key,
		Attachment = self.Attachment,
		VectorForce = self.VectorForce,
		IsGrounded = self.IsGrounded,
		Compression = self.Compression,
		Length = self.Length,
		Force = self.Force,
		GroundResult = self.GroundResult,
		Enabled = self.Enabled,
	})
end

function Wheel:Destroy()
	if self.Destroyed then
		return
	end

	if self.VectorForce.Parent then
		self.VectorForce.Force = Vector3.zero
	end
	WheelAnimator.Reset(self)
	self.Destroyed = true
end

return Wheel
