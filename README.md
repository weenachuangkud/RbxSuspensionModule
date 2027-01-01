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

The quick start only shows the basic calls. This is a setup you can use in a game.

```
ReplicatedStorage
  Suspension        (this module)
  CarConfig         (ModuleScript)
StarterPlayer > StarterCharacterScripts
  CarClient         (LocalScript)
Workspace
  Car               (Part, size 5, 1, 10, not anchored)
    FL, FR, RL, RR  (Attachments at the bottom corners)
    DriveSeat       (VehicleSeat, welded to Car with a WeldConstraint, Massless)
    CarServer       (Script)
```

`FL` and `FR` go at the front, which is the negative Z side.

### CarConfig: how the car behaves

Both scripts use this, so you only tune the car in one place.

```lua
local Suspension = require(script.Parent:WaitForChild("Suspension"))

return function(chassis: BasePart)
    local settings = Suspension.NewSettings()
    settings.LateralGrip = 2
    settings.LongitudinalGrip = 2.5
    settings.WheelOverrides = {
        FL = { Steered = true },
        FR = { Steered = true },
        RL = { Driven = true },
        RR = { Driven = true },
    }

    local wheels = {}
    for _, name in { "FL", "FR", "RL", "RR" } do
        table.insert(wheels, chassis:WaitForChild(name))
    end
    return settings, wheels
end
```

### CarServer: parks the car and picks who controls it

```lua
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Suspension = require(RS:WaitForChild("Suspension"))
local getConfig = require(RS:WaitForChild("CarConfig"))

local car = script.Parent
local seat = car:WaitForChild("DriveSeat")

-- Create the RemoteEvent before clients try to use it.
local steerEvent = Instance.new("RemoteEvent")
steerEvent.Name = "SteerEvent"
steerEvent.Parent = car

steerEvent.OnServerEvent:Connect(function(player, value)
    local occupant = seat.Occupant
    local driver = occupant and Players:GetPlayerFromCharacter(occupant.Parent)

    if player ~= driver then
        return
    end

    if typeof(value) ~= "number" or value ~= value or value < -1 or value > 1 then
        return
    end

    car:SetAttribute("Steer", value)
end)

Suspension.Init()
local settings, wheels = getConfig(car)
local vehicle = Suspension.new(settings, car, wheels)

local function updateDriver()
    local occupant = seat.Occupant
    local player = occupant and Players:GetPlayerFromCharacter(occupant.Parent)

    -- no driver: the server holds the car with the brake on
    Suspension.UpdateData({
        ID = vehicle.ID,
        IsActive = player == nil,
        Throttle = 0,
        Steer = 0,
        Brake = 1,
    })
    car:SetAttribute("Steer", 0)
    car:SetNetworkOwner(player)
end

seat:GetPropertyChangedSignal("Occupant"):Connect(updateDriver)
updateDriver()

car.Destroying:Connect(function()
    Suspension.Destroy(vehicle)
end)
```

### CarClient: drives the car

```lua
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local Suspension = require(RS:WaitForChild("Suspension"))
local getConfig = require(RS:WaitForChild("CarConfig"))

local humanoid = script.Parent:WaitForChild("Humanoid")
local vehicle = nil
local steerConnection = nil

Suspension.Init()

local function stop()
    if steerConnection then
        steerConnection:Disconnect()
        steerConnection = nil
    end

    if vehicle then
        Suspension.Destroy(vehicle)
        vehicle = nil
    end
end

local connection = RunService.PreSimulation:Connect(function()
    local seat = humanoid.SeatPart
    if not (seat and seat.Name == "DriveSeat" and humanoid.Health > 0) then
        stop()
        return
    end

    local car = seat.Parent
    if vehicle and vehicle.Chassis ~= car then
        stop()
    end

    if not vehicle then
        local settings, wheels = getConfig(car)
        -- wait until the server's forces have arrived
        for _, wheel in wheels do
            if not wheel:FindFirstChild("SuspensionForce") then
                return
            end
        end
        vehicle = Suspension.new(settings, car, wheels)

        local steerEvent = car:WaitForChild("SteerEvent")
        steerConnection = seat:GetPropertyChangedSignal("SteerFloat"):Connect(function()
            steerEvent:FireServer(seat.SteerFloat)
        end)
        steerEvent:FireServer(seat.SteerFloat)
    end

    local throttle = seat.ThrottleFloat
    local speed = car.AssemblyLinearVelocity:Dot(car.CFrame.LookVector)
    local brake = 0

    if throttle * speed < 0 and math.abs(speed) > 2 then
        throttle, brake = 0, 1 -- pressing the opposite way brakes
    elseif throttle == 0 then
        brake = if math.abs(speed) < 8 then 1 else 0.35
    end

    Suspension.UpdateData({
        ID = vehicle.ID,
        Throttle = throttle,
        Steer = seat.SteerFloat,
        Brake = brake,
    })
end)

script.Destroying:Connect(function()
    connection:Disconnect()
    stop()
end)
```

Press Play and sit on the seat. Use W/S to drive and brake, A/D to steer, and Space to get out.

## Wheel visuals

