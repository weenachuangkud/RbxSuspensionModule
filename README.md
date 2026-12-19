# RbxSuspensionModule

A configurable vehicle suspension framework for Roblox.

> Prototype. The current implementation provides serial raycast suspension and Motor6D wheel animation. Native constraints and true Actor-based parallel execution are not implemented yet.

## Setup

Map src as a ModuleScript using Rojo. The included default.project.json maps it to a Suspension ModuleScript.

~~~lua
local Suspension = require(ReplicatedStorage.Suspension)

local WheelsID = Suspension.CreateWheels({
    Chassis = Vehicle.PrimaryPart,

    Wheels = {
        LeftFront = {
            Attachment = Vehicle.Wheels.LeftFront.SuspensionAttachment,
            VectorForce = Vehicle.Wheels.LeftFront.VectorForce,
            Motor = Vehicle.Wheels.LeftFront.Motor,
            WheelRadius = 1.25,
            FreeLength = 2,
            Stiffness = 4000,
            Damping = 600,
        },

        RightFront = {
            Attachment = Vehicle.Wheels.RightFront.SuspensionAttachment,
            VectorForce = Vehicle.Wheels.RightFront.VectorForce,
            Motor = Vehicle.Wheels.RightFront.Motor,
            WheelRadius = 1.25,
            FreeLength = 2,
            Stiffness = 4000,
            Damping = 600,
        },
    },
})

-- Start the serial simulation after creating your wheel collections.
Suspension.Init()

-- Select a wheel by key or current numeric index.
Suspension.UpdateWheel(WheelsID, "LeftFront", {
    Stiffness = 5000,
})

Suspension.UpdateWheel(WheelsID, 2, {
    Damping = 800,
})

-- Read-only wheel state.
local FrontWheel = Suspension.Wheels[WheelsID].LeftFront
print(FrontWheel.IsGrounded, FrontWheel.Compression, FrontWheel.Length, FrontWheel.Force)

-- Add and remove wheels at runtime.
Suspension.CreateWheel(WheelsID, "Spare", {
    Attachment = Vehicle.Wheels.Spare.SuspensionAttachment,
    VectorForce = Vehicle.Wheels.Spare.VectorForce,
    FreeLength = 2,
})

Suspension.DeleteWheel(WheelsID, "Spare")

-- Stop simulation without deleting wheel collections.
Suspension.DeInit()

-- Delete the collection when it is no longer needed.
Suspension.DeleteWheels(WheelsID)
~~~

## Lifecycle

| API | Description |
|---|---|
| Init() | Starts the serial simulation. Safe to call again while serial simulation is already running. |
| InitParallel(NumWorkers) | Reserved API for Actor-based parallel simulation. Currently raises an error because parallel execution is not implemented. |
| DeInit() | Stops the active simulation and clears applied suspension forces. Keeps wheel collections and their configuration so the simulation can be initialized again. |

Each wheel is stored as a plain data record. Wheels.luau provides functions to create, update, configure, read, enable, and destroy those records; it does not create Wheel objects or use metatables. Create and delete wheel collections independently of the simulation lifecycle. Collections created before or during initialization are registered automatically, but they only simulate while the framework is initialized.

Only one simulation mode can be active. Call DeInit() before switching modes once parallel execution is implemented.

## Public API

| API | Description |
|---|---|
| CreateWheels(Config) | Creates a wheel collection and returns its WheelsID. |
| DeleteWheels(WheelsID) | Removes a collection and clears its forces. |
| CreateWheel(WheelsID, Key, Config) | Adds a wheel and returns its current index. |
| DeleteWheel(WheelsID, Selector) | Removes one wheel by index or string key. |
| UpdateWheel(WheelsID, Selector, Config) | Updates supported settings by index or string key. |
| SetWheelEnabled(WheelsID, Selector, Enabled) | Enables or disables a wheel's suspension simulation. |
| SetDebugEnabled(Enabled) | Enables or disables suspension debug visualization for every wheel. |
| SetWheelDebugEnabled(WheelsID, Selector, Enabled) | Enables or disables debug visualization for one wheel. |

Read state through Suspension.Wheels[WheelsID][Selector]. The collection exposes WheelCount. Wheel state is returned as a frozen snapshot containing Key, Attachment, VectorForce, IsGrounded, Compression, Length, Force, GroundResult and Enabled.

Numeric selectors mean the wheel's current dense storage index. Deleting a wheel uses swap-removal, so indices can change. String keys remain stable. The collection stores one ordered array of wheel data records. A numeric selector accesses the current array index, while a string selector searches the record keys. No parallel key/index lookup arrays are stored.

## Vehicle weight points (prototype)

Use Attachments as editable locations for additional vehicle mass. The framework creates invisible, non-collidable ballast parts at those locations and welds them to the chassis assembly.

~~~lua
local WeightPointsID = Suspension.VehiclePhysics.CreateWeightPoints(Chassis, {
    FrontLeft = {
        Attachment = Chassis.WeightPoints.FrontLeft,
        Mass = 100,
    },

    FrontRight = {
        Attachment = Chassis.WeightPoints.FrontRight,
        Mass = 100,
    },

    Rear = {
        Attachment = Chassis.WeightPoints.Rear,
        Mass = 300,
    },
})

-- Remove the added mass when it is no longer needed.
Suspension.VehiclePhysics.DeleteWeightPoints(WeightPointsID)
~~~

