--!strict
-- Builds the 3D models of meteors and their dedicated Cores (reused when carried overhead).
-- Zone 1 (Meadow) uses 8 handcrafted, multi-layered candy models:
--   Layer 1: Core (nested inside center, revealed as shell breaks, picked up overhead on break)
--   Layer 2: ShellChunks (6 interlocking mini-models with attached rock/plant/crystal details that break off at 80/60/40/20% HP)
-- Zones 2..5 continue using the procedural ShapeStyle builders cleanly.
-- ZERO external rbxassetid:// assets — SmoothPlastic, Neon, PointLight, ParticleEmitter, and primitives only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))

local MeteorVisuals = {}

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

-- Subtle minimalist particle aura (delicate luminous sparkles drifting/falling softly around the model)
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
	emitter.Lifetime = NumberRange.new(1.3, 2.2)
	emitter.Speed = NumberRange.new(0.4, 1.1)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 1.6
	emitter.Acceleration = if floatUp then Vector3.new(0, 0.5, 0) else Vector3.new(0, -0.6, 0)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.65, 0.09),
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

local function markPulseCrystal(part: BasePart)
	part:SetAttribute("PulseCrystal", true)
	part:SetAttribute("BaseColor", part.Color)
	part:SetAttribute("BaseTransparency", part.Transparency)
end

-- ============================================================================
-- DEDICATED ZONE 1 CORE BUILDERS (used both inside the meteor & carried overhead)
-- ============================================================================

local coreBuilders: { [string]: (Model, number, boolean) -> BasePart } = {}

-- 1. MossStone Core: neat matte stone orb with a subtle carved band
coreBuilders.MossStone = function(coreModel, r, _withEffects)
	local main = makePart(coreModel, BALL, Vector3.one * (1.22 * r), CFrame.new(), rgb(206, 212, 222), M.SmoothPlastic, 0, 0.05)
	-- Subtle tilted stone band around the waist
	makePart(coreModel, CYL, Vector3.new(0.24 * r, 1.26 * r, 1.26 * r), A(0.18, 0.2, math.pi * 0.5 + 0.14), rgb(166, 174, 188), M.SmoothPlastic, 0, 0.04)
	-- Soft light crown
	makePart(coreModel, BALL, Vector3.new(0.66 * r, 0.32 * r, 0.66 * r), CFrame.new(0, 0.46 * r, 0), rgb(228, 234, 242), M.SmoothPlastic, 0.12, 0.06)
	return main
end

-- 2. RootClod Core: warm glowing amber pebble
coreBuilders.RootClod = function(coreModel, r, _withEffects)
	local main = makePart(coreModel, BALL, Vector3.new(1.24 * r, 1.08 * r, 1.18 * r), A(0.12, 0.3, 0.08), rgb(216, 138, 46), M.SmoothPlastic, 0.14, 0.16)
	-- Inner bright amber heart
	makePart(coreModel, BALL, Vector3.new(0.74 * r, 0.66 * r, 0.72 * r), A(0.12, 0.3, 0.08), rgb(255, 198, 76), M.Neon, 0.18)
	-- Warm amber ridge facet
	makePart(coreModel, BALL, Vector3.new(0.62 * r, 0.48 * r, 0.62 * r), CFrame.new(0.26 * r, 0.2 * r, 0.18 * r), rgb(242, 168, 64), M.SmoothPlastic, 0.1, 0.14)
	return main
end

-- 3. BarkCore Core: smooth forest-green acorn with cap and stem
coreBuilders.BarkCore = function(coreModel, r, _withEffects)
	local main = makePart(coreModel, BALL, Vector3.new(1.04 * r, 1.24 * r, 1.04 * r), CFrame.new(0, -0.08 * r, 0), rgb(86, 214, 92), M.SmoothPlastic, 0, 0.08)
	-- Acorn cap + brim + little wooden stem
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
	-- Rotated golden crystal shell facet
	makePart(coreModel, BLOCK, Vector3.new(0.92 * r, 1.14 * r, 0.92 * r), A(-0.35, 1.15, 0.42), rgb(255, 192, 42), M.SmoothPlastic, 0.3, 0.12)
	-- Bright neon honey heart inside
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

	-- Soft translucent magenta aura shell
	makePart(coreModel, BALL, Vector3.one * (1.34 * r), CFrame.new(), rgb(245, 118, 255), M.Neon, 0.72)

	-- 5 small crystal spikes jutting from the core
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
	-- Golden diamond crest facets on poles
	makePart(coreModel, BLOCK, Vector3.new(0.46 * r, 0.46 * r, 0.46 * r), CFrame.new(0, 0.46 * r, 0) * A(0.78, 0.78, 0), rgb(255, 244, 155), M.Neon, 0.08)
	makePart(coreModel, BLOCK, Vector3.new(0.38 * r, 0.38 * r, 0.38 * r), CFrame.new(0, -0.44 * r, 0) * A(0.78, 0.78, 0), rgb(255, 198, 44), M.SmoothPlastic, 0, 0.25)

	-- Thin neon ring of light around the core (8 crisp glowing segments)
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
-- ZONE 1 SHELL CHUNKS BUILDERS (6 interlocking multi-layered mini-models)
-- ============================================================================

local CHUNK_DIRS: { Vector3 } = {
	Vector3.new(0.68, 0.58, 0.45).Unit,  -- 1: top-front-right
	Vector3.new(-0.68, 0.58, 0.45).Unit, -- 2: top-front-left
	Vector3.new(0.0, 0.72, -0.69).Unit,  -- 3: top-back (crown)
	Vector3.new(0.0, -0.32, 0.95).Unit,  -- 4: lower-front
	Vector3.new(0.78, -0.32, -0.54).Unit, -- 5: lower-back-right
	Vector3.new(-0.78, -0.32, -0.54).Unit, -- 6: lower-back-left
}

local function makeChunkModel(shellFolder: Folder, idx: number, dir: Vector3): Model
	local chunk = Instance.new("Model")
	chunk.Name = "Chunk_" .. tostring(idx)
	chunk:SetAttribute("OutDir", dir)
	chunk.Parent = shellFolder
	return chunk
end

type ShellDecorator = (chunk: Model, idx: number, dir: Vector3, chunkCf: CFrame, r: number) -> ()

local function buildChunkedShell(
	model: Model,
	r: number,
	chunkShape: Enum.PartType,
	primaryColor: Color3,
	altColor: Color3,
	chunkSizeScale: Vector3,
	decorateChunk: ShellDecorator?
)
	local shellFolder = Instance.new("Folder")
	shellFolder.Name = "ShellChunks"
	shellFolder.Parent = model

	for i, dir in CHUNK_DIRS do
		local chunk = makeChunkModel(shellFolder, i, dir)
		local pos = dir * (0.58 * r)
		local look = CFrame.lookAt(pos, pos + dir)
		local twist = A(0.2 * ((i % 3) - 1), 0.28 * (i % 2), 0.24 * ((i % 2) * 2 - 1))
		local chunkCf = look * twist
		local col = if i % 2 == 0 then altColor else primaryColor
		local mainChunk = makePart(chunk, chunkShape, chunkSizeScale * r, chunkCf, col, M.SmoothPlastic)
		mainChunk.Name = "ShellPart"
		chunk.PrimaryPart = mainChunk

		if decorateChunk then
			decorateChunk(chunk, i, dir, chunkCf, r)
		end
	end
end

local function makeRingModel(
	parent: Instance,
	name: string,
	radius: number,
	thickness: number,
	segCount: number,
	tiltXDeg: number,
	tiltZDeg: number,
	speed: number,
	color: Color3,
	transparency: number
): Model
	local ringModel = Instance.new("Model")
	ringModel.Name = name
	ringModel:SetAttribute("RingSpeed", speed)
	ringModel:SetAttribute("TiltX", math.rad(tiltXDeg))
	ringModel:SetAttribute("TiltZ", math.rad(tiltZDeg))
	ringModel.Parent = parent

	-- Invisible pivot anchor at local origin so client PivotTo rotates smoothly around meteor center
	local pivot = makePart(ringModel, BLOCK, Vector3.one * 0.05, CFrame.new(), color, M.Neon, 1)
	pivot.Name = "RingPivot"
	pivot.CanQuery = false
	pivot.CanTouch = false
	pivot.CastShadow = false
	ringModel.PrimaryPart = pivot

	local tiltCf = A(math.rad(tiltXDeg), 0, math.rad(tiltZDeg))
	local segLen = (2 * math.pi * radius / segCount) * 1.1
	for i = 0, segCount - 1 do
		local ang = i * (math.pi * 2 / segCount)
		local localCf = CFrame.new(math.cos(ang) * radius, 0, math.sin(ang) * radius) * A(0, -ang, 0)
		local seg = makePart(ringModel, BLOCK, Vector3.new(thickness, thickness, segLen), localCf, color, M.Neon, transparency)
		seg.CanQuery = false
		seg.CanTouch = false
		seg.CastShadow = false
		markPulseCrystal(seg)
	end
	ringModel:PivotTo(tiltCf)
	return ringModel
end

local candyMeteorDecorators: { [string]: (Model, BasePart, number, boolean) -> () } = {}

-- 1. MossStone (Common - grey): sculpted 2-tone rounded boulder, cascading candy moss drapes, 3 base pebbles
candyMeteorDecorators.MossStone = function(model, _body, r, _withEffects)
	local lightGrey = rgb(196, 202, 212)
	local midGrey = rgb(162, 170, 184)
	local darkGrey = rgb(138, 146, 162)
	local mossMain = rgb(92, 224, 80)
	local mossBright = rgb(134, 248, 108)

	buildChunkedShell(model, r, BALL, lightGrey, midGrey, Vector3.new(1.36, 1.24, 1.32), function(chunk, idx, dir, cf, rad)
		-- Overlapping angled sculpted stone plate on every chunk
		local plateCol = if idx % 2 == 0 then lightGrey else darkGrey
		makePart(
			chunk,
			BLOCK,
			Vector3.new(0.86 * rad, 0.56 * rad, 0.42 * rad),
			cf * CFrame.new(0.16 * rad, -0.08 * rad, -0.42 * rad) * A(0.28, -0.22 * (if idx % 2 == 0 then 1 else -1), 0.35),
			plateCol,
			M.SmoothPlastic
		)

		if idx <= 3 then
			-- Cascading candy moss cushions draping over top slopes
			local mossPos = dir * (1.08 * rad) + Vector3.new(0, 0.12 * rad, 0)
			makePart(chunk, BALL, Vector3.new(0.82 * rad, 0.42 * rad, 0.78 * rad), CFrame.new(mossPos) * A(0.15, idx * 0.9, 0.1), mossMain, M.SmoothPlastic)
			makePart(chunk, BALL, Vector3.new(0.48 * rad, 0.34 * rad, 0.48 * rad), CFrame.new(mossPos + Vector3.new(0.22 * rad, 0.14 * rad, -0.1 * rad)), mossBright, M.SmoothPlastic)
			-- Draping moss tongue cascading down the outer rock shoulder
			local drapePos = dir * (1.16 * rad) + Vector3.new(0, -0.22 * rad, 0)
			makePart(
				chunk,
				BALL,
				Vector3.new(0.42 * rad, 0.58 * rad, 0.32 * rad),
				CFrame.lookAt(drapePos, drapePos + Vector3.new(dir.X, 0, dir.Z)) * A(-0.2, 0, 0),
				mossMain,
				M.SmoothPlastic
			)
		else
			-- Small neat pebbles nestled at the base (3 total on lower chunks)
			local flatDir = Vector3.new(dir.X, 0, dir.Z).Unit
			local pebblePos = flatDir * (1.12 * rad) + Vector3.new(0, -0.94 * rad, 0)
			local pSize = if idx == 4 then Vector3.new(0.46, 0.32, 0.42) elseif idx == 5 then Vector3.new(0.38, 0.28, 0.36) else Vector3.new(0.42, 0.3, 0.38)
			makePart(chunk, BALL, pSize * rad, CFrame.new(pebblePos) * A(0.1, idx * 1.1, 0.12), if idx == 5 then darkGrey else midGrey, M.SmoothPlastic)
			if idx == 4 then
				-- Extra small moss patch on front shoulder
				local shoulderPos = dir * (1.06 * rad) + Vector3.new(0.18 * rad, 0.32 * rad, 0)
				makePart(chunk, BALL, Vector3.new(0.52 * rad, 0.3 * rad, 0.48 * rad), CFrame.new(shoulderPos), mossBright, M.SmoothPlastic)
			end
		end
	end)
