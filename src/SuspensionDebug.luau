local TypeDef = require(script.Parent.TypeDef)

type WheelData = TypeDef.WheelData
type DebugData = TypeDef.DebugData

local SuspensionDebug = {}

local function CreateSphere(Name: string, Parent: Instance, Color: Color3): SphereHandleAdornment
	local Adornment = Instance.new("SphereHandleAdornment")
	Adornment.Name = Name
	Adornment.Adornee = workspace.Terrain
	Adornment.Radius = 0.15
	Adornment.Color3 = Color
	Adornment.Transparency = 0
	Adornment.ZIndex = 1
	Adornment.AlwaysOnTop = true
	Adornment.Parent = Parent
	return Adornment
end

local function CreateRay(Name: string, Parent: Instance, Color: Color3): CylinderHandleAdornment
	local Adornment = Instance.new("CylinderHandleAdornment")
	Adornment.Name = Name
	Adornment.Adornee = workspace.Terrain
	Adornment.Radius = 0.04
	Adornment.Color3 = Color
	Adornment.Transparency = 0
	Adornment.ZIndex = 1
	Adornment.AlwaysOnTop = true
	Adornment.Parent = Parent
	return Adornment
end

local function UpdateRay(Ray: CylinderHandleAdornment, Origin: Vector3, End: Vector3)
	local Difference = End - Origin
	local Distance = Difference.Magnitude
	local Midpoint = Origin + Difference * 0.5

	Ray.Height = math.max(Distance, 0.01)
	Ray.CFrame = CFrame.lookAt(Midpoint, End)
end

function SuspensionDebug.SetEnabled(Data: WheelData, Enabled: boolean)
	if not Enabled then
		if Data.Debug then
			Data.Debug.Folder:Destroy()
			Data.Debug = nil
		end
		return
	end

	if Data.Debug then
		return
	end

	local Folder = Instance.new("Folder")
	Folder.Name = "SuspensionDebug_" .. tostring(Data.Key or "Wheel")
	Folder.Parent = workspace.Terrain

	local Debug: DebugData = {
		Folder = Folder,
		WheelRadiusRay = CreateRay("WheelRadiusRay", Folder, Color3.fromRGB(70, 150, 255)),
		SuspensionRay = CreateRay("SuspensionRay", Folder, Color3.fromRGB(235, 65, 65)),
		OriginAdornment = CreateSphere("GroundCheckOrigin", Folder, Color3.fromRGB(255, 170, 0)),
		SuspensionEndAdornment = CreateSphere("SuspensionEnd", Folder, Color3.fromRGB(70, 150, 255)),
		HitAdornment = CreateSphere("GroundCheckHit", Folder, Color3.fromRGB(50, 220, 100)),
		Origin = Vector3.zero,
		Direction = Vector3.zero,
	}

	Debug.HitAdornment.Transparency = 1
	Data.Debug = Debug
	SuspensionDebug.Update(Data)
end

function SuspensionDebug.Update(Data: WheelData, Origin: Vector3?, Direction: Vector3?)
	local Debug: DebugData? = Data.Debug
	if not Debug then
		return
	end

	if Origin then
		Debug.Origin = Origin
	end
	if Direction then
		Debug.Direction = Direction
	end

	local SuspensionEnd = Debug.Origin + Debug.Direction * Data.MaxLength
	local CastEnd = SuspensionEnd + Debug.Direction * Data.WheelRadius

	UpdateRay(Debug.SuspensionRay, Debug.Origin, SuspensionEnd)
	UpdateRay(Debug.WheelRadiusRay, SuspensionEnd, CastEnd)

	Debug.OriginAdornment.CFrame = CFrame.new(Debug.Origin)
	Debug.SuspensionEndAdornment.CFrame = CFrame.new(SuspensionEnd)
	Debug.HitAdornment.CFrame = CFrame.new(
		if Data.GroundResult then Data.GroundResult.Position else CastEnd
	)
	Debug.HitAdornment.Transparency = if Data.GroundResult then 0 else 1
	Debug.SuspensionRay.Color3 = if Data.GroundResult then Color3.fromRGB(50, 220, 100)
		else Color3.fromRGB(235, 65, 65)
end

return SuspensionDebug
