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

local function CreateRay(Parent: Instance): CylinderHandleAdornment
	local Adornment = Instance.new("CylinderHandleAdornment")
	Adornment.Name = "GroundCheckRay"
	Adornment.Adornee = workspace.Terrain
	Adornment.Radius = 0.04
	Adornment.Color3 = Color3.fromRGB(235, 65, 65)
	Adornment.Transparency = 0
	Adornment.ZIndex = 1
	Adornment.AlwaysOnTop = true
	Adornment.Parent = Parent
	return Adornment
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
		Ray = CreateRay(Folder),
		OriginAdornment = CreateSphere("GroundCheckOrigin", Folder, Color3.fromRGB(255, 170, 0)),
		HitAdornment = CreateSphere("GroundCheckHit", Folder, Color3.fromRGB(50, 220, 100)),
		Origin = Vector3.zero,
		End = Vector3.zero,
	}

	Debug.HitAdornment.Transparency = 1
	Data.Debug = Debug
	SuspensionDebug.Update(Data)
end

function SuspensionDebug.Update(Data: WheelData, Origin: Vector3?, End: Vector3?)
	local Debug: DebugData? = Data.Debug
	if not Debug then
		return
	end

	if Origin then
		Debug.Origin = Origin
	end
	if End then
		Debug.End = End
	end

	local Difference = Debug.End - Debug.Origin
	local Distance = Difference.Magnitude
	local Midpoint = Debug.Origin + Difference * 0.5

	Debug.Ray.Height = math.max(Distance, 0.01)
	Debug.Ray.CFrame = CFrame.lookAt(Midpoint, Debug.End)
	Debug.Ray.Color3 = if Data.GroundResult then Color3.fromRGB(50, 220, 100)
		else Color3.fromRGB(235, 65, 65)

	Debug.OriginAdornment.CFrame = CFrame.new(Debug.Origin)
	Debug.HitAdornment.CFrame = CFrame.new(
		if Data.GroundResult then Data.GroundResult.Position else Debug.End
	)
	Debug.HitAdornment.Transparency = if Data.GroundResult then 0 else 1
end

return SuspensionDebug
