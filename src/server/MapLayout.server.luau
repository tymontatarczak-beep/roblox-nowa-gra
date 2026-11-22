--!strict
-- Spacious, walled candy-style "simulator" map (SmoothPlastic visual overhaul).
-- Strict Y-top hierarchy (prevents Z-fighting):
--   Ground / biome floors: Y = 0.0  (non-overlapping checkerboard tiles)
--   Courtyard path:        Y = 0.08
--   Boundary / zone lines: Y = 0.15 (SafeLine, SafeZoneStrip, EntranceStrip, EdgeGlow, Void rings, TrainingPads)
--   Plot bases (1..6):     Y = 0.30
--   SpawnLocation:         Y = 0.40
--   Shop glows:            Y = 0.60
-- The whole map is rebuilt on every server start. Everything is Anchored.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))

-- Remove default Baseplate so it can never Z-fight with the map floor
local defaultBaseplate = workspace:FindFirstChild("Baseplate")
if defaultBaseplate then
	defaultBaseplate:Destroy()
end

-- Layout ---------------------------------------------------------------------
local WALL_H = 32
local CAP_H = 3
local COURT_HALF_X = 115 -- courtyard 230 (X) x 180 (Z)
local COURT_HALF_Z = 90
local COURT_WALL_T = 10
local OPENING = 156 -- passage on the -Z side == ravine width
local OPEN_HALF = OPENING / 2
local RAVINE_WALL_T = 12

local ZONE_W = OPENING -- 156 (12 cols x 13 studs)
local ZONE_L = 105 -- 105 (7 rows x 15 studs)
local ZONE_TILE_COLS = 12
local ZONE_TILE_ROWS = 7
local ZONE_START_Z = -COURT_HALF_Z

local SPAWN_Z = 10
local PLOT_SIZE = 42
local PLOT_FLOOR_TOP = 0.3
local PAD_DIAMETER = 6.2 -- minimalist circular stone pad (top Y = 0.15)
local PAD_HEIGHT = 0.15
local PAD_RIM_DIAMETER = 6.7 -- subtle outer stone rim (top Y = 0.10, zero Z-fighting)
local PAD_RIM_HEIGHT = 0.10
local PAD_TAG = "TrainingPad"

local M = Enum.Material

-- Helpers ----------------------------------------------------------------------
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function setupLighting()
	Lighting.ClockTime = 13.5
	Lighting.Brightness = 2.2
	Lighting.Ambient = rgb(135, 145, 160)
	Lighting.OutdoorAmbient = rgb(155, 165, 180)
	Lighting.ColorShift_Top = rgb(255, 248, 232)
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.4
	Lighting.GlobalShadows = true

	local existing = Lighting:FindFirstChild("CandyColorCorrection")
	local cc: ColorCorrectionEffect
	if existing and existing:IsA("ColorCorrectionEffect") then
		cc = existing
	else
		if existing then
			existing:Destroy()
		end
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "CandyColorCorrection"
		cc.Parent = Lighting
	end
	cc.Enabled = true
	cc.Saturation = 0.18
	cc.Contrast = 0.05
	cc.Brightness = 0.03
	cc.TintColor = rgb(255, 252, 246)
end