end

-- 2. RootClod (Common - grey): angular multi-layered warm earth clod, angled wrapping wood roots, lively green sprout on top
candyMeteorDecorators.RootClod = function(model, _body, r, _withEffects)
	local earthMain = rgb(166, 118, 76)
	local earthDark = rgb(138, 94, 58)
	local earthLight = rgb(186, 138, 94)
	local rootDark = rgb(106, 66, 38)
	local rootDeep = rgb(86, 52, 30)

	buildChunkedShell(model, r, BLOCK, earthMain, earthDark, Vector3.new(1.2, 1.12, 1.18), function(chunk, idx, dir, cf, rad)
		-- Overlapping angled earth slab for rugged layered silhouette
		makePart(
			chunk,
			BLOCK,
			Vector3.new(0.84 * rad, 0.62 * rad, 0.56 * rad),
			cf * CFrame.new(-0.22 * rad, 0.14 * rad, -0.34 * rad) * A(0.32, -0.4, 0.25),
			if idx % 2 == 0 then earthLight else earthDark,
			M.SmoothPlastic
		)

		-- Wrapping wood root hugging the chunk at an angle
		local rootPos = dir * (1.04 * rad)
		local rootLook = CFrame.lookAt(rootPos, rootPos + dir + Vector3.new(0, 0.15, 0))
		makePart(
			chunk,
			BLOCK,
			Vector3.new(0.18 * rad, 0.18 * rad, 0.96 * rad),
			rootLook * A(0.55 * (if idx % 2 == 0 then 1 else -1), 0.72, 0.3),
			rootDark,
			M.SmoothPlastic
		)
		-- Secondary jutting root tendril
		if idx % 2 == 1 then
			makePart(
				chunk,
				BLOCK,
				Vector3.new(0.14 * rad, 0.14 * rad, 0.58 * rad),
				rootLook * CFrame.new(0.18 * rad, -0.1 * rad, -0.22 * rad) * A(0.35, -0.45, 0.2),
				rootDeep,
				M.SmoothPlastic
			)
		end

		if idx == 3 then
			-- Lively little green sprout + 2 candy leaves on the crown
			local sproutBase = Vector3.new(0.05 * rad, 1.18 * rad, -0.12 * rad)
			makePart(chunk, BLOCK, Vector3.new(0.12 * rad, 0.44 * rad, 0.12 * rad), CFrame.new(sproutBase + Vector3.new(0, 0.2 * rad, 0)) * A(0.08, 0.2, -0.06), rgb(76, 198, 68), M.SmoothPlastic)
			makePart(chunk, BLOCK, Vector3.new(0.44 * rad, 0.1 * rad, 0.28 * rad), CFrame.new(sproutBase + Vector3.new(0.22 * rad, 0.42 * rad, 0.04 * rad)) * A(0.15, 0.35, 0.38), rgb(104, 240, 88), M.SmoothPlastic)
			makePart(chunk, BLOCK, Vector3.new(0.38 * rad, 0.1 * rad, 0.24 * rad), CFrame.new(sproutBase + Vector3.new(-0.2 * rad, 0.38 * rad, -0.04 * rad)) * A(-0.12, -0.4, -0.42), rgb(142, 252, 114), M.SmoothPlastic)
		elseif idx == 4 or idx == 5 then
			-- Small dirt clods at the base
			local flatDir = Vector3.new(dir.X, 0, dir.Z).Unit
			makePart(chunk, BLOCK, Vector3.new(0.42 * rad, 0.3 * rad, 0.38 * rad), CFrame.new(flatDir * (1.1 * rad) + Vector3.new(0, -0.92 * rad, 0)) * A(0.15, idx * 0.8, 0.1), earthLight, M.SmoothPlastic)
		end
	end)
end

-- 3. BarkCore (Common - grey): thick chopped stump with protruding bark layers, side leaf cluster, 2 blocky mushrooms at base
candyMeteorDecorators.BarkCore = function(model, _body, r, _withEffects)
	local barkMain = rgb(128, 82, 48)
	local barkDark = rgb(102, 62, 34)
	local barkRidge = rgb(148, 98, 60)
	local cutWood = rgb(206, 166, 112)

	buildChunkedShell(model, r, BLOCK, barkMain, barkDark, Vector3.new(1.16, 1.26, 1.12), function(chunk, idx, dir, cf, rad)
		-- Protruding vertical bark layer rib
		makePart(
			chunk,
			BLOCK,
			Vector3.new(0.32 * rad, 1.06 * rad, 0.26 * rad),
			cf * CFrame.new(0.18 * rad, 0.04 * rad, -0.52 * rad) * A(0.08, 0, 0.12 * (if idx % 2 == 0 then 1 else -1)),
			if idx % 2 == 0 then barkRidge else barkDark,
			M.SmoothPlastic
		)

		if idx <= 3 then
			-- Chopped pale wood-grain slab on top
			makePart(
				chunk,
				BLOCK,
				Vector3.new(0.72 * rad, 0.18 * rad, 0.68 * rad),
				CFrame.new(dir * (0.9 * rad) + Vector3.new(0, 0.26 * rad, 0)) * A(0.12 * (idx - 2), idx * 0.7, 0.08),
				cutWood,
				M.SmoothPlastic
			)
		end

		if idx == 1 then
			-- Dense candy-green leaf tuft sprouting from the side
			local twigPos = dir * (1.12 * rad) + Vector3.new(0.18 * rad, -0.08 * rad, 0.06 * rad)
			makePart(chunk, BLOCK, Vector3.new(0.16 * rad, 0.16 * rad, 0.42 * rad), CFrame.lookAt(twigPos, twigPos + dir), barkDark, M.SmoothPlastic)
			makePart(chunk, BALL, Vector3.new(0.62 * rad, 0.46 * rad, 0.56 * rad), CFrame.new(twigPos + dir * (0.24 * rad)), rgb(78, 220, 86), M.SmoothPlastic)
			makePart(chunk, BALL, Vector3.new(0.46 * rad, 0.4 * rad, 0.46 * rad), CFrame.new(twigPos + dir * (0.34 * rad) + Vector3.new(0.14 * rad, 0.2 * rad, -0.1 * rad)), rgb(124, 248, 114), M.SmoothPlastic)
			makePart(chunk, BALL, Vector3.new(0.38 * rad, 0.34 * rad, 0.4 * rad), CFrame.new(twigPos + dir * (0.22 * rad) + Vector3.new(-0.18 * rad, -0.12 * rad, 0.16 * rad)), rgb(96, 234, 96), M.SmoothPlastic)
		end

		if idx == 4 or idx == 6 then
			-- 2 cute blocky mushrooms nestled at the stump base
			local flatDir = Vector3.new(dir.X, 0, dir.Z).Unit
			local mScale = if idx == 4 then 1.0 else 0.78
			local mBase = flatDir * (1.12 * rad) + Vector3.new(0, -0.96 * rad, 0)
			-- Cream stem
			makePart(chunk, BLOCK, Vector3.new(0.18, 0.32, 0.18) * (rad * mScale), CFrame.new(mBase + Vector3.new(0, 0.14 * rad * mScale, 0)) * A(0.08, idx, -0.06), rgb(246, 238, 222), M.SmoothPlastic)
			-- Red-coral blocky cap
			makePart(chunk, BLOCK, Vector3.new(0.44, 0.22, 0.44) * (rad * mScale), CFrame.new(mBase + Vector3.new(0, 0.34 * rad * mScale, 0)) * A(0.08, idx, -0.06), rgb(238, 76, 66), M.SmoothPlastic)
			-- Cute white spot on cap
			makePart(chunk, BLOCK, Vector3.new(0.14, 0.06, 0.14) * (rad * mScale), CFrame.new(mBase + Vector3.new(0.06 * rad * mScale, 0.45 * rad * mScale, 0.04 * rad * mScale)), rgb(255, 252, 245), M.SmoothPlastic)
		end
	end)
end

