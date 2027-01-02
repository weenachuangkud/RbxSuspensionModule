--!strict

local RunService = game:GetService("RunService")
local Spring = require(script.Parent.Spring)
local Tire = require(script.Parent.Tire)
local SlipTire = require(script.Parent.SlipTire)
local Debug = require(script.Parent.Debug)
local SettingsModule = require(script.Parent.Settings)
local Motor6DCache = require(script.Parent.Motor6DCache)
local Types = require(script.Parent.Types)

type InternalVehicle = Types.InternalVehicle
type InternalWheel = Types.InternalWheel

local Simulation = {}
local vehicles: { [number]: InternalVehicle } = {}
local nextId = 0
local connection: RBXScriptConnection? = nil

local function getWheelSettings(settings: Types.Settings, override: Types.WheelOverride): Types.Settings
	local merged = table.clone(settings)
	for key, value in override do
		(merged :: any)[key] = value
	end
	return merged
end

local function getVisualMainPart(wheel: Types.WheelModel): BasePart
	if wheel:IsA("BasePart") then return wheel end
	assert(wheel.PrimaryPart ~= nil, "Wheel Model must have a PrimaryPart")
	return wheel.PrimaryPart
end

local function validateVisualSource(wheel: Types.WheelModel?)
	if wheel == nil then return end
	assert(typeof(wheel) == "Instance" and (wheel:IsA("BasePart") or wheel:IsA("Model")), "Wheel must be a BasePart or Model")
	assert(wheel.Archivable, "Wheel must be Archivable")
	getVisualMainPart(wheel)
	for _, descendant in wheel:GetDescendants() do
		if descendant:IsA("BasePart") then
			assert(descendant.Archivable, "every BasePart inside Wheel must be Archivable")
		end
	end
end

local function createVisual(chassis: BasePart, attachment: Attachment, name: string, source: Types.WheelModel): (Types.WheelModel, BasePart, Motor6D)
	local clone = source:Clone() :: Types.WheelModel
	local mainPart = getVisualMainPart(clone)
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") then
			descendant:Destroy()
		end
	end
	local parts: { BasePart } = {}
	if clone:IsA("BasePart") then table.insert(parts, clone) end
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then table.insert(parts, descendant) end
	end
	for _, part in parts do
		part.Anchored = false
		part.Massless = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		if part ~= mainPart then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = mainPart
			weld.Part1 = part
			weld.Parent = mainPart
		end
	end

	local motor = Motor6DCache.Get()
	clone.Name = name
	clone.Parent = Motor6DCache.WheelFolder
	motor.Name = "WheelVisualMotor_" .. name
	motor.Part0 = chassis
	motor.Part1 = mainPart
	motor.C0 = attachment.CFrame
	motor.C1 = CFrame.identity
	return clone, mainPart, motor
end

local function removeVisual(wheel: InternalWheel)
	if wheel.VisualMotor then
		Motor6DCache.Return(wheel.VisualMotor)
		wheel.VisualMotor = nil
	end
	if wheel.VisualClone then
		if wheel.VisualClone.Parent then
			wheel.VisualClone:Destroy()
		end
		wheel.VisualClone = nil
	end
	wheel.VisualMainPart = nil
end

local function updateVisual(wheel: InternalWheel, chassis: BasePart, wheelSettings: Types.Settings, hitDistance: number, steerValue: number, deltaTime: number, useAngularSpeed: boolean?)
	local motor = wheel.VisualMotor
	if not motor or not motor.Parent or not wheel.VisualClone or not wheel.VisualClone.Parent then return end
	local radius = wheelSettings.WheelRadius
	local lengthLimit = if wheelSettings.LimitsEnabled then wheelSettings.MaxLength else wheelSettings.FreeLength
	local targetLength = math.clamp(hitDistance - radius, 0, lengthLimit)
	wheel.VisualLength += (targetLength - wheel.VisualLength) * (1 - math.exp(-18 * deltaTime))

	local steerAngle = if wheel.Override.Steered == true then -steerValue * math.rad(wheelSettings.MaxSteerAngle) else 0
	local up = chassis.CFrame.UpVector
	local forward = CFrame.fromAxisAngle(up, steerAngle):VectorToWorldSpace(chassis.CFrame.LookVector)
	local groundSpeed = chassis:GetVelocityAtPosition(wheel.Attachment.WorldPosition):Dot(forward)
	if wheelSettings.TireModel == "Slip" and useAngularSpeed then
		wheel.VisualSpin += -wheel.AngularSpeed * deltaTime
	else
		wheel.VisualSpin += -groundSpeed / radius * deltaTime
	end

	motor.Transform = CFrame.new(0, -wheel.VisualLength, 0)
		* CFrame.Angles(0, steerAngle, 0)
		* CFrame.Angles(wheel.VisualSpin, 0, 0)
		* (wheelSettings.VisualWheelOffset or CFrame.identity)
end

