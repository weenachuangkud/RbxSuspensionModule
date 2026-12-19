local VehiclePhysics = {}

type WeightPointConfig = {
	Attachment: Attachment,
	Mass: number,
}

type WeightPointData = {
	Folder: Folder,
	Chassis: BasePart,
}

local WeightPointCollections: {[number]: WeightPointData} = {}
local NextWeightPointsID = 0

local MIN_DIAMETER = 0.05
local MAX_DIAMETER = 2048
local MAX_DENSITY = 100
local TARGET_DENSITY = 90
local MIN_DENSITY = 0.01

local function ValidateWeightPoints(Chassis: BasePart, Points: {[string]: WeightPointConfig})
	assert(Chassis and Chassis:IsA("BasePart"), "Chassis must be a BasePart")
	assert(type(Points) == "table", "WeightPoints must be a table")

	for Key: string, Config: WeightPointConfig in Points do
		assert(type(Key) == "string" and Key ~= "", "Weight point keys must be non-empty strings")
		assert(Config.Attachment and Config.Attachment:IsA("Attachment"),
			("Weight point '%s' requires an Attachment"):format(Key))
		assert(Config.Attachment.Parent and Config.Attachment.Parent:IsA("BasePart"),
			("Weight point '%s' Attachment must be parented to a BasePart"):format(Key))
		assert(type(Config.Mass) == "number" and Config.Mass > 0 and Config.Mass == Config.Mass,
			("Weight point '%s' Mass must be a positive number"):format(Key))

		local Diameter = math.max(
			MIN_DIAMETER,
			(6 * Config.Mass / (math.pi * TARGET_DENSITY)) ^ (1 / 3)
		)
		local Volume = math.pi / 6 * Diameter ^ 3
		local Density = Config.Mass / Volume

		assert(Diameter <= MAX_DIAMETER, ("Weight point '%s' Mass is too large"):format(Key))
		assert(Density >= MIN_DENSITY and Density <= MAX_DENSITY,
			("Weight point '%s' Mass is outside the supported physical density range"):format(Key))
	end
end

function VehiclePhysics.CreateWeightPoints(
	Chassis: BasePart,
	Points: {[string]: WeightPointConfig}
): number
	ValidateWeightPoints(Chassis, Points)

	NextWeightPointsID += 1
	local WeightPointsID = NextWeightPointsID

	local Folder = Instance.new("Folder")
	Folder.Name = "VehicleWeightPoints"

	for Key: string, Config: WeightPointConfig in Points do
		local Diameter = math.max(
			MIN_DIAMETER,
			(6 * Config.Mass / (math.pi * TARGET_DENSITY)) ^ (1 / 3)
		)
		local Volume = math.pi / 6 * Diameter ^ 3
		local Density = Config.Mass / Volume

		local Ballast = Instance.new("Part")
		Ballast.Name = Key
		Ballast.Shape = Enum.PartType.Ball
		Ballast.Size = Vector3.one * Diameter
		Ballast.CFrame = Config.Attachment.WorldCFrame
		Ballast.Transparency = 1
		Ballast.CastShadow = false
		Ballast.CanCollide = false
		Ballast.CanTouch = false
		Ballast.CanQuery = false
		Ballast.Massless = false
		Ballast.Anchored = false
		Ballast.CustomPhysicalProperties = PhysicalProperties.new(Density, 0.3, 0, 1, 1)
		Ballast.Parent = Folder

		local Weld = Instance.new("WeldConstraint")
		Weld.Part0 = Chassis
		Weld.Part1 = Ballast
		Weld.Parent = Ballast
	end

	Folder.Parent = Chassis
	WeightPointCollections[WeightPointsID] = {
		Folder = Folder,
		Chassis = Chassis,
	}

	return WeightPointsID
end

function VehiclePhysics.DeleteWeightPoints(WeightPointsID: number): boolean
	local Data = WeightPointCollections[WeightPointsID]
	if not Data then
		return false
	end

	Data.Folder:Destroy()
	WeightPointCollections[WeightPointsID] = nil
	return true
end

return VehiclePhysics