-- 4. BloomRock (Uncommon - green): faceted pale rock wrapped in green vine, 4 multi-colored candy flowers, floating pollen
candyMeteorDecorators.BloomRock = function(model, body, r, withEffects)
	local stoneLight = rgb(214, 222, 232)
	local stoneMid = rgb(190, 200, 214)
	local vineGreen = rgb(74, 216, 86)
	local flowerColors = {
		rgb(255, 112, 196), -- pink
		rgb(255, 224, 68),  -- yellow
		rgb(88, 206, 255),  -- sky blue
		rgb(255, 138, 178), -- coral-pink
	}

	buildChunkedShell(model, r, BLOCK, stoneLight, stoneMid, Vector3.new(1.24, 1.18, 1.22), function(chunk, idx, dir, cf, rad)
		-- Angled faceted stone layer
		makeWedge(chunk, Vector3.new(0.68 * rad, 0.56 * rad, 0.62 * rad), cf * CFrame.new(-0.24 * rad, 0.16 * rad, -0.34 * rad) * A(0.3, 0.45, -0.25), stoneLight, M.SmoothPlastic)

		-- Wrapping green vine strip + small leaf
		local vinePos = dir * (1.02 * rad)
		local vineCf = CFrame.lookAt(vinePos, vinePos + dir)
		makePart(chunk, BLOCK, Vector3.new(0.14 * rad, 0.92 * rad, 0.14 * rad), vineCf * A(0, 0, 0.68 * (if idx % 2 == 0 then 1 else -1)), vineGreen, M.SmoothPlastic)

		if idx <= 4 then
			-- Layered candy flower (4 petals + sunny yellow center)
			local fCenter = vineCf * CFrame.new(0, 0, -0.18 * rad)
			local petalCol = flowerColors[idx]
			local centerCol = if idx == 2 then rgb(255, 162, 48) else rgb(255, 232, 76)
			makePart(chunk, BALL, Vector3.one * (0.24 * rad), fCenter, centerCol, M.SmoothPlastic)
			for _, off in { Vector3.new(0.22, 0, 0), Vector3.new(-0.22, 0, 0), Vector3.new(0, 0.22, 0), Vector3.new(0, -0.22, 0) } do
				makePart(chunk, BALL, Vector3.new(0.24 * rad, 0.24 * rad, 0.16 * rad), fCenter * CFrame.new(off * rad), petalCol, M.SmoothPlastic)
			end
		else
			-- Small light stone pebbles at base
			local flatDir = Vector3.new(dir.X, 0, dir.Z).Unit
			makePart(chunk, BALL, Vector3.new(0.4 * rad, 0.28 * rad, 0.36 * rad), CFrame.new(flatDir * (1.12 * rad) + Vector3.new(0, -0.94 * rad, 0)), stoneMid, M.SmoothPlastic)
		end
	end)

	if withEffects then
		local pollen = Instance.new("ParticleEmitter")
		pollen.Name = "BloomPollen"
		pollen.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 248, 155)),
			ColorSequenceKeypoint.new(0.5, rgb(172, 255, 118)),
			ColorSequenceKeypoint.new(1, rgb(255, 182, 224)),
		})
		pollen.LightEmission = 0.75
		pollen.Rate = 8
		pollen.Lifetime = NumberRange.new(1.4, 2.4)
		pollen.Speed = NumberRange.new(0.6, 1.5)
		pollen.EmissionDirection = Enum.NormalId.Top
		pollen.SpreadAngle = Vector2.new(55, 55)
		pollen.Acceleration = Vector3.new(0, 0.8, 0)
		pollen.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.14 * r),
			NumberSequenceKeypoint.new(0.5, 0.18 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		pollen.Parent = body
	end
end

-- 5. HoneyRock (Uncommon - green): cracked stone with golden-orange honey slabs in crevices, dripping amber drops, warm glow
candyMeteorDecorators.HoneyRock = function(model, body, r, withEffects)
	local stoneWarm = rgb(168, 150, 132)
	local stoneDark = rgb(138, 122, 106)
	local honeyGlow = rgb(255, 198, 42)
	local honeyAmber = rgb(255, 152, 22)

	buildChunkedShell(model, r, BLOCK, stoneWarm, stoneDark, Vector3.new(1.22, 1.14, 1.18), function(chunk, idx, dir, cf, rad)
		-- Fractured overlapping rock lip creating visible crevice
		makePart(
			chunk,
			BLOCK,
			Vector3.new(0.76 * rad, 0.56 * rad, 0.42 * rad),
			cf * CFrame.new(0.24 * rad, 0.16 * rad, -0.44 * rad) * A(0.22, 0.35, -0.25),
			if idx % 2 == 0 then stoneWarm else stoneDark,
			M.SmoothPlastic
		)

		-- Glowing golden honeycomb slab nestled in the crack
		local slabPos = dir * (0.98 * rad)
		local slabCf = CFrame.lookAt(slabPos, slabPos + dir) * A(0.35, 0.3 * idx, 0.4)
		local honeySlab = makePart(chunk, BLOCK, Vector3.new(0.52 * rad, 0.44 * rad, 0.38 * rad), slabCf, honeyGlow, M.Neon, 0.08)
		markPulseCrystal(honeySlab)

		-- Translucent amber honey chunk beside the crevice
		makePart(
			chunk,
			BLOCK,
			Vector3.one * (0.34 * rad),
			slabCf * CFrame.new(-0.26 * rad, -0.18 * rad, -0.06 * rad) * A(0.4, 0.6, 0.2),
			honeyAmber,
			M.SmoothPlastic,
			0.2,
			0.14
		)

		-- Dripping amber honey droplets hanging from ledges
		if idx <= 4 then
			local dropPos = dir * (1.14 * rad) + Vector3.new(0.12 * rad, -0.26 * rad, 0)
			makePart(chunk, BALL, Vector3.new(0.2 * rad, 0.36 * rad, 0.2 * rad), CFrame.new(dropPos), honeyAmber, M.SmoothPlastic, 0.16, 0.18)
			if idx % 2 == 1 then
				makePart(chunk, BALL, Vector3.one * (0.14 * rad), CFrame.new(dropPos + Vector3.new(0, -0.26 * rad, 0)), honeyGlow, M.Neon, 0.1)
			end
		end
	end)

	if withEffects then
		addLight(body, rgb(255, 192, 48), 11 * r, 1.25)
		local glow = Instance.new("ParticleEmitter")
		glow.Name = "HoneyGlow"
		glow.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 236, 130)),
			ColorSequenceKeypoint.new(1, rgb(255, 168, 32)),
		})
		glow.LightEmission = 0.9
		glow.Rate = 7
		glow.Lifetime = NumberRange.new(0.9, 1.6)
		glow.Speed = NumberRange.new(0.7, 1.6)
		glow.SpreadAngle = Vector2.new(180, 180)
		glow.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		glow.Parent = body
	end
end

-- 6. AquaCrystal (Rare - blue): smooth cool-grey rock pierced by 6-7 sharp neon cyan crystals, glowing water ring at base, bubbles + PointLight
candyMeteorDecorators.AquaCrystal = function(model, body, r, withEffects)
	local rockCool = rgb(134, 152, 172)
	local rockDeep = rgb(110, 128, 150)
	local crystalMain = rgb(56, 214, 255)
	local crystalBright = rgb(132, 246, 255)

	buildChunkedShell(model, r, BALL, rockCool, rockDeep, Vector3.new(1.3, 1.2, 1.26), function(chunk, idx, dir, cf, rad)
		-- Sculpted cool stone facet
		makePart(chunk, BLOCK, Vector3.new(0.74 * rad, 0.52 * rad, 0.36 * rad), cf * CFrame.new(-0.18 * rad, -0.1 * rad, -0.44 * rad) * A(0.2, 0.3, -0.25), rockDeep, M.SmoothPlastic)

		-- Primary sharp piercing neon cyan crystal (Wedge + base shaft)
		local basePos = dir * (0.94 * rad)
		local spikeLen = (if idx <= 3 then 1.18 else 0.86) * rad
		local tilt = A(0.18 * ((idx % 3) - 1), 0.22 * (if idx % 2 == 0 then 1 else -1), 0)
		local spikeCf = CFrame.lookAt(basePos + dir * (spikeLen * 0.36), basePos + dir * (spikeLen * 1.6)) * tilt
		local shard = makeWedge(chunk, Vector3.new(0.36 * rad, 0.42 * rad, spikeLen), spikeCf, crystalMain, M.Neon, 0.06)
		markPulseCrystal(shard)

		-- Twin angled side crystal on upper chunks (total 9 crystal spikes across the meteor)
		if idx <= 3 then
			local sideCf = spikeCf * CFrame.new(0.28 * rad, -0.04 * rad, 0.22 * rad) * A(0.28, 0.42, 0.15)
			local sideShard = makeWedge(chunk, Vector3.new(0.24 * rad, 0.28 * rad, spikeLen * 0.72), sideCf, crystalBright, M.Neon, 0.1)
			markPulseCrystal(sideShard)
		end
	end)

	-- Subtle glowing translucent water ring at the base
	local baseRing = makePart(
		model,
		CYL,
		Vector3.new(0.1 * r, 3.05 * r, 3.05 * r),
		CFrame.new(0, -1.04 * r, 0) * A(0, 0, math.pi * 0.5),
		rgb(68, 214, 255),
		M.Neon,
		0.48
	)
	baseRing.Name = "AquaBaseRing"
	baseRing.CanQuery = false
	baseRing.CanTouch = false
	baseRing.CastShadow = false
	markPulseCrystal(baseRing)

	if withEffects then
		addLight(body, rgb(65, 208, 255), 13.5 * r, 1.4)
		local bubbles = Instance.new("ParticleEmitter")
		bubbles.Name = "AquaBubbles"
		bubbles.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(188, 248, 255)),
			ColorSequenceKeypoint.new(0.5, rgb(66, 212, 255)),
			ColorSequenceKeypoint.new(1, rgb(52, 165, 255)),
		})
		bubbles.LightEmission = 0.85
		bubbles.Rate = 11
		bubbles.Lifetime = NumberRange.new(1.0, 1.8)
		bubbles.Speed = NumberRange.new(1.3, 2.6)
		bubbles.EmissionDirection = Enum.NormalId.Top
		bubbles.SpreadAngle = Vector2.new(40, 40)
		bubbles.Acceleration = Vector3.new(0, 3.0, 0)
		bubbles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22 * r),
			NumberSequenceKeypoint.new(0.75, 0.32 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		bubbles.Parent = body
	end
end

-- 7. AmethystGeode (Epic - purple): dark sharp outer shell cracked open on one side, revealing dense violet-pink neon crystal interior
candyMeteorDecorators.AmethystGeode = function(model, body, r, withEffects)
	local crustDark = rgb(62, 50, 86)
	local crustDeep = rgb(44, 34, 66)
	local crystalViolet = rgb(196, 68, 255)
	local crystalPink = rgb(255, 108, 226)
	local crystalDeep = rgb(152, 46, 242)

	buildChunkedShell(model, r, BLOCK, crustDark, crustDeep, Vector3.new(1.22, 1.16, 1.2), function(chunk, idx, dir, cf, rad)
		if idx == 4 then
			-- Cracked-open front face: shrink & recess the outer crust to expose a deep glowing geode cavity!
			local shellPart = chunk.PrimaryPart
			if shellPart and shellPart:IsA("BasePart") then
				shellPart.Size = Vector3.new(0.86 * rad, 0.72 * rad, 0.42 * rad)
				shellPart.CFrame = cf * CFrame.new(0, -0.34 * rad, 0.24 * rad) * A(0.35, 0, 0)
			end
			-- Glowing amethyst cavity backdrop
			local cavity = makePart(chunk, BALL, Vector3.new(1.04 * rad, 0.96 * rad, 0.42 * rad), cf * CFrame.new(0, 0.08 * rad, 0.08 * rad), crystalDeep, M.Neon, 0.14)
			markPulseCrystal(cavity)
			-- Dense cluster of 4 sharp amethyst crystal spires bursting out of the open geode
			local cavityOffsets = {
				{ Vector3.new(0, 0.18, -0.24), Vector3.new(0.26, 0.28, 0.86), A(0.18, 0, 0), crystalViolet },
				{ Vector3.new(0.3, 0.04, -0.2), Vector3.new(0.22, 0.24, 0.72), A(0.1, 0.36, 0.2), crystalPink },
				{ Vector3.new(-0.28, 0.08, -0.18), Vector3.new(0.22, 0.26, 0.76), A(0.16, -0.38, -0.18), crystalViolet },
				{ Vector3.new(0.06, -0.18, -0.2), Vector3.new(0.2, 0.2, 0.58), A(-0.22, 0.15, 0), crystalPink },
			}
			for _, spec in cavityOffsets do
				local cPart = makeWedge(chunk, spec[2] * rad, cf * CFrame.new(spec[1] * rad) * spec[3], spec[4], M.Neon, 0.04)
				markPulseCrystal(cPart)
			end
		else
			-- Sharp dark jagged outer ridge wedge
			makeWedge(chunk, Vector3.new(0.66 * rad, 0.62 * rad, 0.68 * rad), cf * CFrame.new(0.2 * rad, 0.14 * rad, -0.38 * rad) * A(0.25, -0.35, 0.3), crustDeep, M.SmoothPlastic)

			-- Glowing amethyst crystal jutting through outer shell crack
			local pos = dir * (1.0 * rad)
			local look = CFrame.lookAt(pos, pos + dir)
			local mainCry = makeWedge(chunk, Vector3.new(0.34 * rad, 0.36 * rad, 0.96 * rad), look * CFrame.new(0, 0, -0.28 * rad), crystalViolet, M.Neon, 0.04)
			markPulseCrystal(mainCry)

			local subCol = if idx % 2 == 0 then crystalPink else crystalDeep
			local subCry = makeWedge(chunk, Vector3.new(0.24 * rad, 0.26 * rad, 0.68 * rad), look * CFrame.new(0.24 * rad, 0.14 * rad, -0.16 * rad) * A(0.24, -0.36, 0.12), subCol, M.Neon, 0.08)
			markPulseCrystal(subCry)
		end
	end)

	if withEffects then
		addLight(body, rgb(195, 75, 255), 15.5 * r, 1.65)
		addMinimalistAura(
			body,
			"GeodeGlow",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 165, 255)),
				ColorSequenceKeypoint.new(0.5, rgb(198, 72, 255)),
				ColorSequenceKeypoint.new(1, rgb(138, 42, 238)),
			}),
			9,
			false
		)
	end