local function getRaycastParams(chassis: BasePart, extraExcluded: Instance?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excluded: { Instance } = { chassis }
	local model = chassis:FindFirstAncestorOfClass("Model")
	if model then
		table.insert(excluded, model)
	end
	for _, player in game:GetService("Players"):GetPlayers() do
		local character = player.Character
		if character then
			table.insert(excluded, character)
		end
	end
	if extraExcluded then table.insert(excluded, extraExcluded) end
	params.FilterDescendantsInstances = excluded
	params.RespectCanCollide = true
	return params
end

local function getDebugHandles(vehicle: InternalVehicle, wheel: InternalWheel): Debug.Handles
	local existing = wheel.DebugHandles
	if existing then
		return existing
	end
	local handles = Debug.create(vehicle.Handle.Chassis)
	wheel.DebugHandles = handles
	return handles
end


local function clearVelocityDebug(vehicle: InternalVehicle)
	if vehicle.VelocityDebugHandles then
		pcall(Debug.destroyVelocity, vehicle.VelocityDebugHandles)
		vehicle.VelocityDebugHandles = nil
	end
end

local function updateVelocityDebug(vehicle: InternalVehicle)
	local chassis = vehicle.Handle.Chassis
	local handles = vehicle.VelocityDebugHandles
	if not handles then
		handles = Debug.createVelocity(chassis)
		vehicle.VelocityDebugHandles = handles
	end
	Debug.updateVelocity(handles, chassis, chassis.AssemblyCenterOfMass, chassis.AssemblyLinearVelocity, vehicle.Settings.DebugVelocityScale)
end

local function clearDebug(wheel: InternalWheel)
	if wheel.DebugHandles then
		pcall(Debug.destroy, wheel.DebugHandles)
		wheel.DebugHandles = nil
	end
end

local function clearCastShape(wheel: InternalWheel)
	if wheel.CastShapePart then
		pcall(function()
			wheel.CastShapePart:Destroy()
		end)
		wheel.CastShapePart = nil
		wheel.CastShapeSource = nil
	end
end

local function clearParkedHold(wheel: InternalWheel)
	wheel.ParkedHoldPart = nil
	wheel.ParkedHoldLocalPoint = nil
end

local function getShapeFrame(position: Vector3, chassis: BasePart, steerAngle: number): CFrame
	local up = chassis.CFrame.UpVector
	local axle = CFrame.fromAxisAngle(up, steerAngle):VectorToWorldSpace(chassis.CFrame.RightVector).Unit
	return CFrame.fromMatrix(position, axle, up, axle:Cross(up).Unit)
end

local function getShapeExtent(shape: BasePart, frame: CFrame, up: Vector3): number
	local half = shape.Size * 0.5
	return math.abs(frame.RightVector:Dot(up)) * half.X + math.abs(frame.UpVector:Dot(up)) * half.Y + math.abs(frame.LookVector:Dot(up)) * half.Z
end

local function getCastShape(wheel: InternalWheel, source: BasePart): BasePart
	if wheel.CastShapePart and wheel.CastShapeSource == source then return wheel.CastShapePart end
	clearCastShape(wheel)
	local clone = source:Clone()
	assert(clone, "CastShape must be Archivable")
	for _, child in clone:GetDescendants() do child:Destroy() end
	clone.Name = "_SuspensionCastShape"
	clone.Anchored = true; clone.CanCollide = false; clone.CanQuery = false; clone.CanTouch = false; clone.Transparency = 1
	clone.Parent = workspace
	wheel.CastShapePart = clone; wheel.CastShapeSource = source
	return clone
end

local function getVisualCastResult(wheel: InternalWheel, chassis: BasePart, wheelSettings: Types.Settings, params: RaycastParams, steerValue: number): (RaycastResult?, number)
	local origin = wheel.Attachment.WorldPosition
	local up = chassis.CFrame.UpVector
	local down = -up
	local radius = wheelSettings.WheelRadius
	local castLift = radius
	local lengthLimit = if wheelSettings.LimitsEnabled then wheelSettings.MaxLength else wheelSettings.FreeLength
	local rayLength = radius + lengthLimit
	local result: RaycastResult?
	if wheelSettings.CastType == "Sphere" then
		local castRadius = wheelSettings.CastRadius or radius
		result = workspace:Spherecast(origin + up * (castRadius + castLift), castRadius, down * (rayLength + castLift), params)
	elseif wheelSettings.CastType == "Shape" then
		local source = wheelSettings.CastShape :: BasePart
		local steerAngle = if wheel.Override.Steered == true then -steerValue * math.rad(wheelSettings.MaxSteerAngle) else 0
		local frame = getShapeFrame(origin, chassis, steerAngle)
		local extent = getShapeExtent(source, frame, up)
		local castShape = getCastShape(wheel, source)
		castShape.CFrame = frame + up * (extent + castLift)
		result = workspace:Shapecast(castShape, down * (rayLength + castLift), getRaycastParams(chassis, source))
	else
		result = workspace:Raycast(origin + up * castLift, down * (rayLength + castLift), params)
	end
	return result, if result then result.Distance - castLift else rayLength
end

local function getParkedHoldForce(
	wheel: InternalWheel,
	part: BasePart,
	contactPoint: Vector3,
	tangentVelocity: Vector3,
	groundForward: Vector3,
	groundRight: Vector3,
	normal: Vector3,
	load: number,
	mass: number,
	lateralGrip: number,
	longitudinalGrip: number
): Vector3
	local storedPoint = wheel.ParkedHoldLocalPoint :: Vector3

	local holdPoint = part.CFrame:PointToWorldSpace(storedPoint)
	local offset = holdPoint - contactPoint
	local tangentOffset = offset - normal * offset:Dot(normal)
	local desiredForce = mass * (tangentOffset * 200 - tangentVelocity * 28)

	local lateral = desiredForce:Dot(groundRight)
	local longitudinal = desiredForce:Dot(groundForward)
	local maxLateral = load * lateralGrip
	local maxLongitudinal = load * longitudinalGrip
	local force = groundRight * math.clamp(lateral, -maxLateral, maxLateral)
		+ groundForward * math.clamp(longitudinal, -maxLongitudinal, maxLongitudinal)

	local exceeded = math.abs(lateral) > maxLateral or math.abs(longitudinal) > maxLongitudinal
	if exceeded then
		wheel.ParkedHoldLocalPoint = part.CFrame:PointToObjectSpace(contactPoint)
	end

	return force
end

local function stepVehicle(vehicle: InternalVehicle, deltaTime: number)
	local chassis = vehicle.Handle.Chassis
	if not chassis.Parent then
		Simulation.destroy(vehicle.Handle.ID)
		return
	end

	local settings = vehicle.Settings
	local params = getRaycastParams(chassis)
	if not vehicle.IsActive then
		clearVelocityDebug(vehicle)
		for _, wheel in vehicle.Wheels do
			clearParkedHold(wheel)
			clearDebug(wheel)
			if wheel.Attachment.Parent and wheel.VisualMotor and wheel.VisualClone and wheel.VisualClone.Parent then
				local wheelSettings = getWheelSettings(settings, wheel.Override)
				local steerValue = if wheel.Override.Steer ~= nil then wheel.Override.Steer else vehicle.Steer
				local _, hitDistance = getVisualCastResult(wheel, chassis, wheelSettings, params, steerValue)
				updateVisual(wheel, chassis, wheelSettings, hitDistance, steerValue, deltaTime, false)
			end
		end
		if not vehicle.ForcesCleared then
			for _, wheel in vehicle.Wheels do
				wheel.Force.Force = Vector3.zero
			end
			vehicle.ForcesCleared = true
		end
		return
	end
	vehicle.ForcesCleared = false
	if vehicle.DebugEnabled then
		updateVelocityDebug(vehicle)
	else
		clearVelocityDebug(vehicle)
	end

	local up = chassis.CFrame.UpVector
	local down = -up
	local massPerWheel = chassis.AssemblyMass / math.max(#vehicle.Wheels, 1)

	for _, wheel in vehicle.Wheels do
		local attachment = wheel.Attachment
		if not attachment.Parent then
			clearParkedHold(wheel)
			clearDebug(wheel)
			clearCastShape(wheel)
			wheel.Force.Force = Vector3.zero
			continue
		end

		local wheelSettings = getWheelSettings(settings, wheel.Override)
		local origin = attachment.WorldPosition
		local rayLength = wheelSettings.WheelRadius + if wheelSettings.LimitsEnabled then wheelSettings.MaxLength else wheelSettings.FreeLength
		local castType = wheelSettings.CastType
		local castRadius = wheelSettings.CastRadius or wheelSettings.WheelRadius
		local steerValue = if wheel.Override.Steer ~= nil then wheel.Override.Steer else vehicle.Steer
		local steerAngle = if wheel.Override.Steered == true then -steerValue * math.rad(wheelSettings.MaxSteerAngle) else 0
		local castLift = wheelSettings.WheelRadius
		local castOrigin = origin + up * castLift
		local shapeFrame: CFrame? = nil
		local result: RaycastResult?
		if castType == "Sphere" then
			castOrigin = origin + up * (castRadius + castLift)
			result = workspace:Spherecast(castOrigin, castRadius, down * (rayLength + castLift), params)
		elseif castType == "Shape" then
			local source = wheelSettings.CastShape :: BasePart
			local frame = getShapeFrame(origin, chassis, steerAngle)
			local extent = getShapeExtent(source, frame, up)
			shapeFrame = frame + up * extent
			local castShape = getCastShape(wheel, source)
			castShape.CFrame = shapeFrame + up * castLift
			result = workspace:Shapecast(castShape, down * (rayLength + castLift), getRaycastParams(chassis, source))
		else
			clearCastShape(wheel)
			result = workspace:Raycast(castOrigin, down * (rayLength + castLift), params)
		end
		local hitDistance = if result then result.Distance - castLift else rayLength
		if wheelSettings.TireModel == "Simple" then
			updateVisual(wheel, chassis, wheelSettings, hitDistance, steerValue, deltaTime)
		end
		local currentLength = hitDistance - wheelSettings.WheelRadius
		local grounded = result ~= nil
		if not grounded then
			clearParkedHold(wheel)
			wheel.SmoothedNormal = nil
		end
		local normal = up
		if result then
			local hitNormal = result.Normal
			local previousNormal = wheel.SmoothedNormal
			normal = if previousNormal then previousNormal:Lerp(hitNormal, 1 - math.exp(-15 * deltaTime)).Unit else hitNormal
			wheel.SmoothedNormal = normal
		end
		local material = if result then result.Material else nil

		local verticalSpeed = 0
		if grounded then
			verticalSpeed = chassis:GetVelocityAtPosition(origin):Dot(up)
		end

		local wheelThrottle = wheel.Override.Throttle
		local wheelBrake = wheel.Override.Brake
		local throttle = if wheelThrottle ~= nil then wheelThrottle else vehicle.Throttle
		local brake = if wheelBrake ~= nil then wheelBrake else vehicle.Brake
		local load = 0
		local bumpForce = 0
		local tireForce = Vector3.zero
		local driveForce = Vector3.zero
		local slipRatio = 0
		local slipAngle = 0
		if wheelSettings.TireModel == "Slip" and not grounded then
			local wheelInertia = wheelSettings.WheelInertia or (0.5 * massPerWheel * 0.1 * wheelSettings.WheelRadius ^ 2)
			wheel.AngularSpeed = SlipTire.spin(wheel.AngularSpeed, throttle, brake, wheel.Override.Driven == true, deltaTime, {
				LateralGrip = wheelSettings.LateralGrip, LongitudinalGrip = wheelSettings.LongitudinalGrip,
				WheelRadius = wheelSettings.WheelRadius, WheelInertia = wheelInertia,
				DriveTorque = wheelSettings.DriveTorque, BrakeTorque = wheelSettings.BrakeTorque, MaxSpeed = wheelSettings.MaxSpeed,
				PeakSlipRatio = wheelSettings.PeakSlipRatio, PeakSlipAngle = wheelSettings.PeakSlipAngle,
				SlideGripRatio = wheelSettings.SlideGripRatio, TireSubsteps = wheelSettings.TireSubsteps,
			})
		end
		if grounded then
			load = Spring.solve(currentLength, verticalSpeed, {
				Stiffness = wheelSettings.Stiffness,
				Damping = wheelSettings.Damping,
				FreeLength = wheelSettings.FreeLength,
				MaxForce = wheelSettings.MaxForce,
			})

			if wheelSettings.LimitsEnabled and currentLength < wheelSettings.MinLength then
				local compressionSpeed = math.max(-verticalSpeed, 0)
				bumpForce = compressionSpeed * massPerWheel * 0.2 / math.max(deltaTime, 1 / 240)
				bumpForce = math.min(bumpForce, massPerWheel * workspace.Gravity * 4)
			end

			local hitResult = result :: RaycastResult
			local contactPart = hitResult.Instance :: BasePart
			local contactPoint = if castType == "Ray" then hitResult.Position else origin + down * hitDistance
			local chassisVelocity = chassis:GetVelocityAtPosition(contactPoint)
			local surfaceVelocity = contactPart:GetVelocityAtPosition(contactPoint)
			local relativeVelocity = chassisVelocity - surfaceVelocity
			local tangentVelocity = relativeVelocity - normal * relativeVelocity:Dot(normal)
			local groundSpeed = tangentVelocity.Magnitude
			local groundForward, groundRight = Tire.getGroundAxes(
				chassis.CFrame.LookVector,
				chassis.CFrame.RightVector,
				normal,
				up,
				steerAngle
			)

			local parkedHoldConditions = brake == 1 and throttle == 0
			if wheel.ParkedHoldPart and (wheel.ParkedHoldPart ~= contactPart or not parkedHoldConditions) then
				clearParkedHold(wheel)
			end

			local slopeSin = math.sqrt(math.max(0, 1 - normal.Y ^ 2))
			local startSpeed = 0.5 + workspace.Gravity * slopeSin / math.clamp(wheelSettings.LateralFriction, 1, 10)
			local shouldStartParkedHold = parkedHoldConditions and groundSpeed < startSpeed
			if wheel.ParkedHoldPart == nil and shouldStartParkedHold then
				wheel.ParkedHoldPart = contactPart
				wheel.ParkedHoldLocalPoint = contactPart.CFrame:PointToObjectSpace(contactPoint)
			end

			if wheel.ParkedHoldPart == contactPart and parkedHoldConditions and groundForward.Magnitude > 0 and groundRight.Magnitude > 0 then
				if wheelSettings.TireModel == "Slip" then
					local wheelInertia = wheelSettings.WheelInertia or (0.5 * massPerWheel * 0.1 * wheelSettings.WheelRadius ^ 2)
					wheel.AngularSpeed = SlipTire.spin(wheel.AngularSpeed, throttle, brake, wheel.Override.Driven == true, deltaTime, {
						LateralGrip = wheelSettings.LateralGrip, LongitudinalGrip = wheelSettings.LongitudinalGrip,
						WheelRadius = wheelSettings.WheelRadius, WheelInertia = wheelInertia,
						DriveTorque = wheelSettings.DriveTorque, BrakeTorque = wheelSettings.BrakeTorque, MaxSpeed = wheelSettings.MaxSpeed,
						PeakSlipRatio = wheelSettings.PeakSlipRatio, PeakSlipAngle = wheelSettings.PeakSlipAngle,
						SlideGripRatio = wheelSettings.SlideGripRatio, TireSubsteps = wheelSettings.TireSubsteps,
					})
				end
				tireForce = getParkedHoldForce(
					wheel,
					contactPart,
					contactPoint,
					tangentVelocity,
					groundForward,
					groundRight,
					normal,
					load,
					massPerWheel,
					wheelSettings.LateralGrip,
					wheelSettings.LongitudinalGrip
				)
			else
				clearParkedHold(wheel)
				local driveForceMagnitude
				if wheelSettings.TireModel == "Slip" then
					local wheelInertia = wheelSettings.WheelInertia or (0.5 * massPerWheel * 0.1 * wheelSettings.WheelRadius ^ 2)
					tireForce, driveForceMagnitude, wheel.AngularSpeed, slipRatio, slipAngle = SlipTire.solve(
						relativeVelocity, chassis.CFrame.LookVector, chassis.CFrame.RightVector, normal, load, massPerWheel,
						throttle, brake, wheel.Override.Driven == true, steerAngle, up, deltaTime, wheel.AngularSpeed,
						{
							LateralGrip = wheelSettings.LateralGrip, LongitudinalGrip = wheelSettings.LongitudinalGrip,
							WheelRadius = wheelSettings.WheelRadius, WheelInertia = wheelInertia,
							DriveTorque = wheelSettings.DriveTorque, BrakeTorque = wheelSettings.BrakeTorque, MaxSpeed = wheelSettings.MaxSpeed,
							PeakSlipRatio = wheelSettings.PeakSlipRatio, PeakSlipAngle = wheelSettings.PeakSlipAngle,
							SlideGripRatio = wheelSettings.SlideGripRatio, TireSubsteps = wheelSettings.TireSubsteps,
						}
					)
				else
					local velocity = chassis:GetVelocityAtPosition(contactPoint)
					tireForce, driveForceMagnitude = Tire.solve(
						velocity,
						chassis.CFrame.LookVector,
						chassis.CFrame.RightVector,
						normal,
						load,
						massPerWheel,
						throttle,
						brake,
						wheel.Override.Driven == true,
						steerAngle,
						up,
						{
							LateralFriction = wheelSettings.LateralFriction,
							LongitudinalFriction = wheelSettings.LongitudinalFriction,
							LateralGrip = wheelSettings.LateralGrip,
							LongitudinalGrip = wheelSettings.LongitudinalGrip,
							WheelRadius = wheelSettings.WheelRadius,
							DriveTorque = wheelSettings.DriveTorque,
							BrakeTorque = wheelSettings.BrakeTorque,
							MaxSpeed = wheelSettings.MaxSpeed,
						}
					)
				end
				driveForce = groundForward * driveForceMagnitude
			end
		end

		wheel.State = {
			Name = wheel.Name,
			Grounded = grounded,
			CurrentLength = currentLength,
			Load = load,
			Normal = normal,
			Material = material,
			AngularSpeed = wheel.AngularSpeed,
			SlipRatio = slipRatio,
			SlipAngle = slipAngle,
		}
		if wheelSettings.TireModel == "Slip" then
			updateVisual(wheel, chassis, wheelSettings, hitDistance, steerValue, deltaTime, true)
		end
		wheel.Force.Force = if grounded then normal * (load + bumpForce) + tireForce else Vector3.zero

		if vehicle.DebugEnabled then
			local handles = getDebugHandles(vehicle, wheel)
			Debug.update(
				handles,
				chassis,
				castType,
				origin,
				up,
				down,
				hitDistance,
				castLift,
				castRadius,
				shapeFrame,
				if castType == "Shape" then wheelSettings.CastShape else nil,
				normal * load,
				tireForce,
				driveForce,
				settings.DebugForceScale,
				wheelSettings.LimitsEnabled,
				wheelSettings.MinLength,
				wheelSettings.MaxLength,
				currentLength
			)
		elseif wheel.DebugHandles then
			clearDebug(wheel)
		end
	end
end

function Simulation.init()
	if connection then
		return
	end
	connection = RunService.PreSimulation:Connect(function(deltaTime)
		for _, vehicle in vehicles do
			stepVehicle(vehicle, deltaTime)
		end
	end)
end

function Simulation.deinit()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for id, vehicle in vehicles do
		Simulation.destroy(id)
	end
end

function Simulation.create(settings: Types.Settings, chassis: BasePart, wheels: { Types.WheelInput }): Types.VehicleData
	assert(typeof(chassis) == "Instance" and chassis:IsA("BasePart"), "chassis must be a BasePart")
	assert(type(wheels) == "table" and #wheels > 0, "at least one wheel Attachment is required")

	local isClient = RunService:IsClient()
	local preparedWheels: { { Attachment: Attachment, Name: string, Override: Types.WheelOverride, VisualSource: Types.WheelModel? } } = {}
	local seenAttachments: { [Attachment]: boolean } = {}
	for _, wheelInput in wheels do
		local attachment: Attachment
		local wheelName: string

		if typeof(wheelInput) == "Instance" then
			attachment = wheelInput :: Attachment
			assert(attachment:IsA("Attachment"), "wheels must contain Attachments")
			wheelName = attachment.Name
		else
			assert(type(wheelInput) == "table", "each wheel must be an Attachment or wheel config")
			local wheelConfig = wheelInput :: { Attachment: Attachment, Name: string? }
			assert(typeof(wheelConfig.Attachment) == "Instance" and wheelConfig.Attachment:IsA("Attachment"), "wheel config Attachment must be an Attachment")
			assert(wheelConfig.Name == nil or (type(wheelConfig.Name) == "string" and wheelConfig.Name ~= ""), "wheel config Name must be a non-empty string")
			attachment = wheelConfig.Attachment
			wheelName = wheelConfig.Name or attachment.Name
		end

		assert(attachment:IsDescendantOf(chassis), "wheel Attachment must be inside the chassis")
		assert(not seenAttachments[attachment], "the same wheel Attachment cannot be listed more than once")
		seenAttachments[attachment] = true

		local override = settings.WheelOverrides[wheelName] or {}
		local visualSource = if isClient and (override.ShowWheel == nil and settings.ShowWheel or override.ShowWheel == true) then (override.Wheel or settings.Wheel) else nil
		validateVisualSource(visualSource)
		table.insert(preparedWheels, {
			Attachment = attachment,
			Name = wheelName,
			Override = table.clone(override),
			VisualSource = visualSource,
		})
	end

	-- Build all visual clones before creating or changing any suspension forces.
	local stagedVisuals: { { Clone: Types.WheelModel, MainPart: BasePart, Motor: Motor6D } } = {}
	local success, failure = pcall(function()
		if isClient then
			for _, prepared in preparedWheels do
				if prepared.VisualSource then
					local clone, mainPart, motor = createVisual(chassis, prepared.Attachment, prepared.Name, prepared.VisualSource)
					table.insert(stagedVisuals, { Clone = clone, MainPart = mainPart, Motor = motor })
				else
					table.insert(stagedVisuals, { Clone = nil :: any, MainPart = nil :: any, Motor = nil :: any })
				end
			end
		end
	end)
	if not success then
		for _, visual in stagedVisuals do
			if visual.Motor then Motor6DCache.Return(visual.Motor) end
			if visual.Clone then visual.Clone:Destroy() end
		end
		error(failure, 0)
	end

	nextId += 1
	local handle: Types.VehicleData = { ID = nextId, Chassis = chassis }
	local vehicle: InternalVehicle = {
		Handle = handle,
		Settings = SettingsModule.copy(settings),
		Wheels = {},
		Throttle = 0,
		Steer = 0,
		Brake = 0,
		IsActive = true,
		DebugEnabled = settings.Debug,
		VelocityDebugHandles = nil,
		ForcesCleared = false,
	}

	for index, preparedWheel in preparedWheels do
		local attachment = preparedWheel.Attachment
		local namedForce = attachment:FindFirstChild("SuspensionForce")
		local force: VectorForce? = if namedForce and namedForce:IsA("VectorForce") then namedForce else nil
		local ownsForce = false
		if not force then
			force = Instance.new("VectorForce")
			force.Name = "SuspensionForce"
			force.Parent = attachment
			ownsForce = true
		end
		force.Attachment0 = attachment
		force.RelativeTo = Enum.ActuatorRelativeTo.World
		force.ApplyAtCenterOfMass = false
		local visual = if isClient then stagedVisuals[index] else nil
		local effectiveWheelSettings = getWheelSettings(settings, preparedWheel.Override)
		table.insert(vehicle.Wheels, {
			Attachment = attachment,
			Force = force,
			OwnsForce = ownsForce,
			Name = preparedWheel.Name,
			Override = preparedWheel.Override,
			CastShapePart = nil,
			CastShapeSource = nil,
			DebugHandles = nil,
			VisualClone = if visual then visual.Clone else nil,
			VisualMainPart = if visual then visual.MainPart else nil,
			VisualMotor = if visual then visual.Motor else nil,
			VisualLength = if effectiveWheelSettings.LimitsEnabled then effectiveWheelSettings.MaxLength else effectiveWheelSettings.FreeLength,
			VisualSpin = 0,
			AngularSpeed = 0,
			ParkedHoldPart = nil,
			ParkedHoldLocalPoint = nil,
			SmoothedNormal = nil,
			State = {
				Name = preparedWheel.Name,
				Grounded = false,
				CurrentLength = settings.FreeLength,
				Load = 0,
				Normal = chassis.CFrame.UpVector,
				Material = nil,
				AngularSpeed = 0,
				SlipRatio = 0,
				SlipAngle = 0,
			},
		})
	end

	vehicles[handle.ID] = vehicle
	return handle
end

function Simulation.update(update: Types.UpdateData)
	assert(type(update) == "table", "update must be a table")
	assert(type(update.ID) == "number" and update.ID == update.ID and update.ID % 1 == 0, "ID must be an integer")

	if update.Throttle ~= nil then
		assert(type(update.Throttle) == "number" and math.abs(update.Throttle) <= 1, "Throttle must be between -1 and 1")
	end
	if update.Steer ~= nil then
		assert(type(update.Steer) == "number" and math.abs(update.Steer) <= 1, "Steer must be between -1 and 1")
	end
	if update.Brake ~= nil then
		assert(type(update.Brake) == "number" and update.Brake >= 0 and update.Brake <= 1, "Brake must be between 0 and 1")
	end
	if update.IsActive ~= nil then
		assert(type(update.IsActive) == "boolean", "IsActive must be a boolean")
	end
	if update.Debug ~= nil then
		assert(type(update.Debug) == "boolean", "Debug must be a boolean")
	end
	if update.WheelOverrides ~= nil then
		assert(type(update.WheelOverrides) == "table", "WheelOverrides must be a table")
		for wheelName, override in update.WheelOverrides do
			assert(type(wheelName) == "string", "WheelOverrides keys must be strings")
			assert(type(override) == "table", "WheelOverrides values must be tables")
			SettingsModule.validateOverride(override)
		end
	end
	if update.ClearOverrides ~= nil then
		assert(type(update.ClearOverrides) == "table", "ClearOverrides must be a table")
		for wheelName, fields in update.ClearOverrides do
			assert(type(wheelName) == "string", "ClearOverrides keys must be strings")
			assert(type(fields) == "table", "ClearOverrides values must be arrays of field names")
			local fieldCount = 0
			for index, field in fields do
				assert(type(index) == "number" and index >= 1 and index % 1 == 0, "ClearOverrides values must be arrays")
				assert(type(field) == "string", "ClearOverrides field names must be strings")
				local valid = field == "TireModel" or field == "WheelInertia" or field == "PeakSlipRatio" or field == "PeakSlipAngle" or field == "SlideGripRatio" or field == "TireSubsteps"
					or field == "CastType" or field == "CastRadius" or field == "CastShape" or field == "Steered" or field == "Driven" or field == "Throttle" or field == "Steer" or field == "Brake"
					or field == "DriveTorque" or field == "BrakeTorque" or field == "MaxSteerAngle" or field == "MaxSpeed"
					or field == "LateralFriction" or field == "LongitudinalFriction" or field == "Stiffness" or field == "Damping"
					or field == "FreeLength" or field == "LimitsEnabled" or field == "MinLength" or field == "MaxLength"
					or field == "MaxForce" or field == "WheelRadius" or field == "LateralGrip" or field == "LongitudinalGrip" or field == "Wheel" or field == "ShowWheel" or field == "VisualWheelOffset"
				assert(valid, "Unknown wheel override field: " .. field)
				fieldCount += 1
			end
			assert(fieldCount == #fields, "ClearOverrides values must be dense arrays")
		end
	end

	local vehicle = vehicles[update.ID]
	if not vehicle then
		return
	end

	local stagedOverrides: { { Wheel: InternalWheel, Override: Types.WheelOverride, VisualSource: Types.WheelModel? } } = {}
	for _, wheel in vehicle.Wheels do
		local merged = table.clone(wheel.Override)
		local clearFields = if update.ClearOverrides then update.ClearOverrides[wheel.Name] else nil
		if clearFields then
			for _, field in clearFields do
				(merged :: any)[field] = nil
			end
		end
		local newFields = if update.WheelOverrides then update.WheelOverrides[wheel.Name] else nil
		if newFields then
			for field, value in newFields do
				(merged :: any)[field] = value
			end
		end
		SettingsModule.validateOverride(merged)
		local effectiveWheelRadius = merged.WheelRadius or vehicle.Settings.WheelRadius
		local effectiveRadius = merged.CastRadius or vehicle.Settings.CastRadius or effectiveWheelRadius
		assert(effectiveRadius > 0 and effectiveRadius <= effectiveWheelRadius, "CastRadius must be positive and no larger than WheelRadius")
		local effectiveCastType = merged.CastType or vehicle.Settings.CastType
		local effectiveCastShape = merged.CastShape or vehicle.Settings.CastShape
		assert(effectiveCastType ~= "Shape" or effectiveCastShape ~= nil, "CastShape is required when CastType is Shape")
		local showWheel = if merged.ShowWheel ~= nil then merged.ShowWheel else vehicle.Settings.ShowWheel
		local visualSource = if RunService:IsClient() and showWheel then (merged.Wheel or vehicle.Settings.Wheel) else nil
		validateVisualSource(visualSource)
		local minLength = merged.MinLength or vehicle.Settings.MinLength
		local maxLength = merged.MaxLength or vehicle.Settings.MaxLength
		assert(minLength <= maxLength, "MinLength override cannot exceed MaxLength")
		table.insert(stagedOverrides, {
			Wheel = wheel,
			Override = merged,
			VisualSource = visualSource,
		})
	end

	local stagedVisuals: { [InternalWheel]: { Clone: Types.WheelModel?, MainPart: BasePart?, Motor: Motor6D? } } = {}
	local visualSuccess, visualFailure = pcall(function()
		if RunService:IsClient() then
			for _, staged in stagedOverrides do
				local oldShowWheel = if staged.Wheel.Override.ShowWheel ~= nil then staged.Wheel.Override.ShowWheel else vehicle.Settings.ShowWheel
				local oldSource = if oldShowWheel then (staged.Wheel.Override.Wheel or vehicle.Settings.Wheel) else nil
				if oldSource ~= staged.VisualSource then
					local replacement: { Clone: Types.WheelModel?, MainPart: BasePart?, Motor: Motor6D? } = { Clone = nil, MainPart = nil, Motor = nil }
					if staged.VisualSource then
						local clone, mainPart, motor = createVisual(vehicle.Handle.Chassis, staged.Wheel.Attachment, staged.Wheel.Name, staged.VisualSource)
						replacement.Clone = clone
						replacement.MainPart = mainPart
						replacement.Motor = motor
					end
					stagedVisuals[staged.Wheel] = replacement
				end
			end
		end
	end)
	if not visualSuccess then
		for _, visual in stagedVisuals do
			if visual.Motor then Motor6DCache.Return(visual.Motor) end
			if visual.Clone then visual.Clone:Destroy() end
		end
		error(visualFailure, 0)
	end

	if update.Throttle ~= nil then
		vehicle.Throttle = update.Throttle
	end
	if update.Steer ~= nil then
		vehicle.Steer = update.Steer
	end
	if update.Brake ~= nil then
		vehicle.Brake = update.Brake
	end
	if update.IsActive ~= nil then
		vehicle.IsActive = update.IsActive
		if not update.IsActive then
			for _, wheel in vehicle.Wheels do
				clearParkedHold(wheel)
			end
		end
	end
	if update.Debug ~= nil then
		vehicle.DebugEnabled = update.Debug
		if not update.Debug then
			clearVelocityDebug(vehicle)
		end
	end
	if update.IsActive == false then
		clearVelocityDebug(vehicle)
	end
	for _, staged in stagedOverrides do
		local oldType = staged.Wheel.Override.CastType or vehicle.Settings.CastType
		local newType = staged.Override.CastType or vehicle.Settings.CastType
		local oldShape = staged.Wheel.Override.CastShape or vehicle.Settings.CastShape
		local newShape = staged.Override.CastShape or vehicle.Settings.CastShape
		if oldType ~= newType or oldShape ~= newShape then clearDebug(staged.Wheel) end
		if newType ~= "Shape" or oldShape ~= newShape then clearCastShape(staged.Wheel) end
		staged.Wheel.Override = staged.Override
		local replacement = stagedVisuals[staged.Wheel]
		if replacement then
			removeVisual(staged.Wheel)
			staged.Wheel.VisualClone = replacement.Clone
			staged.Wheel.VisualMainPart = replacement.MainPart
			staged.Wheel.VisualMotor = replacement.Motor
			local effectiveSettings = getWheelSettings(vehicle.Settings, staged.Wheel.Override)
			staged.Wheel.VisualLength = if effectiveSettings.LimitsEnabled then effectiveSettings.MaxLength else effectiveSettings.FreeLength
			staged.Wheel.VisualSpin = 0
		end
	end
	if update.Debug == false then
		for _, wheel in vehicle.Wheels do clearDebug(wheel) end
	end
end

function Simulation.getWheelStates(id: number): { Types.WheelState }
	local vehicle = vehicles[id]
	if not vehicle then
		return {}
	end
	local result: { Types.WheelState } = {}
	for index, wheel in vehicle.Wheels do
		result[index] = table.clone(wheel.State)
	end
	return result
end


function Simulation.destroy(id: number)
	local vehicle = vehicles[id]
	if not vehicle then
		return
	end
	vehicles[id] = nil
	clearVelocityDebug(vehicle)
	for _, wheel in vehicle.Wheels do
		if wheel.Force.Parent then
			pcall(function()
				wheel.Force.Force = Vector3.zero
			end)
			if wheel.OwnsForce and wheel.Force.Parent then
				wheel.Force:Destroy()
			end
		end
		clearDebug(wheel)
		clearCastShape(wheel)
		removeVisual(wheel)
	end
end

return Simulation
