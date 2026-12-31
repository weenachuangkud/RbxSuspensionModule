# RbxSuspensionModule

Raycast suspension for Roblox, as an alternative to `SpringConstraint`. Each wheel is an `Attachment` driven by one `VectorForce`, with spring-damper, tire friction, drive, brake and steering.

The library has no server or client scripts. Your game handles input, seats and network ownership.

## Install

Copy `src/` into `ReplicatedStorage` as a ModuleScript named `Suspension` (`init.luau` is the module, the other files are its children). With Rojo, map `src` to `ReplicatedStorage.Suspension`.

## Quick start

```lua
local Suspension = require(game:GetService("ReplicatedStorage").Suspension)

Suspension.Init()

local settings = Suspension.NewSettings()
settings.WheelOverrides = {
    FL = { Steered = true },
    FR = { Steered = true },
    RearLeft = { Driven = true },
    RearRight = { Driven = true },
}

local chassis = workspace.Chassis
local vehicle = Suspension.new(settings, chassis, {
    chassis.FL,
    chassis.FR,
    { Attachment = chassis.RL, Name = "RearLeft" },
    { Attachment = chassis.RR, Name = "RearRight" },
})

Suspension.UpdateData({ ID = vehicle.ID, Throttle = 1, Steer = 0.5 })
```

## API

| Function | Description |
| --- | --- |
| `Init(initSettings?)` | Starts the loop. Only serial mode is supported. |
| `Deinit()` | Destroys all vehicles and stops the loop. |
| `NewSettings()` | Returns a copy of the default settings. |
| `new(settings, chassis, wheels)` | Returns `{ ID, Chassis }`. Settings are copied. Each wheel can be an `Attachment` or `{ Attachment, Name? }`; the name defaults to `Attachment.Name`. Duplicate Attachment instances are rejected. Wheels with the same name share override updates. |
| `UpdateData(update)` | Changes a running vehicle. Unknown IDs and wheel names are ignored. |
| `GetWheelStates(id)` | Returns states in the same order as `wheels`. |
| `Destroy(vehicle)` | Removes the vehicle and what this peer created. |

`UpdateData` vehicle-level fields: `ID`, `Throttle` (-1 to 1), `Steer` (-1 to 1, positive is right), `Brake` (0 to 1), `IsActive`, `Debug`, `WheelOverrides`, and `ClearOverrides`.

## Per-wheel overrides

Every wheel can override the vehicle's control and tuning values. An override replaces the vehicle value for that wheel only. If a field is not overridden, that wheel uses the vehicle value.

Available fields:

- Controls: `Throttle` (-1 to 1), `Steer` (-1 to 1), `Brake` (0 to 1).
- Drive and steering: `DriveTorque`, `BrakeTorque`, `MaxSteerAngle` (degrees), `MaxSpeed`.
- Tire: `LateralFriction`, `LongitudinalFriction`, `LateralGrip`, `LongitudinalGrip`.
- Suspension: `Stiffness`, `Damping`, `FreeLength`, `LimitsEnabled`, `MinLength`, `MaxLength`, `MaxForce`, `WheelRadius`.
- Flags: `Driven`, `Steered`.

`Driven` must be true for a wheel to receive drive torque. `Steered` must be true for its tire direction to use the wheel's effective `Steer` and `MaxSteerAngle`. These flags default to false. Only `Throttle` and `Steer` accept negative values; all other numeric override values must be non-negative, and `Brake` must be between 0 and 1.

`WheelOverrides` sets or replaces only the supplied fields. `ClearOverrides` removes listed fields, making those fields fall back to the vehicle-level value again. If the same field appears in both tables in one update, the value in `WheelOverrides` wins.

```lua
Suspension.UpdateData({
    ID = vehicle.ID,
    WheelOverrides = {
        RearLeft = { LateralGrip = 0.6, DriveTorque = 1200 },
    },
    ClearOverrides = {
        RearLeft = { "LateralGrip" },
    },
})
```

The example clears `LateralGrip` but sets `DriveTorque`. Clearing and setting the same field in one update sets the new value. Unknown field names in `ClearOverrides` are rejected.

### Tank differential drive

