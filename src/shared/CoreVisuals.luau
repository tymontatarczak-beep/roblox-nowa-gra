--!strict
-- Shared 3D Core model builder used by meteors, overhead Carry Mode, hotbar ViewportFrames, and base Incubator pads.
-- ZERO external rbxassetid:// assets — SmoothPlastic, Neon, PointLight, ParticleEmitter, and primitives only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))

local CoreVisuals = {}

local BASE_RADIUS = 1.15 -- compact, neat radius at scale 1
local A = CFrame.Angles
local M = Enum.Material
local BLOCK = Enum.PartType.Block
local BALL = Enum.PartType.Ball
local CYL = Enum.PartType.Cylinder

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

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
	light:SetAttribute("BaseBrightness", brightness)
	light:SetAttribute("BaseRange", range)
	light.Parent = parent
	return light
end

-- Subtle minimalist particle aura (delicate luminous sparkles drifting/falling softly around the orb)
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

-- ============================================================================
-- DEDICATED ZONE 1 CORE BUILDERS
-- ============================================================================

local coreBuilders: { [string]: (Model, number, boolean) -> BasePart } = {}

-- 1. MossStone Core: neat matte stone orb with a subtle carved band
coreBuilders.MossStone = function(coreModel, r, _withEffects)
	local main = makePart(coreModel, BALL, Vector3.one * (1.22 * r), CFrame.new(), rgb(206, 212, 222), M.SmoothPlastic, 0, 0.05)
	makePart(coreModel, CYL, Vector3.new(0.24 * r, 1.26 * r, 1.26 * r), A(0.18, 0.2, math.pi * 0.5 + 0.14), rgb(166, 174, 188), M.SmoothPlastic, 0, 0.04)
	makePart(coreModel, BALL, Vector3.new(0.66 * r, 0.32 * r, 0.66 * r), CFrame.new(0, 0.46 * r, 0), rgb(228, 234, 242), M.SmoothPlastic, 0.12, 0.06)
	return main
end

-- 2. RootClod Core: warm glowing amber pebble
coreBuilders.RootClod = function(coreModel, r, _withEffects)
	local main = makePart(coreModel, BALL, Vector3.new(1.24 * r, 1.08 * r, 1.18 * r), A(0.12, 0.3, 0.08), rgb(216, 138, 46), M.SmoothPlastic, 0.14, 0.16)
	makePart(coreModel, BALL, Vector3.new(0.74 * r, 0.66 * r, 0.72 * r), A(0.12, 0.3, 0.08), rgb(255, 198, 76), M.Neon, 0.18)
	makePart(coreModel, BALL, Vector3.new(0.62 * r, 0.48 * r, 0.62 * r), CFrame.new(0.26 * r, 0.2 * r, 0.18 * r), rgb(242, 168, 64), M.SmoothPlastic, 0.1, 0.14)
	return main
end

-- 3. BarkCore Core: smooth forest-green acorn with cap and stem
coreBuilders.BarkCore = function(coreModel, r, _withEffects)
	local main = makePart(coreModel, BALL, Vector3.new(1.04 * r, 1.24 * r, 1.04 * r), CFrame.new(0, -0.08 * r, 0), rgb(86, 214, 92), M.SmoothPlastic, 0, 0.08)
	makePart(coreModel, BALL, Vector3.new(1.16 * r, 0.56 * r, 1.16 * r), CFrame.new(0, 0.42 * r, 0), rgb(128, 82, 48), M.SmoothPlastic)
	makePart(coreModel, CYL, Vector3.new(0.16 * r, 1.2 * r, 1.2 * r), CFrame.new(0, 0.32 * r, 0) * A(0, 0, math.pi * 0.5), rgb(104, 64, 36), M.SmoothPlastic)
	makePart(coreModel, BLOCK, Vector3.new(0.16 * r, 0.36 * r, 0.16 * r), CFrame.new(0.04 * r, 0.78 * r, 0) * A(0.15, 0.2, -0.18), rgb(96, 58, 32), M.SmoothPlastic)
	return main
end

-- 4. BloomRock Core: polygonal neon lime crystal
coreBuilders.BloomRock = function(coreModel, r, withEffects)
	local main = makePart(coreModel, BLOCK, Vector3.new(0.84 * r, 1.28 * r, 0.84 * r), A(0.35, 0.6, 0.25), rgb(152, 255, 74), M.Neon)
	makePart(coreModel, BLOCK, Vector3.new(0.76 * r, 1.06 * r, 0.76 * r), A(-0.42, 1.2, 0.55), rgb(192, 255, 122), M.Neon, 0.1)
	makePart(coreModel, BLOCK, Vector3.new(0.68 * r, 0.88 * r, 0.68 * r), A(0.72, -0.65, -0.45), rgb(118, 245, 68), M.Neon, 0.12)
	makeWedge(coreModel, Vector3.new(0.42 * r, 0.52 * r, 0.42 * r), CFrame.new(0, 0.62 * r, 0) * A(0.15, 0.5, 0.1), rgb(212, 255, 152), M.Neon, 0.08)
	if withEffects then
		addLight(main, rgb(148, 255, 82), 8.5 * r, 1.15)
	end
	return main
end

-- 5. HoneyRock Core: glowing golden-honey faceted crystal
coreBuilders.HoneyRock = function(coreModel, r, withEffects)
	local main = makePart(coreModel, BLOCK, Vector3.one * (1.16 * r), A(0.28, 0.55, 0.22), rgb(255, 174, 32), M.SmoothPlastic, 0.26, 0.16)
	makePart(coreModel, BLOCK, Vector3.new(0.92 * r, 1.14 * r, 0.92 * r), A(-0.35, 1.15, 0.42), rgb(255, 192, 42), M.SmoothPlastic, 0.3, 0.12)
	makePart(coreModel, BLOCK, Vector3.one * (0.68 * r), A(0.28, 0.55, 0.22), rgb(255, 228, 84), M.Neon, 0.04)
	if withEffects then
		addLight(main, rgb(255, 195, 52), 9 * r, 1.2)
	end
	return main
end

-- 6. AquaCrystal Core: polyhedral glowing sky-blue crystal
coreBuilders.AquaCrystal = function(coreModel, r, withEffects)
	local main = makePart(coreModel, BLOCK, Vector3.new(0.86 * r, 1.32 * r, 0.86 * r), A(0.3, 0.4, 0.2), rgb(58, 214, 255), M.Neon)
	makePart(coreModel, BLOCK, Vector3.new(0.82 * r, 1.14 * r, 0.82 * r), A(-0.5, 1.1, 0.45), rgb(124, 244, 255), M.Neon, 0.12)
	makePart(coreModel, BLOCK, Vector3.new(0.76 * r, 0.98 * r, 0.76 * r), A(0.65, -0.7, -0.45), rgb(42, 176, 255), M.Neon, 0.14)
	makeWedge(coreModel, Vector3.new(0.46 * r, 0.58 * r, 0.46 * r), CFrame.new(0, 0.66 * r, 0) * A(0.1, 0.4, -0.1), rgb(168, 250, 255), M.Neon, 0.08)
	if withEffects then
		addLight(main, rgb(68, 210, 255), 10.5 * r, 1.35)
		addMinimalistAura(
			main,
			"CoreBubbles",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(175, 248, 255)),
				ColorSequenceKeypoint.new(1, rgb(62, 190, 255)),
			}),
			7,
			true
		)
	end
	return main
end

-- 7. AmethystGeode Core: pulsing neon purple orb with small crystal spikes
coreBuilders.AmethystGeode = function(coreModel, r, withEffects)
	local baseSize = Vector3.one * (1.18 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), rgb(196, 70, 255), M.Neon)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)

	makePart(coreModel, BALL, Vector3.one * (1.34 * r), CFrame.new(), rgb(245, 118, 255), M.Neon, 0.72)

	local spikeDirs = {
		Vector3.new(0, 1, 0),
		Vector3.new(0.85, 0.45, 0.25).Unit,
		Vector3.new(-0.82, 0.42, 0.38).Unit,
		Vector3.new(0.2, 0.35, -0.92).Unit,
		Vector3.new(-0.35, -0.35, 0.86).Unit,
	}
	for i, d in spikeDirs do
		local tipPos = d * (0.68 * r)
		local col = if i % 2 == 1 then rgb(232, 108, 255) else rgb(162, 52, 245)
		makeWedge(coreModel, Vector3.new(0.24 * r, 0.26 * r, 0.56 * r), CFrame.lookAt(tipPos, tipPos + d), col, M.Neon, 0.06)
	end

	if withEffects then
		addLight(main, rgb(195, 75, 255), 11.5 * r, 1.5)
		addMinimalistAura(
			main,
			"AmethystSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 170, 255)),
				ColorSequenceKeypoint.new(0.5, rgb(195, 72, 255)),
				ColorSequenceKeypoint.new(1, rgb(128, 42, 235)),
			}),
			9,
			false
		)
	end
	return main
