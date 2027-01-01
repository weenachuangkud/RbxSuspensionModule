--!strict

local Types = require(script.Parent.Types)

local Debug = {}

export type Handles = Types.DebugHandles

local BLUE = Color3.fromRGB(40, 110, 255)
local GREEN = Color3.fromRGB(40, 220, 90)
local PINK = Color3.fromRGB(255, 70, 190)

local function toLocal(chassis: BasePart, position: Vector3): Vector3
	return chassis.CFrame:PointToObjectSpace(position)
end

local function addCircle(wireframe: WireframeHandleAdornment, chassis: BasePart, center: Vector3, axisA: Vector3, axisB: Vector3, radius: number)
	local points = table.create(17)
	for index = 0, 16 do
		local angle = index / 16 * math.pi * 2
		local position = center + (axisA * math.cos(angle) + axisB * math.sin(angle)) * radius
		points[index + 1] = toLocal(chassis, position)
	end
	wireframe:AddPath(points, false)
end

local function addSphere(wireframe: WireframeHandleAdornment, chassis: BasePart, center: Vector3, radius: number)
	local right = chassis.CFrame.RightVector
	local up = chassis.CFrame.UpVector
	local look = chassis.CFrame.LookVector
	addCircle(wireframe, chassis, center, right, up, radius)
	addCircle(wireframe, chassis, center, right, look, radius)
	addCircle(wireframe, chassis, center, up, look, radius)
end

local function addCylinder(wireframe: WireframeHandleAdornment, chassis: BasePart, startPosition: Vector3, endPosition: Vector3, radius: number)
	local axis = endPosition - startPosition
	if axis.Magnitude <= 1e-5 then
		addSphere(wireframe, chassis, startPosition, radius)
		return
	end
	axis = axis.Unit
	local reference = if math.abs(axis:Dot(Vector3.yAxis)) < 0.95 then Vector3.yAxis else Vector3.xAxis
	local right = axis:Cross(reference).Unit
	local forward = axis:Cross(right).Unit
	addCircle(wireframe, chassis, startPosition, right, forward, radius)
	addCircle(wireframe, chassis, endPosition, right, forward, radius)
	for index = 0, 3 do
		local angle = index / 4 * math.pi * 2
		local offset = (right * math.cos(angle) + forward * math.sin(angle)) * radius
		wireframe:AddLine(toLocal(chassis, startPosition + offset), toLocal(chassis, endPosition + offset))
	end
end

local function addLimitCylinder(wireframe: WireframeHandleAdornment, chassis: BasePart, center: Vector3, up: Vector3)
	local right = chassis.CFrame.RightVector
	local forward = chassis.CFrame.LookVector
	local halfHeight = 0.05
	local top = center + up * halfHeight
	local bottom = center - up * halfHeight
	addCircle(wireframe, chassis, top, right, forward, 0.25)
	addCircle(wireframe, chassis, bottom, right, forward, 0.25)
	for index = 0, 3 do
		local angle = index / 4 * math.pi * 2
		local offset = (right * math.cos(angle) + forward * math.sin(angle)) * 0.25
		wireframe:AddLine(toLocal(chassis, top + offset), toLocal(chassis, bottom + offset))
	end
end

local function addCross(wireframe: WireframeHandleAdornment, chassis: BasePart, center: Vector3)
	local right = chassis.CFrame.RightVector * 0.25
	local forward = chassis.CFrame.LookVector * 0.25
	wireframe:AddLine(toLocal(chassis, center - right), toLocal(chassis, center + right))
	wireframe:AddLine(toLocal(chassis, center - forward), toLocal(chassis, center + forward))
end

