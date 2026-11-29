--!strict
-- ===== EASY TO TWEAK =====
local DAY_DURATION = 300 -- seconds per in-game day (5 minutes)
local SHOWER_DURATION = 10 -- seconds for the Meteor Shower event
local MAX_INCUBATING_ORBS = 15 -- max active orbs per player plot (easy to boost later via Gamepass)
-- =========================

local ZoneConfig = require(script.Parent:WaitForChild("ZoneConfig"))

-- Meteor / zone config (see docs/02-Mechaniki.md, docs/03-Mapa-i-Tagi.md).
-- To add Zone 6: append ONE entry to `Zones` below (map + spawner pick it up automatically).
-- NOTE: Meteor.GooberName is INTERNAL. Never show it on a meteor or on a carried rock (revealed in Stage 3 after hatching).

export type ShapeStyle = "Boulder" | "Spiky" | "Crystal" | "Veined" | "Ringed" | "Cluster"
export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic" | "Cosmic" | "Secret" | "Eternal"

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
	MeteorsMin: number?,
	MeteorsMax: number?,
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
	Mythic = rgb(235, 35, 55), -- #EB2337 (vivid expressive crimson red)
	Cosmic = rgb(125, 36, 255), -- deep royal cosmic violet (distinct from pink-magenta Epic & red Mythic)
	Secret = rgb(248, 250, 255), -- pure luminous white
	Eternal = rgb(120, 255, 238), -- celestial turquoise-white-violet (highest rarity tier)
}