end

-- 8. SolarRelic Core: rich golden orb with crown accents and its own thin glowing ring
coreBuilders.SolarRelic = function(coreModel, r, withEffects)
	local main = makePart(coreModel, BALL, Vector3.one * (1.14 * r), CFrame.new(), rgb(255, 224, 70), M.Neon)
	makePart(coreModel, BLOCK, Vector3.new(0.46 * r, 0.46 * r, 0.46 * r), CFrame.new(0, 0.46 * r, 0) * A(0.78, 0.78, 0), rgb(255, 244, 155), M.Neon, 0.08)
	makePart(coreModel, BLOCK, Vector3.new(0.38 * r, 0.38 * r, 0.38 * r), CFrame.new(0, -0.44 * r, 0) * A(0.78, 0.78, 0), rgb(255, 198, 44), M.SmoothPlastic, 0, 0.25)

	local ringTilt = A(math.rad(24), 0, math.rad(-14))
	local ringRadius = 0.94 * r
	local segCount = 8
	local segLen = (2 * math.pi * ringRadius / segCount) * 1.12
	for i = 0, segCount - 1 do
		local ang = i * (math.pi * 2 / segCount)
		local localCf = ringTilt * CFrame.new(math.cos(ang) * ringRadius, 0, math.sin(ang) * ringRadius) * A(0, -ang, 0)
		makePart(coreModel, BLOCK, Vector3.new(0.1 * r, 0.1 * r, segLen), localCf, rgb(255, 242, 130), M.Neon, 0.06)
	end

	if withEffects then
		addLight(main, rgb(255, 212, 60), 13.5 * r, 1.7)
		addMinimalistAura(
			main,
			"SolarSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 255, 215)),
				ColorSequenceKeypoint.new(0.5, rgb(255, 212, 48)),
				ColorSequenceKeypoint.new(1, rgb(255, 155, 25)),
			}),
			11,
			false
		)
	end
	return main
end

-- ============================================================================
-- DEDICATED ZONE 2 (DESERT) CORE / ORB BUILDERS
-- ============================================================================

-- 1. SandyGobbler Orb: warm desert-sandstone orb with carved dune band & small smooth pebbles on top
coreBuilders.SandyGobbler = function(coreModel, r, _withEffects)
	local sandMain = rgb(242, 202, 128)
	local sandLight = rgb(255, 228, 168)
	local sandDark = rgb(204, 158, 92)

	local main = makePart(coreModel, BALL, Vector3.one * (1.22 * r), CFrame.new(), sandMain, M.SmoothPlastic, 0, 0.06)
	makePart(coreModel, CYL, Vector3.new(0.22 * r, 1.28 * r, 1.28 * r), A(0.18, 0.25, math.pi * 0.5 + 0.14), sandDark, M.SmoothPlastic)
	makePart(coreModel, BALL, Vector3.new(0.46 * r, 0.26 * r, 0.42 * r), CFrame.new(0.06 * r, 0.56 * r, 0), sandLight, M.SmoothPlastic)
	makePart(coreModel, BALL, Vector3.new(0.32 * r, 0.22 * r, 0.3 * r), CFrame.new(-0.24 * r, 0.52 * r, 0.12 * r), sandDark, M.SmoothPlastic)
	makePart(coreModel, BALL, Vector3.new(0.26 * r, 0.18 * r, 0.26 * r), CFrame.new(0.22 * r, 0.5 * r, -0.16 * r), sandMain, M.SmoothPlastic)
	return main
end

-- 2. CactusGobbler Orb: succulent green cactus orb with vertical ribs, tiny spines, and a cute pink flower on top
coreBuilders.CactusGobbler = function(coreModel, r, _withEffects)
	local cactusGreen = rgb(74, 208, 88)
	local ribLight = rgb(128, 242, 118)
	local petalPink = rgb(255, 108, 184)

	local main = makePart(coreModel, BALL, Vector3.new(1.18 * r, 1.26 * r, 1.18 * r), CFrame.new(), cactusGreen, M.SmoothPlastic)
	for i = 0, 5 do
		local ang = i * (math.pi / 3)
		local rPos = Vector3.new(math.cos(ang) * 0.48 * r, 0, math.sin(ang) * 0.48 * r)
		makePart(coreModel, BALL, Vector3.new(0.2 * r, 1.12 * r, 0.2 * r), CFrame.new(rPos), ribLight, M.SmoothPlastic)
	end
	-- Cute pink flower on crown
	local fBase = CFrame.new(0, 0.64 * r, 0)
	makePart(coreModel, BALL, Vector3.one * (0.24 * r), fBase * CFrame.new(0, 0.05 * r, 0), rgb(255, 232, 68), M.Neon)
	for i = 1, 5 do
		local ang = (i - 1) * (math.pi * 2 / 5)
		local pOff = Vector3.new(math.cos(ang) * 0.22 * r, 0.02 * r, math.sin(ang) * 0.22 * r)
		makePart(coreModel, BALL, Vector3.new(0.24 * r, 0.14 * r, 0.24 * r), fBase * CFrame.new(pOff), petalPink, M.SmoothPlastic)
	end
	return main
end

-- 3. ScorpionGobbler Orb: glowing amber-orange orb with chitin armor bands and a curved stinger barb on top
coreBuilders.ScorpionGobbler = function(coreModel, r, withEffects)
	local amberOuter = rgb(238, 126, 40)
	local amberGlow = rgb(255, 188, 56)
	local chitinDark = rgb(176, 78, 22)

	local main = makePart(coreModel, BALL, Vector3.one * (1.2 * r), CFrame.new(), amberOuter, M.SmoothPlastic, 0.18, 0.16)
	makePart(coreModel, BALL, Vector3.one * (0.82 * r), CFrame.new(), amberGlow, M.Neon, 0.08)
	makePart(coreModel, CYL, Vector3.new(0.2 * r, 1.26 * r, 1.26 * r), A(0.25, 0.2, math.pi * 0.5), chitinDark, M.SmoothPlastic)
	-- Small curved stinger crest on top
	makePart(coreModel, BALL, Vector3.new(0.28 * r, 0.28 * r, 0.32 * r), CFrame.new(0, 0.62 * r, 0.08 * r), chitinDark, M.SmoothPlastic)
	makeWedge(coreModel, Vector3.new(0.16 * r, 0.2 * r, 0.38 * r), CFrame.new(0, 0.72 * r, -0.14 * r) * A(math.rad(-20), 0, 0), amberGlow, M.Neon)
	if withEffects then
		addLight(main, amberGlow, 8.5 * r, 1.15)
	end
	return main
end

-- 4. ScarabGobbler Orb: glossy turquoise-emerald scarab jewel orb with golden wing seam & tiny golden horns
coreBuilders.ScarabGobbler = function(coreModel, r, withEffects)
	local emeraldMain = rgb(32, 218, 190)
	local emeraldNeon = rgb(88, 252, 224)
	local goldTrim = rgb(255, 208, 54)

	local main = makePart(coreModel, BALL, Vector3.new(1.18 * r, 1.24 * r, 1.22 * r), CFrame.new(), emeraldMain, M.SmoothPlastic, 0.1, 0.26)
	makePart(coreModel, BALL, Vector3.one * (0.82 * r), CFrame.new(), emeraldNeon, M.Neon, 0.14)
	-- Golden scarab wing divider & waist belt
	makePart(coreModel, CYL, Vector3.new(0.14 * r, 1.28 * r, 1.28 * r), A(0, 0, 0), goldTrim, M.SmoothPlastic, 0, 0.26)
	makePart(coreModel, CYL, Vector3.new(0.16 * r, 1.28 * r, 1.28 * r), A(0, 0, math.pi * 0.5), goldTrim, M.SmoothPlastic, 0, 0.26)
	for _, side in { -1, 1 } do
		makeWedge(coreModel, Vector3.new(0.14 * r, 0.18 * r, 0.36 * r), CFrame.new(side * 0.22 * r, 0.68 * r, 0) * A(math.rad(72), 0, -side * math.rad(22)), goldTrim, M.SmoothPlastic)
	end
	if withEffects then
		addLight(main, emeraldNeon, 9 * r, 1.2)
	end
	return main
end

