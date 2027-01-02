# RbxSuspensionModule

A suspension system for Roblox vehicles. You can use it instead of `SpringConstraint`.

Each wheel is an `Attachment` on your chassis. The module casts down from it using a ray, sphere or shape, then pushes the chassis with a `VectorForce`.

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

## Your scripts are in control

The module does not check network ownership or who is driving. Your scripts must decide which side controls each car.

- Only the chassis's network owner should use `IsActive = true`.
- When the driver changes, change `SetNetworkOwner()` and `IsActive` together.
- Use `IsActive = false` on clients that are not driving that car.
- Wheel visuals are made on clients. Each client creates a vehicle when a car appears and calls `Suspension.Destroy()` when it leaves. Watching both existing children and `ChildAdded`/`ChildRemoved` also works with `StreamingEnabled`.
- Wait for the wheel attachments and their server-created `SuspensionForce` objects before calling `Suspension.new()` on a client.
- Call `Suspension.Init()` from a script that stays alive, such as one in `ServerScriptService` or `StarterPlayerScripts`. Do not put it in a script that is removed with a car.

The example below uses one server script for every car and one client script for every car on that client.

Example layout:

```text
ReplicatedStorage
  Suspension        (this module)
  CarConfig         (ModuleScript)
  WheelTemplates    (Folder; wheel parts or models)
Workspace
  Car               (BasePart, unanchored)
    FL, FR, RL, RR  (Attachments)
    DriveSeat       (VehicleSeat, welded to Car)
ServerScriptService
  CarServer         (Script)
StarterPlayer
  StarterPlayerScripts
    CarClient       (LocalScript)
```

The car must be an unanchored assembly so Roblox can give it to a player. The front wheels are on the negative Z side.

### CarConfig

Both scripts use this ModuleScript to get the wheel attachments and settings. The server ignores the wheel models; clients clone them for visuals.

```lua
local Suspension = require(script.Parent:WaitForChild("Suspension"))
local wheelTemplates = script.Parent:WaitForChild("WheelTemplates")

return function(car)
    local settings = Suspension.NewSettings()
    settings.LateralGrip = 2
    settings.LongitudinalGrip = 2.5
    settings.WheelOverrides = {
        FL = { Steered = true, Wheel = wheelTemplates.WheelFL },
        FR = { Steered = true, Wheel = wheelTemplates.WheelFR },
        RL = { Driven = true, Wheel = wheelTemplates.WheelRL },
        RR = { Driven = true, Wheel = wheelTemplates.WheelRR },
    }

    local wheels = {
        car:WaitForChild("FL"),
        car:WaitForChild("FR"),
        car:WaitForChild("RL"),
        car:WaitForChild("RR"),
    }
    return settings, wheels
end
```

### CarServer

Put this single Script in `ServerScriptService`. It creates the server vehicle for every car, creates the steering event, and gives network ownership to the driver. When there is no driver, the server owns and simulates the car.

```lua
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")
local Suspension = require(RS:WaitForChild("Suspension"))
local getConfig = require(RS:WaitForChild("CarConfig"))

local vehicles = {}
local pending = {}

Suspension.Init()

local function addCar(car)
    if not car:IsA("BasePart") or car.Name ~= "Car" then return end
    if vehicles[car] or pending[car] then return end
    local token = {}
    pending[car] = token

    task.spawn(function()
        local settings, wheels = getConfig(car)
        local seat = car:WaitForChild("DriveSeat")
        if pending[car] ~= token or car.Parent ~= Workspace or vehicles[car] then
            return
        end

        local steerEvent = Instance.new("RemoteEvent")
        steerEvent.Name = "SteerEvent"
        steerEvent.Parent = car

        local vehicle = Suspension.new(settings, car, wheels)
        vehicles[car] = { Vehicle = vehicle, Seat = seat }
        pending[car] = nil

        steerEvent.OnServerEvent:Connect(function(player, value)
            local seat = vehicles[car] and vehicles[car].Seat
            local occupant = seat and seat.Occupant
            local driver = occupant and Players:GetPlayerFromCharacter(occupant.Parent)
            if player ~= driver then return end
            if typeof(value) ~= "number" or value ~= value or value < -1 or value > 1 then return end
            car:SetAttribute("Steer", value)
        end)

        local function updateDriver()
            local occupant = vehicles[car] and vehicles[car].Seat.Occupant
            local driver = occupant and Players:GetPlayerFromCharacter(occupant.Parent)

            car:SetAttribute("DriverUserId", if driver then driver.UserId else 0)
            car:SetAttribute("Steer", 0)

            -- Change network ownership and server simulation state together.
            car:SetNetworkOwner(driver)
            Suspension.UpdateData({
                ID = vehicle.ID,
                IsActive = driver == nil,
                Throttle = 0,
                Steer = 0,
                Brake = if driver then 0 else 1,
            })
        end

        vehicles[car].OccupantConnection =
            vehicles[car].Seat:GetPropertyChangedSignal("Occupant"):Connect(updateDriver)
        updateDriver()
    end)
end

local function removeCar(car)
    pending[car] = nil
    local record = vehicles[car]
    if not record then return end
    if record.OccupantConnection then
        record.OccupantConnection:Disconnect()
    end
    Suspension.Destroy(record.Vehicle)
    vehicles[car] = nil
end

Workspace.ChildAdded:Connect(addCar)
Workspace.ChildRemoved:Connect(removeCar)
for _, car in Workspace:GetChildren() do
    addCar(car)
end
```

