--!strict

export type WheelModel = BasePart | Model

export type WheelOverride = {
	TireModel: ("Simple" | "Slip")?,
	WheelInertia: number?,
	PeakSlipRatio: number?,
	PeakSlipAngle: number?,
	SlideGripRatio: number?,
	TireSubsteps: number?,
	CastType: ("Ray" | "Sphere" | "Shape")?,
	CastRadius: number?,
	CastShape: BasePart?,
	Steered: boolean?,
	Driven: boolean?,
	Throttle: number?,
	Steer: number?,
	Brake: number?,
	DriveTorque: number?,
	BrakeTorque: number?,
	MaxSteerAngle: number?,
	MaxSpeed: number?,
	LateralFriction: number?,
	LongitudinalFriction: number?,
	Stiffness: number?,
	Damping: number?,
	FreeLength: number?,
	LimitsEnabled: boolean?,
	MinLength: number?,
	MaxLength: number?,
	MaxForce: number?,
	WheelRadius: number?,
	LateralGrip: number?,
	LongitudinalGrip: number?,
	Wheel: WheelModel?,
	ShowWheel: boolean?,
	VisualWheelOffset: CFrame?,
}

export type Settings = {
	Stiffness: number,
	Damping: number,
	FreeLength: number,
	LimitsEnabled: boolean,
	MinLength: number,
	MaxLength: number,
	MaxForce: number,
	WheelRadius: number,
	TireModel: "Simple" | "Slip",
	WheelInertia: number?,
	PeakSlipRatio: number,
	PeakSlipAngle: number,
	SlideGripRatio: number,
	TireSubsteps: number,
	CastType: "Ray" | "Sphere" | "Shape",
	CastRadius: number?,
	CastShape: BasePart?,
	LateralFriction: number,
	LongitudinalFriction: number,
	LateralGrip: number,
	LongitudinalGrip: number,
	DriveTorque: number,
	BrakeTorque: number,
	MaxSteerAngle: number,
	MaxSpeed: number,
	Debug: boolean,
	DebugForceScale: number,
	DebugVelocityScale: number,
	Wheel: WheelModel?,
	ShowWheel: boolean,
	VisualWheelOffset: CFrame?,
	WheelOverrides: { [string]: WheelOverride },
}

export type InitSettings = {
	SimulationMode: ("Serial" | "Parallel")?,
}

export type WheelInput = Attachment | {
	Attachment: Attachment,
	Name: string?,
}

export type VehicleData = {
	ID: number,
	Chassis: BasePart,
}

export type UpdateData = {
	ID: number,
	Throttle: number?,
	Steer: number?,
	Brake: number?,
	IsActive: boolean?,
	Debug: boolean?,
	WheelOverrides: { [string]: WheelOverride }?,
	ClearOverrides: { [string]: { string } }?,
}

export type WheelState = {
	Name: string,
	Grounded: boolean,
	CurrentLength: number,
	Load: number,
	Normal: Vector3,
	Material: Enum.Material?,
	AngularSpeed: number,
	SlipRatio: number,
	SlipAngle: number,
}

export type DebugHandles = {
	RayLine: LineHandleAdornment,
	RayCone: ConeHandleAdornment,
	SpringLine: LineHandleAdornment,
	SpringCone: ConeHandleAdornment,
	TireLine: LineHandleAdornment,
	TireCone: ConeHandleAdornment,
	DriveLine: LineHandleAdornment,
	DriveCone: ConeHandleAdornment,
	Sphere: SphereHandleAdornment,
	Shape: BasePart?,
	ShapeSource: BasePart?,
	MinLimit: CylinderHandleAdornment,
	MaxLimit: CylinderHandleAdornment,
}

export type InternalWheel = {
	Attachment: Attachment,
	Name: string,
	Force: VectorForce,
	OwnsForce: boolean,
	Override: WheelOverride,
	ParkedHoldPart: BasePart?,
	ParkedHoldLocalPoint: Vector3?,
	SmoothedNormal: Vector3?,
	CastShapePart: BasePart?,
	CastShapeSource: BasePart?,
	DebugHandles: DebugHandles?,
	VisualClone: WheelModel?,
	VisualMainPart: BasePart?,
	VisualMotor: Motor6D?,
	VisualLength: number,
	VisualSpin: number,
	AngularSpeed: number,
	State: WheelState,
}

export type VelocityDebugHandles = {
	Line: LineHandleAdornment,
	Cone: ConeHandleAdornment,
}

export type InternalVehicle = {
	Handle: VehicleData,
	Settings: Settings,
	Wheels: { InternalWheel },
	Throttle: number,
	Steer: number,
	Brake: number,
	IsActive: boolean,
	DebugEnabled: boolean,
	VelocityDebugHandles: VelocityDebugHandles?,
	ForcesCleared: boolean,
}

return {}