-- 5. MummyGobbler Orb: wrapped in criss-crossing cream-white bandages with glowing neon-cyan eyes peeking out
coreBuilders.MummyGobbler = function(coreModel, r, withEffects)
	local bandageLight = rgb(248, 242, 224)
	local bandageWarm = rgb(224, 214, 188)
	local shadowDark = rgb(24, 22, 36)
	local eyeCyan = rgb(62, 238, 255)

	local main = makePart(coreModel, BALL, Vector3.one * (1.2 * r), CFrame.new(), bandageLight, M.SmoothPlastic)
	-- Criss-crossing bandage wraps
	makePart(coreModel, CYL, Vector3.new(0.24 * r, 1.26 * r, 1.26 * r), A(0.28, 0.15, math.pi * 0.5 + 0.22), bandageWarm, M.SmoothPlastic)
	makePart(coreModel, CYL, Vector3.new(0.22 * r, 1.27 * r, 1.27 * r), A(-0.24, 0.35, math.pi * 0.5 - 0.26), bandageLight, M.SmoothPlastic)
	makePart(coreModel, CYL, Vector3.new(0.2 * r, 1.25 * r, 1.25 * r), CFrame.new(0, 0.26 * r, 0) * A(0.15, -0.2, math.pi * 0.5 + 0.12), bandageWarm, M.SmoothPlastic)
	-- Dark slit & glowing neon-cyan mummy eyes
	makePart(coreModel, BLOCK, Vector3.new(0.76 * r, 0.26 * r, 0.22 * r), CFrame.new(0, 0.08 * r, -0.52 * r), shadowDark, M.SmoothPlastic)
	for _, side in { -1, 1 } do
		makePart(coreModel, BALL, Vector3.new(0.2 * r, 0.2 * r, 0.12 * r), CFrame.new(side * 0.2 * r, 0.08 * r, -0.59 * r), eyeCyan, M.Neon)
	end

	if withEffects then
		addLight(main, eyeCyan, 10.5 * r, 1.35)
		addMinimalistAura(
			main,
			"CoreMummyMotes",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(210, 252, 255)),
				ColorSequenceKeypoint.new(1, eyeCyan),
			}),
			7,
			true
		)
	end
	return main
end

-- 6. PharaohGobbler Orb: royal lapis-blue & gold orb encircled by a gleaming golden ring and cobra crown
coreBuilders.PharaohGobbler = function(coreModel, r, withEffects)
	local lapisBlue = rgb(36, 64, 158)
	local royalGold = rgb(255, 206, 48)
	local neonGold = rgb(255, 236, 98)
	local turquoiseNeon = rgb(48, 234, 214)

	local baseSize = Vector3.one * (1.16 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), lapisBlue, M.SmoothPlastic, 0, 0.18)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)

	-- Golden Nemes stripes & cobra gem on top
	makePart(coreModel, CYL, Vector3.new(0.18 * r, 1.22 * r, 1.22 * r), A(0, 0, 0), royalGold, M.SmoothPlastic, 0, 0.25)
	makePart(coreModel, CYL, Vector3.new(0.16 * r, 1.22 * r, 1.22 * r), A(0, math.pi * 0.33, 0), royalGold, M.SmoothPlastic, 0, 0.25)
	makePart(coreModel, CYL, Vector3.new(0.16 * r, 1.22 * r, 1.22 * r), A(0, -math.pi * 0.33, 0), royalGold, M.SmoothPlastic, 0, 0.25)
	makePart(coreModel, BALL, Vector3.one * (0.28 * r), CFrame.new(0, 0.62 * r, 0), neonGold, M.Neon)
	makePart(coreModel, BALL, Vector3.one * (0.18 * r), CFrame.new(0, 0.74 * r, 0), turquoiseNeon, M.Neon)

	-- Golden ring around the orb
	local ringTilt = A(math.rad(18), 0, math.rad(-14))
	local ringRadius = 0.88 * r
	local segCount = 8
	local segLen = (2 * math.pi * ringRadius / segCount) * 1.12
	for i = 0, segCount - 1 do
		local ang = i * (math.pi * 2 / segCount)
		local localCf = ringTilt * CFrame.new(math.cos(ang) * ringRadius, 0, math.sin(ang) * ringRadius) * A(0, -ang, 0)
		makePart(coreModel, BLOCK, Vector3.new(0.11 * r, 0.11 * r, segLen), localCf, neonGold, M.Neon, 0.04)
	end

	if withEffects then
		addLight(main, neonGold, 11.5 * r, 1.5)
		addMinimalistAura(
			main,
			"PharaohOrbSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 252, 200)),
				ColorSequenceKeypoint.new(0.6, royalGold),
				ColorSequenceKeypoint.new(1, turquoiseNeon),
			}),
			9,
			false
		)
	end
	return main
end

-- 7. SolarSphinx Orb: blazing golden-fire solar orb with golden halo ring and 8 sun-ray spikes
coreBuilders.SolarSphinx = function(coreModel, r, withEffects)
	local solarGold = rgb(255, 222, 68)
	local solarFire = rgb(255, 128, 28)
	local solarWhite = rgb(255, 252, 218)

	local main = makePart(coreModel, BALL, Vector3.one * (1.14 * r), CFrame.new(), solarGold, M.Neon)
	makePart(coreModel, BALL, Vector3.one * (1.28 * r), CFrame.new(), solarFire, M.Neon, 0.65)

	-- Golden sun ring + 8 outward sun-ray spikes
	local ringTilt = A(math.rad(22), 0, math.rad(-16))
	local ringRadius = 0.92 * r
	local segCount = 8
	local segLen = (2 * math.pi * ringRadius / segCount) * 1.12
	for i = 0, segCount - 1 do
		local ang = i * (math.pi * 2 / segCount)
		local c = math.cos(ang)
		local sn = math.sin(ang)
		local localCf = ringTilt * CFrame.new(c * ringRadius, 0, sn * ringRadius) * A(0, -ang, 0)
		makePart(coreModel, BLOCK, Vector3.new(0.1 * r, 0.1 * r, segLen), localCf, solarWhite, M.Neon, 0.04)

		local rayPos = Vector3.new(c * (ringRadius + 0.18 * r), 0, sn * (ringRadius + 0.18 * r))
		local rayOut = Vector3.new(c, 0, sn)
		local rayCol = if i % 2 == 0 then solarGold else solarFire
		makeWedge(coreModel, Vector3.new(0.12 * r, 0.18 * r, 0.32 * r), ringTilt * CFrame.lookAt(rayPos, rayPos + rayOut), rayCol, M.Neon, 0.04)
	end

	if withEffects then
		addLight(main, solarGold, 14 * r, 1.8)
		addMinimalistAura(
			main,
			"SolarSphinxOrbSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, solarWhite),
				ColorSequenceKeypoint.new(0.5, solarGold),
				ColorSequenceKeypoint.new(1, solarFire),
			}),
			11,
			false
		)
	end
	return main
end

-- 8. NebulaGobbler Orb (COSMIC): semi-transparent purple cosmic orb with swirling neon core, 3D stars inside, and crossed planetary rings
coreBuilders.NebulaGobbler = function(coreModel, r, withEffects)
	local cosmicShell = Color3.fromHex("#A83BFF")
	local coreNeon = Color3.fromHex("#D95CFF")
	local cosmicNeon = Color3.fromHex("#D46BFF")
	local cyanStar = rgb(96, 245, 255)
	local pureWhite = rgb(252, 254, 255)

	-- Swirling/pulsing neon purple-pink inner core
	local baseSize = Vector3.one * (0.78 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), coreNeon, M.Neon, 0.04)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)

	-- Inner bright galactic heart
	makePart(coreModel, BALL, Vector3.one * (0.46 * r), CFrame.new(), pureWhite, M.Neon, 0.1)

	-- Semi-transparent deep cosmic purple outer shell
	makePart(coreModel, BALL, Vector3.one * (1.22 * r), CFrame.new(), cosmicShell, M.Glass, 0.42, 0.2)

	-- 6 tiny glowing 3D star diamonds suspended inside the translucent cosmic shell
	local starPositions = {
		{ Vector3.new(0.32, 0.28, -0.18), cyanStar },
		{ Vector3.new(-0.34, 0.22, 0.24), pureWhite },
		{ Vector3.new(0.18, -0.34, 0.28), cosmicNeon },
		{ Vector3.new(-0.24, -0.26, -0.32), cyanStar },
		{ Vector3.new(0.0, 0.44, 0.12), pureWhite },
		{ Vector3.new(0.36, -0.12, -0.24), pureWhite },
	}
	for i, sp in starPositions do
		makePart(
			coreModel,
			BLOCK,
			Vector3.one * (0.14 * r),
			CFrame.new((sp[1] :: Vector3) * r) * A(0.78 * i, 0.78 * i, 0.4 * i),
			sp[2] :: Color3,
			M.Neon
		)
	end

	-- Two crossed tilted neon planetary rings around the Cosmic Orb
	local ringConfigs = {
		{ tilt = A(math.rad(26), 0, math.rad(-18)), radius = 0.96 * r, col = cosmicNeon },
		{ tilt = A(math.rad(-24), 0, math.rad(22)), radius = 1.06 * r, col = cyanStar },
	}
	for _, rc in ringConfigs do
		local segCount = 8
		local segLen = (2 * math.pi * rc.radius / segCount) * 1.12
		for i = 0, segCount - 1 do
			local ang = i * (math.pi * 2 / segCount)
			local localCf = rc.tilt * CFrame.new(math.cos(ang) * rc.radius, 0, math.sin(ang) * rc.radius) * A(0, -ang, 0)
			makePart(coreModel, BLOCK, Vector3.new(0.09 * r, 0.09 * r, segLen), localCf, rc.col, M.Neon, 0.04)
		end
	end

	if withEffects then
		addLight(main, cosmicNeon, 15 * r, 1.85)
		addMinimalistAura(
			main,
			"CosmicOrbStardust",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, pureWhite),
				ColorSequenceKeypoint.new(0.35, cyanStar),
				ColorSequenceKeypoint.new(0.7, cosmicNeon),
				ColorSequenceKeypoint.new(1, cosmicShell),
			}),
			13,
			false
		)
	end
	return main
