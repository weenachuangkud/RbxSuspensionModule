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

local function getRaycastParams(chassis: BasePart): RaycastParams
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
	;(wheel :: any).DebugHandles = handles
	table.insert(vehicle.CreatedDebug, handles.Ray)
	table.insert(vehicle.CreatedDebug, handles.Wheel)
	return handles
end

local function stepVehicle(vehicle: InternalVehicle, deltaTime: number)
	local chassis = vehicle.Handle.Chassis
	if not chassis.Parent then
		return
	end

	if not vehicle.IsActive then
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
			wheel.Force.Force = Vector3.zero
			continue
		end

		local wheelSettings = getWheelSettings(settings, wheel.Override)
		local origin = attachment.WorldPosition
		local rayLength = wheelSettings.WheelRadius + if wheelSettings.LimitsEnabled then wheelSettings.MaxLength else wheelSettings.FreeLength
		local direction = down * rayLength
		local result = workspace:Raycast(origin, direction, params)
		local hitDistance = if result then result.Distance else rayLength
		local currentLength = hitDistance - wheelSettings.WheelRadius
		local grounded = result ~= nil
		local normal = if result then result.Normal else up
		local material = if result then result.Material else nil

		local verticalSpeed = 0
		if grounded then
			verticalSpeed = chassis:GetVelocityAtPosition(origin):Dot(up)
		end

		local steerAngle = if wheel.Override.Steered then -vehicle.Steer * math.rad(wheelSettings.MaxSteerAngle) else 0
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

			local velocity = chassis:GetVelocityAtPosition(origin)
			local forward = chassis.CFrame.LookVector
			local right = chassis.CFrame.RightVector
			tireForce = Tire.solve(
				velocity,
				forward,
				right,
				normal,
				load,
				massPerWheel,
				vehicle.Throttle,
				vehicle.Brake,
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

		wheel.State = {
			Name = wheel.Name,
			Grounded = grounded,
			CurrentLength = currentLength,
			Load = load,
			Normal = normal,
			Material = material,
		}
		wheel.Force.Force = if grounded then up * load + tireForce else Vector3.zero

		if vehicle.DebugEnabled then
			local handles = getDebugHandles(vehicle, wheel)
			local wheelCenter = origin + down * currentLength
			local wheelAxle = CFrame.fromAxisAngle(up, steerAngle):VectorToWorldSpace(chassis.CFrame.RightVector)
			Debug.update(handles, chassis, origin, origin + direction, wheelCenter, wheelAxle, wheelSettings.WheelRadius, grounded)
		elseif wheel.DebugHandles then
			Debug.destroy(wheel.DebugHandles)
			;(wheel :: any).DebugHandles = nil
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
	assert(chassis:IsA("BasePart"), "chassis must be a BasePart")
	assert(#wheels > 0, "at least one wheel Attachment is required")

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
		CreatedDebug = {},
	}

	for _, wheelInput in wheels do
		local attachment: Attachment
		local wheelName: string
		if typeof(wheelInput) == "Instance" then
			attachment = wheelInput :: Attachment
			wheelName = attachment.Name
		else
			attachment = wheelInput.Attachment
			wheelName = wheelInput.Name or attachment.Name
		end
		assert(attachment:IsA("Attachment"), "wheels must contain Attachments")
		assert(typeof(wheelName) == "string", "wheel Name must be a string")
		local override = settings.WheelOverrides[wheelName] or {}
		local mergedMinLength = override.MinLength or settings.MinLength
		local mergedMaxLength = override.MaxLength or settings.MaxLength
		assert(mergedMinLength <= mergedMaxLength, "MinLength override cannot exceed MaxLength")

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
			Name = wheelName,
			Override = table.clone(settings.WheelOverrides[wheelName] or {}),
			State = {
				Name = wheelName,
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
	local vehicle = vehicles[update.ID]
	if not vehicle then
		return
	end
	if update.Throttle ~= nil then
		assert(math.abs(update.Throttle) <= 1, "Throttle must be between -1 and 1")
		vehicle.Throttle = update.Throttle
	end
	if update.Steer ~= nil then
		assert(math.abs(update.Steer) <= 1, "Steer must be between -1 and 1")
		vehicle.Steer = update.Steer
	end
	if update.Brake ~= nil then
		assert(update.Brake >= 0 and update.Brake <= 1, "Brake must be between 0 and 1")
		vehicle.Brake = update.Brake
	end
	if update.IsActive ~= nil then
		vehicle.IsActive = update.IsActive
	end
	if update.Debug ~= nil then
		vehicle.DebugEnabled = update.Debug
	end
	if update.WheelOverrides then
		for wheelName, override in update.WheelOverrides do
			for _, wheel in vehicle.Wheels do
				if wheel.Name == wheelName then
					SettingsModule.validateOverride(override)
					local merged = SettingsModule.mergeOverride(wheel.Override, override)
					local minLength = merged.MinLength or vehicle.Settings.MinLength
					local maxLength = merged.MaxLength or vehicle.Settings.MaxLength
					assert(minLength <= maxLength, "MinLength override cannot exceed MaxLength")
					wheel.Override = merged
				end
			end
		end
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
		if wheel.DebugHandles then
			Debug.destroy(wheel.DebugHandles)
		end
	end
	for _, instance in vehicle.CreatedDebug do
		if instance.Parent then
			instance:Destroy()
		end
	end
end

return Simulation
