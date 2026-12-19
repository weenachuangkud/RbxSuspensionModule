local WheelAnimator = require(script.Parent.WheelAnimator)
local SuspensionDebug = require(script.Parent.SuspensionDebug)
local TypeDef = require(script.Parent.TypeDef)

type WheelConfig = TypeDef.WheelConfig
type WheelData = TypeDef.WheelData
type WheelReadData = TypeDef.WheelReadData
type WheelConfigMap = TypeDef.WheelConfigMap
type AnimatorData = TypeDef.AnimatorData

local Wheels = {}

local function ValidateConfig(Config: WheelConfig)
	assert(Config.Attachment and Config.Attachment:IsA("Attachment"), "Wheel config requires an Attachment")
	assert(Config.VectorForce and Config.VectorForce:IsA("VectorForce"), "Wheel config requires a VectorForce")
end

function Wheels.Create(Chassis: BasePart, Config: WheelConfig, Key: string | number?): WheelData
	assert(Chassis and Chassis:IsA("BasePart"), "Chassis must be a BasePart")
	ValidateConfig(Config)

	local RaycastParamsObject: RaycastParams = Config.RaycastParams or RaycastParams.new()
	if not Config.RaycastParams then
		RaycastParamsObject.FilterType = Enum.RaycastFilterType.Exclude
		RaycastParamsObject.FilterDescendantsInstances = { Chassis }
	end

	local FreeLength: number = math.max(Config.FreeLength or 2, 0)
	local MinLength: number = math.clamp(Config.MinLength or 0, 0, FreeLength)

	local Data: WheelData = {
		Key = Key,
		Chassis = Chassis,
		Attachment = Config.Attachment,
		VectorForce = Config.VectorForce,
		ForceAttachment = Config.Attachment,
		CreatedForceAttachment = nil,
		OriginalForceAttachment = Config.VectorForce.Attachment0,
		OriginalRelativeTo = Config.VectorForce.RelativeTo,
		OriginalApplyAtCenterOfMass = Config.VectorForce.ApplyAtCenterOfMass,
		RaycastParams = RaycastParamsObject,
		Direction = (Config.Direction and Config.Direction.Magnitude > 0)
			and Config.Direction.Unit or Vector3.new(0, -1, 0),

		FreeLength = FreeLength,
		MinLength = MinLength,
		MaxLength = math.clamp(Config.MaxLength or FreeLength, MinLength, FreeLength),
		WheelRadius = math.max(Config.WheelRadius or 1, 0.001),
		Stiffness = math.max(Config.Stiffness or 4000, 0),
		Damping = math.max(Config.Damping or 600, 0),
		MaxForce = math.max(Config.MaxForce or math.huge, 0),
		Enabled = Config.Enabled ~= false,
		DebugEnabled = false,

		IsGrounded = false,
		Compression = 0,
		Length = FreeLength,
		Force = Vector3.zero,
		GroundResult = nil,
		Animator = nil,
		Debug = nil,
		Destroyed = false,
	}

	-- Apply suspension forces to the chassis assembly, even when the wheel
	-- attachment belongs to a separate wheel assembly.
	local AttachmentPart: BasePart? = Config.Attachment:FindFirstAncestorWhichIsA("BasePart")
	assert(AttachmentPart, "Wheel Attachment must be parented to a BasePart")

	if AttachmentPart.AssemblyRootPart ~= Chassis.AssemblyRootPart then
		local ForceAttachment: Attachment = Instance.new("Attachment")
		ForceAttachment.Name = "SuspensionForceAttachment"
		ForceAttachment.CFrame = Chassis.CFrame:ToObjectSpace(Config.Attachment.WorldCFrame)
		ForceAttachment.Parent = Chassis

		Data.ForceAttachment = ForceAttachment
		Data.CreatedForceAttachment = ForceAttachment
	end

	Config.VectorForce.Attachment0 = Data.ForceAttachment
	Config.VectorForce.RelativeTo = Enum.ActuatorRelativeTo.World
	Config.VectorForce.ApplyAtCenterOfMass = false

	WheelAnimator.Create(Data, Config)
	return Data
end

