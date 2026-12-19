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
	RotationAxis: Vector3?,
	RollingDirection: Vector3?,
	PositionAxis: Vector3?,
	RotationOffset: CFrame?,
	PositionOffset: CFrame?,
	InitialRotation: number?,
	AnimationEnabled: boolean?,
}

export type FrictionConfig = {
	Enabled: boolean?,
	SideGrip: number?,
	SideStiffness: number?,
}

export type WheelConfig = SpringConfig & AnimatorConfig & {
	Friction: FrictionConfig?,
	Attachment: Attachment,
	VectorForce: VectorForce,
	Direction: Vector3?,
	WheelRadius: number?,
	RaycastParams: RaycastParams?,
	Enabled: boolean?,
}

export type AnimatorData = {
	Motor: Motor6D,
	BaseTransform: CFrame,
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

export type DebugData = {
	Folder: Folder,
	WheelRadiusRay: CylinderHandleAdornment,
	SuspensionRay: CylinderHandleAdornment,
	OriginAdornment: SphereHandleAdornment,
	WheelCenterAdornment: SphereHandleAdornment,
	HitAdornment: SphereHandleAdornment,
	Origin: Vector3,
	Direction: Vector3,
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
	WheelRadius: number,
	Stiffness: number,
	Damping: number,
	MaxForce: number,
	Enabled: boolean,
	DebugEnabled: boolean,
	FrictionEnabled: boolean,
	SideGrip: number,
	SideStiffness: number,
	FrictionAttachment: Attachment?,
	FrictionVectorForce: VectorForce?,

	IsGrounded: boolean,
	Compression: number,
	Length: number,
	Force: Vector3,
	GroundResult: RaycastResult?,
	Animator: AnimatorData?,
	Debug: DebugData?,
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
