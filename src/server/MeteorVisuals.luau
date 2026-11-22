--!strict
-- Builds the 3D models of meteors and their dedicated Cores (reused when carried overhead).
-- Zone 1 (Meadow) uses 8 handcrafted two-layer candy models:
--   Layer 1: Core (hidden inside center, revealed as shell breaks, picked up overhead on break)
--   Layer 2: ShellChunks (6 interlocking chunks with details that break off at 80/60/40/20% HP)
-- Zones 2..5 continue using the procedural ShapeStyle builders cleanly.
-- ZERO external rbxassetid:// assets — SmoothPlastic, Neon, PointLight, ParticleEmitter, and primitives only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))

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

local function addLight(parent: Instance, color: Color3, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Parent = parent
end

-- ============================================================================
-- DEDICATED ZONE 1 CORE BUILDERS (used both inside the meteor & carried overhead)
-- ============================================================================

local coreBuilders: { [string]: (Model, number, boolean) -> BasePart } = {}

-- 1. MossStone Core: smooth light-grey glossy pebble/ball with gentle matte sheen
coreBuilders.MossStone = function(coreModel, r, _withEffects)
	local main = makePart(coreModel, BALL, Vector3.one * (1.24 * r), CFrame.new(), rgb(214, 220, 230), M.SmoothPlastic, 0, 0.14)
	-- Soft lighter cap sheen
	makePart(coreModel, BALL, Vector3.new(0.72 * r, 0.36 * r, 0.72 * r), CFrame.new(0, 0.44 * r, 0), rgb(236, 240, 246), M.SmoothPlastic, 0.15, 0.1)
	return main
end

-- 2. RootClod Core: warm brown-amber rounded pebble
coreBuilders.RootClod = function(coreModel, r, _withEffects)
	local main = makePart(coreModel, BALL, Vector3.new(1.26 * r, 1.08 * r, 1.18 * r), A(0.12, 0.3, 0.08), rgb(196, 132, 62), M.SmoothPlastic, 0, 0.1)
	makePart(coreModel, BALL, Vector3.new(0.82 * r, 0.64 * r, 0.82 * r), CFrame.new(0.24 * r, 0.2 * r, 0.16 * r), rgb(228, 168, 86), M.SmoothPlastic, 0.08, 0.12)
	return main
end

-- 3. BarkCore Core: bright-green smooth acorn / forest bud
coreBuilders.BarkCore = function(coreModel, r, _withEffects)
	local main = makePart(coreModel, BALL, Vector3.new(1.06 * r, 1.24 * r, 1.06 * r), CFrame.new(0, -0.06 * r, 0), rgb(114, 236, 98), M.SmoothPlastic, 0, 0.1)
	-- Acorn cap + little stem on top
	makePart(coreModel, BALL, Vector3.new(1.14 * r, 0.54 * r, 1.14 * r), CFrame.new(0, 0.42 * r, 0), rgb(132, 86, 52), M.SmoothPlastic)
	makePart(coreModel, BLOCK, Vector3.new(0.18 * r, 0.34 * r, 0.18 * r), CFrame.new(0, 0.74 * r, 0) * A(0.15, 0.2, 0.1), rgb(104, 66, 38), M.SmoothPlastic)
	return main
end

-- 4. BloomRock Core: glowing lime crystal (Neon + faceted blocks)
coreBuilders.BloomRock = function(coreModel, r, withEffects)
	local main = makePart(coreModel, BLOCK, Vector3.new(0.84 * r, 1.26 * r, 0.84 * r), A(0.35, 0.6, 0.25), rgb(148, 255, 76), M.Neon)
	makePart(coreModel, BLOCK, Vector3.new(0.76 * r, 1.02 * r, 0.76 * r), A(-0.4, 1.2, 0.55), rgb(186, 255, 118), M.Neon, 0.1)
	makePart(coreModel, BLOCK, Vector3.new(0.56 * r, 0.78 * r, 0.56 * r), CFrame.new(0.24 * r, 0.18 * r, -0.18 * r) * A(0.5, 0.2, -0.6), rgb(110, 240, 68), M.SmoothPlastic)
	if withEffects then
		addLight(main, rgb(148, 255, 82), 8 * r, 1.1)
	end
	return main
end

-- 5. HoneyRock Core: golden-orange translucent honey cube with warm inner glow
coreBuilders.HoneyRock = function(coreModel, r, withEffects)
	local main = makePart(coreModel, BLOCK, Vector3.one * (1.16 * r), A(0.22, 0.55, 0.18), rgb(255, 178, 36), M.SmoothPlastic, 0.26, 0.12)
	-- Glowing honey heart inside the cube
	makePart(coreModel, BLOCK, Vector3.one * (0.68 * r), A(0.22, 0.55, 0.18), rgb(255, 222, 78), M.Neon, 0.05)
	if withEffects then
		addLight(main, rgb(255, 195, 55), 8.5 * r, 1.15)
	end
	return main
end

-- 6. AquaCrystal Core: neon sky-blue crystal polyhedron with soft blue PointLight
coreBuilders.AquaCrystal = function(coreModel, r, withEffects)
	local main = makePart(coreModel, BLOCK, Vector3.new(0.86 * r, 1.28 * r, 0.86 * r), A(0.3, 0.4, 0.2), rgb(62, 214, 255), M.Neon)
	makePart(coreModel, BLOCK, Vector3.new(0.82 * r, 1.12 * r, 0.82 * r), A(-0.5, 1.1, 0.45), rgb(115, 240, 255), M.Neon, 0.12)
	makePart(coreModel, BLOCK, Vector3.new(0.76 * r, 0.96 * r, 0.76 * r), A(0.65, -0.7, -0.45), rgb(45, 175, 255), M.Neon, 0.15)
	if withEffects then
		addLight(main, rgb(70, 210, 255), 10 * r, 1.35)
		local bubbles = Instance.new("ParticleEmitter")
		bubbles.Name = "CoreBubbles"
		bubbles.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(170, 245, 255)),
			ColorSequenceKeypoint.new(1, rgb(65, 190, 255)),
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

