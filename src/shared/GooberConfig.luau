--!strict
-- Goober configuration, CashPerSec formula, number formatting, and candy 3D Goober model builders.
-- ZERO external rbxassetid:// assets — SmoothPlastic, Neon, PointLight, ParticleEmitter, and primitives only.
-- Convention: all Goober models face -Z (front face is on the -Z side).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))

export type GooberDef = {
	MeteorType: string,
	DisplayName: string,
	Rarity: MeteorConfig.Rarity,
	CashMult: number?, -- Per-Gobbler earnings multiplier (differentiates same-rarity Gobblers in a zone)
}

local GooberConfig = {}

local A = CFrame.Angles
local M = Enum.Material
local BLOCK = Enum.PartType.Block
local BALL = Enum.PartType.Ball
local CYL = Enum.PartType.Cylinder

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- ============================================================================
-- EARNINGS CONFIG (Server-authoritative CashPerSec)
-- ============================================================================

local BASE_CASH_BY_RARITY: { [MeteorConfig.Rarity]: number } = {
	Common = 3,
	Uncommon = 10,
	Rare = 35,
	Epic = 120,
	Legendary = 500,
	Mythic = 1500, -- 3x Legendary earnings
	Cosmic = 5000, -- ~3.33x Mythic earnings (massive prestige jump)
	Secret = 18000, -- 3.6x Cosmic earnings (flagship Secret jump)
	Eternal = 65000, -- ~3.61x Secret earnings (supreme Eternal flagship jump)
}

local ZONE_CASH_MULT: { [number]: number } = {
	[1] = 1,
	[2] = 4.2, -- ~4.5x-5x Zone 1 earnings when combined with Zone 2 WeightMult (1.2x)
	[3] = 16,
	[4] = 65,
	[5] = 250,
}

-- Handcrafted Zone 1..4 Goober definitions keyed by MeteorType (VisualKey / GooberName).
-- CashMult differentiates Gobblers of the same rarity within a zone (+20% to +25% per tier, while staying well below the next rarity).
local DEFINITIONS: { [string]: GooberDef } = {
	-- Zone 1 (Meadow)
	MossStone = { MeteorType = "MossStone", DisplayName = "Mossy Goober", Rarity = "Common", CashMult = 1.0 },
	RootClod = { MeteorType = "RootClod", DisplayName = "Rooty Goober", Rarity = "Common", CashMult = 1.25 },
	BarkCore = { MeteorType = "BarkCore", DisplayName = "Acorn Goober", Rarity = "Common", CashMult = 1.50 },
	BloomRock = { MeteorType = "BloomRock", DisplayName = "Blossom Goober", Rarity = "Uncommon", CashMult = 1.0 },
	HoneyRock = { MeteorType = "HoneyRock", DisplayName = "Honey Goober", Rarity = "Uncommon", CashMult = 1.20 },
	AquaCrystal = { MeteorType = "AquaCrystal", DisplayName = "Splash Goober", Rarity = "Rare", CashMult = 1.0 },
	AmethystGeode = { MeteorType = "AmethystGeode", DisplayName = "Amethyst Goober", Rarity = "Epic", CashMult = 1.0 },
	SolarRelic = { MeteorType = "SolarRelic", DisplayName = "Solar Goober", Rarity = "Legendary", CashMult = 1.0 },

	-- Zone 2 (Desert)
	SandyGobbler = { MeteorType = "SandyGobbler", DisplayName = "Sandy Gobbler", Rarity = "Common", CashMult = 1.0 },
	CactusGobbler = { MeteorType = "CactusGobbler", DisplayName = "Cactus Gobbler", Rarity = "Common", CashMult = 1.20 },
	ScorpionGobbler = { MeteorType = "ScorpionGobbler", DisplayName = "Scorpion Gobbler", Rarity = "Uncommon", CashMult = 1.0 },
	ScarabGobbler = { MeteorType = "ScarabGobbler", DisplayName = "Scarab Gobbler", Rarity = "Uncommon", CashMult = 1.20 },
	MummyGobbler = { MeteorType = "MummyGobbler", DisplayName = "Mummy Gobbler", Rarity = "Rare", CashMult = 1.0 },
	PharaohGobbler = { MeteorType = "PharaohGobbler", DisplayName = "Pharaoh Gobbler", Rarity = "Epic", CashMult = 1.0 },
	SolarSphinx = { MeteorType = "SolarSphinx", DisplayName = "Solar Sphinx", Rarity = "Legendary", CashMult = 1.0 },
	NebulaGobbler = { MeteorType = "NebulaGobbler", DisplayName = "Nebula Gobbler", Rarity = "Mythic", CashMult = 1.0 },

	-- Zone 3 (Frost)
	SnowyBunny = { MeteorType = "SnowyBunny", DisplayName = "Snowy Bunny", Rarity = "Common", CashMult = 1.0 },
	ArcticFox = { MeteorType = "ArcticFox", DisplayName = "Arctic Fox", Rarity = "Uncommon", CashMult = 1.0 },
	FrostPenguin = { MeteorType = "FrostPenguin", DisplayName = "Frost Penguin", Rarity = "Rare", CashMult = 1.0 },
	SnowmanYeti = { MeteorType = "SnowmanYeti", DisplayName = "Snowman Yeti", Rarity = "Epic", CashMult = 1.0 },
	IceWyrm = { MeteorType = "IceWyrm", DisplayName = "Ice Wyrm", Rarity = "Legendary", CashMult = 1.0 },
	GlacierYeti = { MeteorType = "GlacierYeti", DisplayName = "Glacier Yeti", Rarity = "Mythic", CashMult = 1.0 },
	FrostSpider = { MeteorType = "FrostSpider", DisplayName = "Frost Spider", Rarity = "Mythic", CashMult = 1.20 },
	FrostEmperor = { MeteorType = "FrostEmperor", DisplayName = "Frost Emperor", Rarity = "Cosmic", CashMult = 1.0 },

	-- Zone 4 (Volcano)
	LavaLizard = { MeteorType = "LavaLizard", DisplayName = "Lava Lizard", Rarity = "Rare", CashMult = 1.0 },
	CinderCrab = { MeteorType = "CinderCrab", DisplayName = "Cinder Crab", Rarity = "Rare", CashMult = 1.20 },
	ObsidianGolem = { MeteorType = "ObsidianGolem", DisplayName = "Obsidian Golem", Rarity = "Epic", CashMult = 1.0 },
	BlazeHound = { MeteorType = "BlazeHound", DisplayName = "Blaze Hound", Rarity = "Legendary", CashMult = 1.0 },
	EmberPhoenix = { MeteorType = "EmberPhoenix", DisplayName = "Ember Phoenix", Rarity = "Legendary", CashMult = 1.20 },
	MagmaBeetle = { MeteorType = "MagmaBeetle", DisplayName = "Magma Beetle", Rarity = "Mythic", CashMult = 1.0 },
	InfernoTiger = { MeteorType = "InfernoTiger", DisplayName = "Inferno Tiger", Rarity = "Mythic", CashMult = 1.20 },
	VolcanoDragon = { MeteorType = "VolcanoDragon", DisplayName = "Volcano Dragon", Rarity = "Secret", CashMult = 1.0 },

	-- Zone 5 (Cosmic)
	AstroSlime = { MeteorType = "AstroSlime", DisplayName = "Astro Slime", Rarity = "Rare", CashMult = 1.0 },
	StarFox = { MeteorType = "StarFox", DisplayName = "Star Fox", Rarity = "Epic", CashMult = 1.0 },
	SolarLion = { MeteorType = "SolarLion", DisplayName = "Solar Lion", Rarity = "Legendary", CashMult = 1.0 },
	NebulaOwl = { MeteorType = "NebulaOwl", DisplayName = "Nebula Owl", Rarity = "Mythic", CashMult = 1.0 },
	VoidShark = { MeteorType = "VoidShark", DisplayName = "Void Shark", Rarity = "Mythic", CashMult = 1.20 },
	GalaxyGolem = { MeteorType = "GalaxyGolem", DisplayName = "Galaxy Golem", Rarity = "Cosmic", CashMult = 1.0 },
	SupernovaPhoenix = { MeteorType = "SupernovaPhoenix", DisplayName = "Supernova Phoenix", Rarity = "Secret", CashMult = 1.0 },
	CelestialDragon = { MeteorType = "CelestialDragon", DisplayName = "Celestial Dragon", Rarity = "Eternal", CashMult = 1.0 },

	-- Exclusive Robux Shop: Magic Orb Gobblers (Princess / Fantasy theme, balanced around Zone 3 $/s)
	MagicFairy = { MeteorType = "MagicFairy", DisplayName = "Magic Fairy", Rarity = "Rare", CashMult = 1.0 },
	MagicPixie = { MeteorType = "MagicPixie", DisplayName = "Magic Pixie", Rarity = "Rare", CashMult = 1.35 },
	MagicUnicorn = { MeteorType = "MagicUnicorn", DisplayName = "Magic Unicorn", Rarity = "Epic", CashMult = 1.0 },
	MagicWizard = { MeteorType = "MagicWizard", DisplayName = "Magic Wizard", Rarity = "Epic", CashMult = 1.35 },
	MagicPrincess = { MeteorType = "MagicPrincess", DisplayName = "Magic Princess", Rarity = "Legendary", CashMult = 1.15 },
	MagicQueen = { MeteorType = "MagicQueen", DisplayName = "Magic Queen", Rarity = "Mythic", CashMult = 1.30 },

	-- Legacy Magic/Royal* aliases (backward compatibility)
	MagicJester = { MeteorType = "MagicFairy", DisplayName = "Magic Fairy", Rarity = "Rare", CashMult = 1.0 },
	MagicKnight = { MeteorType = "MagicPixie", DisplayName = "Magic Pixie", Rarity = "Rare", CashMult = 1.35 },
	MagicPaladin = { MeteorType = "MagicUnicorn", DisplayName = "Magic Unicorn", Rarity = "Epic", CashMult = 1.0 },
	MagicEmpress = { MeteorType = "MagicPrincess", DisplayName = "Magic Princess", Rarity = "Legendary", CashMult = 1.15 },
	MagicLion = { MeteorType = "MagicQueen", DisplayName = "Magic Queen", Rarity = "Mythic", CashMult = 1.30 },
	RoyalJester = { MeteorType = "MagicFairy", DisplayName = "Magic Fairy", Rarity = "Rare", CashMult = 1.0 },
	RoyalKnight = { MeteorType = "MagicPixie", DisplayName = "Magic Pixie", Rarity = "Rare", CashMult = 1.35 },
	RoyalPaladin = { MeteorType = "MagicUnicorn", DisplayName = "Magic Unicorn", Rarity = "Epic", CashMult = 1.0 },
	RoyalWizard = { MeteorType = "MagicWizard", DisplayName = "Magic Wizard", Rarity = "Epic", CashMult = 1.35 },
	RoyalEmpress = { MeteorType = "MagicPrincess", DisplayName = "Magic Princess", Rarity = "Legendary", CashMult = 1.15 },
	RoyalLion = { MeteorType = "MagicQueen", DisplayName = "Magic Queen", Rarity = "Mythic", CashMult = 1.30 },
}

-- Extra per-Gobbler multipliers for legacy/future zones not in DEFINITIONS (e.g. Zone 5 Void)
local EXTRA_CASH_MULT: { [string]: number } = {
	Nebulo = 1.20, -- 2nd Common in Zone 5 (Void)
}

GooberConfig.Definitions = DEFINITIONS
GooberConfig.BaseCashByRarity = BASE_CASH_BY_RARITY
GooberConfig.ZoneCashMult = ZONE_CASH_MULT

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp" }

function GooberConfig.FormatNumber(n: number): string
	local absN = math.abs(n)
	if absN < 1000 then
		return tostring(math.floor(n + 0.5))
	end
	local tier = math.min(math.floor(math.log10(absN) / 3), #SUFFIXES - 1)
	local scaled = n / (10 ^ (tier * 3))
	local text = string.format("%.1f", scaled):gsub("%.0$", "")
	return text .. SUFFIXES[tier + 1]
end

function GooberConfig.FormatCashPerSec(cashPerSec: number): string
	return "$" .. GooberConfig.FormatNumber(cashPerSec) .. "/s"
end

function GooberConfig.GetDisplayName(zoneIndex: number, meteorId: number, meteorType: string?): string
	if meteorType and DEFINITIONS[meteorType] then
		return DEFINITIONS[meteorType].DisplayName
	end
	local cfg = MeteorConfig.Get(zoneIndex, meteorId)
	if cfg then
		local key = cfg.VisualKey or cfg.GooberName
		if DEFINITIONS[key] then
			return DEFINITIONS[key].DisplayName
		end
		return cfg.GooberName .. " Goober"
	end
	return "Mystery Goober"
end

function GooberConfig.GetCashMultiplier(meteorType: string?): number
	if type(meteorType) == "string" then
		local def = DEFINITIONS[meteorType]
		if def and type(def.CashMult) == "number" then
			return def.CashMult
		end
		local extra = EXTRA_CASH_MULT[meteorType]
		if type(extra) == "number" then
			return extra
		end
	end
	return 1.0
end

-- Calculates CashPerSec normalized for 1..10,000 Size / WeightKg so Zone 1 economy stays balanced:
-- A 10,000 Kg Gobbler earns ~4.74x more than a 1,000 Kg Gobbler of the same rarity.
-- Optional meteorType applies per-Gobbler CashMult so same-rarity Gobblers in a zone have distinct earnings.
function GooberConfig.CalculateCashPerSec(
	zoneIndex: number,
	rarity: MeteorConfig.Rarity,
	sizeLevel: number,
	meteorType: string?
): number
	local base = BASE_CASH_BY_RARITY[rarity] or BASE_CASH_BY_RARITY.Common
	local zoneMult = ZONE_CASH_MULT[zoneIndex] or 1
	local typeMult = GooberConfig.GetCashMultiplier(meteorType)
	local weightKg = ZoneConfig.CalculateWeightKg(sizeLevel, zoneIndex)
	local weightMult = 0.65 + 7.35 * ((weightKg / ZoneConfig.MAX_SIZE) ^ 0.85)
	return math.max(1, math.round(base * zoneMult * typeMult * weightMult))
end

-- Maps SizeLevel (1..10,000) and ZoneIndex to WeightKg using ZoneConfig.WeightMult.
function GooberConfig.CalculateWeightKg(sizeLevel: number, zoneIndex: number?): number
	return ZoneConfig.CalculateWeightKg(sizeLevel, zoneIndex)
end

function GooberConfig.FormatWeightKg(weightKg: number): string
	return ZoneConfig.FormatWeightKg(weightKg)
end

function GooberConfig.FormatWeightCompact(weightKg: number): string
	return ZoneConfig.FormatWeightCompact(weightKg)
end

-- Server-authoritative sell value:
--   Goober: exactly 20 seconds of its CashPerSec (floor(cashPerSec * 20))
--   Core / Egg: x5 of estimated base CashPerSec (minimum $5)
function GooberConfig.CalculateSellPrice(
	itemKind: string,
	zoneIndex: number,
	rarity: MeteorConfig.Rarity,
	sizeLevel: number,
	cashPerSec: number?,
	meteorType: string?
): number
	if itemKind == "Goober" then
		local cps = cashPerSec or GooberConfig.CalculateCashPerSec(zoneIndex, rarity, sizeLevel, meteorType)
		return math.max(1, math.floor(cps * 20))
	end
	local estimatedCps = GooberConfig.CalculateCashPerSec(zoneIndex, rarity, sizeLevel, meteorType)
	return math.max(5, math.floor(estimatedCps * 5))
end

-- ============================================================================
-- PRIMITIVE HELPERS
-- ============================================================================

local function makePart(
	parent: Instance,
	shape: Enum.PartType,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number?,
	reflectance: number?
): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.Reflectance = reflectance or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeWedge(
	parent: Instance,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number?
): WedgePart
	local w = Instance.new("WedgePart")
	w.Size = size
	w.CFrame = cf
	w.Color = color
	w.Material = material
	w.Transparency = transparency or 0
	w.Anchored = true
	w.CanCollide = false
	w.CanQuery = false
	w.CanTouch = false
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Parent = parent
	return w
end

local function addLight(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Parent = parent
	return light
end

-- Subtle minimalist particle aura (delicate luminous sparkles drifting/falling softly around the Gobbler)
local function addMinimalistAura(
	parent: Instance,
	name: string,
	colorSeq: ColorSequence,
	rate: number,
	floatUp: boolean?
): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Color = colorSeq
	emitter.LightEmission = 0.9
	emitter.LightInfluence = 0
	emitter.Rate = math.clamp(rate, 6, 14)
	emitter.Lifetime = NumberRange.new(1.2, 2.0)
	emitter.Speed = NumberRange.new(0.35, 0.95)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 1.6
	emitter.Acceleration = if floatUp then Vector3.new(0, 0.45, 0) else Vector3.new(0, -0.55, 0)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.14),
		NumberSequenceKeypoint.new(0.65, 0.08),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85),
		NumberSequenceKeypoint.new(0.2, 0.2),
		NumberSequenceKeypoint.new(0.75, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Shape = Enum.ParticleEmitterShape.Sphere
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	emitter.Parent = parent
	return emitter
end

-- Adds cute kawaii eyes with white specular shine + soft cheeks + tiny smile on the -Z face
local function addCuteFace(
	model: Model,
	s: number,
	faceZ: number,
	eyeY: number,
	eyeSpacing: number,
	cheekColor: Color3?
)
	local eyeBlack = rgb(18, 20, 28)
	local shineWhite = rgb(255, 255, 255)
	local cheekCol = cheekColor or rgb(255, 145, 175)

	for _, side in { -1, 1 } do
		-- Glossy black eye
		makePart(
			model,
			BALL,
			Vector3.new(0.24 * s, 0.28 * s, 0.14 * s),
			CFrame.new(side * eyeSpacing * s, eyeY * s, faceZ * s),
			eyeBlack,
			M.SmoothPlastic,
			0,
			0.1
		)
		-- Main white sparkle dot (upper-left of each eye)
		makePart(
			model,
			BALL,
			Vector3.new(0.095 * s, 0.095 * s, 0.08 * s),
			CFrame.new((side * eyeSpacing - 0.05) * s, (eyeY + 0.065) * s, (faceZ - 0.055) * s),
			shineWhite,
			M.Neon
		)
		-- Tiny secondary twinkle dot
		makePart(
			model,
			BALL,
			Vector3.new(0.048 * s, 0.048 * s, 0.05 * s),
			CFrame.new((side * eyeSpacing + 0.045) * s, (eyeY - 0.045) * s, (faceZ - 0.055) * s),
			shineWhite,
			M.Neon
		)
		-- Rosy cheek
		makePart(
			model,
			BALL,
			Vector3.new(0.18 * s, 0.1 * s, 0.08 * s),
			CFrame.new(side * (eyeSpacing + 0.18) * s, (eyeY - 0.16) * s, (faceZ - 0.01) * s),
			cheekCol,
			M.SmoothPlastic,
			0.15
		)
	end

	-- Cute little curved smile dot/bar
	makePart(
		model,
		BALL,
		Vector3.new(0.18 * s, 0.075 * s, 0.08 * s),
		CFrame.new(0, (eyeY - 0.18) * s, (faceZ - 0.02) * s),
		rgb(45, 32, 38),
		M.SmoothPlastic
	)
end

-- Adds two stubby little Goober feet underneath the body
local function addLittleFeet(model: Model, s: number, footColor: Color3, footY: number, spacingX: number)
	for _, side in { -1, 1 } do
		makePart(
			model,
			BALL,
			Vector3.new(0.36 * s, 0.24 * s, 0.44 * s),
			CFrame.new(side * spacingX * s, footY * s, -0.06 * s),
			footColor,
			M.SmoothPlastic
		)
	end
end

-- ============================================================================
-- 8 HANDCRAFTED ZONE 1 GOOBER BUILDERS
-- ============================================================================

local gooberBuilders: { [string]: (Model, number, boolean) -> BasePart } = {}

-- 1. MossStone -> "Mossy Goober" (Common): rounded grey-green body, little feet, cute eyes, moss tuft on head
gooberBuilders.MossStone = function(model, s, _withEffects)
	local bodyCol = rgb(168, 184, 174)
	local bellyCol = rgb(206, 222, 208)
	local footCol = rgb(134, 148, 142)
	local mossMain = rgb(92, 224, 82)
	local mossBright = rgb(138, 250, 112)

	local body = makePart(model, BALL, Vector3.new(1.48 * s, 1.34 * s, 1.38 * s), CFrame.new(0, 0.05 * s, 0), bodyCol, M.SmoothPlastic)
	-- Soft lighter belly patch
	makePart(model, BALL, Vector3.new(0.86 * s, 0.66 * s, 0.36 * s), CFrame.new(0, -0.18 * s, -0.54 * s), bellyCol, M.SmoothPlastic)
	addLittleFeet(model, s, footCol, -0.56, 0.34)
	addCuteFace(model, s, -0.64, 0.12, 0.27, rgb(255, 160, 185))

	-- Lush candy moss tuft on top of head
	makePart(model, BALL, Vector3.new(0.78 * s, 0.36 * s, 0.72 * s), CFrame.new(0, 0.66 * s, 0.02 * s), mossMain, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.46 * s, 0.32 * s, 0.46 * s), CFrame.new(0.24 * s, 0.74 * s, -0.06 * s), mossBright, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.42 * s, 0.28 * s, 0.42 * s), CFrame.new(-0.24 * s, 0.7 * s, 0.08 * s), mossMain, M.SmoothPlastic)
	return body
end

-- 2. RootClod -> "Rooty Goober" (Common): warm earthy creature with a lively green sprout/leaf on top
gooberBuilders.RootClod = function(model, s, _withEffects)
	local earthMain = rgb(174, 124, 80)
	local earthLight = rgb(206, 158, 110)
	local earthDark = rgb(134, 88, 52)

	local body = makePart(model, BLOCK, Vector3.new(1.36 * s, 1.24 * s, 1.28 * s), CFrame.new(0, 0.04 * s, 0), earthMain, M.SmoothPlastic)
	-- Rounded blocky cheeks/belly
	makePart(model, BALL, Vector3.new(0.82 * s, 0.56 * s, 0.3 * s), CFrame.new(0, -0.22 * s, -0.54 * s), earthLight, M.SmoothPlastic)
	-- Cute little ear nubs
	makePart(model, BALL, Vector3.new(0.32 * s, 0.32 * s, 0.28 * s), CFrame.new(-0.62 * s, 0.46 * s, 0), earthDark, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.32 * s, 0.32 * s, 0.28 * s), CFrame.new(0.62 * s, 0.46 * s, 0), earthDark, M.SmoothPlastic)

	addLittleFeet(model, s, earthDark, -0.58, 0.34)
	addCuteFace(model, s, -0.64, 0.14, 0.28, rgb(255, 152, 132))

	-- Little green sprout & two cheerful leaves on top
	makePart(model, BLOCK, Vector3.new(0.14 * s, 0.42 * s, 0.14 * s), CFrame.new(0, 0.82 * s, 0) * A(0.06, 0, -0.05), rgb(74, 198, 68), M.SmoothPlastic)
	makePart(model, BLOCK, Vector3.new(0.46 * s, 0.11 * s, 0.28 * s), CFrame.new(0.24 * s, 1.02 * s, -0.02 * s) * A(0.12, 0.25, 0.38), rgb(104, 240, 88), M.SmoothPlastic)
	makePart(model, BLOCK, Vector3.new(0.4 * s, 0.11 * s, 0.24 * s), CFrame.new(-0.22 * s, 0.98 * s, 0.02 * s) * A(-0.1, -0.3, -0.4), rgb(146, 252, 114), M.SmoothPlastic)
	return body
end

-- 3. BarkCore -> "Acorn Goober" (Common): cute forest creature in a brown acorn cap
gooberBuilders.BarkCore = function(model, s, _withEffects)
	local bodyCol = rgb(108, 214, 102)
	local bellyCol = rgb(168, 244, 148)
	local capCol = rgb(132, 82, 46)
	local capRim = rgb(104, 62, 34)

	local body = makePart(model, BALL, Vector3.new(1.36 * s, 1.32 * s, 1.32 * s), CFrame.new(0, 0, 0), bodyCol, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.8 * s, 0.58 * s, 0.32 * s), CFrame.new(0, -0.22 * s, -0.52 * s), bellyCol, M.SmoothPlastic)
	addLittleFeet(model, s, capCol, -0.58, 0.32)
	addCuteFace(model, s, -0.62, 0.04, 0.26, rgb(255, 165, 165))

	-- Brown acorn cap + brim + tilted wooden stem
	makePart(model, BALL, Vector3.new(1.44 * s, 0.66 * s, 1.44 * s), CFrame.new(0, 0.52 * s, 0), capCol, M.SmoothPlastic)
	makePart(model, CYL, Vector3.new(0.18 * s, 1.48 * s, 1.48 * s), CFrame.new(0, 0.38 * s, 0) * A(0, 0, math.pi * 0.5), capRim, M.SmoothPlastic)
	makePart(model, BLOCK, Vector3.new(0.18 * s, 0.4 * s, 0.18 * s), CFrame.new(0.05 * s, 0.94 * s, 0) * A(0.14, 0.18, -0.2), capRim, M.SmoothPlastic)
	return body
end

-- 4. BloomRock -> "Blossom Goober" (Uncommon): light-green creature with a big colorful candy flower on its head
gooberBuilders.BloomRock = function(model, s, withEffects)
	local bodyCol = rgb(138, 238, 112)
	local bellyCol = rgb(198, 255, 168)
	local footCol = rgb(88, 194, 78)

	local body = makePart(model, BALL, Vector3.new(1.42 * s, 1.32 * s, 1.36 * s), CFrame.new(0, 0.02 * s, 0), bodyCol, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.84 * s, 0.6 * s, 0.34 * s), CFrame.new(0, -0.2 * s, -0.54 * s), bellyCol, M.SmoothPlastic)
	addLittleFeet(model, s, footCol, -0.58, 0.33)
	addCuteFace(model, s, -0.64, 0.1, 0.27, rgb(255, 130, 195))

	-- Big colorful candy flower on top of head
	local flowerBase = CFrame.new(0, 0.78 * s, -0.02 * s) * A(math.rad(-14), 0, math.rad(8))
	makePart(model, BLOCK, Vector3.new(0.14 * s, 0.26 * s, 0.14 * s), flowerBase * CFrame.new(0, -0.1 * s, 0), rgb(72, 198, 76), M.SmoothPlastic)
	makePart(model, BALL, Vector3.one * (0.34 * s), flowerBase * CFrame.new(0, 0.08 * s, 0), rgb(255, 230, 62), M.Neon)

	local petalColors = {
		rgb(255, 108, 196),
		rgb(255, 152, 212),
		rgb(112, 214, 255),
		rgb(255, 196, 82),
		rgb(255, 118, 178),
	}
	for i = 1, 5 do
		local ang = (i - 1) * (math.pi * 2 / 5)
		local pOff = Vector3.new(math.cos(ang) * 0.34 * s, 0.08 * s, math.sin(ang) * 0.34 * s)
		makePart(model, BALL, Vector3.new(0.36 * s, 0.18 * s, 0.36 * s), flowerBase * CFrame.new(pOff), petalColors[i], M.SmoothPlastic)
	end

	if withEffects then
		addLight(body, rgb(162, 255, 118), 7 * s, 0.85)
	end
	return body
end

-- 5. HoneyRock -> "Honey Goober" (Uncommon): glossy golden-honey blocky cube creature with warm glow
gooberBuilders.HoneyRock = function(model, s, withEffects)
	local honeyOuter = rgb(255, 176, 36)
	local honeyInner = rgb(255, 228, 92)
	local honeyDark = rgb(228, 134, 18)

	local body = makePart(model, BLOCK, Vector3.new(1.36 * s, 1.3 * s, 1.3 * s), CFrame.new(0, 0.04 * s, 0), honeyOuter, M.SmoothPlastic, 0.18, 0.18)
	-- Glowing neon honey heart inside
	makePart(model, BLOCK, Vector3.new(0.92 * s, 0.88 * s, 0.88 * s), CFrame.new(0, 0.04 * s, 0), honeyInner, M.Neon, 0.05)
	-- Glossy golden honey cap + cute dripping droplet on forehead
	makePart(model, BLOCK, Vector3.new(1.42 * s, 0.24 * s, 1.36 * s), CFrame.new(0, 0.64 * s, 0), rgb(255, 206, 54), M.SmoothPlastic, 0.08, 0.2)
	makePart(model, BALL, Vector3.new(0.24 * s, 0.34 * s, 0.18 * s), CFrame.new(0.32 * s, 0.44 * s, -0.64 * s), rgb(255, 214, 62), M.SmoothPlastic, 0.06, 0.2)
	makePart(model, BALL, Vector3.new(0.18 * s, 0.24 * s, 0.16 * s), CFrame.new(-0.4 * s, 0.48 * s, -0.63 * s), rgb(255, 198, 44), M.SmoothPlastic, 0.06, 0.2)

	addLittleFeet(model, s, honeyDark, -0.58, 0.34)
	addCuteFace(model, s, -0.66, 0.08, 0.28, rgb(255, 140, 72))

	if withEffects then
		addLight(body, rgb(255, 198, 56), 8.5 * s, 1.15)
	end
	return body
end

