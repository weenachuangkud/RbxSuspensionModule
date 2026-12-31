--!strict

local Debug = {}

export type Handles = {
	Ray: LineHandleAdornment,
	Sphere: SphereHandleAdornment?,
	Shape: BasePart?,
}

local BLUE = Color3.fromRGB(40, 110, 255)

local function makeRay(chassis: BasePart): LineHandleAdornment
	local ray = Instance.new("LineHandleAdornment")
	ray.Adornee = chassis
	ray.AlwaysOnTop = true
	ray.ZIndex = 1
	ray.Color3 = Color3.fromRGB(255, 40, 40)
	ray.Thickness = 2
	ray.Transparency = 0
	ray.Parent = chassis
	return ray
end

function Debug.create(chassis: BasePart): Handles
	return { Ray = makeRay(chassis) }
end

function Debug.updateRay(handles: Handles, chassis: BasePart, origin: Vector3, endpoint: Vector3)
	local rayFrame = CFrame.lookAt(origin, endpoint)
	handles.Ray.CFrame = chassis.CFrame:ToObjectSpace(rayFrame)
	handles.Ray.Length = (endpoint - origin).Magnitude
	handles.Ray.Visible = true
end

function Debug.updateSphere(handles: Handles, chassis: BasePart, position: Vector3, radius: number)
	if handles.Shape then handles.Shape:Destroy(); handles.Shape = nil end
	if not handles.Sphere then
		local sphere = Instance.new("SphereHandleAdornment")
		sphere.Adornee = chassis
		sphere.AlwaysOnTop = true
		sphere.ZIndex = 1
		sphere.Color3 = BLUE
		sphere.Transparency = 0.25
		sphere.Parent = chassis
		handles.Sphere = sphere
	end
	handles.Sphere.Radius = radius
	handles.Sphere.CFrame = chassis.CFrame:ToObjectSpace(CFrame.new(position))
	handles.Sphere.Visible = true
end

function Debug.updateShape(handles: Handles, chassis: BasePart, source: BasePart, shapeFrame: CFrame)
	if handles.Sphere then handles.Sphere:Destroy(); handles.Sphere = nil end
	if not handles.Shape or handles.Shape:GetAttribute("_CastShapeSource") ~= source:GetDebugId() then
		if handles.Shape then handles.Shape:Destroy() end
		local clone = source:Clone()
		assert(clone, "CastShape must be Archivable")
		for _, child in clone:GetDescendants() do child:Destroy() end
		clone:SetAttribute("_CastShapeSource", source:GetDebugId())
		clone.Anchored = true
		clone.CanCollide = false
		clone.CanQuery = false
		clone.CanTouch = false
		clone.Transparency = 0.5
		clone.Color = BLUE
		clone.Parent = chassis
		handles.Shape = clone
	end
	handles.Shape.CFrame = shapeFrame
end

function Debug.destroy(handles: Handles)
	handles.Ray:Destroy()
	if handles.Sphere then handles.Sphere:Destroy() end
	if handles.Shape then handles.Shape:Destroy() end
end

return Debug