end

-- ============================================================================
-- DEDICATED ZONE 3 (FROST) CORE / ORB BUILDERS
-- ============================================================================

-- 1. SnowyBunny Orb: frosty snow-white orb with ice-blue band & cute bunny-ear crystal nubs
coreBuilders.SnowyBunny = function(coreModel, r, _withEffects)
	local snowMain = rgb(244, 250, 255)
	local iceBand = rgb(156, 214, 255)
	local pinkTip = rgb(255, 168, 202)
	local main = makePart(coreModel, BALL, Vector3.one * (1.22 * r), CFrame.new(), snowMain, M.SmoothPlastic, 0, 0.06)
	makePart(coreModel, CYL, Vector3.new(0.2 * r, 1.28 * r, 1.28 * r), A(0.16, 0.2, math.pi * 0.5 + 0.14), iceBand, M.SmoothPlastic)
	for _, side in { -1, 1 } do
		makePart(coreModel, BALL, Vector3.new(0.24 * r, 0.56 * r, 0.2 * r), CFrame.new(side * 0.24 * r, 0.68 * r, 0) * A(0, 0, -side * 0.18), snowMain, M.SmoothPlastic)
		makePart(coreModel, BALL, Vector3.new(0.14 * r, 0.38 * r, 0.12 * r), CFrame.new(side * 0.24 * r, 0.68 * r, -0.06 * r) * A(0, 0, -side * 0.18), pinkTip, M.SmoothPlastic)
	end
	return main
end

-- 2. ArcticFox Orb: glossy frost-blue & white orb with mint-ice core & pointed fox-ear crests
coreBuilders.ArcticFox = function(coreModel, r, withEffects)
	local frostWhite = rgb(238, 248, 255)
	local frostBlue = rgb(146, 212, 255)
	local mintGlow = rgb(118, 246, 204)
	local main = makePart(coreModel, BALL, Vector3.one * (1.2 * r), CFrame.new(), frostWhite, M.SmoothPlastic, 0.14, 0.16)
	makePart(coreModel, BALL, Vector3.one * (0.8 * r), CFrame.new(), mintGlow, M.Neon, 0.1)
	for _, side in { -1, 1 } do
		makeWedge(coreModel, Vector3.new(0.2 * r, 0.42 * r, 0.34 * r), CFrame.new(side * 0.32 * r, 0.66 * r, 0) * A(0.1, -side * 0.3, -side * 0.25), frostBlue, M.SmoothPlastic)
	end
	if withEffects then
		addLight(main, mintGlow, 8.5 * r, 1.15)
	end
	return main
end

-- 3. FrostPenguin Orb: deep glacier-navy & white orb wrapped in a glowing cyan scarf ring
coreBuilders.FrostPenguin = function(coreModel, r, withEffects)
	local navyMain = rgb(36, 58, 114)
	local snowWhite = rgb(246, 252, 255)
	local scarfCyan = rgb(68, 228, 255)
	local main = makePart(coreModel, BALL, Vector3.one * (1.2 * r), CFrame.new(), navyMain, M.SmoothPlastic, 0, 0.12)
	makePart(coreModel, BALL, Vector3.new(0.86 * r, 0.84 * r, 0.36 * r), CFrame.new(0, -0.06 * r, -0.46 * r), snowWhite, M.SmoothPlastic)
	makePart(coreModel, CYL, Vector3.new(0.22 * r, 1.3 * r, 1.3 * r), A(0.12, 0, math.pi * 0.5), scarfCyan, M.Neon, 0.06)
	if withEffects then
		addLight(main, scarfCyan, 9.5 * r, 1.25)
		addMinimalistAura(main, "FrostPenguinOrbMotes", ColorSequence.new(rgb(218, 252, 255), scarfCyan), 7, true)
	end
	return main
end

-- 4. SnowmanYeti Orb: icy white orb with magenta-violet beanie crest & cyan crystal spikes
coreBuilders.SnowmanYeti = function(coreModel, r, withEffects)
	local snowMain = rgb(236, 246, 255)
	local beanieMag = rgb(232, 68, 218)
	local iceCyan = rgb(98, 236, 255)
	local baseSize = Vector3.one * (1.18 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), snowMain, M.SmoothPlastic, 0.1, 0.14)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)
	makePart(coreModel, BALL, Vector3.one * (0.78 * r), CFrame.new(), beanieMag, M.Neon, 0.08)
	makePart(coreModel, BALL, Vector3.new(0.92 * r, 0.42 * r, 0.92 * r), CFrame.new(0, 0.54 * r, 0), beanieMag, M.SmoothPlastic)
	makePart(coreModel, BALL, Vector3.one * (0.28 * r), CFrame.new(0, 0.8 * r, 0), rgb(255, 234, 92), M.Neon)
	for _, side in { -1, 1 } do
		makeWedge(coreModel, Vector3.new(0.18 * r, 0.22 * r, 0.44 * r), CFrame.new(side * 0.56 * r, 0.18 * r, 0) * A(0, 0, -side * math.rad(72)), iceCyan, M.Neon, 0.05)
	end
	if withEffects then
		addLight(main, beanieMag, 11 * r, 1.45)
		addMinimalistAura(main, "SnowmanOrbSparks", ColorSequence.new(rgb(255, 192, 255), iceCyan), 9, false)
	end
	return main
end

-- 5. IceWyrm Orb: shimmering ice-cyan & gold serpent orb encircled by a tilted golden dragon ring
coreBuilders.IceWyrm = function(coreModel, r, withEffects)
	local iceCyan = rgb(96, 224, 255)
	local goldNeon = rgb(255, 226, 78)
	local main = makePart(coreModel, BALL, Vector3.one * (1.16 * r), CFrame.new(), iceCyan, M.Neon, 0.06)
	makePart(coreModel, BALL, Vector3.one * (1.28 * r), CFrame.new(), goldNeon, M.Neon, 0.72)
	local ringTilt = A(math.rad(22), 0, math.rad(-16))
	local ringRadius = 0.92 * r
	local segCount = 8
	local segLen = (2 * math.pi * ringRadius / segCount) * 1.12
	for i = 0, segCount - 1 do
		local ang = i * (math.pi * 2 / segCount)
		local cf = ringTilt * CFrame.new(math.cos(ang) * ringRadius, 0, math.sin(ang) * ringRadius) * A(0, -ang, 0)
		makePart(coreModel, BLOCK, Vector3.new(0.11 * r, 0.11 * r, segLen), cf, goldNeon, M.Neon, 0.04)
	end
	if withEffects then
		addLight(main, goldNeon, 13.5 * r, 1.7)
		addMinimalistAura(main, "IceWyrmOrbSparks", ColorSequence.new(rgb(255, 255, 224), goldNeon), 11, false)
	end
	return main
end

-- 6. GlacierYeti Orb (Mythic): deep glacier-blue armored orb with glowing crimson ice spikes
coreBuilders.GlacierYeti = function(coreModel, r, withEffects)
	local glacierBlue = rgb(52, 138, 224)
	local crimsonNeon = rgb(255, 58, 78)
	local frostLight = rgb(184, 238, 255)
	local baseSize = Vector3.one * (1.18 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), glacierBlue, M.SmoothPlastic, 0.12, 0.2)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)
	makePart(coreModel, BALL, Vector3.one * (0.82 * r), CFrame.new(), crimsonNeon, M.Neon, 0.06)
	for i = 0, 5 do
		local ang = i * (math.pi / 3)
		local d = Vector3.new(math.cos(ang), 0.35, math.sin(ang)).Unit
		local tip = d * (0.68 * r)
		local col = if i % 2 == 0 then crimsonNeon else frostLight
		makeWedge(coreModel, Vector3.new(0.22 * r, 0.24 * r, 0.56 * r), CFrame.lookAt(tip, tip + d), col, M.Neon, 0.04)
	end
	if withEffects then
		addLight(main, crimsonNeon, 14 * r, 1.75)
		addMinimalistAura(main, "GlacierYetiOrbSparks", ColorSequence.new(frostLight, crimsonNeon), 12, false)
	end
	return main
