local WheelAnimator = require(script.Parent.WheelAnimator)
local SuspensionDebug = require(script.Parent.SuspensionDebug)
local TypeDef = require(script.Parent.TypeDef)

type WheelConfig = TypeDef.WheelConfig
type CollectionConfig = TypeDef.CollectionConfig
type CollectionData = TypeDef.CollectionData
type WheelSelector = TypeDef.WheelSelector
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
		FrictionEnabled = not (Config.Friction and Config.Friction.Enabled == false),
		SideGrip = math.max(Config.Friction and Config.Friction.SideGrip or 1, 0),
		SideStiffness = math.max(Config.Friction and Config.Friction.SideStiffness or 1000, 0),
		FrictionAttachment = nil,
		FrictionVectorForce = nil,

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

	if Data.FrictionEnabled then
		local FrictionAttachment = Instance.new("Attachment")
		FrictionAttachment.Name = "SideGripAttachment"
		FrictionAttachment.Parent = Chassis

		local FrictionVectorForce = Instance.new("VectorForce")
		FrictionVectorForce.Name = "SideGripForce"
		FrictionVectorForce.Attachment0 = FrictionAttachment
		FrictionVectorForce.RelativeTo = Enum.ActuatorRelativeTo.World
		FrictionVectorForce.ApplyAtCenterOfMass = true
		FrictionVectorForce.Parent = Chassis

		Data.FrictionAttachment = FrictionAttachment
		Data.FrictionVectorForce = FrictionVectorForce
	end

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

local function ClearSideGrip(Data: WheelData)
	if Data.FrictionVectorForce and Data.FrictionVectorForce.Parent then
		Data.FrictionVectorForce.Force = Vector3.zero
	end
end

local function ResetGroundState(Data: WheelData)
	ClearSideGrip(Data)
	Data.IsGrounded = false
	Data.Compression = 0
	Data.Length = Data.FreeLength
	Data.Force = Vector3.zero
	Data.GroundResult = nil

	if Data.VectorForce.Parent then
		Data.VectorForce.Force = Vector3.zero
	end

	SuspensionDebug.Update(Data)
end

local function GetGroundResult(Data: WheelData, Direction: Vector3, Origin: Vector3): RaycastResult?
	local CastDirection = Direction * (Data.MaxLength + Data.WheelRadius)
	return workspace:Raycast(Origin, CastDirection, Data.RaycastParams)
end

local function ApplySideGrip(Data: WheelData, Result: RaycastResult)
	local FrictionVectorForce = Data.FrictionVectorForce
	local FrictionAttachment = Data.FrictionAttachment
	if not Data.FrictionEnabled or not FrictionVectorForce or not FrictionAttachment
		or not FrictionVectorForce.Parent then
		return
	end

	local NormalLoad = math.max(Data.Force:Dot(Result.Normal), 0)
	local SideDirection = Data.Attachment.WorldCFrame.RightVector
	SideDirection -= Result.Normal * SideDirection:Dot(Result.Normal)
	if SideDirection.Magnitude < 0.001 then
		SideDirection = Data.Chassis.CFrame.RightVector
		SideDirection -= Result.Normal * SideDirection:Dot(Result.Normal)
	end
	if SideDirection.Magnitude < 0.001 then
		ClearSideGrip(Data)
		return
	end
	SideDirection = SideDirection.Unit

	local Chassis = Data.Chassis
	local ContactOffset = Result.Position - Chassis.AssemblyCenterOfMass
	local ContactVelocity = Chassis.AssemblyLinearVelocity
		+ Chassis.AssemblyAngularVelocity:Cross(ContactOffset)
	local SideVelocity = ContactVelocity:Dot(SideDirection)
	local MaximumForce = Data.SideGrip * NormalLoad
	local SideForce = math.clamp(-SideVelocity * Data.SideStiffness, -MaximumForce, MaximumForce)

	FrictionAttachment.CFrame = Data.Chassis.CFrame:ToObjectSpace(CFrame.new(Result.Position))
	FrictionVectorForce.Force = SideDirection * SideForce
end

