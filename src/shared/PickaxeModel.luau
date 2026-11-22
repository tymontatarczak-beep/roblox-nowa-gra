--!strict
-- Shared candy 3D pickaxe model builder (8-16 parts per pickaxe, SmoothPlastic + Neon).
-- Works as equippable Tool in player's hand, in ViewportFrames (shop & hotbar), and as world display props.
local PickaxeConfig = require(script.Parent.PickaxeConfig)

local M = Enum.Material

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

type PartSpec = {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material,
	Shape: Enum.PartType?,
}

type EffectSpec = {
	LightColor: Color3?,
	LightBrightness: number?,
	LightRange: number?,
	SparkleColor: Color3?,
	SparkleRate: number?,
}

type BuilderResult = {
	HandleColor: Color3,
	Parts: { PartSpec },
	Effects: EffectSpec?,
}

local function addPart(
	list: { PartSpec },
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
)
	table.insert(list, {
		Name = name,
		Size = size,
		CFrame = cf,
		Color = color,
		Material = material,
		Shape = shape,
	})
end

-- 1. WoodenPickaxe (Starter) - 10 parts
local function buildWooden(): BuilderResult
	local parts: { PartSpec } = {}
	local darkWood = rgb(92, 58, 32)
	local midWood = rgb(192, 138, 78)
	local lightWood = rgb(218, 166, 102)
	local collarWood = rgb(156, 104, 54)

	addPart(parts, "Pommel", Vector3.new(0.32, 0.24, 0.32), CFrame.new(0, -1.24, 0), darkWood, M.SmoothPlastic)
	addPart(parts, "Binding", Vector3.new(0.34, 0.18, 0.34), CFrame.new(0, 0.96, 0), darkWood, M.SmoothPlastic)
	addPart(parts, "HeadCenter", Vector3.new(0.42, 0.42, 0.46), CFrame.new(0, 1.26, 0), collarWood, M.SmoothPlastic)
	addPart(parts, "BladeFrontInner", Vector3.new(0.34, 0.38, 0.44), CFrame.new(0, 1.20, -0.42), midWood, M.SmoothPlastic)
	addPart(parts, "BladeBackInner", Vector3.new(0.34, 0.38, 0.44), CFrame.new(0, 1.20, 0.42), midWood, M.SmoothPlastic)
	addPart(parts, "BladeFrontMid", Vector3.new(0.30, 0.34, 0.40), CFrame.new(0, 0.98, -0.80), midWood, M.SmoothPlastic)
	addPart(parts, "BladeBackMid", Vector3.new(0.30, 0.34, 0.40), CFrame.new(0, 0.98, 0.80), midWood, M.SmoothPlastic)
	addPart(parts, "BladeFrontTip", Vector3.new(0.22, 0.32, 0.28), CFrame.new(0, 0.68, -1.08), lightWood, M.SmoothPlastic)
	addPart(parts, "BladeBackTip", Vector3.new(0.22, 0.32, 0.28), CFrame.new(0, 0.68, 1.08), lightWood, M.SmoothPlastic)

	return {
		HandleColor = rgb(124, 82, 46),
		Parts = parts,
	}
end

