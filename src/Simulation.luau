--!strict

local RunService = game:GetService("RunService")
local Spring = require(script.Parent.Spring)
local Tire = require(script.Parent.Tire)
local Debug = require(script.Parent.Debug)
local SettingsModule = require(script.Parent.Settings)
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


local function clearDebug(wheel: InternalWheel)
	if wheel.DebugHandles then Debug.destroy(wheel.DebugHandles); wheel.DebugHandles = nil end
end

local function clearCastShape(wheel: InternalWheel)
	if wheel.CastShapePart then wheel.CastShapePart:Destroy(); wheel.CastShapePart = nil; wheel.CastShapeSource = nil end
end

local function clearParkedHold(wheel: InternalWheel)
	wheel.ParkedHoldPart = nil
	wheel.ParkedHoldLocalPoint = nil
end

local function transferParkedHold(wheel: InternalWheel, newPart: BasePart)
	local oldPart = wheel.ParkedHoldPart
	local localPoint = wheel.ParkedHoldLocalPoint
	if oldPart == nil or localPoint == nil or not oldPart.Anchored or not newPart.Anchored then
		clearParkedHold(wheel)
		return
	end

	local worldPoint = oldPart.CFrame:PointToWorldSpace(localPoint)
	wheel.ParkedHoldPart = newPart
	wheel.ParkedHoldLocalPoint = newPart.CFrame:PointToObjectSpace(worldPoint)
end

local function getGroundAxes(forward: Vector3, right: Vector3, normal: Vector3, up: Vector3, steerAngle: number): (Vector3, Vector3)
	local groundForward = forward - normal * forward:Dot(normal)
	local groundRight = right - normal * right:Dot(normal)

	if groundForward.Magnitude < 1e-5 or groundRight.Magnitude < 1e-5 then
		return Vector3.zero, Vector3.zero
	end

	groundForward = groundForward.Unit
	groundRight = groundRight.Unit

	if steerAngle ~= 0 then
		local rotation = CFrame.fromAxisAngle(up, steerAngle)
		groundForward = rotation:VectorToWorldSpace(groundForward)
		groundRight = rotation:VectorToWorldSpace(groundRight)
		groundForward = groundForward - normal * groundForward:Dot(normal)
		groundRight = groundRight - normal * groundRight:Dot(normal)
		if groundForward.Magnitude < 1e-5 or groundRight.Magnitude < 1e-5 then
			return Vector3.zero, Vector3.zero
		end
		groundForward = groundForward.Unit
		groundRight = groundRight.Unit
	end

	return groundForward, groundRight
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
	local storedPoint = wheel.ParkedHoldLocalPoint
	if wheel.ParkedHoldPart ~= part or storedPoint == nil then
		local localPoint = part.CFrame:PointToObjectSpace(contactPoint)
		wheel.ParkedHoldPart = part
		wheel.ParkedHoldLocalPoint = localPoint
		storedPoint = localPoint
	end

	local holdPoint = part.CFrame:PointToWorldSpace(storedPoint)
	local offset = holdPoint - contactPoint
	local tangentOffset = offset - normal * offset:Dot(normal)
	local desiredForce = mass * (tangentOffset * 200 - tangentVelocity * 28)

	local lateral = desiredForce:Dot(groundRight)
	local longitudinal = desiredForce:Dot(groundForward)
	local maxLateral = load * lateralGrip
	local maxLongitudinal = load * longitudinalGrip
	local exceeded = math.abs(lateral) > maxLateral or math.abs(longitudinal) > maxLongitudinal

	local force = groundRight * math.clamp(lateral, -maxLateral, maxLateral)
		+ groundForward * math.clamp(longitudinal, -maxLongitudinal, maxLongitudinal)

	if exceeded then
		wheel.ParkedHoldLocalPoint = part.CFrame:PointToObjectSpace(contactPoint)
	end

	return force
end