function Wheels.CreateAll(Chassis: BasePart, Configs: WheelConfigMap, Keys: {string | number}): {WheelData}
	local Data: {WheelData} = table.create(#Keys)

	for _, Key: string | number in Keys do
		Data[#Data + 1] = Wheels.Create(Chassis, Configs[Key], Key)
	end

	return Data
end

local function Step(Data: WheelData)
	if Data.Destroyed then
		return
	end

	local Attachment: Attachment = Data.Attachment
	local VectorForce: VectorForce = Data.VectorForce

	if not Data.Enabled or not Attachment.Parent or not VectorForce.Parent or not Data.Chassis.Parent then
		if VectorForce.Parent then
			VectorForce.Force = Vector3.zero
		end
		Data.IsGrounded = false
		Data.Compression = 0
		Data.Length = Data.FreeLength
		Data.Force = Vector3.zero
		Data.GroundResult = nil
		SuspensionDebug.Update(Data)
		return
	end

	local Chassis: BasePart = Data.Chassis
	local Direction: Vector3 = Chassis.CFrame:VectorToWorldSpace(Data.Direction).Unit
	local Origin: Vector3 = Data.ForceAttachment.WorldPosition
	local CastDirection: Vector3 = Direction * (Data.MaxLength + Data.WheelRadius)
	local Result: RaycastResult? = workspace:Raycast(
		Origin,
		CastDirection,
		Data.RaycastParams
	)

	Data.GroundResult = Result
	SuspensionDebug.Update(Data, Origin, Origin + CastDirection)

	if not Result then
		Data.IsGrounded = false
		Data.Compression = 0
		Data.Length = Data.FreeLength
		Data.Force = Vector3.zero
		VectorForce.Force = Vector3.zero
		SuspensionDebug.Update(Data)
		return
	end

	local EffectiveLength: number = math.clamp(
		Result.Distance - Data.WheelRadius,
		Data.MinLength,
		Data.MaxLength
	)
	local Compression: number = math.clamp(
		Data.FreeLength - EffectiveLength,
		0,
		Data.FreeLength - Data.MinLength
	)

	local SuspensionUp: Vector3 = -Direction
	local ForceOrigin: Vector3 = Data.ForceAttachment.WorldPosition
	local PointVelocity: Vector3 = Chassis:GetVelocityAtPosition(ForceOrigin)
	local SuspensionVelocity: number = PointVelocity:Dot(SuspensionUp)
	local SpringForce: number = Compression * Data.Stiffness
	local DampingForce: number = SuspensionVelocity * Data.Damping
	local ForceMagnitude: number = math.clamp(SpringForce - DampingForce, 0, Data.MaxForce)
	local Force: Vector3 = SuspensionUp * ForceMagnitude

	Data.IsGrounded = true
	Data.Compression = Compression
	Data.Length = EffectiveLength
	Data.Force = Force
	VectorForce.Force = Force
	SuspensionDebug.Update(Data)
end

function Wheels.SetDebugEnabled(Data: WheelData, Enabled: boolean)
	Data.DebugEnabled = Enabled
	SuspensionDebug.SetEnabled(Data, Enabled)
end

function Wheels.Update(Data: WheelData, DeltaTime: number)
	if Data.Destroyed then
		return
	end

	Step(Data)
	WheelAnimator.Update(Data, DeltaTime)
end

function Wheels.UpdateAll(WheelDataArray: {WheelData}, DeltaTime: number)
	for _, Data: WheelData in WheelDataArray do
		Wheels.Update(Data, DeltaTime)
	end
end

function Wheels.UpdateConfig(Data: WheelData, Config: WheelConfig)
	if Config.Stiffness ~= nil then
		Data.Stiffness = math.max(Config.Stiffness, 0)
	end
	if Config.Damping ~= nil then
		Data.Damping = math.max(Config.Damping, 0)
	end
	if Config.FreeLength ~= nil then
		Data.FreeLength = math.max(Config.FreeLength, 0)
		Data.MinLength = math.min(Data.MinLength, Data.FreeLength)
		Data.MaxLength = math.clamp(Data.MaxLength, Data.MinLength, Data.FreeLength)
	end
	if Config.MinLength ~= nil then
		Data.MinLength = math.clamp(Config.MinLength, 0, Data.FreeLength)
	end
	if Config.MaxLength ~= nil then
		Data.MaxLength = math.clamp(Config.MaxLength, Data.MinLength, Data.FreeLength)
	end
	if Config.WheelRadius ~= nil then
		Data.WheelRadius = math.max(Config.WheelRadius, 0.001)
	end
	if Config.MaxForce ~= nil then
		Data.MaxForce = math.max(Config.MaxForce, 0)
	end
	if Config.Direction and Config.Direction.Magnitude > 0 then
		Data.Direction = Config.Direction.Unit
	end
	if Config.RaycastParams then
		Data.RaycastParams = Config.RaycastParams
	end
	if Config.Enabled ~= nil then
		Wheels.SetEnabled(Data, Config.Enabled)
	end

	WheelAnimator.UpdateConfig(Data, Config)
end

function Wheels.SetEnabled(Data: WheelData, Enabled: boolean)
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

function Wheels.Read(Data: WheelData): WheelReadData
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
		DebugEnabled = Data.DebugEnabled,
	})
end

function Wheels.Destroy(Data: WheelData)
	if Data.Destroyed then
		return
	end

	Wheels.SetDebugEnabled(Data, false)

	if Data.VectorForce.Parent then
		Data.VectorForce.Force = Vector3.zero
		Data.VectorForce.Attachment0 = Data.OriginalForceAttachment
		Data.VectorForce.RelativeTo = Data.OriginalRelativeTo
		Data.VectorForce.ApplyAtCenterOfMass = Data.OriginalApplyAtCenterOfMass
	end

	if Data.CreatedForceAttachment then
		Data.CreatedForceAttachment:Destroy()
		Data.CreatedForceAttachment = nil
	end

	WheelAnimator.Reset(Data)
	Data.Destroyed = true
end

return Wheels
