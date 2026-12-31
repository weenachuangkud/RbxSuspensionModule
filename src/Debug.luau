--!strict

local Debug = {}

export type Handles = {
	Ray: LineHandleAdornment,
	Wheel: CylinderHandleAdornment,
}

local function makeAdornment(className: string, chassis: BasePart): any
	local adornment = Instance.new(className) :: any
	adornment.Adornee = chassis
	adornment.AlwaysOnTop = true
	adornment.ZIndex = 1
	adornment.Parent = chassis
	return adornment :: T
end

function Debug.create(chassis: BasePart): Handles
	local ray: LineHandleAdornment = makeAdornment("LineHandleAdornment", chassis)
	ray.Color3 = Color3.fromRGB(255, 40, 40)
	ray.Thickness = 2
	ray.Transparency = 0

	local wheel: CylinderHandleAdornment = makeAdornment("CylinderHandleAdornment", chassis)
	wheel.Color3 = Color3.fromRGB(40, 110, 255)
	wheel.Radius = 1
	wheel.Height = 0.15
	wheel.Transparency = 0.25

	return {
		Ray = ray,
		Wheel = wheel,
	}
end

function Debug.update(handles: Handles, chassis: BasePart, origin: Vector3, endpoint: Vector3, wheelPosition: Vector3, wheelAxle: Vector3, radius: number, grounded: boolean)
	local rayFrame = CFrame.lookAt(origin, endpoint)
	handles.Ray.CFrame = chassis.CFrame:ToObjectSpace(rayFrame)
	handles.Ray.Length = (endpoint - origin).Magnitude

	local axle = wheelAxle.Unit
	local up = chassis.CFrame.UpVector
	local wheelRight = up:Cross(axle).Unit
	local wheelFrame = CFrame.fromMatrix(wheelPosition, wheelRight, up, axle)
	handles.Wheel.CFrame = chassis.CFrame:ToObjectSpace(wheelFrame)
	handles.Wheel.Radius = radius
	handles.Wheel.Height = math.max(radius * 0.15, 0.05)
	handles.Ray.Visible = true
	handles.Wheel.Visible = grounded
end

function Debug.destroy(handles: Handles)
	handles.Ray:Destroy()
	handles.Wheel:Destroy()
end

return Debug
