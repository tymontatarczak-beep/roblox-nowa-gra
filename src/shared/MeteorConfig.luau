--!strict
-- ===== EASY TO TWEAK =====
local DAY_DURATION = 300 -- seconds per in-game day (5 minutes)
-- =========================

-- Meteor / zone config (see docs/02-Mechaniki.md, docs/03-Mapa-i-Tagi.md).
-- To add Zone 6: append ONE entry to `Zones` below (map + spawner pick it up automatically).
-- NOTE: Meteor.GooberName is INTERNAL. Never show it on a meteor or on a carried rock (revealed in Stage 3 after hatching).

export type ShapeStyle = "Boulder" | "Spiky" | "Crystal" | "Veined" | "Ringed" | "Cluster"

export type Meteor = {
	Id: number, -- 1..6 inside the zone
	GooberName: string, -- INTERNAL, 1:1 mapping to a Goober
	Weight: number, -- spawn weight inside the biome
	BaseHP: number, -- HP at SizeMultiplier = 1
	IncubatorTime: number, -- seconds at SizeMultiplier = 1
	BaseCashPerSec: number, -- cash/s at SizeMultiplier = 1
	Color: Color3,
	AccentColor: Color3,
	Material: Enum.Material,
	HasParticles: boolean,
	ShapeStyle: ShapeStyle,
}

export type Zone = {
	Index: number,
	Name: string,
	SignText: string,
	DecorStyle: string, -- "Meadow" | "Desert" | "Frost" | "Volcano" | "Void" (see MapLayout)
	FloorColor: Color3,
	FloorMaterial: Enum.Material,
	CurbColor: Color3,
	CurbMaterial: Enum.Material,
	GateColor: Color3,
	AccentColor: Color3,
	AccentMaterial: Enum.Material,
	Meteors: { Meteor },
}

-- Per-type scaling inside a biome (index = Id). Rarer = tougher, slower to hatch, richer.
local WEIGHTS = { 40, 25, 15, 10, 6, 4 }
local HP_MULT = { 1, 1.5, 2.2, 3.2, 4.6, 7 }
local TIME_MULT = { 1, 1.2, 1.4, 1.7, 2, 2.5 }
local CASH_MULT = { 1, 1.5, 2.2, 3.2, 4.8, 7.5 }