### CarClient

Put this LocalScript in `StarterPlayerScripts`. It creates a local vehicle for every car that appears, including cars that stream in later. It waits for the server-created `SuspensionForce` objects before calling `new()`.

```lua
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local Suspension = require(RS:WaitForChild("Suspension"))
local getConfig = require(RS:WaitForChild("CarConfig"))

local vehicles = {}
local pending = {}

Suspension.Init()

local function addCar(car)
    if not car:IsA("BasePart") or car.Name ~= "Car" then return end
    if vehicles[car] or pending[car] then return end
    local token = {}
    pending[car] = token

    task.spawn(function()
        local settings, wheels = getConfig(car)
        for _, wheel in wheels do
            local force = wheel:WaitForChild("SuspensionForce")
            if pending[car] ~= token then return end
            if not force:IsA("VectorForce") then
                pending[car] = nil
                return
            end
        end

        local steerEvent = car:WaitForChild("SteerEvent")
        if pending[car] ~= token or car.Parent ~= Workspace or vehicles[car] then
            return
        end

        vehicles[car] = {
            Vehicle = Suspension.new(settings, car, wheels),
            Seat = nil,
            SteerConnection = nil,
            SteerEvent = steerEvent,
        }
        pending[car] = nil
    end)
end

local function removeCar(car)
    pending[car] = nil
    local record = vehicles[car]
    if not record then return end
    if record.SteerConnection then
        record.SteerConnection:Disconnect()
    end
    Suspension.Destroy(record.Vehicle)
    vehicles[car] = nil
end

Workspace.ChildAdded:Connect(addCar)
Workspace.ChildRemoved:Connect(removeCar)
for _, car in Workspace:GetChildren() do
    addCar(car)
end

RunService.PreSimulation:Connect(function()
    for car, record in vehicles do
        local driverUserId = car:GetAttribute("DriverUserId") or 0
        local isDriver = driverUserId == player.UserId
        local foundSeat = if isDriver then car:FindFirstChild("DriveSeat") else nil
        local seat = if foundSeat and foundSeat:IsA("VehicleSeat") then foundSeat else nil

        if seat ~= record.Seat then
            if record.SteerConnection then
                record.SteerConnection:Disconnect()
                record.SteerConnection = nil
            end
            record.Seat = seat
            if seat then
                record.SteerConnection = seat:GetPropertyChangedSignal("SteerFloat"):Connect(function()
                    record.SteerEvent:FireServer(seat.SteerFloat)
                end)
                record.SteerEvent:FireServer(seat.SteerFloat)
            end
        end

        local throttle = if seat then seat.ThrottleFloat else 0
        local brake = 0
        local steer = car:GetAttribute("Steer") or 0
        if seat then
            steer = seat.SteerFloat
        end
        if isDriver and seat then
            local speed = car.AssemblyLinearVelocity:Dot(car.CFrame.LookVector)
            if throttle == 0 then
                brake = if math.abs(speed) < 8 then 1 else 0.35
            elseif throttle * speed < 0 and math.abs(speed) > 2 then
                throttle = 0
                brake = 1
            end
        end

        Suspension.UpdateData({
            ID = record.Vehicle.ID,
            IsActive = isDriver and seat ~= nil,
            Throttle = throttle,
            Steer = steer,
            Brake = brake,
        })
    end
end)

script.Destroying:Connect(function()
    for car in vehicles do
        removeCar(car)
    end
end)
```

The server checks that steering comes from the current driver and that the value is between -1 and 1. When the driver leaves, the server takes network ownership and turns its simulation on. Each client turns its simulation on only for the car it is driving. Other clients still update wheel visuals, but do not apply suspension forces.

## Settings