-- 2. StonePickaxe (Common) - double-sided chunky stone head, wooden shaft with steel band (12 parts)
local function buildStone(): BuilderResult
	local parts: { PartSpec } = {}
	local darkWood = rgb(84, 52, 28)
	local steel = rgb(184, 194, 210)
	local steelDark = rgb(130, 140, 156)
	local stoneMain = rgb(146, 152, 164)
	local stoneLight = rgb(186, 192, 204)
	local stoneDark = rgb(104, 110, 122)

	addPart(parts, "Pommel", Vector3.new(0.34, 0.24, 0.34), CFrame.new(0, -1.24, 0), steelDark, M.SmoothPlastic)
	addPart(parts, "GripBand", Vector3.new(0.31, 0.26, 0.31), CFrame.new(0, -0.58, 0), darkWood, M.SmoothPlastic)
	addPart(parts, "SteelBand", Vector3.new(0.36, 0.24, 0.36), CFrame.new(0, 0.92, 0), steel, M.SmoothPlastic)
	addPart(parts, "HeadCenter", Vector3.new(0.46, 0.46, 0.52), CFrame.new(0, 1.26, 0), stoneDark, M.SmoothPlastic)
	addPart(parts, "TopCap", Vector3.new(0.38, 0.16, 0.42), CFrame.new(0, 1.54, 0), steel, M.SmoothPlastic)

	addPart(parts, "BladeFrontInner", Vector3.new(0.38, 0.42, 0.48), CFrame.new(0, 1.22, -0.46) * CFrame.Angles(math.rad(-8), 0, 0), stoneMain, M.SmoothPlastic)
	addPart(parts, "BladeBackInner", Vector3.new(0.38, 0.42, 0.48), CFrame.new(0, 1.22, 0.46) * CFrame.Angles(math.rad(8), 0, 0), stoneMain, M.SmoothPlastic)
	addPart(parts, "BladeFrontMid", Vector3.new(0.32, 0.36, 0.44), CFrame.new(0, 1.00, -0.88) * CFrame.Angles(math.rad(-20), 0, 0), stoneMain, M.SmoothPlastic)
	addPart(parts, "BladeBackMid", Vector3.new(0.32, 0.36, 0.44), CFrame.new(0, 1.00, 0.88) * CFrame.Angles(math.rad(20), 0, 0), stoneMain, M.SmoothPlastic)
	addPart(parts, "BladeFrontTip", Vector3.new(0.22, 0.28, 0.34), CFrame.new(0, 0.72, -1.20) * CFrame.Angles(math.rad(-34), 0, 0), stoneLight, M.SmoothPlastic)
	addPart(parts, "BladeBackTip", Vector3.new(0.22, 0.28, 0.34), CFrame.new(0, 0.72, 1.20) * CFrame.Angles(math.rad(34), 0, 0), stoneLight, M.SmoothPlastic)

	return {
		HandleColor = rgb(132, 86, 48),
		Parts = parts,
	}
end

-- 3. MossyPickaxe (Uncommon) - dark green shaft with climbing vine, stone head with neon lime edges & moss tuft (15 parts)
local function buildMossy(): BuilderResult
	local parts: { PartSpec } = {}
	local vineGreen = rgb(62, 198, 72)
	local mossDark = rgb(44, 152, 58)
	local neonLime = rgb(124, 255, 76)
	local stoneBody = rgb(118, 128, 124)
	local stoneDark = rgb(84, 94, 90)

	addPart(parts, "Pommel", Vector3.new(0.34, 0.24, 0.34), CFrame.new(0, -1.24, 0), mossDark, M.SmoothPlastic)
	addPart(parts, "VineWrapLow", Vector3.new(0.34, 0.16, 0.34), CFrame.new(0, -0.45, 0) * CFrame.Angles(math.rad(16), 0, math.rad(18)), vineGreen, M.SmoothPlastic)
	addPart(parts, "VineWrapMid", Vector3.new(0.34, 0.16, 0.34), CFrame.new(0, 0.25, 0) * CFrame.Angles(math.rad(-14), 0, math.rad(-18)), vineGreen, M.SmoothPlastic)
	addPart(parts, "VineCollar", Vector3.new(0.38, 0.20, 0.38), CFrame.new(0, 0.94, 0), mossDark, M.SmoothPlastic)

	addPart(parts, "HeadCenter", Vector3.new(0.46, 0.46, 0.50), CFrame.new(0, 1.26, 0), stoneDark, M.SmoothPlastic)
	addPart(parts, "MossTuftMain", Vector3.new(0.42, 0.24, 0.46), CFrame.new(0.04, 1.56, -0.06), vineGreen, M.SmoothPlastic)
	addPart(parts, "MossTuftSprout", Vector3.new(0.24, 0.22, 0.24), CFrame.new(-0.08, 1.66, 0.14) * CFrame.Angles(0, math.rad(25), math.rad(14)), neonLime, M.SmoothPlastic)

	addPart(parts, "BladeFrontInner", Vector3.new(0.36, 0.40, 0.48), CFrame.new(0, 1.22, -0.46) * CFrame.Angles(math.rad(-10), 0, 0), stoneBody, M.SmoothPlastic)
	addPart(parts, "BladeBackInner", Vector3.new(0.36, 0.40, 0.48), CFrame.new(0, 1.22, 0.46) * CFrame.Angles(math.rad(10), 0, 0), stoneBody, M.SmoothPlastic)
	addPart(parts, "BladeFrontMid", Vector3.new(0.30, 0.34, 0.44), CFrame.new(0, 0.98, -0.88) * CFrame.Angles(math.rad(-22), 0, 0), stoneBody, M.SmoothPlastic)
	addPart(parts, "BladeBackMid", Vector3.new(0.30, 0.34, 0.44), CFrame.new(0, 0.98, 0.88) * CFrame.Angles(math.rad(22), 0, 0), stoneBody, M.SmoothPlastic)

	addPart(parts, "NeonEdgeFront", Vector3.new(0.14, 0.16, 0.52), CFrame.new(0, 1.12, -0.68) * CFrame.Angles(math.rad(-18), 0, 0), neonLime, M.Neon)
	addPart(parts, "NeonEdgeBack", Vector3.new(0.14, 0.16, 0.52), CFrame.new(0, 1.12, 0.68) * CFrame.Angles(math.rad(18), 0, 0), neonLime, M.Neon)
	addPart(parts, "BladeFrontTip", Vector3.new(0.22, 0.28, 0.36), CFrame.new(0, 0.68, -1.22) * CFrame.Angles(math.rad(-36), 0, 0), neonLime, M.Neon)
	addPart(parts, "BladeBackTip", Vector3.new(0.22, 0.28, 0.36), CFrame.new(0, 0.68, 1.22) * CFrame.Angles(math.rad(36), 0, 0), neonLime, M.Neon)

	return {
		HandleColor = rgb(36, 98, 46),
		Parts = parts,
		Effects = {
			LightColor = neonLime,
			LightBrightness = 0.8,
			LightRange = 6,
		},
	}