-- 6. AquaCrystal -> "Splash Goober" (Rare): neon sky-blue crystal creature with water-spike crown & bubbles
gooberBuilders.AquaCrystal = function(model, s, withEffects)
	local bodyCol = rgb(62, 208, 255)
	local brightCol = rgb(148, 246, 255)
	local deepCol = rgb(36, 152, 235)

	local body = makePart(model, BALL, Vector3.new(1.38 * s, 1.32 * s, 1.34 * s), CFrame.new(0, 0.04 * s, 0), bodyCol, M.SmoothPlastic, 0.12, 0.16)
	-- Glowing cyan core inside
	makePart(model, BALL, Vector3.new(0.92 * s, 0.88 * s, 0.88 * s), CFrame.new(0, 0.04 * s, 0), brightCol, M.Neon, 0.15)
	addLittleFeet(model, s, deepCol, -0.58, 0.33)
	addCuteFace(model, s, -0.65, 0.08, 0.27, rgb(158, 248, 255))

	-- Water-crystal crown of 5 spikes on top
	local crownSpecs = {
		{ Vector3.new(0, 0.86, -0.05), Vector3.new(0.28, 0.3, 0.56), A(math.rad(82), 0, 0), brightCol },
		{ Vector3.new(-0.34, 0.78, -0.02), Vector3.new(0.22, 0.24, 0.44), A(math.rad(72), 0, math.rad(28)), bodyCol },
		{ Vector3.new(0.34, 0.78, -0.02), Vector3.new(0.22, 0.24, 0.44), A(math.rad(72), 0, math.rad(-28)), bodyCol },
		{ Vector3.new(-0.22, 0.74, 0.28), Vector3.new(0.2, 0.22, 0.4), A(math.rad(106), 0, math.rad(18)), deepCol },
		{ Vector3.new(0.22, 0.74, 0.28), Vector3.new(0.2, 0.22, 0.4), A(math.rad(106), 0, math.rad(-18)), deepCol },
	}
	for _, spec in crownSpecs do
		makeWedge(model, spec[2] * s, CFrame.new(spec[1] * s) * spec[3], spec[4], M.Neon, 0.06)
	end

	if withEffects then
		addLight(body, rgb(68, 214, 255), 10 * s, 1.35)
		addMinimalistAura(
			body,
			"GooberBubbles",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(196, 252, 255)),
				ColorSequenceKeypoint.new(1, rgb(64, 196, 255)),
			}),
			7,
			true
		)
	end
	return body
end

-- 7. AmethystGeode -> "Amethyst Goober" (Epic): dark angular creature with glowing purple crystals & sparks
gooberBuilders.AmethystGeode = function(model, s, withEffects)
	local bodyDark = rgb(62, 46, 88)
	local bodyDeep = rgb(44, 32, 68)
	local crystalViolet = rgb(202, 74, 255)
	local crystalPink = rgb(255, 118, 232)

	local body = makePart(model, BLOCK, Vector3.new(1.38 * s, 1.28 * s, 1.32 * s), CFrame.new(0, 0.04 * s, 0), bodyDark, M.SmoothPlastic)
	-- Angular brow/ridge plate
	makePart(model, BLOCK, Vector3.new(1.44 * s, 0.3 * s, 1.38 * s), CFrame.new(0, 0.56 * s, 0.04 * s) * A(0.08, 0, 0), bodyDeep, M.SmoothPlastic)
	addLittleFeet(model, s, bodyDeep, -0.58, 0.34)
	addCuteFace(model, s, -0.67, 0.06, 0.28, rgb(225, 112, 255))

	-- Glowing purple crystal spikes on head and back
	local spikes = {
		{ Vector3.new(0, 0.88, 0.06), Vector3.new(0.28, 0.3, 0.64), A(math.rad(82), 0, 0), crystalViolet },
		{ Vector3.new(-0.38, 0.78, 0.14), Vector3.new(0.22, 0.24, 0.52), A(math.rad(72), 0, math.rad(32)), crystalPink },
		{ Vector3.new(0.38, 0.78, 0.14), Vector3.new(0.22, 0.24, 0.52), A(math.rad(72), 0, math.rad(-32)), crystalPink },
		{ Vector3.new(-0.24, 0.26, 0.74), Vector3.new(0.24, 0.26, 0.58), A(math.rad(155), math.rad(-18), 0), crystalViolet },
		{ Vector3.new(0.24, 0.26, 0.74), Vector3.new(0.24, 0.26, 0.58), A(math.rad(155), math.rad(18), 0), crystalViolet },
		{ Vector3.new(0, -0.1, 0.72), Vector3.new(0.22, 0.22, 0.46), A(math.rad(175), 0, 0), crystalPink },
	}
	for _, spec in spikes do
		makeWedge(model, spec[2] * s, CFrame.new(spec[1] * s) * spec[3], spec[4], M.Neon, 0.04)
	end

	if withEffects then
		addLight(body, rgb(198, 76, 255), 11 * s, 1.5)
		addMinimalistAura(
			body,
			"GooberAmethystSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 178, 255)),
				ColorSequenceKeypoint.new(0.5, rgb(202, 74, 255)),
				ColorSequenceKeypoint.new(1, rgb(134, 42, 238)),
			}),
			9,
			false
		)
	end
	return body
end

-- 8. SolarRelic -> "Solar Goober" (Legendary): radiant white-gold creature with levitating neon gold halo
gooberBuilders.SolarRelic = function(model, s, withEffects)
	local marbleWhite = rgb(252, 249, 240)
	local goldTrim = rgb(255, 206, 48)
	local neonGold = rgb(255, 234, 92)

	local body = makePart(model, BALL, Vector3.new(1.42 * s, 1.36 * s, 1.36 * s), CFrame.new(0, 0.04 * s, 0), marbleWhite, M.SmoothPlastic, 0, 0.08)
	-- Golden waist sash + little wing/fin accents
	makePart(model, CYL, Vector3.new(0.18 * s, 1.46 * s, 1.46 * s), CFrame.new(0, -0.18 * s, 0) * A(0, 0, math.pi * 0.5), goldTrim, M.SmoothPlastic, 0, 0.2)
	makeWedge(model, Vector3.new(0.16 * s, 0.36 * s, 0.44 * s), CFrame.new(-0.76 * s, 0.16 * s, 0.18 * s) * A(0.2, -0.5, 0.35), neonGold, M.Neon, 0.06)
	makeWedge(model, Vector3.new(0.16 * s, 0.36 * s, 0.44 * s), CFrame.new(0.76 * s, 0.16 * s, 0.18 * s) * A(0.2, 0.5, -0.35), neonGold, M.Neon, 0.06)

	addLittleFeet(model, s, goldTrim, -0.58, 0.34)
	addCuteFace(model, s, -0.66, 0.12, 0.27, rgb(255, 208, 112))

	-- Levitating neon gold halo above the head (8 crisp segments)
	local haloY = 1.04 * s
	local haloRadius = 0.54 * s
	local segCount = 8
	local segLen = (2 * math.pi * haloRadius / segCount) * 1.14
	for i = 0, segCount - 1 do
		local ang = i * (math.pi * 2 / segCount)
		local segCf = CFrame.new(math.cos(ang) * haloRadius, haloY, math.sin(ang) * haloRadius) * A(0, -ang, 0)
		makePart(model, BLOCK, Vector3.new(0.1 * s, 0.1 * s, segLen), segCf, neonGold, M.Neon, 0.04)
	end

	if withEffects then
		addLight(body, rgb(255, 218, 72), 13 * s, 1.7)
		addMinimalistAura(
			body,
			"GooberSolarSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 255, 224)),
				ColorSequenceKeypoint.new(0.5, rgb(255, 216, 56)),
				ColorSequenceKeypoint.new(1, rgb(255, 162, 28)),
			}),
			11,
			false
		)
	end
	return body
end

-- ============================================================================
-- 8 HANDCRAFTED ZONE 2 (DESERT) GOOBER BUILDERS
-- ============================================================================

-- Helper for glowing neon eyes (used by Mummy, Pharaoh, SolarSphinx, NebulaGobbler)
local function addGlowingEyesFace(
	model: Model,
	s: number,
	faceZ: number,
	eyeY: number,
	eyeSpacing: number,
	eyeGlowColor: Color3,
	pupilColor: Color3,
	cheekColor: Color3?,
	withSmile: boolean?
)
	for _, side in { -1, 1 } do
		-- Glowing neon eye orb
		makePart(
			model,
			BALL,
			Vector3.new(0.26 * s, 0.28 * s, 0.14 * s),
			CFrame.new(side * eyeSpacing * s, eyeY * s, faceZ * s),
			eyeGlowColor,
			M.Neon
		)
		-- Bright inner sparkle dot
		makePart(
			model,
			BALL,
			Vector3.new(0.11 * s, 0.11 * s, 0.08 * s),
			CFrame.new((side * eyeSpacing - 0.045) * s, (eyeY + 0.055) * s, (faceZ - 0.055) * s),
			pupilColor,
			M.Neon
		)
		if cheekColor then
			makePart(
				model,
				BALL,
				Vector3.new(0.17 * s, 0.095 * s, 0.08 * s),
				CFrame.new(side * (eyeSpacing + 0.18) * s, (eyeY - 0.15) * s, (faceZ - 0.01) * s),
				cheekColor,
				M.SmoothPlastic,
				0.15
			)
		end
	end
	if withSmile ~= false then
		makePart(
			model,
			BALL,
			Vector3.new(0.17 * s, 0.07 * s, 0.08 * s),
			CFrame.new(0, (eyeY - 0.18) * s, (faceZ - 0.02) * s),
			rgb(52, 36, 28),
			M.SmoothPlastic
		)
	end
end

-- 1. SandyGobbler -> "Sandy Gobbler" (Common): warm sandy body, small pebbles on head, cheerful eyes
gooberBuilders.SandyGobbler = function(model, s, _withEffects)
	local sandMain = rgb(242, 202, 128)
	local sandBelly = rgb(255, 232, 178)
	local sandDark = rgb(202, 158, 92)
	local pebbleA = rgb(214, 168, 98)
	local pebbleB = rgb(186, 142, 78)
	local pebbleC = rgb(252, 220, 150)

	local body = makePart(model, BALL, Vector3.new(1.46 * s, 1.34 * s, 1.38 * s), CFrame.new(0, 0.04 * s, 0), sandMain, M.SmoothPlastic)
	-- Soft cream-sand belly patch & warm dune cheek Band
	makePart(model, BALL, Vector3.new(0.86 * s, 0.64 * s, 0.34 * s), CFrame.new(0, -0.18 * s, -0.54 * s), sandBelly, M.SmoothPlastic)
	makePart(model, CYL, Vector3.new(0.16 * s, 1.44 * s, 1.42 * s), CFrame.new(0, -0.22 * s, 0) * A(0.08, 0, math.pi * 0.5), sandDark, M.SmoothPlastic)

	addLittleFeet(model, s, sandDark, -0.58, 0.34)
	addCuteFace(model, s, -0.65, 0.12, 0.27, rgb(255, 156, 124))

	-- Cluster of cute smooth desert pebbles on top of head
	makePart(model, BALL, Vector3.new(0.54 * s, 0.32 * s, 0.48 * s), CFrame.new(0.04 * s, 0.72 * s, 0.02 * s) * A(0.1, 0.3, -0.12), pebbleA, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.36 * s, 0.26 * s, 0.34 * s), CFrame.new(-0.28 * s, 0.68 * s, -0.06 * s) * A(-0.15, 0.5, 0.2), pebbleB, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.32 * s, 0.24 * s, 0.3 * s), CFrame.new(0.28 * s, 0.66 * s, 0.14 * s) * A(0.18, -0.4, -0.15), pebbleC, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.24 * s, 0.2 * s, 0.24 * s), CFrame.new(-0.08 * s, 0.82 * s, -0.12 * s), pebbleC, M.SmoothPlastic)
	return body
end

-- 2. CactusGobbler -> "Cactus Gobbler" (Common): juicy green with vertical stripes/ribs, tiny spines, and cute pink flower on head
gooberBuilders.CactusGobbler = function(model, s, _withEffects)
	local cactusGreen = rgb(72, 206, 86)
	local ribLight = rgb(128, 242, 116)
	local cactusDark = rgb(48, 158, 62)
	local spineCream = rgb(255, 246, 196)
	local petalPink = rgb(255, 106, 182)
	local petalLight = rgb(255, 148, 208)

	local body = makePart(model, BALL, Vector3.new(1.42 * s, 1.38 * s, 1.38 * s), CFrame.new(0, 0.05 * s, 0), cactusGreen, M.SmoothPlastic)
	addLittleFeet(model, s, cactusDark, -0.58, 0.33)
	addCuteFace(model, s, -0.66, 0.1, 0.27, rgb(255, 134, 188))

	-- Vertical pale-green cactus stripes / ribs around the body (avoiding the center face area)
	local ribAngles = { 38, 75, 115, 152, -152, -115, -75, -38 }
	for _, deg in ribAngles do
		local ang = math.rad(deg)
		local rPos = Vector3.new(math.sin(ang) * 0.62 * s, 0.06 * s, -math.cos(ang) * 0.62 * s)
		makePart(
			model,
			BALL,
			Vector3.new(0.18 * s, 1.16 * s, 0.24 * s),
			CFrame.new(rPos) * A(0, -ang, 0),
			ribLight,
			M.SmoothPlastic
		)
	end

	-- Cute little cactus side arms & tiny cream spines
	for _, side in { -1, 1 } do
		makePart(
			model,
			BALL,
			Vector3.new(0.32 * s, 0.44 * s, 0.32 * s),
			CFrame.new(side * 0.78 * s, 0.14 * s, 0.04 * s) * A(0, 0, -side * 0.35),
			cactusGreen,
			M.SmoothPlastic
		)
		-- Tiny spines on sides & upper shoulders
		makeWedge(
			model,
			Vector3.new(0.1 * s, 0.1 * s, 0.24 * s),
			CFrame.new(side * 0.72 * s, 0.46 * s, -0.18 * s) * A(0.2, -side * 1.2, 0),
			spineCream,
			M.SmoothPlastic
		)
		makeWedge(
			model,
			Vector3.new(0.1 * s, 0.1 * s, 0.24 * s),
			CFrame.new(side * 0.68 * s, -0.14 * s, 0.32 * s) * A(-0.2, -side * 2.1, 0),
			spineCream,
			M.SmoothPlastic
		)
	end

	-- Adorable pink desert blossom on the crown of the head
	local flowerBase = CFrame.new(0, 0.78 * s, 0) * A(math.rad(-8), 0, math.rad(6))
	makePart(model, BALL, Vector3.one * (0.3 * s), flowerBase * CFrame.new(0, 0.06 * s, 0), rgb(255, 232, 68), M.Neon)
	for i = 1, 6 do
		local ang = (i - 1) * (math.pi * 2 / 6)
		local col = if i % 2 == 0 then petalLight else petalPink
		local pOff = Vector3.new(math.cos(ang) * 0.3 * s, 0.04 * s, math.sin(ang) * 0.3 * s)
		makePart(model, BALL, Vector3.new(0.32 * s, 0.16 * s, 0.32 * s), flowerBase * CFrame.new(pOff), col, M.SmoothPlastic)
	end
	return body
end

-- 3. ScorpionGobbler -> "Scorpion Gobbler" (Uncommon): amber-orange body, small front pincers, curved tail with stinger over back (animated wag!)
gooberBuilders.ScorpionGobbler = function(model, s, withEffects)
	local amberMain = rgb(238, 128, 42)
	local amberBelly = rgb(255, 192, 96)
	local amberDark = rgb(186, 84, 24)
	local stingerNeon = rgb(255, 184, 48)

	local body = makePart(model, BALL, Vector3.new(1.42 * s, 1.28 * s, 1.42 * s), CFrame.new(0, 0.02 * s, 0), amberMain, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.84 * s, 0.56 * s, 0.34 * s), CFrame.new(0, -0.2 * s, -0.56 * s), amberBelly, M.SmoothPlastic)
	-- Segmented dorsal carapace ridge plate
	makePart(model, BALL, Vector3.new(1.06 * s, 0.38 * s, 0.96 * s), CFrame.new(0, 0.54 * s, 0.1 * s), amberDark, M.SmoothPlastic)

	addLittleFeet(model, s, amberDark, -0.58, 0.36)
	addCuteFace(model, s, -0.67, 0.1, 0.27, rgb(255, 168, 72))

	-- Cute little front pincers / claws on the -Z side
	for _, side in { -1, 1 } do
		local armCf = CFrame.new(side * 0.58 * s, -0.08 * s, -0.56 * s) * A(0.15, -side * 0.35, 0)
		makePart(model, BALL, Vector3.new(0.24 * s, 0.22 * s, 0.42 * s), armCf, amberDark, M.SmoothPlastic)
		local clawHub = armCf * CFrame.new(0, 0, -0.26 * s)
		makePart(model, BALL, Vector3.new(0.32 * s, 0.26 * s, 0.32 * s), clawHub, amberMain, M.SmoothPlastic)
		-- Inner and outer pincer tips
		makeWedge(model, Vector3.new(0.11 * s, 0.16 * s, 0.28 * s), clawHub * CFrame.new(-side * 0.08 * s, 0, -0.2 * s) * A(0, side * 0.25, 0), amberDark, M.SmoothPlastic)
		makeWedge(model, Vector3.new(0.11 * s, 0.16 * s, 0.28 * s), clawHub * CFrame.new(side * 0.09 * s, 0, -0.2 * s) * A(0, -side * 0.28, 0), amberMain, M.SmoothPlastic)
	end

	-- Characteristic curved scorpion tail arching up over the back (inside child Model "ScorpionTail" for 60 FPS tail wagging!)
	local tailModel = Instance.new("Model")
	tailModel.Name = "ScorpionTail"
	local tailBaseCf = CFrame.new(0, 0.18 * s, 0.62 * s)
	tailModel:SetAttribute("BaseLocalPos", tailBaseCf.Position)
	tailModel.Parent = model

	local tailPivot = makePart(tailModel, BALL, Vector3.one * (0.12 * s), tailBaseCf, amberDark, M.SmoothPlastic, 1)
	tailPivot.Name = "TailPivot"
	tailModel.PrimaryPart = tailPivot

	-- 4 curving tail segments arching up and forward over the head + glowing stinger tip
	local tailSegments = {
		{ Vector3.new(0, 0.18, 0.18), Vector3.new(0.42, 0.38, 0.42), amberDark },
		{ Vector3.new(0, 0.50, 0.28), Vector3.new(0.36, 0.40, 0.36), amberMain },
		{ Vector3.new(0, 0.84, 0.18), Vector3.new(0.32, 0.38, 0.32), amberDark },
		{ Vector3.new(0, 1.06, -0.06), Vector3.new(0.30, 0.32, 0.34), amberMain },
	}
	for _, seg in tailSegments do
		makePart(tailModel, BALL, seg[2] * s, tailBaseCf * CFrame.new(seg[1] * s), seg[3], M.SmoothPlastic)
	end
	-- Stinger bulb & sharp glowing neon stinger barb pointing forward (-Z)
	makePart(tailModel, BALL, Vector3.new(0.34 * s, 0.34 * s, 0.38 * s), tailBaseCf * CFrame.new(0, 1.12 * s, -0.32 * s), amberDark, M.SmoothPlastic)
	makeWedge(
		tailModel,
		Vector3.new(0.18 * s, 0.24 * s, 0.44 * s),
		tailBaseCf * CFrame.new(0, 1.02 * s, -0.58 * s) * A(math.rad(-25), 0, 0),
		stingerNeon,
		M.Neon
	)

	if withEffects then
		addLight(body, rgb(255, 158, 44), 7.5 * s, 0.95)
	end
	return body
end

-- 4. ScarabGobbler -> "Scarab Gobbler" (Uncommon): glossy turquoise-emerald shell with golden edges and small golden horns
gooberBuilders.ScarabGobbler = function(model, s, withEffects)
	local emeraldMain = rgb(28, 212, 186)
	local emeraldBright = rgb(72, 248, 218)
	local emeraldDeep = rgb(16, 148, 134)
	local goldTrim = rgb(255, 206, 52)
	local goldNeon = rgb(255, 232, 96)

	local body = makePart(model, BALL, Vector3.new(1.42 * s, 1.28 * s, 1.44 * s), CFrame.new(0, 0.02 * s, 0), emeraldMain, M.SmoothPlastic, 0, 0.24)
	-- Glossy split wing-carapace on back + golden center seam & golden rim belt
	for _, side in { -1, 1 } do
		makePart(
			model,
			BALL,
			Vector3.new(0.68 * s, 1.12 * s, 1.24 * s),
			CFrame.new(side * 0.32 * s, 0.14 * s, 0.12 * s) * A(-0.15, 0, -side * 0.18),
			emeraldBright,
			M.SmoothPlastic,
			0.06,
			0.28
		)
	end
	-- Golden center dorsal ridge & waist rim
	makePart(model, BLOCK, Vector3.new(0.14 * s, 0.86 * s, 1.18 * s), CFrame.new(0, 0.28 * s, 0.18 * s) * A(-0.16, 0, 0), goldTrim, M.SmoothPlastic, 0, 0.25)
	makePart(model, CYL, Vector3.new(0.16 * s, 1.48 * s, 1.48 * s), CFrame.new(0, -0.14 * s, 0.02 * s) * A(0.08, 0, math.pi * 0.5), goldTrim, M.SmoothPlastic, 0, 0.25)

	addLittleFeet(model, s, goldTrim, -0.58, 0.34)
	addCuteFace(model, s, -0.68, 0.08, 0.27, goldNeon)

	-- Small curved golden scarab horns + central neon emerald gem on forehead
	makePart(model, BALL, Vector3.new(0.26 * s, 0.26 * s, 0.18 * s), CFrame.new(0, 0.48 * s, -0.58 * s), goldNeon, M.Neon)
	for _, side in { -1, 1 } do
		makeWedge(
			model,
			Vector3.new(0.18 * s, 0.22 * s, 0.46 * s),
			CFrame.new(side * 0.32 * s, 0.74 * s, -0.24 * s) * A(math.rad(68), 0, -side * math.rad(24)),
			goldTrim,
			M.SmoothPlastic
		)
		makeWedge(
			model,
			Vector3.new(0.12 * s, 0.14 * s, 0.26 * s),
			CFrame.new(side * 0.24 * s, 0.92 * s, -0.28 * s) * A(math.rad(42), 0, side * math.rad(18)),
			goldNeon,
			M.Neon
		)
	end
	makePart(model, BALL, Vector3.new(0.76 * s, 0.52 * s, 0.3 * s), CFrame.new(0, -0.22 * s, -0.54 * s), emeraldDeep, M.SmoothPlastic)

	if withEffects then
		addLight(body, rgb(56, 238, 208), 8.5 * s, 1.1)
	end
	return body
end

-- 5. MummyGobbler -> "Mummy Gobbler" (Rare): cream-white bandage strips around body, dark eye slit with glowing neon-blue eyes
gooberBuilders.MummyGobbler = function(model, s, withEffects)
	local bandageMain = rgb(245, 238, 218)
	local bandageWarm = rgb(224, 214, 188)
	local bandageLight = rgb(254, 250, 238)
	local shadowDark = rgb(24, 22, 36)
	local eyeCyan = rgb(62, 236, 255)
	local eyeWhite = rgb(224, 252, 255)

	local body = makePart(model, BALL, Vector3.new(1.4 * s, 1.34 * s, 1.36 * s), CFrame.new(0, 0.04 * s, 0), bandageMain, M.SmoothPlastic)
	addLittleFeet(model, s, bandageWarm, -0.58, 0.33)

	-- Dark recessed horizontal slit across the front face (-Z)
	makePart(
		model,
		BLOCK,
		Vector3.new(0.98 * s, 0.34 * s, 0.24 * s),
		CFrame.new(0, 0.14 * s, -0.58 * s),
		shadowDark,
		M.SmoothPlastic
	)
	-- Glowing neon-cyan eyes inside the dark bandage slit
	addGlowingEyesFace(model, s, -0.67, 0.14, 0.26, eyeCyan, eyeWhite, nil, false)

	-- Criss-crossing cream-white linen bandage wraps around the body and head
	local wraps = {
		{ CFrame.new(0, 0.46 * s, 0) * A(0.14, 0.1, math.pi * 0.5 + 0.12), Vector3.new(0.22, 1.44, 1.42), bandageLight },
		{ CFrame.new(0, 0.32 * s, -0.02 * s) * A(-0.18, 0.25, math.pi * 0.5 - 0.16), Vector3.new(0.18, 1.46, 1.44), bandageWarm },
		{ CFrame.new(0, -0.08 * s, 0) * A(0.12, -0.2, math.pi * 0.5 + 0.18), Vector3.new(0.24, 1.46, 1.44), bandageLight },
		{ CFrame.new(0, -0.28 * s, 0) * A(-0.1, 0.15, math.pi * 0.5 - 0.14), Vector3.new(0.2, 1.42, 1.4), bandageWarm },
		{ CFrame.new(0, 0.62 * s, 0.04 * s) * A(0.22, 0.4, math.pi * 0.5 + 0.08), Vector3.new(0.18, 1.24, 1.24), bandageMain },
	}
	for _, w in wraps do
		makePart(model, CYL, w[2] * s, w[1], w[3], M.SmoothPlastic)
	end

	-- Cute loose trailing bandage tail strip on the back of the head
	makePart(
		model,
		BLOCK,
		Vector3.new(0.26 * s, 0.52 * s, 0.08 * s),
		CFrame.new(0.18 * s, 0.36 * s, 0.72 * s) * A(0.32, 0.18, -0.22),
		bandageLight,
		M.SmoothPlastic
	)
	makePart(
		model,
		BLOCK,
		Vector3.new(0.22 * s, 0.38 * s, 0.08 * s),
		CFrame.new(-0.12 * s, 0.24 * s, 0.72 * s) * A(0.24, -0.15, 0.18),
		bandageWarm,
		M.SmoothPlastic
	)

	if withEffects then
		addLight(body, eyeCyan, 9.5 * s, 1.25)
		addMinimalistAura(
			body,
			"GooberMummyMotes",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(210, 252, 255)),
				ColorSequenceKeypoint.new(1, eyeCyan),
			}),
			7,
			true
		)
	end
	return body
end

-- 6. PharaohGobbler -> "Pharaoh Gobbler" (Epic): gold & navy striped Nemes headdress, golden collar, glowing golden eyes, floating gold sparks
gooberBuilders.PharaohGobbler = function(model, s, withEffects)
	local royalBody = rgb(228, 178, 84)
	local royalGold = rgb(255, 206, 46)
	local neonGold = rgb(255, 236, 96)
	local nemesNavy = rgb(28, 52, 138)
	local turquoiseGem = rgb(42, 224, 204)

	local body = makePart(model, BALL, Vector3.new(1.38 * s, 1.32 * s, 1.34 * s), CFrame.new(0, 0.02 * s, 0), royalBody, M.SmoothPlastic)
	addLittleFeet(model, s, royalGold, -0.58, 0.34)
	addGlowingEyesFace(model, s, -0.66, 0.08, 0.27, neonGold, rgb(255, 255, 235), rgb(255, 180, 76), true)

	-- Ornate golden pharaoh collar (usekh) with turquoise & lapis gem inlays
	makePart(model, CYL, Vector3.new(0.22 * s, 1.48 * s, 1.48 * s), CFrame.new(0, -0.18 * s, 0) * A(0.14, 0, math.pi * 0.5), royalGold, M.SmoothPlastic, 0, 0.24)
	makePart(model, CYL, Vector3.new(0.12 * s, 1.52 * s, 1.52 * s), CFrame.new(0, -0.18 * s, 0) * A(0.14, 0, math.pi * 0.5), turquoiseGem, M.Neon)

	-- Gold-and-navy striped Nemes headdress framing top and sides of the head
	makePart(model, BALL, Vector3.new(1.56 * s, 0.78 * s, 1.46 * s), CFrame.new(0, 0.48 * s, 0.06 * s), nemesNavy, M.SmoothPlastic)
	-- Gold headband diadem across the brow
	makePart(model, BLOCK, Vector3.new(1.36 * s, 0.18 * s, 0.28 * s), CFrame.new(0, 0.42 * s, -0.54 * s), royalGold, M.SmoothPlastic, 0, 0.25)
	-- Golden striping ribs across the Nemes dome
	for _, xOff in { -0.46, -0.16, 0.16, 0.46 } do
		makePart(
			model,
			BLOCK,
			Vector3.new(0.14 * s, 0.72 * s, 1.38 * s),
			CFrame.new(xOff * s, 0.52 * s, 0.08 * s),
			royalGold,
			M.SmoothPlastic,
			0,
			0.2
		)
	end
	-- Side lappets (striped gold & navy flaps hanging down both sides of the face)
	for _, side in { -1, 1 } do
		for tier = 0, 3 do
			local col = if tier % 2 == 0 then royalGold else nemesNavy
			makePart(
				model,
				BLOCK,
				Vector3.new(0.28 * s, 0.22 * s, 0.42 * s),
				CFrame.new(side * 0.72 * s, (0.34 - tier * 0.2) * s, -0.18 * s) * A(0, 0, -side * 0.08),
				col,
				M.SmoothPlastic
			)
		end
	end
	-- Royal golden cobra (Uraeus) emblem on the center of the brow
	makePart(model, BALL, Vector3.new(0.22 * s, 0.34 * s, 0.22 * s), CFrame.new(0, 0.62 * s, -0.64 * s) * A(-0.2, 0, 0), neonGold, M.Neon)
	makePart(model, BALL, Vector3.new(0.14 * s, 0.14 * s, 0.16 * s), CFrame.new(0, 0.76 * s, -0.72 * s), turquoiseGem, M.Neon)

	if withEffects then
		addLight(body, rgb(255, 212, 58), 11 * s, 1.45)
		addMinimalistAura(
			body,
			"GooberPharaohSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 250, 195)),
				ColorSequenceKeypoint.new(0.6, royalGold),
				ColorSequenceKeypoint.new(1, turquoiseGem),
			}),
			9,
			false
		)
	end
	return body