local function ApplySuspensionForce(Data: WheelData, Direction: Vector3, Result: RaycastResult)
	local EffectiveLength = math.clamp(
		Result.Distance - Data.WheelRadius,
		Data.MinLength,
		Data.MaxLength
	)
	local Compression = math.clamp(
		Data.FreeLength - EffectiveLength,
		0,
		Data.FreeLength - Data.MinLength
	)

	local SuspensionUp = -Direction
	local ForceOrigin = Data.ForceAttachment.WorldPosition
	local PointVelocity = Data.Chassis:GetVelocityAtPosition(ForceOrigin)
	local SuspensionVelocity = PointVelocity:Dot(SuspensionUp)
	local SpringForce = Compression * Data.Stiffness
	local DampingForce = SuspensionVelocity * Data.Damping
	local ForceMagnitude = math.clamp(SpringForce - DampingForce, 0, Data.MaxForce)
	local Force = SuspensionUp * ForceMagnitude

	Data.IsGrounded = true
	Data.Compression = Compression
	Data.Length = EffectiveLength
	Data.Force = Force
	Data.VectorForce.Force = Force
	ApplySideGrip(Data, Result)
	SuspensionDebug.Update(Data)
end

local function Step(Data: WheelData)
	if Data.Destroyed then
		return
	end

	local Attachment = Data.Attachment
	local VectorForce = Data.VectorForce

	if not Data.Enabled or not Attachment.Parent or not VectorForce.Parent or not Data.Chassis.Parent then
		ResetGroundState(Data)
		return
	end

	local Chassis = Data.Chassis
	local Direction = Chassis.CFrame:VectorToWorldSpace(Data.Direction).Unit
	local Origin = Data.ForceAttachment.WorldPosition
	local Result = GetGroundResult(Data, Direction, Origin)

	Data.GroundResult = Result
	SuspensionDebug.Update(Data, Origin, Direction)

	if not Result then
		ResetGroundState(Data, true)
		return
	end

	ApplySuspensionForce(Data, Direction, Result)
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
	if Config.Friction then
		Data.FrictionEnabled = Config.Friction.Enabled ~= false
		if Config.Friction.SideGrip ~= nil then
			Data.SideGrip = math.max(Config.Friction.SideGrip, 0)
		end
		if Config.Friction.SideStiffness ~= nil then
			Data.SideStiffness = math.max(Config.Friction.SideStiffness, 0)
		end

		if Data.FrictionEnabled and not Data.FrictionVectorForce then
			local FrictionAttachment = Instance.new("Attachment")
			FrictionAttachment.Name = "SideGripAttachment"
			FrictionAttachment.Parent = Data.Chassis

			local FrictionVectorForce = Instance.new("VectorForce")
			FrictionVectorForce.Name = "SideGripForce"
			FrictionVectorForce.Attachment0 = FrictionAttachment
			FrictionVectorForce.RelativeTo = Enum.ActuatorRelativeTo.World
			FrictionVectorForce.ApplyAtCenterOfMass = true
			FrictionVectorForce.Parent = Data.Chassis

			Data.FrictionAttachment = FrictionAttachment
			Data.FrictionVectorForce = FrictionVectorForce
		elseif not Data.FrictionEnabled then
			ClearSideGrip(Data)
		end
	end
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
		ClearSideGrip(Data)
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
	if Data.FrictionVectorForce then
		Data.FrictionVectorForce:Destroy()
		Data.FrictionVectorForce = nil
	end
	if Data.FrictionAttachment then
		Data.FrictionAttachment:Destroy()
		Data.FrictionAttachment = nil
	end

	WheelAnimator.Reset(Data)
	Data.Destroyed = true
end

-- Collection management is kept here so the public entry point stays thin.
local Collections: {[number]: CollectionData} = {}
local NextWheelsID = 0
local DebugEnabled = false

local function GetCollection(WheelsID: number): CollectionData
	local Data = Collections[WheelsID]
	assert(Data, "Invalid WheelsID")
	return Data
end

local function ResolveWheel(Data: CollectionData, Selector: WheelSelector): (WheelData?, number?)
	-- Numeric selectors are array indices. String selectors are wheel keys.
	if type(Selector) == "number" then
		if Selector % 1 ~= 0 or Selector < 1 or Selector > Data.Count then
			return nil, nil
		end
		return Data.Wheels[Selector], Selector
	end

	for Index, Wheel in Data.Wheels do
		if Wheel.Key == Selector then
			return Wheel, Index
		end
	end

	return nil, nil
end