end

-- 8. SolarRelic (Legendary - gold): white-marble & gold carved shell with neon gold runes, TWO counter-rotating thin neon rings,
-- 4 orbiting golden shards, minimalist golden sparkle aura, and warm golden PointLight
candyMeteorDecorators.SolarRelic = function(model, body, r, withEffects)
	local marbleWhite = rgb(248, 245, 236)
	local marbleWarm = rgb(232, 226, 210)
	local goldTrim = rgb(255, 202, 46)
	local neonGold = rgb(255, 232, 86)

	buildChunkedShell(model, r, BLOCK, marbleWhite, marbleWarm, Vector3.new(1.22, 1.18, 1.2), function(chunk, idx, dir, cf, rad)
		-- Carved gold armor plate
		local pos = dir * (1.04 * rad)
		makePart(chunk, BLOCK, Vector3.new(0.62 * rad, 0.18 * rad, 0.62 * rad), CFrame.lookAt(pos, pos + dir) * A(math.pi * 0.5, 0.4, 0), goldTrim, M.SmoothPlastic, 0, 0.22)
		-- Neon golden rune/crack cross seams
		local runeA = makePart(chunk, BLOCK, Vector3.new(0.12 * rad, 1.22 * rad, 0.14 * rad), cf * CFrame.new(0, 0, -0.56 * rad) * A(0, 0, 0.48 * (if idx % 2 == 0 then 1 else -1)), neonGold, M.Neon)
		markPulseCrystal(runeA)
		local runeB = makePart(chunk, BLOCK, Vector3.new(0.56 * rad, 0.1 * rad, 0.14 * rad), cf * CFrame.new(0.1 * rad, 0.14 * rad, -0.57 * rad) * A(0, 0, -0.35 * (if idx % 2 == 0 then 1 else -1)), rgb(255, 246, 152), M.Neon)
		markPulseCrystal(runeB)
	end)

	-- TWO slightly tilted thin neon gold rings that counter-rotate smoothly around the meteor (animated client-side)
	local ringsFolder = Instance.new("Folder")
	ringsFolder.Name = "OrbitRings"
	ringsFolder.Parent = model
	makeRingModel(ringsFolder, "Ring_1", 1.62 * r, 0.08 * r, 12, 20, -12, 1.15, rgb(255, 224, 72), 0.06)
	makeRingModel(ringsFolder, "Ring_2", 1.9 * r, 0.07 * r, 12, -22, 16, -0.82, rgb(255, 246, 155), 0.12)

	-- 4 small golden shards smoothly orbiting & bobbing around the meteor
	local orbitFolder = Instance.new("Folder")
	orbitFolder.Name = "OrbitShards"
	orbitFolder.Parent = model

	for i = 1, 4 do
		local baseAngle = (i - 1) * (math.pi * 2 / 4)
		local orbitRadius = (1.78 + (i % 2) * 0.34) * r
		local orbitHeight = (0.15 + ((i % 3) - 1) * 0.32) * r
		local shard = makePart(
			orbitFolder,
			BLOCK,
			Vector3.new(0.24 * r, 0.44 * r, 0.24 * r),
			CFrame.new(math.cos(baseAngle) * orbitRadius, orbitHeight, math.sin(baseAngle) * orbitRadius) * A(0.4, baseAngle, 0.3),
			if i % 2 == 1 then rgb(255, 222, 68) else rgb(255, 248, 168),
			M.Neon
		)
		shard.Name = "OrbitShard_" .. tostring(i)
		shard.CanQuery = false
		shard.CanTouch = false
		shard:SetAttribute("OrbitRadius", orbitRadius)
		shard:SetAttribute("OrbitSpeed", 1.25 + i * 0.14)
		shard:SetAttribute("OrbitAngle", baseAngle)
		shard:SetAttribute("OrbitHeight", orbitHeight)
		shard:SetAttribute("OrbitBob", 0.24 * r)
		markPulseCrystal(shard)
	end

	if withEffects then
		addLight(body, rgb(255, 215, 65), 20 * r, 1.85)
		addMinimalistAura(
			body,
			"SolarAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 255, 218)),
				ColorSequenceKeypoint.new(0.45, rgb(255, 215, 52)),
				ColorSequenceKeypoint.new(1, rgb(255, 165, 25)),
			}),
			12,
			false
		)
	end
end

-- ============================================================================
-- ZONE 2 (DESERT) HANDCRAFTED CANDY METEOR DECORATORS (8 SPECIES)
-- ============================================================================

-- 1. SandyGobbler (Common): layered warm sandstone boulder with sun-bleached crystals & desert pebbles
candyMeteorDecorators.SandyGobbler = function(model, _body, r, _withEffects)
	local sandLight = rgb(246, 212, 142)
	local sandMid = rgb(228, 186, 114)
	local sandDark = rgb(198, 152, 86)
	local quartzGold = rgb(255, 236, 168)

	buildChunkedShell(model, r, BALL, sandLight, sandMid, Vector3.new(1.34, 1.22, 1.3), function(chunk, idx, dir, cf, rad)
		-- Stratified sandstone ridge slab
		makePart(
			chunk,
			BLOCK,
			Vector3.new(0.88 * rad, 0.42 * rad, 0.52 * rad),
			cf * CFrame.new(0.14 * rad, -0.06 * rad, -0.44 * rad) * A(0.18, -0.25 * (if idx % 2 == 0 then 1 else -1), 0.22),
			if idx % 2 == 0 then sandDark else sandLight,
			M.SmoothPlastic
		)

		if idx <= 3 then
			-- Warm sandstone crystal cluster jutting from upper slopes
			local cryPos = dir * (1.04 * rad)
			local cryLook = CFrame.lookAt(cryPos, cryPos + dir)
			makeWedge(chunk, Vector3.new(0.26 * rad, 0.3 * rad, 0.64 * rad), cryLook * A(0.15, 0.2 * idx, 0), quartzGold, M.SmoothPlastic, 0.08)
			makePart(chunk, BALL, Vector3.new(0.54 * rad, 0.28 * rad, 0.48 * rad), CFrame.new(dir * (1.06 * rad) + Vector3.new(0.16 * rad, 0.1 * rad, 0)), sandLight, M.SmoothPlastic)
		else
			-- Smooth desert pebbles nestled at the base
			local flatDir = Vector3.new(dir.X, 0, dir.Z).Unit
			local pebblePos = flatDir * (1.12 * rad) + Vector3.new(0, -0.92 * rad, 0)
			makePart(chunk, BALL, Vector3.new(0.46 * rad, 0.3 * rad, 0.42 * rad), CFrame.new(pebblePos) * A(0, idx, 0), sandDark, M.SmoothPlastic)
		end
	end)
end

-- 2. CactusGobbler (Common): ribbed desert-cactus green boulder with cream cactus spines & a cute pink blossom on top
candyMeteorDecorators.CactusGobbler = function(model, _body, r, _withEffects)
	local cactusMain = rgb(72, 204, 86)
	local cactusDark = rgb(52, 168, 66)
	local cactusRib = rgb(126, 240, 114)
	local spineCream = rgb(255, 246, 194)
	local flowerPink = rgb(255, 108, 184)

	buildChunkedShell(model, r, BALL, cactusMain, cactusDark, Vector3.new(1.3, 1.28, 1.28), function(chunk, idx, dir, cf, rad)
		-- Vertical pale-green cactus rib strip
		makePart(
			chunk,
			BALL,
			Vector3.new(0.32 * rad, 1.08 * rad, 0.36 * rad),
			cf * CFrame.new(0, 0.04 * rad, -0.48 * rad),
			cactusRib,
			M.SmoothPlastic
		)

		-- Pair of cream cactus spines sticking outward from the chunk
		local spineBase = dir * (1.04 * rad)
		local spineLook = CFrame.lookAt(spineBase, spineBase + dir)
		makeWedge(chunk, Vector3.new(0.14 * rad, 0.16 * rad, 0.52 * rad), spineLook * A(0.22, 0.25, 0), spineCream, M.SmoothPlastic)
		makeWedge(chunk, Vector3.new(0.12 * rad, 0.14 * rad, 0.42 * rad), spineLook * CFrame.new(0.24 * rad, -0.14 * rad, 0) * A(-0.24, -0.35, 0.2), spineCream, M.SmoothPlastic)

		if idx == 3 then
			-- Vibrant pink cactus flower on the top crown chunk
			local fCenter = CFrame.new(Vector3.new(0, 1.22 * rad, -0.08 * rad))
			makePart(chunk, BALL, Vector3.one * (0.3 * rad), fCenter * CFrame.new(0, 0.06 * rad, 0), rgb(255, 232, 68), M.Neon)
			for p = 1, 5 do
				local ang = (p - 1) * (math.pi * 2 / 5)
				local pOff = Vector3.new(math.cos(ang) * 0.28 * rad, 0.02 * rad, math.sin(ang) * 0.28 * rad)
				makePart(chunk, BALL, Vector3.new(0.3 * rad, 0.16 * rad, 0.3 * rad), fCenter * CFrame.new(pOff), flowerPink, M.SmoothPlastic)
			end
		end
	end)
end

