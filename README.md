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

## Full example: a drivable car

This example uses one server vehicle and one client vehicle per car. Every client creates each car once. Only the current driver's client applies suspension forces while driving; the server applies them while the seat is empty.

```
ReplicatedStorage
  Suspension        (this module)
  CarConfig         (ModuleScript)
  WheelTemplates    (Folder; wheel parts or models)
Workspace
  Car               (Part, size 5, 1, 10, not anchored)
    FL, FR, RL, RR  (Attachments at the bottom corners)
    DriveSeat       (VehicleSeat, welded to Car with a WeldConstraint, Massless)
    CarServer       (Script)
StarterPlayer > StarterPlayerScripts
  CarClient         (LocalScript)
```

`FL` and `FR` go at the front, which is the negative Z side. Wheel templates must be Archivable. A template can be a BasePart or a Model with a PrimaryPart.

### CarConfig

Both scripts use this module. Set the visual wheel models in `WheelOverrides`; the server ignores them, while each client clones them.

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

You can use `settings.Wheel` for one shared wheel model. A per-wheel `Wheel` override replaces it. Set `ShowWheel = false` globally or per wheel to remove its visual clone and return its Motor6D; setting it to `true` creates the visual again. This does not change suspension physics. `VisualWheelOffset` works the same way.

### CarServer

Put this Script inside the car. It creates the RemoteEvent and server vehicle, validates steering from the current driver, and switches the server simulation on when the seat is empty.

```lua
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Suspension = require(RS:WaitForChild("Suspension"))
local getConfig = require(RS:WaitForChild("CarConfig"))

local car = script.Parent
local seat = car:WaitForChild("DriveSeat")

local steerEvent = Instance.new("RemoteEvent")
steerEvent.Name = "SteerEvent"
steerEvent.Parent = car

Suspension.Init()
local settings, wheels = getConfig(car)
local vehicle = Suspension.new(settings, car, wheels)

steerEvent.OnServerEvent:Connect(function(player, value)
    local occupant = seat.Occupant
    local driver = occupant and Players:GetPlayerFromCharacter(occupant.Parent)

    if player ~= driver then return end
    if typeof(value) ~= "number" or value ~= value or value < -1 or value > 1 then return end
    car:SetAttribute("Steer", value)
end)

local function updateDriver()
    local occupant = seat.Occupant
    local driver = occupant and Players:GetPlayerFromCharacter(occupant.Parent)

    car:SetAttribute("DriverUserId", if driver then driver.UserId else 0)
    car:SetAttribute("Steer", 0)
    Suspension.UpdateData({
        ID = vehicle.ID,
        IsActive = driver == nil,
        Throttle = 0,
        Steer = 0,
        Brake = if driver then 0 else 1,
    })
    car:SetNetworkOwner(driver)
end

seat:GetPropertyChangedSignal("Occupant"):Connect(updateDriver)
updateDriver()
car.Destroying:Connect(function() Suspension.Destroy(vehicle) end)
```

### CarClient

Put this LocalScript under StarterPlayerScripts. It creates every car once, including cars added later. It switches `IsActive` when the local player becomes or stops being the driver. The driver uses `seat.SteerFloat` directly; other clients use the server-validated `Steer` attribute.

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
    if not car:IsA("BasePart") or car.Name ~= "Car" or vehicles[car] or pending[car] then return end
    pending[car] = true
    task.spawn(function()
        local settings, wheels = getConfig(car)
        while car.Parent do
            local ready = true
            for _, wheel in wheels do
                if not wheel:FindFirstChild("SuspensionForce") then ready = false break end
            end
            if ready then break end
            task.wait()
        end
        if not car.Parent or vehicles[car] then pending[car] = nil return end
        local steerEvent = car:WaitForChild("SteerEvent", 10)
        if not steerEvent or not steerEvent:IsA("RemoteEvent") then pending[car] = nil return end
        vehicles[car] = { Vehicle = Suspension.new(settings, car, wheels), Seat = nil, SteerConnection = nil, SteerEvent = steerEvent }
        pending[car] = nil
    end)
end

for _, car in Workspace:GetChildren() do addCar(car) end
Workspace.ChildAdded:Connect(addCar)

local function stopSteer(record)
    if record.SteerConnection then record.SteerConnection:Disconnect(); record.SteerConnection = nil end
    record.Seat = nil
end