end

-- 4. AquaPickaxe (Rare) - white-light-blue shaft, sharp crystalline neon aqua blades & gentle glow (14 parts)
local function buildAqua(): BuilderResult
	local parts: { PartSpec } = {}
	local iceWhite = rgb(232, 248, 255)
	local deepAqua = rgb(24, 138, 214)
	local midAqua = rgb(48, 198, 255)
	local neonAqua = rgb(94, 242, 255)

	addPart(parts, "Pommel", Vector3.new(0.36, 0.24, 0.36), CFrame.new(0, -1.24, 0) * CFrame.Angles(0, math.rad(45), 0), deepAqua, M.SmoothPlastic)
	addPart(parts, "ShaftStripeLow", Vector3.new(0.30, 0.34, 0.30), CFrame.new(0, -0.42, 0), midAqua, M.SmoothPlastic)
	addPart(parts, "ShaftStripeHigh", Vector3.new(0.30, 0.34, 0.30), CFrame.new(0, 0.38, 0), midAqua, M.SmoothPlastic)
	addPart(parts, "Collar", Vector3.new(0.40, 0.22, 0.40), CFrame.new(0, 0.94, 0), deepAqua, M.SmoothPlastic)

	addPart(parts, "HeadCenter", Vector3.new(0.46, 0.46, 0.50), CFrame.new(0, 1.26, 0), deepAqua, M.SmoothPlastic)
	addPart(parts, "CrystalCore", Vector3.new(0.50, 0.30, 0.30), CFrame.new(0, 1.26, 0) * CFrame.Angles(math.rad(45), 0, 0), neonAqua, M.Neon)
	addPart(parts, "TopFin", Vector3.new(0.24, 0.36, 0.28), CFrame.new(0, 1.62, 0) * CFrame.Angles(math.rad(45), 0, 0), neonAqua, M.Neon)

	addPart(parts, "BladeFrontInner", Vector3.new(0.34, 0.38, 0.52), CFrame.new(0, 1.24, -0.48) * CFrame.Angles(math.rad(-10), 0, 0), midAqua, M.SmoothPlastic)
	addPart(parts, "BladeBackInner", Vector3.new(0.34, 0.38, 0.52), CFrame.new(0, 1.24, 0.48) * CFrame.Angles(math.rad(10), 0, 0), midAqua, M.SmoothPlastic)
	addPart(parts, "BladeFrontMid", Vector3.new(0.26, 0.30, 0.50), CFrame.new(0, 1.00, -0.94) * CFrame.Angles(math.rad(-24), 0, 0), neonAqua, M.Neon)
	addPart(parts, "BladeBackMid", Vector3.new(0.26, 0.30, 0.50), CFrame.new(0, 1.00, 0.94) * CFrame.Angles(math.rad(24), 0, 0), neonAqua, M.Neon)
	addPart(parts, "BladeFrontTip", Vector3.new(0.18, 0.20, 0.44), CFrame.new(0, 0.68, -1.32) * CFrame.Angles(math.rad(-38), 0, 0), iceWhite, M.Neon)
	addPart(parts, "BladeBackTip", Vector3.new(0.18, 0.20, 0.44), CFrame.new(0, 0.68, 1.32) * CFrame.Angles(math.rad(38), 0, 0), iceWhite, M.Neon)

	return {
		HandleColor = iceWhite,
		Parts = parts,
		Effects = {
			LightColor = neonAqua,
			LightBrightness = 1.4,
			LightRange = 8,
		},
	}