-- 7. AmethystGeode Core: pulsing neon purple orb with purple sparks
coreBuilders.AmethystGeode = function(coreModel, r, withEffects)
	local baseSize = Vector3.one * (1.22 * r)
	local main = makePart(coreModel, BALL, baseSize, CFrame.new(), rgb(196, 72, 255), M.Neon)
	main.Name = "PulseCorePart"
	main:SetAttribute("BaseSize", baseSize)

	-- Soft translucent magenta aura shell
	makePart(coreModel, BALL, Vector3.one * (1.38 * r), CFrame.new(), rgb(245, 120, 255), M.Neon, 0.72)

	if withEffects then
		addLight(main, rgb(195, 75, 255), 11 * r, 1.5)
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

-- 8. SolarRelic Core: bright golden core surrounded by a thin neon light ring + golden sparks
coreBuilders.SolarRelic = function(coreModel, r, withEffects)
	local main = makePart(coreModel, BALL, Vector3.one * (1.16 * r), CFrame.new(), rgb(255, 222, 68), M.Neon)
	-- Thin neon ring of light around the core (built from 8 crisp glowing ring segments)
	local ringTilt = A(math.rad(24), 0, math.rad(-14))
	local ringRadius = 0.92 * r
	local segCount = 8
	local segLen = (2 * math.pi * ringRadius / segCount) * 1.12
	for i = 0, segCount - 1 do
		local ang = i * (math.pi * 2 / segCount)
		local localCf = ringTilt * CFrame.new(math.cos(ang) * ringRadius, 0, math.sin(ang) * ringRadius) * A(0, -ang, 0)
		makePart(coreModel, BLOCK, Vector3.new(0.1 * r, 0.1 * r, segLen), localCf, rgb(255, 242, 130), M.Neon, 0.08)
	end

	if withEffects then
		addLight(main, rgb(255, 212, 60), 13 * r, 1.7)
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "SolarSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 255, 210)),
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
-- ZONE 1 SHELL CHUNKS BUILDERS (6 interlocking chunks around the Core)
-- ============================================================================