RunService.PreSimulation:Connect(function()
    for car, record in vehicles do
        if not car.Parent then
            stopSteer(record)
            Suspension.Destroy(record.Vehicle)
            vehicles[car] = nil
            continue
        end

        local isDriver = car:GetAttribute("DriverUserId") == player.UserId
        local foundSeat = if isDriver then car:FindFirstChild("DriveSeat") else nil
        local seat = if foundSeat and foundSeat:IsA("VehicleSeat") then foundSeat else nil
        local isDriving = isDriver and seat ~= nil
        if seat ~= record.Seat then
            stopSteer(record)
            if seat then
                record.Seat = seat
                record.SteerConnection = seat:GetPropertyChangedSignal("SteerFloat"):Connect(function()
                    record.SteerEvent:FireServer(seat.SteerFloat)
                end)
                record.SteerEvent:FireServer(seat.SteerFloat)
            end
        end

        local throttle = if isDriving and seat then seat.ThrottleFloat else 0
        local brake = 0
        local steer = car:GetAttribute("Steer") or 0
        if isDriving and seat then
            local speed = car.AssemblyLinearVelocity:Dot(car.CFrame.LookVector)
            if throttle * speed < 0 and math.abs(speed) > 2 then
                throttle = 0
                brake = 1
            elseif throttle == 0 then
                brake = if math.abs(speed) < 8 then 1 else 0.35
            end
            steer = seat.SteerFloat
        end

        Suspension.UpdateData({
            ID = record.Vehicle.ID,
            IsActive = isDriving,
            Throttle = throttle,
            Steer = steer,
            Brake = brake,
        })
    end
end)

script.Destroying:Connect(function()
    for car, record in vehicles do
        stopSteer(record)
        Suspension.Destroy(record.Vehicle)
        vehicles[car] = nil
    end
end)
```

The server creates `SteerEvent` before clients use it. It accepts steering only from the current driver and rejects non-numbers, NaN and values outside -1 to 1. When the seat becomes empty, the server resets `Steer` to 0.

On clients, each wheel model is cloned. The original is never changed. The clone's parts become unanchored, massless and non-collidable, non-queryable and non-touchable. Old joints are removed, the other parts are welded to the main part, and a Motor6D joins the main part to the chassis. Models need a PrimaryPart. The module does not resize parts. Keep each wheel model’s local X axis along its axle because the module spins the wheel around X.

To change a wheel model or visibility while the vehicle is running, update its `Wheel` or `ShowWheel` override. The old clone and Motor6D are removed and replaced only when the model reference changes:

```lua
Suspension.UpdateData({
    ID = vehicle.ID,
    WheelOverrides = { FL = { Wheel = wheelTemplates.NewWheelFL } },
})

-- Remove the override and use settings.Wheel again:
Suspension.UpdateData({
    ID = vehicle.ID,
    ClearOverrides = { FL = { "Wheel" } },
})
```

Wheel visuals keep animating while `IsActive = false`; that client performs casts for visuals but applies no suspension forces. `Steer` can still be updated with `UpdateData` while inactive.

## Settings

All of these can also be changed per wheel, except `Debug` and `DebugForceScale`.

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
| `DebugForceScale` | 500 | Force per stud of arrow length; lower values draw longer arrows |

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

When `Debug = true`, each wheel redraws its visualizers every simulation step using `WireframeHandleAdornment` with `AlwaysOnTop = true`:
- Blue: ray line, sphere rings, or cylinder outline for the cast.
- Green: spring force arrow.
- Pink: tire force arrow.

Arrow length is the force magnitude divided by `DebugForceScale`. The default is 500 force units per stud. Debug geometry is cleared before each redraw and destroyed when debugging is disabled. Debug visualizers do not affect suspension physics.

When `LimitsEnabled = true`, yellow markers show the minimum and maximum spring length, with a line between them. A small white cross shows the wheel center at its current spring length. These markers are hidden when limits are off.

When `Debug = true`, each wheel redraws its visualizers every simulation step using `WireframeHandleAdornment` with `AlwaysOnTop = true`:
- Blue: ray line, sphere rings, or cylinder outline for the cast.
- Green: spring force arrow.
- Pink: tire force arrow.

Arrow length is the force magnitude divided by `DebugForceScale`. The default is 500 force units per stud. Debug geometry is cleared before each redraw and destroyed when debugging is disabled. Debug visualizers do not affect suspension physics.

## Multiplayer

Only one side should move a vehicle at a time: usually the driver's client while driving, and the server while parked. Use `IsActive = false` on the other side. Create the vehicle on the server first.

## Good to know

- Wheels only push up from the ground. They never pull the chassis down.
- Only serial mode works for now.

## License

See [LICENSE](LICENSE).