end

-- 5. AmethystPickaxe (Epic) - obsidian shaft with gold ring, purple amethyst crystals, neon core & purple sparkles (15 parts)
local function buildAmethyst(): BuilderResult
	local parts: { PartSpec } = {}
	local obsidian = rgb(30, 22, 42)
	local gold = rgb(255, 206, 48)
	local amethystDark = rgb(118, 42, 198)
	local amethystMid = rgb(174, 72, 255)
	local neonCore = rgb(228, 128, 255)

	addPart(parts, "Pommel", Vector3.new(0.36, 0.24, 0.36), CFrame.new(0, -1.24, 0), gold, M.SmoothPlastic)
	addPart(parts, "GoldRingLow", Vector3.new(0.34, 0.16, 0.34), CFrame.new(0, -0.35, 0), gold, M.SmoothPlastic)
	addPart(parts, "GoldRingTop", Vector3.new(0.40, 0.22, 0.40), CFrame.new(0, 0.94, 0), gold, M.SmoothPlastic)

	addPart(parts, "HeadCenter", Vector3.new(0.46, 0.46, 0.52), CFrame.new(0, 1.26, 0), amethystDark, M.SmoothPlastic)
	addPart(parts, "NeonCore", Vector3.new(0.52, 0.32, 0.32), CFrame.new(0, 1.26, 0) * CFrame.Angles(math.rad(45), 0, 0), neonCore, M.Neon)
	addPart(parts, "CrownSpike", Vector3.new(0.24, 0.44, 0.24), CFrame.new(0, 1.66, 0) * CFrame.Angles(0, math.rad(45), 0), amethystMid, M.SmoothPlastic)

	addPart(parts, "BladeFrontInner", Vector3.new(0.36, 0.40, 0.50), CFrame.new(0, 1.24, -0.48) * CFrame.Angles(math.rad(-10), 0, 0), amethystMid, M.SmoothPlastic)
	addPart(parts, "BladeBackInner", Vector3.new(0.36, 0.40, 0.50), CFrame.new(0, 1.24, 0.48) * CFrame.Angles(math.rad(10), 0, 0), amethystMid, M.SmoothPlastic)
	addPart(parts, "BladeFrontMid", Vector3.new(0.28, 0.32, 0.48), CFrame.new(0, 1.00, -0.92) * CFrame.Angles(math.rad(-24), 0, 0), amethystDark, M.SmoothPlastic)
	addPart(parts, "BladeBackMid", Vector3.new(0.28, 0.32, 0.48), CFrame.new(0, 1.00, 0.92) * CFrame.Angles(math.rad(24), 0, 0), amethystDark, M.SmoothPlastic)
	addPart(parts, "BladeFrontTip", Vector3.new(0.20, 0.24, 0.44), CFrame.new(0, 0.68, -1.30) * CFrame.Angles(math.rad(-38), 0, 0), neonCore, M.Neon)
	addPart(parts, "BladeBackTip", Vector3.new(0.20, 0.24, 0.44), CFrame.new(0, 0.68, 1.30) * CFrame.Angles(math.rad(38), 0, 0), neonCore, M.Neon)

	addPart(parts, "CrystalShardFront", Vector3.new(0.20, 0.30, 0.20), CFrame.new(0, 1.48, -0.52) * CFrame.Angles(math.rad(-26), math.rad(45), 0), neonCore, M.Neon)
	addPart(parts, "CrystalShardBack", Vector3.new(0.20, 0.30, 0.20), CFrame.new(0, 1.48, 0.52) * CFrame.Angles(math.rad(26), math.rad(45), 0), neonCore, M.Neon)

	return {
		HandleColor = obsidian,
		Parts = parts,
		Effects = {
			LightColor = amethystMid,
			LightBrightness = 1.6,
			LightRange = 9,
			SparkleColor = neonCore,
			SparkleRate = 9,
		},
	}