end

-- 7. SolarSphinx -> "Solar Sphinx" (Legendary): regal gold-fire body, blazing neon eyes, rotating neon sun halo with rays behind back + warm sparks
gooberBuilders.SolarSphinx = function(model, s, withEffects)
	local solarGold = rgb(255, 198, 52)
	local solarFire = rgb(255, 118, 28)
	local solarBright = rgb(255, 240, 112)
	local solarWhite = rgb(255, 252, 224)

	local body = makePart(model, BALL, Vector3.new(1.44 * s, 1.36 * s, 1.38 * s), CFrame.new(0, 0.04 * s, 0), solarGold, M.SmoothPlastic, 0, 0.18)
	-- Fiery solar mane / collar around chest and shoulders
	makePart(model, BALL, Vector3.new(1.54 * s, 0.56 * s, 1.44 * s), CFrame.new(0, -0.14 * s, -0.04 * s), solarFire, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.84 * s, 0.62 * s, 0.36 * s), CFrame.new(0, -0.18 * s, -0.56 * s), solarBright, M.Neon, 0.08)

	addLittleFeet(model, s, solarFire, -0.58, 0.35)
	addGlowingEyesFace(model, s, -0.67, 0.12, 0.27, solarBright, solarWhite, solarFire, true)

	-- Royal sphinx wing-ears & blazing solar diamond crest on forehead
	makePart(model, BLOCK, Vector3.new(0.28 * s, 0.28 * s, 0.2 * s), CFrame.new(0, 0.52 * s, -0.62 * s) * A(0, 0, math.rad(45)), solarBright, M.Neon)
	for _, side in { -1, 1 } do
		makeWedge(
			model,
			Vector3.new(0.22 * s, 0.52 * s, 0.44 * s),
			CFrame.new(side * 0.64 * s, 0.56 * s, -0.06 * s) * A(0.15, -side * 0.25, -side * 0.38),
			solarGold,
			M.SmoothPlastic,
			0
		)
		makeWedge(
			model,
			Vector3.new(0.14 * s, 0.38 * s, 0.32 * s),
			CFrame.new(side * 0.72 * s, 0.58 * s, -0.08 * s) * A(0.15, -side * 0.25, -side * 0.38),
			solarBright,
			M.Neon,
			0.05
		)
	end

	-- Rotating neon Sun Halo with 8 radiant rays behind the back (child Model "SolarHalo" animated at 60 FPS!)
	-- Kept safely above Y = -0.64*s so GetBoundingBox bottom stays flush with the feet (-0.70*s).
	local haloModel = Instance.new("Model")
	haloModel.Name = "SolarHalo"
	local haloCenterPos = Vector3.new(0, 0.28 * s, 0.78 * s)
	local haloCenterCf = CFrame.new(haloCenterPos)
	haloModel:SetAttribute("BaseLocalPos", haloCenterPos)
	haloModel:SetAttribute("SpinSpeed", 1.35)
	haloModel.Parent = model

	local haloPivot = makePart(haloModel, BALL, Vector3.one * (0.28 * s), haloCenterCf, solarBright, M.Neon)
	haloPivot.Name = "HaloPivot"
	haloModel.PrimaryPart = haloPivot

	local haloRadius = 0.54 * s
	local rayCount = 8
	local segLen = (2 * math.pi * haloRadius / rayCount) * 1.12
	for i = 0, rayCount - 1 do
		local ang = i * (math.pi * 2 / rayCount)
		local c = math.cos(ang)
		local sn = math.sin(ang)
		-- Halo ring segment in XY plane behind back
		local segCf = haloCenterCf * CFrame.new(c * haloRadius, sn * haloRadius, 0) * A(0, 0, ang)
		makePart(haloModel, BLOCK, Vector3.new(0.11 * s, segLen, 0.11 * s), segCf, solarBright, M.Neon, 0.04)

		-- Outward sun-ray spike
		local rayColor = if i % 2 == 0 then solarBright else solarFire
		local rayDist = haloRadius + 0.18 * s
		local rayCf = haloCenterCf * CFrame.new(c * rayDist, sn * rayDist, 0) * A(0, 0, ang - math.pi * 0.5) * A(math.rad(-90), 0, 0)
		makeWedge(haloModel, Vector3.new(0.12 * s, 0.22 * s, 0.3 * s), rayCf, rayColor, M.Neon, 0.04)
	end

	if withEffects then
		addLight(body, rgb(255, 204, 58), 14 * s, 1.8)
		addMinimalistAura(
			body,
			"GooberSolarSphinxSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, solarWhite),
				ColorSequenceKeypoint.new(0.45, solarBright),
				ColorSequenceKeypoint.new(1, solarFire),
			}),
			11,
			false
		)
	end
	return body
end

-- 8. NebulaGobbler -> "Nebula Gobbler" (COSMIC): deep galactic purple (#5B17B8) with neon purple/pink core (#D95CFF),
-- glowing white/cyan eyes, TWO tilted 3D neon planetary rings rotating around body, levitating crystal moons, stardust aura & purple PointLight
gooberBuilders.NebulaGobbler = function(model, s, withEffects)
	local galaxyDeep = Color3.fromHex("#5B17B8")
	local coreNeon = Color3.fromHex("#D95CFF")
	local cosmicNeon = Color3.fromHex("#D46BFF")
	local pinkNeon = rgb(255, 108, 236)
	local cyanStar = rgb(96, 244, 255)
	local pureWhite = rgb(248, 252, 255)

	-- Semi-translucent deep galactic outer body revealing the glowing neon-purple & pink core inside
	local body = makePart(model, BALL, Vector3.new(1.44 * s, 1.36 * s, 1.4 * s), CFrame.new(0, 0.04 * s, 0), galaxyDeep, M.SmoothPlastic, 0.14, 0.18)
	makePart(model, BALL, Vector3.new(0.98 * s, 0.92 * s, 0.94 * s), CFrame.new(0, 0.04 * s, 0), coreNeon, M.Neon, 0.06)
	makePart(model, BALL, Vector3.new(0.58 * s, 0.54 * s, 0.56 * s), CFrame.new(0, 0.06 * s, 0), pureWhite, M.Neon, 0.15)

	addLittleFeet(model, s, rgb(68, 18, 142), -0.58, 0.34)
	addGlowingEyesFace(model, s, -0.68, 0.12, 0.27, cyanStar, pureWhite, pinkNeon, true)

	-- Galactic star crown crest on forehead
	makePart(model, BLOCK, Vector3.new(0.28 * s, 0.28 * s, 0.18 * s), CFrame.new(0, 0.54 * s, -0.62 * s) * A(0, 0, math.rad(45)), cyanStar, M.Neon)
	makeWedge(model, Vector3.new(0.22 * s, 0.24 * s, 0.52 * s), CFrame.new(0, 0.88 * s, 0.02 * s) * A(math.rad(84), 0, 0), coreNeon, M.Neon, 0.04)
	makeWedge(model, Vector3.new(0.18 * s, 0.2 * s, 0.42 * s), CFrame.new(-0.34 * s, 0.78 * s, 0.06 * s) * A(math.rad(72), 0, math.rad(28)), cyanStar, M.Neon, 0.06)
	makeWedge(model, Vector3.new(0.18 * s, 0.2 * s, 0.42 * s), CFrame.new(0.34 * s, 0.78 * s, 0.06 * s) * A(math.rad(72), 0, math.rad(-28)), pinkNeon, M.Neon, 0.06)

	-- TWO 3D neon planetary rings tilted at different angles around the body (animated at 60 FPS on client!)
	-- Centered at Y = 0.14*s so their lowest tilted points stay well above the feet bottom (-0.70*s).
	local ringCenterPos = Vector3.new(0, 0.14 * s, 0)
	local ringSpecs = {
		{ name = "PlanetRing_1", radius = 0.98 * s, thick = 0.085 * s, tiltX = 20, tiltZ = -18, speed = 1.45, color = cosmicNeon },
		{ name = "PlanetRing_2", radius = 1.12 * s, thick = 0.075 * s, tiltX = -18, tiltZ = 22, speed = -1.08, color = pinkNeon },
	}
	for _, rSpec in ringSpecs do
		local ringModel = Instance.new("Model")
		ringModel.Name = rSpec.name
		ringModel:SetAttribute("BaseLocalPos", ringCenterPos)
		ringModel:SetAttribute("TiltX", math.rad(rSpec.tiltX))
		ringModel:SetAttribute("TiltZ", math.rad(rSpec.tiltZ))
		ringModel:SetAttribute("RingSpeed", rSpec.speed)
		ringModel.Parent = model

		local pivot = makePart(ringModel, BLOCK, Vector3.one * (0.08 * s), CFrame.new(ringCenterPos), rSpec.color, M.Neon, 1)
		pivot.Name = "RingPivot"
		ringModel.PrimaryPart = pivot

		local segCount = 10
		local segLen = (2 * math.pi * rSpec.radius / segCount) * 1.12
		for i = 0, segCount - 1 do
			local ang = i * (math.pi * 2 / segCount)
			local localCf = CFrame.new(ringCenterPos)
				* CFrame.new(math.cos(ang) * rSpec.radius, 0, math.sin(ang) * rSpec.radius)
				* A(0, -ang, 0)
			makePart(ringModel, BLOCK, Vector3.new(rSpec.thick, rSpec.thick, segLen), localCf, rSpec.color, M.Neon, 0.05)
		end
		ringModel:PivotTo(CFrame.new(ringCenterPos) * A(math.rad(rSpec.tiltX), 0, math.rad(rSpec.tiltZ)))
	end

	-- 3 levitating crystal moons orbiting & gently bobbing around NebulaGobbler
	local moonColors = { cyanStar, pinkNeon, cosmicNeon }
	for i = 1, 3 do
		local baseAng = (i - 1) * (math.pi * 2 / 3)
		local orbitRad = (1.16 + (i % 2) * 0.14) * s
		local baseH = (0.28 + (i - 2) * 0.18) * s
		local moonPos = Vector3.new(math.cos(baseAng) * orbitRad, baseH, math.sin(baseAng) * orbitRad)
		local moon = makePart(
			model,
			BLOCK,
			Vector3.new(0.22 * s, 0.34 * s, 0.22 * s),
			CFrame.new(moonPos) * A(0.45, baseAng, 0.45),
			moonColors[i],
			M.Neon,
			0.04
		)
		moon.Name = "CosmicMoon_" .. tostring(i)
		moon:SetAttribute("OrbitRadius", orbitRad)
		moon:SetAttribute("OrbitSpeed", 1.35 + i * 0.18)
		moon:SetAttribute("OrbitAngle", baseAng)
		moon:SetAttribute("OrbitHeight", baseH)
		moon:SetAttribute("OrbitBob", 0.16 * s)
	end

	if withEffects then
		addLight(body, cosmicNeon, 15 * s, 1.85)
		addMinimalistAura(
			body,
			"GooberNebulaStardust",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, pureWhite),
				ColorSequenceKeypoint.new(0.35, cyanStar),
				ColorSequenceKeypoint.new(0.7, coreNeon),
				ColorSequenceKeypoint.new(1, Color3.fromHex("#A83BFF")),
			}),
			13,
			false
		)
	end
	return body
end

-- ============================================================================
-- 8 HANDCRAFTED ZONE 3 (FROST) GOOBER BUILDERS
-- ============================================================================

-- 1. SnowyBunny (Common): cute arctic bunny with frosty blue stripes, tall twitching ears, fluffy puff tail, rosy cheeks & big shiny eyes
gooberBuilders.SnowyBunny = function(model, s, _withEffects)
	local furWhite = rgb(246, 250, 255)
	local furIce = rgb(196, 226, 252)
	local stripeBlue = rgb(134, 194, 245)
	local innerPink = rgb(255, 168, 202)
	local pawFrost = rgb(214, 234, 252)

	model:SetAttribute("AnimStyle", "Hop")

	-- Plump arctic bunny body & cozy ice-blue back stripes
	local body = makePart(model, BALL, Vector3.new(1.36 * s, 1.28 * s, 1.42 * s), CFrame.new(0, 0.02 * s, 0), furWhite, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.84 * s, 0.62 * s, 0.34 * s), CFrame.new(0, -0.18 * s, -0.56 * s), furIce, M.SmoothPlastic)
	-- Cute frosty-blue saddle stripes across the back
	makePart(model, CYL, Vector3.new(0.18 * s, 1.38 * s, 1.32 * s), CFrame.new(0, 0.14 * s, 0.18 * s) * A(0.25, 0, math.pi * 0.5), stripeBlue, M.SmoothPlastic)
	makePart(model, CYL, Vector3.new(0.14 * s, 1.32 * s, 1.26 * s), CFrame.new(0, -0.06 * s, 0.24 * s) * A(0.25, 0, math.pi * 0.5), furIce, M.SmoothPlastic)

	-- Springy hind feet & tiny front paws
	for _, side in { -1, 1 } do
		makePart(model, BALL, Vector3.new(0.36 * s, 0.24 * s, 0.58 * s), CFrame.new(side * 0.36 * s, -0.56 * s, -0.08 * s), pawFrost, M.SmoothPlastic)
		makePart(model, BALL, Vector3.new(0.22 * s, 0.2 * s, 0.26 * s), CFrame.new(side * 0.32 * s, -0.34 * s, -0.58 * s), furWhite, M.SmoothPlastic)
	end

	-- Cute kawaii face + tiny pink bunny nose
	addCuteFace(model, s, -0.66, 0.12, 0.27, innerPink)
	makePart(model, BALL, Vector3.new(0.14 * s, 0.1 * s, 0.1 * s), CFrame.new(0, 0.02 * s, -0.71 * s), innerPink, M.SmoothPlastic)

	-- Fluffy puff tail on back
	makePart(model, BALL, Vector3.new(0.46 * s, 0.46 * s, 0.46 * s), CFrame.new(0, -0.14 * s, 0.78 * s), furWhite, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.32 * s, 0.32 * s, 0.32 * s), CFrame.new(0, -0.06 * s, 0.92 * s), furIce, M.SmoothPlastic)

	-- Two tall upright bunny ears (animated twitch on client!)
	for _, side in { -1, 1 } do
		local earModel = Instance.new("Model")
		earModel.Name = if side < 0 then "BunnyEar_L" else "BunnyEar_R"
		local earBase = CFrame.new(side * 0.32 * s, 0.58 * s, 0.02 * s)
		earModel.Parent = model

		local pivot = makePart(earModel, BALL, Vector3.one * (0.1 * s), earBase, furWhite, M.SmoothPlastic, 1)
		pivot.Name = "EarPivot"
		earModel.PrimaryPart = pivot

		local earTilt = A(math.rad(-8), 0, -side * math.rad(12))
		makePart(earModel, BALL, Vector3.new(0.28 * s, 0.86 * s, 0.22 * s), earBase * earTilt * CFrame.new(0, 0.4 * s, 0), furWhite, M.SmoothPlastic)
		makePart(earModel, BALL, Vector3.new(0.16 * s, 0.64 * s, 0.14 * s), earBase * earTilt * CFrame.new(0, 0.38 * s, -0.07 * s), innerPink, M.SmoothPlastic)
		makePart(earModel, BALL, Vector3.new(0.22 * s, 0.22 * s, 0.2 * s), earBase * earTilt * CFrame.new(0, 0.78 * s, 0), stripeBlue, M.SmoothPlastic)
	end

	return body
end

-- 2. ArcticFox (Uncommon): snow-white & pale frost-blue arctic fox, huge triangular ears with pink insides, fluffy wagging tail, clever snout
gooberBuilders.ArcticFox = function(model, s, withEffects)
	local furSnow = rgb(242, 248, 255)
	local furFrost = rgb(176, 218, 252)
	local furDeep = rgb(118, 178, 232)
	local earPink = rgb(255, 162, 198)
	local noseDark = rgb(28, 34, 48)

	model:SetAttribute("AnimStyle", "Trot")

	local body = makePart(model, BALL, Vector3.new(1.32 * s, 1.18 * s, 1.56 * s), CFrame.new(0, 0.02 * s, 0.04 * s), furSnow, M.SmoothPlastic)
	-- Fluffy chest ruff
	makePart(model, BALL, Vector3.new(0.96 * s, 0.72 * s, 0.48 * s), CFrame.new(0, -0.14 * s, -0.58 * s), furSnow, M.SmoothPlastic)
	-- Frosty pale-blue dorsal mantle
	makePart(model, BALL, Vector3.new(1.12 * s, 0.42 * s, 1.24 * s), CFrame.new(0, 0.46 * s, 0.14 * s), furFrost, M.SmoothPlastic)

	-- 4 crisp fox paws
	for _, side in { -1, 1 } do
		makePart(model, BALL, Vector3.new(0.28 * s, 0.3 * s, 0.36 * s), CFrame.new(side * 0.38 * s, -0.54 * s, -0.4 * s), furDeep, M.SmoothPlastic)
		makePart(model, BALL, Vector3.new(0.3 * s, 0.3 * s, 0.38 * s), CFrame.new(side * 0.4 * s, -0.54 * s, 0.38 * s), furDeep, M.SmoothPlastic)
	end

	-- Clever fox snout + glossy nose + bright eyes
	makePart(model, BALL, Vector3.new(0.56 * s, 0.36 * s, 0.48 * s), CFrame.new(0, -0.02 * s, -0.78 * s), furSnow, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.18 * s, 0.14 * s, 0.14 * s), CFrame.new(0, 0.02 * s, -1.0 * s), noseDark, M.SmoothPlastic)
	addCuteFace(model, s, -0.68, 0.18, 0.28, earPink)

	-- Huge triangular arctic fox ears with frosty pink insides
	for _, side in { -1, 1 } do
		makeWedge(
			model,
			Vector3.new(0.24 * s, 0.72 * s, 0.56 * s),
			CFrame.new(side * 0.46 * s, 0.74 * s, -0.1 * s) * A(0.12, -side * 0.35, -side * 0.28),
			furSnow,
			M.SmoothPlastic
		)
		makeWedge(
			model,
			Vector3.new(0.14 * s, 0.52 * s, 0.38 * s),
			CFrame.new(side * 0.44 * s, 0.72 * s, -0.18 * s) * A(0.12, -side * 0.35, -side * 0.28),
			earPink,
			M.SmoothPlastic
		)
		makeWedge(
			model,
			Vector3.new(0.18 * s, 0.24 * s, 0.22 * s),
			CFrame.new(side * 0.56 * s, 1.02 * s, -0.08 * s) * A(0.12, -side * 0.35, -side * 0.28),
			furDeep,
			M.SmoothPlastic
		)
	end

	-- Big fluffy wagging snow-tipped tail (child Model "FoxTail" animated at 60 FPS!)
	local tailModel = Instance.new("Model")
	tailModel.Name = "FoxTail"
	local tailBase = CFrame.new(0, 0.04 * s, 0.74 * s)
	tailModel.Parent = model

	local tailPivot = makePart(tailModel, BALL, Vector3.one * (0.1 * s), tailBase, furFrost, M.SmoothPlastic, 1)
	tailPivot.Name = "TailPivot"
	tailModel.PrimaryPart = tailPivot

	makePart(tailModel, BALL, Vector3.new(0.44 * s, 0.44 * s, 0.62 * s), tailBase * CFrame.new(0, 0.12 * s, 0.24 * s) * A(0.32, 0, 0), furFrost, M.SmoothPlastic)
	makePart(tailModel, BALL, Vector3.new(0.56 * s, 0.52 * s, 0.72 * s), tailBase * CFrame.new(0, 0.28 * s, 0.58 * s) * A(0.45, 0, 0), furSnow, M.SmoothPlastic)
	makePart(tailModel, BALL, Vector3.new(0.36 * s, 0.34 * s, 0.42 * s), tailBase * CFrame.new(0, 0.46 * s, 0.88 * s) * A(0.55, 0, 0), rgb(166, 255, 224), M.Neon, 0.15)

	if withEffects then
		addLight(body, rgb(124, 245, 210), 7.5 * s, 0.95)
	end
	return body
end

-- 3. FrostPenguin (Rare): chunky blocky penguin in deep navy & snow-white belly, golden-orange beak, flippers & cozy cyan scarf
gooberBuilders.FrostPenguin = function(model, s, withEffects)
	local navyMain = rgb(36, 56, 108)
	local navyDark = rgb(24, 38, 78)
	local bellyWhite = rgb(248, 252, 255)
	local beakGold = rgb(255, 174, 38)
	local scarfCyan = rgb(62, 224, 255)
	local scarfBright = rgb(148, 248, 255)

	model:SetAttribute("AnimStyle", "Waddle")

	-- Chunky penguin body + snow-white belly
	local body = makePart(model, BLOCK, Vector3.new(1.32 * s, 1.44 * s, 1.24 * s), CFrame.new(0, 0.08 * s, 0), navyMain, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(1.04 * s, 1.12 * s, 0.34 * s), CFrame.new(0, -0.02 * s, -0.52 * s), bellyWhite, M.SmoothPlastic)
	-- Rounded head dome + little ice-blue feather crest
	makePart(model, BALL, Vector3.new(1.22 * s, 0.62 * s, 1.18 * s), CFrame.new(0, 0.72 * s, 0), navyMain, M.SmoothPlastic)
	makeWedge(model, Vector3.new(0.18 * s, 0.26 * s, 0.34 * s), CFrame.new(0, 1.04 * s, -0.04 * s) * A(0.4, 0, 0), scarfCyan, M.Neon, 0.1)

	-- Golden webbed feet
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.42 * s, 0.16 * s, 0.56 * s), CFrame.new(side * 0.34 * s, -0.62 * s, -0.14 * s), beakGold, M.SmoothPlastic)
	end

	-- Expressive face + chunky golden beak
	addCuteFace(model, s, -0.64, 0.36, 0.28, rgb(142, 224, 255))
	makeWedge(model, Vector3.new(0.32 * s, 0.2 * s, 0.38 * s), CFrame.new(0, 0.22 * s, -0.78 * s) * A(0, math.pi, 0), beakGold, M.SmoothPlastic)

	-- Cozy glowing cyan winter scarf wrapped around neck + trailing tail
	makePart(model, BLOCK, Vector3.new(1.42 * s, 0.22 * s, 1.34 * s), CFrame.new(0, 0.04 * s, 0), scarfCyan, M.SmoothPlastic)
	makePart(model, BLOCK, Vector3.new(1.46 * s, 0.09 * s, 1.38 * s), CFrame.new(0, 0.04 * s, 0), scarfBright, M.Neon)
	makePart(model, BLOCK, Vector3.new(0.28 * s, 0.58 * s, 0.14 * s), CFrame.new(0.48 * s, -0.22 * s, -0.66 * s) * A(-0.12, 0, -0.16), scarfCyan, M.SmoothPlastic)
	makePart(model, BLOCK, Vector3.new(0.28 * s, 0.12 * s, 0.16 * s), CFrame.new(0.52 * s, -0.48 * s, -0.68 * s) * A(-0.12, 0, -0.16), scarfBright, M.Neon)

	-- Articulated side flippers (animated flap/waddle!)
	for _, side in { -1, 1 } do
		local flipModel = Instance.new("Model")
		flipModel.Name = if side < 0 then "Flipper_L" else "Flipper_R"
		local flipBase = CFrame.new(side * 0.68 * s, 0.14 * s, 0.02 * s)
		flipModel.Parent = model

		local pivot = makePart(flipModel, BALL, Vector3.one * (0.1 * s), flipBase, navyDark, M.SmoothPlastic, 1)
		pivot.Name = "FlipperPivot"
		flipModel.PrimaryPart = pivot

		makePart(
			flipModel,
			BLOCK,
			Vector3.new(0.18 * s, 0.72 * s, 0.44 * s),
			flipBase * A(0, 0, side * math.rad(16)) * CFrame.new(side * 0.08 * s, -0.28 * s, 0),
			navyDark,
			M.SmoothPlastic
		)
	end

	-- Stubby tail behind
	makeWedge(model, Vector3.new(0.36 * s, 0.26 * s, 0.34 * s), CFrame.new(0, -0.42 * s, 0.74 * s), navyDark, M.SmoothPlastic)

	if withEffects then
		addLight(body, scarfCyan, 9 * s, 1.25)
		addMinimalistAura(
			body,
			"FrostPenguinFlakes",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(224, 252, 255)),
				ColorSequenceKeypoint.new(1, scarfCyan),
			}),
			7,
			false
		)
	end
	return body
end

-- 4. SnowmanYeti (Epic): playful blocky snow-yeti with icy crystal spikes, carrot nose, colorful winter beanie & chunky brown boots
gooberBuilders.SnowmanYeti = function(model, s, withEffects)
	local snowMain = rgb(236, 246, 255)
	local snowShadow = rgb(186, 218, 246)
	local iceNeon = rgb(98, 236, 255)
	local beanieMagenta = rgb(232, 68, 218)
	local beanieTrim = rgb(146, 52, 238)
	local carrotOrange = rgb(255, 134, 34)
	local bootBrown = rgb(124, 72, 38)
	local bootSole = rgb(78, 44, 24)

	model:SetAttribute("AnimStyle", "BouncySway")

	-- Lower snow torso + upper yeti head-body
	local body = makePart(model, BALL, Vector3.new(1.48 * s, 1.28 * s, 1.42 * s), CFrame.new(0, -0.02 * s, 0), snowMain, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(1.18 * s, 0.96 * s, 1.14 * s), CFrame.new(0, 0.66 * s, -0.04 * s), snowMain, M.SmoothPlastic)
	-- Coal/crystal buttons on belly
	makePart(model, BALL, Vector3.one * (0.16 * s), CFrame.new(0, 0.06 * s, -0.68 * s), beanieMagenta, M.Neon)
	makePart(model, BALL, Vector3.one * (0.16 * s), CFrame.new(0, -0.22 * s, -0.68 * s), iceNeon, M.Neon)

	-- Chunky brown winter boots!
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.46 * s, 0.3 * s, 0.56 * s), CFrame.new(side * 0.38 * s, -0.56 * s, -0.08 * s), bootBrown, M.SmoothPlastic)
		makePart(model, BLOCK, Vector3.new(0.5 * s, 0.1 * s, 0.6 * s), CFrame.new(side * 0.38 * s, -0.68 * s, -0.08 * s), bootSole, M.SmoothPlastic)
		-- Fluffy snow arms with icy crystal mittens
		makePart(model, BALL, Vector3.new(0.36 * s, 0.42 * s, 0.36 * s), CFrame.new(side * 0.8 * s, 0.12 * s, -0.06 * s) * A(0, 0, -side * 0.32), snowShadow, M.SmoothPlastic)
		-- Icy crystal spikes on shoulders
		makeWedge(model, Vector3.new(0.18 * s, 0.22 * s, 0.44 * s), CFrame.new(side * 0.68 * s, 0.48 * s, 0.12 * s) * A(math.rad(68), 0, -side * math.rad(36)), iceNeon, M.Neon, 0.06)
	end

	-- Cute face + orange carrot nose on upper snowball
	addCuteFace(model, s, -0.58, 0.72, 0.26, rgb(255, 134, 198))
	makeWedge(model, Vector3.new(0.16 * s, 0.16 * s, 0.46 * s), CFrame.new(0, 0.62 * s, -0.78 * s) * A(0, math.pi, 0), carrotOrange, M.SmoothPlastic)

	-- Colorful candy winter beanie + glowing pom-pom on top!
	makePart(model, CYL, Vector3.new(0.2 * s, 1.18 * s, 1.18 * s), CFrame.new(0, 1.04 * s, -0.02 * s) * A(0.08, 0, math.pi * 0.5), beanieTrim, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(1.06 * s, 0.58 * s, 1.04 * s), CFrame.new(0, 1.18 * s, 0.02 * s), beanieMagenta, M.SmoothPlastic)
	makePart(model, BALL, Vector3.one * (0.34 * s), CFrame.new(0, 1.52 * s, 0.04 * s), rgb(255, 232, 92), M.Neon)

	if withEffects then
		addLight(body, beanieMagenta, 11 * s, 1.45)
		addMinimalistAura(
			body,
			"SnowmanYetiSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 196, 255)),
				ColorSequenceKeypoint.new(0.5, beanieMagenta),
				ColorSequenceKeypoint.new(1, iceNeon),
			}),
			9,
			false
		)
	end
	return body
end