local CHUNK_DIRS: { Vector3 } = {
	Vector3.new(0.68, 0.58, 0.45).Unit,
	Vector3.new(-0.68, 0.58, 0.45).Unit,
	Vector3.new(0.0, 0.66, -0.75).Unit,
	Vector3.new(0.0, -0.34, 0.94).Unit,
	Vector3.new(0.78, -0.32, -0.54).Unit,
	Vector3.new(-0.78, -0.32, -0.54).Unit,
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
		local twist = A(0.18 * ((i % 3) - 1), 0.25 * (i % 2), 0.22 * ((i % 2) * 2 - 1))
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

local candyMeteorDecorators: { [string]: (Model, BasePart, number, boolean) -> () } = {}

-- 1. MossStone: rounded light-grey stone + 3-4 bright candy-green moss tufts on top
candyMeteorDecorators.MossStone = function(model, _body, r, _withEffects)
	buildChunkedShell(model, r, BALL, rgb(194, 200, 210), rgb(176, 184, 196), Vector3.new(1.36, 1.24, 1.32), function(chunk, idx, dir, _cf, rad)
		if idx <= 3 then
			-- Bright candy moss tufts sitting on top chunks
			local mossPos = dir * (1.12 * rad) + Vector3.new(0, 0.14 * rad, 0)
			makePart(chunk, BALL, Vector3.new(0.76 * rad, 0.42 * rad, 0.72 * rad), CFrame.new(mossPos), rgb(104, 232, 88), M.SmoothPlastic)
			makePart(chunk, BALL, Vector3.new(0.46 * rad, 0.34 * rad, 0.46 * rad), CFrame.new(mossPos + Vector3.new(0.22 * rad, 0.14 * rad, -0.1 * rad)), rgb(138, 248, 112), M.SmoothPlastic)
		elseif idx == 4 then
			-- 4th small moss patch on front shoulder
			local mossPos = dir * (1.06 * rad) + Vector3.new(0.15 * rad, 0.35 * rad, 0)
			makePart(chunk, BALL, Vector3.new(0.56 * rad, 0.32 * rad, 0.52 * rad), CFrame.new(mossPos), rgb(104, 232, 88), M.SmoothPlastic)
		end
	end)
end

-- 2. RootClod: angular warm light-brown earth clod + sticking-out blocky roots/twigs
candyMeteorDecorators.RootClod = function(model, _body, r, _withEffects)
	buildChunkedShell(model, r, BLOCK, rgb(170, 124, 82), rgb(150, 106, 68), Vector3.new(1.22, 1.12, 1.18), function(chunk, idx, dir, cf, rad)
		-- Blocky roots/twigs poking out
		local rootPos = dir * (1.08 * rad)
		local rootLook = CFrame.lookAt(rootPos, rootPos + dir + Vector3.new(0, 0.25, 0))
		makePart(chunk, BLOCK, Vector3.new(0.2 * rad, 0.2 * rad, 0.85 * rad), rootLook, rgb(116, 76, 46), M.SmoothPlastic)
		if idx % 2 == 1 then
			-- Secondary forked twig
			local branchCf = rootLook * CFrame.new(0.12 * rad, 0.08 * rad, -0.25 * rad) * A(0.35, 0.5, 0)
			makePart(chunk, BLOCK, Vector3.new(0.14 * rad, 0.14 * rad, 0.52 * rad), branchCf, rgb(98, 62, 36), M.SmoothPlastic)
		end
		-- Small warm clod bump
		makePart(chunk, BLOCK, Vector3.one * (0.44 * rad), cf * CFrame.new(0.28 * rad, 0.22 * rad, 0.34 * rad), rgb(186, 140, 96), M.SmoothPlastic)
	end)
end

-- 3. BarkCore: dense warm wood/bark lump + 3 vibrant candy-green leaves on top
candyMeteorDecorators.BarkCore = function(model, _body, r, _withEffects)
	buildChunkedShell(model, r, BLOCK, rgb(134, 88, 54), rgb(114, 72, 42), Vector3.new(1.18, 1.24, 1.14), function(chunk, idx, dir, cf, rad)
		-- Raised bark ridge strip
		makePart(chunk, BLOCK, Vector3.new(0.28 * rad, 0.88 * rad, 0.22 * rad), cf * CFrame.new(0, 0, -0.54 * rad), rgb(96, 58, 34), M.SmoothPlastic)
		if idx <= 3 then
			-- Candy-green leaf cluster sprouting on top
			local leafPos = dir * (1.16 * rad) + Vector3.new(0, 0.22 * rad, 0)
			local leafTilt = A(math.rad(-25), idx * 2.1, math.rad(18))
			makePart(chunk, BLOCK, Vector3.new(0.54 * rad, 0.14 * rad, 0.82 * rad), CFrame.new(leafPos) * leafTilt, rgb(86, 228, 92), M.SmoothPlastic)
			makePart(chunk, BLOCK, Vector3.new(0.38 * rad, 0.12 * rad, 0.56 * rad), CFrame.new(leafPos + Vector3.new(0, 0.12 * rad, 0)) * leafTilt * A(0.2, 0.65, 0), rgb(124, 248, 114), M.SmoothPlastic)
		end
	end)
end

-- 4. BloomRock: bright light stone overgrown with candy leaves + 4 pink/yellow blocky flowers
candyMeteorDecorators.BloomRock = function(model, _body, r, _withEffects)
	local flowerColors = { rgb(255, 116, 194), rgb(255, 224, 68), rgb(255, 138, 210), rgb(255, 235, 92) }
	buildChunkedShell(model, r, BALL, rgb(208, 214, 224), rgb(192, 200, 212), Vector3.new(1.34, 1.22, 1.3), function(chunk, idx, dir, _cf, rad)
		if idx <= 4 then
			-- Lush candy leaf pad
			local basePos = dir * (1.1 * rad)
			local orient = CFrame.lookAt(basePos, basePos + dir)
			makePart(chunk, BLOCK, Vector3.new(0.68 * rad, 0.62 * rad, 0.2 * rad), orient, rgb(88, 226, 94), M.SmoothPlastic)

			-- Cute blocky flower (4 petals + sunny/white center)
			local fCenter = orient * CFrame.new(0, 0, -0.18 * rad)
			local petalCol = flowerColors[idx]
			local centerCol = if idx % 2 == 1 then rgb(255, 232, 86) else rgb(255, 250, 240)
			makePart(chunk, BLOCK, Vector3.one * (0.24 * rad), fCenter, centerCol, M.SmoothPlastic)
			for _, off in { Vector3.new(0.22, 0, 0), Vector3.new(-0.22, 0, 0), Vector3.new(0, 0.22, 0), Vector3.new(0, -0.22, 0) } do
				makePart(chunk, BLOCK, Vector3.new(0.22 * rad, 0.22 * rad, 0.16 * rad), fCenter * CFrame.new(off * rad), petalCol, M.SmoothPlastic)
			end
		end
	end)
end

-- 5. HoneyRock: stone studded with glowing golden honey/amber cubes
candyMeteorDecorators.HoneyRock = function(model, _body, r, _withEffects)
	buildChunkedShell(model, r, BLOCK, rgb(170, 156, 140), rgb(152, 138, 124), Vector3.new(1.24, 1.16, 1.2), function(chunk, idx, dir, _cf, rad)
		-- Embedded glowing honey cube
		local cubePos = dir * (1.02 * rad)
		local cubeCf = CFrame.lookAt(cubePos, cubePos + dir) * A(0.4, 0.35 * idx, 0.3)
		makePart(chunk, BLOCK, Vector3.one * (0.48 * rad), cubeCf, rgb(255, 198, 46), M.Neon, 0.12)
		if idx <= 3 then
			local smallPos = dir * (0.94 * rad) + Vector3.new(0.32 * rad, 0.26 * rad, -0.15 * rad)
			makePart(chunk, BLOCK, Vector3.one * (0.3 * rad), CFrame.new(smallPos) * A(0.5, 0.8, 0.2), rgb(255, 162, 28), M.SmoothPlastic, 0.18)
		end
	end)
end

-- 6. AquaCrystal: smooth cool-grey stone + sharp neon-cyan water crystals + rising blue bubble particles
candyMeteorDecorators.AquaCrystal = function(model, body, r, withEffects)
	buildChunkedShell(model, r, BALL, rgb(138, 154, 172), rgb(120, 136, 154), Vector3.new(1.32, 1.22, 1.28), function(chunk, idx, dir, _cf, rad)
		local basePos = dir * (0.96 * rad)
		local spikeLen = (if idx <= 3 then 1.05 else 0.78) * rad
		local spikeCf = CFrame.lookAt(basePos + dir * (spikeLen * 0.35), basePos + dir * (spikeLen * 1.5))
		makeWedge(chunk, Vector3.new(0.38 * rad, 0.42 * rad, spikeLen), spikeCf, rgb(65, 218, 255), M.Neon, 0.08)
		if idx <= 3 then
			local sideCf = spikeCf * CFrame.new(0.24 * rad, 0, 0.18 * rad) * A(0.25, 0.35, 0)
			makeWedge(chunk, Vector3.new(0.24 * rad, 0.26 * rad, spikeLen * 0.7), sideCf, rgb(125, 244, 255), M.Neon, 0.12)
		end
	end)

	if withEffects then
		local bubbles = Instance.new("ParticleEmitter")
		bubbles.Name = "AquaBubbles"
		bubbles.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(185, 248, 255)),
			ColorSequenceKeypoint.new(0.5, rgb(68, 210, 255)),
			ColorSequenceKeypoint.new(1, rgb(55, 165, 255)),
		})
		bubbles.LightEmission = 0.85
		bubbles.Rate = 10
		bubbles.Lifetime = NumberRange.new(1.0, 1.8)
		bubbles.Speed = NumberRange.new(1.2, 2.4)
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