All of these can also be changed per wheel, except `Debug`, `DebugForceScale` and `DebugVelocityScale`.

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
| `TireModel` | `"Simple"` | Tire behavior: `"Simple"` (current model) or `"Slip"` |
| `WheelInertia` | calculated | Wheel spin inertia; defaults to `0.5 * massPerWheel * 0.1 * WheelRadius^2` |
| `PeakSlipRatio` | 0.12 | Slip ratio where forward grip is strongest |
| `PeakSlipAngle` | 8 degrees | Slip angle where sideways grip is strongest |
| `SlideGripRatio` | 0.75 | Grip left after the tire passes its peak |
| `TireSubsteps` | 8 | Smaller tire simulation steps per frame |
| `Wheel` | nil | A BasePart or Model cloned for each wheel on clients |
| `ShowWheel` | true | Shows or hides that wheel's visual clone; physics is unchanged |
| `VisualWheelOffset` | identity | Extra visual-only CFrame offset |
| `CastType` | `"Ray"` | Cast method: `"Ray"`, `"Sphere"` or `"Shape"` |
| `CastRadius` | `WheelRadius` | Sphere radius; must be positive and no larger than `WheelRadius` |
| `CastShape` | `nil` | A `BasePart` used when `CastType` is `"Shape"` |
| `LateralFriction` | 10 | How fast sideways sliding is stopped |
| `LongitudinalFriction` | 0.5 | Slowing down while rolling |
| `LateralGrip` | 1.2 | Most sideways force before sliding |
| `LongitudinalGrip` | 1.8 | Most forward or backward force before sliding |
| `DriveTorque` | 1000 | Engine power per driven wheel |
| `BrakeTorque` | 700 | Brake power per wheel |
| `MaxSteerAngle` | 30 | Turning angle in degrees |
| `MaxSpeed` | 80 | Engine stops pushing above this speed |
| `Debug` | false | Shows cast and force visualizers (whole vehicle) |
| `DebugForceScale` | 500 | Force per stud of force-arrow length; lower values draw longer arrows |
| `DebugVelocityScale` | 5 | Speed in studs/s per stud of velocity-arrow length; must be positive |

## Tire models

`TireModel` is `"Simple"` by default, so existing vehicles keep their current tire behavior. Set it to `"Slip"` to use wheel spin and slip-based tire forces. These settings can also be overridden per wheel.

```lua
settings.TireModel = "Slip"
settings.PeakSlipRatio = 0.12
settings.PeakSlipAngle = math.rad(8)
settings.SlideGripRatio = 0.75
settings.TireSubsteps = 8

settings.WheelOverrides = {
    RL = { WheelInertia = 0.8 },
}
```

`WheelInertia` can be set per wheel. If it is not set, the module calculates it from the vehicle mass and wheel radius. In Slip mode, `WheelState` reports `AngularSpeed` in radians/s, `SlipRatio`, and `SlipAngle` in radians. These values are zero in Simple mode. Airborne wheels keep spinning, brake torque does not reverse wheel spin, and `MaxSpeed` limits drive using wheel speed. The parked hold still works.

## Cast types

`CastType` is `"Ray"` by default. `"Sphere"` uses a sphere cast, and `"Shape"` uses a `BasePart` shape cast.

For a sphere, `CastRadius` defaults to the wheel's `WheelRadius`. It must be greater than zero and no larger than `WheelRadius`.

For a shape, set `CastShape` to an Archivable `BasePart`. The module makes a private copy for each wheel and turns its X axis with the wheel axle, including steering. You can set these values in `WheelOverrides` too.

```lua
settings.CastType = "Sphere"
settings.CastRadius = 0.8

-- Or use a part as the cast shape:
settings.CastType = "Shape"
settings.CastShape = workspace.WheelCastShape
```

All cast types use the same suspension length on flat ground.

## Debug

When `Debug = true`, the vehicle shows one white velocity arrow and each wheel creates its debug visuals once and updates them every simulation step. All adornments use `AlwaysOnTop = true`:
- White: one velocity arrow from the chassis center of mass, pointing along `AssemblyLinearVelocity`. It is hidden below 0.5 studs/s. Its length is speed divided by `DebugVelocityScale`.
- Ray: a blue arrow from the wheel origin to the contact point.
- Sphere: a see-through blue sphere showing the cast radius and contact position.
- Shape: a see-through blue clone of the cast shape at the contact position.
- Green: spring force arrow, starting at the contact point.
- Pink: tire force arrow, starting at the contact point.
- Red: drive force arrow on grounded driven wheels with nonzero drive, starting at the contact point and following the steered ground-forward direction. It points backward for reverse throttle and is hidden when braking or above `MaxSpeed` cuts the drive.
- Yellow: small cylinders at the minimum and maximum spring lengths, shown only when `LimitsEnabled = true`.

Force arrow length is the force magnitude divided by `DebugForceScale`. The default is 500 force units per stud. Spring and tire force arrows are hidden while the wheel is airborne. The red drive arrow is shown only while a grounded driven wheel has nonzero drive force; braking and `MaxSpeed` can reduce it to zero. The white velocity arrow is shown only while the vehicle is active and debugging is enabled. Debug visuals are destroyed when debugging is disabled, when the vehicle becomes inactive, or when the vehicle is destroyed. They do not affect suspension physics.

## Multiplayer

Only one side should move a vehicle at a time: usually the driver's client while driving, and the server while parked. Use `IsActive = false` on the other side. Create the vehicle on the server first.

## Good to know

- Wheels only push up from the ground. They never pull the chassis down.
- Only serial mode works for now.

## License

See [LICENSE](LICENSE).
