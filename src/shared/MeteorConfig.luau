--!strict
-- Meteor config (see docs/02-Mechaniki.md). Tier N <-> Workspace/MeteorZones/Zone_N.
export type Meteor = {
	Tier: number,
	Name: string,
	ZoneName: string,
	MaxHP: number,
	IncubatorTime: number, -- seconds
	CashPerSec: number,
	Color: Color3,
	AccentColor: Color3,
	Material: Enum.Material,
	Scale: number,
}

local List: { Meteor } = {
	{ Tier = 1, Name = "Stone Meteor", ZoneName = "Zone_1", MaxHP = 20, IncubatorTime = 5, CashPerSec = 3, Color = Color3.fromRGB(115, 115, 120), AccentColor = Color3.fromRGB(205, 205, 215), Material = Enum.Material.Slate, Scale = 1 },
	{ Tier = 2, Name = "Iron Meteor", ZoneName = "Zone_2", MaxHP = 150, IncubatorTime = 10, CashPerSec = 15, Color = Color3.fromRGB(150, 160, 175), AccentColor = Color3.fromRGB(255, 170, 90), Material = Enum.Material.CorrodedMetal, Scale = 1.3 },
	{ Tier = 3, Name = "Crystal Meteor", ZoneName = "Zone_3", MaxHP = 1200, IncubatorTime = 15, CashPerSec = 75, Color = Color3.fromRGB(60, 110, 160), AccentColor = Color3.fromRGB(110, 230, 255), Material = Enum.Material.Slate, Scale = 1.6 },
	{ Tier = 4, Name = "Magma Meteor", ZoneName = "Zone_4", MaxHP = 10000, IncubatorTime = 25, CashPerSec = 400, Color = Color3.fromRGB(50, 30, 28), AccentColor = Color3.fromRGB(255, 110, 20), Material = Enum.Material.Basalt, Scale = 2 },
	{ Tier = 5, Name = "Cosmic Meteor", ZoneName = "Zone_5", MaxHP = 80000, IncubatorTime = 40, CashPerSec = 2500, Color = Color3.fromRGB(45, 20, 90), AccentColor = Color3.fromRGB(200, 100, 255), Material = Enum.Material.Slate, Scale = 2.5 },
}

local ByTier: { [number]: Meteor } = {}
local ByZone: { [string]: Meteor } = {}
for _, meteor in List do
	ByTier[meteor.Tier] = meteor
	ByZone[meteor.ZoneName] = meteor
end

local MeteorConfig = {
	List = List,
	ByTier = ByTier,
	ByZone = ByZone,

	Tag = "Meteor",
	MeteorsPerZone = 4,
	RespawnDelay = 3, -- seconds after a meteor is destroyed
	FallHeight = 90,
	FallTime = 0.8,

	MineCooldown = 0.4,
	ClientMineRange = 14,
	ServerMineRange = 18,

	NormalWalkSpeed = 16,
	CarryWalkSpeed = 12,
	HandsFullMessage = "Hands full! Deliver your rock to your base first.",
}

function MeteorConfig.FormatNumber(n: number): string
	local s = tostring(math.floor(n + 0.5))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return formatted
end

-- Distance (studs) from a point to the surface of the meteor's main body.
function MeteorConfig.DistanceTo(meteor: Model, point: Vector3): number
	local body = meteor.PrimaryPart
	if not body then
		return math.huge
	end
	local rel = body.CFrame:PointToObjectSpace(point)
	local half = body.Size / 2
	local clamped = Vector3.new(math.clamp(rel.X, -half.X, half.X), math.clamp(rel.Y, -half.Y, half.Y), math.clamp(rel.Z, -half.Z, half.Z))
	return (rel - clamped).Magnitude
end

return MeteorConfig