-- 3. ScorpionGobbler (Uncommon): amber-terracotta desert rock with glowing amber veins and sharp scorpion barbs
candyMeteorDecorators.ScorpionGobbler = function(model, body, r, withEffects)
	local rockAmber = rgb(194, 102, 46)
	local rockDark = rgb(154, 74, 30)
	local veinNeon = rgb(255, 168, 38)
	local barbOrange = rgb(255, 118, 32)

	buildChunkedShell(model, r, BLOCK, rockAmber, rockDark, Vector3.new(1.22, 1.16, 1.2), function(chunk, idx, dir, cf, rad)
		-- Overlapping jagged desert rock plate
		makePart(
			chunk,
			BLOCK,
			Vector3.new(0.78 * rad, 0.54 * rad, 0.44 * rad),
			cf * CFrame.new(0.2 * rad, 0.12 * rad, -0.42 * rad) * A(0.26, 0.32, -0.22),
			if idx % 2 == 0 then rockAmber else rockDark,
			M.SmoothPlastic
		)

		-- Glowing amber vein embedded in the rock seam
		local veinPos = dir * (0.98 * rad)
		local veinCf = CFrame.lookAt(veinPos, veinPos + dir) * A(0.25, 0.4 * idx, 0.35)
		local vein = makePart(chunk, BLOCK, Vector3.new(0.18 * rad, 0.88 * rad, 0.24 * rad), veinCf, veinNeon, M.Neon, 0.04)
		markPulseCrystal(vein)

		-- Curved scorpion stinger barb jutting from upper chunks
		if idx <= 4 then
			local barbCf = veinCf * CFrame.new(0.18 * rad, 0.16 * rad, -0.22 * rad) * A(0.45, 0, 0)
			local barb = makeWedge(chunk, Vector3.new(0.24 * rad, 0.28 * rad, 0.68 * rad), barbCf, barbOrange, M.Neon, 0.08)
			markPulseCrystal(barb)
		end
	end)

	if withEffects then
		addLight(body, veinNeon, 10.5 * r, 1.2)
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "ScorpionAmberSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 232, 128)),
			ColorSequenceKeypoint.new(1, barbOrange),
		})
		sparks.LightEmission = 0.9
		sparks.Rate = 8
		sparks.Lifetime = NumberRange.new(0.8, 1.5)
		sparks.Speed = NumberRange.new(0.8, 1.8)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = body
	end
end

-- 4. ScarabGobbler (Uncommon): golden sandstone embedded with glossy turquoise-emerald scarab shell plates & gold trim
candyMeteorDecorators.ScarabGobbler = function(model, body, r, withEffects)
	local sandstoneGold = rgb(216, 178, 106)
	local sandstoneDeep = rgb(184, 144, 78)
	local emeraldShell = rgb(28, 216, 188)
	local emeraldNeon = rgb(82, 252, 224)
	local goldTrim = rgb(255, 208, 52)

	buildChunkedShell(model, r, BALL, sandstoneGold, sandstoneDeep, Vector3.new(1.28, 1.2, 1.26), function(chunk, idx, dir, cf, rad)
		-- Golden trim bezel plate
		local platePos = dir * (1.0 * rad)
		local plateLook = CFrame.lookAt(platePos, platePos + dir)
		makePart(chunk, BALL, Vector3.new(0.76 * rad, 0.64 * rad, 0.28 * rad), plateLook, goldTrim, M.SmoothPlastic, 0, 0.24)

		-- Glossy turquoise-emerald scarab carapace gem set inside the golden bezel
		local gem = makePart(
			chunk,
			BALL,
			Vector3.new(0.62 * rad, 0.5 * rad, 0.34 * rad),
			plateLook * CFrame.new(0, 0, -0.06 * rad),
			if idx % 2 == 0 then emeraldNeon else emeraldShell,
			if idx % 2 == 0 then M.Neon else M.SmoothPlastic,
			0.04,
			0.26
		)
		if idx % 2 == 0 then
			markPulseCrystal(gem)
		end
	end)

	if withEffects then
		addLight(body, emeraldNeon, 11 * r, 1.25)
		local shimmer = Instance.new("ParticleEmitter")
		shimmer.Name = "ScarabEmeraldShimmer"
		shimmer.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(200, 255, 245)),
			ColorSequenceKeypoint.new(0.5, emeraldNeon),
			ColorSequenceKeypoint.new(1, goldTrim),
		})
		shimmer.LightEmission = 1
		shimmer.Rate = 9
		shimmer.Lifetime = NumberRange.new(0.8, 1.4)
		shimmer.Speed = NumberRange.new(1.0, 2.2)
		shimmer.SpreadAngle = Vector2.new(180, 180)
		shimmer.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.24 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		shimmer.Parent = body
	end
end

-- 5. MummyGobbler (Rare): ancient tomb sandstone wrapped in cream linen bandages with glowing neon-cyan eyes & glyphs peeking through
candyMeteorDecorators.MummyGobbler = function(model, body, r, withEffects)
	local tombStone = rgb(164, 146, 116)
	local tombDark = rgb(36, 32, 48)
	local bandageLight = rgb(246, 238, 218)
	local bandageWarm = rgb(222, 212, 186)
	local mysticCyan = rgb(62, 238, 255)

	buildChunkedShell(model, r, BLOCK, tombStone, bandageWarm, Vector3.new(1.22, 1.18, 1.2), function(chunk, idx, dir, cf, rad)
		local outerPos = dir * (1.02 * rad)
		local outerLook = CFrame.lookAt(outerPos, outerPos + dir)

		-- Criss-crossing cream linen bandage straps wrapping each chunk
		makePart(chunk, BLOCK, Vector3.new(1.06 * rad, 0.26 * rad, 0.22 * rad), outerLook * A(0, 0, 0.38 * (if idx % 2 == 0 then 1 else -1)), bandageLight, M.SmoothPlastic)
		makePart(chunk, BLOCK, Vector3.new(0.98 * rad, 0.24 * rad, 0.2 * rad), outerLook * A(0, 0, -0.44 * (if idx % 2 == 0 then 1 else -1)), bandageWarm, M.SmoothPlastic)

		-- Dark crevice slit with glowing neon-cyan mummy eyes / mystic glyph
		makePart(chunk, BLOCK, Vector3.new(0.56 * rad, 0.24 * rad, 0.18 * rad), outerLook * CFrame.new(0, 0.04 * rad, -0.04 * rad), tombDark, M.SmoothPlastic)
		for _, side in { -1, 1 } do
			local eye = makePart(
				chunk,
				BALL,
				Vector3.new(0.16 * rad, 0.16 * rad, 0.14 * rad),
				outerLook * CFrame.new(side * 0.15 * rad, 0.04 * rad, -0.12 * rad),
				mysticCyan,
				M.Neon
			)
			markPulseCrystal(eye)
		end
	end)

	-- Glowing cyan mystic ring at the base
	local baseRing = makePart(
		model,
		CYL,
		Vector3.new(0.1 * r, 3.0 * r, 3.0 * r),
		CFrame.new(0, -1.04 * r, 0) * A(0, 0, math.pi * 0.5),
		mysticCyan,
		M.Neon,
		0.48
	)
	baseRing.Name = "AquaBaseRing"
	baseRing.CanQuery = false
	baseRing.CanTouch = false
	baseRing.CastShadow = false
	markPulseCrystal(baseRing)

	if withEffects then
		addLight(body, mysticCyan, 13.5 * r, 1.45)
		local motes = Instance.new("ParticleEmitter")
		motes.Name = "MummyMysticMotes"
		motes.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(215, 252, 255)),
			ColorSequenceKeypoint.new(0.5, mysticCyan),
			ColorSequenceKeypoint.new(1, rgb(42, 168, 255)),
		})
		motes.LightEmission = 0.9
		motes.Rate = 12
		motes.Lifetime = NumberRange.new(1.0, 1.8)
		motes.Speed = NumberRange.new(1.3, 2.6)
		motes.EmissionDirection = Enum.NormalId.Top
		motes.SpreadAngle = Vector2.new(42, 42)
		motes.Acceleration = Vector3.new(0, 2.5, 0)
		motes.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.24 * r),
			NumberSequenceKeypoint.new(0.7, 0.3 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		motes.Parent = body
	end
end

-- 6. PharaohGobbler (Epic): royal lapis-blue & gold monolith boulder carved with glowing golden hieroglyphs
candyMeteorDecorators.PharaohGobbler = function(model, body, r, withEffects)
	local lapisBlue = rgb(36, 62, 152)
	local lapisDeep = rgb(24, 42, 112)
	local royalGold = rgb(255, 204, 46)
	local neonGold = rgb(255, 236, 92)
	local turquoiseGem = rgb(46, 232, 212)

	buildChunkedShell(model, r, BLOCK, lapisBlue, lapisDeep, Vector3.new(1.22, 1.18, 1.2), function(chunk, idx, dir, cf, rad)
		local pos = dir * (1.03 * rad)
		local look = CFrame.lookAt(pos, pos + dir)

		-- Golden Nemes border trim plate
		makePart(chunk, BLOCK, Vector3.new(0.82 * rad, 0.22 * rad, 0.24 * rad), look * CFrame.new(0, 0.34 * rad, 0), royalGold, M.SmoothPlastic, 0, 0.25)

		-- Glowing golden hieroglyphs (Ankh / sun-bar / eye-glyph segments) carved on the lapis face
		local glyphVert = makePart(chunk, BLOCK, Vector3.new(0.12 * rad, 0.62 * rad, 0.16 * rad), look * CFrame.new(0, -0.06 * rad, -0.06 * rad), neonGold, M.Neon)
		markPulseCrystal(glyphVert)
		local glyphCross = makePart(chunk, BLOCK, Vector3.new(0.46 * rad, 0.11 * rad, 0.16 * rad), look * CFrame.new(0, 0.04 * rad, -0.06 * rad), neonGold, M.Neon)
		markPulseCrystal(glyphCross)
		local glyphTop = makePart(
			chunk,
			BALL,
			Vector3.new(0.24 * rad, 0.24 * rad, 0.18 * rad),
			look * CFrame.new(0, 0.22 * rad, -0.07 * rad),
			if idx % 2 == 0 then turquoiseGem else neonGold,
			M.Neon
		)
		markPulseCrystal(glyphTop)

		-- Golden pyramid spike on chunk corner
		local spike = makeWedge(
			chunk,
			Vector3.new(0.28 * rad, 0.3 * rad, 0.68 * rad),
			cf * CFrame.new(0.24 * rad, 0.18 * rad, -0.44 * rad) * A(0.22, -0.35, 0.18),
			neonGold,
			M.Neon,
			0.05
		)
		markPulseCrystal(spike)
	end)

	if withEffects then
		addLight(body, neonGold, 15.5 * r, 1.6)
		addMinimalistAura(
			body,
			"PharaohHieroglyphSparks",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 252, 200)),
				ColorSequenceKeypoint.new(0.55, royalGold),
				ColorSequenceKeypoint.new(1, turquoiseGem),
			}),
			10,
			false
		)
	end
end

