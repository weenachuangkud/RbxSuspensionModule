local WheelAnimator = {}

export type AnimatorData = {
	Motor: Motor6D,
	BaseTransform: CFrame,
	Radius: number,
	RotationAxis: Vector3,
	RollingDirection: Vector3,
	PositionAxis: Vector3,
	RotationOffset: CFrame,
	PositionOffset: CFrame,
	Rotation: number,
	Enabled: boolean,
}

type WheelData = {
	Animator: AnimatorData?,
	Attachment: Attachment,
	Chassis: BasePart,
	Compression: number,
}

type AnimatorConfig = {
	Motor: Motor6D?,
	Radius: number?,
	RotationAxis: Vector3?,
	RollingDirection: Vector3?,
	PositionAxis: Vector3?,
	RotationOffset: CFrame?,
	PositionOffset: CFrame?,
	InitialRotation: number?,
	AnimationEnabled: boolean?,
}

local function GetConfig(Config: AnimatorConfig, Existing: AnimatorData?): AnimatorData?
	local Motor: Motor6D? = Config.Motor or (Existing and Existing.Motor)
	if not Motor or not Motor:IsA("Motor6D") then
		return nil
	end

	local Enabled: boolean = Existing == nil or Existing.Enabled
	if Config.AnimationEnabled ~= nil then
		Enabled = Config.AnimationEnabled
	end

	return {
		Motor = Motor,
		BaseTransform = Existing and Existing.Motor == Motor and Existing.BaseTransform or Motor.Transform,
		Radius = math.max(Config.Radius or (Existing and Existing.Radius) or 1, 0.001),
		RotationAxis = (Config.RotationAxis or (Existing and Existing.RotationAxis) or Vector3.xAxis).Unit,
		RollingDirection = (Config.RollingDirection or (Existing and Existing.RollingDirection) or Vector3.new(0, 0, -1)).Unit,
		PositionAxis = (Config.PositionAxis or (Existing and Existing.PositionAxis) or Vector3.yAxis).Unit,
		RotationOffset = Config.RotationOffset or (Existing and Existing.RotationOffset) or CFrame.identity,
		PositionOffset = Config.PositionOffset or (Existing and Existing.PositionOffset) or CFrame.identity,
		Rotation = Config.InitialRotation or (Existing and Existing.Rotation) or 0,
		Enabled = Enabled,
	}
end

function WheelAnimator.Create(Data: WheelData, Config: AnimatorConfig)
	Data.Animator = GetConfig(Config)
end

function WheelAnimator.UpdateConfig(Data: WheelData, Config: AnimatorConfig)
	local HasConfig: boolean = Config.Motor ~= nil
		or Config.Radius ~= nil
		or Config.RotationAxis ~= nil
		or Config.RollingDirection ~= nil
		or Config.PositionAxis ~= nil
		or Config.RotationOffset ~= nil
		or Config.PositionOffset ~= nil
		or Config.InitialRotation ~= nil
		or Config.AnimationEnabled ~= nil

	if not HasConfig then
		return
	end

	local Existing: AnimatorData? = Data.Animator
	if Existing and Config.Motor and Existing.Motor ~= Config.Motor and Existing.Motor.Parent then
		Existing.Motor.Transform = Existing.BaseTransform
	end

	local Animator: AnimatorData? = GetConfig(Config, Existing)
	Data.Animator = Animator

	if Animator and not Animator.Enabled and Animator.Motor.Parent then
		Animator.Motor.Transform = Animator.BaseTransform
	end
end

function WheelAnimator.Reset(Data: WheelData)
	local Animator: AnimatorData? = Data.Animator
	if Animator and Animator.Motor.Parent then
		Animator.Motor.Transform = Animator.BaseTransform
	end
end

function WheelAnimator.Update(Data: WheelData, DeltaTime: number)
	local Animator: AnimatorData? = Data.Animator
	local Attachment: Attachment = Data.Attachment
	local Chassis: BasePart = Data.Chassis

	if not Animator or not Animator.Enabled or not Attachment.Parent or not Chassis.Parent then
		return
	end

	local Motor: Motor6D = Animator.Motor
	if not Motor.Parent then
		Data.Animator = nil
		return
	end

	local Velocity: Vector3 = Chassis:GetVelocityAtPosition(Attachment.WorldPosition)
	local RollingDirection: Vector3 = Chassis.CFrame:VectorToWorldSpace(Animator.RollingDirection)
	local LinearSpeed: number = Velocity:Dot(RollingDirection)

	Animator.Rotation += (LinearSpeed / Animator.Radius) * DeltaTime

	local Position: CFrame = CFrame.new(Animator.PositionAxis * Data.Compression)
	local Rotation: CFrame = CFrame.fromAxisAngle(Animator.RotationAxis, Animator.Rotation)
	Motor.Transform = Animator.BaseTransform
		* Animator.PositionOffset
		* Position
		* Animator.RotationOffset
		* Rotation
end

return WheelAnimator