end

-- 7. FrostSpider Orb (Mythic): dark frost-indigo spider jewel orb with crimson eyes & icy leg-ribs
coreBuilders.FrostSpider = function(coreModel, r, withEffects)
	local spiderDeep = rgb(34, 72, 148)
	local spiderIce = rgb(88, 182, 248)
	local eyeRed = rgb(255, 52, 68)
	local baseSize = Vector3.one * (1.18 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), spiderDeep, M.SmoothPlastic, 0.08, 0.22)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)
	makePart(coreModel, CYL, Vector3.new(0.18 * r, 1.28 * r, 1.28 * r), A(0.24, 0, math.pi * 0.5), spiderIce, M.Neon, 0.14)
	for _, side in { -1, 1 } do
		makePart(coreModel, BALL, Vector3.new(0.22 * r, 0.22 * r, 0.14 * r), CFrame.new(side * 0.22 * r, 0.08 * r, -0.56 * r), eyeRed, M.Neon)
		makePart(coreModel, BALL, Vector3.new(0.12 * r, 0.12 * r, 0.1 * r), CFrame.new(side * 0.42 * r, 0.14 * r, -0.48 * r), rgb(255, 214, 62), M.Neon)
	end
	if withEffects then
		addLight(main, eyeRed, 14 * r, 1.75)
		addMinimalistAura(main, "FrostSpiderOrbSparks", ColorSequence.new(rgb(200, 244, 255), eyeRed), 12, false)
	end
	return main
end

-- 8. FrostEmperor Orb (COSMIC): royal cosmic-indigo glass orb with radiant gold-violet core, emerald crown & dual crossed rings
coreBuilders.FrostEmperor = function(coreModel, r, withEffects)
	local cosmicIndigo = rgb(65, 10, 155)
	local cosmicViolet = rgb(150, 45, 255)
	local royalGold = rgb(255, 216, 62)
	local neonEmerald = rgb(42, 246, 198)
	local pureWhite = rgb(252, 254, 255)

	local baseSize = Vector3.one * (0.8 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), cosmicViolet, M.Neon, 0.04)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)

	makePart(coreModel, BALL, Vector3.one * (0.48 * r), CFrame.new(), pureWhite, M.Neon, 0.08)
	makePart(coreModel, BALL, Vector3.one * (1.24 * r), CFrame.new(), cosmicIndigo, M.Glass, 0.4, 0.22)
	-- Crown jewel on top of Cosmic Orb
	makePart(coreModel, BLOCK, Vector3.one * (0.28 * r), CFrame.new(0, 0.72 * r, 0) * A(0.78, 0.78, 0), royalGold, M.Neon)

	local ringConfigs = {
		{ tilt = A(math.rad(24), 0, math.rad(-18)), radius = 0.98 * r, col = cosmicViolet },
		{ tilt = A(math.rad(-22), 0, math.rad(20)), radius = 1.08 * r, col = royalGold },
	}
	for _, rc in ringConfigs do
		local segCount = 8
		local segLen = (2 * math.pi * rc.radius / segCount) * 1.12
		for i = 0, segCount - 1 do
			local ang = i * (math.pi * 2 / segCount)
			local localCf = rc.tilt * CFrame.new(math.cos(ang) * rc.radius, 0, math.sin(ang) * rc.radius) * A(0, -ang, 0)
			makePart(coreModel, BLOCK, Vector3.new(0.095 * r, 0.095 * r, segLen), localCf, rc.col, M.Neon, 0.04)
		end
	end

	if withEffects then
		addLight(main, cosmicViolet, 16 * r, 1.95)
		addMinimalistAura(
			main,
			"CosmicFrostEmperorStardust",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, pureWhite),
				ColorSequenceKeypoint.new(0.3, royalGold),
				ColorSequenceKeypoint.new(0.65, cosmicViolet),
				ColorSequenceKeypoint.new(1, neonEmerald),
			}),
			14,
			true
		)
	end
	return main
end

-- ============================================================================
-- DEDICATED ZONE 4 (VOLCANO) CORE / ORB BUILDERS
-- ============================================================================

-- 1. LavaLizard Orb (Rare): dark charcoal volcanic stone orb with glowing neon orange lizard spots
coreBuilders.LavaLizard = function(coreModel, r, withEffects)
	local scaleDark = rgb(58, 54, 64)
	local lavaOrange = rgb(255, 118, 24)
	local lavaBright = rgb(255, 202, 62)
	local main = makePart(coreModel, BALL, Vector3.one * (1.2 * r), CFrame.new(), scaleDark, M.SmoothPlastic, 0, 0.1)
	makePart(coreModel, CYL, Vector3.new(0.18 * r, 1.28 * r, 1.28 * r), A(0.2, 0.1, math.pi * 0.5), lavaOrange, M.Neon, 0.08)
	for i = 0, 4 do
		local ang = i * (math.pi * 2 / 5)
		makePart(coreModel, BALL, Vector3.one * (0.24 * r), CFrame.new(math.cos(ang) * 0.46 * r, 0.28 * r, math.sin(ang) * 0.46 * r), lavaBright, M.Neon)
	end
	if withEffects then
		addLight(main, lavaOrange, 10 * r, 1.35)
		addMinimalistAura(main, "LavaLizardOrbEmbers", ColorSequence.new(lavaBright, lavaOrange), 8, true)
	end
	return main
end

-- 2. CinderCrab Orb (Rare): basalt shell orb with glowing magma pincer crests
coreBuilders.CinderCrab = function(coreModel, r, withEffects)
	local basalt = rgb(48, 42, 52)
	local lavaRed = rgb(255, 78, 28)
	local lavaGold = rgb(255, 186, 48)
	local main = makePart(coreModel, BALL, Vector3.new(1.26 * r, 1.12 * r, 1.18 * r), CFrame.new(), basalt, M.SmoothPlastic, 0, 0.12)
	makePart(coreModel, BALL, Vector3.one * (0.78 * r), CFrame.new(), lavaRed, M.Neon, 0.1)
	for _, side in { -1, 1 } do
		makeWedge(coreModel, Vector3.new(0.24 * r, 0.28 * r, 0.46 * r), CFrame.new(side * 0.54 * r, 0.24 * r, -0.22 * r) * A(0.2, -side * 0.6, 0), lavaRed, M.Neon)
		makePart(coreModel, BALL, Vector3.one * (0.18 * r), CFrame.new(side * 0.22 * r, 0.62 * r, -0.18 * r), lavaGold, M.Neon)
	end
	if withEffects then
		addLight(main, lavaRed, 10.5 * r, 1.35)
		addMinimalistAura(main, "CinderCrabOrbEmbers", ColorSequence.new(lavaGold, lavaRed), 8, true)
	end
	return main
end

-- 3. ObsidianGolem Orb (Epic): dark angular obsidian cube-orb with pulsing purple-orange magma fissures
coreBuilders.ObsidianGolem = function(coreModel, r, withEffects)
	local obsidian = rgb(30, 22, 42)
	local magmaPurple = rgb(218, 68, 255)
	local magmaOrange = rgb(255, 118, 32)
	local baseSize = Vector3.one * (1.16 * r)
	local main = makePart(coreModel, BLOCK, baseSize, A(0.2, 0.4, 0.15), obsidian, M.SmoothPlastic, 0, 0.18)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)
	makePart(coreModel, BLOCK, Vector3.new(1.22 * r, 0.16 * r, 1.22 * r), A(0.2, 0.4, 0.15), magmaPurple, M.Neon)
	makePart(coreModel, BLOCK, Vector3.new(0.16 * r, 1.22 * r, 1.22 * r), A(0.2, 0.4, 0.15), magmaOrange, M.Neon)
	if withEffects then
		addLight(main, magmaPurple, 12 * r, 1.55)
		addMinimalistAura(main, "ObsidianGolemOrbSparks", ColorSequence.new(magmaOrange, magmaPurple), 10, true)
	end
	return main
end

-- 4. BlazeHound Orb (Legendary): dark volcanic orb ringed by blazing gold-orange flame spikes
coreBuilders.BlazeHound = function(coreModel, r, withEffects)
	local furDark = rgb(44, 32, 34)
	local flameGold = rgb(255, 214, 52)
	local flameOrange = rgb(255, 108, 24)
	local main = makePart(coreModel, BALL, Vector3.one * (1.16 * r), CFrame.new(), furDark, M.SmoothPlastic, 0, 0.12)
	makePart(coreModel, BALL, Vector3.one * (0.86 * r), CFrame.new(), flameGold, M.Neon, 0.08)
	for i = 0, 5 do
		local ang = i * (math.pi / 3)
		local d = Vector3.new(math.cos(ang), 0.25, math.sin(ang)).Unit
		makeWedge(coreModel, Vector3.new(0.2 * r, 0.28 * r, 0.54 * r), CFrame.lookAt(d * (0.64 * r), d * (1.2 * r)), if i % 2 == 0 then flameGold else flameOrange, M.Neon, 0.04)
	end
	if withEffects then
		addLight(main, flameGold, 13.5 * r, 1.7)
		addMinimalistAura(main, "BlazeHoundOrbFlames", ColorSequence.new(rgb(255, 250, 198), flameOrange), 11, true)
	end
	return main