local RARITY_NEON_COLORS: { [Rarity]: Color3 } = {
	Common = rgb(210, 216, 228),
	Uncommon = rgb(110, 255, 125),
	Rare = rgb(95, 205, 255),
	Epic = rgb(215, 115, 255),
	Legendary = rgb(255, 232, 85),
	Mythic = rgb(255, 68, 86), -- #FF4456 (bright neon mythic red)
	Cosmic = rgb(168, 92, 255), -- luminous cosmic indigo-violet glow
	Secret = rgb(255, 255, 255), -- radiant pure white secret glow
	Eternal = rgb(198, 255, 250), -- blinding celestial mint-white eternal glow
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
		BaseCashPerSec = 4,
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
		BaseCashPerSec = 5,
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

-- Zone 2 (Desert): 8 handcrafted candy desert meteors including the new Cosmic rarity (NebulaGobbler).
-- Spawn weights sum to 100.0%:
--   1. SandyGobbler    (Common,    38.0%)
--   2. CactusGobbler   (Common,    30.0%)
--   3. ScorpionGobbler (Uncommon,  14.0%)
--   4. ScarabGobbler   (Uncommon,  10.0%)
--   5. MummyGobbler    (Rare,       4.5%)
--   6. PharaohGobbler  (Epic,       2.2%)
--   7. SolarSphinx     (Legendary,  1.0%)
--   8. NebulaGobbler   (Cosmic,     0.3%)
local DESERT_METEORS: { Meteor } = {
	{
		Id = 1,
		GooberName = "SandyGobbler",
		Rarity = "Common",
		VisualKey = "SandyGobbler",
		Weight = 38.0,
		BaseHP = 75,
		IncubatorTime = 8,
		BaseCashPerSec = 14,
		Color = rgb(238, 198, 126),
		AccentColor = rgb(255, 224, 148),
		Material = M.SmoothPlastic,
		HasParticles = false,
		ShapeStyle = "Boulder",
	},
	{
		Id = 2,
		GooberName = "CactusGobbler",
		Rarity = "Common",
		VisualKey = "CactusGobbler",
		Weight = 30.0,
		BaseHP = 82,
		IncubatorTime = 8,
		BaseCashPerSec = 15,
		Color = rgb(76, 206, 88),
		AccentColor = rgb(255, 112, 184),
		Material = M.SmoothPlastic,
		HasParticles = false,
		ShapeStyle = "Spiky",
	},
	{
		Id = 3,
		GooberName = "ScorpionGobbler",
		Rarity = "Uncommon",
		VisualKey = "ScorpionGobbler",
		Weight = 14.0,
		BaseHP = 150,
		IncubatorTime = 12,
		BaseCashPerSec = 45,
		Color = rgb(214, 114, 48),
		AccentColor = rgb(255, 168, 42),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Veined",
	},
	{
		Id = 4,
		GooberName = "ScarabGobbler",
		Rarity = "Uncommon",
		VisualKey = "ScarabGobbler",
		Weight = 10.0,
		BaseHP = 165,
		IncubatorTime = 12,
		BaseCashPerSec = 48,
		Color = rgb(36, 214, 186),
		AccentColor = rgb(255, 210, 56),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Cluster",
	},
	{
		Id = 5,
		GooberName = "MummyGobbler",
		Rarity = "Rare",
		VisualKey = "MummyGobbler",
		Weight = 4.5,
		BaseHP = 280,
		IncubatorTime = 16,
		BaseCashPerSec = 160,
		Color = rgb(242, 234, 212),
		AccentColor = rgb(68, 236, 255),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Veined",
	},
	{
		Id = 6,
		GooberName = "PharaohGobbler",
		Rarity = "Epic",
		VisualKey = "PharaohGobbler",
		Weight = 2.2,
		BaseHP = 440,
		IncubatorTime = 22,
		BaseCashPerSec = 540,
		Color = rgb(38, 66, 156),
		AccentColor = rgb(255, 212, 54),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Crystal",
	},
	{
		Id = 7,
		GooberName = "SolarSphinx",
		Rarity = "Legendary",
		VisualKey = "SolarSphinx",
		Weight = 1.0,
		BaseHP = 700,
		IncubatorTime = 30,
		BaseCashPerSec = 2250,
		Color = rgb(255, 202, 64),
		AccentColor = rgb(255, 134, 32),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Ringed",
	},
	{
		Id = 8,
		GooberName = "NebulaGobbler",
		Rarity = "Mythic",
		VisualKey = "NebulaGobbler",
		Weight = 0.3,
		BaseHP = 1600,
		IncubatorTime = 60,
		BaseCashPerSec = 6750,
		Color = rgb(91, 23, 184), -- #5B17B8
		AccentColor = rgb(235, 35, 55), -- #EB2337 (Mythic red)
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Ringed",
	},
}

-- Zone 3 (Frost): 8 handcrafted candy frost/snow meteors introducing the highest rarity: Cosmic (FrostEmperor).
-- Spawn weights sum to 100.0%:
--   1. SnowyBunny   (Common,    42.0%)
--   2. ArcticFox    (Uncommon,  30.0%)
--   3. FrostPenguin (Rare,      16.0%)
--   4. SnowmanYeti  (Epic,       8.0%)
--   5. IceWyrm      (Legendary,  3.0%)
--   6. GlacierYeti  (Mythic,     0.6%)
--   7. FrostSpider  (Mythic,     0.3%)
--   8. FrostEmperor (Cosmic,     0.1%)
local FROST_METEORS: { Meteor } = {
	{
		Id = 1,
		GooberName = "SnowyBunny",
		Rarity = "Common",
		VisualKey = "SnowyBunny",
		Weight = 42.0,
		BaseHP = 650,
		IncubatorTime = 12,
		BaseCashPerSec = 48,
		Color = rgb(236, 245, 255),
		AccentColor = rgb(164, 218, 255),
		Material = M.SmoothPlastic,
		HasParticles = false,
		ShapeStyle = "Boulder",
	},
	{
		Id = 2,
		GooberName = "ArcticFox",
		Rarity = "Uncommon",
		VisualKey = "ArcticFox",
		Weight = 30.0,
		BaseHP = 1150,
		IncubatorTime = 15,
		BaseCashPerSec = 160,
		Color = rgb(214, 236, 255),
		AccentColor = rgb(118, 238, 178),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Cluster",
	},
	{
		Id = 3,
		GooberName = "FrostPenguin",
		Rarity = "Rare",
		VisualKey = "FrostPenguin",
		Weight = 16.0,
		BaseHP = 2100,
		IncubatorTime = 20,
		BaseCashPerSec = 560,
		Color = rgb(52, 82, 138),
		AccentColor = rgb(88, 214, 255),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Cluster",
	},
	{
		Id = 4,
		GooberName = "SnowmanYeti",
		Rarity = "Epic",
		VisualKey = "SnowmanYeti",
		Weight = 8.0,
		BaseHP = 3600,
		IncubatorTime = 26,
		BaseCashPerSec = 1920,
		Color = rgb(228, 244, 255),
		AccentColor = rgb(216, 92, 255),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Spiky",
	},
	{
		Id = 5,
		GooberName = "IceWyrm",
		Rarity = "Legendary",
		VisualKey = "IceWyrm",
		Weight = 3.0,
		BaseHP = 6200,
		IncubatorTime = 36,
		BaseCashPerSec = 8000,
		Color = rgb(124, 224, 255),
		AccentColor = rgb(255, 222, 88),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Crystal",
	},
	{
		Id = 6,
		GooberName = "GlacierYeti",
		Rarity = "Mythic",
		VisualKey = "GlacierYeti",
		Weight = 0.6,
		BaseHP = 11500,
		IncubatorTime = 58,
		BaseCashPerSec = 24000,
		Color = rgb(78, 168, 240),
		AccentColor = rgb(255, 68, 86),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Spiky",
	},
	{
		Id = 7,
		GooberName = "FrostSpider",
		Rarity = "Mythic",
		VisualKey = "FrostSpider",
		Weight = 0.3,
		BaseHP = 12800,
		IncubatorTime = 62,
		BaseCashPerSec = 28800,
		Color = rgb(54, 118, 206),
		AccentColor = rgb(255, 78, 92),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Veined",
	},
	{
		Id = 8,
		GooberName = "FrostEmperor",
		Rarity = "Cosmic",
		VisualKey = "FrostEmperor",
		Weight = 0.1,
		BaseHP = 26000,
		IncubatorTime = 95,
		BaseCashPerSec = 80000,
		Color = rgb(72, 22, 168),
		AccentColor = rgb(168, 92, 255),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Ringed",
	},
}

-- Zone 4 (Volcano): 8 handcrafted volcanic meteors introducing the highest rarity: Secret (VolcanoDragon).
-- Spawn weights sum to 100.0%:
--   1. LavaLizard    (Rare,      45.0%)
--   2. CinderCrab    (Rare,      32.0%)
--   3. ObsidianGolem (Epic,      15.0%)
--   4. BlazeHound    (Legendary,  4.5%)
--   5. EmberPhoenix  (Legendary,  2.6%)
--   6. MagmaBeetle   (Mythic,     0.55%)
--   7. InfernoTiger  (Mythic,     0.3%)
--   8. VolcanoDragon (Secret,     0.05%)
local VOLCANO_METEORS: { Meteor } = {
	{
		Id = 1,
		GooberName = "LavaLizard",
		Rarity = "Rare",
		VisualKey = "LavaLizard",
		Weight = 45.0,
		BaseHP = 12000,
		IncubatorTime = 24,
		BaseCashPerSec = 2275,
		Color = rgb(62, 58, 66),
		AccentColor = rgb(255, 118, 28),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Boulder",
	},
	{
		Id = 2,
		GooberName = "CinderCrab",
		Rarity = "Rare",
		VisualKey = "CinderCrab",
		Weight = 32.0,
		BaseHP = 13500,
		IncubatorTime = 26,
		BaseCashPerSec = 2730,
		Color = rgb(54, 48, 56),
		AccentColor = rgb(255, 92, 32),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Cluster",
	},
	{
		Id = 3,
		GooberName = "ObsidianGolem",
		Rarity = "Epic",
		VisualKey = "ObsidianGolem",
		Weight = 15.0,
		BaseHP = 26000,
		IncubatorTime = 34,
		BaseCashPerSec = 7800,
		Color = rgb(36, 26, 48),
		AccentColor = rgb(228, 86, 255),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Veined",
	},
	{
		Id = 4,
		GooberName = "BlazeHound",
		Rarity = "Legendary",
		VisualKey = "BlazeHound",
		Weight = 4.5,
		BaseHP = 52000,
		IncubatorTime = 46,
		BaseCashPerSec = 32500,
		Color = rgb(48, 34, 34),
		AccentColor = rgb(255, 198, 42),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Spiky",
	},
	{
		Id = 5,
		GooberName = "EmberPhoenix",
		Rarity = "Legendary",
		VisualKey = "EmberPhoenix",
		Weight = 2.6,
		BaseHP = 58000,
		IncubatorTime = 50,
		BaseCashPerSec = 39000,
		Color = rgb(214, 52, 28),
		AccentColor = rgb(255, 224, 68),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Crystal",
	},
	{
		Id = 6,
		GooberName = "MagmaBeetle",
		Rarity = "Mythic",
		VisualKey = "MagmaBeetle",
		Weight = 0.55,
		BaseHP = 115000,
		IncubatorTime = 78,
		BaseCashPerSec = 97500,
		Color = rgb(44, 24, 26),
		AccentColor = rgb(255, 62, 42),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Spiky",
	},
	{
		Id = 7,
		GooberName = "InfernoTiger",
		Rarity = "Mythic",
		VisualKey = "InfernoTiger",
		Weight = 0.3,
		BaseHP = 128000,
		IncubatorTime = 84,
		BaseCashPerSec = 117000,
		Color = rgb(232, 74, 24),
		AccentColor = rgb(255, 214, 48),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Veined",
	},
	{
		Id = 8,
		GooberName = "VolcanoDragon",
		Rarity = "Secret",
		VisualKey = "VolcanoDragon",
		Weight = 0.05,
		BaseHP = 320000,
		IncubatorTime = 140,
		BaseCashPerSec = 1170000,
		Color = rgb(34, 26, 38),
		AccentColor = rgb(255, 250, 232),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Ringed",
	},
}

-- Zone 5 (Cosmic): 8 handcrafted cosmic meteors introducing the highest rarity: Eternal (CelestialDragon).
-- Spawn weights sum to 100.0%:
--   1. AstroSlime       (Rare,      55.0%)
--   2. StarFox          (Epic,      30.0%)
--   3. SolarLion        (Legendary, 13.5%)
--   4. NebulaOwl        (Mythic,     0.85%)
--   5. VoidShark        (Mythic,     0.5%)
--   6. GalaxyGolem      (Cosmic,     0.1%)
--   7. SupernovaPhoenix (Secret,     0.04%)
--   8. CelestialDragon  (Eternal,    0.01%)
local COSMIC_METEORS: { Meteor } = {
	{
		Id = 1,
		GooberName = "AstroSlime",
		Rarity = "Rare",
		VisualKey = "AstroSlime",
		Weight = 55.0,
		BaseHP = 72000,
		IncubatorTime = 36,
		BaseCashPerSec = 8750,
		Color = rgb(48, 168, 255),
		AccentColor = rgb(138, 238, 255),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Boulder",
	},
	{
		Id = 2,
		GooberName = "StarFox",
		Rarity = "Epic",
		VisualKey = "StarFox",
		Weight = 30.0,
		BaseHP = 155000,
		IncubatorTime = 48,
		BaseCashPerSec = 30000,
		Color = rgb(58, 36, 128),
		AccentColor = rgb(255, 88, 224),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Cluster",
	},
	{
		Id = 3,
		GooberName = "SolarLion",
		Rarity = "Legendary",
		VisualKey = "SolarLion",
		Weight = 13.5,
		BaseHP = 340000,
		IncubatorTime = 66,
		BaseCashPerSec = 125000,
		Color = rgb(255, 196, 42),
		AccentColor = rgb(255, 242, 118),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Spiky",
	},
	{
		Id = 4,
		GooberName = "NebulaOwl",
		Rarity = "Mythic",
		VisualKey = "NebulaOwl",
		Weight = 0.85,
		BaseHP = 780000,
		IncubatorTime = 98,
		BaseCashPerSec = 375000,
		Color = rgb(92, 42, 168),
		AccentColor = rgb(64, 238, 232),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Crystal",
	},
	{
		Id = 5,
		GooberName = "VoidShark",
		Rarity = "Mythic",
		VisualKey = "VoidShark",
		Weight = 0.5,
		BaseHP = 880000,
		IncubatorTime = 108,
		BaseCashPerSec = 450000,
		Color = rgb(24, 34, 86),
		AccentColor = rgb(72, 238, 255),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Veined",
	},
	{
		Id = 6,
		GooberName = "GalaxyGolem",
		Rarity = "Cosmic",
		VisualKey = "GalaxyGolem",
		Weight = 0.1,
		BaseHP = 1850000,
		IncubatorTime = 148,
		BaseCashPerSec = 1250000,
		Color = rgb(44, 26, 78),
		AccentColor = rgb(168, 72, 255),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Spiky",
	},
	{
		Id = 7,
		GooberName = "SupernovaPhoenix",
		Rarity = "Secret",
		VisualKey = "SupernovaPhoenix",
		Weight = 0.04,
		BaseHP = 4200000,
		IncubatorTime = 210,
		BaseCashPerSec = 4500000,
		Color = rgb(252, 252, 255),
		AccentColor = rgb(255, 236, 128),
		Material = M.SmoothPlastic,
		HasParticles = true,
		ShapeStyle = "Ringed",
	},
	{
		Id = 8,
		GooberName = "CelestialDragon",
		Rarity = "Eternal",
		VisualKey = "CelestialDragon",
		Weight = 0.01,
		BaseHP = 9500000,
		IncubatorTime = 320,
		BaseCashPerSec = 16250000,
		Color = rgb(88, 255, 240),
		AccentColor = rgb(255, 255, 255),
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
		MeteorsMin = 9,
		MeteorsMax = 12,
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
		MeteorsMin = 18,
		MeteorsMax = 22,
		Meteors = DESERT_METEORS,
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
		MeteorsMin = 18,
		MeteorsMax = 22,
		Meteors = FROST_METEORS,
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
		MeteorsMin = 18,
		MeteorsMax = 22,
		Meteors = VOLCANO_METEORS,
	},
	{
		Index = 5,
		Name = "Cosmic",
		SignText = "ZONE 5 - COSMIC",
		BannerText = "COSMIC 🌌",
		BannerColor = rgb(160, 245, 255),
		DecorStyle = "Void",
		FloorColor = rgb(56, 30, 102),
		FloorColorAlt = rgb(38, 22, 78),
		FloorMaterial = M.SmoothPlastic,
		CurbColor = rgb(74, 38, 134),
		CurbMaterial = M.SmoothPlastic,
		GateColor = rgb(92, 46, 158),
		AccentColor = rgb(120, 248, 255),
		AccentMaterial = M.Neon,
		MeteorsMin = 18,
		MeteorsMax = 22,
		Meteors = COSMIC_METEORS,
	},
}

-- Balanced HP scaling constants for 1..10,000 Size scale (easy to tweak)
-- Zones 1-2 stay fast & friendly for onboarding; Zones 3-5 ramp steeply for x8/x16+ Strength scaling.
local BASE_HP = 150
local ZONE_HP_MULT: { [number]: number } = {
	[1] = 1,
	[2] = 4, -- ~4.0x relative to Zone 1 (friendly onboarding)
	[3] = 160, -- ~4.6x harder than before (35 -> 160), tuned for x8-x16+ Strength
	[4] = 1400, -- 7.0x harder than before (200 -> 1400), tuned for x16-x32+ Strength
	[5] = 12000, -- 10.0x harder than before (1200 -> 12000), tuned for x32-x64 Strength
}
local RARITY_HP_MULT: { [Rarity]: number } = {
	Common = 1,
	Uncommon = 3,
	Rare = 8,
	Epic = 22,
	Legendary = 65,
	Mythic = 180,
	Cosmic = 450,
	Secret = 1100,
	Eternal = 2800,
}

-- Base incubation duration by rarity (seconds, before x30 Meteor Shower boost & Zone IncubationTimeMult).
-- With x30 boost in Zone 1: Common=1.5s, Uncommon=4s, Rare=10s, Epic=20s, Legendary=40s, Mythic=80s, Cosmic=140s, Secret=240s, Eternal=400s.
local INCUBATION_BASE_SECONDS: { [Rarity]: number } = {
	Common = 45,
	Uncommon = 120,
	Rare = 300,
	Epic = 600,
	Legendary = 1200,
	Mythic = 2400,
	Cosmic = 4200,
	Secret = 7200,
	Eternal = 12000,
}

local MeteorConfig = {
	DAY_DURATION = DAY_DURATION,
	SHOWER_DURATION = SHOWER_DURATION,
	MAX_INCUBATING_ORBS = MAX_INCUBATING_ORBS,
	MIN_SIZE = ZoneConfig.MIN_SIZE,
	MAX_SIZE = ZoneConfig.MAX_SIZE,
	Zones = Zones,
	RarityColors = RARITY_COLORS,
	RarityNeonColors = RARITY_NEON_COLORS,

	BASE_HP = BASE_HP,
	ZONE_HP_MULT = ZONE_HP_MULT,
	RARITY_HP_MULT = RARITY_HP_MULT,
	INCUBATION_BASE_SECONDS = INCUBATION_BASE_SECONDS,

	Tag = "Meteor",
	MeteorsPerZoneMin = 9,
	MeteorsPerZoneMax = 12,
	MinSpacing = 14, -- studs between meteors

	SizeMin = 0.65,
	SizeMax = 1.35,

	MineTick = 0.5,
	PromptRange = 14,
	StopMineRange = 18,

	NormalWalkSpeed = 24,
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

function MeteorConfig.GetRarityNeonColor(rarity: Rarity?): Color3
	if rarity and RARITY_NEON_COLORS[rarity] then
		return RARITY_NEON_COLORS[rarity]
	end
	return RARITY_NEON_COLORS.Common
end

-- Rolls an integer Size in 1..10,000 via the shared ZoneConfig.RollMeteorSize() weighted ranges.
function MeteorConfig.RollMeteorSize(): number
	return ZoneConfig.RollMeteorSize()
end

function MeteorConfig.RollSizeLevel(): number
	return ZoneConfig.RollMeteorSize()
end

-- Maps SizeLevel (1..10,000) to world meteor 3D scale (0.35x micro -> 1.0x at 2,500 -> 3.8x giant).
function MeteorConfig.GetVisualScale(sizeLevel: number): number
	return ZoneConfig.GetMeteorVisualScale(sizeLevel)
end

-- Calculates balanced meteor MaxHP from zone, rarity, and SizeLevel (1..10,000).
-- Normalized by (size / 10,000) so micro/small meteors are accessible early while giant 7,000..10,000 Kg meteors
-- require stronger pickaxes and higher Strength.
function MeteorConfig.CalculateHP(zoneIndex: number, rarity: Rarity, sizeLevel: number): number
	local zoneMult = ZONE_HP_MULT[zoneIndex] or 1
	local rarityMult = RARITY_HP_MULT[rarity] or 1
	local clampedSize = ZoneConfig.ClampSize(sizeLevel)
	local norm = clampedSize / ZoneConfig.MAX_SIZE
	local sizeHpMult = 0.6 + 220 * (norm ^ 1.85)
	return math.max(10, math.round(BASE_HP * zoneMult * rarityMult * sizeHpMult))
end

-- Calculates incubation duration in seconds from rarity and ZoneConfig.IncubationTimeMult.
function MeteorConfig.CalculateIncubationTime(zoneIndex: number, rarity: Rarity, _sizeLevel: number?): number
	local base = INCUBATION_BASE_SECONDS[rarity] or INCUBATION_BASE_SECONDS.Common
	local zoneMult = ZoneConfig.Get(zoneIndex).IncubationTimeMult
	return math.max(1, math.round(base * zoneMult))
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

-- Returns the exact horizontal mining zone radius (measured on the X/Z plane from the meteor's center)
-- that matches the red mining circle on the ground.
function MeteorConfig.GetMineZoneRadius(meteor: Model): number
	local body = meteor.PrimaryPart
	local halfExtent = if body then math.max(body.Size.X, body.Size.Z) * 0.5 else 1.3
	return MeteorConfig.StopMineRange + halfExtent
end

-- Horizontal (2D X/Z) distance from a world point to the meteor's center.
function MeteorConfig.HorizontalDistanceTo(meteor: Model, point: Vector3): number
	local body = meteor.PrimaryPart
	local center = if body then body.Position else meteor:GetPivot().Position
	return Vector2.new(point.X - center.X, point.Z - center.Z).Magnitude
end

-- True when `point` is inside the horizontal red mining circle around `meteor`.
function MeteorConfig.IsInsideMineZone(meteor: Model, point: Vector3): boolean
	return MeteorConfig.HorizontalDistanceTo(meteor, point) <= MeteorConfig.GetMineZoneRadius(meteor)
end

return MeteorConfig
