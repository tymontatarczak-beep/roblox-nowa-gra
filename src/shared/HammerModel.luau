--!strict
-- Shared 100% procedural Luau 3D candy Hammer model builder (PvP knockback tools).
-- Tier 0: Starter Hammer (simple, neutral gray base mallet given on spawn & respawn)
-- Tiers 1..5: Unlocked by completing Zones 1..5 in the Gobbler Index, styled to match each zone in a cohesive candy style without aggressive glow.
-- Works as equippable Tool in player's hand, in ViewportFrames (hotbar & Gobbler Index), and as preview props.
local GobblerIndexConfig = require(script.Parent.GobblerIndexConfig)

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

type BuilderResult = {
	HandleColor: Color3,
	Parts: { PartSpec },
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

-- Helper to build a chunky, rounded candy mallet head along the Z axis (front = -Z, back = +Z)
local function addCandyMalletHead(
	parts: { PartSpec },
	headY: number,
	headRadius: number,
	headLength: number,
	bodyColor: Color3,
	bandColor: Color3,
	faceColor: Color3,
	bumperColor: Color3
)
	local cylRot = CFrame.Angles(0, math.pi * 0.5, 0) -- Roblox Cylinder axis is X; rotate 90° around Y so cylinder axis aligns with Z
	local diam = headRadius * 2
	local halfZ = headLength * 0.5

	-- Main chunky mallet barrel
	addPart(
		parts,
		"HeadCenter",
		Vector3.new(headLength, diam, diam),
		CFrame.new(0, headY, 0) * cylRot,
		bodyColor,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)

	-- Center collar band wrapping the barrel
	addPart(
		parts,
		"HeadCenterBand",
		Vector3.new(headLength * 0.32, diam + 0.08, diam + 0.08),
		CFrame.new(0, headY, 0) * cylRot,
		bandColor,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)

	-- Front & back bevel rings
	local ringZ = halfZ - 0.10
	addPart(
		parts,
		"RingFront",
		Vector3.new(0.18, diam + 0.10, diam + 0.10),
		CFrame.new(0, headY, -ringZ) * cylRot,
		bandColor,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	addPart(
		parts,
		"RingBack",
		Vector3.new(0.18, diam + 0.10, diam + 0.10),
		CFrame.new(0, headY, ringZ) * cylRot,
		bandColor,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)

	-- Strike faces (front -Z & back +Z)
	local faceZ = halfZ + 0.06
	addPart(
		parts,
		"StrikeFaceFront",
		Vector3.new(0.16, diam * 0.90, diam * 0.90),
		CFrame.new(0, headY, -faceZ) * cylRot,
		faceColor,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	addPart(
		parts,
		"StrikeFaceBack",
		Vector3.new(0.16, diam * 0.90, diam * 0.90),
		CFrame.new(0, headY, faceZ) * cylRot,
		faceColor,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)

	-- Candy impact bumpers on both strike faces (clean SmoothPlastic, no harsh Neon glow)
	local padZ = halfZ + 0.14
	addPart(
		parts,
		"BumperFront",
		Vector3.new(0.12, diam * 0.62, diam * 0.62),
		CFrame.new(0, headY, -padZ) * cylRot,
		bumperColor,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	addPart(
		parts,
		"BumperBack",
		Vector3.new(0.12, diam * 0.62, diam * 0.62),
		CFrame.new(0, headY, padZ) * cylRot,
		bumperColor,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)
end

-- Tier 0: Starter Hammer (Simple, clean neutral GRAY base hammer)
local function buildStarterHammer(): BuilderResult
	local parts: { PartSpec } = {}
	local handleGray = rgb(132, 138, 148)
	local slateDark = rgb(94, 100, 110)
	local stoneGray = rgb(156, 162, 172)
	local lightGray = rgb(194, 200, 210)

	addPart(parts, "Pommel", Vector3.new(0.36, 0.22, 0.36), CFrame.new(0, -1.22, 0), slateDark, M.SmoothPlastic)
	addPart(parts, "GripBand", Vector3.new(0.32, 0.28, 0.32), CFrame.new(0, -0.46, 0), slateDark, M.SmoothPlastic)
	addPart(parts, "NeckCollar", Vector3.new(0.38, 0.20, 0.38), CFrame.new(0, 0.86, 0), slateDark, M.SmoothPlastic)

	local cylRot = CFrame.Angles(0, math.pi * 0.5, 0)
	local headY = 1.22
	local diam = 0.84
	local headLen = 1.32
	local halfZ = headLen * 0.5

	-- Simple neutral gray barrel
	addPart(
		parts,
		"HeadCenter",
		Vector3.new(headLen, diam, diam),
		CFrame.new(0, headY, 0) * cylRot,
		stoneGray,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	-- Simple center strap
	addPart(
		parts,
		"HeadCenterBand",
		Vector3.new(0.36, diam + 0.06, diam + 0.06),
		CFrame.new(0, headY, 0) * cylRot,
		slateDark,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	-- Clean flat gray strike caps
	addPart(
		parts,
		"StrikeFaceFront",
		Vector3.new(0.14, diam * 0.88, diam * 0.88),
		CFrame.new(0, headY, -(halfZ + 0.05)) * cylRot,
		lightGray,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	addPart(
		parts,
		"StrikeFaceBack",
		Vector3.new(0.14, diam * 0.88, diam * 0.88),
		CFrame.new(0, headY, halfZ + 0.05) * cylRot,
		lightGray,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	addPart(parts, "TopCap", Vector3.new(0.30, 0.14, 0.30), CFrame.new(0, 1.66, 0), slateDark, M.SmoothPlastic)

	return {
		HandleColor = handleGray,
		Parts = parts,
	}
end

-- Tier 1 (Zone 1 Meadow): Meadow Hammer (lush candy-green mallet with wood handle, vine wraps, blossom petals & sunny yellow flower center)
local function buildMeadowHammer(): BuilderResult
	local parts: { PartSpec } = {}
	local woodBrown = rgb(148, 96, 54)
	local mossDark = rgb(46, 146, 58)
	local meadowGreen = rgb(88, 216, 84)
	local pastelLime = rgb(164, 244, 122)
	local sunYellow = rgb(255, 222, 74)
	local blossomPink = rgb(255, 142, 188)

	addPart(parts, "Pommel", Vector3.new(0.40, 0.24, 0.40), CFrame.new(0, -1.24, 0), mossDark, M.SmoothPlastic)
	addPart(parts, "PommelLeaf", Vector3.new(0.28, 0.28, 0.28), CFrame.new(0, -1.38, 0), meadowGreen, M.SmoothPlastic, Enum.PartType.Ball)
	addPart(parts, "VineWrapLow", Vector3.new(0.34, 0.16, 0.34), CFrame.new(0, -0.48, 0) * CFrame.Angles(math.rad(14), 0, math.rad(16)), meadowGreen, M.SmoothPlastic)
	addPart(parts, "VineWrapHigh", Vector3.new(0.34, 0.16, 0.34), CFrame.new(0, 0.24, 0) * CFrame.Angles(math.rad(-14), 0, math.rad(-16)), meadowGreen, M.SmoothPlastic)
	addPart(parts, "NeckCollar", Vector3.new(0.44, 0.22, 0.44), CFrame.new(0, 0.86, 0), sunYellow, M.SmoothPlastic)

	addCandyMalletHead(parts, 1.26, 0.48, 1.52, meadowGreen, mossDark, pastelLime, sunYellow)

	-- Cute Meadow flower & leaf crown on top
	addPart(parts, "MossTuft", Vector3.new(0.44, 0.18, 0.48), CFrame.new(0, 1.76, 0), mossDark, M.SmoothPlastic)
	addPart(parts, "LeafLeft", Vector3.new(0.32, 0.12, 0.20), CFrame.new(-0.22, 1.84, 0) * CFrame.Angles(0, 0, math.rad(24)), pastelLime, M.SmoothPlastic)
	addPart(parts, "LeafRight", Vector3.new(0.32, 0.12, 0.20), CFrame.new(0.22, 1.84, 0) * CFrame.Angles(0, 0, math.rad(-24)), pastelLime, M.SmoothPlastic)
	addPart(parts, "FlowerPetal1", Vector3.new(0.36, 0.12, 0.18), CFrame.new(0, 1.90, 0), blossomPink, M.SmoothPlastic)
	addPart(parts, "FlowerPetal2", Vector3.new(0.18, 0.12, 0.36), CFrame.new(0, 1.90, 0), blossomPink, M.SmoothPlastic)
	addPart(parts, "FlowerCenter", Vector3.new(0.20, 0.20, 0.20), CFrame.new(0, 1.96, 0), sunYellow, M.SmoothPlastic, Enum.PartType.Ball)

	return {
		HandleColor = woodBrown,
		Parts = parts,
	}
end

-- Tier 2 (Zone 2 Desert): Desert Hammer (warm sandstone & golden pharaoh candy mallet with pyramid crest & oasis turquoise accents)
local function buildDesertHammer(): BuilderResult
	local parts: { PartSpec } = {}
	local sandstone = rgb(242, 206, 142)
	local amberGold = rgb(224, 136, 28)
	local sunGold = rgb(255, 202, 58)
	local desertCream = rgb(255, 236, 168)
	local oasisTeal = rgb(58, 224, 204)

	addPart(parts, "Pommel", Vector3.new(0.42, 0.26, 0.42), CFrame.new(0, -1.24, 0) * CFrame.Angles(0, math.rad(45), 0), sunGold, M.SmoothPlastic)
	addPart(parts, "PommelGem", Vector3.new(0.24, 0.24, 0.24), CFrame.new(0, -1.40, 0), oasisTeal, M.SmoothPlastic, Enum.PartType.Ball)
	addPart(parts, "GoldBandLow", Vector3.new(0.34, 0.20, 0.34), CFrame.new(0, -0.44, 0), amberGold, M.SmoothPlastic)
	addPart(parts, "GoldBandHigh", Vector3.new(0.34, 0.18, 0.34), CFrame.new(0, 0.24, 0), oasisTeal, M.SmoothPlastic)
	addPart(parts, "GoldCollar", Vector3.new(0.46, 0.24, 0.46), CFrame.new(0, 0.86, 0), sunGold, M.SmoothPlastic)

	addCandyMalletHead(parts, 1.28, 0.50, 1.62, sunGold, amberGold, desertCream, oasisTeal)

	-- Pharaoh turquoise side emblems & golden pyramid sun crest
	addPart(parts, "SideGemLeft", Vector3.new(0.16, 0.32, 0.32), CFrame.new(-0.52, 1.28, 0) * CFrame.Angles(math.rad(45), 0, 0), oasisTeal, M.SmoothPlastic)
	addPart(parts, "SideGemRight", Vector3.new(0.16, 0.32, 0.32), CFrame.new(0.52, 1.28, 0) * CFrame.Angles(math.rad(45), 0, 0), oasisTeal, M.SmoothPlastic)
	addPart(parts, "PyramidBase", Vector3.new(0.44, 0.16, 0.44), CFrame.new(0, 1.80, 0), amberGold, M.SmoothPlastic)
	addPart(parts, "SunCrest", Vector3.new(0.30, 0.30, 0.30), CFrame.new(0, 1.94, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)), oasisTeal, M.SmoothPlastic)

	return {
		HandleColor = sandstone,
		Parts = parts,
	}
end

-- Tier 3 (Zone 3 Frost): Frost Hammer (snowy glacier candy mallet with icy blue bands & frosted crystal crown)
local function buildFrostHammer(): BuilderResult
	local parts: { PartSpec } = {}
	local snowWhite = rgb(238, 250, 255)
	local glacierBlue = rgb(78, 188, 252)
	local deepFrost = rgb(36, 118, 206)
	local frostCyan = rgb(146, 236, 255)
	local royalLav = rgb(174, 128, 255)

	addPart(parts, "Pommel", Vector3.new(0.42, 0.26, 0.42), CFrame.new(0, -1.24, 0) * CFrame.Angles(0, math.rad(45), 0), deepFrost, M.SmoothPlastic)
	addPart(parts, "PommelIce", Vector3.new(0.26, 0.26, 0.26), CFrame.new(0, -1.40, 0) * CFrame.Angles(math.rad(45), math.rad(45), 0), frostCyan, M.SmoothPlastic)
	addPart(parts, "ShaftStripeLow", Vector3.new(0.32, 0.26, 0.32), CFrame.new(0, -0.44, 0), glacierBlue, M.SmoothPlastic)
	addPart(parts, "ShaftStripeHigh", Vector3.new(0.32, 0.26, 0.32), CFrame.new(0, 0.28, 0), glacierBlue, M.SmoothPlastic)
	addPart(parts, "FrostCollar", Vector3.new(0.48, 0.24, 0.48), CFrame.new(0, 0.86, 0), deepFrost, M.SmoothPlastic)

	addCandyMalletHead(parts, 1.30, 0.52, 1.72, glacierBlue, deepFrost, snowWhite, frostCyan)

	-- Candy ice crystal crown & side snowflakes
	addPart(parts, "SideCrystalLeft", Vector3.new(0.16, 0.34, 0.34), CFrame.new(-0.54, 1.30, 0) * CFrame.Angles(math.rad(45), 0, 0), snowWhite, M.SmoothPlastic)
	addPart(parts, "SideCrystalRight", Vector3.new(0.16, 0.34, 0.34), CFrame.new(0.54, 1.30, 0) * CFrame.Angles(math.rad(45), 0, 0), snowWhite, M.SmoothPlastic)
	addPart(parts, "SnowCap", Vector3.new(0.46, 0.18, 0.58), CFrame.new(0, 1.80, 0), snowWhite, M.SmoothPlastic)
	addPart(parts, "CrystalCrownCenter", Vector3.new(0.26, 0.44, 0.26), CFrame.new(0, 1.98, 0) * CFrame.Angles(0, math.rad(45), 0), frostCyan, M.SmoothPlastic)
	addPart(parts, "CrystalCrownFront", Vector3.new(0.20, 0.32, 0.20), CFrame.new(0, 1.88, -0.44) * CFrame.Angles(math.rad(-24), math.rad(45), 0), royalLav, M.SmoothPlastic)
	addPart(parts, "CrystalCrownBack", Vector3.new(0.20, 0.32, 0.20), CFrame.new(0, 1.88, 0.44) * CFrame.Angles(math.rad(24), math.rad(45), 0), royalLav, M.SmoothPlastic)

	return {
		HandleColor = snowWhite,
		Parts = parts,
	}
end

-- Tier 4 (Zone 4 Volcano): Volcano Hammer (dark obsidian & candy magma mallet with lava-orange ribs & flame crest)
local function buildVolcanoHammer(): BuilderResult
	local parts: { PartSpec } = {}
	local obsidian = rgb(46, 36, 54)
	local obsidianBody = rgb(68, 52, 78)
	local magmaRed = rgb(224, 52, 38)
	local lavaOrange = rgb(255, 118, 32)
	local emberYellow = rgb(255, 208, 64)

	addPart(parts, "Pommel", Vector3.new(0.44, 0.26, 0.44), CFrame.new(0, -1.26, 0) * CFrame.Angles(0, math.rad(45), 0), magmaRed, M.SmoothPlastic)
	addPart(parts, "PommelEmber", Vector3.new(0.26, 0.26, 0.26), CFrame.new(0, -1.42, 0), lavaOrange, M.SmoothPlastic, Enum.PartType.Ball)
	addPart(parts, "LavaRingLow", Vector3.new(0.34, 0.18, 0.34), CFrame.new(0, -0.42, 0), lavaOrange, M.SmoothPlastic)
	addPart(parts, "LavaRingHigh", Vector3.new(0.34, 0.18, 0.34), CFrame.new(0, 0.28, 0), lavaOrange, M.SmoothPlastic)
	addPart(parts, "ObsidianCollar", Vector3.new(0.50, 0.24, 0.50), CFrame.new(0, 0.88, 0), magmaRed, M.SmoothPlastic)

	addCandyMalletHead(parts, 1.32, 0.55, 1.82, obsidianBody, magmaRed, lavaOrange, emberYellow)

	-- Candy magma veins & volcano crater crest
	addPart(parts, "MagmaVeinLeft", Vector3.new(0.16, 0.36, 0.90), CFrame.new(-0.55, 1.32, 0), lavaOrange, M.SmoothPlastic)
	addPart(parts, "MagmaVeinRight", Vector3.new(0.16, 0.36, 0.90), CFrame.new(0.55, 1.32, 0), lavaOrange, M.SmoothPlastic)
	addPart(parts, "VolcanoCrest", Vector3.new(0.36, 0.34, 0.52), CFrame.new(0, 1.92, 0), magmaRed, M.SmoothPlastic)
	addPart(parts, "VolcanoFlameMid", Vector3.new(0.28, 0.28, 0.32), CFrame.new(0, 2.06, 0), lavaOrange, M.SmoothPlastic)
	addPart(parts, "VolcanoFlameTip", Vector3.new(0.22, 0.28, 0.22), CFrame.new(0, 2.18, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)), emberYellow, M.SmoothPlastic)

	return {
		HandleColor = obsidian,
		Parts = parts,
	}
end

-- Tier 5 (Zone 5 Cosmic): Cosmic Hammer (candy-striped galactic mallet with violet/turquoise/pink planet ring & star crest)
local function buildCosmicHammer(): BuilderResult
	local parts: { PartSpec } = {}
	local candyWhite = rgb(250, 244, 255)
	local candyStripePink = rgb(246, 94, 192)
	local cosmicViolet = rgb(134, 58, 232)
	local cosmicMagenta = rgb(206, 72, 236)
	local candyTurquoise = rgb(72, 234, 228)
	local starGold = rgb(255, 214, 68)

	addPart(parts, "PommelGold", Vector3.new(0.46, 0.24, 0.46), CFrame.new(0, -1.28, 0) * CFrame.Angles(0, math.rad(45), 0), starGold, M.SmoothPlastic)
	addPart(parts, "PommelGem", Vector3.new(0.28, 0.28, 0.28), CFrame.new(0, -1.44, 0), candyTurquoise, M.SmoothPlastic, Enum.PartType.Ball)

	local stripeYs = { -0.82, -0.40, 0.02, 0.44 }
	for idx, y in stripeYs do
		addPart(
			parts,
			"CandyStripe_" .. tostring(idx),
			Vector3.new(0.32, 0.18, 0.32),
			CFrame.new(0, y, 0) * CFrame.Angles(math.rad(10), 0, math.rad(8)),
			candyStripePink,
			M.SmoothPlastic
		)
	end

	addPart(parts, "GoldCollar", Vector3.new(0.52, 0.24, 0.52), CFrame.new(0, 0.88, 0), starGold, M.SmoothPlastic)

	addCandyMalletHead(parts, 1.34, 0.58, 1.94, cosmicViolet, starGold, cosmicMagenta, candyTurquoise)

	-- Candy planetary orbit frame & star emblem on top (SmoothPlastic, no harsh glow)
	local ringPivot = CFrame.new(0, 1.34, 0) * CFrame.Angles(math.rad(22), 0, math.rad(20))
	local r = 0.72
	addPart(parts, "CosmicHaloTop", Vector3.new(1.04, 0.12, 0.12), ringPivot * CFrame.new(0, r, 0), candyTurquoise, M.SmoothPlastic)
	addPart(parts, "CosmicHaloBottom", Vector3.new(1.04, 0.12, 0.12), ringPivot * CFrame.new(0, -r, 0), candyTurquoise, M.SmoothPlastic)
	addPart(parts, "CosmicHaloLeft", Vector3.new(0.12, 1.04, 0.12), ringPivot * CFrame.new(-r, 0, 0), candyStripePink, M.SmoothPlastic)
	addPart(parts, "CosmicHaloRight", Vector3.new(0.12, 1.04, 0.12), ringPivot * CFrame.new(r, 0, 0), candyStripePink, M.SmoothPlastic)

	addPart(parts, "CosmicCrownBase", Vector3.new(0.38, 0.24, 0.44), CFrame.new(0, 1.96, 0), starGold, M.SmoothPlastic)
	addPart(parts, "CosmicStarGem", Vector3.new(0.30, 0.30, 0.30), CFrame.new(0, 2.16, 0) * CFrame.Angles(math.rad(45), math.rad(45), 0), candyTurquoise, M.SmoothPlastic)

	return {
		HandleColor = candyWhite,
		Parts = parts,
	}
end

local BUILDERS_BY_TIER: { [number]: () -> BuilderResult } = {
	[0] = buildStarterHammer,
	[1] = buildMeadowHammer,
	[2] = buildDesertHammer,
	[3] = buildFrostHammer,
	[4] = buildVolcanoHammer,
	[5] = buildCosmicHammer,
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

-- Crisp, readable non-glowing swoosh trail attached to the mallet head for swing animation feedback
local function attachSwingTrail(handle: BasePart, scale: number, tier: number)
	local spec = GobblerIndexConfig.GetHammerSpec(tier)
	local primaryColor = if spec then spec.PrimaryColor else rgb(172, 178, 190)
	local secondaryColor = if spec then spec.AccentColor else rgb(225, 230, 238)

	local attTop = Instance.new("Attachment")
	attTop.Name = "TrailAttachmentTop"
	attTop.Position = Vector3.new(0, 1.56 * scale, -1.12 * scale)
	attTop.Parent = handle

	local attBottom = Instance.new("Attachment")
	attBottom.Name = "TrailAttachmentBottom"
	attBottom.Position = Vector3.new(0, 0.96 * scale, -0.18 * scale)
	attBottom.Parent = handle

	local trail = Instance.new("Trail")
	trail.Name = "SwingTrail"
	trail.Attachment0 = attTop
	trail.Attachment1 = attBottom
	trail.Enabled = false
	trail.FaceCamera = true
	trail.Lifetime = 0.18
	trail.MinLength = 0.04
	trail.LightEmission = 0.15
	trail.LightInfluence = 0.85
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, primaryColor),
		ColorSequenceKeypoint.new(0.55, secondaryColor),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(245, 248, 255)),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(0.55, 0.48),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.6, 0.72),
		NumberSequenceKeypoint.new(1, 0.08),
	})
	trail.Parent = handle
end

local function resolveTier(tierOrId: number | string | nil): number
	if type(tierOrId) == "number" then
		return math.clamp(math.floor(tierOrId), 0, 5)
	elseif type(tierOrId) == "string" then
		for tier = 0, 5 do
			local spec = GobblerIndexConfig.GetHammerSpec(tier)
			if spec and (spec.Id == tierOrId or spec.Name == tierOrId) then
				return tier
			end
		end
	end
	return 0
end

local function populateParts(
	container: Instance,
	tier: number,
	anchored: boolean,
	scale: number
): Part
	local builder = BUILDERS_BY_TIER[tier] or buildStarterHammer
	local result = builder()

	local handle = makePart("Handle", Vector3.new(0.28, 2.55, 0.28) * scale, result.HandleColor, M.SmoothPlastic, anchored)
	handle.CFrame = CFrame.identity
	handle.Parent = container

	for _, spec in result.Parts do
		local part = makePart(spec.Name, spec.Size * scale, spec.Color, spec.Material, anchored, spec.Shape)
		part.CFrame = handle.CFrame * scaleCFrame(spec.CFrame, scale)
		part.Parent = container

		if not anchored then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = part
			weld.Parent = part
		end
	end

	if not anchored then
		attachSwingTrail(handle, scale, tier)
	end

	return handle
end

local HammerModel = {}

function HammerModel.CreateTool(tierOrId: (number | string)?): Tool
	local tier = resolveTier(tierOrId)
	local spec = GobblerIndexConfig.GetHammerSpec(tier) or GobblerIndexConfig.GetHammerSpec(0)
	local name = if spec then spec.Name else "Starter Hammer"
	local id = if spec then spec.Id else "StarterHammer"

	local tool = Instance.new("Tool")
	tool.Name = name
	tool.ToolTip = string.format("%s (PvP Knockback)", name)
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("HammerTier", tier)
	tool:SetAttribute("HammerId", id)
	tool:SetAttribute("IsHammer", true)
	-- Grip holds the lower shaft vertically with a slight forward tilt, front mallet face (-Z) aimed at the target
	tool.Grip = CFrame.new(0, -0.78, 0) * CFrame.Angles(math.rad(10), 0, 0)
	populateParts(tool, tier, false, 1)
	return tool
end

function HammerModel.CreatePreviewModel(tierOrId: (number | string)?, scale: number?, _withEffects: boolean?): Model
	local tier = resolveTier(tierOrId)
	local spec = GobblerIndexConfig.GetHammerSpec(tier)
	local model = Instance.new("Model")
	model.Name = if spec then spec.Id else "StarterHammer"
	local handle = populateParts(model, tier, true, scale or 1)
	model.PrimaryPart = handle
	return model
end

return HammerModel
