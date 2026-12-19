local TypeDef = require(script.Parent.TypeDef)

type WheelData = TypeDef.WheelData
type DebugData = TypeDef.DebugData

local DebugFolder = workspace.Terrain:FindFirstChild("SuspensionDebug")
if not DebugFolder then
	DebugFolder = Instance.new("Folder")
	DebugFolder.Name = "SuspensionDebugs"
	Debug.Parent = workspace.Terrain
end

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
	Folder.Parent = DebugFolder

	local Debug: DebugData = {
		Folder = Folder,
		SuspensionRay = CreateRay("SuspensionRay", Folder, Color3.fromRGB(70, 150, 255)),
		WheelRadiusRay = CreateRay("WheelRadiusRay", Folder, Color3.fromRGB(50, 220, 100)),
		OriginAdornment = CreateSphere("GroundCheckOrigin", Folder, Color3.fromRGB(255, 170, 0)),
		WheelCenterAdornment = CreateSphere("WheelCenter", Folder, Color3.fromRGB(70, 150, 255)),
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

	local WheelCenter = Debug.Origin + Debug.Direction * Data.Length
	local WheelBottom = WheelCenter + Debug.Direction * Data.WheelRadius

	UpdateRay(Debug.SuspensionRay, Debug.Origin, WheelCenter)
	UpdateRay(Debug.WheelRadiusRay, WheelCenter, WheelBottom)

	Debug.OriginAdornment.CFrame = CFrame.new(Debug.Origin)
	Debug.WheelCenterAdornment.CFrame = CFrame.new(WheelCenter)
	Debug.HitAdornment.CFrame = CFrame.new(
		if Data.GroundResult then Data.GroundResult.Position else WheelBottom
	)
	Debug.HitAdornment.Transparency = if Data.GroundResult then 0 else 1
end

return SuspensionDebug