local function stepVehicle(vehicle: InternalVehicle, deltaTime: number)
	local chassis = vehicle.Handle.Chassis
	if not chassis.Parent then
		return
	end

	if not vehicle.IsActive then
		for _, wheel in vehicle.Wheels do
			clearParkedHold(wheel)
			clearDebug(wheel)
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

	local settings = vehicle.Settings
	local params = getRaycastParams(chassis)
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
		local castOrigin = origin
		local shapeFrame: CFrame? = nil
		local result: RaycastResult?
		if castType == "Sphere" then
			castOrigin = origin + up * castRadius
			result = workspace:Spherecast(castOrigin, castRadius, down * rayLength, params)
		elseif castType == "Shape" then
			local source = wheelSettings.CastShape :: BasePart
			local frame = getShapeFrame(origin, chassis, steerAngle)
			local extent = getShapeExtent(source, frame, up)
			shapeFrame = frame + up * extent
			local castShape = getCastShape(wheel, source)
			castShape.CFrame = shapeFrame
			result = workspace:Shapecast(castShape, down * rayLength, getRaycastParams(chassis, source))
		else
			clearCastShape(wheel)
			result = workspace:Raycast(origin, down * rayLength, params)
		end
		local hitDistance = if result then result.Distance else rayLength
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
		local wheelSteer = wheel.Override.Steer
		local wheelBrake = wheel.Override.Brake
		local throttle = if wheelThrottle ~= nil then wheelThrottle else vehicle.Throttle
		local steer = if wheelSteer ~= nil then wheelSteer else vehicle.Steer
		local brake = if wheelBrake ~= nil then wheelBrake else vehicle.Brake
		local load = 0
		local tireForce = Vector3.zero
		if grounded then
			load = Spring.solve(currentLength, verticalSpeed, {
				Stiffness = wheelSettings.Stiffness,
				Damping = wheelSettings.Damping,
				FreeLength = wheelSettings.FreeLength,
				MaxForce = wheelSettings.MaxForce,
			})

			if wheelSettings.LimitsEnabled and currentLength < wheelSettings.MinLength then
				local compressionSpeed = math.max(-verticalSpeed, 0)
				load += compressionSpeed * massPerWheel / math.max(deltaTime, 1 / 240)
			end

			local hitResult = result :: RaycastResult
			local contactPart = hitResult.Instance :: BasePart
			local contactPoint = if castType == "Ray" then hitResult.Position else origin + down * hitDistance
			local chassisVelocity = chassis:GetVelocityAtPosition(contactPoint)
			local surfaceVelocity = contactPart:GetVelocityAtPosition(contactPoint)
			local relativeVelocity = chassisVelocity - surfaceVelocity
			local tangentVelocity = relativeVelocity - normal * relativeVelocity:Dot(normal)
			local groundSpeed = tangentVelocity.Magnitude
			local groundForward, groundRight = getGroundAxes(
				chassis.CFrame.LookVector,
				chassis.CFrame.RightVector,
				normal,
				up,
				steerAngle
			)

			local parkedHoldConditions = brake == 1 and throttle == 0
			if wheel.ParkedHoldPart and wheel.ParkedHoldPart ~= contactPart then
				transferParkedHold(wheel, contactPart)
			end
			if wheel.ParkedHoldPart and not parkedHoldConditions then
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
				local velocity = chassis:GetVelocityAtPosition(contactPoint)
				tireForce = Tire.solve(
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
		end

		wheel.State = {
			Name = wheel.Name,
			Grounded = grounded,
			CurrentLength = currentLength,
			Load = load,
			Normal = normal,
			Material = material,
		}
		wheel.Force.Force = if grounded then normal * load + tireForce else Vector3.zero

		if vehicle.DebugEnabled then
			local handles = getDebugHandles(vehicle, wheel)
			local castEnd = castOrigin + down * hitDistance
			Debug.updateRay(handles, chassis, origin, origin + down * rayLength)
			if castType == "Sphere" then
				Debug.updateSphere(handles, chassis, castEnd, castRadius)
			elseif castType == "Shape" then
				Debug.updateShape(handles, chassis, wheelSettings.CastShape :: BasePart, (shapeFrame :: CFrame) + down * hitDistance)
			else
				if handles.Sphere then handles.Sphere:Destroy(); handles.Sphere = nil end
				if handles.Shape then handles.Shape:Destroy(); handles.Shape = nil end
			end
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
	SettingsModule.validate(settings)
	assert(typeof(chassis) == "Instance" and chassis:IsA("BasePart"), "chassis must be a BasePart")
	assert(type(wheels) == "table" and #wheels > 0, "at least one wheel Attachment is required")

	local preparedWheels: { { Attachment: Attachment, Name: string, Override: Types.WheelOverride } } = {}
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
			assert(wheelConfig.Name == nil or type(wheelConfig.Name) == "string", "wheel config Name must be a string")
			attachment = wheelConfig.Attachment
			wheelName = wheelConfig.Name or attachment.Name
		end

		assert(not seenAttachments[attachment], "the same wheel Attachment cannot be listed more than once")
		seenAttachments[attachment] = true

		local override = settings.WheelOverrides[wheelName] or {}
		local effective = table.clone(settings)
		for key, value in override do (effective :: any)[key] = value end
		assert(effective.CastType ~= "Shape" or effective.CastShape ~= nil, "CastShape is required when CastType is Shape")
		local effectiveRadius = effective.CastRadius or effective.WheelRadius
		assert(effectiveRadius > 0 and effectiveRadius <= effective.WheelRadius, "CastRadius must be positive and no larger than WheelRadius")
		local mergedMinLength = override.MinLength or settings.MinLength
		local mergedMaxLength = override.MaxLength or settings.MaxLength
		assert(mergedMinLength <= mergedMaxLength, "MinLength override cannot exceed MaxLength")

		table.insert(preparedWheels, {
			Attachment = attachment,
			Name = wheelName,
			Override = table.clone(override),
		})
	end

	nextId += 1
	local handle: Types.VehicleData = {
		ID = nextId,
		Chassis = chassis,
	}
	local vehicle: InternalVehicle = {
		Handle = handle,
		Settings = SettingsModule.copy(settings),
		Wheels = {},
		Throttle = 0,
		Steer = 0,
		Brake = 0,
		IsActive = true,
		DebugEnabled = settings.Debug,
		ForcesCleared = false,
	}

	for _, preparedWheel in preparedWheels do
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
		table.insert(vehicle.Wheels, {
			Attachment = attachment,
			Force = force,
			OwnsForce = ownsForce,
			Name = preparedWheel.Name,
			Override = preparedWheel.Override,
			ParkedHoldPart = nil,
			ParkedHoldLocalPoint = nil,
			SmoothedNormal = nil,
			CastShapePart = nil,
			CastShapeSource = nil,
			State = {
				Name = preparedWheel.Name,
				Grounded = false,
				CurrentLength = settings.FreeLength,
				Load = 0,
				Normal = chassis.CFrame.UpVector,
				Material = nil,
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
				local valid = field == "CastType" or field == "CastRadius" or field == "CastShape" or field == "Steered" or field == "Driven" or field == "Throttle" or field == "Steer" or field == "Brake"
					or field == "DriveTorque" or field == "BrakeTorque" or field == "MaxSteerAngle" or field == "MaxSpeed"
					or field == "LateralFriction" or field == "LongitudinalFriction" or field == "Stiffness" or field == "Damping"
					or field == "FreeLength" or field == "LimitsEnabled" or field == "MinLength" or field == "MaxLength"
					or field == "MaxForce" or field == "WheelRadius" or field == "LateralGrip" or field == "LongitudinalGrip"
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

	local stagedOverrides: { { Wheel: InternalWheel, Override: Types.WheelOverride } } = {}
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
		local minLength = merged.MinLength or vehicle.Settings.MinLength
		local maxLength = merged.MaxLength or vehicle.Settings.MaxLength
		assert(minLength <= maxLength, "MinLength override cannot exceed MaxLength")
		table.insert(stagedOverrides, {
			Wheel = wheel,
			Override = merged,
		})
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
	end
	for _, staged in stagedOverrides do
		local oldType = staged.Wheel.Override.CastType or vehicle.Settings.CastType
		local newType = staged.Override.CastType or vehicle.Settings.CastType
		local oldShape = staged.Wheel.Override.CastShape or vehicle.Settings.CastShape
		local newShape = staged.Override.CastShape or vehicle.Settings.CastShape
		if oldType ~= newType or oldShape ~= newShape then clearDebug(staged.Wheel) end
		if newType ~= "Shape" or oldShape ~= newShape then clearCastShape(staged.Wheel) end
		staged.Wheel.Override = staged.Override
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
	for _, wheel in vehicle.Wheels do
		wheel.Force.Force = Vector3.zero
		if wheel.OwnsForce then
			wheel.Force:Destroy()
		end
		clearDebug(wheel)
		clearCastShape(wheel)
	end
end

return Simulation
