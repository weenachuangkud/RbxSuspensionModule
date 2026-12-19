local WheelAnimator = require(script.Parent.WheelAnimator)

local Wheels = {}

local function ValidateConfig(Config)
	assert(type(Config) == "table", "Wheel config must be a table")
	assert(Config.Attachment and Config.Attachment:IsA("Attachment"), "Wheel config requires an Attachment")
	assert(Config.VectorForce and Config.VectorForce:IsA("VectorForce"), "Wheel config requires a VectorForce")
end

function Wheels.Create(Chassis, Config, Key)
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

	local Data = {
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
	}

	WheelAnimator.Create(Data, Config)
	return Data
end

function Wheels.CreateAll(Chassis, Configs, Keys)
	local Data = table.create(#Keys)

	for _, Key in Keys do
		Data[#Data + 1] = Wheels.Create(Chassis, Configs[Key], Key)
	end

	return Data
end

local function Step(Data)
	if Data.Destroyed then
		return
	end

	local Attachment = Data.Attachment
	local VectorForce = Data.VectorForce

	if not Data.Enabled or not Attachment.Parent or not VectorForce.Parent
		or not Data.Chassis.Parent then
		if VectorForce.Parent then
			VectorForce.Force = Vector3.zero
		end
		Data.IsGrounded = false
		Data.Compression = 0
		Data.Length = Data.FreeLength
		Data.Force = Vector3.zero
		Data.GroundResult = nil
		return
	end

	local Chassis = Data.Chassis
	local Direction = Chassis.CFrame:VectorToWorldSpace(Data.Direction).Unit
	local Origin = Attachment.WorldPosition
	local Result = workspace:Raycast(
		Origin,
		Direction * (Data.FreeLength + Data.GroundCheckHeight),
		Data.RaycastParams
	)

	Data.GroundResult = Result

	if not Result then
		Data.IsGrounded = false
		Data.Compression = 0
		Data.Length = Data.FreeLength
		Data.Force = Vector3.zero
		VectorForce.Force = Vector3.zero
		return
	end

	local EffectiveLength = math.clamp(
		Result.Distance - Data.GroundCheckHeight,
		Data.MinLength,
		Data.MaxLength
	)
	local Compression = math.clamp(
		Data.FreeLength - EffectiveLength,
		0,
		Data.FreeLength - Data.MinLength
	)

	local SuspensionUp = -Direction
	local PointVelocity = Chassis:GetVelocityAtPosition(Origin)
	local SuspensionVelocity = PointVelocity:Dot(SuspensionUp)
	local SpringForce = Compression * Data.Stiffness
	local DampingForce = SuspensionVelocity * Data.Damping
	local ForceMagnitude = math.clamp(SpringForce - DampingForce, 0, Data.MaxForce)
	local Force = SuspensionUp * ForceMagnitude

	Data.IsGrounded = true
	Data.Compression = Compression
	Data.Length = EffectiveLength
	Data.Force = Force
	VectorForce.Force = Force
end

function Wheels.Update(Data, DeltaTime)
	if Data.Destroyed then
		return
	end

	Step(Data)
	WheelAnimator.Update(Data, DeltaTime)
end

function Wheels.UpdateAll(WheelData, DeltaTime)
	for _, Data in WheelData do
		Wheels.Update(Data, DeltaTime)
	end
end

function Wheels.UpdateConfig(Data, Config)
	assert(type(Config) == "table", "Config must be a table")

	for Key, Value in Config do
		if Key == "Stiffness" then
			Data.Stiffness = math.max(Value, 0)
		elseif Key == "Damping" then
			Data.Damping = math.max(Value, 0)
		elseif Key == "FreeLength" then
			Data.FreeLength = math.max(Value, 0)
			Data.MinLength = math.min(Data.MinLength, Data.FreeLength)
			Data.MaxLength = math.clamp(Data.MaxLength, Data.MinLength, Data.FreeLength)
		elseif Key == "MinLength" then
			Data.MinLength = math.clamp(Value, 0, Data.FreeLength)
		elseif Key == "MaxLength" then
			Data.MaxLength = math.clamp(Value, Data.MinLength, Data.FreeLength)
		elseif Key == "GroundCheckHeight" then
			Data.GroundCheckHeight = math.max(Value, 0.1)
		elseif Key == "MaxForce" then
			Data.MaxForce = math.max(Value, 0)
		elseif Key == "Direction" and typeof(Value) == "Vector3" and Value.Magnitude > 0 then
			Data.Direction = Value.Unit
		elseif Key == "RaycastParams" then
			Data.RaycastParams = Value
		elseif Key == "Enabled" then
			Wheels.SetEnabled(Data, Value)
		end
	end

	WheelAnimator.UpdateConfig(Data, Config)
end

function Wheels.SetEnabled(Data, Enabled)
	Data.Enabled = Enabled
	if not Enabled then
		if Data.VectorForce.Parent then
			Data.VectorForce.Force = Vector3.zero
		end
		Data.IsGrounded = false
		Data.Compression = 0
		Data.Length = Data.FreeLength
		Data.Force = Vector3.zero
		Data.GroundResult = nil
	end
end

function Wheels.Read(Data)
	return table.freeze({
		Key = Data.Key,
		Attachment = Data.Attachment,
		VectorForce = Data.VectorForce,
		IsGrounded = Data.IsGrounded,
		Compression = Data.Compression,
		Length = Data.Length,
		Force = Data.Force,
		GroundResult = Data.GroundResult,
		Enabled = Data.Enabled,
	})
end

function Wheels.Destroy(Data)
	if Data.Destroyed then
		return
	end

	if Data.VectorForce.Parent then
		Data.VectorForce.Force = Vector3.zero
	end
	WheelAnimator.Reset(Data)
	Data.Destroyed = true
end

return Wheels