-- 5. IceWyrm (Legendary): coiled glacial serpent in shimmering ice-gold & cyan scales, flared crystalline hood, sharp fangs & flicking forked tongue
gooberBuilders.IceWyrm = function(model, s, withEffects)
	local scaleIce = rgb(94, 214, 255)
	local scaleDeep = rgb(42, 138, 224)
	local scaleGold = rgb(255, 210, 62)
	local neonGold = rgb(255, 240, 118)
	local neonCyan = rgb(134, 252, 255)
	local fangWhite = rgb(250, 254, 255)
	local tongueRed = rgb(255, 58, 92)

	model:SetAttribute("AnimStyle", "Slither")

	-- Coiled lower serpent base (rings resting firmly on floor at Y = -0.68*s)
	local body = makePart(model, CYL, Vector3.new(0.44 * s, 1.66 * s, 1.66 * s), CFrame.new(0, -0.46 * s, 0.08 * s) * A(0, 0, math.pi * 0.5), scaleDeep, M.SmoothPlastic, 0, 0.16)
	makePart(model, CYL, Vector3.new(0.38 * s, 1.32 * s, 1.32 * s), CFrame.new(0, -0.14 * s, 0.12 * s) * A(0.06, 0, math.pi * 0.5), scaleIce, M.SmoothPlastic, 0, 0.18)
	-- Golden scale rings along the coil
	makePart(model, CYL, Vector3.new(0.1 * s, 1.7 * s, 1.7 * s), CFrame.new(0, -0.44 * s, 0.08 * s) * A(0, 0, math.pi * 0.5), scaleGold, M.SmoothPlastic, 0, 0.25)
	-- Tapered icy tail tip curling out to the side
	makeWedge(model, Vector3.new(0.28 * s, 0.28 * s, 0.62 * s), CFrame.new(0.86 * s, -0.48 * s, 0.42 * s) * A(0, math.rad(-55), 0), scaleGold, M.SmoothPlastic)

	-- Upright arched serpent torso & neck
	makePart(model, BALL, Vector3.new(0.76 * s, 0.94 * s, 0.68 * s), CFrame.new(0, 0.42 * s, -0.06 * s) * A(-0.18, 0, 0), scaleIce, M.SmoothPlastic)
	-- Golden belly plates down the front of the chest
	for i = 0, 3 do
		makePart(model, BLOCK, Vector3.new(0.44 * s, 0.14 * s, 0.12 * s), CFrame.new(0, (0.14 + i * 0.18) * s, -0.38 * s), scaleGold, M.SmoothPlastic)
	end

	-- Flared crystalline cobra/wyrm hood behind the neck
	for _, side in { -1, 1 } do
		makePart(
			model,
			BALL,
			Vector3.new(0.56 * s, 0.96 * s, 0.22 * s),
			CFrame.new(side * 0.48 * s, 0.64 * s, 0.06 * s) * A(-0.1, side * 0.22, -side * 0.16),
			scaleDeep,
			M.SmoothPlastic
		)
		makeWedge(
			model,
			Vector3.new(0.16 * s, 0.24 * s, 0.54 * s),
			CFrame.new(side * 0.72 * s, 0.88 * s, 0.08 * s) * A(math.rad(68), 0, -side * math.rad(42)),
			neonGold,
			M.Neon,
			0.04
		)
		makePart(
			model,
			BLOCK,
			Vector3.new(0.32 * s, 0.09 * s, 0.1 * s),
			CFrame.new(side * 0.46 * s, 0.68 * s, -0.05 * s) * A(0, side * 0.2, -side * 0.15),
			neonCyan,
			M.Neon
		)
	end

	-- Sculpted wyrm head + crown crest + fierce glowing eyes + sharp fangs
	makePart(model, BLOCK, Vector3.new(0.78 * s, 0.54 * s, 0.88 * s), CFrame.new(0, 0.96 * s, -0.22 * s), scaleIce, M.SmoothPlastic)
	makeWedge(model, Vector3.new(0.24 * s, 0.24 * s, 0.48 * s), CFrame.new(0, 1.32 * s, -0.04 * s) * A(math.rad(72), 0, 0), neonGold, M.Neon)
	addGlowingEyesFace(model, s, -0.66, 1.04, 0.22, neonGold, rgb(255, 255, 235), nil, false)
	for _, side in { -1, 1 } do
		makeWedge(model, Vector3.new(0.1 * s, 0.22 * s, 0.12 * s), CFrame.new(side * 0.2 * s, 0.74 * s, -0.64 * s) * A(math.pi, 0, 0), fangWhite, M.SmoothPlastic)
	end

	-- Forked tongue (child Model "WyrmTongue" that flicks out periodically!)
	local tongueModel = Instance.new("Model")
	tongueModel.Name = "WyrmTongue"
	local tongueBase = CFrame.new(0, 0.78 * s, -0.62 * s)
	tongueModel.Parent = model
	local tPivot = makePart(tongueModel, BLOCK, Vector3.one * (0.06 * s), tongueBase, tongueRed, M.Neon, 1)
	tPivot.Name = "TonguePivot"
	tongueModel.PrimaryPart = tPivot

	makePart(tongueModel, BLOCK, Vector3.new(0.08 * s, 0.05 * s, 0.44 * s), tongueBase * CFrame.new(0, 0, -0.22 * s), tongueRed, M.Neon)
	makePart(tongueModel, BLOCK, Vector3.new(0.06 * s, 0.05 * s, 0.22 * s), tongueBase * CFrame.new(-0.08 * s, 0, -0.48 * s) * A(0, 0.42, 0), tongueRed, M.Neon)
	makePart(tongueModel, BLOCK, Vector3.new(0.06 * s, 0.05 * s, 0.22 * s), tongueBase * CFrame.new(0.08 * s, 0, -0.48 * s) * A(0, -0.42, 0), tongueRed, M.Neon)

	if withEffects then
		addLight(body, neonGold, 13 * s, 1.7)
		addMinimalistAura(
			body,
			"IceWyrmSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 255, 224)),
				ColorSequenceKeypoint.new(0.45, neonGold),
				ColorSequenceKeypoint.new(1, neonCyan),
			}),
			11,
			false
		)
	end
	return body
end

-- 6. GlacierYeti (Mythic): massive armored frost-crystal beast with big articulated claws, curved icy stinger tail & glowing crimson eyes
gooberBuilders.GlacierYeti = function(model, s, withEffects)
	local armorIce = rgb(62, 152, 232)
	local armorDeep = rgb(34, 88, 168)
	local armorFrost = rgb(174, 232, 255)
	local crimsonNeon = rgb(255, 58, 78)
	local crimsonBright = rgb(255, 168, 168)

	model:SetAttribute("AnimStyle", "Heavy")

	-- Massive armored thorax & crystalline dorsal plates
	local body = makePart(model, BLOCK, Vector3.new(1.58 * s, 1.34 * s, 1.48 * s), CFrame.new(0, 0.04 * s, 0), armorIce, M.SmoothPlastic, 0, 0.14)
	makePart(model, BLOCK, Vector3.new(1.68 * s, 0.38 * s, 1.54 * s), CFrame.new(0, 0.54 * s, 0.04 * s), armorDeep, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.96 * s, 0.62 * s, 0.34 * s), CFrame.new(0, -0.16 * s, -0.64 * s), armorFrost, M.SmoothPlastic)

	-- Heavy armored glacier legs
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.48 * s, 0.34 * s, 0.56 * s), CFrame.new(side * 0.44 * s, -0.56 * s, -0.06 * s), armorDeep, M.SmoothPlastic)
		-- Jagged neon ice-crimson shoulder crystals
		makeWedge(model, Vector3.new(0.24 * s, 0.28 * s, 0.58 * s), CFrame.new(side * 0.72 * s, 0.86 * s, 0.08 * s) * A(math.rad(72), 0, -side * math.rad(34)), crimsonNeon, M.Neon, 0.04)
	end

	-- 4 glowing crimson eyes across the armored brow
	addGlowingEyesFace(model, s, -0.75, 0.16, 0.3, crimsonNeon, crimsonBright, nil, false)
	for _, side in { -1, 1 } do
		makePart(model, BALL, Vector3.new(0.14 * s, 0.14 * s, 0.1 * s), CFrame.new(side * 0.54 * s, 0.26 * s, -0.74 * s), crimsonNeon, M.Neon)
	end

	-- Large articulated frost pincer/claw arms (child Models "Claw_L" & "Claw_R" animated open/close!)
	for _, side in { -1, 1 } do
		local clawModel = Instance.new("Model")
		clawModel.Name = if side < 0 then "Claw_L" else "Claw_R"
		local clawBase = CFrame.new(side * 0.82 * s, -0.02 * s, -0.44 * s)
		clawModel.Parent = model

		local cPivot = makePart(clawModel, BALL, Vector3.one * (0.12 * s), clawBase, armorDeep, M.SmoothPlastic, 1)
		cPivot.Name = "ClawPivot"
		clawModel.PrimaryPart = cPivot

		local armCf = clawBase * A(0.1, -side * 0.3, 0)
		makePart(clawModel, BLOCK, Vector3.new(0.32 * s, 0.32 * s, 0.52 * s), armCf * CFrame.new(0, 0, -0.22 * s), armorDeep, M.SmoothPlastic)
		local hub = armCf * CFrame.new(0, 0, -0.52 * s)
		makePart(clawModel, BALL, Vector3.new(0.44 * s, 0.38 * s, 0.42 * s), hub, armorIce, M.SmoothPlastic)
		makeWedge(clawModel, Vector3.new(0.14 * s, 0.24 * s, 0.44 * s), hub * CFrame.new(-side * 0.12 * s, 0, -0.28 * s) * A(0, side * 0.24, 0), armorFrost, M.SmoothPlastic)
		makeWedge(clawModel, Vector3.new(0.14 * s, 0.24 * s, 0.44 * s), hub * CFrame.new(side * 0.12 * s, 0, -0.28 * s) * A(0, -side * 0.24, 0), crimsonNeon, M.Neon)
	end

	-- Multi-segment curved glacier tail arching over the back with glowing crimson ice stinger!
	local tailModel = Instance.new("Model")
	tailModel.Name = "ScorpionTail"
	local tailBaseCf = CFrame.new(0, 0.22 * s, 0.68 * s)
	tailModel:SetAttribute("BaseLocalPos", tailBaseCf.Position)
	tailModel.Parent = model

	local tailPivot = makePart(tailModel, BALL, Vector3.one * (0.12 * s), tailBaseCf, armorDeep, M.SmoothPlastic, 1)
	tailPivot.Name = "TailPivot"
	tailModel.PrimaryPart = tailPivot

	local tailSegs = {
		{ Vector3.new(0, 0.18, 0.22), Vector3.new(0.46, 0.4, 0.44), armorDeep },
		{ Vector3.new(0, 0.54, 0.32), Vector3.new(0.4, 0.42, 0.4), armorIce },
		{ Vector3.new(0, 0.9, 0.2), Vector3.new(0.36, 0.4, 0.36), armorDeep },
		{ Vector3.new(0, 1.16, -0.06), Vector3.new(0.32, 0.34, 0.36), armorFrost },
	}
	for _, seg in tailSegs do
		makePart(tailModel, BLOCK, seg[2] * s, tailBaseCf * CFrame.new(seg[1] * s), seg[3], M.SmoothPlastic)
	end
	makePart(tailModel, BALL, Vector3.new(0.38 * s, 0.38 * s, 0.42 * s), tailBaseCf * CFrame.new(0, 1.22 * s, -0.36 * s), armorDeep, M.SmoothPlastic)
	makeWedge(tailModel, Vector3.new(0.22 * s, 0.28 * s, 0.54 * s), tailBaseCf * CFrame.new(0, 1.1 * s, -0.68 * s) * A(math.rad(-26), 0, 0), crimsonNeon, M.Neon)

	if withEffects then
		addLight(body, crimsonNeon, 14 * s, 1.75)
		addMinimalistAura(
			body,
			"GlacierYetiAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 224, 228)),
				ColorSequenceKeypoint.new(0.5, crimsonNeon),
				ColorSequenceKeypoint.new(1, armorFrost),
			}),
			12,
			false
		)
	end
	return body
end

-- 7. FrostSpider (Mythic): glacial crystal spider with 8 multi-segment articulated legs, wide pulsing crystalline abdomen & 6 glowing red-gold eyes
gooberBuilders.FrostSpider = function(model, s, withEffects)
	local carapaceDeep = rgb(36, 76, 152)
	local carapaceIce = rgb(78, 168, 240)
	local frostBright = rgb(188, 238, 255)
	local eyeRed = rgb(255, 52, 68)
	local eyeGold = rgb(255, 214, 62)

	model:SetAttribute("AnimStyle", "Scuttle")

	-- Cephalothorax (front head/chest)
	local body = makePart(model, BALL, Vector3.new(1.06 * s, 0.82 * s, 1.02 * s), CFrame.new(0, -0.06 * s, -0.34 * s), carapaceDeep, M.SmoothPlastic, 0, 0.16)
	-- Frosted crystal crest on cephalothorax
	makeWedge(model, Vector3.new(0.24 * s, 0.22 * s, 0.46 * s), CFrame.new(0, 0.4 * s, -0.26 * s) * A(math.rad(72), 0, 0), frostBright, M.Neon, 0.06)

	-- 6 glowing spider eyes (2 big red center + 4 golden-red outer) + frosty mandibles
	for _, side in { -1, 1 } do
		makePart(model, BALL, Vector3.new(0.22 * s, 0.22 * s, 0.12 * s), CFrame.new(side * 0.2 * s, 0.04 * s, -0.82 * s), eyeRed, M.Neon)
		makePart(model, BALL, Vector3.new(0.14 * s, 0.14 * s, 0.1 * s), CFrame.new(side * 0.38 * s, 0.1 * s, -0.76 * s), eyeGold, M.Neon)
		makePart(model, BALL, Vector3.new(0.11 * s, 0.11 * s, 0.09 * s), CFrame.new(side * 0.12 * s, 0.22 * s, -0.78 * s), eyeGold, M.Neon)
		makeWedge(model, Vector3.new(0.14 * s, 0.22 * s, 0.26 * s), CFrame.new(side * 0.22 * s, -0.24 * s, -0.84 * s) * A(math.rad(-20), 0, side * 0.2), frostBright, M.SmoothPlastic)
	end

	-- Wide crystalline abdomen (child Model "SpiderAbdomen" for gentle breathing/pulsing!)
	local abdModel = Instance.new("Model")
	abdModel.Name = "SpiderAbdomen"
	local abdBase = CFrame.new(0, 0.12 * s, 0.62 * s)
	abdModel.Parent = model
	local abdPivot = makePart(abdModel, BALL, Vector3.new(1.36 * s, 1.06 * s, 1.38 * s), abdBase, carapaceIce, M.SmoothPlastic, 0, 0.2)
	abdPivot.Name = "AbdomenPivot"
	abdModel.PrimaryPart = abdPivot
	-- Glowing crimson-ice hourglass/crystal marking on top of abdomen
	makePart(abdModel, BLOCK, Vector3.new(0.36 * s, 0.12 * s, 0.36 * s), abdBase * CFrame.new(0, 0.52 * s, 0) * A(0, math.rad(45), 0), eyeRed, M.Neon)
	makeWedge(abdModel, Vector3.new(0.24 * s, 0.28 * s, 0.56 * s), abdBase * CFrame.new(0, 0.42 * s, 0.48 * s) * A(math.rad(135), 0, 0), frostBright, M.Neon, 0.06)

	-- 8 distinct multi-segment articulated spider legs (4 left, 4 right -> child Models "SpiderLeg_1".."SpiderLeg_8")
	local zOffsets = { -0.58, -0.28, 0.02, 0.32 }
	local yawAngles = { 34, 12, -12, -34 }
	local legIdx = 0
	for _, side in { -1, 1 } do
		for k = 1, 4 do
			legIdx += 1
			local legModel = Instance.new("Model")
			legModel.Name = "SpiderLeg_" .. tostring(legIdx)
			legModel:SetAttribute("LegSide", side)
			legModel:SetAttribute("LegIndex", k)
			local hipCf = CFrame.new(side * 0.46 * s, -0.06 * s, zOffsets[k] * s) * A(0, side * math.rad(yawAngles[k]), 0)
			legModel.Parent = model

			local hipPivot = makePart(legModel, BALL, Vector3.one * (0.12 * s), hipCf, carapaceDeep, M.SmoothPlastic, 1)
			hipPivot.Name = "LegPivot"
			legModel.PrimaryPart = hipPivot

			-- Femur (angles outward & upward)
			makePart(
				legModel,
				BLOCK,
				Vector3.new(0.56 * s, 0.16 * s, 0.16 * s),
				hipCf * CFrame.new(side * 0.26 * s, 0.14 * s, 0) * A(0, 0, side * math.rad(28)),
				carapaceDeep,
				M.SmoothPlastic
			)
			-- Glowing knee joint
			makePart(legModel, BALL, Vector3.one * (0.2 * s), hipCf * CFrame.new(side * 0.52 * s, 0.26 * s, 0), frostBright, M.Neon)
			-- Tibia / lower leg (angles sharply down to floor at Y ~ -0.66*s)
			makePart(
				legModel,
				BLOCK,
				Vector3.new(0.15 * s, 0.94 * s, 0.15 * s),
				hipCf * CFrame.new(side * 0.72 * s, -0.18 * s, 0) * A(0, 0, side * math.rad(24)),
				carapaceIce,
				M.SmoothPlastic
			)
			-- Sharp icy foot tip
			makePart(legModel, BALL, Vector3.one * (0.14 * s), hipCf * CFrame.new(side * 0.9 * s, -0.6 * s, 0), eyeRed, M.Neon)
		end
	end

	if withEffects then
		addLight(body, eyeRed, 14 * s, 1.7)
		addMinimalistAura(
			body,
			"FrostSpiderSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, frostBright),
				ColorSequenceKeypoint.new(0.5, eyeRed),
				ColorSequenceKeypoint.new(1, carapaceIce),
			}),
			12,
			false
		)
	end
	return body
end

-- 8. FrostEmperor (COSMIC): majestic flagship Frost Monarch / Royal Ice Sphinx!
-- Golden pharaoh Nemes headdress with neon emerald-cyan & cosmic-violet stripes, massive golden pauldrons & paws,
-- sharp golden-violet crystalline wings/spikes on back, fierce glowing crimson eyes, gentle levitation & cosmic aura.
gooberBuilders.FrostEmperor = function(model, s, withEffects)
	local royalGold = rgb(255, 206, 52)
	local goldDeep = rgb(214, 152, 24)
	local cosmicIndigo = rgb(65, 16, 155)
	local cosmicViolet = rgb(150, 45, 255)
	local neonEmerald = rgb(42, 246, 198)
	local neonCyan = rgb(118, 248, 255)
	local eyeCrimson = rgb(255, 42, 62)
	local eyeCore = rgb(255, 224, 228)
	local frostMarble = rgb(232, 244, 255)

	model:SetAttribute("AnimStyle", "Levitate")

	-- Regal cosmic-indigo & frost-marble armored torso
	local body = makePart(model, BLOCK, Vector3.new(1.44 * s, 1.32 * s, 1.44 * s), CFrame.new(0, 0.06 * s, 0), cosmicIndigo, M.SmoothPlastic, 0, 0.18)
	-- Gleaming golden breastplate & cosmic core jewel on chest
	makePart(model, BLOCK, Vector3.new(1.12 * s, 0.92 * s, 0.24 * s), CFrame.new(0, 0.02 * s, -0.66 * s), royalGold, M.SmoothPlastic, 0, 0.28)
	makePart(model, BLOCK, Vector3.new(0.32 * s, 0.32 * s, 0.18 * s), CFrame.new(0, 0.04 * s, -0.76 * s) * A(0, 0, math.rad(45)), neonEmerald, M.Neon)

	-- Massive golden sphinx paws resting forward & broad armored pauldrons
	for _, side in { -1, 1 } do
		-- Heavy golden front paws
		makePart(model, BLOCK, Vector3.new(0.46 * s, 0.32 * s, 0.78 * s), CFrame.new(side * 0.46 * s, -0.54 * s, -0.34 * s), royalGold, M.SmoothPlastic, 0, 0.24)
		makePart(model, BLOCK, Vector3.new(0.34 * s, 0.14 * s, 0.22 * s), CFrame.new(side * 0.46 * s, -0.62 * s, -0.72 * s), neonEmerald, M.Neon)
		-- Massive layered golden shoulder pauldrons
		makePart(model, BLOCK, Vector3.new(0.46 * s, 0.42 * s, 0.92 * s), CFrame.new(side * 0.84 * s, 0.32 * s, -0.02 * s) * A(0, 0, -side * 0.22), royalGold, M.SmoothPlastic, 0, 0.26)
		makePart(model, BLOCK, Vector3.new(0.5 * s, 0.12 * s, 0.96 * s), CFrame.new(side * 0.86 * s, 0.44 * s, -0.02 * s) * A(0, 0, -side * 0.22), neonEmerald, M.Neon)
	end

	-- Sculpted regal face plate + fierce glowing crimson eyes + golden pharaoh chin-beard
	makePart(model, BLOCK, Vector3.new(0.98 * s, 0.76 * s, 0.34 * s), CFrame.new(0, 0.48 * s, -0.62 * s), frostMarble, M.SmoothPlastic, 0, 0.1)
	addGlowingEyesFace(model, s, -0.81, 0.56, 0.24, eyeCrimson, eyeCore, nil, false)
	-- Golden pharaoh ceremonial chin-beard
	makePart(model, BLOCK, Vector3.new(0.2 * s, 0.32 * s, 0.16 * s), CFrame.new(0, 0.08 * s, -0.78 * s), goldDeep, M.SmoothPlastic, 0, 0.25)

	-- Royal Pharaoh Nemes Headdress (Gold + Neon Emerald-Cyan & Cosmic Violet stripes!)
	makePart(model, BLOCK, Vector3.new(1.56 * s, 0.72 * s, 1.38 * s), CFrame.new(0, 0.96 * s, 0.04 * s), royalGold, M.SmoothPlastic, 0, 0.25)
	-- Neon emerald & cosmic stripes across the crown dome
	for idx, xOff in { -0.52, -0.18, 0.18, 0.52 } do
		local stripeCol = if idx % 2 == 0 then neonEmerald else cosmicViolet
		makePart(model, BLOCK, Vector3.new(0.14 * s, 0.76 * s, 1.42 * s), CFrame.new(xOff * s, 0.98 * s, 0.04 * s), stripeCol, M.Neon)
	end
	-- Side Nemes lappets framing the face with alternating gold & neon-emerald bars
	for _, side in { -1, 1 } do
		for tier = 0, 3 do
			local col = if tier % 2 == 0 then royalGold else neonEmerald
			local mat = if tier % 2 == 0 then M.SmoothPlastic else M.Neon
			makePart(
				model,
				BLOCK,
				Vector3.new(0.32 * s, 0.2 * s, 0.44 * s),
				CFrame.new(side * 0.78 * s, (0.76 - tier * 0.22) * s, -0.26 * s) * A(0, 0, -side * 0.08),
				col,
				mat
			)
		end
	end
	-- Royal cobra/crystal spire diadem on the center brow
	makeWedge(model, Vector3.new(0.22 * s, 0.36 * s, 0.28 * s), CFrame.new(0, 1.18 * s, -0.68 * s) * A(-0.18, 0, 0), royalGold, M.SmoothPlastic)
	makePart(model, BLOCK, Vector3.new(0.24 * s, 0.24 * s, 0.24 * s), CFrame.new(0, 1.42 * s, -0.72 * s) * A(0.78, 0.78, 0), cosmicViolet, M.Neon)

	-- Sharp golden & cosmic-violet winged spikes flaring from the back!
	for _, side in { -1, 1 } do
		makeWedge(
			model,
			Vector3.new(0.18 * s, 0.34 * s, 1.24 * s),
			CFrame.new(side * 0.92 * s, 0.68 * s, 0.66 * s) * A(math.rad(48), side * math.rad(38), -side * math.rad(28)),
			royalGold,
			M.SmoothPlastic
		)
		makeWedge(
			model,
			Vector3.new(0.12 * s, 0.24 * s, 1.06 * s),
			CFrame.new(side * 1.12 * s, 0.44 * s, 0.74 * s) * A(math.rad(28), side * math.rad(46), -side * math.rad(34)),
			cosmicViolet,
			M.Neon,
			0.04
		)
		makeWedge(
			model,
			Vector3.new(0.12 * s, 0.2 * s, 0.82 * s),
			CFrame.new(side * 0.86 * s, 0.16 * s, 0.78 * s) * A(math.rad(12), side * math.rad(40), -side * math.rad(22)),
			neonCyan,
			M.Neon,
			0.06
		)
	end

	-- Rotating cosmic halo ring behind the Frost Emperor
	local haloModel = Instance.new("Model")
	haloModel.Name = "SolarHalo"
	local haloPos = Vector3.new(0, 0.52 * s, 0.86 * s)
	haloModel:SetAttribute("BaseLocalPos", haloPos)
	haloModel:SetAttribute("SpinSpeed", 1.15)
	haloModel.Parent = model

	local haloPivot = makePart(haloModel, BALL, Vector3.one * (0.22 * s), CFrame.new(haloPos), cosmicViolet, M.Neon)
	haloPivot.Name = "HaloPivot"
	haloModel.PrimaryPart = haloPivot

	local haloRad = 0.64 * s
	local segCount = 8
	local segLen = (2 * math.pi * haloRad / segCount) * 1.14
	for i = 0, segCount - 1 do
		local ang = i * (math.pi * 2 / segCount)
		local c = math.cos(ang)
		local sn = math.sin(ang)
		local segCol = if i % 2 == 0 then cosmicViolet else royalGold
		makePart(
			haloModel,
			BLOCK,
			Vector3.new(0.1 * s, segLen, 0.1 * s),
			CFrame.new(haloPos) * CFrame.new(c * haloRad, sn * haloRad, 0) * A(0, 0, ang),
			segCol,
			M.Neon,
			0.04
		)
	end

	if withEffects then
		addLight(body, cosmicViolet, 16 * s, 1.95)
		addMinimalistAura(
			body,
			"FrostEmperorCosmicAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 252, 224)),
				ColorSequenceKeypoint.new(0.3, royalGold),
				ColorSequenceKeypoint.new(0.65, cosmicViolet),
				ColorSequenceKeypoint.new(1, neonCyan),
			}),
			14,
			true
		)
	end
	return body
end

-- ============================================================================
-- 8 HANDCRAFTED ZONE 4 (VOLCANO) GOOBER BUILDERS
-- ============================================================================

-- 1. LavaLizard (Rare): fiery dark-grey lizard with glowing neon orange spots on back & long wagging tail
gooberBuilders.LavaLizard = function(model, s, withEffects)
	local scaleDark = rgb(62, 58, 68)
	local scaleMid = rgb(84, 78, 92)
	local bellyWarm = rgb(124, 108, 114)
	local lavaOrange = rgb(255, 118, 24)
	local lavaGold = rgb(255, 212, 56)

	model:SetAttribute("AnimStyle", "LizardScuttle")

	-- Low sleek lizard torso & lighter belly
	local body = makePart(model, BALL, Vector3.new(1.12 * s, 0.78 * s, 1.56 * s), CFrame.new(0, -0.14 * s, 0.04 * s), scaleDark, M.SmoothPlastic, 0, 0.08)
	makePart(model, BALL, Vector3.new(0.76 * s, 0.42 * s, 1.18 * s), CFrame.new(0, -0.32 * s, 0.02 * s), bellyWarm, M.SmoothPlastic)

	-- Sculpted lizard head & snout (-Z)
	makePart(model, BALL, Vector3.new(0.92 * s, 0.68 * s, 0.96 * s), CFrame.new(0, 0.14 * s, -0.78 * s), scaleMid, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.62 * s, 0.42 * s, 0.56 * s), CFrame.new(0, 0.04 * s, -1.24 * s), scaleDark, M.SmoothPlastic)
	-- Cute glowing amber lizard eyes + tiny brow ridges
	addGlowingEyesFace(model, s, -1.2, 0.24, 0.26, lavaGold, rgb(255, 255, 225), lavaOrange, true)

	-- Glowing neon orange lava spots & dorsal crest spines along the back
	local spotCoords = {
		{ Vector3.new(0, 0.26, -0.26), 0.24, lavaOrange },
		{ Vector3.new(-0.26, 0.2, 0.02), 0.2, lavaGold },
		{ Vector3.new(0.26, 0.2, 0.06), 0.2, lavaGold },
		{ Vector3.new(0, 0.24, 0.34), 0.22, lavaOrange },
		{ Vector3.new(-0.22, 0.16, 0.54), 0.17, lavaOrange },
		{ Vector3.new(0.22, 0.16, 0.54), 0.17, lavaOrange },
	}
	for _, sp in spotCoords do
		makePart(model, BALL, Vector3.one * ((sp[2] :: number) * s), CFrame.new((sp[1] :: Vector3) * s), sp[3] :: Color3, M.Neon)
	end
	for i = 0, 3 do
		makeWedge(
			model,
			Vector3.new(0.14 * s, 0.22 * s, 0.24 * s),
			CFrame.new(0, (0.34 - i * 0.03) * s, (-0.36 + i * 0.32) * s) * A(math.rad(68), 0, 0),
			if i % 2 == 0 then lavaOrange else lavaGold,
			M.Neon
		)
	end

	-- 4 brisk lizard legs splayed out to the sides
	for _, side in { -1, 1 } do
		for _, zPos in { -0.44, 0.44 } do
			makePart(model, BLOCK, Vector3.new(0.42 * s, 0.2 * s, 0.24 * s), CFrame.new(side * 0.58 * s, -0.34 * s, zPos * s) * A(0, 0, side * -0.28), scaleMid, M.SmoothPlastic)
			makePart(model, BALL, Vector3.new(0.28 * s, 0.24 * s, 0.34 * s), CFrame.new(side * 0.72 * s, -0.52 * s, (zPos - 0.08) * s), scaleDark, M.SmoothPlastic)
		end
	end

	-- Long segmented animated tail (child Model "VolcanoTail" for lively side-to-side wagging!)
	local tailModel = Instance.new("Model")
	tailModel.Name = "VolcanoTail"
	local tailBase = CFrame.new(0, -0.14 * s, 0.76 * s)
	tailModel.Parent = model
	local tPivot = makePart(tailModel, BALL, Vector3.one * (0.12 * s), tailBase, scaleDark, M.SmoothPlastic, 1)
	tPivot.Name = "TailPivot"
	tailModel.PrimaryPart = tPivot

	local tailSegs = {
		{ Vector3.new(0, 0.0, 0.24), Vector3.new(0.56, 0.48, 0.52), scaleDark },
		{ Vector3.new(0, 0.04, 0.62), Vector3.new(0.42, 0.38, 0.48), scaleMid },
		{ Vector3.new(0, 0.1, 0.96), Vector3.new(0.3, 0.28, 0.42), scaleDark },
		{ Vector3.new(0, 0.16, 1.24), Vector3.new(0.2, 0.2, 0.34), lavaOrange },
	}
	for idx, seg in tailSegs do
		local mat = if idx == 4 then M.Neon else M.SmoothPlastic
		makePart(tailModel, BALL, (seg[2] :: Vector3) * s, tailBase * CFrame.new((seg[1] :: Vector3) * s), seg[3] :: Color3, mat)
	end
	makePart(tailModel, BALL, Vector3.one * (0.16 * s), tailBase * CFrame.new(0, 0.26 * s, 0.48 * s), lavaGold, M.Neon)

	if withEffects then
		addLight(body, lavaOrange, 9.5 * s, 1.3)
		addMinimalistAura(body, "LavaLizardEmbers", ColorSequence.new(lavaGold, lavaOrange), 8, true)
	end
	return body
