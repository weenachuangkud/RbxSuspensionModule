local WheelAnimator = {}

local function GetAnimatorConfig(Config)
	local Motor = Config.Motor
	if not Motor or not Motor:IsA("Motor6D") then
		return nil
	end

	return {
		Motor = Motor,
		BaseTransform = Motor.Transform,
		Radius = math.max(Config.Radius or 1, 0.001),
		RotationAxis = (Config.RotationAxis or Vector3.xAxis).Unit,
		RollingDirection = (Config.RollingDirection or Vector3.new(0, 0, -1)).Unit,
		PositionAxis = (Config.PositionAxis or Vector3.yAxis).Unit,
		RotationOffset = Config.RotationOffset or CFrame.identity,
		PositionOffset = Config.PositionOffset or CFrame.identity,
		Rotation = Config.InitialRotation or 0,
		Enabled = Config.AnimationEnabled ~= false,
	}
end

function WheelAnimator.Create(Data, Index, Config)
	Data.Motors[Index] = GetAnimatorConfig(Config)
end

function WheelAnimator.Update(Data, Index, Chassis, Attachment, Compression, DeltaTime)
	local Animator = Data.Motors[Index]
	if not Animator or not Animator.Enabled then
		return
	end

	local Motor = Animator.Motor
	if not Motor.Parent then
		Data.Motors[Index] = nil
		return
	end

	local Velocity = Chassis:GetVelocityAtPosition(Attachment.WorldPosition)
	local RollingDirection = Chassis.CFrame:VectorToWorldSpace(Animator.RollingDirection)
	local LinearSpeed = Velocity:Dot(RollingDirection)

	Animator.Rotation += (LinearSpeed / Animator.Radius) * DeltaTime

	local Position = CFrame.new(Animator.PositionAxis * -Compression)
	local Rotation = CFrame.fromAxisAngle(Animator.RotationAxis, Animator.Rotation)
	Motor.Transform = Animator.BaseTransform
		* Animator.PositionOffset
		* Position
		* Animator.RotationOffset
		* Rotation
end

function WheelAnimator.SetEnabled(Data, Index, Enabled)
	local Animator = Data.Motors[Index]
	if Animator then
		Animator.Enabled = Enabled
	end
end

function WheelAnimator.Remove(Data, Index)
	Data.Motors[Index] = nil
end

return WheelAnimator
