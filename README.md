# RbxSuspensionModule

A suspension system for Roblox vehicles. You can use it instead of `SpringConstraint`.

Each wheel is an `Attachment` on your chassis. The module shoots a ray down from it, then pushes the chassis with a `VectorForce`.

The module does **not** read player input, handle seats or set network ownership. Your own scripts do that.

## Install

Put the `src` folder in `ReplicatedStorage` and name it `Suspension`. `init.luau` is the module, and the other files go inside it.

## Quick start

This example needs a part called `Chassis` with four attachments: `FL`, `FR`, `RL` and `RR`.

```lua
local Suspension = require(game:GetService("ReplicatedStorage").Suspension)

Suspension.Init() -- call this first, or nothing moves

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

-- drive forward and turn a bit to the right
Suspension.UpdateData({ ID = vehicle.ID, Throttle = 1, Steer = 0.5 })
```

- `Steered = true` means the wheel can turn.
- `Driven = true` means the wheel has engine power.
- Both are `false` unless you set them.

## Functions

| Function | What it does |
| --- | --- |
| `Init()` | Starts the module. |
| `NewSettings()` | Gives you a fresh copy of the default settings. |
| `new(settings, chassis, wheels)` | Creates a vehicle. |
| `UpdateData(update)` | Changes a vehicle while the game runs. |
| `GetWheelStates(id)` | Tells you what each wheel is doing. |
| `Destroy(vehicle)` | Removes one vehicle. |
| `Deinit()` | Removes all vehicles and stops the module. |

## Controlling a vehicle

| Name | Values |
| --- | --- |
| `Throttle` | -1 (reverse) to 1 (forward) |
| `Steer` | -1 (left) to 1 (right) |
| `Brake` | 0 (off) to 1 (full) |
| `IsActive` | `true` lets this script move the vehicle |
| `Debug` | `true` shows the rays and wheels |

`UpdateData` only changes what you write. Anything you leave out stays as it was.

## Wheel names

A wheel is named after its attachment. You can give it another name:

```lua
{ Attachment = chassis.Wheel1, Name = "Left" }
```

Wheels with the **same name** are changed together. Two attachments can share a name, but you cannot add the same attachment twice.

## Changing one wheel

Normally every wheel uses the vehicle's settings. An **override** gives one wheel its own value.

```lua
-- only RL becomes slippery
Suspension.UpdateData({
    ID = vehicle.ID,
    WheelOverrides = { RL = { LateralGrip = 0.6 } },
})
```

The wheel **keeps that value** until you change it or remove it. Changing the vehicle's value will not affect it.

To remove it, use `ClearOverrides` and write the setting's name. The wheel then uses the vehicle's value again.

```lua
Suspension.UpdateData({
    ID = vehicle.ID,
    ClearOverrides = { RL = { "LateralGrip" } },
})
```

If one call both removes and sets the same setting, the **new value is used**.

A wrong setting name or value causes an error, and nothing changes. A wrong wheel name is ignored.

## Tank example

A tank turns by giving its left and right sides different power. No wheel needs to steer.

```lua
local tank = Suspension.new(Suspension.NewSettings(), chassis, {
    { Attachment = chassis.L1, Name = "Left" },
    { Attachment = chassis.L2, Name = "Left" },
    { Attachment = chassis.R1, Name = "Right" },
    { Attachment = chassis.R2, Name = "Right" },
})

-- spin to the right on the spot
Suspension.UpdateData({
    ID = tank.ID,
    WheelOverrides = {
        Left = { Driven = true, Throttle = 1 },
        Right = { Driven = true, Throttle = -1 },
    },
})
```

If the tank turns too slowly, lower `LateralFriction`. Try `4`.

## Parking on slopes

Set `Brake = 1` and `Throttle = 0`. When a wheel is slow enough, the module holds it in place.

It can still slide if the slope is very steep or the grip is low. A wheel with its own `Brake` or `Throttle` override uses that instead, so remove the override first.

## Settings

All of these can also be changed per wheel, except `Debug`.

| Setting | Default | What it does |
| --- | --- | --- |
| `Stiffness` | 2200 | Spring strength |
| `Damping` | 220 | Reduces bouncing |
| `FreeLength` | 2 | Spring length when nothing presses it |
| `LimitsEnabled` | false | Turns on the two limits below |
| `MinLength` | 0.5 | Shortest spring length (soft limit) |
| `MaxLength` | 3 | How far down the wheel can reach |
| `MaxForce` | no limit | Strongest push from the spring |
| `WheelRadius` | 1 | Wheel size |
| `LateralFriction` | 10 | How fast sideways sliding is stopped |
| `LongitudinalFriction` | 0.5 | Slowing down while rolling |
| `LateralGrip` | 1.2 | Most sideways force before sliding |
| `LongitudinalGrip` | 1.8 | Most forward or backward force before sliding |
| `DriveTorque` | 1000 | Engine power per driven wheel |
| `BrakeTorque` | 700 | Brake power per wheel |
| `MaxSteerAngle` | 30 | Turning angle in degrees |
| `MaxSpeed` | 80 | Engine stops pushing above this speed |
| `Debug` | false | Shows rays and wheels (whole vehicle) |

## Multiplayer

Only one side should move a vehicle at a time: usually the driver's client while driving, and the server while parked. Use `IsActive = false` on the other side. Create the vehicle on the server first.

## Good to know

- Wheels only push up from the ground. They never pull the chassis down.
- Only serial mode works for now.

## License

See [LICENSE](LICENSE).