local function AddWheel(Data: CollectionData, Key: WheelSelector, Config: WheelConfig): number
	assert(type(Key) == "string" or (type(Key) == "number" and Key % 1 == 0),
		"Wheel key must be a string or integer")

	if type(Key) == "string" then
		for _, Wheel in Data.Wheels do
			assert(Wheel.Key ~= Key, "A wheel with this key already exists")
		end
	end

	local NewWheel = Wheels.Create(Data.Chassis, Config, Key)
	if DebugEnabled then
		Wheels.SetDebugEnabled(NewWheel, true)
	end

	Data.Wheels[#Data.Wheels + 1] = NewWheel
	Data.Count += 1
	return Data.Count
end

local function RemoveWheel(Data: CollectionData, Index: number): boolean
	local Target = Data.Wheels[Index]
	if not Target then
		return false
	end

	Wheels.Destroy(Target)

	local LastIndex = Data.Count
	if Index ~= LastIndex then
		Data.Wheels[Index] = Data.Wheels[LastIndex]
	end

	Data.Wheels[LastIndex] = nil
	Data.Count -= 1
	return true
end

function Wheels.CreateWheels(Config: CollectionConfig): number
	assert(Config.Chassis and Config.Chassis:IsA("BasePart"), "Config.Chassis must be a BasePart")
	assert(type(Config.Wheels) == "table", "Config.Wheels must be a table")

	local Data: CollectionData = {
		Chassis = Config.Chassis,
		Wheels = {},
		Count = 0,
	}

	local Keys: {WheelSelector} = {}
	for Key in Config.Wheels do
		Keys[#Keys + 1] = Key
	end

	table.sort(Keys, function(A, B)
		if type(A) == type(B) then
			return A < B
		end
		return type(A) == "number"
	end)

	Data.Wheels = Wheels.CreateAll(Data.Chassis, Config.Wheels, Keys)
	Data.Count = #Data.Wheels

	if DebugEnabled then
		for _, Wheel in Data.Wheels do
			Wheels.SetDebugEnabled(Wheel, true)
		end
	end

	NextWheelsID += 1
	local WheelsID = NextWheelsID
	Collections[WheelsID] = Data
	return WheelsID
end

function Wheels.DeleteWheels(WheelsID: number): boolean
	local Data = GetCollection(WheelsID)
	for Index = Data.Count, 1, -1 do
		RemoveWheel(Data, Index)
	end
	Collections[WheelsID] = nil
	return true
end

function Wheels.CreateWheel(WheelsID: number, Key: WheelSelector, Config: WheelConfig): number
	return AddWheel(GetCollection(WheelsID), Key, Config)
end

function Wheels.DeleteWheel(WheelsID: number, Selector: WheelSelector): boolean
	local Data = GetCollection(WheelsID)
	local _, Index = ResolveWheel(Data, Selector)
	if not Index then
		return false
	end
	return RemoveWheel(Data, Index)
end

function Wheels.UpdateWheel(WheelsID: number, Selector: WheelSelector, Config: WheelConfig): boolean
	local Data = GetCollection(WheelsID)
	local Target = ResolveWheel(Data, Selector)
	if not Target then
		return false
	end
	Wheels.UpdateConfig(Target, Config)
	return true
end

function Wheels.SetAllDebugEnabled(Enabled: boolean)
	DebugEnabled = Enabled
	for _, Collection in Collections do
		for _, Wheel in Collection.Wheels do
			Wheels.SetDebugEnabled(Wheel, Enabled)
		end
	end
end

function Wheels.SetWheelDebugEnabled(WheelsID: number, Selector: WheelSelector, Enabled: boolean): boolean
	local Target = ResolveWheel(GetCollection(WheelsID), Selector)
	if not Target then
		return false
	end
	Wheels.SetDebugEnabled(Target, Enabled)
	return true
end

function Wheels.SetWheelEnabled(WheelsID: number, Selector: WheelSelector, Enabled: boolean): boolean
	local Target = ResolveWheel(GetCollection(WheelsID), Selector)
	if not Target then
		return false
	end
	Wheels.SetEnabled(Target, Enabled)
	return true
end

function Wheels.GetViews()
	return setmetatable({}, {
		__index = function(_, WheelsID: number)
			local Data = Collections[WheelsID]
			if not Data then
				return nil
			end

			return setmetatable({}, {
				__index = function(_, Selector)
					if Selector == "WheelCount" then
						return Data.Count
					end

					local Target = ResolveWheel(Data, Selector)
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
end

function Wheels.UpdateCollections(DeltaTime: number)
	for _, Collection in Collections do
		local Chassis = Collection.Chassis
		if Chassis and Chassis.Parent then
			Wheels.UpdateAll(Collection.Wheels, DeltaTime)
		end
	end
end

function Wheels.ClearForces()
	for _, Collection in Collections do
		for _, Wheel in Collection.Wheels do
			if Wheel.VectorForce.Parent then
				Wheel.VectorForce.Force = Vector3.zero
			end
		end
	end
end

return Wheels