end

-- 6. SolarPickaxe (Legendary) - white-gold shaft, golden head with neon edges, tilted golden halo ring & golden sparkles (16 parts)
local function buildSolar(): BuilderResult
	local parts: { PartSpec } = {}
	local pearlWhite = rgb(255, 250, 236)
	local goldDeep = rgb(232, 152, 22)
	local goldBright = rgb(255, 208, 46)
	local solarNeon = rgb(255, 240, 118)

	addPart(parts, "Pommel", Vector3.new(0.38, 0.26, 0.38), CFrame.new(0, -1.24, 0) * CFrame.Angles(0, math.rad(45), 0), goldBright, M.SmoothPlastic)
	addPart(parts, "GoldGripBand", Vector3.new(0.32, 0.28, 0.32), CFrame.new(0, -0.32, 0), goldDeep, M.SmoothPlastic)
	addPart(parts, "GoldCollar", Vector3.new(0.42, 0.24, 0.42), CFrame.new(0, 0.94, 0), goldBright, M.SmoothPlastic)

	addPart(parts, "HeadCenter", Vector3.new(0.48, 0.48, 0.52), CFrame.new(0, 1.28, 0), goldDeep, M.SmoothPlastic)
	addPart(parts, "SolarCore", Vector3.new(0.38, 0.38, 0.38), CFrame.new(0, 1.28, 0), solarNeon, M.Neon, Enum.PartType.Ball)

	-- Small tilted golden ring around the center (4 sleek segments)
	local ringPivot = CFrame.new(0, 1.28, 0) * CFrame.Angles(math.rad(28), 0, math.rad(24))
	local ringRadius = 0.58
	local ringLen = 0.86
	local ringThick = 0.11
	addPart(parts, "SolarRingTop", Vector3.new(ringLen, ringThick, ringThick), ringPivot * CFrame.new(0, ringRadius, 0), solarNeon, M.Neon)
	addPart(parts, "SolarRingBottom", Vector3.new(ringLen, ringThick, ringThick), ringPivot * CFrame.new(0, -ringRadius, 0), solarNeon, M.Neon)
	addPart(parts, "SolarRingLeft", Vector3.new(ringThick, ringLen, ringThick), ringPivot * CFrame.new(-ringRadius, 0, 0), goldBright, M.Neon)
	addPart(parts, "SolarRingRight", Vector3.new(ringThick, ringLen, ringThick), ringPivot * CFrame.new(ringRadius, 0, 0), goldBright, M.Neon)

	addPart(parts, "BladeFrontInner", Vector3.new(0.36, 0.40, 0.52), CFrame.new(0, 1.24, -0.50) * CFrame.Angles(math.rad(-10), 0, 0), goldBright, M.SmoothPlastic)
	addPart(parts, "BladeBackInner", Vector3.new(0.36, 0.40, 0.52), CFrame.new(0, 1.24, 0.50) * CFrame.Angles(math.rad(10), 0, 0), goldBright, M.SmoothPlastic)
	addPart(parts, "BladeFrontMid", Vector3.new(0.28, 0.32, 0.50), CFrame.new(0, 0.98, -0.96) * CFrame.Angles(math.rad(-24), 0, 0), goldDeep, M.SmoothPlastic)
	addPart(parts, "BladeBackMid", Vector3.new(0.28, 0.32, 0.50), CFrame.new(0, 0.98, 0.96) * CFrame.Angles(math.rad(24), 0, 0), goldDeep, M.SmoothPlastic)
	addPart(parts, "BladeFrontTip", Vector3.new(0.20, 0.24, 0.46), CFrame.new(0, 0.64, -1.36) * CFrame.Angles(math.rad(-38), 0, 0), solarNeon, M.Neon)
	addPart(parts, "BladeBackTip", Vector3.new(0.20, 0.24, 0.46), CFrame.new(0, 0.64, 1.36) * CFrame.Angles(math.rad(38), 0, 0), solarNeon, M.Neon)

	return {
		HandleColor = pearlWhite,
		Parts = parts,
		Effects = {
			LightColor = goldBright,
			LightBrightness = 2.0,
			LightRange = 11,
			SparkleColor = solarNeon,
			SparkleRate = 12,
		},
	}