end

-- 2. CinderCrab (Rare): volcanic basalt shell crab with big glowing lava pincers & raised eyes
gooberBuilders.CinderCrab = function(model, s, withEffects)
	local basaltDark = rgb(52, 46, 56)
	local basaltMid = rgb(76, 68, 82)
	local lavaRed = rgb(255, 72, 26)
	local lavaGold = rgb(255, 204, 54)

	model:SetAttribute("AnimStyle", "CrabHop")

	-- Wide sculpted basalt crab carapace with glowing magma rim
	local body = makePart(model, BALL, Vector3.new(1.62 * s, 0.98 * s, 1.26 * s), CFrame.new(0, -0.06 * s, 0.06 * s), basaltDark, M.SmoothPlastic, 0, 0.1)
	makePart(model, BALL, Vector3.new(1.36 * s, 0.56 * s, 1.06 * s), CFrame.new(0, 0.24 * s, 0.08 * s), basaltMid, M.SmoothPlastic)
	-- Glowing magma ridge plates on top of shell
	makePart(model, CYL, Vector3.new(0.14 * s, 1.54 * s, 1.22 * s), CFrame.new(0, 0.04 * s, 0.06 * s) * A(0, 0, math.pi * 0.5), lavaRed, M.Neon, 0.08)
	for _, xOff in { -0.36, 0, 0.36 } do
		makeWedge(model, Vector3.new(0.2 * s, 0.24 * s, 0.32 * s), CFrame.new(xOff * s, 0.52 * s, 0.14 * s) * A(math.rad(72), 0, 0), lavaRed, M.Neon)
	end

	-- Raised crab eye stalks with expressive glowing eyes
	for _, side in { -1, 1 } do
		makePart(model, CYL, Vector3.new(0.42 * s, 0.14 * s, 0.14 * s), CFrame.new(side * 0.32 * s, 0.52 * s, -0.44 * s) * A(0, 0, math.pi * 0.5 - side * 0.18), basaltMid, M.SmoothPlastic)
		makePart(model, BALL, Vector3.one * (0.28 * s), CFrame.new(side * 0.36 * s, 0.72 * s, -0.48 * s), lavaGold, M.Neon)
		makePart(model, BALL, Vector3.one * (0.13 * s), CFrame.new(side * 0.36 * s, 0.72 * s, -0.6 * s), rgb(20, 16, 22), M.SmoothPlastic)
	end
	-- Cute fiery crab smile
	makePart(model, BALL, Vector3.new(0.32 * s, 0.09 * s, 0.1 * s), CFrame.new(0, -0.08 * s, -0.56 * s), lavaGold, M.Neon)

	-- 6 sturdy basalt crab legs (3 per side)
	for _, side in { -1, 1 } do
		for k = 1, 3 do
			local zOff = (-0.28 + (k - 1) * 0.34) * s
			makePart(model, BLOCK, Vector3.new(0.48 * s, 0.16 * s, 0.16 * s), CFrame.new(side * 0.86 * s, -0.22 * s, zOff) * A(0, 0, side * -0.45), basaltMid, M.SmoothPlastic)
			makePart(model, BLOCK, Vector3.new(0.16 * s, 0.44 * s, 0.16 * s), CFrame.new(side * 1.06 * s, -0.46 * s, zOff) * A(0, 0, side * 0.18), basaltDark, M.SmoothPlastic)
			makePart(model, BALL, Vector3.one * (0.14 * s), CFrame.new(side * 1.1 * s, -0.64 * s, zOff), lavaRed, M.Neon)
		end
	end

	-- Two big glowing lava pincers (child Models "Claw_L" & "Claw_R" for energetic snapping!)
	for _, side in { -1, 1 } do
		local clawModel = Instance.new("Model")
		clawModel.Name = if side < 0 then "Claw_L" else "Claw_R"
		local clawBase = CFrame.new(side * 0.74 * s, 0.02 * s, -0.42 * s)
		clawModel.Parent = model
		local cPivot = makePart(clawModel, BALL, Vector3.one * (0.12 * s), clawBase, basaltDark, M.SmoothPlastic, 1)
		cPivot.Name = "ClawPivot"
		clawModel.PrimaryPart = cPivot

		local armCf = clawBase * A(0.08, -side * 0.32, 0)
		makePart(clawModel, BLOCK, Vector3.new(0.28 * s, 0.26 * s, 0.44 * s), armCf * CFrame.new(0, 0, -0.18 * s), basaltMid, M.SmoothPlastic)
		local hub = armCf * CFrame.new(0, 0.04 * s, -0.46 * s)
		makePart(clawModel, BALL, Vector3.new(0.46 * s, 0.4 * s, 0.46 * s), hub, lavaRed, M.Neon)
		makeWedge(clawModel, Vector3.new(0.16 * s, 0.26 * s, 0.44 * s), hub * CFrame.new(-side * 0.12 * s, 0.04 * s, -0.3 * s) * A(0, side * 0.24, 0), lavaGold, M.Neon)
		makeWedge(clawModel, Vector3.new(0.16 * s, 0.26 * s, 0.44 * s), hub * CFrame.new(side * 0.14 * s, 0.04 * s, -0.3 * s) * A(0, -side * 0.24, 0), lavaRed, M.Neon)
	end

	if withEffects then
		addLight(body, lavaRed, 10 * s, 1.35)
		addMinimalistAura(body, "CinderCrabEmbers", ColorSequence.new(lavaGold, lavaRed), 8, true)
	end
	return body
end

-- 3. ObsidianGolem (Epic): massive blocky obsidian golem with pulsing purple-orange neon magma cracks & swinging boulder arms
gooberBuilders.ObsidianGolem = function(model, s, withEffects)
	local obsDark = rgb(28, 22, 40)
	local obsMid = rgb(46, 36, 66)
	local magmaPurple = rgb(224, 72, 255)
	local magmaOrange = rgb(255, 118, 32)

	model:SetAttribute("AnimStyle", "GolemHeavy")

	local function markMagma(p: BasePart)
		p:SetAttribute("MagmaPulse", true)
		p:SetAttribute("BaseColor", p.Color)
	end

	-- Massive angular obsidian torso
	local body = makePart(model, BLOCK, Vector3.new(1.56 * s, 1.38 * s, 1.24 * s), CFrame.new(0, 0.14 * s, 0), obsDark, M.SmoothPlastic, 0, 0.18)
	makePart(model, BLOCK, Vector3.new(1.7 * s, 0.42 * s, 1.32 * s), CFrame.new(0, 0.62 * s, 0), obsMid, M.SmoothPlastic, 0, 0.16)

	-- Glowing purple-orange magma cracks across chest & back
	local crack1 = makePart(model, BLOCK, Vector3.new(1.62 * s, 0.14 * s, 1.28 * s), CFrame.new(0, 0.12 * s, 0) * A(0, 0, 0.18), magmaPurple, M.Neon)
	markMagma(crack1)
	local crack2 = makePart(model, BLOCK, Vector3.new(0.16 * s, 1.22 * s, 1.28 * s), CFrame.new(0.14 * s, 0.14 * s, 0) * A(0, 0, -0.22), magmaOrange, M.Neon)
	markMagma(crack2)
	local coreGem = makePart(model, BLOCK, Vector3.new(0.42 * s, 0.42 * s, 0.24 * s), CFrame.new(0, 0.18 * s, -0.58 * s) * A(0, 0, math.rad(45)), magmaOrange, M.Neon)
	markMagma(coreGem)

	-- Sculpted blocky obsidian head + glowing purple-orange eyes & jagged magma crown
	makePart(model, BLOCK, Vector3.new(0.96 * s, 0.68 * s, 0.92 * s), CFrame.new(0, 1.04 * s, -0.08 * s), obsDark, M.SmoothPlastic, 0, 0.2)
	addGlowingEyesFace(model, s, -0.55, 1.06, 0.24, magmaPurple, rgb(255, 224, 168), nil, false)
	for _, xOff in { -0.32, 0, 0.32 } do
		local cr = makeWedge(model, Vector3.new(0.2 * s, 0.26 * s, 0.44 * s), CFrame.new(xOff * s, 1.48 * s, 0.04 * s) * A(math.rad(78), 0, 0), if xOff == 0 then magmaOrange else magmaPurple, M.Neon)
		markMagma(cr)
	end

	-- Heavy obsidian pillar legs
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.52 * s, 0.56 * s, 0.62 * s), CFrame.new(side * 0.42 * s, -0.48 * s, 0), obsMid, M.SmoothPlastic, 0, 0.14)
		local knee = makePart(model, BLOCK, Vector3.new(0.56 * s, 0.1 * s, 0.66 * s), CFrame.new(side * 0.42 * s, -0.42 * s, 0), magmaPurple, M.Neon)
		markMagma(knee)
	end

	-- Heavy articulated boulder arms (child Models "GolemArm_L" & "GolemArm_R" for rhythmic arm swinging!)
	for _, side in { -1, 1 } do
		local armModel = Instance.new("Model")
		armModel.Name = if side < 0 then "GolemArm_L" else "GolemArm_R"
		local shoulderCf = CFrame.new(side * 0.98 * s, 0.52 * s, 0)
		armModel.Parent = model
		local aPivot = makePart(armModel, BALL, Vector3.one * (0.14 * s), shoulderCf, obsDark, M.SmoothPlastic, 1)
		aPivot.Name = "ArmPivot"
		armModel.PrimaryPart = aPivot

		makePart(armModel, BLOCK, Vector3.new(0.46 * s, 0.68 * s, 0.5 * s), shoulderCf * CFrame.new(side * 0.1 * s, -0.28 * s, 0), obsMid, M.SmoothPlastic, 0, 0.16)
		makePart(armModel, BLOCK, Vector3.new(0.58 * s, 0.58 * s, 0.62 * s), shoulderCf * CFrame.new(side * 0.12 * s, -0.78 * s, -0.06 * s), obsDark, M.SmoothPlastic, 0, 0.18)
		local fistGlow = makePart(armModel, BLOCK, Vector3.new(0.62 * s, 0.14 * s, 0.66 * s), shoulderCf * CFrame.new(side * 0.12 * s, -0.82 * s, -0.06 * s), magmaOrange, M.Neon)
		markMagma(fistGlow)
	end

	if withEffects then
		addLight(body, magmaPurple, 12.5 * s, 1.55)
		addMinimalistAura(
			body,
			"ObsidianGolemMagma",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 224, 148)),
				ColorSequenceKeypoint.new(0.45, magmaOrange),
				ColorSequenceKeypoint.new(1, magmaPurple),
			}),
			10,
			true
		)
	end
	return body
end

-- 4. BlazeHound (Legendary): volcanic wolf/hound with dark fur, blazing gold-orange mane & fiery wagging tail
gooberBuilders.BlazeHound = function(model, s, withEffects)
	local furDark = rgb(44, 32, 36)
	local furMid = rgb(68, 48, 52)
	local flameGold = rgb(255, 220, 56)
	local flameOrange = rgb(255, 112, 24)
	local flameRed = rgb(255, 52, 28)

	model:SetAttribute("AnimStyle", "HoundBounce")

	-- Athletic volcanic hound body
	local body = makePart(model, BALL, Vector3.new(1.06 * s, 0.94 * s, 1.48 * s), CFrame.new(0, 0.02 * s, 0.08 * s), furDark, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.72 * s, 0.56 * s, 0.96 * s), CFrame.new(0, -0.18 * s, 0.04 * s), furMid, M.SmoothPlastic)

	-- Blazing gold-orange flame mane collar around neck
	for i = 0, 7 do
		local ang = i * (math.pi * 2 / 8)
		local pos = Vector3.new(math.cos(ang) * 0.54 * s, 0.24 * s + math.sin(ang) * 0.48 * s, -0.5 * s)
		local col = if i % 2 == 0 then flameGold else flameOrange
		makeWedge(model, Vector3.new(0.24 * s, 0.34 * s, 0.52 * s), CFrame.new(pos) * A(math.rad(-24), 0, ang - math.pi * 0.5), col, M.Neon, 0.04)
	end

	-- Sculpted wolf head, snout, pointed ears & fierce glowing golden eyes
	makePart(model, BALL, Vector3.new(0.94 * s, 0.84 * s, 0.92 * s), CFrame.new(0, 0.42 * s, -0.74 * s), furDark, M.SmoothPlastic)
	makePart(model, BLOCK, Vector3.new(0.5 * s, 0.38 * s, 0.58 * s), CFrame.new(0, 0.28 * s, -1.18 * s), furMid, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.2 * s, 0.14 * s, 0.14 * s), CFrame.new(0, 0.36 * s, -1.46 * s), rgb(20, 16, 20), M.SmoothPlastic)
	addGlowingEyesFace(model, s, -1.18, 0.52, 0.24, flameGold, rgb(255, 255, 232), nil, false)
	for _, side in { -1, 1 } do
		makeWedge(model, Vector3.new(0.22 * s, 0.46 * s, 0.28 * s), CFrame.new(side * 0.34 * s, 0.92 * s, -0.68 * s) * A(0.12, 0, -side * 0.16), furDark, M.SmoothPlastic)
		makeWedge(model, Vector3.new(0.12 * s, 0.3 * s, 0.16 * s), CFrame.new(side * 0.34 * s, 0.9 * s, -0.74 * s) * A(0.12, 0, -side * 0.16), flameOrange, M.Neon)
	end

	-- 4 agile hound legs with glowing ember paws
	for _, side in { -1, 1 } do
		for _, zPos in { -0.44, 0.48 } do
			makePart(model, BLOCK, Vector3.new(0.26 * s, 0.56 * s, 0.28 * s), CFrame.new(side * 0.36 * s, -0.38 * s, zPos * s), furDark, M.SmoothPlastic)
			makePart(model, BALL, Vector3.new(0.3 * s, 0.2 * s, 0.34 * s), CFrame.new(side * 0.36 * s, -0.62 * s, (zPos - 0.06) * s), flameOrange, M.Neon)
		end
	end

	-- Blazing multi-piece flame tail (child Model "FoxTail" for energetic wagging!)
	local tailModel = Instance.new("Model")
	tailModel.Name = "FoxTail"
	local tailBase = CFrame.new(0, 0.18 * s, 0.78 * s)
	tailModel.Parent = model
	local tPivot = makePart(tailModel, BALL, Vector3.one * (0.12 * s), tailBase, flameOrange, M.Neon, 1)
	tPivot.Name = "TailPivot"
	tailModel.PrimaryPart = tPivot

	makePart(tailModel, BALL, Vector3.new(0.46 * s, 0.46 * s, 0.56 * s), tailBase * CFrame.new(0, 0.16 * s, 0.22 * s), flameRed, M.Neon)
	makePart(tailModel, BALL, Vector3.new(0.42 * s, 0.52 * s, 0.52 * s), tailBase * CFrame.new(0, 0.44 * s, 0.48 * s), flameOrange, M.Neon)
	makeWedge(tailModel, Vector3.new(0.28 * s, 0.44 * s, 0.62 * s), tailBase * CFrame.new(0, 0.74 * s, 0.62 * s) * A(math.rad(42), 0, 0), flameGold, M.Neon)

	if withEffects then
		addLight(body, flameGold, 13 * s, 1.7)
		addMinimalistAura(
			body,
			"BlazeHoundFlames",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 252, 206)),
				ColorSequenceKeypoint.new(0.45, flameGold),
				ColorSequenceKeypoint.new(1, flameRed),
			}),
			11,
			true
		)
	end
	return body
end

-- 5. EmberPhoenix (Legendary): royal firebird with golden beak, spread red/yellow neon wings & flame crest (flapping & hovering!)
gooberBuilders.EmberPhoenix = function(model, s, withEffects)
	local plumageRed = rgb(218, 42, 28)
	local plumageOrange = rgb(255, 118, 24)
	local neonGold = rgb(255, 232, 68)
	local royalGold = rgb(255, 198, 42)
	local flameWhite = rgb(255, 252, 214)

	model:SetAttribute("AnimStyle", "PhoenixFly")

	-- Regal bird body & golden chest plumage
	local body = makePart(model, BALL, Vector3.new(1.06 * s, 1.18 * s, 1.24 * s), CFrame.new(0, 0.08 * s, 0), plumageRed, M.SmoothPlastic, 0, 0.1)
	makePart(model, BALL, Vector3.new(0.74 * s, 0.78 * s, 0.42 * s), CFrame.new(0, 0.02 * s, -0.46 * s), royalGold, M.SmoothPlastic, 0, 0.2)

	-- Sculpted phoenix head, golden beak, radiant eyes & 3-plume flame crest
	makePart(model, BALL, Vector3.new(0.82 * s, 0.78 * s, 0.84 * s), CFrame.new(0, 0.76 * s, -0.26 * s), plumageRed, M.SmoothPlastic)
	makeWedge(model, Vector3.new(0.24 * s, 0.24 * s, 0.48 * s), CFrame.new(0, 0.68 * s, -0.82 * s) * A(math.rad(-12), math.pi, 0), royalGold, M.SmoothPlastic)
	addGlowingEyesFace(model, s, -0.66, 0.82, 0.22, neonGold, flameWhite, nil, false)
	-- Blazing 3-plume head crest
	makeWedge(model, Vector3.new(0.16 * s, 0.26 * s, 0.56 * s), CFrame.new(0, 1.26 * s, -0.14 * s) * A(math.rad(64), 0, 0), neonGold, M.Neon)
	makeWedge(model, Vector3.new(0.14 * s, 0.22 * s, 0.46 * s), CFrame.new(-0.18 * s, 1.18 * s, -0.06 * s) * A(math.rad(56), 0, math.rad(22)), plumageOrange, M.Neon)
	makeWedge(model, Vector3.new(0.14 * s, 0.22 * s, 0.46 * s), CFrame.new(0.18 * s, 1.18 * s, -0.06 * s) * A(math.rad(56), 0, math.rad(-22)), plumageOrange, M.Neon)

	-- Golden talons tucked underneath for flight
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.14 * s, 0.28 * s, 0.22 * s), CFrame.new(side * 0.24 * s, -0.52 * s, -0.08 * s), royalGold, M.SmoothPlastic)
	end

	-- Long flowing neon red/gold tail plumes
	for idx, xOff in { -0.24, 0, 0.24 } do
		local col = if idx == 2 then neonGold else plumageOrange
		makeWedge(model, Vector3.new(0.22 * s, 0.14 * s, 0.96 * s), CFrame.new(xOff * s, -0.08 * s, 0.94 * s) * A(math.rad(-14), xOff * 0.6, 0), col, M.Neon, 0.04)
	end

	-- Wide spread wings in red -> orange -> neon gold gradient (child Models "Wing_L" & "Wing_R" for smooth flapping!)
	for _, side in { -1, 1 } do
		local wingModel = Instance.new("Model")
		wingModel.Name = if side < 0 then "Wing_L" else "Wing_R"
		local wingBase = CFrame.new(side * 0.52 * s, 0.26 * s, 0.06 * s)
		wingModel.Parent = model
		local wPivot = makePart(wingModel, BALL, Vector3.one * (0.12 * s), wingBase, plumageRed, M.SmoothPlastic, 1)
		wPivot.Name = "WingPivot"
		wingModel.PrimaryPart = wPivot

		-- Inner red wing segment
		makePart(wingModel, BLOCK, Vector3.new(0.68 * s, 0.14 * s, 0.66 * s), wingBase * CFrame.new(side * 0.34 * s, 0.06 * s, 0.04 * s) * A(0, side * -0.12, side * 0.18), plumageRed, M.SmoothPlastic)
		-- Mid neon orange feathers
		makePart(wingModel, BLOCK, Vector3.new(0.66 * s, 0.11 * s, 0.54 * s), wingBase * CFrame.new(side * 0.88 * s, 0.18 * s, 0.1 * s) * A(0, side * -0.2, side * 0.24), plumageOrange, M.Neon, 0.04)
		-- Outer neon gold radiant wingtips
		makeWedge(wingModel, Vector3.new(0.12 * s, 0.44 * s, 0.64 * s), wingBase * CFrame.new(side * 1.36 * s, 0.3 * s, 0.16 * s) * A(0, side * math.rad(90), side * math.rad(16)), neonGold, M.Neon, 0.04)
	end

	if withEffects then
		addLight(body, neonGold, 14 * s, 1.8)
		addMinimalistAura(
			body,
			"EmberPhoenixAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, flameWhite),
				ColorSequenceKeypoint.new(0.4, neonGold),
				ColorSequenceKeypoint.new(0.75, plumageOrange),
				ColorSequenceKeypoint.new(1, plumageRed),
			}),
			12,
			true
		)
	end
	return body
end

-- 6. MagmaBeetle (Mythic): heavily armored volcanic beetle with giant glowing rocking horn & hot lava back seams
gooberBuilders.MagmaBeetle = function(model, s, withEffects)
	local armorDark = rgb(36, 22, 26)
	local armorMid = rgb(58, 34, 38)
	local lavaCrimson = rgb(255, 42, 46)
	local lavaHot = rgb(255, 168, 36)
	local lavaWhite = rgb(255, 244, 178)

	model:SetAttribute("AnimStyle", "BeetleCharge")

	-- Heavy domed volcanic beetle shell + glowing lava cracks along wing-case seam
	local body = makePart(model, BALL, Vector3.new(1.52 * s, 1.18 * s, 1.66 * s), CFrame.new(0, 0.02 * s, 0.1 * s), armorDark, M.SmoothPlastic, 0, 0.22)
	makePart(model, BLOCK, Vector3.new(0.14 * s, 0.92 * s, 1.68 * s), CFrame.new(0, 0.2 * s, 0.12 * s), lavaCrimson, M.Neon)
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.56 * s, 0.12 * s, 0.92 * s), CFrame.new(side * 0.42 * s, 0.46 * s, 0.24 * s) * A(0.15, side * 0.22, -side * 0.35), armorMid, M.SmoothPlastic, 0, 0.2)
		makePart(model, BLOCK, Vector3.new(0.48 * s, 0.1 * s, 0.14 * s), CFrame.new(side * 0.46 * s, 0.4 * s, 0.18 * s) * A(0, side * 0.3, -side * 0.3), lavaHot, M.Neon)
		makePart(model, BLOCK, Vector3.new(0.44 * s, 0.1 * s, 0.14 * s), CFrame.new(side * 0.44 * s, 0.32 * s, 0.48 * s) * A(0, -side * 0.25, -side * 0.32), lavaCrimson, M.Neon)
	end

	-- Armored head plate + fierce glowing ember eyes
	makePart(model, BLOCK, Vector3.new(1.06 * s, 0.72 * s, 0.68 * s), CFrame.new(0, -0.04 * s, -0.82 * s), armorMid, M.SmoothPlastic, 0, 0.18)
	addGlowingEyesFace(model, s, -1.17, 0.04, 0.28, lavaHot, lavaWhite, nil, false)

	-- 6 armored beetle legs
	for _, side in { -1, 1 } do
		for k = 1, 3 do
			local zOff = (-0.42 + (k - 1) * 0.46) * s
			makePart(model, BLOCK, Vector3.new(0.44 * s, 0.2 * s, 0.22 * s), CFrame.new(side * 0.8 * s, -0.28 * s, zOff) * A(0, 0, -side * 0.38), armorMid, M.SmoothPlastic)
			makePart(model, BLOCK, Vector3.new(0.2 * s, 0.42 * s, 0.2 * s), CFrame.new(side * 0.98 * s, -0.48 * s, zOff), armorDark, M.SmoothPlastic)
			makePart(model, BALL, Vector3.one * (0.14 * s), CFrame.new(side * 0.98 * s, -0.66 * s, zOff), lavaCrimson, M.Neon)
		end
	end

	-- Giant articulated glowing lava horn (child Model "BeetleHorn" for menacing forward/back rocking!)
	local hornModel = Instance.new("Model")
	hornModel.Name = "BeetleHorn"
	local hornBase = CFrame.new(0, 0.16 * s, -1.04 * s)
	hornModel.Parent = model
	local hPivot = makePart(hornModel, BALL, Vector3.one * (0.14 * s), hornBase, armorDark, M.SmoothPlastic, 1)
	hPivot.Name = "HornPivot"
	hornModel.PrimaryPart = hPivot

	makePart(hornModel, BLOCK, Vector3.new(0.34 * s, 0.34 * s, 0.56 * s), hornBase * CFrame.new(0, 0.12 * s, -0.26 * s) * A(math.rad(24), 0, 0), armorDark, M.SmoothPlastic, 0, 0.2)
	makeWedge(hornModel, Vector3.new(0.28 * s, 0.36 * s, 0.84 * s), hornBase * CFrame.new(0, 0.48 * s, -0.62 * s) * A(math.rad(56), 0, 0), lavaCrimson, M.Neon)
	makeWedge(hornModel, Vector3.new(0.18 * s, 0.24 * s, 0.52 * s), hornBase * CFrame.new(0, 0.86 * s, -0.78 * s) * A(math.rad(76), 0, 0), lavaHot, M.Neon)

	if withEffects then
		addLight(body, lavaCrimson, 14.5 * s, 1.8)
		addMinimalistAura(
			body,
			"MagmaBeetleSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, lavaWhite),
				ColorSequenceKeypoint.new(0.4, lavaHot),
				ColorSequenceKeypoint.new(1, lavaCrimson),
			}),
			12,
			true
		)
	end
	return body
end