-- 7. AmethystGeode: dark angular geode + glowing purple-pink crystal/mushroom clusters + purple glow
candyMeteorDecorators.AmethystGeode = function(model, body, r, withEffects)
	buildChunkedShell(model, r, BLOCK, rgb(74, 62, 94), rgb(58, 48, 76), Vector3.new(1.24, 1.16, 1.22), function(chunk, idx, dir, _cf, rad)
		local pos = dir * (1.0 * rad)
		local look = CFrame.lookAt(pos, pos + dir)
		-- Main glowing amethyst crystal
		makePart(chunk, BLOCK, Vector3.new(0.36 * rad, 0.36 * rad, 0.96 * rad), look * CFrame.new(0, 0, -0.32 * rad), rgb(195, 75, 255), M.Neon)
		-- Pink-violet twin crystal / mushroom cap accent
		local subCol = if idx % 2 == 0 then rgb(255, 112, 224) else rgb(168, 58, 245)
		makePart(chunk, BLOCK, Vector3.new(0.28 * rad, 0.28 * rad, 0.66 * rad), look * CFrame.new(0.24 * rad, 0.14 * rad, -0.18 * rad) * A(0.25, -0.35, 0), subCol, M.Neon, 0.08)
		if idx <= 3 then
			-- Little glowing mushroom-like cap crystal on top clusters
			makePart(chunk, BALL, Vector3.new(0.46 * rad, 0.26 * rad, 0.46 * rad), look * CFrame.new(-0.22 * rad, 0.16 * rad, -0.45 * rad), rgb(255, 128, 232), M.Neon)
		end
	end)

	if withEffects then
		addLight(body, rgb(195, 75, 255), 13 * r, 1.45)
		local mist = Instance.new("ParticleEmitter")
		mist.Name = "GeodeGlow"
		mist.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 150, 255)),
			ColorSequenceKeypoint.new(1, rgb(165, 55, 255)),
		})
		mist.LightEmission = 1
		mist.Rate = 12
		mist.Lifetime = NumberRange.new(0.8, 1.5)
		mist.Speed = NumberRange.new(1.2, 2.8)
		mist.SpreadAngle = Vector2.new(180, 180)
		mist.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.42 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		mist.Parent = body
	end
