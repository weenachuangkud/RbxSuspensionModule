--!strict

local Types = require(script.Parent.Types)

local Debug = {}

export type Handles = Types.DebugHandles

local BLUE = Color3.fromRGB(40, 110, 255)
local GREEN = Color3.fromRGB(40, 220, 90)
local PINK = Color3.fromRGB(255, 70, 190)
local RED = Color3.fromRGB(255, 45, 45)
local YELLOW = Color3.fromRGB(255, 220, 40)
local WHITE = Color3.new(1, 1, 1)

local function toLocal(chassis: BasePart, frame: CFrame): CFrame
	return chassis.CFrame:ToObjectSpace(frame)
end

local function createAdornment(chassis: BasePart, className: string, name: string, color: Color3): any
	local adornment = Instance.new(className) :: any
	adornment.Name = name
	adornment.Adornee = chassis
	adornment.AlwaysOnTop = true
	adornment.Color3 = color
	adornment.Visible = false
	adornment.Parent = chassis
	return adornment
end

local function createArrow(chassis: BasePart, name: string, color: Color3)
	local line = createAdornment(chassis, "LineHandleAdornment", name .. "Line", color)
	line.Thickness = 2
	local cone = createAdornment(chassis, "ConeHandleAdornment", name .. "Cone", color)
	cone.Height = 0.35
	cone.Radius = 0.15
	return line, cone
end

local function updateArrow(
	chassis: BasePart,
	line: LineHandleAdornment,
	cone: ConeHandleAdornment,
	origin: Vector3,
	vector: Vector3,
	scale: number
)
	local magnitude = vector.Magnitude
	local length = magnitude / scale
	if magnitude <= 1e-4 or length <= 1e-4 then
		line.Visible = false
		cone.Visible = false
		return
	end

	local direction = vector / magnitude
	local headLength = math.min(length * 0.3, 0.35)
	local lineLength = math.max(length - headLength, 0)
	local endpoint = origin + direction * length
	local reference = if math.abs(direction:Dot(Vector3.yAxis)) < 0.95 then Vector3.yAxis else Vector3.xAxis
	local lineFrame = CFrame.lookAlong(origin, direction, reference)
	line.CFrame = toLocal(chassis, lineFrame)
	line.Length = lineLength
	line.Visible = lineLength > 1e-4

	cone.CFrame = toLocal(chassis, CFrame.lookAlong(endpoint - direction * headLength, direction, reference))
	cone.Height = headLength
	cone.Radius = headLength * 0.4
	cone.Visible = true
end

local function createLimit(chassis: BasePart, name: string): CylinderHandleAdornment
	local cylinder = createAdornment(chassis, "CylinderHandleAdornment", name, YELLOW)
	cylinder.Radius = 0.25
	cylinder.Height = 0.1
	return cylinder
end

local function updateLimit(chassis: BasePart, cylinder: CylinderHandleAdornment, position: Vector3, up: Vector3)
	cylinder.CFrame = toLocal(chassis, CFrame.lookAlong(position, up, chassis.CFrame.RightVector))
	cylinder.Visible = true
end

export type VelocityHandles = Types.VelocityDebugHandles

function Debug.createVelocity(chassis: BasePart): VelocityHandles
	local line, cone = createArrow(chassis, "SuspensionVelocity", WHITE)
	return { Line = line, Cone = cone }
end

function Debug.updateVelocity(handles: VelocityHandles, chassis: BasePart, origin: Vector3, velocity: Vector3, scale: number)
	if velocity.Magnitude < 0.5 then
		handles.Line.Visible = false
		handles.Cone.Visible = false
		return
	end
	updateArrow(chassis, handles.Line, handles.Cone, origin, velocity, scale)
end

function Debug.destroyVelocity(handles: VelocityHandles)
	handles.Line:Destroy()
	handles.Cone:Destroy()
end