-- 7. InfernoTiger (Mythic): predatory fiery tiger with orange-red fur, glowing-edged black stripes, yellow eyes & swishing tail
gooberBuilders.InfernoTiger = function(model, s, withEffects)
	local furOrange = rgb(238, 82, 22)
	local furRed = rgb(206, 46, 22)
	local furBelly = rgb(255, 218, 152)
	local stripeBlack = rgb(22, 16, 22)
	local emberEdge = rgb(255, 142, 32)
	local eyeYellow = rgb(255, 236, 52)
	local fangWhite = rgb(252, 250, 245)

	model:SetAttribute("AnimStyle", "TigerProwl")

	-- Muscular predatory tiger body & cream-gold underbelly
	local body = makePart(model, BALL, Vector3.new(1.14 * s, 0.96 * s, 1.56 * s), CFrame.new(0, 0.02 * s, 0.08 * s), furOrange, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.76 * s, 0.54 * s, 1.06 * s), CFrame.new(0, -0.22 * s, 0.04 * s), furBelly, M.SmoothPlastic)

	-- Crisp black tiger stripes with glowing ember edges across the back
	for _, zOff in { -0.26, 0.1, 0.44 } do
		makePart(model, CYL, Vector3.new(0.13 * s, 1.18 * s, 1.0 * s), CFrame.new(0, 0.06 * s, zOff * s) * A(0, math.pi * 0.5, 0), stripeBlack, M.SmoothPlastic)
		makePart(model, CYL, Vector3.new(0.05 * s, 1.2 * s, 1.02 * s), CFrame.new(0, 0.08 * s, (zOff - 0.06) * s) * A(0, math.pi * 0.5, 0), emberEdge, M.Neon)
	end

	-- Sculpted tiger head, cheek ruffs, muzzle, fangs, ears & piercing glowing yellow eyes
	makePart(model, BALL, Vector3.new(1.06 * s, 0.92 * s, 0.96 * s), CFrame.new(0, 0.36 * s, -0.78 * s), furRed, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.56 * s, 0.38 * s, 0.42 * s), CFrame.new(0, 0.16 * s, -1.24 * s), furBelly, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.22 * s, 0.14 * s, 0.14 * s), CFrame.new(0, 0.26 * s, -1.44 * s), stripeBlack, M.SmoothPlastic)
	-- Forehead black stripe crest
	makePart(model, BLOCK, Vector3.new(0.14 * s, 0.32 * s, 0.32 * s), CFrame.new(0, 0.72 * s, -1.04 * s), stripeBlack, M.SmoothPlastic)
	addGlowingEyesFace(model, s, -1.22, 0.46, 0.26, eyeYellow, rgb(255, 255, 232), nil, false)
	for _, side in { -1, 1 } do
		-- Rounded tiger ears
		makePart(model, BALL, Vector3.new(0.32 * s, 0.32 * s, 0.22 * s), CFrame.new(side * 0.42 * s, 0.8 * s, -0.72 * s), stripeBlack, M.SmoothPlastic)
		makePart(model, BALL, Vector3.new(0.18 * s, 0.18 * s, 0.14 * s), CFrame.new(side * 0.42 * s, 0.8 * s, -0.78 * s), emberEdge, M.Neon)
		-- Sharp white tiger fangs
		makeWedge(model, Vector3.new(0.09 * s, 0.2 * s, 0.1 * s), CFrame.new(side * 0.16 * s, 0.02 * s, -1.38 * s) * A(math.pi, 0, 0), fangWhite, M.SmoothPlastic)
	end

	-- 4 springy striped paws
	for _, side in { -1, 1 } do
		for _, zPos in { -0.44, 0.52 } do
			makePart(model, BLOCK, Vector3.new(0.3 * s, 0.56 * s, 0.32 * s), CFrame.new(side * 0.4 * s, -0.38 * s, zPos * s), furOrange, M.SmoothPlastic)
			makePart(model, BALL, Vector3.new(0.34 * s, 0.22 * s, 0.38 * s), CFrame.new(side * 0.4 * s, -0.62 * s, (zPos - 0.06) * s), stripeBlack, M.SmoothPlastic)
		end
	end

	-- Long swishing striped tiger tail with blazing tip (child Model "FoxTail")
	local tailModel = Instance.new("Model")
	tailModel.Name = "FoxTail"
	local tailBase = CFrame.new(0, 0.16 * s, 0.82 * s)
	tailModel.Parent = model
	local tPivot = makePart(tailModel, BALL, Vector3.one * (0.12 * s), tailBase, furOrange, M.SmoothPlastic, 1)
	tPivot.Name = "TailPivot"
	tailModel.PrimaryPart = tPivot

	local tSegs = {
		{ Vector3.new(0, 0.06, 0.26), furOrange, M.SmoothPlastic },
		{ Vector3.new(0, 0.18, 0.56), stripeBlack, M.SmoothPlastic },
		{ Vector3.new(0, 0.34, 0.84), furOrange, M.SmoothPlastic },
		{ Vector3.new(0, 0.48, 1.08), eyeYellow, M.Neon },
	}
	for _, seg in tSegs do
		makePart(tailModel, BALL, Vector3.new(0.24 * s, 0.24 * s, 0.36 * s), tailBase * CFrame.new((seg[1] :: Vector3) * s), seg[2] :: Color3, seg[3] :: Enum.Material)
	end

	if withEffects then
		addLight(body, emberEdge, 14.5 * s, 1.8)
		addMinimalistAura(
			body,
			"InfernoTigerAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, eyeYellow),
				ColorSequenceKeypoint.new(0.5, emberEdge),
				ColorSequenceKeypoint.new(1, furRed),
			}),
			12,
			true
		)
	end
	return body
end

-- 8. VolcanoDragon (SECRET): epic flagship volcanic dragon!
-- Dark obsidian scales with luminous white-gold & lava veins, huge spread wings, curved horns, blazing tail,
-- majestic soaring hover & slow powerful wingbeats + radiant Secret particle aura & PointLight.
gooberBuilders.VolcanoDragon = function(model, s, withEffects)
	local obsDark = rgb(26, 20, 34)
	local obsMid = rgb(44, 34, 56)
	local pureWhite = rgb(255, 255, 255)
	local radiantGold = rgb(255, 232, 118)
	local lavaOrange = rgb(255, 112, 28)

	model:SetAttribute("AnimStyle", "DragonSoar")

	-- Muscular obsidian dragon torso with luminous white-gold & lava chest plates
	local body = makePart(model, BALL, Vector3.new(1.36 * s, 1.18 * s, 1.72 * s), CFrame.new(0, 0.08 * s, 0.06 * s), obsDark, M.SmoothPlastic, 0, 0.22)
	-- Glowing white-gold & lava chest veins
	for i = 0, 3 do
		local col = if i % 2 == 0 then pureWhite else radiantGold
		makePart(model, BLOCK, Vector3.new(0.76 * s, 0.12 * s, 0.24 * s), CFrame.new(0, (-0.28 + i * 0.22) * s, -0.74 * s), col, M.Neon)
	end
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.1 * s, 0.72 * s, 1.24 * s), CFrame.new(side * 0.66 * s, 0.14 * s, 0.08 * s) * A(0.18, 0, -side * 0.22), lavaOrange, M.Neon)
		-- Dragon dorsal ridge spikes along spine
		makeWedge(model, Vector3.new(0.16 * s, 0.34 * s, 0.42 * s), CFrame.new(side * 0.14 * s, 0.72 * s, 0.12 * s) * A(math.rad(68), 0, -side * 0.12), pureWhite, M.Neon)
	end

	-- Arched obsidian dragon neck & fierce sculpted dragon head (-Z)
	makePart(model, BLOCK, Vector3.new(0.68 * s, 0.76 * s, 0.64 * s), CFrame.new(0, 0.62 * s, -0.68 * s) * A(-0.24, 0, 0), obsMid, M.SmoothPlastic, 0, 0.2)
	makePart(model, BLOCK, Vector3.new(0.92 * s, 0.68 * s, 0.96 * s), CFrame.new(0, 1.06 * s, -0.96 * s), obsDark, M.SmoothPlastic, 0, 0.22)
	makePart(model, BLOCK, Vector3.new(0.62 * s, 0.42 * s, 0.66 * s), CFrame.new(0, 0.94 * s, -1.52 * s), obsMid, M.SmoothPlastic, 0, 0.2)
	-- Glowing white-gold dragon snout vein & piercing eyes
	makePart(model, BLOCK, Vector3.new(0.16 * s, 0.1 * s, 0.56 * s), CFrame.new(0, 1.16 * s, -1.48 * s), radiantGold, M.Neon)
	addGlowingEyesFace(model, s, -1.45, 1.14, 0.28, pureWhite, radiantGold, nil, false)

	-- Dramatic curved dragon horns sweeping up and back (obsidian base -> radiant white-gold neon tips)
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.18 * s, 0.46 * s, 0.18 * s), CFrame.new(side * 0.34 * s, 1.48 * s, -0.78 * s) * A(math.rad(-26), 0, -side * math.rad(22)), obsMid, M.SmoothPlastic)
		makeWedge(model, Vector3.new(0.16 * s, 0.22 * s, 0.68 * s), CFrame.new(side * 0.48 * s, 1.82 * s, -0.56 * s) * A(math.rad(48), 0, -side * math.rad(26)), pureWhite, M.Neon)
		-- Glowing lava cheek spines
		makeWedge(model, Vector3.new(0.12 * s, 0.18 * s, 0.38 * s), CFrame.new(side * 0.52 * s, 0.96 * s, -0.94 * s) * A(0, side * math.rad(68), 0), lavaOrange, M.Neon)
	end

	-- Armored dragon claws/legs tucked heroically beneath the body
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.34 * s, 0.46 * s, 0.44 * s), CFrame.new(side * 0.48 * s, -0.46 * s, -0.32 * s) * A(0.22, 0, 0), obsMid, M.SmoothPlastic)
		makePart(model, BLOCK, Vector3.new(0.36 * s, 0.18 * s, 0.34 * s), CFrame.new(side * 0.48 * s, -0.66 * s, -0.52 * s), radiantGold, M.Neon)
		makePart(model, BLOCK, Vector3.new(0.36 * s, 0.44 * s, 0.48 * s), CFrame.new(side * 0.5 * s, -0.44 * s, 0.46 * s) * A(-0.18, 0, 0), obsMid, M.SmoothPlastic)
	end

	-- Massive spread dragon wings (child Models "Wing_L" & "Wing_R" for slow, powerful soaring wingbeats!)
	for _, side in { -1, 1 } do
		local wingModel = Instance.new("Model")
		wingModel.Name = if side < 0 then "Wing_L" else "Wing_R"
		local wingBase = CFrame.new(side * 0.64 * s, 0.46 * s, 0.04 * s)
		wingModel.Parent = model
		local wPivot = makePart(wingModel, BALL, Vector3.one * (0.14 * s), wingBase, obsDark, M.SmoothPlastic, 1)
		wPivot.Name = "WingPivot"
		wingModel.PrimaryPart = wPivot

		-- Obsidian wing bone spar
		makePart(wingModel, BLOCK, Vector3.new(1.56 * s, 0.18 * s, 0.2 * s), wingBase * CFrame.new(side * 0.78 * s, 0.34 * s, 0.06 * s) * A(0, side * -0.14, side * 0.32), obsDark, M.SmoothPlastic, 0, 0.22)
		makePart(wingModel, BLOCK, Vector3.new(0.92 * s, 0.14 * s, 0.16 * s), wingBase * CFrame.new(side * 1.82 * s, 0.44 * s, 0.22 * s) * A(0, side * -0.24, side * -0.18), obsMid, M.SmoothPlastic)
		-- Luminous white-gold & lava glowing wing membranes
		makePart(wingModel, BLOCK, Vector3.new(1.36 * s, 0.08 * s, 0.88 * s), wingBase * CFrame.new(side * 0.74 * s, 0.12 * s, 0.42 * s) * A(0.1, side * -0.16, side * 0.24), lavaOrange, M.Neon, 0.12)
		makePart(wingModel, BLOCK, Vector3.new(0.96 * s, 0.08 * s, 0.72 * s), wingBase * CFrame.new(side * 1.66 * s, 0.2 * s, 0.56 * s) * A(0.12, side * -0.24, side * -0.12), radiantGold, M.Neon, 0.08)
		-- Radiant white-gold wingtip claw & energy edge
		makeWedge(wingModel, Vector3.new(0.14 * s, 0.24 * s, 0.56 * s), wingBase * CFrame.new(side * 1.48 * s, 0.68 * s, -0.02 * s) * A(math.rad(68), 0, -side * 0.3), pureWhite, M.Neon)
		makePart(wingModel, BLOCK, Vector3.new(1.58 * s, 0.09 * s, 0.1 * s), wingBase * CFrame.new(side * 0.78 * s, 0.44 * s, 0.04 * s) * A(0, side * -0.14, side * 0.32), pureWhite, M.Neon)
	end

	-- Blazing spiked dragon tail (child Model "VolcanoTail")
	local tailModel = Instance.new("Model")
	tailModel.Name = "VolcanoTail"
	local tailBase = CFrame.new(0, -0.04 * s, 0.88 * s)
	tailModel.Parent = model
	local tPivot = makePart(tailModel, BALL, Vector3.one * (0.14 * s), tailBase, obsDark, M.SmoothPlastic, 1)
	tPivot.Name = "TailPivot"
	tailModel.PrimaryPart = tPivot

	local dTailSegs = {
		{ Vector3.new(0, -0.02, 0.34), Vector3.new(0.56, 0.48, 0.6), obsDark, M.SmoothPlastic },
		{ Vector3.new(0, 0.06, 0.82), Vector3.new(0.42, 0.38, 0.54), obsMid, M.SmoothPlastic },
		{ Vector3.new(0, 0.22, 1.24), Vector3.new(0.3, 0.28, 0.48), lavaOrange, M.Neon },
	}
	for _, seg in dTailSegs do
		makePart(tailModel, BALL, (seg[2] :: Vector3) * s, tailBase * CFrame.new((seg[1] :: Vector3) * s), seg[3] :: Color3, seg[4] :: Enum.Material)
	end
	makeWedge(tailModel, Vector3.new(0.36 * s, 0.26 * s, 0.64 * s), tailBase * CFrame.new(0, 0.42 * s, 1.62 * s) * A(math.rad(24), 0, 0), pureWhite, M.Neon)

	if withEffects then
		addLight(body, pureWhite, 19 * s, 2.3)
		addMinimalistAura(
			body,
			"VolcanoDragonSecretSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, pureWhite),
				ColorSequenceKeypoint.new(0.35, radiantGold),
				ColorSequenceKeypoint.new(0.75, lavaOrange),
				ColorSequenceKeypoint.new(1, pureWhite),
			}),
			14,
			true
		)
		-- Secondary rising ember & luminous glow aura so the Secret dragon feels truly special
		local embers = Instance.new("ParticleEmitter")
		embers.Name = "VolcanoDragonSecretEmbers"
		embers.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, pureWhite),
			ColorSequenceKeypoint.new(0.45, radiantGold),
			ColorSequenceKeypoint.new(1, lavaOrange),
		})
		embers.LightEmission = 1
		embers.LightInfluence = 0
		embers.Rate = 18
		embers.Lifetime = NumberRange.new(1.0, 1.8)
		embers.Speed = NumberRange.new(1.2, 2.8)
		embers.SpreadAngle = Vector2.new(160, 160)
		embers.Drag = 1.4
		embers.Acceleration = Vector3.new(0, 1.8, 0)
		embers.RotSpeed = NumberRange.new(-140, 140)
		embers.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22 * s),
			NumberSequenceKeypoint.new(0.55, 0.14 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		embers.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.7, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		embers.Shape = Enum.ParticleEmitterShape.Sphere
		embers.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		embers.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		embers.Parent = body
	end
	return body
end

-- ============================================================================
-- 8 HANDCRAFTED ZONE 5 (COSMIC) GOOBER BUILDERS
-- ============================================================================

-- 1. AstroSlime (Rare): cute cosmic slime inside a translucent light-blue astronaut helmet, glowing mini stars inside body, big eyes
gooberBuilders.AstroSlime = function(model, s, withEffects)
	local slimeOuter = rgb(58, 178, 255)
	local slimeCore = rgb(118, 224, 255)
	local helmetGlass = rgb(168, 238, 255)
	local suitWhite = rgb(242, 248, 255)
	local starGold = rgb(255, 242, 118)
	local starCyan = rgb(120, 252, 255)

	model:SetAttribute("AnimStyle", "SlimeBounce")

	-- Translucent jelly slime body + soft glowing inner slime core
	local body = makePart(model, BALL, Vector3.new(1.34 * s, 1.16 * s, 1.32 * s), CFrame.new(0, -0.02 * s, 0), slimeOuter, M.SmoothPlastic, 0.24, 0.14)
	makePart(model, BALL, Vector3.new(0.86 * s, 0.72 * s, 0.84 * s), CFrame.new(0, -0.04 * s, 0), slimeCore, M.Neon, 0.28)
	-- Cute flattened slime puddle base
	makePart(model, CYL, Vector3.new(0.18 * s, 1.44 * s, 1.42 * s), CFrame.new(0, -0.54 * s, 0) * A(0, 0, math.pi * 0.5), slimeOuter, M.SmoothPlastic, 0.16)

	-- Tiny glowing stars suspended inside the slime body
	local innerStars = {
		{ Vector3.new(-0.28, 0.16, 0.18), starGold },
		{ Vector3.new(0.30, -0.10, 0.14), starCyan },
		{ Vector3.new(0.06, 0.26, -0.14), rgb(255, 255, 255) },
		{ Vector3.new(-0.22, -0.22, -0.18), starCyan },
		{ Vector3.new(0.24, 0.20, -0.08), starGold },
	}
	for i, sp in innerStars do
		makePart(model, BLOCK, Vector3.one * (0.14 * s), CFrame.new((sp[1] :: Vector3) * s) * A(0.78 * i, 0.78 * i, 0.35 * i), sp[2] :: Color3, M.Neon)
	end

	-- Big kawaii eyes & rosy cheeks
	addCuteFace(model, s, -0.58, 0.06, 0.27, rgb(148, 240, 255))

	-- Translucent sky-blue astronaut dome helmet + white suit collar ring + little glowing antenna
	makePart(model, BALL, Vector3.new(1.66 * s, 1.54 * s, 1.62 * s), CFrame.new(0, 0.14 * s, 0), helmetGlass, M.Glass, 0.58, 0.25)
	makePart(model, CYL, Vector3.new(0.2 * s, 1.48 * s, 1.48 * s), CFrame.new(0, -0.42 * s, 0) * A(0, 0, math.pi * 0.5), suitWhite, M.SmoothPlastic)
	-- Little side ear-comms pods on the helmet
	for _, side in { -1, 1 } do
		makePart(model, CYL, Vector3.new(0.18 * s, 0.42 * s, 0.42 * s), CFrame.new(side * 0.82 * s, 0.14 * s, 0), suitWhite, M.SmoothPlastic)
		makePart(model, BALL, Vector3.one * (0.18 * s), CFrame.new(side * 0.9 * s, 0.14 * s, 0), starCyan, M.Neon)
	end
	-- Top antenna with glowing star beacon
	makePart(model, BLOCK, Vector3.new(0.09 * s, 0.38 * s, 0.09 * s), CFrame.new(0, 1.04 * s, 0) * A(0, 0, -0.12), suitWhite, M.SmoothPlastic)
	makePart(model, BALL, Vector3.one * (0.22 * s), CFrame.new(0.04 * s, 1.26 * s, 0), starGold, M.Neon)

	if withEffects then
		addLight(body, starCyan, 10.5 * s, 1.35)
		addMinimalistAura(
			body,
			"AstroSlimeStars",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 255, 255)),
				ColorSequenceKeypoint.new(0.5, starCyan),
				ColorSequenceKeypoint.new(1, slimeOuter),
			}),
			8,
			true
		)
	end
	return body
end

-- 2. StarFox (Epic): cosmic navy-violet fox with large glowing ears and fluffy neon comet tail
gooberBuilders.StarFox = function(model, s, withEffects)
	local furNavy = rgb(44, 30, 102)
	local furViolet = rgb(98, 46, 178)
	local furBelly = rgb(212, 186, 255)
	local cometPink = rgb(255, 82, 214)
	local cometMagenta = rgb(212, 46, 255)
	local cometWhite = rgb(255, 232, 255)

	model:SetAttribute("AnimStyle", "HoundBounce")

	-- Sleek cosmic fox torso & soft lavender chest
	local body = makePart(model, BALL, Vector3.new(1.06 * s, 0.94 * s, 1.44 * s), CFrame.new(0, 0.02 * s, 0.06 * s), furNavy, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.72 * s, 0.62 * s, 0.42 * s), CFrame.new(0, -0.02 * s, -0.56 * s), furBelly, M.SmoothPlastic)

	-- Sculpted fox head, pointed muzzle, nose & luminous pink-white eyes
	makePart(model, BALL, Vector3.new(0.98 * s, 0.88 * s, 0.92 * s), CFrame.new(0, 0.46 * s, -0.68 * s), furViolet, M.SmoothPlastic)
	makeWedge(model, Vector3.new(0.42 * s, 0.32 * s, 0.48 * s), CFrame.new(0, 0.34 * s, -1.24 * s) * A(0, math.pi, 0), furBelly, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.16 * s, 0.12 * s, 0.12 * s), CFrame.new(0, 0.36 * s, -1.48 * s), rgb(24, 16, 42), M.SmoothPlastic)
	-- Glowing forehead star gem
	makePart(model, BLOCK, Vector3.one * (0.18 * s), CFrame.new(0, 0.72 * s, -1.08 * s) * A(0.78, 0.78, 0), cometWhite, M.Neon)
	addGlowingEyesFace(model, s, -1.12, 0.52, 0.24, cometPink, cometWhite, rgb(255, 134, 224), false)

	-- Big cosmic fox ears with glowing neon magenta inner glow
	for _, side in { -1, 1 } do
		makeWedge(model, Vector3.new(0.28 * s, 0.64 * s, 0.36 * s), CFrame.new(side * 0.4 * s, 1.06 * s, -0.64 * s) * A(0.1, side * -0.25, -side * 0.22), furNavy, M.SmoothPlastic)
		makeWedge(model, Vector3.new(0.16 * s, 0.46 * s, 0.22 * s), CFrame.new(side * 0.4 * s, 1.04 * s, -0.74 * s) * A(0.1, side * -0.25, -side * 0.22), cometPink, M.Neon)
	end

	-- 4 agile paws with glowing star tips
	for _, side in { -1, 1 } do
		for _, zPos in { -0.36, 0.44 } do
			makePart(model, BLOCK, Vector3.new(0.24 * s, 0.52 * s, 0.26 * s), CFrame.new(side * 0.34 * s, -0.36 * s, zPos * s), furNavy, M.SmoothPlastic)
			makePart(model, BALL, Vector3.new(0.28 * s, 0.18 * s, 0.32 * s), CFrame.new(side * 0.34 * s, -0.6 * s, (zPos - 0.05) * s), cometPink, M.Neon)
		end
	end

	-- Fluffy glowing comet tail (child Model "FoxTail" for lively wagging!)
	local tailModel = Instance.new("Model")
	tailModel.Name = "FoxTail"
	local tailBase = CFrame.new(0, 0.14 * s, 0.74 * s)
	tailModel.Parent = model
	local tPivot = makePart(tailModel, BALL, Vector3.one * (0.12 * s), tailBase, cometMagenta, M.Neon, 1)
	tPivot.Name = "TailPivot"
	tailModel.PrimaryPart = tPivot

	makePart(tailModel, BALL, Vector3.new(0.48 * s, 0.48 * s, 0.58 * s), tailBase * CFrame.new(0, 0.12 * s, 0.26 * s), furViolet, M.SmoothPlastic)
	makePart(tailModel, BALL, Vector3.new(0.56 * s, 0.56 * s, 0.66 * s), tailBase * CFrame.new(0, 0.34 * s, 0.62 * s), cometMagenta, M.Neon, 0.06)
	makePart(tailModel, BALL, Vector3.new(0.46 * s, 0.48 * s, 0.58 * s), tailBase * CFrame.new(0, 0.56 * s, 0.96 * s), cometPink, M.Neon, 0.04)
	makeWedge(tailModel, Vector3.new(0.3 * s, 0.36 * s, 0.58 * s), tailBase * CFrame.new(0, 0.74 * s, 1.28 * s) * A(math.rad(28), 0, 0), cometWhite, M.Neon)

	if withEffects then
		addLight(body, cometPink, 12 * s, 1.55)
		addMinimalistAura(
			body,
			"StarFoxCometDust",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, cometWhite),
				ColorSequenceKeypoint.new(0.45, cometPink),
				ColorSequenceKeypoint.new(1, cometMagenta),
			}),
			10,
			true
		)
	end
	return body
end

-- 3. SolarLion (Legendary): proud golden cosmic lion with blazing sun-ray neon mane & regal posture
gooberBuilders.SolarLion = function(model, s, withEffects)
	local furGold = rgb(246, 186, 44)
	local furDeep = rgb(208, 134, 24)
	local furCream = rgb(255, 232, 152)
	local sunNeon = rgb(255, 232, 74)
	local sunOrange = rgb(255, 146, 28)
	local sunWhite = rgb(255, 252, 214)

	model:SetAttribute("AnimStyle", "LionMajestic")

	-- Regal muscular lion torso & cream chest
	local body = makePart(model, BALL, Vector3.new(1.22 * s, 1.06 * s, 1.58 * s), CFrame.new(0, 0.06 * s, 0.08 * s), furGold, M.SmoothPlastic, 0, 0.1)
	makePart(model, BALL, Vector3.new(0.84 * s, 0.68 * s, 0.5 * s), CFrame.new(0, -0.02 * s, -0.62 * s), furCream, M.SmoothPlastic)

	-- Noble lion head, muzzle, nose, ears & radiant solar eyes
	makePart(model, BALL, Vector3.new(1.02 * s, 0.96 * s, 0.96 * s), CFrame.new(0, 0.56 * s, -0.78 * s), furGold, M.SmoothPlastic, 0, 0.1)
	makePart(model, BALL, Vector3.new(0.56 * s, 0.38 * s, 0.42 * s), CFrame.new(0, 0.38 * s, -1.24 * s), furCream, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.22 * s, 0.14 * s, 0.14 * s), CFrame.new(0, 0.48 * s, -1.44 * s), rgb(96, 42, 18), M.SmoothPlastic)
	addGlowingEyesFace(model, s, -1.24, 0.66, 0.25, sunWhite, sunNeon, nil, false)
	for _, side in { -1, 1 } do
		makePart(model, BALL, Vector3.new(0.3 * s, 0.3 * s, 0.22 * s), CFrame.new(side * 0.42 * s, 1.02 * s, -0.74 * s), furDeep, M.SmoothPlastic)
	end

	-- Blazing radial sun-ray mane (12 glowing neon rays with gentle pulse!)
	local maneCenter = Vector3.new(0, 0.56 * s, -0.62 * s)
	for i = 0, 11 do
		local ang = i * (math.pi * 2 / 12)
		local dir = Vector3.new(math.cos(ang), math.sin(ang), 0)
		local rayCol = if i % 2 == 0 then sunNeon else sunOrange
		local rayLen = (if i % 2 == 0 then 0.66 else 0.52) * s
		local rayPos = maneCenter + dir * (0.64 * s)
		local ray = makeWedge(
			model,
			Vector3.new(0.22 * s, 0.24 * s, rayLen),
			CFrame.lookAt(rayPos, rayPos + dir),
			rayCol,
			M.Neon,
			0.04
		)
		ray:SetAttribute("MagmaPulse", true)
		ray:SetAttribute("BaseColor", rayCol)
	end

	-- 4 proud golden lion paws
	for _, side in { -1, 1 } do
		for _, zPos in { -0.44, 0.52 } do
			makePart(model, BLOCK, Vector3.new(0.32 * s, 0.58 * s, 0.34 * s), CFrame.new(side * 0.42 * s, -0.38 * s, zPos * s), furGold, M.SmoothPlastic)
			makePart(model, BALL, Vector3.new(0.36 * s, 0.22 * s, 0.4 * s), CFrame.new(side * 0.42 * s, -0.64 * s, (zPos - 0.06) * s), furDeep, M.SmoothPlastic)
		end
	end

	-- Regal lion tail with blazing solar tuft (child Model "FoxTail")
	local tailModel = Instance.new("Model")
	tailModel.Name = "FoxTail"
	local tailBase = CFrame.new(0, 0.14 * s, 0.84 * s)
	tailModel.Parent = model
	local tPivot = makePart(tailModel, BALL, Vector3.one * (0.12 * s), tailBase, furGold, M.SmoothPlastic, 1)
	tPivot.Name = "TailPivot"
	tailModel.PrimaryPart = tPivot

	makePart(tailModel, BLOCK, Vector3.new(0.16 * s, 0.16 * s, 0.72 * s), tailBase * CFrame.new(0, 0.14 * s, 0.34 * s) * A(math.rad(22), 0, 0), furDeep, M.SmoothPlastic)
	makePart(tailModel, BALL, Vector3.new(0.38 * s, 0.38 * s, 0.44 * s), tailBase * CFrame.new(0, 0.32 * s, 0.74 * s), sunNeon, M.Neon)

	if withEffects then
		addLight(body, sunNeon, 14 * s, 1.8)
		addMinimalistAura(
			body,
			"SolarLionSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, sunWhite),
				ColorSequenceKeypoint.new(0.45, sunNeon),
				ColorSequenceKeypoint.new(1, sunOrange),
			}),
			12,
			true
		)
	end
	return body
end

