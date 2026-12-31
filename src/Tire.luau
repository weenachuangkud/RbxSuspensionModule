--!strict

local Tire = {}

function Tire.getGroundAxes(forward: Vector3, right: Vector3, normal: Vector3, up: Vector3, steerAngle: number): (Vector3, Vector3)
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

export type Parameters = {
	LateralFriction: number,
	LongitudinalFriction: number,
	LateralGrip: number,
	LongitudinalGrip: number,
	WheelRadius: number,
	DriveTorque: number,
	BrakeTorque: number,
	MaxSpeed: number,
}

function Tire.solve(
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
	settings: Parameters
): Vector3
	local groundForward, groundRight = Tire.getGroundAxes(forward, right, normal, up, steerAngle)
	if groundForward == Vector3.zero or groundRight == Vector3.zero then
		return Vector3.zero
	end

	local forwardSpeed = velocity:Dot(groundForward)
	local sidewaysSpeed = velocity:Dot(groundRight)
	local lateral = -sidewaysSpeed * settings.LateralFriction * mass
	local drive = 0

	if isDriven and math.abs(forwardSpeed) <= settings.MaxSpeed then
		drive = throttle * settings.DriveTorque / settings.WheelRadius
	end

	local braking = 0
	if brake > 0 then
		braking = math.min(brake * settings.BrakeTorque / settings.WheelRadius, math.abs(forwardSpeed) * mass * 10)
		if forwardSpeed > 0 then
			braking = -braking
		end
	end

	local longitudinal = drive - forwardSpeed * settings.LongitudinalFriction * mass + braking
	lateral = math.clamp(lateral, -load * settings.LateralGrip, load * settings.LateralGrip)
	longitudinal = math.clamp(longitudinal, -load * settings.LongitudinalGrip, load * settings.LongitudinalGrip)

	return groundRight * lateral + groundForward * longitudinal
end

return Tire