end

-- 8. SolarRelic: luxurious white-and-gold shell with neon gold cracks, visible-from-afar golden aura, and 3 orbiting shards
candyMeteorDecorators.SolarRelic = function(model, body, r, withEffects)
	buildChunkedShell(model, r, BLOCK, rgb(248, 246, 238), rgb(236, 230, 214), Vector3.new(1.24, 1.18, 1.22), function(chunk, idx, dir, cf, rad)
		-- Neon golden crack seam across each shell chunk
		makePart(chunk, BLOCK, Vector3.new(0.14 * rad, 1.24 * rad, 0.16 * rad), cf * CFrame.new(0, 0, -0.56 * rad) * A(0, 0, 0.45 * (if idx % 2 == 0 then 1 else -1)), rgb(255, 224, 72), M.Neon)
		-- Luxurious gold trim plate
		local pos = dir * (1.06 * rad)
		makePart(chunk, BLOCK, Vector3.new(0.52 * rad, 0.18 * rad, 0.52 * rad), CFrame.lookAt(pos, pos + dir) * A(math.pi * 0.5, 0.4, 0), rgb(255, 204, 48), M.SmoothPlastic, 0, 0.2)
	end)

	-- 3 small golden shards that smoothly orbit the meteor (animated client-side in Mining.luau)
	local orbitFolder = Instance.new("Folder")
	orbitFolder.Name = "OrbitShards"
	orbitFolder.Parent = model

	for i = 1, 3 do
		local baseAngle = (i - 1) * (math.pi * 2 / 3)
		local orbitRadius = 1.95 * r
		local orbitHeight = (0.35 + (i - 2) * 0.28) * r
		local shard = makePart(
			orbitFolder,
			BLOCK,
			Vector3.new(0.28 * r, 0.46 * r, 0.28 * r),
			CFrame.new(math.cos(baseAngle) * orbitRadius, orbitHeight, math.sin(baseAngle) * orbitRadius) * A(0.4, baseAngle, 0.3),
			if i % 2 == 1 then rgb(255, 222, 68) else rgb(255, 245, 160),
			M.Neon
		)
		shard.Name = "OrbitShard_" .. tostring(i)
		shard.CanQuery = false
		shard.CanTouch = false
		shard:SetAttribute("OrbitRadius", orbitRadius)
		shard:SetAttribute("OrbitSpeed", 1.35 + i * 0.12)
		shard:SetAttribute("OrbitAngle", baseAngle)
		shard:SetAttribute("OrbitHeight", orbitHeight)
		shard:SetAttribute("OrbitBob", 0.22 * r)
	end

	if withEffects then
		addLight(body, rgb(255, 215, 65), 20 * r, 2.0)

		-- Prominent golden sparkle aura visible from afar
		local aura = Instance.new("ParticleEmitter")
		aura.Name = "SolarAura"
		aura.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 255, 215)),
			ColorSequenceKeypoint.new(0.45, rgb(255, 215, 52)),
			ColorSequenceKeypoint.new(1, rgb(255, 165, 25)),
		})
		aura.LightEmission = 1
		aura.Rate = 24
		aura.Lifetime = NumberRange.new(1.0, 2.0)
		aura.Speed = NumberRange.new(2.2, 5.2)
		aura.SpreadAngle = Vector2.new(180, 180)
		aura.Acceleration = Vector3.new(0, 2.2, 0)
		aura.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.62 * r),
			NumberSequenceKeypoint.new(0.6, 0.42 * r),
			NumberSequenceKeypoint.new(1, 0),
		})
		aura.Parent = body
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