-- 4. NebulaOwl (Mythic #1): mystical nebula owl in violet-turquoise feathers, glowing golden eyes & star-dusted spread wings
gooberBuilders.NebulaOwl = function(model, s, withEffects)
	local featherViolet = rgb(92, 42, 168)
	local featherDeep = rgb(52, 24, 112)
	local featherTeal = rgb(44, 218, 212)
	local eyeGold = rgb(255, 224, 56)
	local starWhite = rgb(255, 252, 224)

	model:SetAttribute("AnimStyle", "OwlHover")

	-- Plump mystical owl torso & shimmering turquoise belly plumage
	local body = makePart(model, BALL, Vector3.new(1.18 * s, 1.28 * s, 1.14 * s), CFrame.new(0, 0.06 * s, 0), featherViolet, M.SmoothPlastic, 0, 0.1)
	makePart(model, BALL, Vector3.new(0.82 * s, 0.88 * s, 0.42 * s), CFrame.new(0, -0.02 * s, -0.44 * s), featherTeal, M.SmoothPlastic)

	-- Owl head, facial disc, golden beak, large glowing golden eyes & feathered ear tufts
	makePart(model, BALL, Vector3.new(1.06 * s, 0.88 * s, 0.96 * s), CFrame.new(0, 0.78 * s, -0.1 * s), featherDeep, M.SmoothPlastic)
	makeWedge(model, Vector3.new(0.22 * s, 0.24 * s, 0.34 * s), CFrame.new(0, 0.68 * s, -0.66 * s) * A(math.rad(-22), math.pi, 0), eyeGold, M.SmoothPlastic)
	addGlowingEyesFace(model, s, -0.56, 0.84, 0.26, eyeGold, starWhite, nil, false)
	for _, side in { -1, 1 } do
		-- Swept feathered owl ear tufts
		makeWedge(model, Vector3.new(0.18 * s, 0.44 * s, 0.32 * s), CFrame.new(side * 0.44 * s, 1.24 * s, -0.06 * s) * A(0.1, side * -0.2, -side * 0.42), featherTeal, M.Neon)
		-- Golden talons tucked underneath
		makePart(model, BLOCK, Vector3.new(0.16 * s, 0.28 * s, 0.24 * s), CFrame.new(side * 0.26 * s, -0.58 * s, -0.08 * s), eyeGold, M.SmoothPlastic)
	end

	-- Nebula tail feathers
	for idx, xOff in { -0.22, 0, 0.22 } do
		local col = if idx == 2 then featherTeal else featherDeep
		makeWedge(model, Vector3.new(0.24 * s, 0.14 * s, 0.72 * s), CFrame.new(xOff * s, -0.26 * s, 0.72 * s) * A(math.rad(-18), xOff * 0.5, 0), col, if idx == 2 then M.Neon else M.SmoothPlastic)
	end

	-- Spread star-dusted nebula wings (child Models "Wing_L" & "Wing_R" for smooth flapping!)
	for _, side in { -1, 1 } do
		local wingModel = Instance.new("Model")
		wingModel.Name = if side < 0 then "Wing_L" else "Wing_R"
		local wingBase = CFrame.new(side * 0.58 * s, 0.22 * s, 0.04 * s)
		wingModel.Parent = model
		local wPivot = makePart(wingModel, BALL, Vector3.one * (0.12 * s), wingBase, featherDeep, M.SmoothPlastic, 1)
		wPivot.Name = "WingPivot"
		wingModel.PrimaryPart = wPivot

		makePart(wingModel, BLOCK, Vector3.new(0.76 * s, 0.14 * s, 0.72 * s), wingBase * CFrame.new(side * 0.38 * s, 0.06 * s, 0.04 * s) * A(0, side * -0.1, side * 0.16), featherViolet, M.SmoothPlastic)
		makePart(wingModel, BLOCK, Vector3.new(0.68 * s, 0.11 * s, 0.58 * s), wingBase * CFrame.new(side * 0.94 * s, 0.18 * s, 0.1 * s) * A(0, side * -0.18, side * 0.22), featherTeal, M.Neon, 0.06)
		makeWedge(wingModel, Vector3.new(0.12 * s, 0.42 * s, 0.58 * s), wingBase * CFrame.new(side * 1.42 * s, 0.28 * s, 0.16 * s) * A(0, side * math.rad(90), side * math.rad(14)), eyeGold, M.Neon, 0.04)
		-- Tiny glowing star-dust dots on the wing surface
		makePart(wingModel, BLOCK, Vector3.one * (0.11 * s), wingBase * CFrame.new(side * 0.48 * s, 0.16 * s, 0.02 * s) * A(0.78, 0.78, 0), starWhite, M.Neon)
		makePart(wingModel, BLOCK, Vector3.one * (0.1 * s), wingBase * CFrame.new(side * 0.86 * s, 0.26 * s, -0.06 * s) * A(0.78, 0.78, 0), starWhite, M.Neon)
	end

	if withEffects then
		addLight(body, featherTeal, 15 * s, 1.85)
		addMinimalistAura(
			body,
			"NebulaOwlStardust",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, starWhite),
				ColorSequenceKeypoint.new(0.4, featherTeal),
				ColorSequenceKeypoint.new(0.8, featherViolet),
				ColorSequenceKeypoint.new(1, eyeGold),
			}),
			12,
			true
		)
	end
	return body
end

-- 5. VoidShark (Mythic #2, +20% more Cash/s than Nebula Owl): predatory dark-navy shark with neon cyan-violet gills, sharp teeth & dorsal fin
gooberBuilders.VoidShark = function(model, s, withEffects)
	local armorNavy = rgb(22, 32, 76)
	local armorDeep = rgb(14, 20, 52)
	local bellySlate = rgb(58, 74, 134)
	local neonCyan = rgb(52, 242, 255)
	local neonViolet = rgb(168, 72, 255)
	local toothWhite = rgb(252, 254, 255)

	model:SetAttribute("AnimStyle", "SharkSwim")

	-- Sleek hydrodynamic armored void-shark body + lighter armored underbelly
	local body = makePart(model, BALL, Vector3.new(1.16 * s, 1.02 * s, 2.02 * s), CFrame.new(0, 0.08 * s, 0), armorNavy, M.SmoothPlastic, 0, 0.2)
	makePart(model, BALL, Vector3.new(0.86 * s, 0.48 * s, 1.54 * s), CFrame.new(0, -0.24 * s, -0.04 * s), bellySlate, M.SmoothPlastic)

	-- Predatory tapered snout + menacing jaw + sharp white teeth
	makeWedge(model, Vector3.new(0.94 * s, 0.56 * s, 0.86 * s), CFrame.new(0, 0.22 * s, -1.26 * s) * A(0, math.pi, 0), armorNavy, M.SmoothPlastic, 0)
	makePart(model, BLOCK, Vector3.new(0.82 * s, 0.22 * s, 0.62 * s), CFrame.new(0, -0.14 * s, -1.16 * s), armorDeep, M.SmoothPlastic)
	-- Row of sharp white shark teeth
	for i = -2, 2 do
		makeWedge(model, Vector3.new(0.11 * s, 0.18 * s, 0.12 * s), CFrame.new(i * 0.16 * s, -0.02 * s, -1.46 * s) * A(math.pi, 0, 0), toothWhite, M.SmoothPlastic)
	end
	-- Piercing neon cyan predator eyes
	addGlowingEyesFace(model, s, -1.24, 0.24, 0.38, neonCyan, toothWhite, nil, false)

	-- Glowing neon cyan & violet gill slits along both sides
	for _, side in { -1, 1 } do
		for g = 0, 2 do
			local gCol = if g == 1 then neonViolet else neonCyan
			makePart(model, BLOCK, Vector3.new(0.08 * s, 0.34 * s, 0.1 * s), CFrame.new(side * 0.58 * s, 0.06 * s, (-0.42 + g * 0.22) * s) * A(0.15, 0, 0), gCol, M.Neon)
		end
		-- Swept pectoral fins with neon leading edge
		makeWedge(model, Vector3.new(0.14 * s, 0.52 * s, 0.78 * s), CFrame.new(side * 0.84 * s, -0.18 * s, -0.14 * s) * A(0, side * math.rad(72), -side * math.rad(68)), armorDeep, M.SmoothPlastic)
		makePart(model, BLOCK, Vector3.new(0.66 * s, 0.08 * s, 0.1 * s), CFrame.new(side * 0.82 * s, -0.16 * s, -0.44 * s) * A(0, side * -0.28, -side * 0.22), neonCyan, M.Neon)
	end

	-- Iconic tall dorsal fin with glowing violet energy spine
	makeWedge(model, Vector3.new(0.16 * s, 0.88 * s, 0.76 * s), CFrame.new(0, 0.88 * s, 0.08 * s) * A(math.rad(-14), 0, 0), armorDeep, M.SmoothPlastic)
	makePart(model, BLOCK, Vector3.new(0.09 * s, 0.74 * s, 0.12 * s), CFrame.new(0, 0.86 * s, -0.14 * s) * A(math.rad(-26), 0, 0), neonViolet, M.Neon)

	-- Articulated swishing crescent shark tail (child Model "VolcanoTail")
	local tailModel = Instance.new("Model")
	tailModel.Name = "VolcanoTail"
	local tailBase = CFrame.new(0, 0.08 * s, 0.98 * s)
	tailModel.Parent = model
	local tPivot = makePart(tailModel, BALL, Vector3.one * (0.14 * s), tailBase, armorNavy, M.SmoothPlastic, 1)
	tPivot.Name = "TailPivot"
	tailModel.PrimaryPart = tPivot

	makePart(tailModel, BALL, Vector3.new(0.56 * s, 0.52 * s, 0.76 * s), tailBase * CFrame.new(0, 0, 0.34 * s), armorNavy, M.SmoothPlastic)
	makeWedge(tailModel, Vector3.new(0.14 * s, 0.78 * s, 0.56 * s), tailBase * CFrame.new(0, 0.38 * s, 0.84 * s) * A(math.rad(-24), 0, 0), armorDeep, M.SmoothPlastic)
	makeWedge(tailModel, Vector3.new(0.14 * s, 0.56 * s, 0.44 * s), tailBase * CFrame.new(0, -0.26 * s, 0.8 * s) * A(math.rad(204), 0, 0), armorDeep, M.SmoothPlastic)
	makePart(tailModel, BLOCK, Vector3.new(0.08 * s, 0.96 * s, 0.1 * s), tailBase * CFrame.new(0, 0.08 * s, 0.98 * s), neonCyan, M.Neon)

	if withEffects then
		addLight(body, neonCyan, 15 * s, 1.85)
		addMinimalistAura(
			body,
			"VoidSharkAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, toothWhite),
				ColorSequenceKeypoint.new(0.45, neonCyan),
				ColorSequenceKeypoint.new(1, neonViolet),
			}),
			12,
			false
		)
	end
	return body
end

-- 6. GalaxyGolem (Cosmic): mighty dark cosmic rock guardian with floating neon violet energy core, heavy arms & orbiting shoulder stones
gooberBuilders.GalaxyGolem = function(model, s, withEffects)
	local rockDark = rgb(32, 22, 56)
	local rockMid = rgb(54, 38, 88)
	local coreViolet = rgb(168, 62, 255)
	local coreBright = rgb(224, 152, 255)
	local starCyan = rgb(98, 246, 255)

	model:SetAttribute("AnimStyle", "GolemHeavy")

	-- Floating radiant violet galaxy energy core at the center of the chest
	local body = makePart(model, BALL, Vector3.new(0.96 * s, 0.96 * s, 0.96 * s), CFrame.new(0, 0.14 * s, 0), coreViolet, M.Neon)
	body:SetAttribute("MagmaPulse", true)
	body:SetAttribute("BaseColor", coreViolet)
	makePart(model, BALL, Vector3.one * (0.56 * s), CFrame.new(0, 0.14 * s, 0), rgb(255, 255, 255), M.Neon)

	-- Hovering dark cosmic stone armor plates framing the glowing core
	makePart(model, BLOCK, Vector3.new(1.52 * s, 0.44 * s, 1.18 * s), CFrame.new(0, 0.68 * s, 0), rockDark, M.SmoothPlastic, 0, 0.16)
	makePart(model, BLOCK, Vector3.new(1.24 * s, 0.42 * s, 1.04 * s), CFrame.new(0, -0.36 * s, 0), rockDark, M.SmoothPlastic, 0, 0.16)
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.36 * s, 0.92 * s, 1.08 * s), CFrame.new(side * 0.68 * s, 0.18 * s, 0), rockMid, M.SmoothPlastic, 0, 0.14)
		-- Glowing shoulder crystals
		makeWedge(model, Vector3.new(0.24 * s, 0.48 * s, 0.32 * s), CFrame.new(side * 0.72 * s, 1.04 * s, 0.04 * s) * A(0.1, 0, -side * 0.24), coreBright, M.Neon)
		-- Sturdy cosmic stone legs
		makePart(model, BLOCK, Vector3.new(0.46 * s, 0.64 * s, 0.52 * s), CFrame.new(side * 0.4 * s, -0.78 * s, 0), rockDark, M.SmoothPlastic)
		makePart(model, BLOCK, Vector3.new(0.48 * s, 0.14 * s, 0.54 * s), CFrame.new(side * 0.4 * s, -0.96 * s, 0), coreViolet, M.Neon)
	end

	-- Sculpted floating cosmic stone head with glowing visor eyes
	makePart(model, BLOCK, Vector3.new(0.88 * s, 0.72 * s, 0.84 * s), CFrame.new(0, 1.24 * s, -0.06 * s), rockMid, M.SmoothPlastic, 0, 0.18)
	addGlowingEyesFace(model, s, -0.5, 1.26, 0.22, starCyan, rgb(255, 255, 255), nil, false)

	-- Massive swinging cosmic stone arms (child Models "GolemArm_L" & "GolemArm_R")
	for _, side in { -1, 1 } do
		local armModel = Instance.new("Model")
		armModel.Name = if side < 0 then "GolemArm_L" else "GolemArm_R"
		local armBase = CFrame.new(side * 1.12 * s, 0.56 * s, 0)
		armModel.Parent = model
		local aPivot = makePart(armModel, BALL, Vector3.one * (0.14 * s), armBase, rockDark, M.SmoothPlastic, 1)
		aPivot.Name = "ArmPivot"
		armModel.PrimaryPart = aPivot

		makePart(armModel, BLOCK, Vector3.new(0.54 * s, 0.66 * s, 0.54 * s), armBase * CFrame.new(side * 0.06 * s, -0.26 * s, 0), rockMid, M.SmoothPlastic)
		makePart(armModel, BALL, Vector3.one * (0.32 * s), armBase * CFrame.new(side * 0.08 * s, -0.62 * s, 0), coreViolet, M.Neon)
		makePart(armModel, BLOCK, Vector3.new(0.62 * s, 0.68 * s, 0.62 * s), armBase * CFrame.new(side * 0.1 * s, -1.0 * s, -0.04 * s), rockDark, M.SmoothPlastic)
		makePart(armModel, BLOCK, Vector3.new(0.66 * s, 0.14 * s, 0.66 * s), armBase * CFrame.new(side * 0.1 * s, -1.16 * s, -0.04 * s), starCyan, M.Neon)
	end

	-- 3 orbiting cosmic pebbles circling around the shoulders (animated via CosmicMoon_1..3 in BaseGoobersVisuals!)
	local moonSpecs = {
		{ radius = 1.48 * s, speed = 1.15, angle = 0, height = 0.72 * s, bob = 0.18 * s, col = rockMid },
		{ radius = 1.62 * s, speed = 0.95, angle = math.pi * 2 / 3, height = 0.88 * s, bob = 0.22 * s, col = coreBright },
		{ radius = 1.42 * s, speed = 1.3, angle = math.pi * 4 / 3, height = 0.62 * s, bob = 0.16 * s, col = starCyan },
	}
	for i, ms in moonSpecs do
		local moon = makePart(
			model,
			BLOCK,
			Vector3.one * (0.28 * s),
			CFrame.new(math.cos(ms.angle) * ms.radius, ms.height, math.sin(ms.angle) * ms.radius) * A(0.6 * i, 0.8 * i, 0.4 * i),
			ms.col,
			if i == 1 then M.SmoothPlastic else M.Neon
		)
		moon.Name = "CosmicMoon_" .. tostring(i)
		moon:SetAttribute("OrbitRadius", ms.radius)
		moon:SetAttribute("OrbitSpeed", ms.speed)
		moon:SetAttribute("OrbitAngle", ms.angle)
		moon:SetAttribute("OrbitHeight", ms.height)
		moon:SetAttribute("OrbitBob", ms.bob)
	end

	if withEffects then
		addLight(body, coreViolet, 16.5 * s, 2.0)
		addMinimalistAura(
			body,
			"GalaxyGolemAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 255, 255)),
				ColorSequenceKeypoint.new(0.4, starCyan),
				ColorSequenceKeypoint.new(0.75, coreViolet),
				ColorSequenceKeypoint.new(1, rockDark),
			}),
			14,
			true
		)
	end
	return body
end

-- 7. SupernovaPhoenix (Secret): blindingly bright white-gold phoenix with long luminous neon wings, pure-light crown & bright sparks
gooberBuilders.SupernovaPhoenix = function(model, s, withEffects)
	local pureWhite = rgb(255, 255, 255)
	local pearlGold = rgb(255, 246, 206)
	local radiantGold = rgb(255, 224, 78)
	local warmGold = rgb(255, 192, 46)

	model:SetAttribute("AnimStyle", "PhoenixFly")

	-- Luminous white-gold phoenix body & glowing solar core chest
	local body = makePart(model, BALL, Vector3.new(1.12 * s, 1.24 * s, 1.32 * s), CFrame.new(0, 0.1 * s, 0), pureWhite, M.SmoothPlastic, 0, 0.18)
	makePart(model, BALL, Vector3.new(0.78 * s, 0.84 * s, 0.44 * s), CFrame.new(0, 0.08 * s, -0.48 * s), radiantGold, M.Neon)

	-- Sculpted radiant head, golden beak, pure-light eyes & blinding 5-spire crown of pure light
	makePart(model, BALL, Vector3.new(0.86 * s, 0.82 * s, 0.88 * s), CFrame.new(0, 0.82 * s, -0.26 * s), pureWhite, M.SmoothPlastic, 0, 0.16)
	makeWedge(model, Vector3.new(0.24 * s, 0.24 * s, 0.5 * s), CFrame.new(0, 0.74 * s, -0.84 * s) * A(math.rad(-10), math.pi, 0), warmGold, M.SmoothPlastic)
	addGlowingEyesFace(model, s, -0.68, 0.88, 0.22, radiantGold, pureWhite, nil, false)

	-- Crown of pure light on head
	local crownSpecs = {
		{ Vector3.new(0, 1.38, -0.2), Vector3.new(0.16, 0.26, 0.66), A(math.rad(76), 0, 0), pureWhite },
		{ Vector3.new(-0.22, 1.30, -0.18), Vector3.new(0.14, 0.22, 0.52), A(math.rad(68), 0, math.rad(22)), radiantGold },
		{ Vector3.new(0.22, 1.30, -0.18), Vector3.new(0.14, 0.22, 0.52), A(math.rad(68), 0, math.rad(-22)), radiantGold },
		{ Vector3.new(-0.36, 1.20, -0.12), Vector3.new(0.12, 0.18, 0.42), A(math.rad(62), 0, math.rad(40)), pureWhite },
		{ Vector3.new(0.36, 1.20, -0.12), Vector3.new(0.12, 0.18, 0.42), A(math.rad(62), 0, math.rad(-40)), pureWhite },
	}
	for _, cs in crownSpecs do
		makeWedge(model, (cs[2] :: Vector3) * s, CFrame.new((cs[1] :: Vector3) * s) * (cs[3] :: CFrame), cs[4] :: Color3, M.Neon)
	end

	-- Golden talons tucked for majestic flight
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.15 * s, 0.28 * s, 0.22 * s), CFrame.new(side * 0.26 * s, -0.54 * s, -0.06 * s), warmGold, M.SmoothPlastic)
	end

	-- Long flowing supernova white-gold tail plumes
	for idx, xOff in { -0.28, 0, 0.28 } do
		local col = if idx == 2 then pureWhite else radiantGold
		makeWedge(model, Vector3.new(0.24 * s, 0.14 * s, 1.24 * s), CFrame.new(xOff * s, -0.08 * s, 1.08 * s) * A(math.rad(-14), xOff * 0.55, 0), col, M.Neon, 0.02)
	end

	-- Long luminous neon white-gold wings (child Models "Wing_L" & "Wing_R")
	for _, side in { -1, 1 } do
		local wingModel = Instance.new("Model")
		wingModel.Name = if side < 0 then "Wing_L" else "Wing_R"
		local wingBase = CFrame.new(side * 0.54 * s, 0.28 * s, 0.04 * s)
		wingModel.Parent = model
		local wPivot = makePart(wingModel, BALL, Vector3.one * (0.12 * s), wingBase, pureWhite, M.Neon, 1)
		wPivot.Name = "WingPivot"
		wingModel.PrimaryPart = wPivot

		makePart(wingModel, BLOCK, Vector3.new(0.84 * s, 0.14 * s, 0.72 * s), wingBase * CFrame.new(side * 0.42 * s, 0.08 * s, 0.04 * s) * A(0, side * -0.1, side * 0.18), pearlGold, M.SmoothPlastic)
		makePart(wingModel, BLOCK, Vector3.new(0.86 * s, 0.11 * s, 0.58 * s), wingBase * CFrame.new(side * 1.1 * s, 0.24 * s, 0.12 * s) * A(0, side * -0.18, side * 0.24), radiantGold, M.Neon, 0.02)
		makeWedge(wingModel, Vector3.new(0.12 * s, 0.48 * s, 0.82 * s), wingBase * CFrame.new(side * 1.72 * s, 0.38 * s, 0.18 * s) * A(0, side * math.rad(90), side * math.rad(16)), pureWhite, M.Neon, 0.02)
	end

	if withEffects then
		addLight(body, pureWhite, 19 * s, 2.3)
		addMinimalistAura(
			body,
			"SupernovaPhoenixAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, pureWhite),
				ColorSequenceKeypoint.new(0.45, radiantGold),
				ColorSequenceKeypoint.new(1, pureWhite),
			}),
			14,
			true
		)
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "SupernovaSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, pureWhite),
			ColorSequenceKeypoint.new(0.55, radiantGold),
			ColorSequenceKeypoint.new(1, warmGold),
		})
		sparks.LightEmission = 1
		sparks.LightInfluence = 0
		sparks.Rate = 18
		sparks.Lifetime = NumberRange.new(0.9, 1.6)
		sparks.Speed = NumberRange.new(1.2, 2.8)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Drag = 1.6
		sparks.Acceleration = Vector3.new(0, 1.4, 0)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2 * s),
			NumberSequenceKeypoint.new(0.6, 0.12 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.7, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		sparks.Shape = Enum.ParticleEmitterShape.Sphere
		sparks.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		sparks.Parent = body
	end
	return body
end

-- 8. CelestialDragon (ETERNAL): supreme flagship celestial dragon!
-- Crystal-luminous wings, sweeping curved horns, luminous flowing mane, and flowing airborne tail in turquoise, pure white & cosmic violet (Neon),
-- plus slow majestic soaring wingbeats and constant cosmic-luminous ParticleEmitter aura + PointLight.
gooberBuilders.CelestialDragon = function(model, s, withEffects)
	local bodyWhite = rgb(246, 252, 255)
	local bodyViolet = rgb(72, 34, 148)
	local eternalMint = rgb(78, 255, 232)
	local pureWhite = rgb(255, 255, 255)
	local cosmicViolet = rgb(168, 64, 255)
	local cosmicMagenta = rgb(224, 82, 255)

	model:SetAttribute("AnimStyle", "DragonSoar")

	-- Regal celestial dragon torso in pearlescent white & cosmic violet with glowing turquoise chest plates
	local body = makePart(model, BALL, Vector3.new(1.38 * s, 1.2 * s, 1.78 * s), CFrame.new(0, 0.1 * s, 0.06 * s), bodyWhite, M.SmoothPlastic, 0, 0.22)
	for i = 0, 3 do
		local col = if i % 2 == 0 then eternalMint else pureWhite
		makePart(model, BLOCK, Vector3.new(0.78 * s, 0.12 * s, 0.26 * s), CFrame.new(0, (-0.28 + i * 0.22) * s, -0.76 * s), col, M.Neon)
	end
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.11 * s, 0.72 * s, 1.28 * s), CFrame.new(side * 0.68 * s, 0.16 * s, 0.08 * s) * A(0.18, 0, -side * 0.22), cosmicViolet, M.Neon)
		-- Crystalline celestial dorsal ridge spines
		makeWedge(model, Vector3.new(0.16 * s, 0.36 * s, 0.44 * s), CFrame.new(side * 0.14 * s, 0.76 * s, 0.14 * s) * A(math.rad(68), 0, -side * 0.12), eternalMint, M.Neon)
	end

	-- Arched celestial neck, luminous flowing mane & sculpted dragon head (-Z)
	makePart(model, BLOCK, Vector3.new(0.68 * s, 0.82 * s, 0.64 * s), CFrame.new(0, 0.66 * s, -0.7 * s) * A(-0.24, 0, 0), bodyViolet, M.SmoothPlastic, 0, 0.2)
	makePart(model, BLOCK, Vector3.new(0.94 * s, 0.7 * s, 0.98 * s), CFrame.new(0, 1.12 * s, -0.98 * s), bodyWhite, M.SmoothPlastic, 0, 0.22)
	makePart(model, BLOCK, Vector3.new(0.64 * s, 0.44 * s, 0.68 * s), CFrame.new(0, 0.98 * s, -1.56 * s), bodyWhite, M.SmoothPlastic, 0, 0.2)
	makePart(model, BLOCK, Vector3.new(0.18 * s, 0.11 * s, 0.58 * s), CFrame.new(0, 1.22 * s, -1.5 * s), eternalMint, M.Neon)
	addGlowingEyesFace(model, s, -1.49, 1.2, 0.28, eternalMint, pureWhite, nil, false)

	-- Luminous flowing celestial mane sweeping back along neck & crown
	local maneColors = { eternalMint, pureWhite, cosmicMagenta, cosmicViolet }
	for i = 1, 4 do
		makeWedge(
			model,
			Vector3.new(0.28 * s, 0.32 * s, 0.56 * s),
			CFrame.new(0, (1.42 - (i - 1) * 0.24) * s, (-0.54 + (i - 1) * 0.22) * s) * A(math.rad(38), 0, 0),
			maneColors[i],
			M.Neon,
			0.04
		)
	end

	-- Dramatic curved celestial horns (cosmic violet base -> radiant turquoise/white crystal tips)
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.18 * s, 0.48 * s, 0.18 * s), CFrame.new(side * 0.34 * s, 1.56 * s, -0.8 * s) * A(math.rad(-26), 0, -side * math.rad(24)), bodyViolet, M.SmoothPlastic)
		makeWedge(model, Vector3.new(0.17 * s, 0.24 * s, 0.74 * s), CFrame.new(side * 0.5 * s, 1.92 * s, -0.56 * s) * A(math.rad(48), 0, -side * math.rad(28)), eternalMint, M.Neon)
		-- Luminous cheek fins
		makeWedge(model, Vector3.new(0.12 * s, 0.2 * s, 0.42 * s), CFrame.new(side * 0.54 * s, 1.02 * s, -0.96 * s) * A(0, side * math.rad(68), 0), cosmicMagenta, M.Neon)
	end

	-- Graceful celestial dragon claws tucked underneath
	for _, side in { -1, 1 } do
		makePart(model, BLOCK, Vector3.new(0.34 * s, 0.46 * s, 0.44 * s), CFrame.new(side * 0.48 * s, -0.44 * s, -0.32 * s) * A(0.22, 0, 0), bodyViolet, M.SmoothPlastic)
		makePart(model, BLOCK, Vector3.new(0.36 * s, 0.18 * s, 0.34 * s), CFrame.new(side * 0.48 * s, -0.64 * s, -0.52 * s), eternalMint, M.Neon)
		makePart(model, BLOCK, Vector3.new(0.36 * s, 0.44 * s, 0.48 * s), CFrame.new(side * 0.5 * s, -0.42 * s, 0.46 * s) * A(-0.18, 0, 0), bodyViolet, M.SmoothPlastic)
	end

	-- Huge crystal-luminous wings in turquoise -> pure white -> cosmic violet (child Models "Wing_L" & "Wing_R")
	for _, side in { -1, 1 } do
		local wingModel = Instance.new("Model")
		wingModel.Name = if side < 0 then "Wing_L" else "Wing_R"
		local wingBase = CFrame.new(side * 0.66 * s, 0.48 * s, 0.04 * s)
		wingModel.Parent = model
		local wPivot = makePart(wingModel, BALL, Vector3.one * (0.14 * s), wingBase, pureWhite, M.Neon, 1)
		wPivot.Name = "WingPivot"
		wingModel.PrimaryPart = wPivot

		-- Luminous white crystal wing spar
		makePart(wingModel, BLOCK, Vector3.new(1.68 * s, 0.18 * s, 0.2 * s), wingBase * CFrame.new(side * 0.84 * s, 0.36 * s, 0.06 * s) * A(0, side * -0.14, side * 0.32), pureWhite, M.Neon)
		makePart(wingModel, BLOCK, Vector3.new(1.04 * s, 0.14 * s, 0.16 * s), wingBase * CFrame.new(side * 1.94 * s, 0.46 * s, 0.22 * s) * A(0, side * -0.24, side * -0.18), eternalMint, M.Neon)
		-- Crystal-luminous turquoise & cosmic violet wing membranes
		makePart(wingModel, BLOCK, Vector3.new(1.48 * s, 0.08 * s, 0.96 * s), wingBase * CFrame.new(side * 0.78 * s, 0.12 * s, 0.44 * s) * A(0.1, side * -0.16, side * 0.24), eternalMint, M.Neon, 0.16)
		makePart(wingModel, BLOCK, Vector3.new(1.08 * s, 0.08 * s, 0.78 * s), wingBase * CFrame.new(side * 1.76 * s, 0.2 * s, 0.58 * s) * A(0.12, side * -0.24, side * -0.12), cosmicViolet, M.Neon, 0.12)
		-- Crystal wingtip spear
		makeWedge(wingModel, Vector3.new(0.15 * s, 0.26 * s, 0.64 * s), wingBase * CFrame.new(side * 1.56 * s, 0.72 * s, -0.02 * s) * A(math.rad(68), 0, -side * 0.3), pureWhite, M.Neon)
	end

	-- Long flowing celestial tail in white -> turquoise -> cosmic violet (child Model "VolcanoTail")
	local tailModel = Instance.new("Model")
	tailModel.Name = "VolcanoTail"
	local tailBase = CFrame.new(0, 0, 0.92 * s)
	tailModel.Parent = model
	local tPivot = makePart(tailModel, BALL, Vector3.one * (0.14 * s), tailBase, bodyWhite, M.SmoothPlastic, 1)
	tPivot.Name = "TailPivot"
	tailModel.PrimaryPart = tPivot

	local cTailSegs = {
		{ Vector3.new(0, 0.02, 0.36), Vector3.new(0.56, 0.48, 0.64), bodyWhite, M.SmoothPlastic },
		{ Vector3.new(0, 0.14, 0.88), Vector3.new(0.44, 0.38, 0.58), eternalMint, M.Neon },
		{ Vector3.new(0, 0.32, 1.36), Vector3.new(0.34, 0.3, 0.54), cosmicViolet, M.Neon },
	}
	for _, seg in cTailSegs do
		makePart(tailModel, BALL, (seg[2] :: Vector3) * s, tailBase * CFrame.new((seg[1] :: Vector3) * s), seg[3] :: Color3, seg[4] :: Enum.Material)
	end
	makeWedge(tailModel, Vector3.new(0.4 * s, 0.28 * s, 0.74 * s), tailBase * CFrame.new(0, 0.52 * s, 1.8 * s) * A(math.rad(24), 0, 0), pureWhite, M.Neon)

	if withEffects then
		addLight(body, eternalMint, 22 * s, 2.5)
		addMinimalistAura(
			body,
			"CelestialDragonEternalSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, eternalMint),
				ColorSequenceKeypoint.new(0.35, pureWhite),
				ColorSequenceKeypoint.new(0.7, cosmicMagenta),
				ColorSequenceKeypoint.new(1, cosmicViolet),
			}),
			14,
			true
		)
		-- Constant dramatic cosmic-luminous stardust aura around the flagship Eternal Dragon
		local stardust = Instance.new("ParticleEmitter")
		stardust.Name = "CelestialDragonStardust"
		stardust.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, eternalMint),
			ColorSequenceKeypoint.new(0.4, pureWhite),
			ColorSequenceKeypoint.new(0.75, cosmicMagenta),
			ColorSequenceKeypoint.new(1, cosmicViolet),
		})
		stardust.LightEmission = 1
		stardust.LightInfluence = 0
		stardust.Rate = 24
		stardust.Lifetime = NumberRange.new(1.1, 2.0)
		stardust.Speed = NumberRange.new(1.3, 3.0)
		stardust.SpreadAngle = Vector2.new(180, 180)
		stardust.Drag = 1.5
		stardust.Acceleration = Vector3.new(0, 1.6, 0)
		stardust.RotSpeed = NumberRange.new(-160, 160)
		stardust.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.24 * s),
			NumberSequenceKeypoint.new(0.55, 0.15 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		stardust.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.06),
			NumberSequenceKeypoint.new(0.7, 0.32),
			NumberSequenceKeypoint.new(1, 1),
		})
		stardust.Shape = Enum.ParticleEmitterShape.Sphere
		stardust.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		stardust.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		stardust.Parent = body
	end
	return body