end

-- 5. EmberPhoenix Orb (Legendary): radiant solar-crimson firebird egg with golden halo ring & flame crest
coreBuilders.EmberPhoenix = function(coreModel, r, withEffects)
	local fireRed = rgb(255, 58, 32)
	local fireGold = rgb(255, 224, 68)
	local fireWhite = rgb(255, 250, 212)
	local main = makePart(coreModel, BALL, Vector3.new(1.12 * r, 1.28 * r, 1.12 * r), CFrame.new(), fireRed, M.Neon, 0.04)
	makeWedge(coreModel, Vector3.new(0.24 * r, 0.34 * r, 0.56 * r), CFrame.new(0, 0.78 * r, 0) * A(math.rad(82), 0, 0), fireGold, M.Neon)
	local ringTilt = A(math.rad(20), 0, math.rad(-14))
	local ringRad = 0.94 * r
	local segCount = 8
	local segLen = (2 * math.pi * ringRad / segCount) * 1.12
	for i = 0, segCount - 1 do
		local ang = i * (math.pi * 2 / segCount)
		local cf = ringTilt * CFrame.new(math.cos(ang) * ringRad, 0, math.sin(ang) * ringRad) * A(0, -ang, 0)
		makePart(coreModel, BLOCK, Vector3.new(0.1 * r, 0.1 * r, segLen), cf, fireGold, M.Neon, 0.04)
	end
	if withEffects then
		addLight(main, fireGold, 14 * r, 1.8)
		addMinimalistAura(main, "EmberPhoenixOrbSparks", ColorSequence.new(fireWhite, fireRed), 12, true)
	end
	return main
end

-- 6. MagmaBeetle Orb (Mythic): heavy obsidian-crimson beetle shell orb with glowing lava horn
coreBuilders.MagmaBeetle = function(coreModel, r, withEffects)
	local shellDark = rgb(38, 22, 26)
	local lavaCrimson = rgb(255, 42, 48)
	local lavaHot = rgb(255, 168, 42)
	local baseSize = Vector3.one * (1.18 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), shellDark, M.SmoothPlastic, 0, 0.2)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)
	makePart(coreModel, CYL, Vector3.new(0.16 * r, 1.28 * r, 1.28 * r), A(0, 0, 0), lavaCrimson, M.Neon)
	makePart(coreModel, CYL, Vector3.new(0.16 * r, 1.28 * r, 1.28 * r), A(0, 0, math.pi * 0.5), lavaHot, M.Neon)
	makeWedge(coreModel, Vector3.new(0.24 * r, 0.34 * r, 0.68 * r), CFrame.new(0, 0.72 * r, -0.22 * r) * A(math.rad(68), 0, 0), lavaHot, M.Neon)
	if withEffects then
		addLight(main, lavaCrimson, 14.5 * r, 1.8)
		addMinimalistAura(main, "MagmaBeetleOrbEmbers", ColorSequence.new(lavaHot, lavaCrimson), 12, true)
	end
	return main
end

-- 7. InfernoTiger Orb (Mythic): blazing orange-red striped orb with glowing golden tiger eyes
coreBuilders.InfernoTiger = function(coreModel, r, withEffects)
	local tigerOrange = rgb(242, 82, 24)
	local stripeBlack = rgb(22, 16, 20)
	local eyeYellow = rgb(255, 232, 52)
	local emberRed = rgb(255, 48, 42)
	local baseSize = Vector3.one * (1.18 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), tigerOrange, M.SmoothPlastic, 0, 0.14)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)
	makePart(coreModel, CYL, Vector3.new(0.16 * r, 1.26 * r, 1.26 * r), A(0.32, 0, math.pi * 0.5), stripeBlack, M.SmoothPlastic)
	makePart(coreModel, CYL, Vector3.new(0.16 * r, 1.26 * r, 1.26 * r), A(-0.32, 0, math.pi * 0.5), stripeBlack, M.SmoothPlastic)
	for _, side in { -1, 1 } do
		makePart(coreModel, BALL, Vector3.new(0.22 * r, 0.2 * r, 0.12 * r), CFrame.new(side * 0.22 * r, 0.1 * r, -0.56 * r), eyeYellow, M.Neon)
	end
	if withEffects then
		addLight(main, emberRed, 14.5 * r, 1.8)
		addMinimalistAura(main, "InfernoTigerOrbSparks", ColorSequence.new(eyeYellow, emberRed), 12, true)
	end
	return main
end

-- 8. VolcanoDragon Orb (SECRET): pure luminous white-gold & obsidian-lava Secret Orb with dual crossed radiant rings!
coreBuilders.VolcanoDragon = function(coreModel, r, withEffects)
	local pureWhite = rgb(255, 255, 255)
	local radiantGold = rgb(255, 234, 128)
	local lavaCore = rgb(255, 112, 32)
	local obsidianGlass = rgb(34, 24, 42)

	local baseSize = Vector3.one * (0.86 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), pureWhite, M.Neon, 0.02)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)

	-- Semi-transparent obsidian-white prismatic outer shell
	makePart(coreModel, BALL, Vector3.one * (1.26 * r), CFrame.new(), obsidianGlass, M.Glass, 0.44, 0.28)
	-- Crown dragon horns on top of Secret Orb
	for _, side in { -1, 1 } do
		makeWedge(coreModel, Vector3.new(0.18 * r, 0.26 * r, 0.56 * r), CFrame.new(side * 0.34 * r, 0.72 * r, 0.04 * r) * A(math.rad(72), 0, -side * math.rad(28)), radiantGold, M.Neon)
	end

	-- Dual crossed luminous white & gold rings
	local ringConfigs = {
		{ tilt = A(math.rad(26), 0, math.rad(-18)), radius = 1.02 * r, col = pureWhite },
		{ tilt = A(math.rad(-24), 0, math.rad(22)), radius = 1.12 * r, col = radiantGold },
	}
	for _, rc in ringConfigs do
		local segCount = 8
		local segLen = (2 * math.pi * rc.radius / segCount) * 1.14
		for i = 0, segCount - 1 do
			local ang = i * (math.pi * 2 / segCount)
			local localCf = rc.tilt * CFrame.new(math.cos(ang) * rc.radius, 0, math.sin(ang) * rc.radius) * A(0, -ang, 0)
			makePart(coreModel, BLOCK, Vector3.new(0.1 * r, 0.1 * r, segLen), localCf, rc.col, M.Neon, 0.02)
		end
	end

	if withEffects then
		addLight(main, pureWhite, 18 * r, 2.2)
		addMinimalistAura(
			main,
			"SecretVolcanoDragonAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, pureWhite),
				ColorSequenceKeypoint.new(0.35, radiantGold),
				ColorSequenceKeypoint.new(0.75, lavaCore),
				ColorSequenceKeypoint.new(1, pureWhite),
			}),
			14,
			true
		)
	end
	return main
end

-- ============================================================================
-- DEDICATED ZONE 5 (COSMIC) CORE / ORB BUILDERS
-- ============================================================================

-- 1. AstroSlime Orb (Rare): translucent sky-blue astronaut dome orb with glowing inner slime & mini stars
coreBuilders.AstroSlime = function(coreModel, r, withEffects)
	local slimeBlue = rgb(58, 178, 255)
	local helmetGlass = rgb(168, 238, 255)
	local starGold = rgb(255, 242, 118)
	local main = makePart(coreModel, BALL, Vector3.one * (0.9 * r), CFrame.new(), slimeBlue, M.Neon, 0.14)
	makePart(coreModel, BALL, Vector3.one * (1.24 * r), CFrame.new(), helmetGlass, M.Glass, 0.5, 0.22)
	makePart(coreModel, CYL, Vector3.new(0.18 * r, 1.26 * r, 1.26 * r), CFrame.new(0, -0.34 * r, 0) * A(0, 0, math.pi * 0.5), rgb(242, 248, 255), M.SmoothPlastic)
	makePart(coreModel, BALL, Vector3.one * (0.2 * r), CFrame.new(0, 0.78 * r, 0), starGold, M.Neon)
	if withEffects then
		addLight(main, rgb(118, 236, 255), 10.5 * r, 1.35)
		addMinimalistAura(main, "AstroSlimeOrbStars", ColorSequence.new(rgb(255, 255, 255), slimeBlue), 8, true)
	end
	return main
end

