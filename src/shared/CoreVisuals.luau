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