local function addArrow(wireframe: WireframeHandleAdornment, chassis: BasePart, origin: Vector3, force: Vector3, scale: number)
	local magnitude = force.Magnitude
	if magnitude <= 1e-5 then return end

	local direction = force / magnitude
	local length = magnitude / scale
	local endpoint = origin + direction * length
	local headLength = math.min(length * 0.3, 0.35)
	local headWidth = math.min(length * 0.18, 0.2)
	local reference = if math.abs(direction:Dot(Vector3.yAxis)) < 0.95 then Vector3.yAxis else Vector3.xAxis
	local right = direction:Cross(reference).Unit
	local up = direction:Cross(right).Unit
	local headBase = endpoint - direction * headLength

	wireframe:AddLine(toLocal(chassis, origin), toLocal(chassis, endpoint))
	wireframe:AddLine(toLocal(chassis, endpoint), toLocal(chassis, headBase + right * headWidth))
	wireframe:AddLine(toLocal(chassis, endpoint), toLocal(chassis, headBase - right * headWidth))
	wireframe:AddLine(toLocal(chassis, endpoint), toLocal(chassis, headBase + up * headWidth))
	wireframe:AddLine(toLocal(chassis, endpoint), toLocal(chassis, headBase - up * headWidth))
end

local function createWireframe(chassis: BasePart, name: string, color: Color3): WireframeHandleAdornment
	local wireframe = Instance.new("WireframeHandleAdornment")
	wireframe.Name = name
	wireframe.Adornee = chassis
	wireframe.AlwaysOnTop = true
	wireframe.ZIndex = 1
	wireframe.Thickness = 2
	wireframe.Transparency = 0
	wireframe.Color3 = color
	wireframe.CFrame = CFrame.identity
	wireframe.Parent = chassis
	return wireframe
end

function Debug.create(chassis: BasePart): Handles
	return {
		Cast = createWireframe(chassis, "SuspensionCastDebug", BLUE),
		Spring = createWireframe(chassis, "SuspensionSpringDebug", GREEN),
		Tire = createWireframe(chassis, "SuspensionTireDebug", PINK),
		Limits = createWireframe(chassis, "SuspensionLimitsDebug", Color3.fromRGB(255, 220, 40)),
		Cross = createWireframe(chassis, "SuspensionCrossDebug", Color3.new(1, 1, 1)),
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
	forceScale: number,
	limitsEnabled: boolean,
	minLength: number,
	maxLength: number,
	currentLength: number
)
	local castWireframe = handles.Cast
	local springWireframe = handles.Spring
	local tireWireframe = handles.Tire
	local limitsWireframe = handles.Limits
	local crossWireframe = handles.Cross
	castWireframe:Clear()
	springWireframe:Clear()
	tireWireframe:Clear()
	limitsWireframe:Clear()
	crossWireframe:Clear()

	if castType == "Ray" then
		local castStart = origin + up * castLift
		local castEnd = castStart + down * (hitDistance + castLift)
		castWireframe:AddLine(toLocal(chassis, castStart), toLocal(chassis, castEnd))
	elseif castType == "Sphere" then
		local castStart = origin + up * (castRadius + castLift)
		local castEnd = castStart + down * (hitDistance + castLift)
		addSphere(castWireframe, chassis, castEnd, castRadius)
		local right = chassis.CFrame.RightVector
		local forward = chassis.CFrame.LookVector
		for _, axis in { right, forward } do
			local offset = axis * castRadius
			castWireframe:AddLine(toLocal(chassis, castStart + offset), toLocal(chassis, castEnd + offset))
			castWireframe:AddLine(toLocal(chassis, castStart - offset), toLocal(chassis, castEnd - offset))
		end
	elseif shapeFrame and castShape then
		local castStart = shapeFrame.Position + up * castLift
		local castEnd = castStart + down * (hitDistance + castLift)
		local radius = math.max(castShape.Size.X, castShape.Size.Z) * 0.5
		addCylinder(castWireframe, chassis, castStart, castEnd, radius)
	end

	addArrow(springWireframe, chassis, origin, springForce, forceScale)
	addArrow(tireWireframe, chassis, origin, tireForce, forceScale)

	if limitsEnabled then
		local minPosition = origin + down * minLength
		local maxPosition = origin + down * maxLength
		addLimitCylinder(limitsWireframe, chassis, minPosition, up)
		addLimitCylinder(limitsWireframe, chassis, maxPosition, up)
		limitsWireframe:AddLine(toLocal(chassis, minPosition), toLocal(chassis, maxPosition))
		addCross(crossWireframe, chassis, origin + down * currentLength)
	end
end

function Debug.destroy(handles: Handles)
	handles.Cast:Destroy()
	handles.Spring:Destroy()
	handles.Tire:Destroy()
	handles.Limits:Destroy()
	handles.Cross:Destroy()
end

return Debug