-- 7. SolarSphinx (Legendary): golden-fire sun-temple boulder with golden hieroglyphs, counter-rotating solar rings,
-- orbiting sun shards, and a golden-orange solar light pillar into the sky
candyMeteorDecorators.SolarSphinx = function(model, body, r, withEffects)
	local templeGold = rgb(252, 206, 86)
	local templeSand = rgb(238, 174, 62)
	local solarFire = rgb(255, 118, 28)
	local neonSun = rgb(255, 238, 96)

	buildChunkedShell(model, r, BLOCK, templeGold, templeSand, Vector3.new(1.22, 1.18, 1.2), function(chunk, idx, dir, cf, rad)
		local pos = dir * (1.04 * rad)
		local look = CFrame.lookAt(pos, pos + dir)

		-- Carved solar temple crest plate
		makePart(chunk, BLOCK, Vector3.new(0.68 * rad, 0.2 * rad, 0.64 * rad), look * A(math.pi * 0.5, 0.4, 0), solarFire, M.SmoothPlastic, 0, 0.22)

		-- Glowing golden sun-disc hieroglyph + fiery solar rays
		local sunDisc = makePart(chunk, BALL, Vector3.new(0.32 * rad, 0.32 * rad, 0.2 * rad), look * CFrame.new(0, 0, -0.1 * rad), neonSun, M.Neon)
		markPulseCrystal(sunDisc)
		local rayA = makePart(chunk, BLOCK, Vector3.new(0.12 * rad, 1.18 * rad, 0.14 * rad), cf * CFrame.new(0, 0, -0.56 * rad) * A(0, 0, 0.45 * (if idx % 2 == 0 then 1 else -1)), neonSun, M.Neon)
		markPulseCrystal(rayA)
		local rayB = makePart(chunk, BLOCK, Vector3.new(0.72 * rad, 0.11 * rad, 0.14 * rad), cf * CFrame.new(0, 0.08 * rad, -0.57 * rad) * A(0, 0, -0.35 * (if idx % 2 == 0 then 1 else -1)), solarFire, M.Neon)
		markPulseCrystal(rayB)
	end)

	-- Counter-rotating neon solar rings
	local ringsFolder = Instance.new("Folder")
	ringsFolder.Name = "OrbitRings"
	ringsFolder.Parent = model
	makeRingModel(ringsFolder, "Ring_1", 1.65 * r, 0.085 * r, 12, 22, -14, 1.25, neonSun, 0.05)
	makeRingModel(ringsFolder, "Ring_2", 1.92 * r, 0.075 * r, 12, -20, 18, -0.9, solarFire, 0.1)

	-- 4 orbiting fiery golden sun shards
	local orbitFolder = Instance.new("Folder")
	orbitFolder.Name = "OrbitShards"
	orbitFolder.Parent = model

	for i = 1, 4 do
		local baseAngle = (i - 1) * (math.pi * 2 / 4)
		local orbitRadius = (1.8 + (i % 2) * 0.32) * r
		local orbitHeight = (0.16 + ((i % 3) - 1) * 0.3) * r
		local shard = makePart(
			orbitFolder,
			BLOCK,
			Vector3.new(0.26 * r, 0.46 * r, 0.26 * r),
			CFrame.new(math.cos(baseAngle) * orbitRadius, orbitHeight, math.sin(baseAngle) * orbitRadius) * A(0.4, baseAngle, 0.3),
			if i % 2 == 1 then neonSun else solarFire,
			M.Neon
		)
		shard.Name = "OrbitShard_" .. tostring(i)
		shard.CanQuery = false
		shard.CanTouch = false
		shard:SetAttribute("OrbitRadius", orbitRadius)
		shard:SetAttribute("OrbitSpeed", 1.3 + i * 0.15)
		shard:SetAttribute("OrbitAngle", baseAngle)
		shard:SetAttribute("OrbitHeight", orbitHeight)
		shard:SetAttribute("OrbitBob", 0.24 * r)
		markPulseCrystal(shard)
	end

	if withEffects then
		addLight(body, rgb(255, 200, 52), 20 * r, 1.85)
		addMinimalistAura(
			body,
			"SolarSphinxAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 255, 220)),
				ColorSequenceKeypoint.new(0.45, neonSun),
				ColorSequenceKeypoint.new(1, solarFire),
			}),
			12,
			false
		)
	end
end

-- 8. NebulaGobbler (MYTHIC in Zone 2): deep galactic purple boulder (#5B17B8) with pulsing neon-purple cracks (#A83BFF / #D46BFF),
-- counter-rotating cosmic planetary rings, orbiting crystal moons, PointLight & floating stardust!
candyMeteorDecorators.NebulaGobbler = function(model, body, r, withEffects)
	local cosmicDark = rgb(52, 16, 108)
	local cosmicMid = Color3.fromHex("#5B17B8")
	local cosmicBright = Color3.fromHex("#A83BFF")
	local cosmicNeon = Color3.fromHex("#D46BFF")
	local pinkNeon = Color3.fromHex("#D95CFF")
	local cyanStar = rgb(96, 245, 255)

	buildChunkedShell(model, r, BLOCK, cosmicDark, cosmicMid, Vector3.new(1.24, 1.2, 1.22), function(chunk, idx, dir, cf, rad)
		-- Angular galactic obsidian-violet rock slab
		makeWedge(
			chunk,
			Vector3.new(0.68 * rad, 0.64 * rad, 0.68 * rad),
			cf * CFrame.new(0.2 * rad, 0.14 * rad, -0.38 * rad) * A(0.28, -0.35, 0.3),
			cosmicDark,
			M.SmoothPlastic
		)

		-- Pulsing neon-purple & magenta cosmic cracks across each chunk
		local crackA = makePart(
			chunk,
			BLOCK,
			Vector3.new(0.14 * rad, 1.26 * rad, 0.16 * rad),
			cf * CFrame.new(0, 0, -0.56 * rad) * A(0, 0, 0.52 * (if idx % 2 == 0 then 1 else -1)),
			cosmicNeon,
			M.Neon
		)
		markPulseCrystal(crackA)

		local crackB = makePart(
			chunk,
			BLOCK,
			Vector3.new(0.68 * rad, 0.12 * rad, 0.16 * rad),
			cf * CFrame.new(0.08 * rad, 0.16 * rad, -0.57 * rad) * A(0, 0, -0.38 * (if idx % 2 == 0 then 1 else -1)),
			pinkNeon,
			M.Neon
		)
		markPulseCrystal(crackB)

		-- Glowing cosmic crystal spire bursting out of the crack
		local pos = dir * (1.02 * rad)
		local look = CFrame.lookAt(pos, pos + dir)
		local spireCol = if idx % 3 == 0 then cyanStar elseif idx % 2 == 0 then cosmicNeon else cosmicBright
		local spire = makeWedge(chunk, Vector3.new(0.32 * rad, 0.34 * rad, 0.88 * rad), look * CFrame.new(0, 0, -0.24 * rad), spireCol, M.Neon, 0.04)
		markPulseCrystal(spire)
	end)

	-- TWO tilted counter-rotating neon purple/magenta cosmic planetary rings around the meteor
	local ringsFolder = Instance.new("Folder")
	ringsFolder.Name = "OrbitRings"
	ringsFolder.Parent = model
	makeRingModel(ringsFolder, "Ring_1", 1.72 * r, 0.095 * r, 12, 24, -16, 1.45, cosmicNeon, 0.04)
	makeRingModel(ringsFolder, "Ring_2", 2.04 * r, 0.085 * r, 12, -22, 20, -1.05, cyanStar, 0.08)

	-- 5 orbiting crystal moon shards around the Cosmic meteor
	local orbitFolder = Instance.new("Folder")
	orbitFolder.Name = "OrbitShards"
	orbitFolder.Parent = model

	local shardColors = { cosmicNeon, cyanStar, pinkNeon, rgb(255, 255, 255), cosmicBright }
	for i = 1, 5 do
		local baseAngle = (i - 1) * (math.pi * 2 / 5)
		local orbitRadius = (1.86 + (i % 2) * 0.36) * r
		local orbitHeight = (0.18 + ((i % 3) - 1) * 0.34) * r
		local shard = makePart(
			orbitFolder,
			BLOCK,
			Vector3.new(0.26 * r, 0.48 * r, 0.26 * r),
			CFrame.new(math.cos(baseAngle) * orbitRadius, orbitHeight, math.sin(baseAngle) * orbitRadius) * A(0.45, baseAngle, 0.35),
			shardColors[i],
			M.Neon
		)
		shard.Name = "OrbitShard_" .. tostring(i)
		shard.CanQuery = false
		shard.CanTouch = false
		shard:SetAttribute("OrbitRadius", orbitRadius)
		shard:SetAttribute("OrbitSpeed", 1.45 + i * 0.16)
		shard:SetAttribute("OrbitAngle", baseAngle)
		shard:SetAttribute("OrbitHeight", orbitHeight)
		shard:SetAttribute("OrbitBob", 0.28 * r)
		markPulseCrystal(shard)
	end

	if withEffects then
		addLight(body, cosmicNeon, 22 * r, 2.0)
		addMinimalistAura(
			body,
			"CosmicStardustAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 255, 255)),
				ColorSequenceKeypoint.new(0.35, cyanStar),
				ColorSequenceKeypoint.new(0.7, cosmicNeon),
				ColorSequenceKeypoint.new(1, cosmicBright),
			}),
			14,
			false
		)
	end
end

-- ============================================================================
-- HIGH-TIER RARE METEOR DECORATORS FOR ZONES 3..5 (Cosmic, Secret, Eternal)
-- ============================================================================

-- FrostEmperor (Zone 3 COSMIC): royal cosmic-indigo & frost crystal geode with counter-rotating rings & orbiting frost stars
candyMeteorDecorators.FrostEmperor = function(model, body, r, withEffects)
	local frostIndigo = rgb(58, 18, 146)
	local frostDeep = rgb(36, 12, 96)
	local cosmicViolet = rgb(168, 86, 255)
	local royalGold = rgb(255, 218, 68)
	local iceCyan = rgb(92, 244, 255)

	buildChunkedShell(model, r, BLOCK, frostIndigo, frostDeep, Vector3.new(1.24, 1.2, 1.22), function(chunk, idx, dir, cf, rad)
		makeWedge(
			chunk,
			Vector3.new(0.68 * rad, 0.62 * rad, 0.68 * rad),
			cf * CFrame.new(0.18 * rad, 0.14 * rad, -0.38 * rad) * A(0.26, -0.34, 0.28),
			frostDeep,
			M.SmoothPlastic
		)
		local crack = makePart(
			chunk,
			BLOCK,
			Vector3.new(0.14 * rad, 1.24 * rad, 0.16 * rad),
			cf * CFrame.new(0, 0, -0.56 * rad) * A(0, 0, 0.48 * (if idx % 2 == 0 then 1 else -1)),
			cosmicViolet,
			M.Neon
		)
		markPulseCrystal(crack)

		local pos = dir * (1.02 * rad)
		local look = CFrame.lookAt(pos, pos + dir)
		local spireCol = if idx % 2 == 0 then iceCyan else royalGold
		local spire = makeWedge(chunk, Vector3.new(0.32 * rad, 0.36 * rad, 0.92 * rad), look * CFrame.new(0, 0, -0.24 * rad), spireCol, M.Neon, 0.04)
		markPulseCrystal(spire)
	end)

	local ringsFolder = Instance.new("Folder")
	ringsFolder.Name = "OrbitRings"
	ringsFolder.Parent = model
	makeRingModel(ringsFolder, "Ring_1", 1.74 * r, 0.095 * r, 12, 24, -16, 1.45, cosmicViolet, 0.04)
	makeRingModel(ringsFolder, "Ring_2", 2.06 * r, 0.085 * r, 12, -22, 18, -1.08, royalGold, 0.06)

	local orbitFolder = Instance.new("Folder")
	orbitFolder.Name = "OrbitShards"
	orbitFolder.Parent = model
	local shardCols = { royalGold, iceCyan, cosmicViolet, rgb(255, 255, 255), royalGold }
	for i = 1, 5 do
		local baseAngle = (i - 1) * (math.pi * 2 / 5)
		local orbitRadius = (1.88 + (i % 2) * 0.36) * r
		local orbitHeight = (0.18 + ((i % 3) - 1) * 0.34) * r
		local shard = makePart(
			orbitFolder,
			BLOCK,
			Vector3.new(0.28 * r, 0.48 * r, 0.28 * r),
			CFrame.new(math.cos(baseAngle) * orbitRadius, orbitHeight, math.sin(baseAngle) * orbitRadius) * A(0.45, baseAngle, 0.35),
			shardCols[i],
			M.Neon
		)
		shard.Name = "OrbitShard_" .. tostring(i)
		shard.CanQuery = false
		shard.CanTouch = false
		shard:SetAttribute("OrbitRadius", orbitRadius)
		shard:SetAttribute("OrbitSpeed", 1.48 + i * 0.15)
		shard:SetAttribute("OrbitAngle", baseAngle)
		shard:SetAttribute("OrbitHeight", orbitHeight)
		shard:SetAttribute("OrbitBob", 0.28 * r)
		markPulseCrystal(shard)
	end

	if withEffects then
		addLight(body, cosmicViolet, 24 * r, 2.2)
		addMinimalistAura(
			body,
			"FrostEmperorAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 255, 255)),
				ColorSequenceKeypoint.new(0.4, royalGold),
				ColorSequenceKeypoint.new(1, cosmicViolet),
			}),
			14,
			true
		)
	end
