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
		local bubbles = Instance.new("ParticleEmitter")
		bubbles.Name = "CoreBubbles"
		bubbles.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(175, 248, 255)),
			ColorSequenceKeypoint.new(1, rgb(62, 190, 255)),
		})
		bubbles.LightEmission = 0.85
		bubbles.Rate = 7
		bubbles.Lifetime = NumberRange.new(0.7, 1.25)
		bubbles.Speed = NumberRange.new(1.4, 2.8)
		bubbles.EmissionDirection = Enum.NormalId.Top
		bubbles.SpreadAngle = Vector2.new(30, 30)
		bubbles.Acceleration = Vector3.new(0, 2.5, 0)
		bubbles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.18 * r),
			NumberSequenceKeypoint.new(0.7, 0.24 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		bubbles.Parent = main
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
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "AmethystSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 170, 255)),
			ColorSequenceKeypoint.new(0.5, rgb(195, 72, 255)),
			ColorSequenceKeypoint.new(1, rgb(128, 42, 235)),
		})
		sparks.LightEmission = 1
		sparks.Rate = 14
		sparks.Lifetime = NumberRange.new(0.55, 1.1)
		sparks.Speed = NumberRange.new(1.6, 3.6)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.34 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = main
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
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "SolarSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 255, 215)),
			ColorSequenceKeypoint.new(0.5, rgb(255, 212, 48)),
			ColorSequenceKeypoint.new(1, rgb(255, 155, 25)),
		})
		sparks.LightEmission = 1
		sparks.Rate = 18
		sparks.Lifetime = NumberRange.new(0.65, 1.35)
		sparks.Speed = NumberRange.new(1.8, 4.2)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.42 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = main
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
		local motes = Instance.new("ParticleEmitter")
		motes.Name = "CoreMummyMotes"
		motes.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(210, 252, 255)),
			ColorSequenceKeypoint.new(1, eyeCyan),
		})
		motes.LightEmission = 0.9
		motes.Rate = 7
		motes.Lifetime = NumberRange.new(0.7, 1.25)
		motes.Speed = NumberRange.new(1.2, 2.5)
		motes.EmissionDirection = Enum.NormalId.Top
		motes.SpreadAngle = Vector2.new(35, 35)
		motes.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		motes.Parent = main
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
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "PharaohOrbSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 252, 200)),
			ColorSequenceKeypoint.new(0.6, royalGold),
			ColorSequenceKeypoint.new(1, turquoiseNeon),
		})
		sparks.LightEmission = 1
		sparks.Rate = 14
		sparks.Lifetime = NumberRange.new(0.55, 1.1)
		sparks.Speed = NumberRange.new(1.5, 3.4)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.32 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = main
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
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "SolarSphinxOrbSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, solarWhite),
			ColorSequenceKeypoint.new(0.5, solarGold),
			ColorSequenceKeypoint.new(1, solarFire),
		})
		sparks.LightEmission = 1
		sparks.Rate = 18
		sparks.Lifetime = NumberRange.new(0.65, 1.35)
		sparks.Speed = NumberRange.new(1.8, 4.2)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.42 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = main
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
		addLight(main, cosmicNeon, 16 * r, 2.1)
		local stardust = Instance.new("ParticleEmitter")
		stardust.Name = "CosmicOrbStardust"
		stardust.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, pureWhite),
			ColorSequenceKeypoint.new(0.35, cyanStar),
			ColorSequenceKeypoint.new(0.7, cosmicNeon),
			ColorSequenceKeypoint.new(1, cosmicShell),
		})
		stardust.LightEmission = 1
		stardust.Rate = 24
		stardust.Lifetime = NumberRange.new(0.65, 1.35)
		stardust.Speed = NumberRange.new(1.8, 4.4)
		stardust.SpreadAngle = Vector2.new(180, 180)
		stardust.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.42 * r),
			NumberSequenceKeypoint.new(0.6, 0.24 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		stardust.Parent = main
	end
	return main
end

-- Builds ONLY the dedicated Core model for any zone/meteorId.
function CoreVisuals.BuildCore(zone: number, id: number, scale: number, withEffects: boolean): Model?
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
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "CoreSparkle"
		emitter.Color = ColorSequence.new(cfg.AccentColor)
		emitter.LightEmission = 1
		emitter.Rate = 10
		emitter.Lifetime = NumberRange.new(0.6, 1.2)
		emitter.Speed = NumberRange.new(1, 2.5)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35 * r), NumberSequenceKeypoint.new(1, 0) })
		emitter.Parent = primary
	end
	coreModel.PrimaryPart = primary
	return coreModel
end

return CoreVisuals