Wheel visuals are client-side only. Create the Motor6Ds on the server (or in Studio), so every client receives the same joints. This example uses the `Car` part layout from the drivable car example. Add four wheel parts named `WheelFL`, `WheelFR`, `WheelRL` and `WheelRR` as children of `Car`.

Each wheel part must:

- Be unanchored and `Massless = true`.
- Have `CanCollide = false` and `CanQuery = false`.
- Be oriented so its local X axis points sideways, along the wheel axle.

### CarServer: create the wheel motors

Add this to the existing `CarServer` Script after `car` and `settings` are defined. You can also create these Motor6Ds in Studio with the same properties.

```lua
local wheelParts = {
    FL = car.WheelFL,
    FR = car.WheelFR,
    RL = car.WheelRL,
    RR = car.WheelRR,
}

for name, wheelPart in wheelParts do
    wheelPart.Anchored = false
    wheelPart.Massless = true
    wheelPart.CanCollide = false
    wheelPart.CanQuery = false

    local motor = Instance.new("Motor6D")
    motor.Name = "Wheel" .. name
    motor.Part0 = car
    motor.Part1 = wheelPart
    motor.C0 = car[name].CFrame
    motor.C1 = CFrame.identity
    motor.Parent = car
end
```

The wheel attachments (`FL`, `FR`, `RL`, `RR`) stay on the `Car` chassis. Each Motor6D connects the chassis to its matching wheel part.

### CarVisuals: animate every car on every client

Put this in a `LocalScript` under `StarterPlayerScripts`. It finds existing cars and starts visuals for cars added later. Every client runs this for every car; it does not require the local player to be the driver.

```lua
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Suspension = require(ReplicatedStorage:WaitForChild("Suspension"))
local getConfig = require(ReplicatedStorage:WaitForChild("CarConfig"))

local controllers = {}
local pending = {}

local function addCar(car)
    if not car:IsA("BasePart") or car.Name ~= "Car" or controllers[car] or pending[car] then
        return
    end
    pending[car] = true

    local wheelConfigs = {}
    local settings = getConfig(car)
    local overrides = settings.WheelOverrides

    for _, name in { "FL", "FR", "RL", "RR" } do
        local attachment = car:WaitForChild(name, 10)
        local motor = car:WaitForChild("Wheel" .. name, 10)
        if not (attachment and attachment:IsA("Attachment") and motor and motor:IsA("Motor6D")) then
            pending[car] = nil
            return
        end

        local override = overrides[name] or {}
        local limitsEnabled = override.LimitsEnabled
        if limitsEnabled == nil then
            limitsEnabled = settings.LimitsEnabled
        end

        table.insert(wheelConfigs, {
            Attachment = attachment,
            Motor = motor,
            Radius = override.WheelRadius or settings.WheelRadius,
            MaxLength = if limitsEnabled
                then (override.MaxLength or settings.MaxLength)
                else (override.FreeLength or settings.FreeLength),
            Steered = override.Steered == true,
            MaxSteerAngle = override.MaxSteerAngle or settings.MaxSteerAngle,
        })
    end

    if car.Parent then
        controllers[car] = Suspension.WheelVisuals.new(car, wheelConfigs)
    end
    pending[car] = nil
end

for _, car in Workspace:GetChildren() do
    task.spawn(addCar, car)
end

Workspace.ChildAdded:Connect(function(car)
    task.spawn(addCar, car)
end)

RunService.PreSimulation:Connect(function()
    for car, visual in controllers do
        if not car.Parent then
            visual:Destroy()
            controllers[car] = nil
        else
            -- The server replicates the current driver's steer value in this attribute.
            visual:SetSteer(car:GetAttribute("Steer") or 0)
        end
    end
end)
```

The client reads `CarConfig` so each wheel's `Radius` and visual travel length match its effective suspension settings, including per-wheel overrides. When the effective `LimitsEnabled` is true, it uses `MaxLength`; otherwise, it uses `FreeLength`. The per-wheel `LimitsEnabled` override takes priority even when it is `false`. If you change the suspension settings, keep the visual setup using the same configuration.

The existing `CarServer` creates a `SteerEvent` RemoteEvent under the car. The driver's `CarClient` sends `seat.SteerFloat` when it changes. The server accepts the value only from the current driver and only when it is a number in the range -1 to 1 (NaN is rejected), then replicates it through the car's `Steer` attribute. The server resets the attribute to 0 whenever the seat occupant changes, including when the seat becomes empty.

The module only changes `Motor.Transform`; it does not apply forces or change suspension physics. Call `visual:Destroy()` when removing a car's visual controller.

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
| `Debug` | false | Shows the red cast line and the blue sphere or shape (whole vehicle) |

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

All cast types use the same suspension length on flat ground. Debug mode keeps the red cast line and shows a blue sphere or shape for the selected cast type.

## Multiplayer

Only one side should move a vehicle at a time: usually the driver's client while driving, and the server while parked. Use `IsActive = false` on the other side. Create the vehicle on the server first.

## Good to know

- Wheels only push up from the ground. They never pull the chassis down.
- Only serial mode works for now.

## License

See [LICENSE](LICENSE).