-- 2. StarFox Orb (Epic): deep navy-violet orb with neon magenta fox ears & comet ring
coreBuilders.StarFox = function(coreModel, r, withEffects)
	local furNavy = rgb(44, 30, 102)
	local cometPink = rgb(255, 82, 214)
	local cometWhite = rgb(255, 232, 255)
	local baseSize = Vector3.one * (1.18 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), furNavy, M.SmoothPlastic, 0, 0.16)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)
	makePart(coreModel, CYL, Vector3.new(0.18 * r, 1.28 * r, 1.28 * r), A(0.24, 0, math.pi * 0.5), cometPink, M.Neon, 0.08)
	for _, side in { -1, 1 } do
		makeWedge(coreModel, Vector3.new(0.2 * r, 0.42 * r, 0.34 * r), CFrame.new(side * 0.34 * r, 0.66 * r, 0) * A(0.1, -side * 0.25, -side * 0.24), cometPink, M.Neon)
	end
	if withEffects then
		addLight(main, cometPink, 12 * r, 1.55)
		addMinimalistAura(main, "StarFoxOrbDust", ColorSequence.new(cometWhite, cometPink), 10, true)
	end
	return main
end

-- 3. SolarLion Orb (Legendary): radiant golden solar orb ringed by blazing sun-ray spikes
coreBuilders.SolarLion = function(coreModel, r, withEffects)
	local sunGold = rgb(255, 224, 62)
	local sunOrange = rgb(255, 146, 28)
	local sunWhite = rgb(255, 252, 214)
	local main = makePart(coreModel, BALL, Vector3.one * (1.16 * r), CFrame.new(), sunGold, M.Neon, 0.04)
	for i = 0, 7 do
		local ang = i * (math.pi * 2 / 8)
		local d = Vector3.new(math.cos(ang), math.sin(ang) * 0.35, math.sin(ang)).Unit
		makeWedge(coreModel, Vector3.new(0.16 * r, 0.22 * r, 0.48 * r), CFrame.lookAt(d * (0.68 * r), d * (1.25 * r)), if i % 2 == 0 then sunGold else sunOrange, M.Neon)
	end
	if withEffects then
		addLight(main, sunGold, 14 * r, 1.8)
		addMinimalistAura(main, "SolarLionOrbSparks", ColorSequence.new(sunWhite, sunOrange), 12, true)
	end
	return main
end

-- 4. NebulaOwl Orb (Mythic): violet-turquoise nebula orb with glowing golden owl eyes & wing-feather crests
coreBuilders.NebulaOwl = function(coreModel, r, withEffects)
	local violet = rgb(88, 38, 162)
	local teal = rgb(44, 228, 222)
	local eyeGold = rgb(255, 224, 56)
	local baseSize = Vector3.one * (1.18 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), violet, M.SmoothPlastic, 0, 0.16)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)
	makePart(coreModel, CYL, Vector3.new(0.18 * r, 1.28 * r, 1.28 * r), A(-0.2, 0, math.pi * 0.5), teal, M.Neon, 0.1)
	for _, side in { -1, 1 } do
		makePart(coreModel, BALL, Vector3.new(0.22 * r, 0.22 * r, 0.12 * r), CFrame.new(side * 0.22 * r, 0.12 * r, -0.56 * r), eyeGold, M.Neon)
	end
	if withEffects then
		addLight(main, teal, 15 * r, 1.85)
		addMinimalistAura(main, "NebulaOwlOrbDust", ColorSequence.new(eyeGold, teal), 12, true)
	end
	return main
end

-- 5. VoidShark Orb (Mythic): dark navy shark-fin orb with glowing cyan-violet gill bands
coreBuilders.VoidShark = function(coreModel, r, withEffects)
	local navy = rgb(20, 30, 74)
	local cyan = rgb(52, 242, 255)
	local violet = rgb(168, 72, 255)
	local baseSize = Vector3.one * (1.18 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), navy, M.SmoothPlastic, 0, 0.2)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)
	makeWedge(coreModel, Vector3.new(0.18 * r, 0.52 * r, 0.52 * r), CFrame.new(0, 0.72 * r, 0.04 * r) * A(math.rad(-14), 0, 0), navy, M.SmoothPlastic)
	makePart(coreModel, CYL, Vector3.new(0.14 * r, 1.28 * r, 1.28 * r), A(0.28, 0, math.pi * 0.5), cyan, M.Neon)
	makePart(coreModel, CYL, Vector3.new(0.12 * r, 1.28 * r, 1.28 * r), A(-0.28, 0, math.pi * 0.5), violet, M.Neon)
	if withEffects then
		addLight(main, cyan, 15 * r, 1.85)
		addMinimalistAura(main, "VoidSharkOrbAura", ColorSequence.new(cyan, violet), 12, false)
	end
	return main
end

-- 6. GalaxyGolem Orb (Cosmic): dark cosmic stone cube-orb housing a pulsing neon violet core & ring
coreBuilders.GalaxyGolem = function(coreModel, r, withEffects)
	local rock = rgb(34, 22, 62)
	local violet = rgb(168, 62, 255)
	local cyan = rgb(98, 246, 255)
	local baseSize = Vector3.one * (0.82 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), violet, M.Neon, 0.04)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)
	makePart(coreModel, BLOCK, Vector3.one * (1.2 * r), A(0.25, 0.5, 0.18), rock, M.Glass, 0.42, 0.24)
	local ringTilt = A(math.rad(24), 0, math.rad(-18))
	local ringRadius = 0.98 * r
	local segCount = 8
	local segLen = (2 * math.pi * ringRadius / segCount) * 1.12
	for i = 0, segCount - 1 do
		local ang = i * (math.pi * 2 / segCount)
		local cf = ringTilt * CFrame.new(math.cos(ang) * ringRadius, 0, math.sin(ang) * ringRadius) * A(0, -ang, 0)
		makePart(coreModel, BLOCK, Vector3.new(0.1 * r, 0.1 * r, segLen), cf, if i % 2 == 0 then violet else cyan, M.Neon, 0.04)
	end
	if withEffects then
		addLight(main, violet, 16.5 * r, 2.0)
		addMinimalistAura(main, "GalaxyGolemOrbAura", ColorSequence.new(rgb(255, 255, 255), violet), 14, true)
	end
	return main
end

-- 7. SupernovaPhoenix Orb (Secret): blinding white-gold luminous orb with crown spires & dual crossed rings
coreBuilders.SupernovaPhoenix = function(coreModel, r, withEffects)
	local pureWhite = rgb(255, 255, 255)
	local radiantGold = rgb(255, 228, 92)
	local baseSize = Vector3.one * (0.9 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), pureWhite, M.Neon, 0.02)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)
	makePart(coreModel, BALL, Vector3.one * (1.24 * r), CFrame.new(), radiantGold, M.Glass, 0.48, 0.26)
	makeWedge(coreModel, Vector3.new(0.22 * r, 0.34 * r, 0.62 * r), CFrame.new(0, 0.78 * r, 0) * A(math.rad(82), 0, 0), pureWhite, M.Neon)
	local ringConfigs = {
		{ tilt = A(math.rad(26), 0, math.rad(-16)), radius = 1.02 * r, col = pureWhite },
		{ tilt = A(math.rad(-24), 0, math.rad(22)), radius = 1.12 * r, col = radiantGold },
	}
	for _, rc in ringConfigs do
		local segCount = 8
		local segLen = (2 * math.pi * rc.radius / segCount) * 1.14
		for i = 0, segCount - 1 do
			local ang = i * (math.pi * 2 / segCount)
			local cf = rc.tilt * CFrame.new(math.cos(ang) * rc.radius, 0, math.sin(ang) * rc.radius) * A(0, -ang, 0)
			makePart(coreModel, BLOCK, Vector3.new(0.1 * r, 0.1 * r, segLen), cf, rc.col, M.Neon, 0.02)
		end
	end
	if withEffects then
		addLight(main, pureWhite, 19 * r, 2.3)
		addMinimalistAura(main, "SupernovaPhoenixOrbAura", ColorSequence.new(pureWhite, radiantGold), 14, true)
	end
	return main
end