-- Builds ONLY the dedicated Core model (used inside Zone 1 meteors AND when carried overhead by players).
function MeteorVisuals.BuildCore(zone: number, id: number, scale: number, withEffects: boolean): Model?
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

	-- Fallback compact core for Zones 2..5
	local primary = makePart(
		coreModel,
		BALL,
		Vector3.one * (1.2 * r),
		CFrame.new(),
		if cfg.HasParticles then cfg.AccentColor else cfg.Color,
		if cfg.HasParticles then M.Neon else M.SmoothPlastic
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

	-- Standard Zone 2..5 meteor
	local body = (legacyBuilders[cfg.ShapeStyle] or legacyBuilders.Boulder)(model, r, cfg)
	body.CanCollide = true
	body.Name = "Body"
	model.PrimaryPart = body

	if withEffects and cfg.HasParticles then
		addLight(body, cfg.AccentColor, 10 * scale, 1.2)
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Sparkle"
		emitter.Color = ColorSequence.new(cfg.AccentColor)
		emitter.LightEmission = 1
		emitter.Rate = 10
		emitter.Lifetime = NumberRange.new(1, 2)
		emitter.Speed = NumberRange.new(1, 3)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5 * scale), NumberSequenceKeypoint.new(1, 0) })
		emitter.Parent = body
	end
	return model
end

return MeteorVisuals