end

local BUILDERS: { [string]: () -> BuilderResult } = {
	WoodenPickaxe = buildWooden,
	StonePickaxe = buildStone,
	MossyPickaxe = buildMossy,
	AquaPickaxe = buildAqua,
	AmethystPickaxe = buildAmethyst,
	SolarPickaxe = buildSolar,
}

local function makePart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	anchored: boolean,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	if shape then
		part.Shape = shape
	end
	part.Anchored = anchored
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function scaleCFrame(cf: CFrame, s: number): CFrame
	if s == 1 then
		return cf
	end
	local pos = cf.Position * s
	return CFrame.new(pos) * cf.Rotation
end

local function attachEffects(host: BasePart, effects: EffectSpec?, scale: number)
	if not effects then
		return
	end
	if effects.LightColor then
		local light = Instance.new("PointLight")
		light.Color = effects.LightColor
		light.Brightness = effects.LightBrightness or 1.2
		light.Range = (effects.LightRange or 8) * math.max(1, scale * 0.7)
		light.Parent = host
	end
	if effects.SparkleColor then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "PickaxeSparkles"
		emitter.Color = ColorSequence.new(effects.SparkleColor, Color3.new(1, 1, 1))
		emitter.LightEmission = 1
		emitter.LightInfluence = 0
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.16 * scale),
			NumberSequenceKeypoint.new(0.5, 0.24 * scale),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.7, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(0.45, 0.85)
		emitter.Rate = effects.SparkleRate or 10
		emitter.Speed = NumberRange.new(0.6 * scale, 1.8 * scale)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Parent = host
	end
end

local function populateParts(
	container: Instance,
	pickaxeId: string,
	anchored: boolean,
	scale: number,
	withEffects: boolean
): Part
	local cfg = PickaxeConfig.GetOrDefault(pickaxeId)
	local builder = BUILDERS[cfg.Id] or buildWooden
	local result = builder()

	local handle = makePart("Handle", Vector3.new(0.26, 2.65, 0.26) * scale, result.HandleColor, M.SmoothPlastic, anchored)
	handle.CFrame = CFrame.identity
	handle.Parent = container

	local effectHost: BasePart = handle
	for _, spec in result.Parts do
		local part = makePart(spec.Name, spec.Size * scale, spec.Color, spec.Material, anchored, spec.Shape)
		part.CFrame = handle.CFrame * scaleCFrame(spec.CFrame, scale)
		part.Parent = container

		if spec.Name == "HeadCenter" then
			effectHost = part
		end

		if not anchored then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = part
			weld.Parent = part
		end
	end

	if withEffects then
		attachEffects(effectHost, result.Effects, scale)
	end

	return handle
end

local PickaxeModel = {}

function PickaxeModel.CreateTool(idOrName: string): Tool
	local cfg = PickaxeConfig.GetOrDefault(idOrName)
	local tool = Instance.new("Tool")
	tool.Name = cfg.Name
	tool.ToolTip = cfg.Name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("PickaxeId", cfg.Id)
	-- Grip holds the lower shaft vertically with a slight forward tilt, front blade (-Z) aimed at the target
	tool.Grip = CFrame.new(0, -0.78, 0) * CFrame.Angles(math.rad(12), 0, 0)
	populateParts(tool, cfg.Id, false, 1, true)
	return tool
end

function PickaxeModel.CreatePreviewModel(idOrName: string, scale: number?, withEffects: boolean?): Model
	local cfg = PickaxeConfig.GetOrDefault(idOrName)
	local model = Instance.new("Model")
	model.Name = cfg.Id
	local handle = populateParts(model, cfg.Id, true, scale or 1, withEffects == true)
	model.PrimaryPart = handle
	return model
end

return PickaxeModel
