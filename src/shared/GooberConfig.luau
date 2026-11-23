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
}

local ZONE_CASH_MULT: { [number]: number } = {
	[1] = 1,
	[2] = 4,
	[3] = 16,
	[4] = 65,
	[5] = 250,
}

-- 8 handcrafted Zone 1 Goober definitions keyed by MeteorType (VisualKey / GooberName)
local DEFINITIONS: { [string]: GooberDef } = {
	MossStone = { MeteorType = "MossStone", DisplayName = "Mossy Goober", Rarity = "Common" },
	RootClod = { MeteorType = "RootClod", DisplayName = "Rooty Goober", Rarity = "Common" },
	BarkCore = { MeteorType = "BarkCore", DisplayName = "Acorn Goober", Rarity = "Common" },
	BloomRock = { MeteorType = "BloomRock", DisplayName = "Blossom Goober", Rarity = "Uncommon" },
	HoneyRock = { MeteorType = "HoneyRock", DisplayName = "Honey Goober", Rarity = "Uncommon" },
	AquaCrystal = { MeteorType = "AquaCrystal", DisplayName = "Splash Goober", Rarity = "Rare" },
	AmethystGeode = { MeteorType = "AmethystGeode", DisplayName = "Amethyst Goober", Rarity = "Epic" },
	SolarRelic = { MeteorType = "SolarRelic", DisplayName = "Solar Goober", Rarity = "Legendary" },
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

-- Calculates CashPerSec normalized for 1..10,000 Size / WeightKg so Zone 1 economy stays balanced:
-- A 10,000 Kg Gobbler earns ~4.74x more than a 1,000 Kg Gobbler of the same rarity.
function GooberConfig.CalculateCashPerSec(zoneIndex: number, rarity: MeteorConfig.Rarity, sizeLevel: number): number
	local base = BASE_CASH_BY_RARITY[rarity] or BASE_CASH_BY_RARITY.Common
	local zoneMult = ZONE_CASH_MULT[zoneIndex] or 1
	local weightKg = ZoneConfig.CalculateWeightKg(sizeLevel, zoneIndex)
	local weightMult = 0.65 + 7.35 * ((weightKg / ZoneConfig.MAX_SIZE) ^ 0.85)
	return math.max(1, math.round(base * zoneMult * weightMult))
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
	cashPerSec: number?
): number
	if itemKind == "Goober" then
		local cps = cashPerSec or GooberConfig.CalculateCashPerSec(zoneIndex, rarity, sizeLevel)
		return math.max(1, math.floor(cps * 20))
	end
	local estimatedCps = GooberConfig.CalculateCashPerSec(zoneIndex, rarity, sizeLevel)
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
		local bubbles = Instance.new("ParticleEmitter")
		bubbles.Name = "GooberBubbles"
		bubbles.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(196, 252, 255)),
			ColorSequenceKeypoint.new(1, rgb(64, 196, 255)),
		})
		bubbles.LightEmission = 0.85
		bubbles.Rate = 8
		bubbles.Lifetime = NumberRange.new(0.65, 1.2)
		bubbles.Speed = NumberRange.new(1.2, 2.5)
		bubbles.EmissionDirection = Enum.NormalId.Top
		bubbles.SpreadAngle = Vector2.new(35, 35)
		bubbles.Acceleration = Vector3.new(0, 2.2, 0)
		bubbles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.16 * s),
			NumberSequenceKeypoint.new(0.7, 0.22 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		bubbles.Parent = body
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
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "GooberAmethystSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 178, 255)),
			ColorSequenceKeypoint.new(0.5, rgb(202, 74, 255)),
			ColorSequenceKeypoint.new(1, rgb(134, 42, 238)),
		})
		sparks.LightEmission = 1
		sparks.Rate = 12
		sparks.Lifetime = NumberRange.new(0.5, 1.0)
		sparks.Speed = NumberRange.new(1.4, 3.2)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.28 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = body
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
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "GooberSolarSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 255, 224)),
			ColorSequenceKeypoint.new(0.5, rgb(255, 216, 56)),
			ColorSequenceKeypoint.new(1, rgb(255, 162, 28)),
		})
		sparks.LightEmission = 1
		sparks.Rate = 16
		sparks.Lifetime = NumberRange.new(0.55, 1.2)
		sparks.Speed = NumberRange.new(1.6, 3.6)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.34 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = body
	end
	return body
end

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
	if rarity == "Legendary" then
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

	if withEffects and (rarity == "Rare" or rarity == "Epic" or rarity == "Legendary") then
		addLight(body, accentCol, 9.5 * s, 1.3)
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "GooberSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.5, accentCol),
			ColorSequenceKeypoint.new(1, rarityColor),
		})
		sparks.LightEmission = 1
		sparks.Rate = 10
		sparks.Lifetime = NumberRange.new(0.5, 1.0)
		sparks.Speed = NumberRange.new(1.2, 2.8)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.26 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = body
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
