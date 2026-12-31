# RbxSuspensionModule

Raycast suspension for Roblox, as an alternative to `SpringConstraint`. Each wheel is an `Attachment` driven by one `VectorForce`, with spring-damper, lateral and longitudinal friction, drive, brake and steering.

The library has no server or client scripts. Your game handles input, seats and network ownership.

## Install

Copy `src/` into `ReplicatedStorage` as a ModuleScript named `Suspension` (`init.luau` is the module, the other files are its children). With Rojo, map `src` to `ReplicatedStorage.Suspension`.

## Quick start

```lua
local Suspension = require(game:GetService("ReplicatedStorage").Suspension)

Suspension.Init() -- required: without it nothing simulates

local settings = Suspension.NewSettings()
settings.WheelOverrides = {
    FL = { Steered = true },
    FR = { Steered = true },
    RL = { Driven = true },
    RR = { Driven = true },
}

local chassis = workspace.Chassis
local vehicle = Suspension.new(settings, chassis, {
    chassis.FL, chassis.FR, chassis.RL, chassis.RR,
})

Suspension.UpdateData({ ID = vehicle.ID, Throttle = 1, Steer = 0.5 })
```

## API

| Function | Description |
| --- | --- |
| `Init(initSettings?)` | Starts the loop. Only serial mode is supported. |
| `Deinit()` | Destroys all vehicles and stops the loop. |
| `NewSettings()` | Returns a copy of the default settings. |
| `new(settings, chassis, wheels)` | Returns `{ ID, Chassis }`. Settings are copied. |
| `UpdateData(update)` | Changes a running vehicle. Unknown IDs are ignored. |
| `GetWheelStates(id)` | Returns states in the same order as `wheels`. |
| `Destroy(vehicle)` | Removes the vehicle and what this peer created. |

`UpdateData` fields: `ID`, `Throttle` (-1 to 1), `Steer` (-1 to 1, positive is right), `Brake` (0 to 1), `IsActive`, `Debug`, `WheelOverrides`.

```lua
Suspension.UpdateData({
    ID = vehicle.ID,
    WheelOverrides = { RL = { LateralGrip = 0.6 } },
})
```

`WheelState`: `Grounded`, `CurrentLength`, `Load`, `Normal`, `Material`.

## Settings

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
| LateralFriction | 10 | no |
| LongitudinalFriction | 0.5 | no |
| DriveTorque | 1000 | no |
| BrakeTorque | 700 | no |
| MaxSteerAngle | math.rad(30), in **radians** | no |
| MaxSpeed | 80 | no |
| Debug | false | no |

`Steered` and `Driven` are override-only and default to false.

## Networking

Run the simulation on the chassis's network owner. Set `IsActive = false` on the other peer. If the server calls `new` first, the client reuses the replicated `VectorForce`.

## Differences from SpringConstraint

- A wheel only pushes; it never pulls toward the ground.
- `MinLength` is a soft bump stop, not a hard limit.
- `MaxLength` sets how far the ray reaches when limits are enabled.

## License

See [LICENSE](LICENSE).
