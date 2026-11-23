--!strict
-- ===== EASY TO TWEAK =====
local DAY_DURATION = 300 -- seconds per in-game day (5 minutes)
local SHOWER_DURATION = 10 -- seconds for the Meteor Shower event
local MAX_INCUBATING_ORBS = 15 -- max active orbs per player plot (easy to boost later via Gamepass)
-- =========================

-- Meteor / zone config (see docs/02-Mechaniki.md, docs/03-Mapa-i-Tagi.md).
-- To add Zone 6: append ONE entry to `Zones` below (map + spawner pick it up automatically).
-- NOTE: Meteor.GooberName is INTERNAL. Never show it on a meteor or on a carried rock (revealed in Stage 3 after hatching).

export type ShapeStyle = "Boulder" | "Spiky" | "Crystal" | "Veined" | "Ringed" | "Cluster"
export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary"

export type Meteor = {
	Id: number, -- 1..N inside the zone
	GooberName: string, -- INTERNAL, 1:1 mapping to a Goober
	Rarity: Rarity,
	VisualKey: string?, -- Dedicated candy visual builder key (Zone 1+)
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
	BannerText: string,
	BannerColor: Color3,
	DecorStyle: string, -- "Meadow" | "Desert" | "Frost" | "Volcano" | "Void" (see MapLayout)
	FloorColor: Color3,
	FloorColorAlt: Color3,
	FloorMaterial: Enum.Material,
	CurbColor: Color3,
	CurbMaterial: Enum.Material,
	GateColor: Color3,
	AccentColor: Color3,
	AccentMaterial: Enum.Material,
	Meteors: { Meteor },
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local RARITY_COLORS: { [Rarity]: Color3 } = {
	Common = rgb(175, 180, 190),
	Uncommon = rgb(70, 225, 85),
	Rare = rgb(55, 165, 255),
	Epic = rgb(185, 75, 255),
	Legendary = rgb(255, 205, 35),
}

-- Per-type scaling for standard 6-type biomes (Zones 2..5). Rarer = tougher, slower to hatch, richer.
local WEIGHTS = { 40, 25, 15, 10, 6, 4 }
local HP_MULT = { 1, 1.5, 2.2, 3.2, 4.6, 7 }
local TIME_MULT = { 1, 1.2, 1.4, 1.7, 2, 2.5 }
local CASH_MULT = { 1, 1.5, 2.2, 3.2, 4.8, 7.5 }
local LEGACY_RARITIES: { Rarity } = { "Common", "Common", "Uncommon", "Rare", "Epic", "Legendary" }

type Row = { any }

-- rows: { GooberName, Color, AccentColor, Material, HasParticles, ShapeStyle } x6
local function meteors(baseHP: number, baseTime: number, baseCash: number, rows: { Row }): { Meteor }
	assert(#rows == 6, "each standard biome needs exactly 6 meteor types")
	local list: { Meteor } = {}
	for i, row in rows do
		table.insert(list, {
			Id = i,
			GooberName = row[1],
			Rarity = LEGACY_RARITIES[i],
			VisualKey = nil,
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

-- Zone 1 (Meadow): 8 handcrafted candy meteors with dedicated Cores & breaking ShellChunks.
-- Spawn weights sum to 100: Common 54% (18+18+18), Uncommon 26% (13+13), Rare 12%, Epic 6%, Legendary 2%.
local MEADOW_METEORS: { Meteor } = {
	{
		Id = 1,
		GooberName = "MossStone",
		Rarity = "Common",
		VisualKey = "MossStone",
		Weight = 18,
		BaseHP = 18,
		IncubatorTime = 5,
		BaseCashPerSec = 3,
		Color = rgb(192, 198, 208),
		AccentColor = rgb(110, 232, 92),
		Material = M.SmoothPlastic,
		HasParticles = false,
		ShapeStyle = "Boulder",
	},
	{
		Id = 2,
		GooberName = "RootClod",
		Rarity = "Common",
		VisualKey = "RootClod",
		Weight = 18,
		BaseHP = 20,
		IncubatorTime = 5,
		BaseCashPerSec = 3,
		Color = rgb(168, 122, 82),
		AccentColor = rgb(196, 132, 62),
		Material = M.SmoothPlastic,
		HasParticles = false,
		ShapeStyle = "Boulder",
	},
	{
		Id = 3,
		GooberName = "BarkCore",
		Rarity = "Common",
		VisualKey = "BarkCore",
		Weight = 18,
		BaseHP = 22,
		IncubatorTime = 6,
		BaseCashPerSec = 4,
		Color = rgb(134, 88, 54),
		AccentColor = rgb(108, 236, 98),
		Material = M.SmoothPlastic,
		HasParticles = false,
		ShapeStyle = "Cluster",
	},
	{
		Id = 4,
		GooberName = "BloomRock",
		Rarity = "Uncommon",
		VisualKey = "BloomRock",
		Weight = 13,
		BaseHP = 36,
		IncubatorTime = 7,
		BaseCashPerSec = 6,
		Color = rgb(206, 214, 224),
		AccentColor = rgb(152, 255, 78),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Cluster",
	},
	{
		Id = 5,
		GooberName = "HoneyRock",
		Rarity = "Uncommon",
		VisualKey = "HoneyRock",
		Weight = 13,
		BaseHP = 42,
		IncubatorTime = 8,
		BaseCashPerSec = 7,
		Color = rgb(168, 154, 138),
		AccentColor = rgb(255, 196, 48),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Veined",
	},
	{
		Id = 6,
		GooberName = "AquaCrystal",
		Rarity = "Rare",
		VisualKey = "AquaCrystal",
		Weight = 12,
		BaseHP = 68,
		IncubatorTime = 10,
		BaseCashPerSec = 12,
		Color = rgb(136, 152, 168),
		AccentColor = rgb(65, 215, 255),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Crystal",
	},
	{
		Id = 7,
		GooberName = "AmethystGeode",
		Rarity = "Epic",
		VisualKey = "AmethystGeode",
		Weight = 6,
		BaseHP = 105,
		IncubatorTime = 13,
		BaseCashPerSec = 20,
		Color = rgb(74, 62, 92),
		AccentColor = rgb(195, 78, 255),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Crystal",
	},
	{
		Id = 8,
		GooberName = "SolarRelic",
		Rarity = "Legendary",
		VisualKey = "SolarRelic",
		Weight = 2,
		BaseHP = 165,
		IncubatorTime = 18,
		BaseCashPerSec = 36,
		Color = rgb(248, 246, 238),
		AccentColor = rgb(255, 212, 48),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Ringed",
	},
}

local Zones: { Zone } = {
	{
		Index = 1,
		Name = "Meadow",
		SignText = "ZONE 1 - MEADOW",
		BannerText = "MEADOW 😁",
		BannerColor = rgb(140, 255, 110),
		DecorStyle = "Meadow",
		FloorColor = rgb(116, 226, 76),
		FloorColorAlt = rgb(100, 210, 64),
		FloorMaterial = M.SmoothPlastic,
		CurbColor = rgb(186, 132, 82),
		CurbMaterial = M.SmoothPlastic,
		GateColor = rgb(198, 142, 88),
		AccentColor = rgb(156, 255, 96),
		AccentMaterial = M.Neon,
		Meteors = MEADOW_METEORS,
	},
	{
		Index = 2,
		Name = "Desert",
		SignText = "ZONE 2 - DESERT",
		BannerText = "DESERT 😎",
		BannerColor = rgb(255, 226, 92),
		DecorStyle = "Desert",
		FloorColor = rgb(255, 226, 122),
		FloorColorAlt = rgb(246, 210, 98),
		FloorMaterial = M.SmoothPlastic,
		CurbColor = rgb(235, 134, 68),
		CurbMaterial = M.SmoothPlastic,
		GateColor = rgb(242, 146, 74),
		AccentColor = rgb(255, 198, 68),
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
		BannerText = "FROST 🥶",
		BannerColor = rgb(155, 242, 255),
		DecorStyle = "Frost",
		FloorColor = rgb(244, 250, 255),
		FloorColorAlt = rgb(174, 232, 255),
		FloorMaterial = M.SmoothPlastic,
		CurbColor = rgb(88, 210, 240),
		CurbMaterial = M.SmoothPlastic,
		GateColor = rgb(118, 224, 250),
		AccentColor = rgb(95, 228, 255),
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
		BannerText = "VOLCANO 🔥",
		BannerColor = rgb(255, 130, 72),
		DecorStyle = "Volcano",
		FloorColor = rgb(58, 48, 68),
		FloorColorAlt = rgb(46, 38, 56),
		FloorMaterial = M.SmoothPlastic,
		CurbColor = rgb(68, 54, 78),
		CurbMaterial = M.SmoothPlastic,
		GateColor = rgb(78, 62, 88),
		AccentColor = rgb(255, 96, 28),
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
		BannerText = "VOID 👽",
		BannerColor = rgb(225, 145, 255),
		DecorStyle = "Void",
		FloorColor = rgb(56, 30, 102),
		FloorColorAlt = rgb(38, 22, 78),
		FloorMaterial = M.SmoothPlastic,
		CurbColor = rgb(74, 38, 134),
		CurbMaterial = M.SmoothPlastic,
		GateColor = rgb(92, 46, 158),
		AccentColor = rgb(255, 96, 218),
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

export type SizeTier = {
	min: number,
	max: number,
	weight: number,
}

-- 1..1000 meteor SizeLevel roll tiers (weights sum to 100.00; easy to tweak)
local SIZE_TIERS: { SizeTier } = {
	{ min = 1, max = 100, weight = 72.00 },
	{ min = 101, max = 250, weight = 20.00 },
	{ min = 251, max = 500, weight = 6.50 },
	{ min = 501, max = 750, weight = 1.25 },
	{ min = 751, max = 900, weight = 0.20 },
	{ min = 901, max = 980, weight = 0.04 },
	{ min = 981, max = 1000, weight = 0.01 },
}

-- Balanced HP scaling constants (easy to tweak)
local BASE_HP = 150
local ZONE_HP_MULT: { [number]: number } = {
	[1] = 1,
	[2] = 6,
	[3] = 35,
	[4] = 200,
	[5] = 1200,
}
local RARITY_HP_MULT: { [Rarity]: number } = {
	Common = 1,
	Uncommon = 3,
	Rare = 8,
	Epic = 22,
	Legendary = 65,
}

-- Incubation duration config (seconds)
local INCUBATION_BASE_SECONDS: { [Rarity]: number } = {
	Common = 10,
	Uncommon = 20,
	Rare = 40,
	Epic = 75,
	Legendary = 120,
}
local INCUBATION_ZONE_MULT: { [number]: number } = {
	[1] = 1,
	[2] = 1.6,
	[3] = 2.5,
	[4] = 4,
	[5] = 6,
}

local MeteorConfig = {
	DAY_DURATION = DAY_DURATION,
	SHOWER_DURATION = SHOWER_DURATION,
	MAX_INCUBATING_ORBS = MAX_INCUBATING_ORBS,
	Zones = Zones,
	RarityColors = RARITY_COLORS,

	SIZE_TIERS = SIZE_TIERS,
	BASE_HP = BASE_HP,
	ZONE_HP_MULT = ZONE_HP_MULT,
	RARITY_HP_MULT = RARITY_HP_MULT,
	INCUBATION_BASE_SECONDS = INCUBATION_BASE_SECONDS,
	INCUBATION_ZONE_MULT = INCUBATION_ZONE_MULT,

	Tag = "Meteor",
	MeteorsPerZoneMin = 9,
	MeteorsPerZoneMax = 12,
	MinSpacing = 14, -- studs between meteors

	SizeMin = 0.65,
	SizeMax = 1.35,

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

function MeteorConfig.GetRarityColor(rarity: Rarity?): Color3
	if rarity and RARITY_COLORS[rarity] then
		return RARITY_COLORS[rarity]
	end
	return RARITY_COLORS.Common
end

-- Rolls an integer SizeLevel in 1..1000 using SIZE_TIERS weights.
-- Within the 1..100 tier, slightly favors smaller sizes (u ^ 1.4) for a smooth distribution.
function MeteorConfig.RollSizeLevel(rng: Random?): number
	local totalWeight = 0
	for _, tier in SIZE_TIERS do
		totalWeight += tier.weight
	end

	local roll = (if rng then rng:NextNumber() else math.random()) * totalWeight
	local chosen: SizeTier = SIZE_TIERS[#SIZE_TIERS]
	for _, tier in SIZE_TIERS do
		roll -= tier.weight
		if roll <= 0 then
			chosen = tier
			break
		end
	end

	if chosen.min == 1 then
		local u = if rng then rng:NextNumber() else math.random()
		local span = chosen.max - chosen.min + 1
		return math.clamp(chosen.min + math.floor((u ^ 1.4) * span), chosen.min, chosen.max)
	end

	if rng then
		return rng:NextInteger(chosen.min, chosen.max)
	end
	return math.random(chosen.min, chosen.max)
end

-- Maps SizeLevel (1..1000) to an aesthetic 3D scale on the map (~0.55x to 2.25x).
function MeteorConfig.GetVisualScale(sizeLevel: number): number
	local clamped = math.clamp(sizeLevel, 1, 1000)
	return 0.55 + 1.70 * (((clamped - 1) / 999) ^ 0.72)
end

-- Calculates balanced meteor MaxHP from zone, rarity, and SizeLevel (1..1000).
function MeteorConfig.CalculateHP(zoneIndex: number, rarity: Rarity, sizeLevel: number): number
	local zoneMult = ZONE_HP_MULT[zoneIndex] or 1
	local rarityMult = RARITY_HP_MULT[rarity] or 1
	local clampedSize = math.clamp(sizeLevel, 1, 1000)
	local sizeHpMult = 1 + ((clampedSize / 35) ^ 1.75)
	return math.max(10, math.round(BASE_HP * zoneMult * rarityMult * sizeHpMult))
end

-- Calculates incubation duration in seconds from zone, rarity, and SizeLevel (1..1000).
function MeteorConfig.CalculateIncubationTime(zoneIndex: number, rarity: Rarity, sizeLevel: number): number
	local base = INCUBATION_BASE_SECONDS[rarity] or INCUBATION_BASE_SECONDS.Common
	local zoneMult = INCUBATION_ZONE_MULT[zoneIndex] or 1
	local clampedSize = math.clamp(sizeLevel, 1, 1000)
	return math.max(1, math.round(base * zoneMult * (1 + (clampedSize / 500) * 1.5)))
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