-- 8. CelestialDragon Orb (ETERNAL): supreme turquoise-white-violet celestial orb with dual crystal rings & sweeping horns!
coreBuilders.CelestialDragon = function(coreModel, r, withEffects)
	local eternalMint = rgb(78, 255, 232)
	local pureWhite = rgb(255, 255, 255)
	local cosmicViolet = rgb(168, 64, 255)
	local cosmicMagenta = rgb(224, 82, 255)

	local baseSize = Vector3.one * (0.9 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), pureWhite, M.Neon, 0.02)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)

	-- Semi-transparent crystalline turquoise-violet outer shell
	makePart(coreModel, BALL, Vector3.one * (1.28 * r), CFrame.new(), cosmicViolet, M.Glass, 0.42, 0.3)
	-- Sweeping celestial dragon horns on top
	for _, side in { -1, 1 } do
		makeWedge(coreModel, Vector3.new(0.18 * r, 0.28 * r, 0.62 * r), CFrame.new(side * 0.36 * r, 0.74 * r, 0.04 * r) * A(math.rad(72), 0, -side * math.rad(28)), eternalMint, M.Neon)
	end

	-- Dual crossed luminous turquoise & cosmic magenta-violet rings
	local ringConfigs = {
		{ tilt = A(math.rad(28), 0, math.rad(-20)), radius = 1.04 * r, col = eternalMint },
		{ tilt = A(math.rad(-26), 0, math.rad(24)), radius = 1.16 * r, col = cosmicMagenta },
	}
	for _, rc in ringConfigs do
		local segCount = 8
		local segLen = (2 * math.pi * rc.radius / segCount) * 1.14
		for i = 0, segCount - 1 do
			local ang = i * (math.pi * 2 / segCount)
			local localCf = rc.tilt * CFrame.new(math.cos(ang) * rc.radius, 0, math.sin(ang) * rc.radius) * A(0, -ang, 0)
			makePart(coreModel, BLOCK, Vector3.new(0.105 * r, 0.105 * r, segLen), localCf, rc.col, M.Neon, 0.02)
		end
	end

	if withEffects then
		addLight(main, eternalMint, 21 * r, 2.5)
		addMinimalistAura(
			main,
			"EternalCelestialDragonAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, eternalMint),
				ColorSequenceKeypoint.new(0.35, pureWhite),
				ColorSequenceKeypoint.new(0.7, cosmicMagenta),
				ColorSequenceKeypoint.new(1, cosmicViolet),
			}),
			14,
			true
		)
	end
	return main
end

-- ============================================================================
-- EXCLUSIVE ROBUX SHOP: MAGIC ORB (0s Instant-Hatch Candy Crystal Orb)
-- ============================================================================
coreBuilders.MagicOrb = function(coreModel, r, withEffects)
	local crystalShell = rgb(164, 58, 255)
	local innerMagenta = rgb(255, 76, 214)
	local arcaneCyan = rgb(72, 244, 255)
	local starGold = rgb(255, 226, 74)
	local pureWhite = rgb(255, 252, 255)

	-- Radiant pulsing arcane inner core
	local baseSize = Vector3.one * (0.86 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), innerMagenta, M.Neon, 0.04)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)

	-- Brilliant white-cyan heart inside the core
	makePart(coreModel, BALL, Vector3.one * (0.50 * r), CFrame.new(), pureWhite, M.Neon, 0.06)

	-- Glossy translucent candy-crystal outer sphere
	makePart(coreModel, BALL, Vector3.one * (1.28 * r), CFrame.new(), crystalShell, M.Glass, 0.42, 0.28)

	-- Floating 3D star diamonds suspended inside the crystal sphere
	local innerStars = {
		{ Vector3.new(0.32, 0.30, -0.22), arcaneCyan },
		{ Vector3.new(-0.34, 0.20, 0.26), starGold },
		{ Vector3.new(0.22, -0.34, 0.26), pureWhite },
		{ Vector3.new(-0.26, -0.28, -0.30), arcaneCyan },
		{ Vector3.new(0.0, 0.46, 0.14), starGold },
	}
	for i, sp in innerStars do
		makePart(
			coreModel,
			BLOCK,
			Vector3.one * (0.16 * r),
			CFrame.new((sp[1] :: Vector3) * r) * A(0.78 * i, 0.78 * i, 0.4 * i),
			sp[2] :: Color3,
			M.Neon
		)
	end

	-- Crown crystal star spire hovering just atop the Magic Orb
	makePart(
		coreModel,
		BLOCK,
		Vector3.one * (0.28 * r),
		CFrame.new(0, 0.86 * r, 0) * A(math.rad(45), math.rad(45), 0),
		starGold,
		M.Neon
	)

	-- Dual crossed glowing arcane neon rings (cyan & magenta-gold)
	local ringConfigs = {
		{ tilt = A(math.rad(28), 0, math.rad(-20)), radius = 1.02 * r, col = arcaneCyan },
		{ tilt = A(math.rad(-26), 0, math.rad(24)), radius = 1.12 * r, col = innerMagenta },
	}
	for _, rc in ringConfigs do
		local segCount = 10
		local segLen = (2 * math.pi * rc.radius / segCount) * 1.12
		for i = 0, segCount - 1 do
			local ang = i * (math.pi * 2 / segCount)
			local localCf = rc.tilt * CFrame.new(math.cos(ang) * rc.radius, 0, math.sin(ang) * rc.radius) * A(0, -ang, 0)
			makePart(coreModel, BLOCK, Vector3.new(0.095 * r, 0.095 * r, segLen), localCf, rc.col, M.Neon, 0.04)
		end
	end

	-- 6 Orbiting glowing crystal sparkles around the orb (crisp even in ViewportFrames!)
	local sparkleOrbit = {
		{ Vector3.new(1.18, 0.34, 0.18), starGold, 0.20 },
		{ Vector3.new(-1.14, -0.26, 0.32), arcaneCyan, 0.18 },
		{ Vector3.new(0.28, 0.56, -1.08), pureWhite, 0.17 },
		{ Vector3.new(-0.42, 0.62, -0.96), innerMagenta, 0.19 },
		{ Vector3.new(0.74, -0.52, 0.86), arcaneCyan, 0.17 },
		{ Vector3.new(-0.78, 0.44, 0.82), starGold, 0.18 },
	}
	for i, sp in sparkleOrbit do
		local pos = (sp[1] :: Vector3) * r
		local col = sp[2] :: Color3
		local sz = (sp[3] :: number) * r
		makePart(coreModel, BLOCK, Vector3.one * sz, CFrame.new(pos) * A(0.78, 0.78 + i * 0.5, 0.4), col, M.Neon)
	end

	if withEffects then
		addLight(main, innerMagenta, 17 * r, 2.1)
		addMinimalistAura(
			main,
			"MagicOrbSparkles",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, pureWhite),
				ColorSequenceKeypoint.new(0.3, arcaneCyan),
				ColorSequenceKeypoint.new(0.65, innerMagenta),
				ColorSequenceKeypoint.new(1, starGold),
			}),
			14,
			true
		)
	end
	return main
end

-- Builds ONLY the dedicated Core model for any zone/meteorId (or an explicit visualKeyOverride like "MagicOrb").
function CoreVisuals.BuildCore(zone: number, id: number, scale: number, withEffects: boolean, visualKeyOverride: string?): Model?
	if visualKeyOverride and coreBuilders[visualKeyOverride] then
		local coreModel = Instance.new("Model")
		coreModel.Name = visualKeyOverride
		local r = BASE_RADIUS * scale
		local primary = coreBuilders[visualKeyOverride](coreModel, r, withEffects)
		coreModel.PrimaryPart = primary
		return coreModel
	end

	local cfg = MeteorConfig.Get(zone, id)
	if not cfg then
		return nil
	end

	local coreModel = Instance.new("Model")
	coreModel.Name = "Core"
	local r = BASE_RADIUS * scale

	local visualKey = cfg.VisualKey
	local builder = if visualKey then coreBuilders[visualKey] else nil
	if builder then
		local primary = builder(coreModel, r, withEffects)
		coreModel.PrimaryPart = primary
		return coreModel
	end

	-- Compact core for Zones 2..5
	local primary = makePart(
		coreModel,
		BALL,
		Vector3.one * (1.2 * r),
		CFrame.new(),
		if cfg.HasParticles then cfg.AccentColor else cfg.Color,
		if cfg.HasParticles then M.Neon else M.SmoothPlastic
	)
	-- Accent ring / band so Zones 2..5 cores also have crisp candy silhouette in ViewportFrames & pads
	makePart(
		coreModel,
		CYL,
		Vector3.new(0.2 * r, 1.32 * r, 1.32 * r),
		A(0.25, 0.2, math.pi * 0.5 + 0.15),
		if cfg.HasParticles then cfg.Color else cfg.AccentColor,
		if cfg.HasParticles then M.SmoothPlastic else M.Neon,
		0.1
	)
	if withEffects and cfg.HasParticles then
		addLight(primary, cfg.AccentColor, 9 * r, 1.2)
		addMinimalistAura(primary, "CoreSparkle", ColorSequence.new(cfg.AccentColor), 8, false)
	end
	coreModel.PrimaryPart = primary
	return coreModel
end

-- Convenience builder for the Shop Magic Orb (used in Shop ViewportFrame, Backpack, Plot, and Hatch FX).
function CoreVisuals.BuildMagicOrb(scale: number, withEffects: boolean?): Model
	local model = CoreVisuals.BuildCore(2, 8, scale, withEffects == true, "MagicOrb")
	assert(model ~= nil, "MagicOrb builder must exist")
	return model
end

return CoreVisuals
