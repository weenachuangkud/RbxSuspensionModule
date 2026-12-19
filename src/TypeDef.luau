export type GroundDetectionMode = "Raycast" | "Shapecast"

export type SpringConfig = {
	FreeLength: number?,
	MinLength: number?,
	MaxLength: number?,
	Stiffness: number?,
	Damping: number?,
	MaxForce: number?,
}

export type AnimatorConfig = {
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

export type WheelConfig = SpringConfig & AnimatorConfig & {
	Attachment: Attachment,
	VectorForce: VectorForce,
	Direction: Vector3?,
	GroundCheckHeight: number?,
	RaycastParams: RaycastParams?,
	Enabled: boolean?,
}

export type GroundData = {
	IsGrounded: boolean,
	Compression: number,
	Length: number,
	GroundResult: RaycastResult?,
}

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

export type WheelReadData = {
	Key: string | number?,
	Attachment: Attachment,
	VectorForce: VectorForce,
	IsGrounded: boolean,
	Compression: number,
	Length: number,
	Force: Vector3,
	GroundResult: RaycastResult?,
	Enabled: boolean,
	DebugEnabled: boolean,
}

export type WheelData = {
	Key: string | number?,
	Chassis: BasePart,
	Attachment: Attachment,
	VectorForce: VectorForce,
	ForceAttachment: Attachment,
	CreatedForceAttachment: Attachment?,
	OriginalForceAttachment: Attachment?,
	OriginalRelativeTo: Enum.ActuatorRelativeTo,
	OriginalApplyAtCenterOfMass: boolean,
	RaycastParams: RaycastParams,
	Direction: Vector3,

	FreeLength: number,
	MinLength: number,
	MaxLength: number,
	GroundCheckHeight: number,
	Stiffness: number,
	Damping: number,
	MaxForce: number,
	Enabled: boolean,
	DebugEnabled: boolean,

	IsGrounded: boolean,
	Compression: number,
	Length: number,
	Force: Vector3,
	GroundResult: RaycastResult?,
	Animator: AnimatorData?,
	DebugFolder: Folder?,
	DebugRay: CylinderHandleAdornment?,
	DebugOriginAdornment: SphereHandleAdornment?,
	DebugHit: SphereHandleAdornment?,
	DebugLabel: BillboardGui?,
	DebugOrigin: Vector3,
	DebugEnd: Vector3,
	Destroyed: boolean,
}

export type WheelConfigMap = { [string | number]: WheelConfig }
export type WheelSelector = string | number

export type CollectionConfig = {
	Chassis: BasePart,
	Wheels: WheelConfigMap,
}

export type CollectionData = {
	Chassis: BasePart,
	Wheels: {WheelData},
	Count: number,
}

return {}