local function makePart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Purely visual part: never blocks players or meteors.
local function blk(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local p = makePart(parent, "Decor", size, cf, color, material or M.SmoothPlastic)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	if transparency then
		p.Transparency = transparency
	end
	return p
end

-- Solid decorative part for larger field props.
local function solidProp(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local p = makePart(parent, name, size, cf, color, material or M.SmoothPlastic)
	if transparency then
		p.Transparency = transparency
	end
	return p
end

local function addSignText(part: Part, face: Enum.NormalId, text: string, textColor: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = textColor
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.Parent = gui
end

local function newFolder(name: string, parent: Instance): Folder
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function subFolder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function registerObstacle(obstaclesFolder: Folder, worldPos: Vector3, radius: number)
	local marker = Instance.new("Vector3Value")
	marker.Name = "Obstacle"
	marker.Value = Vector3.new(worldPos.X, radius, worldPos.Z)
	marker.Parent = obstaclesFolder
end

-- Flat glowing circle lying on the ground (top surface at Y = 0.6).
local function glowCircle(parent: Instance, cf: CFrame, diameter: number, color: Color3)
	local p = makePart(parent, "GlowCircle", Vector3.new(0.6, diameter, diameter), cf * CFrame.Angles(0, 0, math.pi / 2), color, M.Neon)
	p.Shape = Enum.PartType.Cylinder
	p.Transparency = 0.25
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
end

-- Cliff walls (vibrant candy SmoothPlastic) -------------------------------------
type Layer = { Color: Color3, Material: Enum.Material, Weight: number }
type WallTheme = { Layers: { Layer }, CapColor: Color3, CapMaterial: Enum.Material }

local function layer(color: Color3, material: Enum.Material, weight: number): Layer
	return { Color = color, Material = material, Weight = weight }
end

local WALL_THEMES: { [string]: WallTheme } = {
	Meadow = {
		Layers = {
			layer(rgb(194, 138, 86), M.SmoothPlastic, 3),
			layer(rgb(212, 156, 100), M.SmoothPlastic, 2),
			layer(rgb(178, 124, 76), M.SmoothPlastic, 3),
			layer(rgb(202, 146, 92), M.SmoothPlastic, 2),
		},
		CapColor = rgb(108, 224, 70),
		CapMaterial = M.SmoothPlastic,
	},
	Desert = {
		Layers = {
			layer(rgb(238, 134, 66), M.SmoothPlastic, 2),
			layer(rgb(252, 158, 84), M.SmoothPlastic, 2),
			layer(rgb(220, 114, 54), M.SmoothPlastic, 2),
			layer(rgb(245, 146, 74), M.SmoothPlastic, 2),
			layer(rgb(232, 128, 62), M.SmoothPlastic, 2),
		},
		CapColor = rgb(255, 206, 98),
		CapMaterial = M.SmoothPlastic,
	},
	Frost = {
		Layers = {
			layer(rgb(82, 206, 236), M.SmoothPlastic, 2),
			layer(rgb(112, 224, 248), M.SmoothPlastic, 2),
			layer(rgb(64, 188, 224), M.SmoothPlastic, 2),
			layer(rgb(96, 216, 242), M.SmoothPlastic, 2),
			layer(rgb(128, 232, 252), M.SmoothPlastic, 2),
		},
		CapColor = rgb(248, 252, 255),
		CapMaterial = M.SmoothPlastic,
	},
	Volcano = {
		Layers = {
			layer(rgb(54, 44, 66), M.SmoothPlastic, 3),
			layer(rgb(68, 56, 82), M.SmoothPlastic, 2),
			layer(rgb(44, 36, 54), M.SmoothPlastic, 3),
			layer(rgb(60, 48, 72), M.SmoothPlastic, 2),
		},
		CapColor = rgb(78, 62, 92),
		CapMaterial = M.SmoothPlastic,
	},
	Void = {
		Layers = {
			layer(rgb(66, 32, 122), M.SmoothPlastic, 3),
			layer(rgb(46, 22, 92), M.SmoothPlastic, 2),
			layer(rgb(82, 40, 144), M.SmoothPlastic, 3),
			layer(rgb(38, 18, 80), M.SmoothPlastic, 2),
		},
		CapColor = rgb(126, 62, 204),
		CapMaterial = M.SmoothPlastic,
	},
}

local function inwardGrow(size: Vector3, center: Vector3, inward: Vector3?, amount: number): (Vector3, Vector3)
	if not inward or amount == 0 then
		return size, center
	end
	local axis = Vector3.new(math.abs(inward.X), 0, math.abs(inward.Z))
	return size + axis * amount, center + inward * (amount / 2)
end

-- Blocky cliff: stacked strata layers + thick cap. `size` Y is ignored; walls span Y = -1 .. WALL_H.
-- `inward` = unit axis vector toward the open space (alternate layers step out by 0.7 for a chunky look).
local function buildCliff(parent: Instance, name: string, center: Vector3, size: Vector3, theme: WallTheme, inward: Vector3?)
	local bodyH = WALL_H - CAP_H + 1
	local total = 0
	for _, l in theme.Layers do
		total += l.Weight
	end
	local y = -1
	for i, l in theme.Layers do
		local h = bodyH * l.Weight / total
		local inset = if inward and i % 2 == 0 then 0.7 else 0
		local s, c = inwardGrow(Vector3.new(size.X, h, size.Z), Vector3.new(center.X, y + h / 2, center.Z), inward, inset)
		makePart(parent, name, s, CFrame.new(c), l.Color, l.Material)
		y += h
	end
	local s, c = inwardGrow(Vector3.new(size.X, CAP_H, size.Z), Vector3.new(center.X, y + CAP_H / 2, center.Z), inward, 1)
	makePart(parent, name .. "Cap", s, CFrame.new(c), theme.CapColor, theme.CapMaterial)
end

-- Reusable candy prop builders --------------------------------------------------
local FLOWER_COLORS = {
	rgb(255, 108, 178),
	rgb(255, 224, 72),
	rgb(92, 212, 255),
	rgb(255, 136, 92),
	rgb(206, 132, 255),
}

local function yaw(at: Vector3, rng: Random): CFrame
	return CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
end

local function addSmoke(part: Part)
	local e = Instance.new("ParticleEmitter")
	e.Rate = 3
	e.Lifetime = NumberRange.new(2.5, 4.5)
	e.Speed = NumberRange.new(3, 5)
	e.SpreadAngle = Vector2.new(18, 18)
	e.Acceleration = Vector3.new(0, 2, 0)
	e.Color = ColorSequence.new(rgb(96, 86, 110))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.0), NumberSequenceKeypoint.new(1, 4.2) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = part
end

local function buildMeadowTree(f: Folder, base: CFrame, k: number, solid: boolean)
	local trunkFn = if solid then solidProp else function(p, _, s, cf, c, m) return blk(p, s, cf, c, m) end
	trunkFn(f, "TreeTrunk", Vector3.new(1.5, 5.2, 1.5) * k, base * CFrame.new(0, 2.6 * k, 0), rgb(164, 104, 60), M.SmoothPlastic)
	blk(f, Vector3.new(5.6, 3.2, 5.6) * k, base * CFrame.new(0, 6.6 * k, 0), rgb(64, 206, 78), M.SmoothPlastic)
	blk(f, Vector3.new(3.6, 2.6, 3.6) * k, base * CFrame.new(0, 9.3 * k, 0), rgb(98, 232, 92), M.SmoothPlastic)
end

local function buildMeadowFlowers(f: Folder, base: CFrame, rng: Random, k: number)
	for _ = 1, 5 do
		local ox = rng:NextNumber(-2.4, 2.4) * k
		local oz = rng:NextNumber(-2.4, 2.4) * k
		local h = rng:NextNumber(0.8, 1.5) * k
		blk(f, Vector3.new(0.35, h, 0.35), base * CFrame.new(ox, h / 2, oz) * CFrame.Angles(0, rng:NextNumber(0, 3), rng:NextNumber(-0.2, 0.2)), rgb(76, 208, 72), M.SmoothPlastic)
	end
	for _ = 1, 4 do
		local ox = rng:NextNumber(-2.6, 2.6) * k
		local oz = rng:NextNumber(-2.6, 2.6) * k
		local stemH = rng:NextNumber(0.8, 1.3) * k
		local petalColor = FLOWER_COLORS[rng:NextInteger(1, #FLOWER_COLORS)]
		blk(f, Vector3.new(0.24, stemH, 0.24), base * CFrame.new(ox, stemH / 2, oz), rgb(64, 194, 70), M.SmoothPlastic)
		blk(f, Vector3.new(0.95, 0.35, 0.95) * k, base * CFrame.new(ox, stemH + 0.18 * k, oz), petalColor, M.SmoothPlastic)
		blk(f, Vector3.new(0.4, 0.42, 0.4) * k, base * CFrame.new(ox, stemH + 0.22 * k, oz), rgb(255, 245, 140), M.SmoothPlastic)
	end
end

local function buildDesertPyramid(f: Folder, base: CFrame, k: number, solid: boolean)
	local fn = if solid then solidProp else function(p, _, s, cf, c, m) return blk(p, s, cf, c, m) end
	local colors = { rgb(245, 186, 98), rgb(250, 198, 112), rgb(255, 210, 126), rgb(255, 224, 145) }
	for i = 0, 3 do
		local w = (7.6 - i * 1.8) * k
		fn(f, "PyramidTier", Vector3.new(w, 1.4 * k, w), base * CFrame.new(0, (0.7 + i * 1.4) * k, 0), colors[i + 1], M.SmoothPlastic)
	end
end

local function buildDesertCactus(f: Folder, base: CFrame, rng: Random, k: number, solid: boolean)
	local fn = if solid then solidProp else function(p, _, s, cf, c, m) return blk(p, s, cf, c, m) end
	local h = rng:NextNumber(5.2, 7.6) * k
	local green = rgb(72, 206, 88)
	local lightGreen = rgb(94, 226, 108)
	fn(f, "CactusBody", Vector3.new(1.5, h, 1.5), base * CFrame.new(0, h / 2, 0), green, M.SmoothPlastic)
	blk(f, Vector3.new(2.2, 0.95, 0.95), base * CFrame.new(1.6, h * 0.52, 0), lightGreen, M.SmoothPlastic)
	blk(f, Vector3.new(0.95, 2.5, 0.95), base * CFrame.new(2.5, h * 0.52 + 1.15, 0), green, M.SmoothPlastic)
	blk(f, Vector3.new(2.0, 0.95, 0.95), base * CFrame.new(-1.5, h * 0.36, 0), lightGreen, M.SmoothPlastic)
	blk(f, Vector3.new(0.95, 2.2, 0.95), base * CFrame.new(-2.4, h * 0.36 + 1.0, 0), green, M.SmoothPlastic)
	blk(f, Vector3.new(0.9, 0.65, 0.9), base * CFrame.new(0, h + 0.32, 0), rgb(255, 112, 178), M.SmoothPlastic)
end

local function buildFrostPine(f: Folder, base: CFrame, k: number, solid: boolean)
	local fn = if solid then solidProp else function(p, _, s, cf, c, m) return blk(p, s, cf, c, m) end
	fn(f, "PineTrunk", Vector3.new(1.4, 3.2, 1.4) * k, base * CFrame.new(0, 1.6 * k, 0), rgb(146, 98, 62), M.SmoothPlastic)
	for i = 0, 2 do
		local w = (6.0 - i * 1.7) * k
		local y = (3.9 + i * 2.2) * k
		blk(f, Vector3.new(w, 2.1 * k, w), base * CFrame.new(0, y, 0), rgb(44, 172, 146), M.SmoothPlastic)
		blk(f, Vector3.new(w * 0.92, 0.65 * k, w * 0.92), base * CFrame.new(0, y + 1.2 * k, 0), rgb(248, 252, 255), M.SmoothPlastic)
	end
end

local function buildFrostCrystals(f: Folder, base: CFrame, rng: Random, zone: MeteorConfig.Zone, k: number, solid: boolean)
	local fn = if solid then solidProp else function(p, _, s, cf, c, m, t) return blk(p, s, cf, c, m, t) end
	local h = rng:NextNumber(6.5, 10.0) * k
	local w = rng:NextNumber(1.8, 2.5) * k
	fn(f, "IceCrystal", Vector3.new(w, h, w), base * CFrame.new(0, h / 2, 0) * CFrame.Angles(0.08, 0, 0.06), rgb(118, 224, 255), M.SmoothPlastic)
	blk(f, Vector3.new(w * 0.72, w * 0.72, w * 0.72), base * CFrame.new(0, h + w * 0.05, 0) * CFrame.Angles(0.78, 0.78, 0), rgb(198, 244, 255), M.SmoothPlastic)
	blk(f, Vector3.new(w * 0.65, h * 0.56, w * 0.65), base * CFrame.new(w * 0.95, h * 0.28, 0.3) * CFrame.Angles(0, 0.4, -0.25), rgb(90, 206, 252), M.SmoothPlastic)
	blk(f, Vector3.new(w * 0.55, h * 0.44, w * 0.55), base * CFrame.new(-w * 0.9, h * 0.22, -0.4) * CFrame.Angles(0.2, 0.2, 0.3), rgb(155, 236, 255), M.SmoothPlastic)
	blk(f, Vector3.new(0.4, h * 0.55, 0.4), base * CFrame.new(0, h * 0.35, -w * 0.52), zone.AccentColor, M.Neon)
end

local function buildVolcanoCone(f: Folder, base: CFrame, k: number, solid: boolean)
	local fn = if solid then solidProp else function(p, _, s, cf, c, m) return blk(p, s, cf, c, m) end
	local colors = { rgb(56, 46, 68), rgb(66, 54, 80), rgb(48, 38, 58), rgb(74, 58, 88) }
	for i = 0, 3 do
		local w = (8.8 - i * 1.7) * k
		local h = 1.6 * k
		fn(f, "VolcanoTier", Vector3.new(w, h, w), base * CFrame.new(0, (0.8 + i * 1.6) * k, 0), colors[i + 1], M.SmoothPlastic)
	end
	local lava = blk(f, Vector3.new(3.2 * k, 0.7 * k, 3.2 * k), base * CFrame.new(0, 6.65 * k, 0), rgb(255, 96, 24), M.Neon)
	-- lava trickles down two sides
	blk(f, Vector3.new(0.8 * k, 3.8 * k, 0.45 * k), base * CFrame.new(0, 4.4 * k, -2.6 * k) * CFrame.Angles(-0.32, 0, 0), rgb(255, 118, 32), M.Neon)
	blk(f, Vector3.new(0.45 * k, 3.2 * k, 0.8 * k), base * CFrame.new(2.7 * k, 4.6 * k, 0) * CFrame.Angles(0, 0, -0.32), rgb(255, 92, 24), M.Neon)
	addSmoke(lava)
end

local function buildVolcanoRocks(f: Folder, base: CFrame, rng: Random, zone: MeteorConfig.Zone, k: number, solid: boolean)
	local fn = if solid then solidProp else function(p, _, s, cf, c, m) return blk(p, s, cf, c, m) end
	local s = rng:NextNumber(3.0, 4.4) * k
	fn(f, "EmberRock", Vector3.new(s, s * 0.9, s * 0.9), base * CFrame.new(0, s * 0.45, 0) * CFrame.Angles(0.05, 0, 0.08), rgb(58, 46, 70), M.SmoothPlastic)
	blk(f, Vector3.new(s * 0.58, s * 0.65, s * 0.58), base * CFrame.new(s * 0.65, s * 0.32, 0.2 * s), rgb(46, 36, 56), M.SmoothPlastic)
	for _ = 1, 3 do
		local e = rng:NextNumber(0.55, 0.95) * k
		blk(f, Vector3.new(e, e, e), base * CFrame.new(rng:NextNumber(-s, s) * 0.48, s * 0.75 + e * 0.35, rng:NextNumber(-s, s) * 0.48) * CFrame.Angles(0.5, 0.6, 0), if rng:NextInteger(1, 2) == 1 then zone.AccentColor else rgb(255, 178, 42), M.Neon)
	end
end

local function buildVoidMonolith(f: Folder, base: CFrame, rng: Random, zone: MeteorConfig.Zone, k: number, solid: boolean)
	local fn = if solid then solidProp else function(p, _, s, cf, c, m) return blk(p, s, cf, c, m) end
	local cyan = rgb(60, 245, 255)
	local h = rng:NextNumber(4.4, 6.2) * k
	local hover = rng:NextNumber(3.8, 5.4) * k
	fn(f, "VoidPedestal", Vector3.new(3.2 * k, 1.0 * k, 3.2 * k), base * CFrame.new(0, 0.5 * k, 0), rgb(48, 26, 94), M.SmoothPlastic)
	blk(f, Vector3.new(2.2 * k, 0.25 * k, 2.2 * k), base * CFrame.new(0, 1.12 * k, 0), cyan, M.Neon)
	blk(f, Vector3.new(1.8 * k, h, 1.8 * k), base * CFrame.new(0, hover + h / 2, 0) * CFrame.Angles(0.45, 0.7, 0.45), zone.AccentColor, M.Neon)
	blk(f, Vector3.new(0.85 * k, 1.7 * k, 0.85 * k), base * CFrame.new(1.9 * k, hover + 1.4 * k, 0.6 * k) * CFrame.Angles(0.4, 0.2, 0.7), cyan, M.Neon)
	blk(f, Vector3.new(0.7 * k, 1.3 * k, 0.7 * k), base * CFrame.new(-1.7 * k, hover + 0.8 * k, -0.5 * k) * CFrame.Angles(-0.3, 0.5, -0.5), rgb(220, 120, 255), M.Neon)
end

-- Hollow glowing octagonal ring lying flat on the floor (top Y = 0.15, zero Z-fighting).
local function buildVoidGroundRing(f: Folder, at: Vector3, radius: number, color: Color3)
	local segments = 10
	local segLen = 2 * radius * math.tan(math.pi / segments) * 0.96
	for i = 0, segments - 1 do
		local a = (i / segments) * math.pi * 2
		local cx = at.X + math.cos(a) * radius
		local cz = at.Z + math.sin(a) * radius
		blk(f, Vector3.new(0.75, 0.15, segLen), CFrame.new(cx, 0.075, cz) * CFrame.Angles(0, -a, 0), color, M.Neon)
	end
end

-- Cliff-edge & cliff-top biome decorations (all CanCollide = false, SmoothPlastic/Neon)
type DecorFn = (Folder, Vector3, Random, MeteorConfig.Zone, number) -> ()
local decorStyles: { [string]: DecorFn } = {}

decorStyles.Meadow = function(f, at, rng, zone, k)
	local base = yaw(at, rng)
	local pick = rng:NextInteger(1, 5)
	if pick <= 2 then
		buildMeadowTree(f, base, k, false)
	elseif pick == 3 then -- candy bush
		blk(f, Vector3.new(3.2, 2.1, 3.2) * k, base * CFrame.new(0, 1.05 * k, 0), rgb(72, 212, 82), M.SmoothPlastic)
		blk(f, Vector3.new(2.1, 1.6, 2.1) * k, base * CFrame.new(1.4 * k, 0.8 * k, 0.6 * k), rgb(104, 234, 96), M.SmoothPlastic)
		blk(f, Vector3.new(0.75, 0.75, 0.75) * k, base * CFrame.new(-0.6 * k, 2.25 * k, 0.4 * k), FLOWER_COLORS[rng:NextInteger(1, #FLOWER_COLORS)], M.SmoothPlastic)
	else
		buildMeadowFlowers(f, base, rng, k)
	end
end

decorStyles.Desert = function(f, at, rng, _zone, k)
	local base = yaw(at, rng)
	local pick = rng:NextInteger(1, 4)
	if pick <= 2 then
		buildDesertCactus(f, base, rng, k, false)
	elseif pick == 3 then
		buildDesertPyramid(f, base, k * 0.85, false)
	else -- smooth sandstone rocks
		local s = rng:NextNumber(2.4, 4.2) * k
		blk(f, Vector3.new(s, s * 0.78, s * 0.9), base * CFrame.new(0, s * 0.39, 0), rgb(242, 162, 84), M.SmoothPlastic)
		blk(f, Vector3.new(s * 0.6, s * 0.5, s * 0.6), base * CFrame.new(s * 0.7, s * 0.25, s * 0.3) * CFrame.Angles(0, 0.6, 0.1), rgb(228, 134, 68), M.SmoothPlastic)
	end
end

decorStyles.Frost = function(f, at, rng, zone, k)
	local base = yaw(at, rng)
	if rng:NextInteger(1, 2) == 1 then
		buildFrostCrystals(f, base, rng, zone, k, false)
	else
		buildFrostPine(f, base, k, false)
	end
end

decorStyles.Volcano = function(f, at, rng, zone, k)
	local base = yaw(at, rng)
	local pick = rng:NextInteger(1, 3)
	if pick == 1 then
		buildVolcanoCone(f, base, k * 0.75, false)
	elseif pick == 2 then
		buildVolcanoRocks(f, base, rng, zone, k, false)
	else -- obsidian spikes with bright lava veins
		for i = -1, 1 do
			local h = rng:NextNumber(4, 7.5) * k
			blk(f, Vector3.new(1.4 * k, h, 1.4 * k), base * CFrame.new(i * 1.6 * k, h / 2, 0) * CFrame.Angles(0, 0.3 * i, 0.1 * i), rgb(48, 38, 60), M.SmoothPlastic)
			blk(f, Vector3.new(0.28, h * 0.7, 0.28), base * CFrame.new(i * 1.6 * k, h * 0.4, -0.72 * k), zone.AccentColor, M.Neon)
		end
	end
end

decorStyles.Void = function(f, at, rng, zone, k)
	local base = yaw(at, rng)
	local pick = rng:NextInteger(1, 4)
	local cyan = rgb(60, 245, 255)
	if pick <= 2 then
		buildVoidMonolith(f, base, rng, zone, k, false)
	elseif pick == 3 then -- cosmic light pillar
		local h = if k > 1 then 16 else 22
		local pillar = blk(f, Vector3.new(1.4, h, 1.4), base * CFrame.new(0, h / 2, 0), zone.AccentColor, M.Neon, 0.45)
		blk(f, Vector3.new(3.4, 0.8, 3.4), base * CFrame.new(0, 0.4, 0), rgb(48, 24, 92), M.SmoothPlastic)
		blk(f, Vector3.new(0.5, h, 0.5), base * CFrame.new(0, h / 2, 0), rgb(255, 255, 255), M.Neon, 0.2)
		local light = Instance.new("PointLight")
		light.Color = zone.AccentColor
		light.Range = 16
		light.Brightness = 1.4
		light.Parent = pillar
	else -- floating candy neon shards
		for _ = 1, 4 do
			local sz = rng:NextNumber(0.75, 1.4) * k
			blk(f, Vector3.new(sz, sz * 1.6, sz), base * CFrame.new(rng:NextNumber(-2.5, 2.5) * k, rng:NextNumber(2.5, 7.5) * k, rng:NextNumber(-2.5, 2.5) * k) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0), if rng:NextInteger(1, 2) == 1 then zone.AccentColor else cyan, M.Neon)
		end
	end
end

-- Vertical lava stripes (Volcano) / neon cracks (Void) on the inner face of a ravine wall.
local function wallExtras(folder: Folder, zone: MeteorConfig.Zone, side: number, zStart: number, rng: Random)
	local x = side * (OPEN_HALF - 1) -- just in front of the inner wall face
	if zone.DecorStyle == "Volcano" then
		for _ = 1, 10 do
			local h = rng:NextNumber(9, 24)
			local z = zStart - rng:NextNumber(3, ZONE_L - 3)
			local c = if rng:NextInteger(1, 3) == 1 then rgb(255, 145, 36) else rgb(255, 82, 24)
			blk(folder, Vector3.new(0.65, h, rng:NextNumber(0.9, 1.6)), CFrame.new(x, rng:NextNumber(1, WALL_H - 2 - h) + h / 2, z), c, M.Neon)
		end
	elseif zone.DecorStyle == "Void" then
		for _ = 1, 7 do
			local y = rng:NextNumber(2, 18)
			local z = zStart - rng:NextNumber(6, ZONE_L - 6)
			for _ = 1, 3 do
				local len = rng:NextNumber(4, 7)
				local theta = rng:NextNumber(-0.7, 0.7)
				local dirY, dirZ = math.cos(theta), math.sin(theta)
				blk(folder, Vector3.new(0.55, len, 0.75), CFrame.new(x, y + dirY * len / 2, z + dirZ * len / 2) * CFrame.Angles(theta, 0, 0), if rng:NextInteger(1, 2) == 1 then rgb(60, 245, 255) else zone.AccentColor, M.Neon)
				y += dirY * len
				z += dirZ * len
			end
		end
	end
end

-- Field decorations scattered with moderation (5-7 per zone, well spaced) -------
local function buildFieldDecor(model: Model, decorFolder: Folder, zone: MeteorConfig.Zone, zCenter: number)
	local obstacles = subFolder("Obstacles", model)
	local rng = Random.new(zone.Index * 777 + 13)

	local function at(dx: number, dz: number): Vector3
		return Vector3.new(dx + rng:NextNumber(-3, 3), 0, zCenter + dz + rng:NextNumber(-3, 3))
	end

	if zone.DecorStyle == "Meadow" then
		-- 3 blocky candy trees
		for _, slot in { { -46, -24 }, { 46, 6 }, { -36, 28 } } do
			local p = at(slot[1], slot[2])
			buildMeadowTree(decorFolder, yaw(p, rng), 1.05, true)
			registerObstacle(obstacles, p, 6)
		end
		-- 4 low grass tufts & colorful flowers (CanCollide = false)
		for _, slot in { { 34, -26 }, { -14, -4 }, { 18, 24 }, { 48, 30 } } do
			local p = at(slot[1], slot[2])
			buildMeadowFlowers(decorFolder, yaw(p, rng), rng, 1.0)
			registerObstacle(obstacles, p, 3)
		end
	elseif zone.DecorStyle == "Desert" then
		-- 2 small stepped sandstone pyramids
		for _, slot in { { -44, -20 }, { 44, 22 } } do
			local p = at(slot[1], slot[2])
			buildDesertPyramid(decorFolder, yaw(p, rng), 1.0, true)
			registerObstacle(obstacles, p, 7)
		end
		-- 4 blocky green cacti
		for _, slot in { { 38, -28 }, { -48, 26 }, { 16, -6 }, { -18, 18 } } do
			local p = at(slot[1], slot[2])
			buildDesertCactus(decorFolder, yaw(p, rng), rng, 1.0, true)
			registerObstacle(obstacles, p, 5)
		end
	elseif zone.DecorStyle == "Frost" then
		-- 3 blocky snowy pine trees
		for _, slot in { { -46, -24 }, { 46, 4 }, { -34, 28 } } do
			local p = at(slot[1], slot[2])
			buildFrostPine(decorFolder, yaw(p, rng), 1.05, true)
			registerObstacle(obstacles, p, 6)
		end
		-- 3 protruding sky-blue ice crystal clusters
		for _, slot in { { 36, -26 }, { -16, 4 }, { 40, 28 } } do
			local p = at(slot[1], slot[2])
			buildFrostCrystals(decorFolder, yaw(p, rng), rng, zone, 0.95, true)
			registerObstacle(obstacles, p, 5.5)
		end
	elseif zone.DecorStyle == "Volcano" then
		-- 2 small volcanic cones with bright neon lava on top
		for _, slot in { { -44, -18 }, { 44, 20 } } do
			local p = at(slot[1], slot[2])
			buildVolcanoCone(decorFolder, yaw(p, rng), 1.0, true)
			registerObstacle(obstacles, p, 7.5)
		end
		-- 4 glowing ember rocks
		for _, slot in { { 38, -28 }, { -46, 26 }, { 16, -4 }, { -18, 22 } } do
			local p = at(slot[1], slot[2])
			buildVolcanoRocks(decorFolder, yaw(p, rng), rng, zone, 1.0, true)
			registerObstacle(obstacles, p, 5)
		end
	elseif zone.DecorStyle == "Void" then
		-- 3 purple-pink levitating crystals / small monoliths
		for _, slot in { { -44, -22 }, { 44, 6 }, { -36, 26 } } do
			local p = at(slot[1], slot[2])
			buildVoidMonolith(decorFolder, yaw(p, rng), rng, zone, 1.0, true)
			registerObstacle(obstacles, p, 6)
		end
		-- 3 glowing flat rings on the ground (top Y = 0.15, CanCollide = false)
		local ringSlots = {
			{ 34, -26, rgb(255, 96, 218) },
			{ -14, 4, rgb(60, 245, 255) },
			{ 36, 28, rgb(208, 112, 255) },
		}
		for _, slot in ringSlots do
			local p = at(slot[1] :: number, slot[2] :: number)
			buildVoidGroundRing(decorFolder, p, 4.6, slot[3] :: Color3)
		end
	end
end

-- SpawnZone ------------------------------------------------------------------------

local function buildStall(parent: Instance, name: string, pos: Vector3, faceDir: Vector3, signText: string, stripeA: Color3, stripeB: Color3, glow: Color3, signColor: Color3, speedy: boolean)
	local model = Instance.new("Model")
	model.Name = name
	local o = CFrame.lookAt(pos, pos + faceDir) -- front (-Z local) faces the courtyard centre
	local wood = rgb(186, 126, 74)

	local counter = makePart(model, "Counter", Vector3.new(10, 3.4, 3), o * CFrame.new(0, 1.7, 0), wood, M.SmoothPlastic)
	makePart(model, "BackWall", Vector3.new(10, 8, 0.8), o * CFrame.new(0, 4, 2.2), wood, M.SmoothPlastic)
	makePart(model, "PostLeft", Vector3.new(0.9, 9, 0.9), o * CFrame.new(-4.7, 4.5, -1.8), wood, M.SmoothPlastic)
	makePart(model, "PostRight", Vector3.new(0.9, 9, 0.9), o * CFrame.new(4.7, 4.5, -1.8), wood, M.SmoothPlastic)

	-- striped awning (tilted roof + hanging valance)
	local stripeW = 12 / 8
	for i = 0, 7 do
		local color = if i % 2 == 0 then stripeA else stripeB
		local x = -6 + stripeW / 2 + i * stripeW
		makePart(model, "Awning", Vector3.new(stripeW, 0.5, 6.4), o * CFrame.new(x, 9.2, -0.7) * CFrame.Angles(-0.12, 0, 0), color, M.SmoothPlastic)
		makePart(model, "Valance", Vector3.new(stripeW, 1.2, 0.3), o * CFrame.new(x, 8.3, -3.95), color, M.SmoothPlastic)
	end

	local sign = makePart(model, "Sign", Vector3.new(11, 3, 0.6), o * CFrame.new(0, 11.7, -0.7), rgb(34, 36, 48), M.SmoothPlastic)
	addSignText(sign, Enum.NormalId.Front, signText, signColor)
	makePart(model, "SignSupportLeft", Vector3.new(0.5, 1.6, 0.5), o * CFrame.new(-4.5, 10.3, -0.7), wood, M.SmoothPlastic)
	makePart(model, "SignSupportRight", Vector3.new(0.5, 1.6, 0.5), o * CFrame.new(4.5, 10.3, -0.7), wood, M.SmoothPlastic)

	if speedy then -- lightning bolt + boots on the counter
		local bolt = rgb(255, 235, 60)
		makePart(model, "BoltTop", Vector3.new(0.8, 3, 0.3), o * CFrame.new(-0.4, 5.6, 1.7) * CFrame.Angles(0, 0, -0.35), bolt, M.Neon)
		makePart(model, "BoltBottom", Vector3.new(0.8, 3, 0.3), o * CFrame.new(0.5, 4.0, 1.7) * CFrame.Angles(0, 0, -0.35), bolt, M.Neon)
		makePart(model, "BootLeft", Vector3.new(1.4, 1, 2.2), o * CFrame.new(-2.2, 3.9, -0.3), rgb(72, 162, 255), M.SmoothPlastic)
		makePart(model, "BootRight", Vector3.new(1.4, 1, 2.2), o * CFrame.new(2.2, 3.9, -0.3), rgb(72, 162, 255), M.SmoothPlastic)
	else -- display pickaxe
		makePart(model, "PickHandle", Vector3.new(0.5, 0.5, 4), o * CFrame.new(0, 4.4, -0.3) * CFrame.Angles(0, 0.4, 0), rgb(174, 118, 66), M.SmoothPlastic)
		makePart(model, "PickHead", Vector3.new(3.4, 0.7, 0.7), o * CFrame.new(0, 4.4, -2.1) * CFrame.Angles(0, 0.4, 0), rgb(195, 210, 228), M.SmoothPlastic)
	end

	glowCircle(model, o * CFrame.new(0, 0.3, -8), 10, glow)
	model.PrimaryPart = counter
	model.Parent = parent
end

local function buildMachine(parent: Instance, name: string, pos: Vector3, faceDir: Vector3, signText: string, accent: Color3, icon: string)
	local model = Instance.new("Model")
	model.Name = name
	local o = CFrame.lookAt(pos, pos + faceDir)
	local bodyColor = rgb(94, 104, 126)

	local body = makePart(model, "Body", Vector3.new(8, 7, 6), o * CFrame.new(0, 3.5, 0), bodyColor, M.SmoothPlastic)
	makePart(model, "Top", Vector3.new(9, 1, 7), o * CFrame.new(0, 7.5, 0), accent, M.SmoothPlastic)
	makePart(model, "Panel", Vector3.new(6, 4.6, 0.4), o * CFrame.new(0, 3.9, -3.1), rgb(34, 38, 50), M.SmoothPlastic)
	makePart(model, "FootLeft", Vector3.new(1.4, 0.6, 6.6), o * CFrame.new(-3.4, 0.3, 0), rgb(56, 62, 76), M.SmoothPlastic)
	makePart(model, "FootRight", Vector3.new(1.4, 0.6, 6.6), o * CFrame.new(3.4, 0.3, 0), rgb(56, 62, 76), M.SmoothPlastic)

	if icon == "gear" then
		local center = o * CFrame.new(0, 3.9, -3.5)
		local disc = makePart(model, "GearDisc", Vector3.new(0.5, 2.6, 2.6), center * CFrame.Angles(0, math.pi / 2, 0), accent, M.Neon)
		disc.Shape = Enum.PartType.Cylinder
		for i = 0, 7 do
			local a = i * math.pi / 4
			makePart(model, "GearTooth", Vector3.new(0.8, 0.8, 0.5), center * CFrame.new(math.cos(a) * 1.6, math.sin(a) * 1.6, 0) * CFrame.Angles(0, 0, a), accent, M.Neon)
		end
		local hole = makePart(model, "GearHole", Vector3.new(0.6, 1, 1), center * CFrame.new(0, 0, -0.05) * CFrame.Angles(0, math.pi / 2, 0), rgb(34, 38, 50), M.SmoothPlastic)
		hole.Shape = Enum.PartType.Cylinder
		makePart(model, "Chimney", Vector3.new(1.4, 3, 1.4), o * CFrame.new(2.6, 9.5, 1.5), rgb(76, 84, 102), M.SmoothPlastic)
	else -- coin
		local coin = makePart(model, "Coin", Vector3.new(0.5, 3.2, 3.2), o * CFrame.new(0, 3.9, -3.45) * CFrame.Angles(0, math.pi / 2, 0), rgb(255, 212, 48), M.Neon)
		coin.Shape = Enum.PartType.Cylinder
		local plate = makePart(model, "CoinPlate", Vector3.new(2.2, 2.2, 0.2), o * CFrame.new(0, 3.9, -3.75), rgb(255, 224, 78), M.SmoothPlastic)
		addSignText(plate, Enum.NormalId.Front, "$", rgb(135, 86, 0))
		makePart(model, "Hopper", Vector3.new(4.6, 1.2, 4.6), o * CFrame.new(0, 8.6, 0), rgb(76, 84, 102), M.SmoothPlastic)
		makePart(model, "HopperRim", Vector3.new(5.4, 0.5, 5.4), o * CFrame.new(0, 9.4, 0), accent, M.Neon)
	end

	local sign = makePart(model, "Sign", Vector3.new(11, 2.6, 0.5), o * CFrame.new(0, 11.3, 0), rgb(34, 36, 48), M.SmoothPlastic)
	addSignText(sign, Enum.NormalId.Front, signText, accent)
	makePart(model, "SignSupportLeft", Vector3.new(0.5, 2.6, 0.5), o * CFrame.new(-4.5, 9.3, 0), bodyColor, M.SmoothPlastic)
	makePart(model, "SignSupportRight", Vector3.new(0.5, 2.6, 0.5), o * CFrame.new(4.5, 9.3, 0), bodyColor, M.SmoothPlastic)

	glowCircle(model, o * CFrame.new(0, 0.3, -8), 10, accent)
	model.PrimaryPart = body
	model.Parent = parent
end

-- Flat red boundary line + flat "SAFE ZONE" strip on the floor (top Y = 0.15, no standing signs!)
local function buildSafeBorder(parent: Instance)
	-- Thin red boundary line across the passage (Z in [-89.9, -88.9], top Y = 0.15)
	local line = makePart(parent, "SafeLine", Vector3.new(OPENING, 0.15, 1.0), CFrame.new(0, 0.075, ZONE_START_Z + 0.6), rgb(255, 62, 74), M.SmoothPlastic)
	line.CanCollide = false
	line.CanQuery = false
	line.CanTouch = false

	-- Flat SAFE ZONE floor strip right in front of the red line (top Y = 0.15, exact 1:1 PixelsPerStud ratio)
	local strip = makePart(parent, "SafeZoneStrip", Vector3.new(48, 0.15, 5.5), CFrame.new(0, 0.075, ZONE_START_Z + 5.0), rgb(58, 214, 118), M.SmoothPlastic)
	strip.CanCollide = false
	strip.CanQuery = false
	strip.CanTouch = false

	local gui = Instance.new("SurfaceGui")
	gui.Name = "SafeZoneFloorGui"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 22
	gui.LightInfluence = 0.15
	gui.Parent = strip

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.Text = "🛡️ SAFE ZONE 🛡️"
	label.TextColor3 = rgb(255, 255, 255)
	label.TextScaled = false
	label.TextSize = 96
	label.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(16, 22, 32)
	stroke.Thickness = 6
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label
end

local function buildSpawnZone()
	local old = workspace:FindFirstChild("TrainingPad") -- legacy shared pad (pads now live inside bases)
	if old then
		old:Destroy()
	end

	local folder = newFolder("SpawnZone", workspace)
	folder:SetAttribute("MinX", -COURT_HALF_X)
	folder:SetAttribute("MaxX", COURT_HALF_X)
	folder:SetAttribute("MinZ", -COURT_HALF_Z)
	folder:SetAttribute("MaxZ", COURT_HALF_Z)
	local ground = subFolder("Ground", folder)
	local walls = subFolder("Walls", folder)
	local decor = subFolder("Decor", folder)

	-- Bright lime-green SmoothPlastic checkerboard, non-overlapping 10 x 10 tiles (top Y = 0.0)
	local tile = 10
	local cols, rows = (COURT_HALF_X * 2) // tile, (COURT_HALF_Z * 2) // tile
	for ix = 0, cols - 1 do
		for iz = 0, rows - 1 do
			local c = if (ix + iz) % 2 == 0 then rgb(116, 226, 76) else rgb(100, 210, 64)
			makePart(ground, "Tile", Vector3.new(tile, 1, tile), CFrame.new(-COURT_HALF_X + tile / 2 + ix * tile, -0.5, -COURT_HALF_Z + tile / 2 + iz * tile), c, M.SmoothPlastic)
		end
	end

	-- Warm cream path from SpawnLocation front edge to SafeZoneStrip, top Y = 0.08 (no overlap with either)
	local pathFrontZ = ZONE_START_Z + 9.5
	local pathBackZ = SPAWN_Z - 6.0
	local pathLen = pathBackZ - pathFrontZ
	local path = makePart(ground, "Path", Vector3.new(14, 0.08, pathLen), CFrame.new(0, 0.04, (pathFrontZ + pathBackZ) / 2), rgb(245, 226, 178), M.SmoothPlastic)
	path.CanCollide = false

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "SpawnLocation"
	spawn.Size = Vector3.new(12, 0.4, 12)
	spawn.CFrame = CFrame.new(0, 0.2, SPAWN_Z) -- LookVector = -Z (toward the ravine), top Y = 0.4
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Color = rgb(255, 246, 206)
	spawn.Material = M.SmoothPlastic
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = folder

	-- cliffs around the courtyard (opening of OPENING studs on the -Z side)
	local theme = WALL_THEMES.Meadow
	local fullX = COURT_HALF_X + COURT_WALL_T
	buildCliff(walls, "CliffBack", Vector3.new(0, 0, COURT_HALF_Z + COURT_WALL_T / 2), Vector3.new(fullX * 2, 0, COURT_WALL_T), theme, Vector3.new(0, 0, -1))
	for _, side in { -1, 1 } do
		buildCliff(walls, "CliffSide", Vector3.new(side * (COURT_HALF_X + COURT_WALL_T / 2), 0, 0), Vector3.new(COURT_WALL_T, 0, COURT_HALF_Z * 2), theme, Vector3.new(-side, 0, 0))
		-- front segment from the ravine wall (X = OPEN_HALF + RAVINE_WALL_T) to the outer corner
		local x0 = OPEN_HALF + RAVINE_WALL_T
		local len = fullX - x0
		buildCliff(walls, "CliffFront", Vector3.new(side * (x0 + len / 2), 0, -COURT_HALF_Z - COURT_WALL_T / 2), Vector3.new(len, 0, COURT_WALL_T), theme, Vector3.new(0, 0, 1))
	end

	-- props on top of the cliffs (bigger, non-colliding)
	local zone1 = MeteorConfig.Zones[1]
	local rng = Random.new(2025)
	for x = -COURT_HALF_X, COURT_HALF_X, 14 do
		decorStyles.Meadow(decor, Vector3.new(x + rng:NextNumber(-2, 2), WALL_H, COURT_HALF_Z + rng:NextNumber(3, 8)), rng, zone1, 1.5)
	end
	for z = -COURT_HALF_Z + 10, COURT_HALF_Z - 6, 14 do
		for _, side in { -1, 1 } do
			decorStyles.Meadow(decor, Vector3.new(side * (COURT_HALF_X + rng:NextNumber(3, 8)), WALL_H, z + rng:NextNumber(-2, 2)), rng, zone1, 1.5)
		end
	end
	for _, side in { -1, 1 } do
		for x = OPEN_HALF + RAVINE_WALL_T + 6, COURT_HALF_X + 2, 14 do
			decorStyles.Meadow(decor, Vector3.new(side * (x + rng:NextNumber(-2, 2)), WALL_H, -COURT_HALF_Z - rng:NextNumber(3, 8)), rng, zone1, 1.5)
		end
	end

	buildSafeBorder(folder)

	-- symmetrical line along the -Z wall on both sides of the passage, facing +Z (courtyard centre)
	-- left of passage: Pickaxe Shop + Crafting Machine; right of passage: Speed Shop + Sell Machine
	local shopZ = -COURT_HALF_Z + 5
	buildStall(folder, "PickaxeShop", Vector3.new(-88, 0, shopZ), Vector3.new(0, 0, 1), "PICKAXE SHOP", rgb(255, 72, 82), rgb(255, 255, 255), rgb(255, 96, 96), rgb(255, 226, 68), false)
	buildMachine(folder, "CraftingMachine", Vector3.new(-104, 0, shopZ), Vector3.new(0, 0, 1), "CRAFTING MACHINE", rgb(255, 168, 48), "gear")
	buildStall(folder, "SpeedShop", Vector3.new(88, 0, shopZ), Vector3.new(0, 0, 1), "SPEED SHOP", rgb(255, 218, 48), rgb(255, 255, 255), rgb(255, 238, 86), rgb(118, 212, 255), true)
	buildMachine(folder, "SellMachine", Vector3.new(104, 0, shopZ), Vector3.new(0, 0, 1), "SELL MACHINE", rgb(86, 240, 126), "coin")
end

-- PlotSpawns & TrainingStations ---------------------------------------------------
-- Horseshoe along the back and side cliffs with generous gaps between all adjacent plots,
-- 7-stud clearance from the cliffs, and wide separation from the shop line.
-- facing = direction from the base toward the courtyard; stationSide = local X side (-1 or +1) for the Practice Boulder.
local PLOTS = {
	{ pos = Vector3.new(-87, 0, -26), facing = Vector3.new(1, 0, 0), stationSide = -1 },
	{ pos = Vector3.new(-87, 0, 30), facing = Vector3.new(1, 0, 0), stationSide = -1 },
	{ pos = Vector3.new(-29, 0, 62), facing = Vector3.new(0, 0, -1), stationSide = -1 },
	{ pos = Vector3.new(29, 0, 62), facing = Vector3.new(0, 0, -1), stationSide = 1 },
	{ pos = Vector3.new(87, 0, 30), facing = Vector3.new(-1, 0, 0), stationSide = 1 },
	{ pos = Vector3.new(87, 0, -26), facing = Vector3.new(-1, 0, 0), stationSide = 1 },
}

-- Uniform starter look across all 6 bases (SmoothPlastic candy style)
local STARTER_FLOOR_COLOR = rgb(142, 234, 98)
local STARTER_RAIL_COLOR = rgb(246, 224, 182)
local STARTER_POST_COLOR = rgb(188, 134, 82)

-- Fence run between two local (x, z) points of the plot, along X or Z only.
local function fenceRun(model: Model, o: CFrame, ax: number, az: number, bx: number, bz: number)
	local len = math.abs(bx - ax) + math.abs(bz - az)
	local mx, mz = (ax + bx) / 2, (az + bz) / 2
	local rot = if math.abs(bx - ax) > 0.01 then 0 else math.pi / 2
	local base = o * CFrame.new(mx, PLOT_FLOOR_TOP, mz) * CFrame.Angles(0, rot, 0)
	makePart(model, "RailLow", Vector3.new(len, 0.5, 0.4), base * CFrame.new(0, 1.1, 0), STARTER_RAIL_COLOR, M.SmoothPlastic)
	makePart(model, "RailHigh", Vector3.new(len, 0.5, 0.4), base * CFrame.new(0, 2.3, 0), STARTER_RAIL_COLOR, M.SmoothPlastic)
	local posts = math.max(1, math.floor(len / 4))
	for i = 0, posts do
		local x = -len / 2 + len * i / posts
		makePart(model, "FencePost", Vector3.new(0.8, 3.4, 0.8), base * CFrame.new(x, 1.7, 0), STARTER_POST_COLOR, M.SmoothPlastic)
	end
end

local function buildPlots()
	local folder = newFolder("PlotSpawns", workspace)
	local half = PLOT_SIZE / 2

	for i, def in PLOTS do
		local o = CFrame.lookAt(def.pos, def.pos + def.facing) -- front (-Z local) = courtyard side

		local model = Instance.new("Model")
		model.Name = "Plot_" .. i

		-- plot floor: bottom Y = 0.0, top Y = 0.3
		local base = makePart(model, "Base", Vector3.new(PLOT_SIZE, PLOT_FLOOR_TOP, PLOT_SIZE), o * CFrame.new(0, PLOT_FLOOR_TOP / 2, 0), STARTER_FLOOR_COLOR, M.SmoothPlastic)
		model.PrimaryPart = base

		-- uniform starter fence, wide entrance (16 studs) on the courtyard side
		fenceRun(model, o, -half, half, half, half) -- back
		fenceRun(model, o, -half, -half, -half, half) -- left
		fenceRun(model, o, half, -half, half, half) -- right
		fenceRun(model, o, -half, -half, -8, -half) -- front left
		fenceRun(model, o, 8, -half, half, -half) -- front right

		-- entrance arch + OwnerSign (rests on plot floor Y = 0.3)
		makePart(model, "ArchLeft", Vector3.new(1.4, 9, 1.4), o * CFrame.new(-8.7, PLOT_FLOOR_TOP + 4.5, -half), STARTER_POST_COLOR, M.SmoothPlastic)
		makePart(model, "ArchRight", Vector3.new(1.4, 9, 1.4), o * CFrame.new(8.7, PLOT_FLOOR_TOP + 4.5, -half), STARTER_POST_COLOR, M.SmoothPlastic)
		makePart(model, "ArchBeam", Vector3.new(19, 1, 1.4), o * CFrame.new(0, PLOT_FLOOR_TOP + 9.5, -half), STARTER_RAIL_COLOR, M.SmoothPlastic)
		local board = makePart(model, "OwnerSign", Vector3.new(14, 3.4, 0.6), o * CFrame.new(0, PLOT_FLOOR_TOP + 11.7, -half), rgb(32, 34, 46), M.SmoothPlastic)
		addSignText(board, Enum.NormalId.Front, "EMPTY BASE", rgb(255, 255, 255))

		model:SetAttribute("PlotIndex", i)
		model:SetAttribute("OwnerUserId", 0)
		model.Parent = folder
	end
end

local function addTrainingBillboard(adornee: Part)
	local board = Instance.new("BillboardGui")
	board.Name = "TrainingLabel"
	board.Adornee = adornee
	board.Size = UDim2.fromOffset(170, 38)
	board.StudsOffsetWorldSpace = Vector3.new(0, 4.6, 0)
	board.AlwaysOnTop = true
	board.MaxDistance = 120

	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.Text = "TRAINING"
	text.TextScaled = true
	text.TextColor3 = rgb(255, 255, 255)
	text.TextStrokeTransparency = 0
	text.Parent = board

	board.Parent = adornee
end

local function addTrainingSparks(boulder: Part)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "TrainingSparks"
	sparks.Enabled = false
	sparks.Rate = 24
	sparks.Lifetime = NumberRange.new(0.35, 0.7)
	sparks.Speed = NumberRange.new(6, 14)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.Acceleration = Vector3.new(0, -18, 0)
	sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(255, 245, 140)),
		ColorSequenceKeypoint.new(0.5, rgb(80, 225, 255)),
		ColorSequenceKeypoint.new(1, rgb(255, 255, 255)),
	})
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.LightEmission = 0.8
	sparks.Parent = boulder
end

local function buildTrainingStations()
	local folder = newFolder("TrainingStations", workspace)
	local half = PLOT_SIZE / 2
	local stoneDark = rgb(104, 112, 130)
	local stoneLight = rgb(146, 154, 172)
	local wood = rgb(184, 128, 76)
	local rockMain = rgb(116, 124, 142)
	local rockAlt = rgb(94, 102, 120)
	local crackGlow = rgb(80, 232, 255)

	for i, def in PLOTS do
		local plotCf = CFrame.lookAt(def.pos, def.pos + def.facing)
		-- Positioned outside the plot with extra clearance from the entrance, facing the courtyard (-Z local)
		local so = plotCf * CFrame.new(def.stationSide * 15.0, 0, -half - 13.0)

		local model = Instance.new("Model")
		model.Name = "Training_" .. i

		-- Minimalist circular stone standing pad right in front of the Practice Boulder (top Y = 0.15, zero Z-fighting)
		local padOrigin = so * CFrame.new(0, 0, 1.3)
		local rim = makePart(
			model,
			"TrainingPadRim",
			Vector3.new(PAD_RIM_HEIGHT, PAD_RIM_DIAMETER, PAD_RIM_DIAMETER),
			padOrigin * CFrame.new(0, PAD_RIM_HEIGHT / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
			rgb(196, 198, 206),
			M.SmoothPlastic
		)
		rim.Shape = Enum.PartType.Cylinder
		rim.CanCollide = false
		rim.CanQuery = false
		rim.CanTouch = false

		local pad = makePart(
			model,
			"TrainingPad",
			Vector3.new(PAD_HEIGHT, PAD_DIAMETER, PAD_DIAMETER),
			padOrigin * CFrame.new(0, PAD_HEIGHT / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
			rgb(232, 228, 218),
			M.SmoothPlastic
		)
		pad.Shape = Enum.PartType.Cylinder
		pad.CanCollide = true
		CollectionService:AddTag(pad, PAD_TAG)
		model.PrimaryPart = pad

		-- Wooden-stone pedestal straight in front of the player (toward the courtyard, -Z local)
		local ped = so * CFrame.new(0, 0, -3.2) * CFrame.Angles(0, math.pi, 0)
		makePart(model, "PedestalBase", Vector3.new(5.4, 0.8, 5.4), ped * CFrame.new(0, 0.4, 0), stoneDark, M.SmoothPlastic)
		makePart(model, "PedestalTimber", Vector3.new(4.4, 1.2, 4.4), ped * CFrame.new(0, 1.4, 0), wood, M.SmoothPlastic)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				makePart(model, "PedestalPost", Vector3.new(0.7, 1.3, 0.7), ped * CFrame.new(sx * 2.1, 1.4, sz * 2.1), stoneLight, M.SmoothPlastic)
			end
		end
		makePart(model, "PedestalTop", Vector3.new(5.0, 0.4, 5.0), ped * CFrame.new(0, 2.2, 0), stoneLight, M.SmoothPlastic)

		-- Cracked, angular Practice Boulder with subtle glowing cracks + disabled sparks
		local boulderCf = ped * CFrame.new(0, 4.0, 0) * CFrame.Angles(0.08, 0.35, -0.06)
		local boulder = makePart(model, "Boulder", Vector3.new(3.6, 3.4, 3.5), boulderCf, rockMain, M.SmoothPlastic)
		makePart(model, "BoulderChunkA", Vector3.new(2.2, 2.0, 2.2), boulderCf * CFrame.new(-1.3, -0.5, 0.7) * CFrame.Angles(0.25, 0.4, 0.2), rockAlt, M.SmoothPlastic)
		makePart(model, "BoulderChunkB", Vector3.new(2.0, 2.2, 1.9), boulderCf * CFrame.new(1.3, -0.3, -0.6) * CFrame.Angles(-0.2, -0.3, -0.25), rockAlt, M.SmoothPlastic)
		makePart(model, "BoulderChunkC", Vector3.new(2.1, 1.5, 2.0), boulderCf * CFrame.new(0.1, 1.5, 0.1) * CFrame.Angles(0.15, 0.6, -0.1), rockMain, M.SmoothPlastic)

		-- Glowing cracks across the front (facing the player) and sides of the boulder
		local crackA = makePart(model, "BoulderCrackA", Vector3.new(0.22, 2.2, 0.22), boulderCf * CFrame.new(-0.35, 0.1, -1.72) * CFrame.Angles(0, 0, 0.32), crackGlow, M.Neon)
		local crackB = makePart(model, "BoulderCrackB", Vector3.new(0.2, 1.5, 0.2), boulderCf * CFrame.new(0.6, -0.2, -1.7) * CFrame.Angles(0, 0, -0.45), crackGlow, M.Neon)
		local crackC = makePart(model, "BoulderCrackC", Vector3.new(0.2, 1.6, 0.2), boulderCf * CFrame.new(1.74, 0.2, 0.1) * CFrame.Angles(0.35, 0, 0), crackGlow, M.Neon)
		crackA.CanCollide = false
		crackB.CanCollide = false
		crackC.CanCollide = false

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TrainPrompt"
		prompt.ActionText = "Train"
		prompt.ObjectText = ""
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = boulder

		addTrainingSparks(boulder)
		addTrainingBillboard(boulder)

		model:SetAttribute("PlotIndex", i)
		model:SetAttribute("OwnerUserId", 0)
		model:SetAttribute("IsInUse", false)
		model.Parent = folder
	end
end

-- MeteorZones -----------------------------------------------------------------------
-- Closed ravine from the Safe Zone line toward -Z; one biome per MeteorConfig.Zones entry.

local function buildZoneDecor(model: Model, zone: MeteorConfig.Zone, zStart: number, zCenter: number)
	local folder = subFolder("Decor", model)
	local style = decorStyles[zone.DecorStyle] or decorStyles.Meadow
	for _, side in { -1, 1 } do
		local rng = Random.new(zone.Index * 1000 + (if side < 0 then 1 else 2))
		-- along the cliff foot (outside the meteor spawn area, hugging the ravine edges)
		local ground = 12
		for k = 1, ground do
			local z = zStart - 5 - (k - 0.5) / ground * (ZONE_L - 10) + rng:NextNumber(-1, 1)
			style(folder, Vector3.new(side * rng:NextNumber(OPEN_HALF - 3.4, OPEN_HALF - 1.6), 0, z), rng, zone, 1)
		end
		-- on top of the cliffs
		local top = 10
		for k = 1, top do
			local z = zStart - (k - 0.5) / top * ZONE_L + rng:NextNumber(-1.5, 1.5)
			style(folder, Vector3.new(side * rng:NextNumber(OPEN_HALF + 2, OPEN_HALF + RAVINE_WALL_T - 2), WALL_H, z), rng, zone, 1.6)
		end
		wallExtras(folder, zone, side, zStart, rng)
	end

	-- Moderately scattered blocky candy props on the zone floor (with obstacle clearance for meteors)
	buildFieldDecor(model, folder, zone, zCenter)
end

local function buildZone(parent: Instance, zone: MeteorConfig.Zone, i: number)
	local zStart = ZONE_START_Z - (i - 1) * ZONE_L -- entrance edge (closest to spawn)
	local zCenter = zStart - ZONE_L / 2
	local theme = WALL_THEMES[zone.DecorStyle] or WALL_THEMES.Meadow

	local model = Instance.new("Model")
	model.Name = "Zone_" .. i
	model:SetAttribute("Zone", i)
	model:SetAttribute("Biome", zone.Name)
	model:SetAttribute("MinX", -ZONE_W / 2)
	model:SetAttribute("MaxX", ZONE_W / 2)
	model:SetAttribute("MinZ", zStart - ZONE_L)
	model:SetAttribute("MaxZ", zStart)

	-- Invisible bounding Floor reference (top Y = 0.0) used by MeteorSpawner & client zone detection.
	-- Transparency = 1 guarantees zero Z-fighting with the visible checkerboard tiles.
	local floor = makePart(model, "Floor", Vector3.new(ZONE_W, 1, ZONE_L), CFrame.new(0, -0.5, zCenter), zone.FloorColor, M.SmoothPlastic)
	floor.Transparency = 1
	floor.CanCollide = false
	floor.CanQuery = false
	floor.CanTouch = false
	model.PrimaryPart = floor

	-- Non-overlapping checkerboard floor tiles (top Y = 0.0, SmoothPlastic)
	local tilesFolder = subFolder("FloorTiles", model)
	local tileW = ZONE_W / ZONE_TILE_COLS -- 13 studs
	local tileL = ZONE_L / ZONE_TILE_ROWS -- 15 studs
	for ix = 0, ZONE_TILE_COLS - 1 do
		for iz = 0, ZONE_TILE_ROWS - 1 do
			local c = if (ix + iz) % 2 == 0 then zone.FloorColor else zone.FloorColorAlt
			local tx = -ZONE_W / 2 + tileW / 2 + ix * tileW
			local tz = zStart - tileL / 2 - iz * tileL
			makePart(tilesFolder, "Tile", Vector3.new(tileW, 1, tileL), CFrame.new(tx, -0.5, tz), c, zone.FloorMaterial)
		end
	end

	-- invisible area used by the meteor spawner: kept well inside the floor
	local area = makePart(model, "SpawnArea", Vector3.new(ZONE_W - 10, 1, ZONE_L - 6), CFrame.new(0, -0.5, zCenter), zone.AccentColor, nil)
	area.Transparency = 1
	area.CanCollide = false
	area.CanQuery = false
	area.CanTouch = false

	-- border strip at the zone entrance + glowing edges (top Y = 0.15, non-overlapping)
	local strip = makePart(model, "EntranceStrip", Vector3.new(ZONE_W, 0.15, 1.5), CFrame.new(0, 0.075, zStart - 0.75), zone.AccentColor, zone.AccentMaterial)
	strip.CanCollide = false
	for _, side in { -1, 1 } do
		local edgeColor = if zone.DecorStyle == "Void" and side == 1 then rgb(60, 245, 255) else zone.AccentColor
		local glow = makePart(model, "EdgeGlow", Vector3.new(0.8, 0.15, ZONE_L - 1.5), CFrame.new(side * (OPEN_HALF - 5.5), 0.075, zCenter - 0.75), edgeColor, zone.AccentMaterial)
		glow.CanCollide = false
	end

	-- cliff walls on both sides, themed per biome
	local walls = subFolder("Walls", model)
	for _, side in { -1, 1 } do
		buildCliff(walls, "Cliff", Vector3.new(side * (OPEN_HALF + RAVINE_WALL_T / 2), 0, zCenter), Vector3.new(RAVINE_WALL_T, 0, ZONE_L), theme, Vector3.new(-side, 0, 0))
	end

	buildZoneDecor(model, zone, zStart, zCenter)

	model.Parent = parent
end

local function buildZones()
	local old = workspace:FindFirstChild("MeteorZones")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "MeteorZones"
	folder:SetAttribute("BarrierZ", ZONE_START_Z)
	folder:SetAttribute("BarrierWidth", OPENING)
	for i, zone in MeteorConfig.Zones do
		buildZone(folder, zone, i)
	end

	-- back wall closing the ravine behind the last zone
	local count = #MeteorConfig.Zones
	local last = MeteorConfig.Zones[count]
	local theme = WALL_THEMES[last.DecorStyle] or WALL_THEMES.Meadow
	local zEnd = ZONE_START_Z - count * ZONE_L
	local walls = subFolder("EndWall", folder)
	local width = (OPEN_HALF + RAVINE_WALL_T) * 2
	buildCliff(walls, "CliffEnd", Vector3.new(0, 0, zEnd - RAVINE_WALL_T / 2), Vector3.new(width, 0, RAVINE_WALL_T), theme, Vector3.new(0, 0, 1))
	folder.Parent = workspace
end

setupLighting()
buildSpawnZone()
buildPlots()
buildTrainingStations()
buildZones()
workspace:SetAttribute("MapReady", true)