end

-- VolcanoDragon (Zone 4 SECRET): obsidian & blinding pure white-gold volcanic monolith with dual radiant rings & orbiting embers
candyMeteorDecorators.VolcanoDragon = function(model, body, r, withEffects)
	local obsidianDark = rgb(32, 24, 42)
	local obsidianDeep = rgb(22, 16, 30)
	local pureWhite = rgb(255, 255, 255)
	local radiantGold = rgb(255, 234, 128)
	local lavaOrange = rgb(255, 118, 36)

	buildChunkedShell(model, r, BLOCK, obsidianDark, obsidianDeep, Vector3.new(1.26, 1.22, 1.24), function(chunk, idx, dir, cf, rad)
		makeWedge(
			chunk,
			Vector3.new(0.7 * rad, 0.66 * rad, 0.7 * rad),
			cf * CFrame.new(0.2 * rad, 0.16 * rad, -0.38 * rad) * A(0.28, -0.35, 0.3),
			obsidianDeep,
			M.SmoothPlastic
		)
		local crackA = makePart(
			chunk,
			BLOCK,
			Vector3.new(0.16 * rad, 1.28 * rad, 0.18 * rad),
			cf * CFrame.new(0, 0, -0.56 * rad) * A(0, 0, 0.5 * (if idx % 2 == 0 then 1 else -1)),
			pureWhite,
			M.Neon
		)
		markPulseCrystal(crackA)
		local crackB = makePart(
			chunk,
			BLOCK,
			Vector3.new(0.72 * rad, 0.14 * rad, 0.18 * rad),
			cf * CFrame.new(0.08 * rad, 0.16 * rad, -0.57 * rad) * A(0, 0, -0.38 * (if idx % 2 == 0 then 1 else -1)),
			radiantGold,
			M.Neon
		)
		markPulseCrystal(crackB)

		local pos = dir * (1.04 * rad)
		local look = CFrame.lookAt(pos, pos + dir)
		local hornCol = if idx % 2 == 0 then pureWhite else radiantGold
		local horn = makeWedge(chunk, Vector3.new(0.34 * rad, 0.38 * rad, 0.98 * rad), look * CFrame.new(0, 0, -0.26 * rad), hornCol, M.Neon, 0.02)
		markPulseCrystal(horn)
	end)

	local ringsFolder = Instance.new("Folder")
	ringsFolder.Name = "OrbitRings"
	ringsFolder.Parent = model
	makeRingModel(ringsFolder, "Ring_1", 1.78 * r, 0.1 * r, 12, 25, -18, 1.6, pureWhite, 0.02)
	makeRingModel(ringsFolder, "Ring_2", 2.12 * r, 0.09 * r, 12, -24, 20, -1.2, radiantGold, 0.05)

	local orbitFolder = Instance.new("Folder")
	orbitFolder.Name = "OrbitShards"
	orbitFolder.Parent = model
	local shardCols = { pureWhite, radiantGold, lavaOrange, pureWhite, radiantGold, lavaOrange }
	for i = 1, 6 do
		local baseAngle = (i - 1) * (math.pi * 2 / 6)
		local orbitRadius = (1.92 + (i % 2) * 0.38) * r
		local orbitHeight = (0.2 + ((i % 3) - 1) * 0.36) * r
		local shard = makePart(
			orbitFolder,
			BLOCK,
			Vector3.new(0.28 * r, 0.52 * r, 0.28 * r),
			CFrame.new(math.cos(baseAngle) * orbitRadius, orbitHeight, math.sin(baseAngle) * orbitRadius) * A(0.45, baseAngle, 0.35),
			shardCols[i],
			M.Neon
		)
		shard.Name = "OrbitShard_" .. tostring(i)
		shard.CanQuery = false
		shard.CanTouch = false
		shard:SetAttribute("OrbitRadius", orbitRadius)
		shard:SetAttribute("OrbitSpeed", 1.55 + i * 0.15)
		shard:SetAttribute("OrbitAngle", baseAngle)
		shard:SetAttribute("OrbitHeight", orbitHeight)
		shard:SetAttribute("OrbitBob", 0.3 * r)
		markPulseCrystal(shard)
	end

	if withEffects then
		addLight(body, pureWhite, 26 * r, 2.45)
		addMinimalistAura(
			body,
			"SecretVolcanoMeteorAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, pureWhite),
				ColorSequenceKeypoint.new(0.45, radiantGold),
				ColorSequenceKeypoint.new(1, lavaOrange),
			}),
			14,
			true
		)
	end
end

-- GalaxyGolem (Zone 5 COSMIC): dark cosmic stone with neon purple-cyan crystal spires & dual planetary rings
candyMeteorDecorators.GalaxyGolem = function(model, body, r, withEffects)
	candyMeteorDecorators.NebulaGobbler(model, body, r, withEffects)
end

-- SupernovaPhoenix (Zone 5 SECRET): blinding white-gold supernova boulder with radiant solar rings & orbiting star shards
candyMeteorDecorators.SupernovaPhoenix = function(model, body, r, withEffects)
	local starWhite = rgb(252, 252, 255)
	local starCream = rgb(245, 236, 210)
	local radiantGold = rgb(255, 224, 82)
	local solarCyan = rgb(142, 248, 255)

	buildChunkedShell(model, r, BLOCK, starWhite, starCream, Vector3.new(1.26, 1.22, 1.24), function(chunk, idx, dir, cf, rad)
		makeWedge(
			chunk,
			Vector3.new(0.7 * rad, 0.64 * rad, 0.7 * rad),
			cf * CFrame.new(0.2 * rad, 0.15 * rad, -0.38 * rad) * A(0.28, -0.35, 0.3),
			radiantGold,
			M.SmoothPlastic
		)
		local crack = makePart(
			chunk,
			BLOCK,
			Vector3.new(0.16 * rad, 1.28 * rad, 0.18 * rad),
			cf * CFrame.new(0, 0, -0.56 * rad) * A(0, 0, 0.5 * (if idx % 2 == 0 then 1 else -1)),
			starWhite,
			M.Neon
		)
		markPulseCrystal(crack)

		local pos = dir * (1.04 * rad)
		local look = CFrame.lookAt(pos, pos + dir)
		local spireCol = if idx % 2 == 0 then starWhite else radiantGold
		local spire = makeWedge(chunk, Vector3.new(0.34 * rad, 0.38 * rad, 0.96 * rad), look * CFrame.new(0, 0, -0.26 * rad), spireCol, M.Neon, 0.02)
		markPulseCrystal(spire)
	end)

	local ringsFolder = Instance.new("Folder")
	ringsFolder.Name = "OrbitRings"
	ringsFolder.Parent = model
	makeRingModel(ringsFolder, "Ring_1", 1.78 * r, 0.1 * r, 12, 25, -18, 1.65, starWhite, 0.02)
	makeRingModel(ringsFolder, "Ring_2", 2.12 * r, 0.09 * r, 12, -24, 20, -1.25, radiantGold, 0.04)

	local orbitFolder = Instance.new("Folder")
	orbitFolder.Name = "OrbitShards"
	orbitFolder.Parent = model
	local shardCols = { starWhite, radiantGold, solarCyan, starWhite, radiantGold, solarCyan }
	for i = 1, 6 do
		local baseAngle = (i - 1) * (math.pi * 2 / 6)
		local orbitRadius = (1.92 + (i % 2) * 0.38) * r
		local orbitHeight = (0.2 + ((i % 3) - 1) * 0.36) * r
		local shard = makePart(
			orbitFolder,
			BLOCK,
			Vector3.new(0.28 * r, 0.52 * r, 0.28 * r),
			CFrame.new(math.cos(baseAngle) * orbitRadius, orbitHeight, math.sin(baseAngle) * orbitRadius) * A(0.45, baseAngle, 0.35),
			shardCols[i],
			M.Neon
		)
		shard.Name = "OrbitShard_" .. tostring(i)
		shard.CanQuery = false
		shard.CanTouch = false
		shard:SetAttribute("OrbitRadius", orbitRadius)
		shard:SetAttribute("OrbitSpeed", 1.6 + i * 0.15)
		shard:SetAttribute("OrbitAngle", baseAngle)
		shard:SetAttribute("OrbitHeight", orbitHeight)
		shard:SetAttribute("OrbitBob", 0.3 * r)
		markPulseCrystal(shard)
	end

	if withEffects then
		addLight(body, starWhite, 26 * r, 2.5)
		addMinimalistAura(
			body,
			"SupernovaPhoenixAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, starWhite),
				ColorSequenceKeypoint.new(0.5, radiantGold),
				ColorSequenceKeypoint.new(1, solarCyan),
			}),
			14,
			true
		)
	end
end