function Debug.create(chassis: BasePart): Handles
	local rayLine, rayCone = createArrow(chassis, "SuspensionRay", BLUE)
	local springLine, springCone = createArrow(chassis, "SuspensionSpring", GREEN)
	local tireLine, tireCone = createArrow(chassis, "SuspensionTire", PINK)
	local driveLine, driveCone = createArrow(chassis, "SuspensionDrive", RED)
	local sphere = createAdornment(chassis, "SphereHandleAdornment", "SuspensionSphere", BLUE)
	sphere.Radius = 1
	sphere.Transparency = 0.5
	local minLimit = createLimit(chassis, "SuspensionMinLimit")
	local maxLimit = createLimit(chassis, "SuspensionMaxLimit")

	return {
		RayLine = rayLine,
		RayCone = rayCone,
		SpringLine = springLine,
		SpringCone = springCone,
		TireLine = tireLine,
		TireCone = tireCone,
		DriveLine = driveLine,
		DriveCone = driveCone,
		Sphere = sphere,
		Shape = nil,
		ShapeSource = nil,
		MinLimit = minLimit,
		MaxLimit = maxLimit,
	}
end

function Debug.update(
	handles: Handles,
	chassis: BasePart,
	castType: "Ray" | "Sphere" | "Shape",
	origin: Vector3,
	up: Vector3,
	down: Vector3,
	hitDistance: number,
	castLift: number,
	castRadius: number,
	shapeFrame: CFrame?,
	castShape: BasePart?,
	springForce: Vector3,
	tireForce: Vector3,
	driveForce: Vector3,
	forceScale: number,
	limitsEnabled: boolean,
	minLength: number,
	maxLength: number,
	currentLength: number
)
	local contactPoint = origin + down * hitDistance
	handles.RayLine.Visible = false
	handles.RayCone.Visible = false
	handles.Sphere.Visible = false
	if handles.Shape then handles.Shape.Transparency = 1 end

	if castType == "Ray" then
		updateArrow(chassis, handles.RayLine, handles.RayCone, origin, contactPoint - origin, 1)
	elseif castType == "Sphere" then
		handles.Sphere.CFrame = toLocal(chassis, CFrame.new(origin + up * castRadius + down * hitDistance))
		handles.Sphere.Radius = castRadius
		handles.Sphere.Transparency = 0.5
		handles.Sphere.Visible = true
	elseif castType == "Shape" and shapeFrame and castShape then
		if handles.ShapeSource ~= castShape or not handles.Shape then
			if handles.Shape then handles.Shape:Destroy() end
			local clone = castShape:Clone()
			for _, descendant in clone:GetDescendants() do
				descendant:Destroy()
			end
			clone.Name = "SuspensionShapeDebug"
			clone.Anchored = false
			clone.Massless = true
			clone.CanCollide = false
			clone.CanQuery = false
			clone.CanTouch = false
			clone.Color = BLUE
			clone.Transparency = 0.5
			local weld = Instance.new("Weld")
			weld.Name = "SuspensionShapeWeld"
			weld.Part0 = chassis
			weld.Part1 = clone
			weld.C1 = CFrame.identity
			weld.Parent = clone
			clone.Parent = chassis
			handles.Shape = clone
			handles.ShapeSource = castShape
		end
		local shape = handles.Shape
		local weld = shape:FindFirstChild("SuspensionShapeWeld") :: Weld
		local shapeDebugFrame = shapeFrame + down * hitDistance
		weld.C0 = chassis.CFrame:ToObjectSpace(shapeDebugFrame)
		shape.Transparency = 0.5
	end

	updateArrow(chassis, handles.SpringLine, handles.SpringCone, contactPoint, springForce, forceScale)
	updateArrow(chassis, handles.TireLine, handles.TireCone, contactPoint, tireForce, forceScale)
	updateArrow(chassis, handles.DriveLine, handles.DriveCone, contactPoint, driveForce, forceScale)

	if limitsEnabled then
		updateLimit(chassis, handles.MinLimit, origin + down * minLength, up)
		updateLimit(chassis, handles.MaxLimit, origin + down * maxLength, up)
	else
		handles.MinLimit.Visible = false
		handles.MaxLimit.Visible = false
	end
end

function Debug.destroy(handles: Handles)
	handles.RayLine:Destroy()
	handles.RayCone:Destroy()
	handles.SpringLine:Destroy()
	handles.SpringCone:Destroy()
	handles.TireLine:Destroy()
	handles.TireCone:Destroy()
	handles.DriveLine:Destroy()
	handles.DriveCone:Destroy()
	handles.Sphere:Destroy()
	if handles.Shape then handles.Shape:Destroy() end
	handles.MinLimit:Destroy()
	handles.MaxLimit:Destroy()
end

return Debug