type Row = { any }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- rows: { GooberName, Color, AccentColor, Material, HasParticles, ShapeStyle } x6
local function meteors(baseHP: number, baseTime: number, baseCash: number, rows: { Row }): { Meteor }
	assert(#rows == 6, "each biome needs exactly 6 meteor types")
	local list: { Meteor } = {}
	for i, row in rows do
		table.insert(list, {
			Id = i,
			GooberName = row[1],
			Weight = WEIGHTS[i],
			BaseHP = math.floor(baseHP * HP_MULT[i] + 0.5),
			IncubatorTime = math.floor(baseTime * TIME_MULT[i] + 0.5),
			BaseCashPerSec = math.floor(baseCash * CASH_MULT[i] + 0.5),
			Color = row[2],
			AccentColor = row[3],
			Material = row[4],
			HasParticles = row[5],
			ShapeStyle = row[6],
		})
	end
	return list
end

local M = Enum.Material

local Zones: { Zone } = {
	{
		Index = 1,
		Name = "Meadow",
		SignText = "ZONE 1 - MEADOW",
		DecorStyle = "Meadow",
		FloorColor = rgb(92, 160, 70),
		FloorMaterial = M.Grass,
		CurbColor = rgb(110, 75, 45),
		CurbMaterial = M.Wood,
		GateColor = rgb(120, 82, 48),
		AccentColor = rgb(150, 230, 90),
		AccentMaterial = M.Neon,
		Meteors = meteors(20, 5, 3, {
			{ "Pebbly", rgb(125, 125, 130), rgb(200, 200, 205), M.Slate, false, "Boulder" },
			{ "Mossling", rgb(80, 120, 60), rgb(150, 220, 90), M.Grass, false, "Cluster" },
			{ "Clovey", rgb(70, 140, 85), rgb(120, 255, 150), M.Slate, false, "Spiky" },
			{ "Dandy", rgb(190, 160, 70), rgb(255, 235, 90), M.Sand, true, "Ringed" },
			{ "Bloomo", rgb(210, 110, 150), rgb(255, 170, 210), M.Slate, true, "Crystal" },
			{ "Sunny", rgb(235, 190, 40), rgb(255, 250, 150), M.Neon, true, "Veined" },
		}),
	},
	{
		Index = 2,
		Name = "Desert",
		SignText = "ZONE 2 - DESERT",
		DecorStyle = "Desert",
		FloorColor = rgb(225, 190, 120),
		FloorMaterial = M.Sand,
		CurbColor = rgb(170, 85, 55),
		CurbMaterial = M.Brick,
		GateColor = rgb(190, 100, 60),
		AccentColor = rgb(255, 190, 70),
		AccentMaterial = M.Neon,
		Meteors = meteors(150, 10, 15, {
			{ "Dusty", rgb(200, 165, 110), rgb(240, 215, 160), M.Sandstone, false, "Boulder" },
			{ "Scorpy", rgb(130, 70, 45), rgb(255, 130, 60), M.Slate, false, "Spiky" },
			{ "Cactoo", rgb(75, 150, 80), rgb(190, 255, 120), M.Grass, false, "Cluster" },
			{ "Mirage", rgb(235, 205, 140), rgb(255, 255, 220), M.Sand, true, "Ringed" },
			{ "Pharoo", rgb(210, 160, 40), rgb(255, 230, 80), M.Metal, true, "Veined" },
			{ "Sandy", rgb(180, 90, 40), rgb(255, 170, 60), M.Neon, true, "Crystal" },
		}),
	},
	{
		Index = 3,
		Name = "Frost",
		SignText = "ZONE 3 - FROST",
		DecorStyle = "Frost",
		FloorColor = rgb(235, 245, 255),
		FloorMaterial = M.Snow,
		CurbColor = rgb(150, 210, 245),
		CurbMaterial = M.Ice,
		GateColor = rgb(185, 225, 250),
		AccentColor = rgb(110, 210, 255),
		AccentMaterial = M.Neon,
		Meteors = meteors(1200, 15, 75, {
			{ "Flurry", rgb(225, 235, 245), rgb(160, 200, 235), M.Snow, false, "Boulder" },
			{ "Snowbo", rgb(245, 250, 255), rgb(120, 190, 255), M.Marble, false, "Cluster" },
			{ "Icicle", rgb(170, 225, 250), rgb(230, 250, 255), M.Ice, false, "Spiky" },
			{ "Chilly", rgb(90, 150, 220), rgb(150, 230, 255), M.Glacier, true, "Ringed" },
			{ "Glacio", rgb(60, 190, 220), rgb(180, 255, 255), M.Ice, true, "Crystal" },
			{ "Blizzo", rgb(40, 70, 150), rgb(120, 220, 255), M.Slate, true, "Veined" },
		}),
	},
	{
		Index = 4,
		Name = "Volcano",
		SignText = "ZONE 4 - VOLCANO",
		DecorStyle = "Volcano",
		FloorColor = rgb(45, 38, 38),
		FloorMaterial = M.Basalt,
		CurbColor = rgb(30, 25, 25),
		CurbMaterial = M.Slate,
		GateColor = rgb(55, 45, 45),
		AccentColor = rgb(255, 110, 20),
		AccentMaterial = M.Neon,
		Meteors = meteors(10000, 25, 400, {
			{ "Embo", rgb(70, 60, 58), rgb(255, 120, 30), M.Basalt, false, "Boulder" },
			{ "Ashy", rgb(120, 118, 120), rgb(200, 200, 205), M.Slate, false, "Cluster" },
			{ "Cindy", rgb(55, 30, 25), rgb(255, 80, 20), M.Slate, false, "Spiky" },
			{ "Magmo", rgb(110, 35, 20), rgb(255, 150, 30), M.CrackedLava, true, "Veined" },
			{ "Lavo", rgb(40, 28, 28), rgb(255, 200, 50), M.Basalt, true, "Ringed" },
			{ "Blazo", rgb(200, 50, 15), rgb(255, 235, 120), M.Neon, true, "Crystal" },
		}),
	},
	{
		Index = 5,
		Name = "Void",
		SignText = "ZONE 5 - VOID",
		DecorStyle = "Void",
		FloorColor = rgb(22, 10, 40),
		FloorMaterial = M.Slate,
		CurbColor = rgb(12, 6, 24),
		CurbMaterial = M.Glass,
		GateColor = rgb(30, 14, 55),
		AccentColor = rgb(190, 90, 255),
		AccentMaterial = M.Neon,
		Meteors = meteors(80000, 40, 2500, {
			{ "Voidy", rgb(25, 20, 40), rgb(150, 80, 230), M.Slate, false, "Boulder" },
			{ "Nebulo", rgb(70, 30, 120), rgb(255, 120, 230), M.Slate, false, "Cluster" },
			{ "Umbra", rgb(8, 6, 14), rgb(110, 60, 255), M.Slate, false, "Spiky" },
			{ "Starry", rgb(30, 25, 80), rgb(255, 255, 255), M.Glass, true, "Ringed" },
			{ "Quasar", rgb(60, 20, 110), rgb(60, 240, 255), M.Neon, true, "Crystal" },
			{ "Cosmo", rgb(15, 10, 35), rgb(255, 60, 200), M.Metal, true, "Veined" },
		}),
	},
}

local MeteorConfig = {
	DAY_DURATION = DAY_DURATION,
	Zones = Zones,

	Tag = "Meteor",
	MeteorsPerZoneMin = 7,
	MeteorsPerZoneMax = 9,
	MinSpacing = 14, -- studs between meteors

	SizeMin = 0.75,
	SizeMax = 1.85,

	MineTick = 0.5,
	PromptRange = 14,
	StopMineRange = 18,

	NormalWalkSpeed = 16,
	CarryWalkSpeed = 12,
	HandsFullMessage = "Hands full!",
}

function MeteorConfig.GetZone(zone: number): Zone?
	return Zones[zone]
end

function MeteorConfig.Get(zone: number, id: number): Meteor?
	local z = Zones[zone]
	return z and z.Meteors[id]
end

-- Picks a random meteor type of a biome using Weight.
function MeteorConfig.RandomType(zone: number, rng: Random): Meteor
	local list = Zones[zone].Meteors
	local total = 0
	for _, m in list do
		total += m.Weight
	end
	local roll = rng:NextNumber() * total
	for _, m in list do
		roll -= m.Weight
		if roll <= 0 then
			return m
		end
	end
	return list[#list]
end

function MeteorConfig.RandomSize(rng: Random): number
	return math.floor((MeteorConfig.SizeMin + rng:NextNumber() * (MeteorConfig.SizeMax - MeteorConfig.SizeMin)) * 100 + 0.5) / 100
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