-- CelestialDragon (Zone 5 ETERNAL): supreme celestial turquoise-white-violet dragon crystal monolith with counter-rotating rings & 6 orbiting stars!
candyMeteorDecorators.CelestialDragon = function(model, body, r, withEffects)
	local eternalTurquoise = rgb(78, 255, 232)
	local eternalMint = rgb(162, 255, 246)
	local pureWhite = rgb(255, 255, 255)
	local cosmicViolet = rgb(156, 56, 255)
	local cosmicMagenta = rgb(228, 86, 255)
	local celestialDeep = rgb(42, 28, 96)

	buildChunkedShell(model, r, BLOCK, celestialDeep, cosmicViolet, Vector3.new(1.28, 1.24, 1.26), function(chunk, idx, dir, cf, rad)
		makeWedge(
			chunk,
			Vector3.new(0.72 * rad, 0.68 * rad, 0.72 * rad),
			cf * CFrame.new(0.22 * rad, 0.16 * rad, -0.4 * rad) * A(0.28, -0.35, 0.3),
			celestialDeep,
			M.SmoothPlastic
		)
		local crackA = makePart(
			chunk,
			BLOCK,
			Vector3.new(0.16 * rad, 1.32 * rad, 0.18 * rad),
			cf * CFrame.new(0, 0, -0.57 * rad) * A(0, 0, 0.52 * (if idx % 2 == 0 then 1 else -1)),
			eternalTurquoise,
			M.Neon
		)
		markPulseCrystal(crackA)

		local crackB = makePart(
			chunk,
			BLOCK,
			Vector3.new(0.76 * rad, 0.15 * rad, 0.18 * rad),
			cf * CFrame.new(0.08 * rad, 0.16 * rad, -0.58 * rad) * A(0, 0, -0.4 * (if idx % 2 == 0 then 1 else -1)),
			pureWhite,
			M.Neon
		)
		markPulseCrystal(crackB)

		local pos = dir * (1.06 * rad)
		local look = CFrame.lookAt(pos, pos + dir)
		local hornCol = if idx % 3 == 0 then pureWhite elseif idx % 2 == 0 then eternalTurquoise else cosmicMagenta
		local horn = makeWedge(chunk, Vector3.new(0.36 * rad, 0.42 * rad, 1.08 * rad), look * CFrame.new(0, 0, -0.28 * rad), hornCol, M.Neon, 0.02)
		markPulseCrystal(horn)
	end)

	local ringsFolder = Instance.new("Folder")
	ringsFolder.Name = "OrbitRings"
	ringsFolder.Parent = model
	makeRingModel(ringsFolder, "Ring_1", 1.84 * r, 0.11 * r, 12, 26, -18, 1.75, eternalTurquoise, 0.02)
	makeRingModel(ringsFolder, "Ring_2", 2.2 * r, 0.095 * r, 12, -24, 22, -1.35, cosmicMagenta, 0.04)

	local orbitFolder = Instance.new("Folder")
	orbitFolder.Name = "OrbitShards"
	orbitFolder.Parent = model
	local shardCols = { eternalTurquoise, pureWhite, cosmicMagenta, eternalMint, pureWhite, cosmicViolet }
	for i = 1, 6 do
		local baseAngle = (i - 1) * (math.pi * 2 / 6)
		local orbitRadius = (1.96 + (i % 2) * 0.4) * r
		local orbitHeight = (0.22 + ((i % 3) - 1) * 0.38) * r
		local shard = makePart(
			orbitFolder,
			BLOCK,
			Vector3.new(0.3 * r, 0.56 * r, 0.3 * r),
			CFrame.new(math.cos(baseAngle) * orbitRadius, orbitHeight, math.sin(baseAngle) * orbitRadius) * A(0.48, baseAngle, 0.38),
			shardCols[i],
			M.Neon
		)
		shard.Name = "OrbitShard_" .. tostring(i)
		shard.CanQuery = false
		shard.CanTouch = false
		shard:SetAttribute("OrbitRadius", orbitRadius)
		shard:SetAttribute("OrbitSpeed", 1.7 + i * 0.16)
		shard:SetAttribute("OrbitAngle", baseAngle)
		shard:SetAttribute("OrbitHeight", orbitHeight)
		shard:SetAttribute("OrbitBob", 0.32 * r)
		markPulseCrystal(shard)
	end

	if withEffects then
		addLight(body, eternalTurquoise, 28 * r, 2.75)
		addMinimalistAura(
			body,
			"EternalCelestialMeteorAura",
			ColorSequence.new({
				ColorSequenceKeypoint.new(0, eternalTurquoise),
				ColorSequenceKeypoint.new(0.35, pureWhite),
				ColorSequenceKeypoint.new(0.7, cosmicMagenta),
				ColorSequenceKeypoint.new(1, cosmicViolet),
			}),
			14,
			true
		)
	end
end

-- ============================================================================
-- LEGACY BUILDERS FOR ZONES 2..5 (Desert, Frost, Volcano, Void)
-- ============================================================================

local function sphereDirs(n: number): { Vector3 }
	local dirs = {}
	for i = 0, n - 1 do
		local y = 1 - (i / (n - 1)) * 1.7
		local radius = math.sqrt(math.max(1 - y * y, 0))
		local theta = i * 2.39996
		table.insert(dirs, Vector3.new(math.cos(theta) * radius, y, math.sin(theta) * radius))
	end
	return dirs
end

local legacyBuilders: { [string]: (Model, number, MeteorConfig.Meteor) -> Part } = {}

legacyBuilders.Boulder = function(model, r, cfg)
	local body = makePart(model, BLOCK, Vector3.new(2 * r, 1.6 * r, 1.8 * r), A(0, 0.4, 0), cfg.Color, cfg.Material)
	makePart(model, BLOCK, Vector3.new(1.2 * r, 1 * r, 1.1 * r), CFrame.new(0.9 * r, -0.35 * r, 0.5 * r) * A(0.3, 0.8, 0.2), cfg.Color:Lerp(Color3.new(1, 1, 1), 0.12), cfg.Material)
	makePart(model, BLOCK, Vector3.new(1 * r, 0.9 * r, 1 * r), CFrame.new(-0.8 * r, -0.4 * r, -0.6 * r) * A(0.1, 0.3, 0.4), cfg.Color:Lerp(Color3.new(0, 0, 0), 0.15), cfg.Material)
	for _, o in { Vector3.new(0.3, 0.8, 0.2), Vector3.new(-0.4, 0.7, -0.3), Vector3.new(0.5, 0.6, -0.5) } do
		makePart(model, BLOCK, Vector3.one * 0.32 * r, CFrame.new(o * r) * A(o.X, o.Z, 0.5), cfg.AccentColor, M.SmoothPlastic)
	end
	return body
end

legacyBuilders.Spiky = function(model, r, cfg)
	local body = makePart(model, BALL, Vector3.one * 1.8 * r, CFrame.new(), cfg.Color, cfg.Material)
	for _, dir in sphereDirs(11) do
		local pos = dir * 1.25 * r
		makePart(model, BLOCK, Vector3.new(0.34 * r, 0.34 * r, 1.2 * r), CFrame.lookAt(pos, pos + dir), cfg.AccentColor, M.SmoothPlastic)
	end
	return body
end

legacyBuilders.Crystal = function(model, r, cfg)
	local body = makePart(model, BALL, Vector3.one * 1.5 * r, CFrame.new(), cfg.Color, cfg.Material)
	local function crystal(dir: Vector3, length: number)
		local pos = dir.Unit * (0.55 * r + length * r / 2)
		makePart(model, BLOCK, Vector3.new(0.55 * r, 0.55 * r, length * r), CFrame.lookAt(pos, pos + dir), cfg.AccentColor, M.Neon, 0.1)
	end
	crystal(Vector3.new(0, 1, 0), 2)
	for k = 0, 4 do
		local a = k * math.pi * 2 / 5
		crystal(Vector3.new(math.cos(a) * 0.8, 0.9, math.sin(a) * 0.8), 1.5 + (k % 2) * 0.4)
	end
	return body
end

legacyBuilders.Veined = function(model, r, cfg)
	local rot = A(0, 0.5, 0)
	local body = makePart(model, BLOCK, Vector3.one * 2 * r, rot, cfg.Color, cfg.Material)
	local c = cfg.AccentColor
	makePart(model, BLOCK, Vector3.new(1.7 * r, 0.12 * r, 0.3 * r), rot * CFrame.new(0, 1.0 * r, 0) * A(0, 0.3, 0), c, M.Neon)
	makePart(model, BLOCK, Vector3.new(0.3 * r, 0.12 * r, 1.2 * r), rot * CFrame.new(0.4 * r, 1.0 * r, 0.2 * r) * A(0, -0.4, 0), c, M.Neon)
	makePart(model, BLOCK, Vector3.new(0.12 * r, 1.7 * r, 0.3 * r), rot * CFrame.new(1.0 * r, 0, 0) * A(0.4, 0, 0), c, M.Neon)
	makePart(model, BLOCK, Vector3.new(1.6 * r, 0.3 * r, 0.12 * r), rot * CFrame.new(0, 0.1 * r, 1.0 * r) * A(0, 0, 0.5), c, M.Neon)
	makePart(model, BLOCK, Vector3.new(0.12 * r, 1.3 * r, 0.3 * r), rot * CFrame.new(-1.0 * r, -0.2 * r, 0) * A(-0.5, 0, 0), c, M.Neon)
	return body
end

legacyBuilders.Ringed = function(model, r, cfg)
	local body = makePart(model, BALL, Vector3.one * 1.8 * r, CFrame.new(), cfg.Color, cfg.Material)
	makePart(model, CYL, Vector3.new(0.18 * r, 3.8 * r, 3.8 * r), A(0.35, 0, 0) * A(0, 0, math.pi / 2), cfg.AccentColor, M.Neon, 0.25)
	return body
end

legacyBuilders.Cluster = function(model, r, cfg)
	local body = makePart(model, BALL, Vector3.one * 1.6 * r, CFrame.new(), cfg.Color, cfg.Material)
	local blobs = {
		{ Vector3.new(1.0, -0.2, 0.3), 1.0 },
		{ Vector3.new(-0.9, -0.3, 0.5), 0.9 },
		{ Vector3.new(0.1, -0.3, -1.0), 1.1 },
		{ Vector3.new(0.2, 0.9, 0.2), 0.8 },
	}
	for i, b in blobs do
		local alt = i % 2 == 0
		makePart(
			model,
			BALL,
			Vector3.one * b[2] * r,
			CFrame.new(b[1] * r),
			if alt then cfg.AccentColor else cfg.Color:Lerp(Color3.new(1, 1, 1), 0.1),
			if alt then M.Neon else cfg.Material
		)
	end
	return body
end

-- ============================================================================
-- PUBLIC API
-- ============================================================================

-- Builds ONLY the dedicated Core model (delegates to shared CoreVisuals so server & client ViewportFrames match 1:1).
function MeteorVisuals.BuildCore(zone: number, id: number, scale: number, withEffects: boolean): Model?
	return CoreVisuals.BuildCore(zone, id, scale, withEffects)
end

-- Builds a full meteor model (for Zone 1: Core + 6 breaking ShellChunks; for Zones 2..5: ShapeStyle builder).
function MeteorVisuals.Build(zone: number, id: number, scale: number, withEffects: boolean): Model?
	local cfg = MeteorConfig.Get(zone, id)
	if not cfg then
		return nil
	end

	local model = Instance.new("Model")
	model.Name = "Meteor"
	local r = BASE_RADIUS * scale

	local visualKey = cfg.VisualKey
	local candyBuilder = if visualKey then candyMeteorDecorators[visualKey] else nil

	if candyBuilder then
		-- Invisible center anchor / collision body so prompts, healthbar, and DistanceTo stay rock-solid as chunks break off
		local body = makePart(model, BALL, Vector3.one * (2.25 * r), CFrame.new(), cfg.Color, M.SmoothPlastic, 1)
		body.Name = "Body"
		body.CanCollide = true
		body.CastShadow = false
		model.PrimaryPart = body

		-- Layer 1: Dedicated Core nested cleanly inside the center
		local core = MeteorVisuals.BuildCore(zone, id, scale * 0.62, withEffects)
		if core then
			core.Parent = model
		end

		-- Layer 2: 6 interlocking ShellChunks + unique candy details
		candyBuilder(model, body, r, withEffects)
		return model
	end

	-- Standard Zone 3..5 meteor
	local body = (legacyBuilders[cfg.ShapeStyle] or legacyBuilders.Boulder)(model, r, cfg)
	body.CanCollide = true
	body.Name = "Body"
	model.PrimaryPart = body

	-- Also nest the dedicated Core inside standard meteors so inner glow and 0-HP break reveal work identically
	local core = MeteorVisuals.BuildCore(zone, id, scale * 0.62, withEffects)
	if core then
		core.Parent = model
	end

	if withEffects and cfg.HasParticles then
		addLight(body, cfg.AccentColor, 10 * scale, 1.2)
		addMinimalistAura(body, "Sparkle", ColorSequence.new(cfg.AccentColor), 8, false)
	end
	return model
end

return MeteorVisuals
