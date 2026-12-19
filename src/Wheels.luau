local WheelAnimator = require(script.Parent.WheelAnimator)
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
		GroundCheckHeight = math.max(Config.GroundCheckHeight or 0.1, 0.1),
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
		DebugFolder = nil,
		DebugRay = nil,
		DebugHit = nil,
		DebugLabel = nil,
		DebugOrigin = Vector3.zero,
		DebugEnd = Vector3.zero,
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

	if Data.DebugEnabled then
		Wheels.UpdateDebug(Data)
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
		Wheels.UpdateDebug(Data)
		return
	end

	local Chassis: BasePart = Data.Chassis
	local Direction: Vector3 = Chassis.CFrame:VectorToWorldSpace(Data.Direction).Unit
	local Origin: Vector3 = Data.ForceAttachment.WorldPosition - Direction * Data.GroundCheckHeight
	local CastDirection: Vector3 = Direction * (Data.FreeLength + Data.GroundCheckHeight)
	local Result: RaycastResult? = workspace:Raycast(
		Origin,
		CastDirection,
		Data.RaycastParams
	)

	Data.GroundResult = Result
	Data.DebugOrigin = Origin
	Data.DebugEnd = Origin + CastDirection

	if not Result then
		Data.IsGrounded = false
		Data.Compression = 0
		Data.Length = Data.FreeLength
		Data.Force = Vector3.zero
		VectorForce.Force = Vector3.zero
		Wheels.UpdateDebug(Data)
		return
	end

	local EffectiveLength: number = math.clamp(
		Result.Distance - Data.GroundCheckHeight,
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
	Wheels.UpdateDebug(Data)
end

function Wheels.SetDebugEnabled(Data: WheelData, Enabled: boolean)
	Data.DebugEnabled = Enabled

	if not Enabled then
		if Data.DebugFolder then
			Data.DebugFolder:Destroy()
			Data.DebugFolder = nil
			Data.DebugRay = nil
			Data.DebugHit = nil
			Data.DebugLabel = nil
		end
		return
	end

	if Data.DebugFolder then
		return
	end

	local Folder: Folder = Instance.new("Folder")
	Folder.Name = "SuspensionDebug_" .. tostring(Data.Key or "Wheel")
	Folder.Parent = workspace

	local Ray: Part = Instance.new("Part")
	Ray.Name = "GroundCheckRay"
	Ray.Anchored = true
	Ray.CanCollide = false
	Ray.CanTouch = false
	Ray.CanQuery = false
	Ray.CastShadow = false
	Ray.Material = Enum.Material.Neon
	Ray.Size = Vector3.new(0.04, 1, 0.04)
	Ray.Parent = Folder

	local Hit: Part = Instance.new("Part")
	Hit.Name = "GroundHit"
	Hit.Shape = Enum.PartType.Ball
	Hit.Anchored = true
	Hit.CanCollide = false
	Hit.CanTouch = false
	Hit.CanQuery = false
	Hit.CastShadow = false
	Hit.Material = Enum.Material.Neon
	Hit.Size = Vector3.new(0.2, 0.2, 0.2)
	Hit.Parent = Folder

	local Billboard: BillboardGui = Instance.new("BillboardGui")
	Billboard.Name = "SuspensionInfo"
	Billboard.Size = UDim2.fromOffset(150, 52)
	Billboard.StudsOffset = Vector3.new(0, 0.45, 0)
	Billboard.AlwaysOnTop = true
	Billboard.Adornee = Hit
	Billboard.Parent = Folder

	local Label: TextLabel = Instance.new("TextLabel")
	Label.BackgroundTransparency = 1
	Label.Size = UDim2.fromScale(1, 1)
	Label.Font = Enum.Font.Code
	Label.TextSize = 12
	Label.TextColor3 = Color3.new(1, 1, 1)
	Label.TextStrokeTransparency = 0.35
	Label.TextWrapped = true
	Label.Parent = Billboard

	Data.DebugFolder = Folder
	Data.DebugRay = Ray
	Data.DebugHit = Hit
	Data.DebugLabel = Billboard
end

function Wheels.UpdateDebug(Data: WheelData)
	local Ray: Part? = Data.DebugRay
	local Hit: Part? = Data.DebugHit
	local Label: TextLabel? = Data.DebugLabel and Data.DebugLabel:FindFirstChildOfClass("TextLabel")
	if not Ray or not Hit or not Label then
		return
	end

	local Difference: Vector3 = Data.DebugEnd - Data.DebugOrigin
	local Distance: number = Difference.Magnitude
	Ray.Size = Vector3.new(0.04, Distance, 0.04)
	Ray.CFrame = CFrame.lookAt(Data.DebugOrigin + Difference * 0.5, Data.DebugEnd)
		* CFrame.Angles(math.pi / 2, 0, 0)
	Ray.Color = Data.GroundResult and Color3.fromRGB(50, 220, 100)
		or Color3.fromRGB(235, 65, 65)

	if Data.GroundResult then
		Hit.Transparency = 0
		Hit.Position = Data.GroundResult.Position
		Hit.Color = Color3.fromRGB(255, 205, 55)
	else
		Hit.Transparency = 1
	end

	Label.Text = string.format("%s | %s\nLength: %.2f  Compression: %.2f\nForce: %.0f",
		tostring(Data.Key or "Wheel"),
		Data.IsGrounded and "Grounded" or "Airborne",
		Data.Length,
		Data.Compression,
		Data.Force.Magnitude
	)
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
	if Config.GroundCheckHeight ~= nil then
		Data.GroundCheckHeight = math.max(Config.GroundCheckHeight, 0.1)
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