end

-- ============================================================================
-- 6 EXCLUSIVE MAGIC ORB GOOBER BUILDERS (Princess / Fantasy Theme)
-- ============================================================================

-- 1. MagicFairy (Rare, 40%): cute pastel fairy with glowing neon wings & starry magic wand
gooberBuilders.MagicFairy = function(model, s, withEffects)
	local bodyPink = rgb(255, 198, 232)
	local dressLav = rgb(214, 148, 255)
	local wingGlow = rgb(148, 242, 255)
	local wingPink = rgb(255, 138, 224)
	local wandGold = rgb(255, 224, 72)

	local body = makePart(model, BALL, Vector3.new(1.36 * s, 1.3 * s, 1.3 * s), CFrame.new(0, 0.04 * s, 0), bodyPink, M.SmoothPlastic)
	-- Cute petal skirt
	makePart(model, CYL, Vector3.new(0.28 * s, 1.48 * s, 1.48 * s), CFrame.new(0, -0.28 * s, 0) * A(0, 0, math.pi * 0.5), dressLav, M.SmoothPlastic)
	addLittleFeet(model, s, dressLav, -0.58, 0.32)
	addCuteFace(model, s, -0.63, 0.12, 0.26, rgb(255, 118, 186))

	-- Little pastel flower crown on head
	for i = -1, 1 do
		local col = if i == 0 then wandGold else wingPink
		makePart(model, BALL, Vector3.one * (0.24 * s), CFrame.new(i * 0.24 * s, 0.68 * s, -0.22 * s), col, M.Neon)
	end

	-- Glowing butterfly fairy wings (Wing_L / Wing_R so they flutter smoothly in BaseGoobersVisuals)
	for _, side in { -1, 1 } do
		local wingModel = Instance.new("Model")
		wingModel.Name = if side < 0 then "Wing_L" else "Wing_R"
		local wingBase = CFrame.new(side * 0.56 * s, 0.16 * s, 0.32 * s)
		wingModel.Parent = model
		local wPivot = makePart(wingModel, BALL, Vector3.one * (0.1 * s), wingBase, wingGlow, M.Neon, 1)
		wPivot.Name = "WingPivot"
		wingModel.PrimaryPart = wPivot

		-- Upper glowing fairy wing lobe
		makePart(wingModel, BALL, Vector3.new(0.76 * s, 0.54 * s, 0.1 * s), wingBase * CFrame.new(side * 0.44 * s, 0.26 * s, 0.14 * s) * A(0, -side * 0.32, side * 0.28), wingGlow, M.Neon, 0.22)
		-- Lower pastel pink wing lobe
		makePart(wingModel, BALL, Vector3.new(0.54 * s, 0.4 * s, 0.09 * s), wingBase * CFrame.new(side * 0.34 * s, -0.18 * s, 0.14 * s) * A(0, -side * 0.28, -side * 0.22), wingPink, M.Neon, 0.24)
	end

	-- Magic star wand held on the right side
	local wandCf = CFrame.new(0.84 * s, 0.16 * s, -0.24 * s) * A(math.rad(-14), 0, math.rad(-18))
	makePart(model, CYL, Vector3.new(0.86 * s, 0.09 * s, 0.09 * s), wandCf * A(0, 0, math.pi * 0.5), wandGold, M.SmoothPlastic)
	makePart(model, BLOCK, Vector3.one * (0.28 * s), wandCf * CFrame.new(0, 0.48 * s, 0) * A(math.rad(45), 0, math.rad(45)), wandGold, M.Neon)
	makePart(model, BALL, Vector3.one * (0.22 * s), wandCf * CFrame.new(0, 0.48 * s, 0), Color3.new(1, 1, 1), M.Neon)

	if withEffects then
		addLight(body, wingGlow, 8.5 * s, 1.15)
		addMinimalistAura(body, "FairyDust", ColorSequence.new(wingGlow, wingPink), 7, true)
	end
	return body
end

-- 2. MagicPixie (Rare, 26%): mischievous forest sprite with neon pointed ears & leafy fairy cap
gooberBuilders.MagicPixie = function(model, s, withEffects)
	local mintBody = rgb(126, 242, 168)
	local forestTunic = rgb(44, 178, 98)
	local neonEar = rgb(138, 255, 112)
	local berryGlow = rgb(255, 112, 214)

	local body = makePart(model, BALL, Vector3.new(1.38 * s, 1.32 * s, 1.32 * s), CFrame.new(0, 0.04 * s, 0), mintBody, M.SmoothPlastic)
	-- Forest tunic belt
	makePart(model, CYL, Vector3.new(0.32 * s, 1.46 * s, 1.46 * s), CFrame.new(0, -0.26 * s, 0) * A(0, 0, math.pi * 0.5), forestTunic, M.SmoothPlastic)
	addLittleFeet(model, s, forestTunic, -0.58, 0.34)
	addCuteFace(model, s, -0.64, 0.12, 0.27, rgb(255, 152, 198))

	-- Prominent glowing neon pointed pixie ears
	for _, side in { -1, 1 } do
		makeWedge(
			model,
			Vector3.new(0.22 * s, 0.24 * s, 0.68 * s),
			CFrame.new(side * 0.78 * s, 0.26 * s, -0.06 * s) * A(math.rad(14), side * math.rad(72), -side * math.rad(18)),
			neonEar,
			M.Neon
		)
	end

	-- Playful crooked pointed pixie cap + glowing neon berry tip
	makePart(model, CYL, Vector3.new(0.14 * s, 1.24 * s, 1.24 * s), CFrame.new(0, 0.64 * s, 0) * A(math.rad(-10), 0, math.pi * 0.5 + math.rad(8)), forestTunic, M.SmoothPlastic)
	makeWedge(model, Vector3.new(0.66 * s, 0.66 * s, 0.96 * s), CFrame.new(0.1 * s, 1.06 * s, 0.14 * s) * A(math.rad(62), 0, math.rad(-14)), forestTunic, M.SmoothPlastic)
	makePart(model, BALL, Vector3.one * (0.28 * s), CFrame.new(0.26 * s, 1.44 * s, 0.42 * s), berryGlow, M.Neon)

	if withEffects then
		addLight(body, neonEar, 9 * s, 1.2)
		addMinimalistAura(body, "PixieSpores", ColorSequence.new(neonEar, berryGlow), 8, true)
	end
	return body
end

-- 3. MagicUnicorn (Epic, 18%): candy marshmallow unicorn with golden Neon horn & rainbow mane
gooberBuilders.MagicUnicorn = function(model, s, withEffects)
	local bodyWhite = rgb(252, 246, 255)
	local bellyBlush = rgb(255, 224, 244)
	local goldHorn = rgb(255, 218, 56)
	local hoofGold = rgb(255, 206, 84)
	local manePalette = {
		rgb(255, 108, 198),
		rgb(196, 118, 255),
		rgb(102, 218, 255),
		rgb(122, 255, 178),
		rgb(255, 226, 92),
	}

	local body = makePart(model, BALL, Vector3.new(1.44 * s, 1.38 * s, 1.44 * s), CFrame.new(0, 0.05 * s, 0), bodyWhite, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.84 * s, 0.58 * s, 0.34 * s), CFrame.new(0, -0.18 * s, -0.58 * s), bellyBlush, M.SmoothPlastic)
	addLittleFeet(model, s, hoofGold, -0.58, 0.35)
	addCuteFace(model, s, -0.69, 0.12, 0.28, rgb(255, 148, 206))

	-- Cute pastel unicorn ears
	for _, side in { -1, 1 } do
		makeWedge(model, Vector3.new(0.24 * s, 0.34 * s, 0.36 * s), CFrame.new(side * 0.46 * s, 0.68 * s, -0.12 * s) * A(math.rad(76), 0, -side * math.rad(24)), bodyWhite, M.SmoothPlastic)
		makeWedge(model, Vector3.new(0.14 * s, 0.22 * s, 0.24 * s), CFrame.new(side * 0.46 * s, 0.66 * s, -0.16 * s) * A(math.rad(76), 0, -side * math.rad(24)), rgb(255, 158, 214), M.SmoothPlastic)
	end

	-- Prominent glowing golden Neon unicorn horn
	makeWedge(model, Vector3.new(0.22 * s, 0.24 * s, 0.78 * s), CFrame.new(0, 0.88 * s, -0.44 * s) * A(math.rad(58), 0, 0), goldHorn, M.Neon)
	makePart(model, BALL, Vector3.one * (0.16 * s), CFrame.new(0, 1.18 * s, -0.62 * s), Color3.new(1, 1, 1), M.Neon)

	-- Colorful candy rainbow mane along crest & back
	for i, col in manePalette do
		local t = (i - 1) / (#manePalette - 1)
		local my = 0.72 * s - t * 0.54 * s
		local mz = -0.14 * s + t * 0.86 * s
		makePart(model, BALL, Vector3.new(0.42 * s, 0.38 * s, 0.38 * s), CFrame.new(0, my, mz), col, if i % 2 == 1 then M.Neon else M.SmoothPlastic)
	end
	-- Rainbow tail puff
	makePart(model, BALL, Vector3.new(0.42 * s, 0.46 * s, 0.46 * s), CFrame.new(0, -0.1 * s, 0.82 * s), manePalette[1], M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.32 * s, 0.36 * s, 0.36 * s), CFrame.new(0, -0.22 * s, 0.98 * s), manePalette[3], M.Neon)

	if withEffects then
		addLight(body, goldHorn, 10.5 * s, 1.4)
		addMinimalistAura(
			body,
			"UnicornRainbow",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, manePalette[1]),
				ColorSequenceKeypoint.new(0.5, goldHorn),
				ColorSequenceKeypoint.new(1, manePalette[3]),
			}),
			9,
			true
		)
	end
	return body
end

-- 4. MagicWizard (Epic, 11%): arcane sorcerer in starry pointed hat with glowing magic staff
gooberBuilders.MagicWizard = function(model, s, withEffects)
	local robePurple = rgb(94, 42, 186)
	local furCream = rgb(246, 206, 128)
	local hatViolet = rgb(66, 28, 148)
	local magicCyan = rgb(104, 232, 255)
	local magicPink = rgb(255, 112, 248)
	local goldStar = rgb(255, 224, 68)
	local staffWood = rgb(138, 78, 42)

	local body = makePart(model, BALL, Vector3.new(1.42 * s, 1.36 * s, 1.36 * s), CFrame.new(0, 0.04 * s, 0), furCream, M.SmoothPlastic)
	-- Starry wizard robe collar
	makePart(model, CYL, Vector3.new(0.46 * s, 1.54 * s, 1.54 * s), CFrame.new(0, -0.26 * s, 0) * A(0, 0, math.pi * 0.5), robePurple, M.SmoothPlastic)
	addLittleFeet(model, s, robePurple, -0.58, 0.34)
	addCuteFace(model, s, -0.66, 0.14, 0.27, rgb(255, 156, 224))

	-- Pointed starry wizard hat with glowing gold band & stars
	makePart(model, CYL, Vector3.new(0.14 * s, 1.82 * s, 1.82 * s), CFrame.new(0, 0.66 * s, 0) * A(math.rad(-8), 0, math.pi * 0.5), hatViolet, M.SmoothPlastic)
	makePart(model, CYL, Vector3.new(0.16 * s, 1.08 * s, 1.08 * s), CFrame.new(0, 0.78 * s, 0) * A(math.rad(-8), 0, math.pi * 0.5), goldStar, M.Neon)
	makeWedge(model, Vector3.new(0.84 * s, 0.84 * s, 1.18 * s), CFrame.new(0, 1.26 * s, 0.08 * s) * A(math.rad(78), 0, 0), hatViolet, M.SmoothPlastic)
	-- Glowing stars on hat
	makePart(model, BLOCK, Vector3.one * (0.16 * s), CFrame.new(-0.22 * s, 1.12 * s, -0.28 * s) * A(0, 0, math.rad(45)), goldStar, M.Neon)
	makePart(model, BLOCK, Vector3.one * (0.14 * s), CFrame.new(0.2 * s, 1.34 * s, -0.14 * s) * A(0, 0, math.rad(45)), goldStar, M.Neon)

	-- Tall glowing wizard staff beside the body
	local staffX = 0.88 * s
	local staffZ = -0.22 * s
	makePart(model, CYL, Vector3.new(1.58 * s, 0.12 * s, 0.12 * s), CFrame.new(staffX, 0.14 * s, staffZ) * A(0, 0, math.pi * 0.5), staffWood, M.SmoothPlastic)
	makePart(model, CYL, Vector3.new(0.14 * s, 0.26 * s, 0.26 * s), CFrame.new(staffX, 0.86 * s, staffZ) * A(0, 0, math.pi * 0.5), goldStar, M.Neon)
	makePart(model, BALL, Vector3.one * (0.38 * s), CFrame.new(staffX, 1.08 * s, staffZ), magicCyan, M.Neon)
	makePart(model, BALL, Vector3.one * (0.22 * s), CFrame.new(staffX, 1.08 * s, staffZ), magicPink, M.Neon)

	if withEffects then
		addLight(body, magicPink, 11 * s, 1.45)
		addMinimalistAura(body, "WizardArcane", ColorSequence.new(magicCyan, goldStar), 10, true)
	end
	return body
end

-- 5. MagicPrincess (Legendary, 4.5%): royal princess in golden crown, crystal gown & soft pink-gold glow
gooberBuilders.MagicPrincess = function(model, s, withEffects)
	local pearlSkin = rgb(255, 240, 248)
	local gownPink = rgb(255, 134, 206)
	local gownDeep = rgb(236, 86, 174)
	local goldCrown = rgb(255, 214, 64)
	local crystalGlow = rgb(255, 224, 248)

	local body = makePart(model, BALL, Vector3.new(1.44 * s, 1.38 * s, 1.38 * s), CFrame.new(0, 0.06 * s, 0), pearlSkin, M.SmoothPlastic)
	-- Layered royal ballgown skirt
	makePart(model, CYL, Vector3.new(0.42 * s, 1.66 * s, 1.66 * s), CFrame.new(0, -0.32 * s, 0) * A(0, 0, math.pi * 0.5), gownPink, M.SmoothPlastic)
	makePart(model, CYL, Vector3.new(0.16 * s, 1.76 * s, 1.76 * s), CFrame.new(0, -0.48 * s, 0) * A(0, 0, math.pi * 0.5), gownDeep, M.SmoothPlastic)
	-- Sparkling Neon crystals around the dress
	for i = 0, 5 do
		local ang = i * (math.pi * 2 / 6)
		local cx = math.cos(ang) * 0.84 * s
		local cz = math.sin(ang) * 0.84 * s
		makePart(model, BLOCK, Vector3.one * (0.18 * s), CFrame.new(cx, -0.32 * s, cz) * A(math.rad(45), -ang, math.rad(45)), if i % 2 == 0 then crystalGlow else goldCrown, M.Neon)
	end
	-- Puffed princess sleeves
	makePart(model, BALL, Vector3.one * (0.4 * s), CFrame.new(-0.74 * s, -0.02 * s, -0.04 * s), gownPink, M.SmoothPlastic)
	makePart(model, BALL, Vector3.one * (0.4 * s), CFrame.new(0.74 * s, -0.02 * s, -0.04 * s), gownPink, M.SmoothPlastic)

	addLittleFeet(model, s, goldCrown, -0.6, 0.34)
	addGlowingEyesFace(model, s, -0.66, 0.14, 0.27, gownPink, Color3.new(1, 1, 1), rgb(255, 168, 224), true)

	-- Golden princess crown with pink & gold gems
	makePart(model, CYL, Vector3.new(0.24 * s, 0.84 * s, 0.84 * s), CFrame.new(0, 0.78 * s, 0) * A(0, 0, math.pi * 0.5), goldCrown, M.SmoothPlastic, 0, 0.22)
	makeWedge(model, Vector3.new(0.22 * s, 0.24 * s, 0.52 * s), CFrame.new(0, 1.04 * s, -0.26 * s) * A(math.rad(84), 0, 0), goldCrown, M.Neon)
	makeWedge(model, Vector3.new(0.18 * s, 0.2 * s, 0.38 * s), CFrame.new(-0.28 * s, 0.96 * s, -0.14 * s) * A(math.rad(78), 0, math.rad(22)), goldCrown, M.Neon)
	makeWedge(model, Vector3.new(0.18 * s, 0.2 * s, 0.38 * s), CFrame.new(0.28 * s, 0.96 * s, -0.14 * s) * A(math.rad(78), 0, math.rad(-22)), goldCrown, M.Neon)
	makePart(model, BALL, Vector3.one * (0.2 * s), CFrame.new(0, 0.86 * s, -0.44 * s), gownDeep, M.Neon)

	if withEffects then
		addLight(body, rgb(255, 198, 220), 12.5 * s, 1.65)
		addMinimalistAura(
			body,
			"PrincessGlow",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(0.45, gownPink),
				ColorSequenceKeypoint.new(1, goldCrown),
			}),
			12,
			true
		)
	end
	return body
end

-- 6. MagicQueen (Mythic, 0.5% Top Pet): majestic Queen of Magic with diamond crown, royal cloak & constant shimmering aura
gooberBuilders.MagicQueen = function(model, s, withEffects)
	local pearlWhite = rgb(250, 246, 255)
	local royalViolet = rgb(142, 48, 224)
	local royalMagenta = rgb(228, 72, 206)
	local diamondCyan = rgb(156, 248, 255)
	local pureWhite = Color3.new(1, 1, 1)
	local crownGold = rgb(255, 224, 72)

	local body = makePart(model, BALL, Vector3.new(1.52 * s, 1.46 * s, 1.48 * s), CFrame.new(0, 0.06 * s, 0), pearlWhite, M.SmoothPlastic)
	-- Majestic royal dress & velvet cloak
	makePart(model, CYL, Vector3.new(0.46 * s, 1.72 * s, 1.72 * s), CFrame.new(0, -0.32 * s, 0) * A(0, 0, math.pi * 0.5), royalViolet, M.SmoothPlastic)
	makePart(model, CYL, Vector3.new(0.14 * s, 1.8 * s, 1.8 * s), CFrame.new(0, -0.5 * s, 0) * A(0, 0, math.pi * 0.5), crownGold, M.Neon)
	-- Flowing royal cape behind the Queen with ermine collar
	makePart(model, BLOCK, Vector3.new(1.48 * s, 1.18 * s, 0.24 * s), CFrame.new(0, -0.02 * s, 0.72 * s) * A(math.rad(16), 0, 0), royalMagenta, M.SmoothPlastic)
	makePart(model, BLOCK, Vector3.new(1.56 * s, 0.2 * s, 0.3 * s), CFrame.new(0, 0.44 * s, 0.56 * s), pureWhite, M.SmoothPlastic)
	-- Chest diamond brooch
	makePart(model, BLOCK, Vector3.one * (0.28 * s), CFrame.new(0, -0.22 * s, -0.74 * s) * A(math.rad(45), 0, math.rad(45)), diamondCyan, M.Neon)

	addLittleFeet(model, s, crownGold, -0.62, 0.38)
	addGlowingEyesFace(model, s, -0.72, 0.14, 0.28, diamondCyan, pureWhite, rgb(255, 162, 232), true)

	-- Majestic multi-spire diamond crown
	makePart(model, CYL, Vector3.new(0.3 * s, 1.0 * s, 1.0 * s), CFrame.new(0, 0.86 * s, -0.02 * s) * A(0, 0, math.pi * 0.5), crownGold, M.SmoothPlastic, 0, 0.25)
	for i = -2, 2 do
		local height = if i == 0 then 0.64 else (if math.abs(i) == 1 then 0.48 else 0.36)
		local col = if i == 0 then pureWhite else diamondCyan
		makeWedge(
			model,
			Vector3.new(0.2 * s, 0.22 * s, height * s),
			CFrame.new(i * 0.22 * s, (1.06 + height * 0.22) * s, (-0.34 + math.abs(i) * 0.08) * s) * A(math.rad(84), 0, math.rad(-i * 12)),
			col,
			M.Neon
		)
	end
	makePart(model, BLOCK, Vector3.one * (0.24 * s), CFrame.new(0, 0.96 * s, -0.52 * s) * A(math.rad(45), 0, math.rad(45)), diamondCyan, M.Neon)

	if withEffects then
		addLight(body, diamondCyan, 16 * s, 2.0)
		addMinimalistAura(
			body,
			"MagicQueenAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, pureWhite),
				ColorSequenceKeypoint.new(0.35, diamondCyan),
				ColorSequenceKeypoint.new(0.7, royalMagenta),
				ColorSequenceKeypoint.new(1, crownGold),
			}),
			16,
			true
		)
		-- Constant shimmering diamond-star aura around the Magic Queen
		local queenAura = Instance.new("ParticleEmitter")
		queenAura.Name = "MagicQueenShimmer"
		queenAura.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, pureWhite),
			ColorSequenceKeypoint.new(0.4, diamondCyan),
			ColorSequenceKeypoint.new(0.75, royalMagenta),
			ColorSequenceKeypoint.new(1, crownGold),
		})
		queenAura.LightEmission = 1
		queenAura.LightInfluence = 0
		queenAura.Rate = 22
		queenAura.Lifetime = NumberRange.new(0.9, 1.7)
		queenAura.Speed = NumberRange.new(1.2, 2.8)
		queenAura.SpreadAngle = Vector2.new(180, 180)
		queenAura.Drag = 1.6
		queenAura.Acceleration = Vector3.new(0, 1.5, 0)
		queenAura.RotSpeed = NumberRange.new(-140, 140)
		queenAura.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.24 * s),
			NumberSequenceKeypoint.new(0.55, 0.14 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		queenAura.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.08),
			NumberSequenceKeypoint.new(0.7, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		queenAura.Shape = Enum.ParticleEmitterShape.Sphere
		queenAura.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		queenAura.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		queenAura.Parent = body
	end
	return body
end

-- Legacy aliases for backward compatibility
gooberBuilders.MagicJester = gooberBuilders.MagicFairy
gooberBuilders.MagicKnight = gooberBuilders.MagicPixie
gooberBuilders.MagicPaladin = gooberBuilders.MagicUnicorn
gooberBuilders.MagicEmpress = gooberBuilders.MagicPrincess
gooberBuilders.MagicLion = gooberBuilders.MagicQueen
gooberBuilders.RoyalJester = gooberBuilders.MagicFairy
gooberBuilders.RoyalKnight = gooberBuilders.MagicPixie
gooberBuilders.RoyalPaladin = gooberBuilders.MagicUnicorn
gooberBuilders.RoyalWizard = gooberBuilders.MagicWizard
gooberBuilders.RoyalEmpress = gooberBuilders.MagicPrincess
gooberBuilders.RoyalLion = gooberBuilders.MagicQueen

-- ============================================================================
-- FALLBACK BUILDER FOR ZONES 2..5 (based on meteor & rarity colors)
-- ============================================================================

local function buildFallbackGoober(model: Model, cfg: MeteorConfig.Meteor?, rarity: MeteorConfig.Rarity, s: number, withEffects: boolean): BasePart
	local rarityColor = MeteorConfig.GetRarityColor(rarity)
	local bodyCol = if cfg then cfg.Color:Lerp(rarityColor, 0.35) else rarityColor
	local accentCol = if cfg then cfg.AccentColor else rarityColor:Lerp(Color3.new(1, 1, 1), 0.35)
	local footCol = bodyCol:Lerp(Color3.new(0, 0, 0), 0.22)

	local body = makePart(model, BALL, Vector3.new(1.4 * s, 1.32 * s, 1.34 * s), CFrame.new(0, 0.04 * s, 0), bodyCol, M.SmoothPlastic)
	makePart(model, BALL, Vector3.new(0.82 * s, 0.56 * s, 0.32 * s), CFrame.new(0, -0.2 * s, -0.54 * s), bodyCol:Lerp(Color3.new(1, 1, 1), 0.32), M.SmoothPlastic)
	addLittleFeet(model, s, footCol, -0.58, 0.33)
	addCuteFace(model, s, -0.64, 0.1, 0.27, accentCol:Lerp(Color3.new(1, 1, 1), 0.25))

	-- Rarity-themed head accent
	if rarity == "Eternal" or rarity == "Secret" or rarity == "Cosmic" or rarity == "Mythic" or rarity == "Legendary" then
		local haloY = 1.02 * s
		local haloRadius = 0.52 * s
		local segCount = 8
		local segLen = (2 * math.pi * haloRadius / segCount) * 1.14
		for i = 0, segCount - 1 do
			local ang = i * (math.pi * 2 / segCount)
			local segCf = CFrame.new(math.cos(ang) * haloRadius, haloY, math.sin(ang) * haloRadius) * A(0, -ang, 0)
			makePart(model, BLOCK, Vector3.new(0.1 * s, 0.1 * s, segLen), segCf, accentCol, M.Neon, 0.05)
		end
	elseif rarity == "Epic" or rarity == "Rare" then
		makeWedge(model, Vector3.new(0.28 * s, 0.3 * s, 0.56 * s), CFrame.new(0, 0.84 * s, 0) * A(math.rad(82), 0, 0), accentCol, M.Neon, 0.05)
		makeWedge(model, Vector3.new(0.2 * s, 0.22 * s, 0.42 * s), CFrame.new(-0.32 * s, 0.74 * s, 0.04 * s) * A(math.rad(72), 0, math.rad(28)), rarityColor, M.Neon, 0.08)
		makeWedge(model, Vector3.new(0.2 * s, 0.22 * s, 0.42 * s), CFrame.new(0.32 * s, 0.74 * s, 0.04 * s) * A(math.rad(72), 0, math.rad(-28)), rarityColor, M.Neon, 0.08)
	else
		-- Cute candy ears/crest
		makePart(model, BALL, Vector3.new(0.32 * s, 0.34 * s, 0.28 * s), CFrame.new(-0.46 * s, 0.62 * s, 0), accentCol, M.SmoothPlastic)
		makePart(model, BALL, Vector3.new(0.32 * s, 0.34 * s, 0.28 * s), CFrame.new(0.46 * s, 0.62 * s, 0), accentCol, M.SmoothPlastic)
	end

	if withEffects and (rarity == "Rare" or rarity == "Epic" or rarity == "Legendary" or rarity == "Mythic" or rarity == "Cosmic" or rarity == "Secret" or rarity == "Eternal") then
		addLight(body, accentCol, 9.5 * s, 1.3)
		local auraRate = if rarity == "Eternal" then 14 elseif rarity == "Secret" then 14 elseif rarity == "Cosmic" then 14 elseif rarity == "Mythic" then 13 elseif rarity == "Legendary" then 11 elseif rarity == "Epic" then 9 else 7
		addMinimalistAura(
			body,
			"GooberSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(0.5, accentCol),
				ColorSequenceKeypoint.new(1, rarityColor),
			}),
			auraRate,
			false
		)
	end

	return body
end

-- Builds a 3D candy Goober model for any zone/meteorId (or meteorType fallback).
function GooberConfig.BuildGoober(zoneIndex: number, meteorId: number, scale: number, withEffects: boolean, meteorTypeOverride: string?): Model
	local cfg = MeteorConfig.Get(zoneIndex, meteorId)
	local key = meteorTypeOverride or (if cfg then (cfg.VisualKey or cfg.GooberName) else nil)
	local rarity: MeteorConfig.Rarity = if cfg then cfg.Rarity else "Common"

	local model = Instance.new("Model")
	model.Name = "GooberModel"

	local builder = if key then gooberBuilders[key] else nil
	local primary: BasePart
	if builder then
		primary = builder(model, scale, withEffects)
	else
		primary = buildFallbackGoober(model, cfg, rarity, scale, withEffects)
	end

	model.PrimaryPart = primary
	return model
end

return GooberConfig
