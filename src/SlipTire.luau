--!strict

local Tire = require(script.Parent.Tire)

local SlipTire = {}

export type Parameters = {
	LateralGrip: number,
	LongitudinalGrip: number,
	WheelRadius: number,
	WheelInertia: number,
	DriveTorque: number,
	BrakeTorque: number,
	MaxSpeed: number,
	PeakSlipRatio: number,
	PeakSlipAngle: number,
	SlideGripRatio: number,
	TireSubsteps: number,
}

local function sign(value: number): number
	if value > 0 then return 1 end
	if value < 0 then return -1 end
	return 0
end

local function gripCurve(slip: number, peak: number, slideRatio: number): number
	local normalized = slip / peak
	if normalized <= 1 then
		return normalized
	end
	local blend = math.clamp((normalized - 1) / 3, 0, 1)
	local smooth = blend * blend * (3 - 2 * blend)
	return 1 - (1 - slideRatio) * smooth
end

local function getDriveTorque(angularSpeed: number, throttle: number, driven: boolean, settings: Parameters): number
	local surfaceSpeed = angularSpeed * settings.WheelRadius
	if driven and (math.abs(surfaceSpeed) < settings.MaxSpeed or throttle * surfaceSpeed < 0) then
		return throttle * settings.DriveTorque
	end
	return 0
end

local function applyBrake(angularSpeed: number, brake: number, inertia: number, deltaTime: number, settings: Parameters): number
	if brake <= 0 or angularSpeed == 0 then return 0 end
	local maximum = brake * settings.BrakeTorque
	local stoppingTorque = math.abs(angularSpeed) * inertia / math.max(deltaTime, 1e-5)
	return -sign(angularSpeed) * math.min(maximum, stoppingTorque)
end

function SlipTire.spin(
	angularSpeed: number,
	throttle: number,
	brake: number,
	driven: boolean,
	deltaTime: number,
	settings: Parameters
): number
	local inertia = settings.WheelInertia
	local driveTorque = getDriveTorque(angularSpeed, throttle, driven, settings)
	local nextSpeed = angularSpeed + driveTorque / inertia * deltaTime
	local brakeTorque = applyBrake(nextSpeed, brake, inertia, deltaTime, settings)
	return nextSpeed + brakeTorque / inertia * deltaTime
end

function SlipTire.solve(
	velocity: Vector3,
	forward: Vector3,
	right: Vector3,
	normal: Vector3,
	load: number,
	mass: number,
	throttle: number,
	brake: number,
	isDriven: boolean,
	steerAngle: number,
	up: Vector3,
	deltaTime: number,
	angularSpeed: number,
	settings: Parameters
): (Vector3, number, number, number, number)
	local groundForward, groundRight = Tire.getGroundAxes(forward, right, normal, up, steerAngle)
	if groundForward == Vector3.zero or groundRight == Vector3.zero or load <= 0 then
		local nextSpeed = SlipTire.spin(angularSpeed, throttle, brake, isDriven, deltaTime, settings)
		return Vector3.zero, 0, nextSpeed, 0, 0
	end

	local forwardSpeed = velocity:Dot(groundForward)
	local sidewaysSpeed = velocity:Dot(groundRight)
	local substep = deltaTime / settings.TireSubsteps
	local totalLongitudinal = 0
	local totalLateral = 0
	local slipRatio = 0
	local slipAngle = 0

	for _ = 1, settings.TireSubsteps do
		local denominator = math.max(math.abs(forwardSpeed), 4)
		slipRatio = (angularSpeed * settings.WheelRadius - forwardSpeed) / denominator
		slipAngle = math.atan2(sidewaysSpeed, denominator)

		local longitudinalGrip = settings.LongitudinalGrip
		local lateralGrip = settings.LateralGrip
		local longitudinal = sign(slipRatio) * load * longitudinalGrip * gripCurve(math.abs(slipRatio), settings.PeakSlipRatio, settings.SlideGripRatio)
		local lateral = -sign(slipAngle) * load * lateralGrip * gripCurve(math.abs(slipAngle), settings.PeakSlipAngle, settings.SlideGripRatio)

		-- The implicit stiffness terms damp the force response at low speed.
		local longitudinalStiffness = load * longitudinalGrip / (denominator * settings.PeakSlipRatio)
		local lateralStiffness = load * lateralGrip / (denominator * settings.PeakSlipAngle)
		longitudinal /= 1 + substep * longitudinalStiffness / mass
		lateral /= 1 + substep * lateralStiffness / mass

		local normalizedLongitudinal = if longitudinalGrip > 0 then longitudinal / (load * longitudinalGrip) else 0
		local normalizedLateral = if lateralGrip > 0 then lateral / (load * lateralGrip) else 0
		local gripMagnitude = math.sqrt(normalizedLongitudinal ^ 2 + normalizedLateral ^ 2)
		if gripMagnitude > 1 then
			longitudinal /= gripMagnitude
			lateral /= gripMagnitude
		end

		local driveTorque = getDriveTorque(angularSpeed, throttle, isDriven, settings)
		local nextSpeed = angularSpeed + (driveTorque - longitudinal * settings.WheelRadius) / settings.WheelInertia * substep
		local brakeTorque = applyBrake(nextSpeed, brake, settings.WheelInertia, substep, settings)
		angularSpeed = nextSpeed + brakeTorque / settings.WheelInertia * substep
		forwardSpeed += longitudinal / mass * substep
		sidewaysSpeed += lateral / mass * substep

		totalLongitudinal += longitudinal
		totalLateral += lateral
	end

	local averageLongitudinal = totalLongitudinal / settings.TireSubsteps
	local averageLateral = totalLateral / settings.TireSubsteps
	local driveForce = if isDriven and throttle ~= 0 then averageLongitudinal else 0
	return groundForward * averageLongitudinal + groundRight * averageLateral, driveForce, angularSpeed, slipRatio, slipAngle
end

return SlipTire