Each point adds its configured mass to the existing Roblox assembly mass. It does not replace or override the mass of the chassis or its other parts. The position of each ballast contributes to the assembly's center of mass and inertia, so separate front/rear or left/right points can shift the balance.

The Attachment is a placement marker; it does not add mass by itself. The generated ballast parts are invisible, non-collidable, non-touchable, and non-queryable. Keep the weight-point Attachments positioned where the corresponding mass should be concentrated.

This is an additive mass prototype, not a complete custom-weight override. It does not yet provide a target total vehicle mass or automatically calculate a requested front/rear percentage.

## Wheel configuration

| Property | Default | Description |
|---|---:|---|
| Attachment | Required | Force point and ray origin. |
| VectorForce | Required | Applies suspension force to the chassis. |
| Motor | nil | Optional Motor6D for visual animation. |
| WheelRadius | 1 | Physical wheel radius. Extends the raycast range and is subtracted from the hit distance; also controls visual rolling speed. It is independent of debug visualization. |
| Direction | (0, -1, 0) | Ray direction in chassis-local space. |
| FreeLength | 2 | Full suspension extension. |
| MinLength | 0 | Minimum suspension length. |
| MaxLength | FreeLength | Maximum suspension length. |
| Stiffness | 4000 | Spring stiffness. |
| Damping | 600 | Damping coefficient. |
| MaxForce | math.huge | Maximum suspension force. |
| RaycastParams | Excludes chassis | Custom raycast filtering. |
| Enabled | true | Whether the wheel simulates. |
| Friction.Enabled | true | Enables custom lateral tire resistance. Set to false to disable it. |
| Friction.SideGrip | 1 | Lateral friction coefficient. Maximum lateral force is SideGrip multiplied by estimated normal load. |
| Friction.SideStiffness | 1000 | Lateral force response per stud/second of sideways slip. Tune for the vehicle. |

If custom RaycastParams are supplied, configure them to exclude the vehicle. The VectorForce should apply force to the chassis and use World-relative force.

## Suspension debug visualization

Debug visualization is optional and independent of wheel physics. It shows the wheel's current position as two segments:

- **Blue:** suspension length, from the ray origin to the current wheel center (`Length`).
- **Green:** wheel radius, from the wheel center to the wheel bottom (`WheelRadius`).
- **Orange marker:** suspension/raycast origin.
- **Blue marker:** current wheel center.
- **Green marker:** actual Raycast hit position.

The debug segments visualize the current physical wheel position. They do not represent the maximum ground-detection range, which remains a separate Raycast of `MaxLength + WheelRadius`. `Length` is measured from the origin to the wheel center after subtracting `WheelRadius` from the hit distance.

~~~lua
-- Enable debug visualization for every wheel.
Suspension.SetDebugEnabled(true)

-- Enable debug visualization for one wheel.
Suspension.SetWheelDebugEnabled(WheelsID, "LeftFront", true)

-- Disable all suspension debug visuals.
Suspension.SetDebugEnabled(false)
~~~

Debug visuals do not affect ray length, WheelRadius, suspension forces, or ground detection. The implementation is kept in SuspensionDebug.luau, separate from wheel simulation and animation.

## Wheel animation

When a Motor6D is supplied, WheelAnimator rotates it using Motor6D.Transform and the wheel's WheelRadius. Optional animation settings:

- RotationAxis (default local X)
- RollingDirection (default local -Z)
- PositionAxis (default local Y)
- RotationOffset (CFrame)
- PositionOffset (CFrame)
- InitialRotation (number)
- AnimationEnabled (boolean)

Animation is visual only. Use HingeConstraints when wheels need actual physical rotation or collision behavior. Motor6D.Transform does not replicate, so run visual animation on the appropriate client.

## Lateral grip

Raycast wheels do not get physical tire friction from Roblox, so lateral grip calculates a separate force for each grounded wheel. It is enabled by default. Each wheel calculates sideways slip from the chassis assembly's linear and angular velocity at that wheel's contact point, then applies its force through the chassis center of mass to avoid adding a separate contact-point torque. Configure it per wheel only when you want to change its defaults:

~~~lua
Friction = {
    Enabled = true,
    SideGrip = 1.0,
    SideStiffness = 1000,
}
~~~

Each wheel's force opposes velocity along its attachment's sideways axis, projected onto the ground plane. Contact velocity includes both `AssemblyLinearVelocity` and the angular-velocity contribution at the raycast contact point. Its maximum magnitude is `SideGrip * NormalLoad`, where NormalLoad is estimated by projecting the current suspension force onto the ground normal. `SideStiffness` controls how strongly the force responds to sideways slip before reaching that limit. The force is applied at the chassis center of mass, so each wheel contributes its own load-limited resistance without applying an extra torque at its contact point. This is a simple lateral-slip resistance model, not a complete tire model; it does not simulate longitudinal grip, wheel rotation, braking, or drivetrain torque.

Lateral grip is enabled by default with `SideGrip = 1` and `SideStiffness = 1000`. You can override those values per wheel with a `Friction` table, or disable it with `Friction = { Enabled = false }`. Settings can also be changed later with `Suspension.UpdateWheel(WheelsID, Selector, { Friction = { ... } })`.

## Current limitations

- Only raycast suspension is implemented.
- Longitudinal tire traction, steering, braking, and drivetrain forces are outside this module.
- InitParallel() is not implemented yet. It validates the worker count and reports that Actor-based parallel execution is unavailable; it does not silently fall back to serial execution.
- Native SpringConstraint integration and hybrid mode are future work.
