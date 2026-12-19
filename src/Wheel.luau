local Utils = require(script.Parent.Utils)
local WheelAnimator = require(script.Parent.WheelAnimator)

local Wheel = {}

local ArrayNames = {
	"Attachments", "VectorForces", "RaycastParams", "Directions",
	"FreeLengths", "MinLengths", "MaxLengths", "GroundCheckHeights",
	"Stiffnesses", "Dampings", "MaxForces", "Enabled", "IsGrounded",
	"Compressions", "Lengths", "Forces", "GroundResults", "Motors",
}

local function NewCollection(Config)
	local Data = {
		Chassis = Config.Chassis,
		Count = 0,
		Keys = {},
		KeyToIndex = {},
		Arrays = {},
	}

	for _, Name in ArrayNames do
		Data[Name] = {}
		Data.Arrays[#Data.Arrays + 1] = Data[Name]
	end

	return Data
end

local function ValidateWheelConfig(Config)
	assert(type(Config) == "table", "Wheel config must be a table")
	assert(Config.Attachment and Config.Attachment:IsA("Attachment"), "Wheel config requires an Attachment")
	assert(Config.VectorForce and Config.VectorForce:IsA("VectorForce"), "Wheel config requires a VectorForce")
end

function Wheel.CreateCollection(Config)
	assert(type(Config) == "table", "Config must be a table")
	assert(Config.Chassis and Config.Chassis:IsA("BasePart"), "Config.Chassis must be a BasePart")
	assert(type(Config.Wheels) == "table", "Config.Wheels must be a table")

	local Data = NewCollection(Config)
	local Keys = {}

	for Key in Config.Wheels do
		Keys[#Keys + 1] = Key
	end

	table.sort(Keys, function(A, B)
		if type(A) == type(B) then
			return A < B
		end
		return type(A) == "number"
	end)

	for _, Key in Keys do
		Wheel.Create(Data, Key, Config.Wheels[Key])
	end

	return Data
end

function Wheel.Create(Data, Key, Config)
	ValidateWheelConfig(Config)
	assert(type(Key) == "string" or (type(Key) == "number" and Key % 1 == 0), "Wheel key must be a string or integer")
	assert(Data.KeyToIndex[Key] == nil, "A wheel with this key already exists")

	local Index = Data.Count + 1
	local FreeLength = math.max(Config.FreeLength or 2, 0)
	local MinLength = math.clamp(Config.MinLength or 0, 0, FreeLength)
	local MaxLength = math.clamp(Config.MaxLength or FreeLength, MinLength, FreeLength)
	local Direction = Config.Direction or Vector3.new(0, -1, 0)

	Data.Count = Index
	Data.Keys[Index] = Key
	Data.KeyToIndex[Key] = Index
	Data.Attachments[Index] = Config.Attachment
	Data.VectorForces[Index] = Config.VectorForce
	local Params = Config.RaycastParams
	if not Params then
		Params = RaycastParams.new()
		Params.FilterType = Enum.RaycastFilterType.Exclude
		Params.FilterDescendantsInstances = { Data.Chassis }
	end
	Data.RaycastParams[Index] = Params
	Data.Directions[Index] = Direction.Magnitude > 0 and Direction.Unit or Vector3.new(0, -1, 0)
	Data.FreeLengths[Index] = FreeLength
	Data.MinLengths[Index] = MinLength
	Data.MaxLengths[Index] = MaxLength
	Data.GroundCheckHeights[Index] = math.max(Config.GroundCheckHeight or 0.1, 0.1)
	Data.Stiffnesses[Index] = math.max(Config.Stiffness or 4000, 0)
	Data.Dampings[Index] = math.max(Config.Damping or 600, 0)
	Data.MaxForces[Index] = math.max(Config.MaxForce or math.huge, 0)
	Data.Enabled[Index] = Config.Enabled ~= false
	Data.IsGrounded[Index] = false
	Data.Compressions[Index] = 0
	Data.Lengths[Index] = FreeLength
	Data.Forces[Index] = Vector3.zero
	Data.GroundResults[Index] = nil
	WheelAnimator.Create(Data, Index, Config)

	return Index
end

function Wheel.Delete(Data, Selector)
	local Index = Utils.ResolveIndex(Data, Selector)
	if not Index then
		return false
	end

	local VectorForce = Data.VectorForces[Index]
	if VectorForce.Parent then
		VectorForce.Force = Vector3.zero
	end
	WheelAnimator.Reset(Data, Index)

	Utils.RemoveIndex(Data, Index)
	return true
end

function Wheel.UpdateConfig(Data, Selector, Config)
	local Index = Utils.ResolveIndex(Data, Selector)
	if not Index then
		return false
	end

	for Key, Value in Config do
		if Key == "Stiffness" then
			Data.Stiffnesses[Index] = math.max(Value, 0)
		elseif Key == "Damping" then
			Data.Dampings[Index] = math.max(Value, 0)
		elseif Key == "FreeLength" then
			Data.FreeLengths[Index] = math.max(Value, 0)
			Data.MinLengths[Index] = math.min(Data.MinLengths[Index], Data.FreeLengths[Index])
			Data.MaxLengths[Index] = math.clamp(Data.MaxLengths[Index], Data.MinLengths[Index], Data.FreeLengths[Index])
		elseif Key == "MinLength" then
			Data.MinLengths[Index] = math.clamp(Value, 0, Data.FreeLengths[Index])
		elseif Key == "MaxLength" then
			Data.MaxLengths[Index] = math.clamp(Value, Data.MinLengths[Index], Data.FreeLengths[Index])
		elseif Key == "GroundCheckHeight" then
			Data.GroundCheckHeights[Index] = math.max(Value, 0.1)
		elseif Key == "MaxForce" then
			Data.MaxForces[Index] = math.max(Value, 0)
		elseif Key == "Direction" and typeof(Value) == "Vector3" and Value.Magnitude > 0 then
			Data.Directions[Index] = Value.Unit
		elseif Key == "RaycastParams" then
			Data.RaycastParams[Index] = Value
		elseif Key == "Enabled" then
			Data.Enabled[Index] = Value
		end
	end

	WheelAnimator.UpdateConfig(Data, Index, Config)
	return true
end

function Wheel.SetEnabled(Data, Selector, Enabled)
	local Index = Utils.ResolveIndex(Data, Selector)
	if not Index then
		return false
	end

	Data.Enabled[Index] = Enabled
	if not Enabled then
		Data.VectorForces[Index].Force = Vector3.zero
		Data.IsGrounded[Index] = false
		Data.Compressions[Index] = 0
		Data.Forces[Index] = Vector3.zero
	end

	return true
end

function Wheel.Step(Data, Index)
	local Attachment = Data.Attachments[Index]
	local VectorForce = Data.VectorForces[Index]

	if not Data.Enabled[Index] or not Attachment.Parent or not VectorForce.Parent then
		if VectorForce.Parent then
			VectorForce.Force = Vector3.zero
		end
		Data.IsGrounded[Index] = false
		Data.Compressions[Index] = 0
		Data.Forces[Index] = Vector3.zero
		return
	end

	local Chassis = Data.Chassis
	local Direction = Chassis.CFrame:VectorToWorldSpace(Data.Directions[Index]).Unit
	local GroundCheckHeight = Data.GroundCheckHeights[Index]
	local FreeLength = Data.FreeLengths[Index]
	local Origin = Attachment.WorldPosition
	local Result = workspace:Raycast(
		Origin,
		Direction * (FreeLength + GroundCheckHeight),
		Data.RaycastParams[Index]
	)

	Data.GroundResults[Index] = Result

	if not Result then
		Data.IsGrounded[Index] = false
		Data.Compressions[Index] = 0
		Data.Lengths[Index] = FreeLength
		Data.Forces[Index] = Vector3.zero
		VectorForce.Force = Vector3.zero
		return
	end

	local EffectiveLength = math.clamp(
		Result.Distance - GroundCheckHeight,
		Data.MinLengths[Index],
		Data.MaxLengths[Index]
	)
	local Compression = math.clamp(FreeLength - EffectiveLength, 0, FreeLength - Data.MinLengths[Index])
	local SuspensionUp = -Direction
	local PointVelocity = Chassis:GetVelocityAtPosition(Origin)
	local SuspensionVelocity = PointVelocity:Dot(SuspensionUp)
	local SpringForce = Compression * Data.Stiffnesses[Index]
	local DampingForce = SuspensionVelocity * Data.Dampings[Index]
	local ForceMagnitude = math.clamp(SpringForce - DampingForce, 0, Data.MaxForces[Index])
	local Force = SuspensionUp * ForceMagnitude

	Data.IsGrounded[Index] = true
	Data.Compressions[Index] = Compression
	Data.Lengths[Index] = EffectiveLength
	Data.Forces[Index] = Force
	VectorForce.Force = Force
end

function Wheel.ResetAnimator(Data, Index)
	WheelAnimator.Reset(Data, Index)
end

function Wheel.Read(Data, Selector)
	local Index = Utils.ResolveIndex(Data, Selector)
	if not Index then
		return nil
	end

	return table.freeze({
		Key = Data.Keys[Index],
		Attachment = Data.Attachments[Index],
		VectorForce = Data.VectorForces[Index],
		IsGrounded = Data.IsGrounded[Index],
		Compression = Data.Compressions[Index],
		Length = Data.Lengths[Index],
		Force = Data.Forces[Index],
		GroundResult = Data.GroundResults[Index],
		Enabled = Data.Enabled[Index],
	})
end

return Wheel