A tank does not need steering wheels. Give the left and right track wheels distinct names and mark them as driven. Then send different per-wheel throttle values. Positive values drive forward, negative values reverse. Opposite values rotate the tank in place.

```lua
local tank = Suspension.new(settings, chassis, {
    { Attachment = chassis.LeftFront, Name = "Left" },
    { Attachment = chassis.LeftRear, Name = "Left" },
    { Attachment = chassis.RightFront, Name = "Right" },
    { Attachment = chassis.RightRear, Name = "Right" },
})

-- leftInput and rightInput are calculated by your tank controls, each in -1..1.
Suspension.UpdateData({
    ID = tank.ID,
    WheelOverrides = {
        Left = { Driven = true, Throttle = leftInput, Steered = false },
        Right = { Driven = true, Throttle = rightInput, Steered = false },
    },
})
```

Wheels with the same name receive the same override. Applying different longitudinal forces at the left and right sides creates yaw torque around the chassis. For a pivot turn, use opposite throttle values, such as `Left = 1` and `Right = -1`.

### Parking on slopes

To park, set the vehicle's `Brake` to `1` and `Throttle` to `0`. When a grounded wheel is nearly stopped, the module holds its contact point against the surface. The speed threshold for starting the hold increases with slope steepness and decreases as `LateralFriction` increases (using a clamped friction value from 1 to 10). The hold follows moving platforms.

The hold uses the wheel's `LateralGrip` and `LongitudinalGrip`. Very steep slopes or slippery surfaces can still exceed those limits, so the vehicle may slide. Parking hold only runs while the module is initialized and the vehicle has `IsActive = true`.

```lua
Suspension.UpdateData({
    ID = vehicle.ID,
    Throttle = 0,
    Brake = 1,
    IsActive = true,
})
```

Per-wheel `Throttle` and `Brake` overrides replace the vehicle values for those wheels. They remain active until removed with `ClearOverrides`; changing the vehicle-level values does not replace an existing wheel override.

```lua
Suspension.UpdateData({
    ID = vehicle.ID,
    ClearOverrides = {
        Left = { "Throttle", "Brake" },
    },
})
```

### Tank tuning

If a tank turns too slowly when pivoting, lower `LateralFriction` first. Try `4` as a starting point. `LateralGrip` mainly matters after a wheel starts sliding; it limits the maximum lateral force rather than setting how quickly the tire resists sideways motion.

```lua
Suspension.UpdateData({
    ID = tank.ID,
    WheelOverrides = {
        Left = { LateralFriction = 4 },
        Right = { LateralFriction = 4 },
    },
})
```

### Clear a wheel override

```lua
Suspension.UpdateData({
    ID = vehicle.ID,
    ClearOverrides = {
        RearLeft = { "Throttle", "DriveTorque" },
    },
})
```

The cleared fields now use the vehicle-level `Throttle` and `DriveTorque`.

## Wheel state

`WheelState` contains `Name`, `Grounded`, `CurrentLength`, `Load`, `Normal`, and `Material`. `Name` is the wheel name supplied to `new`, or the attachment's name when omitted.

## Default settings

| Name | Default | Per wheel |
| --- | --- | --- |
| Stiffness | 2200 | yes |
| Damping | 220 | yes |
| FreeLength | 2 | yes |
| LimitsEnabled | false | yes |
| MinLength | 0.5 | yes |
| MaxLength | 3 | yes |
| MaxForce | math.huge | yes |
| WheelRadius | 1 | yes |
| LateralGrip | 1.2 | yes |
| LongitudinalGrip | 1.8 | yes |
| LateralFriction | 10 | yes |
| LongitudinalFriction | 0.5 | yes |
| DriveTorque | 1000 | yes |
| BrakeTorque | 700 | yes |
| MaxSteerAngle | 30 degrees | yes |
| MaxSpeed | 80 studs/s | yes |
| Debug | false | vehicle |

## Networking

Run the simulation on the chassis's network owner. Set `IsActive = false` on the other peer. If the server calls `new` first, the client reuses the replicated `VectorForce`.

## Differences from SpringConstraint

- A wheel only pushes; it never pulls toward the ground.
- `MinLength` is a soft bump stop, not a hard limit.
- `MaxLength` sets how far the ray reaches when limits are enabled.

## License

See [LICENSE](LICENSE).
