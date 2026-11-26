--!strict
-- Spacious, walled candy-style "simulator" map (SmoothPlastic visual overhaul).
-- Strict Y-top hierarchy (prevents Z-fighting):
--   Ground / biome floors: Y = 0.0  (non-overlapping checkerboard tiles)
--   Boundary / zone lines: Y = 0.15 (SafeLine, SafeZoneStrip, EntranceStrip, EdgeGlow, Void rings, TrainingPads)
--   Plot bases (1..6):     Y = 0.30
--   Shop glows:            Y = 0.20 (flat neon circles under shops & GroupReward)
-- The whole map is rebuilt on every server start. Everything is Anchored.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local PickaxeModel = require(Shared:WaitForChild("PickaxeModel"))
local TrainingConfig = require(Shared:WaitForChild("TrainingConfig"))
local BaseUpgradeConfig = require(Shared:WaitForChild("BaseUpgradeConfig"))

-- Clean up default Baseplate and any stray static test models/parts left in Workspace
-- (e.g. leftover golden statue/NPC models or scattered unanchored white blocks near 0,0,0).
local KEEP_WORKSPACE_NAMES: { [string]: boolean } = {
	Terrain = true,
	Camera = true,
	SpawnZone = true,
	PlotSpawns = true,
	TrainingStations = true,
	MeteorZones = true,
	ActiveMeteors = true,
	MeteorShowerBarrier = true,
	BaseGooberFX = true,
	ClientMeteorDebris = true,
	ClientHatchFX = true,
	ClientIncubatorFX = true,
	ClientTutorialFX = true,
}

local function isPlayerCharacter(inst: Instance): boolean
	if not inst:IsA("Model") then
		return false
	end
	if Players:GetPlayerFromCharacter(inst) ~= nil then
		return true
	end
	if inst:FindFirstChildOfClass("Humanoid") and Players:FindFirstChild(inst.Name) then
		return true
	end
	return false
end

local function cleanupStrayWorkspaceObjects()
	for _, child in workspace:GetChildren() do
		if KEEP_WORKSPACE_NAMES[child.Name] then
			continue
		end
		if child:IsA("Terrain") or child:IsA("Camera") then
			continue
		end
		if isPlayerCharacter(child) then
			continue
		end
		if child:IsA("BasePart") or child:IsA("Model") or child:IsA("Accessory") or child:IsA("Folder") then
			child:Destroy()
		end
	end
end

cleanupStrayWorkspaceObjects()
task.defer(cleanupStrayWorkspaceObjects)

-- Layout ---------------------------------------------------------------------
local WALL_H = 32
local CAP_H = 3
local COURT_HALF_X = 150 -- extended +35 studs on -X/+X behind side plots (300 wide)
local COURT_MIN_Z = -90 -- front edge (Zone 1 entrance & shops stay fixed here)
local COURT_MAX_Z = 130 -- extended +40 studs behind back plots (220 deep)
local COURT_WALL_T = 10
local OPENING = 156 -- passage on the -Z side == ravine width
local OPEN_HALF = OPENING / 2
local RAVINE_WALL_T = 12

local ZONE_W = OPENING -- 156 (12 cols x 13 studs)
local ZONE_L = 105 -- 105 (7 rows x 15 studs)
local ZONE_TILE_COLS = 12
local ZONE_TILE_ROWS = 7
local ZONE_START_Z = COURT_MIN_Z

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

local function addCorner(parent: Instance, radius: UDim): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
	return c
end

local function makeFloatingBillboard(adornee: BasePart, name: string, offsetY: number, size: UDim2, maxDist: number?): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Name = name
	bb.Adornee = adornee
	bb.Size = size
	bb.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = maxDist or 180
	bb.ResetOnSpawn = false
	bb.Parent = adornee
	return bb
end

local function addOutlinedText(
	parent: Instance,
	text: string,
	color: Color3,
	font: Enum.Font,
	size: UDim2,
	pos: UDim2,
	strokeThickness: number?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Size = size
	lbl.Position = pos
	lbl.BackgroundTransparency = 1
	lbl.Font = font
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextScaled = true
	lbl.Parent = parent

	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(14, 18, 26)
	stroke.Thickness = strokeThickness or 4
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = lbl

	return lbl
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

-- Flat glowing neon circle lying on the ground at Y = 0.2 (CanCollide = false, zero Z-fighting).
local function buildGroundGlowCircle(parent: Instance, groundCf: CFrame, diameter: number, color: Color3)
	-- Outer ring: bottom Y = 0.04, top Y = 0.20
	local outerH = 0.16
	local outer = makePart(
		parent,
		"GlowCircleOuter",
		Vector3.new(outerH, diameter + 1.4, diameter + 1.4),
		groundCf * CFrame.new(0, 0.04 + outerH / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		M.Neon
	)
	outer.Shape = Enum.PartType.Cylinder
	outer.Transparency = 0.12
	outer.CanCollide = false
	outer.CanQuery = false
	outer.CanTouch = false

	-- Inner disc: bottom Y = 0.08, top Y = 0.22 (slightly offset from outer to prevent Z-fighting)
	local innerH = 0.14
	local inner = makePart(
		parent,
		"GlowCircle",
		Vector3.new(innerH, diameter - 1.2, diameter - 1.2),
		groundCf * CFrame.new(0, 0.08 + innerH / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		color:Lerp(Color3.new(1, 1, 1), 0.35),
		M.Neon
	)
	inner.Shape = Enum.PartType.Cylinder
	inner.Transparency = 0.24
	inner.CanCollide = false
	inner.CanQuery = false
	inner.CanTouch = false
end

-- Cliff walls (vibrant cartoon checkerboard SmoothPlastic) ----------------------
type WallTheme = {
	ColorA: Color3,
	ColorB: Color3,
	Material: Enum.Material,
	CapColor: Color3,
	CapMaterial: Enum.Material,
}

local WALL_THEMES: { [string]: WallTheme } = {
	Meadow = {
		ColorA = rgb(200, 140, 84),
		ColorB = rgb(172, 114, 64),
		Material = M.SmoothPlastic,
		CapColor = rgb(108, 224, 70),
		CapMaterial = M.SmoothPlastic,
	},
	Desert = {
		ColorA = rgb(248, 150, 74),
		ColorB = rgb(220, 120, 52),
		Material = M.SmoothPlastic,
		CapColor = rgb(255, 206, 98),
		CapMaterial = M.SmoothPlastic,
	},
	Frost = {
		ColorA = rgb(110, 224, 248),
		ColorB = rgb(72, 194, 228),
		Material = M.SmoothPlastic,
		CapColor = rgb(248, 252, 255),
		CapMaterial = M.SmoothPlastic,
	},
	Volcano = {
		ColorA = rgb(70, 56, 84),
		ColorB = rgb(46, 36, 58),
		Material = M.SmoothPlastic,
		CapColor = rgb(78, 62, 92),
		CapMaterial = M.SmoothPlastic,
	},
	Void = {
		ColorA = rgb(84, 42, 148),
		ColorB = rgb(52, 24, 102),
		Material = M.SmoothPlastic,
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

-- Blocky checkerboard cliff: non-overlapping ~10-12 stud tiles + overhanging thematic cap.
-- `size` Y is ignored; walls span Y = -1 .. WALL_H with zero Z-fighting.
local function buildCliff(parent: Instance, name: string, center: Vector3, size: Vector3, theme: WallTheme, inward: Vector3?)
	local bodyH = WALL_H - CAP_H + 1 -- 30 studs (Y = -1 .. 29)
	local rows = 3 -- 10 studs per vertical row
	local rowH = bodyH / rows
	local alongX = size.X >= size.Z
	local span = if alongX then size.X else size.Z
	local cols = math.max(1, math.round(span / 11))
	local tileSpan = span / cols

	for iy = 0, rows - 1 do
		local cy = -1 + (iy + 0.5) * rowH
		for ix = 0, cols - 1 do
			local color = if (ix + iy) % 2 == 0 then theme.ColorA else theme.ColorB
			local offset = -span / 2 + (ix + 0.5) * tileSpan
			local tileSize = if alongX
				then Vector3.new(tileSpan, rowH, size.Z)
				else Vector3.new(size.X, rowH, tileSpan)
			local tileCenter = if alongX
				then Vector3.new(center.X + offset, cy, center.Z)
				else Vector3.new(center.X, cy, center.Z + offset)
			makePart(parent, name, tileSize, CFrame.new(tileCenter), color, theme.Material)
		end
	end

	local capY = WALL_H - CAP_H / 2
	local s, c = inwardGrow(Vector3.new(size.X, CAP_H, size.Z), Vector3.new(center.X, capY, center.Z), inward, 1)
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

local function buildMeadowTree(f: Folder, base: CFrame, k: number, solid: boolean, heightMul: number?)
	local hm = heightMul or 1
	local trunkH = 5.2 * k * hm
	local trunkFn = if solid then solidProp else function(p, _, s, cf, c, m) return blk(p, s, cf, c, m) end
	trunkFn(f, "TreeTrunk", Vector3.new(1.5 * k, trunkH, 1.5 * k), base * CFrame.new(0, trunkH / 2, 0), rgb(164, 104, 60), M.SmoothPlastic)
	blk(f, Vector3.new(5.6, 3.2, 5.6) * k, base * CFrame.new(0, trunkH + 1.4 * k, 0), rgb(64, 206, 78), M.SmoothPlastic)
	blk(f, Vector3.new(3.6, 2.6, 3.6) * k, base * CFrame.new(0, trunkH + 4.1 * k, 0), rgb(98, 232, 92), M.SmoothPlastic)
end

-- Small, non-colliding grass tuft sitting cleanly on `base` (Y = surface top, zero Z-fighting).
local function buildGrassTuft(parent: Instance, base: CFrame, rng: Random, scale: number?)
	local k = scale or 1
	local blades = rng:NextInteger(3, 5)
	for _ = 1, blades do
		local ox = rng:NextNumber(-0.85, 0.85) * k
		local oz = rng:NextNumber(-0.85, 0.85) * k
		local h = rng:NextNumber(0.65, 1.25) * k
		local w = rng:NextNumber(0.24, 0.34) * k
		local col = if rng:NextInteger(1, 2) == 1 then rgb(76, 204, 62) else rgb(102, 224, 76)
		blk(
			parent,
			Vector3.new(w, h, w),
			base * CFrame.new(ox, h / 2, oz) * CFrame.Angles(rng:NextNumber(-0.18, 0.18), rng:NextNumber(0, math.pi), rng:NextNumber(-0.18, 0.18)),
			col,
			M.SmoothPlastic
		)
	end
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
	if pick <= 3 then
		buildMeadowTree(f, base, k, false, rng:NextNumber(0.85, 1.3))
	elseif pick == 4 then -- candy bush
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

-- 1. FuseMachine: candy purple-dark 3D machine with 3 top glass/neon capsules, colorful pipes into a central
-- fusion chamber, spinning 3D mystery orb above roof, outlined "⚗️ FUSE MACHINE" sign, and glowing FuseMachinePad.
local function buildFuseMachine(parent: Instance, pos: Vector3, faceDir: Vector3)
	local model = Instance.new("Model")
	model.Name = "FuseMachine"
	-- Local -Z = front (toward courtyard), Local +X = viewer's left, Local -X = viewer's right
	local o = CFrame.lookAt(pos, pos + faceDir)

	local darkChassis = rgb(34, 28, 52)
	local deepPurple = rgb(58, 36, 94)
	local brightPurple = rgb(134, 56, 218)
	local candyMagenta = rgb(238, 62, 198)
	local neonPink = rgb(255, 86, 218)
	local neonViolet = rgb(196, 76, 255)
	local neonCyan = rgb(72, 232, 255)
	local neonLime = rgb(88, 255, 118)
	local trimDark = rgb(24, 20, 38)
	local glassTint = rgb(224, 204, 255)

	-- Stepped heavy dark-purple base & main candy housing
	local base = makePart(model, "Base", Vector3.new(13.2, 1.3, 9.2), o * CFrame.new(0, 0.65, 0.2), darkChassis, M.SmoothPlastic)
	makePart(model, "BaseTrim", Vector3.new(13.6, 0.4, 9.6), o * CFrame.new(0, 1.45, 0.2), neonViolet, M.Neon)
	makePart(model, "Body", Vector3.new(12.2, 8.8, 7.6), o * CFrame.new(0, 6.0, 0.4), deepPurple, M.SmoothPlastic)
	makePart(model, "TopDeck", Vector3.new(12.8, 0.9, 8.2), o * CFrame.new(0, 10.85, 0.4), darkChassis, M.SmoothPlastic)
	makePart(model, "TopNeonTrim", Vector3.new(13.0, 0.28, 8.4), o * CFrame.new(0, 11.42, 0.4), candyMagenta, M.Neon)

	-- Corner candy pillars on front corners
	for _, sx in { -5.7, 5.7 } do
		makePart(model, "FrontPillar", Vector3.new(1.3, 9.2, 1.3), o * CFrame.new(sx, 6.0, -3.55), brightPurple, M.SmoothPlastic)
		local strip = makePart(model, "PillarNeon", Vector3.new(0.32, 8.2, 0.32), o * CFrame.new(sx, 6.0, -4.25), neonPink, M.Neon)
		strip.CanCollide = false
	end

	-- 3 Glass/Neon Capsules on top (Slot 1, Slot 2, Slot 3) + colorful pipes leading into central fusion chamber
	local capsuleSpecs = {
		{ x = 3.8, coreCol = neonCyan, pipeCol = neonCyan },
		{ x = 0.0, coreCol = neonLime, pipeCol = neonLime },
		{ x = -3.8, coreCol = neonPink, pipeCol = neonPink },
	}
	for idx, spec in capsuleSpecs do
		-- Capsule pedestal & cap
		makePart(model, "CapBase_" .. idx, Vector3.new(2.5, 0.55, 2.5), o * CFrame.new(spec.x, 11.75, -0.3), trimDark, M.SmoothPlastic)
		local capRing = makePart(model, "CapRing_" .. idx, Vector3.new(0.24, 2.55, 2.55), o * CFrame.new(spec.x, 12.1, -0.3) * CFrame.Angles(0, 0, math.pi / 2), spec.coreCol, M.Neon)
		capRing.Shape = Enum.PartType.Cylinder
		capRing.CanCollide = false

		-- Translucent glass cylinder
		local glass = makePart(model, "CapsuleGlass_" .. idx, Vector3.new(3.2, 2.2, 2.2), o * CFrame.new(spec.x, 13.7, -0.3) * CFrame.Angles(0, 0, math.pi / 2), glassTint, M.SmoothPlastic)
		glass.Shape = Enum.PartType.Cylinder
		glass.Transparency = 0.58
		glass.Reflectance = 0.15

		-- Glowing inner energy core inside each capsule
		local innerCore = makePart(model, "CapsuleCore_" .. idx, Vector3.new(1.1, 1.1, 1.1), o * CFrame.new(spec.x, 13.7, -0.3), spec.coreCol, M.Neon)
		innerCore.Shape = Enum.PartType.Ball
		innerCore.CanCollide = false

		-- Top dome cap
		makePart(model, "CapTop_" .. idx, Vector3.new(2.4, 0.55, 2.4), o * CFrame.new(spec.x, 15.5, -0.3), darkChassis, M.SmoothPlastic)
		local dome = makePart(model, "CapDome_" .. idx, Vector3.new(1.5, 0.5, 1.5), o * CFrame.new(spec.x, 15.9, -0.3), brightPurple, M.SmoothPlastic)
		dome.Shape = Enum.PartType.Ball

		-- Colorful front pipes dropping from each capsule down into the central fusion chamber
		makePart(model, "PipeDrop_" .. idx, Vector3.new(0.75, 2.3, 0.75), o * CFrame.new(spec.x, 10.6, -3.55), trimDark, M.SmoothPlastic)
		local pipeNeon = makePart(model, "PipeNeon_" .. idx, Vector3.new(0.42, 2.1, 0.42), o * CFrame.new(spec.x, 10.6, -3.82), spec.pipeCol, M.Neon)
		pipeNeon.CanCollide = false

		if math.abs(spec.x) > 0.1 then
			-- Horizontal feeder pipe into center manifold
			local midX = spec.x * 0.5
			local span = math.abs(spec.x)
			makePart(model, "PipeHoriz_" .. idx, Vector3.new(span + 0.5, 0.7, 0.7), o * CFrame.new(midX, 9.6, -3.55), trimDark, M.SmoothPlastic)
			local hNeon = makePart(model, "PipeHorizNeon_" .. idx, Vector3.new(span + 0.2, 0.36, 0.36), o * CFrame.new(midX, 9.6, -3.82), spec.pipeCol, M.Neon)
			hNeon.CanCollide = false
		end
	end

	-- Central vertical feed pipe into the Fusion Chamber
	makePart(model, "CenterFeedPipe", Vector3.new(1.1, 1.4, 0.9), o * CFrame.new(0, 8.85, -3.6), trimDark, M.SmoothPlastic)
	local feedGlow = makePart(model, "CenterFeedGlow", Vector3.new(0.62, 1.25, 0.45), o * CFrame.new(0, 8.85, -3.92), neonLime, M.Neon)
	feedGlow.CanCollide = false

	-- Central Fusion Chamber on front face (bezel + dark glowing core + "?" display)
	makePart(model, "ChamberHousing", Vector3.new(7.6, 6.2, 1.8), o * CFrame.new(0, 5.2, -3.95), darkChassis, M.SmoothPlastic)
	makePart(model, "ChamberRim", Vector3.new(7.0, 5.6, 0.35), o * CFrame.new(0, 5.2, -4.9), candyMagenta, M.Neon)
	local chamberScreen = makePart(model, "ChamberScreen", Vector3.new(6.1, 4.7, 0.28), o * CFrame.new(0, 5.2, -5.12), rgb(28, 22, 48), M.SmoothPlastic)

	local chamberLight = Instance.new("PointLight")
	chamberLight.Color = neonViolet
	chamberLight.Brightness = 1.6
	chamberLight.Range = 14
	chamberLight.Parent = chamberScreen

	local screenGui = Instance.new("SurfaceGui")
	screenGui.Name = "QuestionScreenGui"
	screenGui.Face = Enum.NormalId.Front
	screenGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	screenGui.CanvasSize = Vector2.new(360, 280)
	screenGui.LightInfluence = 0
	screenGui.Parent = chamberScreen

	local qLabel = Instance.new("TextLabel")
	qLabel.Size = UDim2.fromScale(1, 1)
	qLabel.BackgroundTransparency = 1
	qLabel.Font = Enum.Font.FredokaOne
	qLabel.Text = "?"
	qLabel.TextColor3 = rgb(255, 118, 232)
	qLabel.TextScaled = true
	qLabel.Parent = screenGui

	local qStroke = Instance.new("UIStroke")
	qStroke.Color = rgb(14, 10, 24)
	qStroke.Thickness = 7
	qStroke.LineJoinMode = Enum.LineJoinMode.Round
	qStroke.Parent = qLabel

	-- Rotating 3D Mystery Orb floating above the roof (animated client-side at 60 FPS)
	local orbModel = Instance.new("Model")
	orbModel.Name = "RoofMysteryOrb"
	local orbOrigin = o * CFrame.new(0, 18.2, -0.3)

	local orbCore = makePart(orbModel, "OrbCore", Vector3.one * 2.5, orbOrigin, neonViolet, M.Neon)
	orbCore.Shape = Enum.PartType.Ball
	local orbShell = makePart(orbModel, "OrbShell", Vector3.one * 3.05, orbOrigin, neonPink, M.Neon)
	orbShell.Shape = Enum.PartType.Ball
	orbShell.Transparency = 0.62

	-- Orbiting candy energy ring around the mystery orb
	local ringTilt = CFrame.Angles(math.rad(25), 0, math.rad(-18))
	local ringRadius = 2.15
	for i = 0, 7 do
		local ang = i * (math.pi * 2 / 8)
		local segCf = orbOrigin * ringTilt * CFrame.new(math.cos(ang) * ringRadius, 0, math.sin(ang) * ringRadius) * CFrame.Angles(0, -ang, 0)
		local segCol = if i % 2 == 0 then neonCyan else rgb(255, 224, 72)
		makePart(orbModel, "OrbRingSeg", Vector3.new(0.24, 0.24, 1.85), segCf, segCol, M.Neon)
	end

	for _, desc in orbModel:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end
	orbModel.PrimaryPart = orbCore
	orbModel.Parent = model

	-- Clean outlined floating 3D sign above the rotating mystery orb (NO dark box)
	local signAnchor = makePart(model, "SignAnchor", Vector3.new(0.5, 0.5, 0.5), o * CFrame.new(0, 21.8, -0.4), darkChassis, M.SmoothPlastic)
	signAnchor.Transparency = 1
	signAnchor.CanCollide = false
	signAnchor.CanQuery = false
	signAnchor.CanTouch = false

	local bb = makeFloatingBillboard(signAnchor, "FuseBillboard", 0.6, UDim2.fromScale(18.0, 3.8), 210)
	addOutlinedText(bb, "⚗️ FUSE MACHINE", rgb(255, 128, 245), Enum.Font.FredokaOne, UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), 6)

	-- Flat glowing purple-pink trigger pad on the ground in front of the machine (zero Z-fighting)
	local padCenterCf = o * CFrame.new(0, 0, -7.8)
	local outerH = 0.14
	local outerRing = makePart(
		model,
		"FuseMachinePadOuter",
		Vector3.new(outerH, 10.6, 10.6),
		padCenterCf * CFrame.new(0, 0.04 + outerH / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		neonViolet,
		M.Neon
	)
	outerRing.Shape = Enum.PartType.Cylinder
	outerRing.Transparency = 0.12
	outerRing.CanCollide = false
	outerRing.CanQuery = false
	outerRing.CanTouch = false

	local innerH = 0.12
	local pad = makePart(
		model,
		"FuseMachinePad",
		Vector3.new(innerH, 8.6, 8.6),
		padCenterCf * CFrame.new(0, 0.10 + innerH / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		neonPink,
		M.Neon
	)
	pad.Shape = Enum.PartType.Cylinder
	pad.Transparency = 0.26
	pad.CanCollide = false
	pad.CanQuery = false
	pad.CanTouch = false

	local padLight = Instance.new("PointLight")
	padLight.Color = neonPink
	padLight.Brightness = 1.65
	padLight.Range = 14
	padLight.Parent = pad

	-- Floating purple-pink sparks rising from the pad (default built-in particle, zero rbxassetid)
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "PadSparkles"
	sparkles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, neonViolet),
		ColorSequenceKeypoint.new(0.5, neonPink),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
	sparkles.LightEmission = 1
	sparkles.LightInfluence = 0
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.24),
		NumberSequenceKeypoint.new(0.6, 0.32),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.7, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparkles.Lifetime = NumberRange.new(0.9, 1.55)
	sparkles.Rate = 14
	sparkles.Speed = NumberRange.new(1.8, 3.4)
	sparkles.EmissionDirection = Enum.NormalId.Right -- Cylinder local +X points world +Y after Z=90deg rotation
	sparkles.SpreadAngle = Vector2.new(20, 20)
	sparkles.Parent = pad

	model.PrimaryPart = base
	model.Parent = parent
end

-- Candy 3D Sell Shop stall: green-and-gold theme, green-white striped awning, blocky candy seller NPC,
-- spinning 3D cash & gold coin stack above roof, outlined "💰 SELL SHOP" sign, and glowing SellShopPad.
local function buildSellShopStall(parent: Instance, pos: Vector3, faceDir: Vector3)
	local model = Instance.new("Model")
	model.Name = "SellShop"
	local o = CFrame.lookAt(pos, pos + faceDir) -- local -Z = front toward courtyard

	local pillarGreen = rgb(36, 174, 72)
	local counterBody = rgb(24, 128, 54)
	local counterTop = rgb(238, 255, 240)
	local goldTrim = rgb(255, 206, 48)
	local stripeGreen = rgb(58, 214, 72)
	local stripeWhite = rgb(255, 255, 255)
	local neonLime = rgb(92, 255, 72)
	local neonEmerald = rgb(38, 224, 92)

	-- 4 candy pillars (seated solidly at Y = 0)
	local postCoords = {
		{ "PostFrontLeft", 5.4, -2.1 },
		{ "PostFrontRight", -5.4, -2.1 },
		{ "PostBackLeft", 5.4, 2.4 },
		{ "PostBackRight", -5.4, 2.4 },
	}
	for _, pc in postCoords do
		makePart(model, pc[1] :: string, Vector3.new(0.95, 9.0, 0.95), o * CFrame.new(pc[2] :: number, 4.5, pc[3] :: number), pillarGreen, M.SmoothPlastic)
		makePart(model, (pc[1] :: string) .. "Base", Vector3.new(1.3, 0.55, 1.3), o * CFrame.new(pc[2] :: number, 0.275, pc[3] :: number), goldTrim, M.SmoothPlastic)
	end

	-- Candy green-and-gold counter + crisp mint-white top + golden trim + neon lime strip
	local counter = makePart(model, "Counter", Vector3.new(11.2, 3.1, 2.9), o * CFrame.new(0, 1.55, -1.2), counterBody, M.SmoothPlastic)
	makePart(model, "CounterTop", Vector3.new(12.2, 0.5, 3.6), o * CFrame.new(0, 3.35, -1.35), counterTop, M.SmoothPlastic)
	makePart(model, "CounterTrim", Vector3.new(11.6, 0.36, 0.32), o * CFrame.new(0, 2.55, -2.72), goldTrim, M.SmoothPlastic)
	local neonBar = makePart(model, "CounterNeon", Vector3.new(10.6, 0.22, 0.24), o * CFrame.new(0, 1.35, -2.70), neonLime, M.Neon)
	neonBar.CanCollide = false
	makePart(model, "BackRail", Vector3.new(10.8, 2.3, 0.48), o * CFrame.new(0, 1.15, 2.4), counterBody, M.SmoothPlastic)
	makePart(model, "TopCrossFront", Vector3.new(11.6, 0.58, 0.58), o * CFrame.new(0, 8.75, -2.1), pillarGreen, M.SmoothPlastic)
	makePart(model, "TopCrossBack", Vector3.new(11.6, 0.58, 0.58), o * CFrame.new(0, 9.45, 2.4), pillarGreen, M.SmoothPlastic)

	-- Slanted green-and-white striped awning (8 SmoothPlastic stripes) + hanging valance
	local awningWidth = 13.8
	local stripes = 8
	local stripeW = awningWidth / stripes
	for i = 0, stripes - 1 do
		local color = if i % 2 == 0 then stripeGreen else stripeWhite
		local lx = -awningWidth / 2 + stripeW / 2 + i * stripeW
		makePart(
			model,
			"AwningStripe_" .. (i + 1),
			Vector3.new(stripeW, 0.58, 7.8),
			o * CFrame.new(lx, 9.65, -0.3) * CFrame.Angles(math.rad(-11), 0, 0),
			color,
			M.SmoothPlastic
		)
		makePart(
			model,
			"AwningValance_" .. (i + 1),
			Vector3.new(stripeW, 1.3, 0.34),
			o * CFrame.new(lx, 8.35, -4.2),
			color,
			M.SmoothPlastic
		)
	end

	-- Blocky candy seller NPC behind the counter (animated gently on client)
	local npc = Instance.new("Model")
	npc.Name = "SellerNPC"
	local npcOrigin = o * CFrame.new(0, 0, 0.85) -- behind counter, facing -Z (courtyard)
	local skinColor = rgb(255, 218, 178)
	local shirtColor = rgb(44, 198, 78)
	local apronColor = rgb(250, 255, 248)
	local capColor = rgb(46, 206, 74)
	local capBrimColor = rgb(24, 142, 54)
	local eyeBlack = rgb(16, 16, 22)
	local eyeWhite = rgb(255, 255, 255)

	local torso = makePart(npc, "Torso", Vector3.new(2.1, 2.2, 1.2), npcOrigin * CFrame.new(0, 3.1, 0), shirtColor, M.SmoothPlastic)
	makePart(npc, "Apron", Vector3.new(1.5, 1.85, 0.16), npcOrigin * CFrame.new(0, 2.95, -0.62), apronColor, M.SmoothPlastic)
	makePart(npc, "ApronPocket", Vector3.new(0.95, 0.55, 0.08), npcOrigin * CFrame.new(0, 2.55, -0.71), goldTrim, M.SmoothPlastic)
	makePart(npc, "LegLeft", Vector3.new(0.85, 2.0, 0.95), npcOrigin * CFrame.new(0.52, 1.0, 0), rgb(38, 86, 56), M.SmoothPlastic)
	makePart(npc, "LegRight", Vector3.new(0.85, 2.0, 0.95), npcOrigin * CFrame.new(-0.52, 1.0, 0), rgb(38, 86, 56), M.SmoothPlastic)
	makePart(npc, "ArmLeft", Vector3.new(0.78, 1.9, 0.82), npcOrigin * CFrame.new(1.48, 3.25, -0.18) * CFrame.Angles(math.rad(-22), 0, math.rad(8)), skinColor, M.SmoothPlastic)
	makePart(npc, "ArmRight", Vector3.new(0.78, 1.9, 0.82), npcOrigin * CFrame.new(-1.48, 3.25, -0.18) * CFrame.Angles(math.rad(-22), 0, math.rad(-8)), skinColor, M.SmoothPlastic)

	local head = makePart(npc, "Head", Vector3.new(1.85, 1.85, 1.85), npcOrigin * CFrame.new(0, 5.18, 0), skinColor, M.SmoothPlastic)
	-- Cute black eyes with white sparkle highlights (on -Z face)
	makePart(npc, "EyeLeft", Vector3.new(0.28, 0.34, 0.12), npcOrigin * CFrame.new(0.42, 5.26, -0.92), eyeBlack, M.SmoothPlastic)
	makePart(npc, "EyeRight", Vector3.new(0.28, 0.34, 0.12), npcOrigin * CFrame.new(-0.42, 5.26, -0.92), eyeBlack, M.SmoothPlastic)
	makePart(npc, "EyeGlintLeft", Vector3.new(0.11, 0.11, 0.08), npcOrigin * CFrame.new(0.47, 5.36, -0.97), eyeWhite, M.Neon)
	makePart(npc, "EyeGlintRight", Vector3.new(0.11, 0.11, 0.08), npcOrigin * CFrame.new(-0.37, 5.36, -0.97), eyeWhite, M.Neon)
	makePart(npc, "BlushLeft", Vector3.new(0.26, 0.14, 0.08), npcOrigin * CFrame.new(0.64, 4.98, -0.92), rgb(255, 138, 168), M.SmoothPlastic)
	makePart(npc, "BlushRight", Vector3.new(0.26, 0.14, 0.08), npcOrigin * CFrame.new(-0.64, 4.98, -0.92), rgb(255, 138, 168), M.SmoothPlastic)
	makePart(npc, "Smile", Vector3.new(0.48, 0.12, 0.08), npcOrigin * CFrame.new(0, 4.86, -0.92), eyeBlack, M.SmoothPlastic)

	-- Green seller cap with visor & golden emblem
	makePart(npc, "CapCrown", Vector3.new(2.02, 0.72, 2.02), npcOrigin * CFrame.new(0, 6.32, 0.04), capColor, M.SmoothPlastic)
	makePart(npc, "CapBrim", Vector3.new(2.06, 0.24, 1.05), npcOrigin * CFrame.new(0, 6.02, -1.18), capBrimColor, M.SmoothPlastic)
	makePart(npc, "CapBadge", Vector3.new(0.42, 0.42, 0.16), npcOrigin * CFrame.new(0, 6.36, -0.98), goldTrim, M.Neon)

	for _, desc in npc:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end
	npc.PrimaryPart = torso
	npc.Parent = model
	head.Name = "Head"

	-- Spinning 3D stack of banknotes & golden coins mounted above the roof (animated on client)
	local cashStack = Instance.new("Model")
	cashStack.Name = "RoofCashStack"
	local stackOrigin = o * CFrame.new(0, 13.6, -0.4)
	local billGreen = rgb(62, 218, 86)
	local billDark = rgb(34, 168, 58)
	local billBand = rgb(255, 224, 72)
	local coinGold = rgb(255, 206, 38)
	local coinGlow = rgb(255, 236, 108)

	local stackCore = makePart(cashStack, "StackCore", Vector3.new(3.6, 0.52, 1.9), stackOrigin * CFrame.new(0, -0.55, 0), billGreen, M.SmoothPlastic)
	makePart(cashStack, "BillBand1", Vector3.new(0.75, 0.58, 1.98), stackOrigin * CFrame.new(0, -0.55, 0), billBand, M.SmoothPlastic)

	makePart(cashStack, "BillLayer2", Vector3.new(3.6, 0.52, 1.9), stackOrigin * CFrame.new(0.1, 0.02, 0) * CFrame.Angles(0, math.rad(14), 0), billDark, M.SmoothPlastic)
	makePart(cashStack, "BillBand2", Vector3.new(0.75, 0.58, 1.98), stackOrigin * CFrame.new(0.1, 0.02, 0) * CFrame.Angles(0, math.rad(14), 0), billBand, M.SmoothPlastic)

	makePart(cashStack, "BillLayer3", Vector3.new(3.6, 0.52, 1.9), stackOrigin * CFrame.new(-0.08, 0.58, 0) * CFrame.Angles(0, math.rad(-10), 0), billGreen, M.SmoothPlastic)
	makePart(cashStack, "BillBand3", Vector3.new(0.75, 0.58, 1.98), stackOrigin * CFrame.new(-0.08, 0.58, 0) * CFrame.Angles(0, math.rad(-10), 0), billBand, M.SmoothPlastic)

	-- Stacked chunky golden coins next to & on top of the banknote bundles
	local coinOffsets = {
		{ x = 1.65, y = -0.58, z = 0.72, d = 1.35 },
		{ x = 1.65, y = -0.22, z = 0.72, d = 1.35 },
		{ x = 1.65, y = 0.14, z = 0.72, d = 1.35 },
		{ x = -1.55, y = -0.58, z = -0.68, d = 1.25 },
		{ x = -1.55, y = -0.22, z = -0.68, d = 1.25 },
		{ x = 0.35, y = 1.06, z = 0.12, d = 1.45 },
		{ x = 0.35, y = 1.44, z = 0.12, d = 1.45 },
	}
	for idx, c in coinOffsets do
		local coin = makePart(
			cashStack,
			"GoldCoin_" .. idx,
			Vector3.new(0.32, c.d, c.d),
			stackOrigin * CFrame.new(c.x, c.y, c.z) * CFrame.Angles(0, 0, math.pi / 2),
			if idx >= 6 then coinGlow else coinGold,
			if idx >= 6 then M.Neon else M.SmoothPlastic
		)
		coin.Shape = Enum.PartType.Cylinder
	end

	-- Upright glowing gold coin crown at the top
	local topCoin = makePart(
		cashStack,
		"TopGoldCoin",
		Vector3.new(0.28, 1.65, 1.65),
		stackOrigin * CFrame.new(-0.55, 1.65, -0.15) * CFrame.Angles(0, math.rad(20), math.rad(16)),
		coinGlow,
		M.Neon
	)
	topCoin.Shape = Enum.PartType.Cylinder

	for _, desc in cashStack:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end
	cashStack.PrimaryPart = stackCore
	cashStack.Parent = model

	-- Clean outlined floating sign above the spinning cash stack (NO dark box)
	local signAnchor = makePart(model, "SignAnchor", Vector3.new(0.5, 0.5, 0.5), o * CFrame.new(0, 17.6, -0.4), stripeGreen, M.SmoothPlastic)
	signAnchor.Transparency = 1
	signAnchor.CanCollide = false
	signAnchor.CanQuery = false
	signAnchor.CanTouch = false

	local bb = makeFloatingBillboard(signAnchor, "ShopBillboard", 0.6, UDim2.fromScale(16.5, 3.6), 210)
	addOutlinedText(bb, "💰 SELL SHOP", rgb(142, 255, 76), Enum.Font.FredokaOne, UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), 6)

	-- Flat, low glowing neon-green trigger circle on the ground in front of the counter (zero Z-fighting)
	local padCenterCf = o * CFrame.new(0, 0, -6.6)
	local outerH = 0.14
	local outerRing = makePart(
		model,
		"SellShopPadOuter",
		Vector3.new(outerH, 10.6, 10.6),
		padCenterCf * CFrame.new(0, 0.04 + outerH / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		neonEmerald,
		M.Neon
	)
	outerRing.Shape = Enum.PartType.Cylinder
	outerRing.Transparency = 0.12
	outerRing.CanCollide = false
	outerRing.CanQuery = false
	outerRing.CanTouch = false

	local innerH = 0.12
	local pad = makePart(
		model,
		"SellShopPad",
		Vector3.new(innerH, 8.6, 8.6),
		padCenterCf * CFrame.new(0, 0.10 + innerH / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		neonLime,
		M.Neon
	)
	pad.Shape = Enum.PartType.Cylinder
	pad.Transparency = 0.28
	pad.CanCollide = false
	pad.CanQuery = false
	pad.CanTouch = false

	local padLight = Instance.new("PointLight")
	padLight.Color = neonLime
	padLight.Brightness = 1.6
	padLight.Range = 14
	padLight.Parent = pad

	-- Gentle upward green sparkles around the glowing pad (default built-in texture, zero rbxassetid)
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "PadSparkles"
	sparkles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, neonEmerald),
		ColorSequenceKeypoint.new(0.5, neonLime),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
	sparkles.LightEmission = 1
	sparkles.LightInfluence = 0
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(0.6, 0.30),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.7, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparkles.Lifetime = NumberRange.new(0.9, 1.5)
	sparkles.Rate = 12
	sparkles.Speed = NumberRange.new(1.8, 3.2)
	sparkles.EmissionDirection = Enum.NormalId.Right -- Cylinder local +X points world +Y after Z=90deg rotation
	sparkles.SpreadAngle = Vector2.new(18, 18)
	sparkles.Parent = pad

	model.PrimaryPart = counter
	model.Parent = parent
end

-- Candy 3D Pickaxe Shop stall: purple-white striped awning, blocky candy shopkeeper NPC,
-- spinning golden 3D pickaxe above roof, outlined "⛏️ PICKAXE SHOP" sign, and glowing PickaxeShopPad.
local function buildPickaxeShopStall(parent: Instance, pos: Vector3, faceDir: Vector3)
	local model = Instance.new("Model")
	model.Name = "PickaxeShop"
	local o = CFrame.lookAt(pos, pos + faceDir) -- local -Z = front toward courtyard

	local pillarPurple = rgb(148, 56, 224)
	local counterBody = rgb(98, 44, 158)
	local counterTop = rgb(246, 236, 255)
	local counterTrim = rgb(255, 198, 56)
	local stripePurple = rgb(196, 48, 255)
	local stripeWhite = rgb(255, 255, 255)
	local neonPink = rgb(255, 76, 214)
	local neonPurple = rgb(196, 56, 255)

	-- 4 candy pillars (seated at Y = 0)
	local postCoords = {
		{ "PostFrontLeft", 5.4, -2.1 },
		{ "PostFrontRight", -5.4, -2.1 },
		{ "PostBackLeft", 5.4, 2.4 },
		{ "PostBackRight", -5.4, 2.4 },
	}
	for _, pc in postCoords do
		makePart(model, pc[1] :: string, Vector3.new(0.95, 9.0, 0.95), o * CFrame.new(pc[2] :: number, 4.5, pc[3] :: number), pillarPurple, M.SmoothPlastic)
		makePart(model, (pc[1] :: string) .. "Base", Vector3.new(1.3, 0.55, 1.3), o * CFrame.new(pc[2] :: number, 0.275, pc[3] :: number), counterTrim, M.SmoothPlastic)
	end

	-- Candy counter + white-lavender top + golden trim + neon accent strip
	local counter = makePart(model, "Counter", Vector3.new(11.2, 3.1, 2.9), o * CFrame.new(0, 1.55, -1.2), counterBody, M.SmoothPlastic)
	makePart(model, "CounterTop", Vector3.new(12.2, 0.5, 3.6), o * CFrame.new(0, 3.35, -1.35), counterTop, M.SmoothPlastic)
	makePart(model, "CounterTrim", Vector3.new(11.6, 0.36, 0.32), o * CFrame.new(0, 2.55, -2.72), counterTrim, M.SmoothPlastic)
	local neonBar = makePart(model, "CounterNeon", Vector3.new(10.6, 0.22, 0.24), o * CFrame.new(0, 1.35, -2.70), neonPink, M.Neon)
	neonBar.CanCollide = false
	makePart(model, "BackRail", Vector3.new(10.8, 2.3, 0.48), o * CFrame.new(0, 1.15, 2.4), counterBody, M.SmoothPlastic)
	makePart(model, "TopCrossFront", Vector3.new(11.6, 0.58, 0.58), o * CFrame.new(0, 8.75, -2.1), pillarPurple, M.SmoothPlastic)
	makePart(model, "TopCrossBack", Vector3.new(11.6, 0.58, 0.58), o * CFrame.new(0, 9.45, 2.4), pillarPurple, M.SmoothPlastic)

	-- Slanted purple-and-white striped awning (8 SmoothPlastic stripes) + hanging valance
	local awningWidth = 13.8
	local stripes = 8
	local stripeW = awningWidth / stripes
	for i = 0, stripes - 1 do
		local color = if i % 2 == 0 then stripePurple else stripeWhite
		local lx = -awningWidth / 2 + stripeW / 2 + i * stripeW
		makePart(
			model,
			"AwningStripe_" .. (i + 1),
			Vector3.new(stripeW, 0.58, 7.8),
			o * CFrame.new(lx, 9.65, -0.3) * CFrame.Angles(math.rad(-11), 0, 0),
			color,
			M.SmoothPlastic
		)
		makePart(
			model,
			"AwningValance_" .. (i + 1),
			Vector3.new(stripeW, 1.3, 0.34),
			o * CFrame.new(lx, 8.35, -4.2),
			color,
			M.SmoothPlastic
		)
	end

	-- Blocky candy shopkeeper NPC standing behind the counter (animated gently on client)
	local npc = Instance.new("Model")
	npc.Name = "ShopkeeperNPC"
	local npcOrigin = o * CFrame.new(0, 0, 0.85) -- behind counter, facing -Z (courtyard)
	local skinColor = rgb(255, 214, 174)
	local shirtColor = rgb(196, 56, 255)
	local apronColor = rgb(255, 246, 255)
	local capColor = rgb(255, 198, 48)
	local capBrimColor = rgb(232, 148, 22)
	local eyeBlack = rgb(16, 16, 22)
	local eyeWhite = rgb(255, 255, 255)

	local torso = makePart(npc, "Torso", Vector3.new(2.1, 2.2, 1.2), npcOrigin * CFrame.new(0, 3.1, 0), shirtColor, M.SmoothPlastic)
	makePart(npc, "Apron", Vector3.new(1.5, 1.85, 0.16), npcOrigin * CFrame.new(0, 2.95, -0.62), apronColor, M.SmoothPlastic)
	makePart(npc, "LegLeft", Vector3.new(0.85, 2.0, 0.95), npcOrigin * CFrame.new(0.52, 1.0, 0), rgb(72, 48, 128), M.SmoothPlastic)
	makePart(npc, "LegRight", Vector3.new(0.85, 2.0, 0.95), npcOrigin * CFrame.new(-0.52, 1.0, 0), rgb(72, 48, 128), M.SmoothPlastic)
	makePart(npc, "ArmLeft", Vector3.new(0.78, 1.9, 0.82), npcOrigin * CFrame.new(1.48, 3.25, -0.18) * CFrame.Angles(math.rad(-22), 0, math.rad(8)), skinColor, M.SmoothPlastic)
	makePart(npc, "ArmRight", Vector3.new(0.78, 1.9, 0.82), npcOrigin * CFrame.new(-1.48, 3.25, -0.18) * CFrame.Angles(math.rad(-22), 0, math.rad(-8)), skinColor, M.SmoothPlastic)

	local head = makePart(npc, "Head", Vector3.new(1.85, 1.85, 1.85), npcOrigin * CFrame.new(0, 5.18, 0), skinColor, M.SmoothPlastic)
	-- Cute black eyes with white sparkle highlights (on -Z face)
	makePart(npc, "EyeLeft", Vector3.new(0.28, 0.34, 0.12), npcOrigin * CFrame.new(0.42, 5.26, -0.92), eyeBlack, M.SmoothPlastic)
	makePart(npc, "EyeRight", Vector3.new(0.28, 0.34, 0.12), npcOrigin * CFrame.new(-0.42, 5.26, -0.92), eyeBlack, M.SmoothPlastic)
	makePart(npc, "EyeGlintLeft", Vector3.new(0.11, 0.11, 0.08), npcOrigin * CFrame.new(0.47, 5.36, -0.97), eyeWhite, M.Neon)
	makePart(npc, "EyeGlintRight", Vector3.new(0.11, 0.11, 0.08), npcOrigin * CFrame.new(-0.37, 5.36, -0.97), eyeWhite, M.Neon)
	makePart(npc, "BlushLeft", Vector3.new(0.26, 0.14, 0.08), npcOrigin * CFrame.new(0.64, 4.98, -0.92), rgb(255, 134, 168), M.SmoothPlastic)
	makePart(npc, "BlushRight", Vector3.new(0.26, 0.14, 0.08), npcOrigin * CFrame.new(-0.64, 4.98, -0.92), rgb(255, 134, 168), M.SmoothPlastic)
	makePart(npc, "Smile", Vector3.new(0.48, 0.12, 0.08), npcOrigin * CFrame.new(0, 4.86, -0.92), eyeBlack, M.SmoothPlastic)

	-- Shopkeeper cap
	makePart(npc, "CapCrown", Vector3.new(2.02, 0.72, 2.02), npcOrigin * CFrame.new(0, 6.32, 0.04), capColor, M.SmoothPlastic)
	makePart(npc, "CapBrim", Vector3.new(2.06, 0.24, 1.05), npcOrigin * CFrame.new(0, 6.02, -1.18), capBrimColor, M.SmoothPlastic)
	makePart(npc, "CapGem", Vector3.new(0.36, 0.36, 0.16), npcOrigin * CFrame.new(0, 6.36, -0.98), neonPink, M.Neon)

	for _, desc in npc:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end
	npc.PrimaryPart = torso
	npc.Parent = model
	-- Keep head reference accessible via attribute or name
	head.Name = "Head"

	-- Spinning 3D golden pickaxe mounted above the roof (animated on client; scaled down ~0.65x so it never clips the sign)
	local roofPickaxe = PickaxeModel.CreatePreviewModel("SolarPickaxe", 1.33, true)
	roofPickaxe.Name = "RoofPickaxe"
	roofPickaxe:PivotTo(o * CFrame.new(0, 13.4, -0.4) * CFrame.Angles(0, 0, math.rad(18)))
	roofPickaxe.Parent = model

	-- Clean outlined floating sign positioned snugly above the spinning pickaxe (NO dark box, natural tight clearance)
	local signAnchor = makePart(model, "SignAnchor", Vector3.new(0.5, 0.5, 0.5), o * CFrame.new(0, 18.4, -0.4), stripePurple, M.SmoothPlastic)
	signAnchor.Transparency = 1
	signAnchor.CanCollide = false
	signAnchor.CanQuery = false
	signAnchor.CanTouch = false

	local bb = makeFloatingBillboard(signAnchor, "ShopBillboard", 0.6, UDim2.fromScale(17.5, 3.6), 210)
	addOutlinedText(bb, "⚡ UPGRADE SHOP", rgb(255, 228, 72), Enum.Font.FredokaOne, UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), 6)

	-- Flat, low glowing neon trigger circle on the ground in front of the counter (zero Z-fighting)
	local padCenterCf = o * CFrame.new(0, 0, -6.6)
	local outerH = 0.14
	local outerRing = makePart(
		model,
		"PickaxeShopPadOuter",
		Vector3.new(outerH, 10.6, 10.6),
		padCenterCf * CFrame.new(0, 0.04 + outerH / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		neonPurple,
		M.Neon
	)
	outerRing.Shape = Enum.PartType.Cylinder
	outerRing.Transparency = 0.12
	outerRing.CanCollide = false
	outerRing.CanQuery = false
	outerRing.CanTouch = false

	local innerH = 0.12
	local pad = makePart(
		model,
		"PickaxeShopPad",
		Vector3.new(innerH, 8.6, 8.6),
		padCenterCf * CFrame.new(0, 0.10 + innerH / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		neonPink,
		M.Neon
	)
	pad.Shape = Enum.PartType.Cylinder
	pad.Transparency = 0.28
	pad.CanCollide = false
	pad.CanQuery = false
	pad.CanTouch = false

	local padLight = Instance.new("PointLight")
	padLight.Color = neonPink
	padLight.Brightness = 1.6
	padLight.Range = 14
	padLight.Parent = pad

	-- Gentle upward neon sparkles around the glowing pad (default built-in texture, zero rbxassetid)
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "PadSparkles"
	sparkles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, neonPurple),
		ColorSequenceKeypoint.new(0.5, neonPink),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
	sparkles.LightEmission = 1
	sparkles.LightInfluence = 0
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(0.6, 0.30),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.7, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparkles.Lifetime = NumberRange.new(0.9, 1.5)
	sparkles.Rate = 12
	sparkles.Speed = NumberRange.new(1.8, 3.2)
	sparkles.EmissionDirection = Enum.NormalId.Right -- Cylinder local +X points world +Y after Z=90deg rotation
	sparkles.SpreadAngle = Vector2.new(18, 18)
	sparkles.Parent = pad

	model.PrimaryPart = counter
	model.Parent = parent
end

-- 4. GroupReward: green ground glow, candy red-and-gold treasure chest, BillboardGui, and tall green SurfaceGui board behind it
local function buildGroupReward(parent: Instance, pos: Vector3, faceDir: Vector3)
	local model = Instance.new("Model")
	model.Name = "GroupReward"
	local o = CFrame.lookAt(pos, pos + faceDir) -- local -Z = front toward courtyard

	local greenGlow = rgb(78, 248, 102)
	local chestRed = rgb(228, 48, 58)
	local chestRedLid = rgb(242, 62, 72)
	local gold = rgb(255, 206, 46)
	local goldDark = rgb(224, 168, 26)
	local keyholeDark = rgb(28, 22, 26)

	-- Flat light-green glowing circle on the ground at Y = 0.2 (CanCollide = false)
	buildGroundGlowCircle(model, o, 11.0, greenGlow)

	-- Candy blocky treasure chest seated cleanly on Y = 0.24 (above glow circle top 0.22)
	local cy = 0.24
	local chestBody = makePart(model, "ChestBody", Vector3.new(4.8, 2.3, 3.3), o * CFrame.new(0, cy + 1.15, 0), chestRed, M.SmoothPlastic)
	makePart(model, "ChestBaseTrim", Vector3.new(5.2, 0.45, 3.7), o * CFrame.new(0, cy + 0.225, 0), gold, M.SmoothPlastic)
	makePart(model, "ChestMidTrim", Vector3.new(5.2, 0.4, 3.7), o * CFrame.new(0, cy + 2.3, 0), gold, M.SmoothPlastic)

	-- Corner gold vertical trims
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			makePart(model, "ChestCorner", Vector3.new(0.45, 2.3, 0.45), o * CFrame.new(sx * 2.38, cy + 1.15, sz * 1.63), gold, M.SmoothPlastic)
		end
	end

	-- Stepped red-and-gold chest lid
	makePart(model, "ChestLidMain", Vector3.new(4.9, 1.0, 3.4), o * CFrame.new(0, cy + 3.0, 0), chestRedLid, M.SmoothPlastic)
	makePart(model, "ChestLidCrown", Vector3.new(4.5, 0.55, 2.5), o * CFrame.new(0, cy + 3.775, 0), chestRedLid, M.SmoothPlastic)
	for _, bx in { -1.6, 1.6 } do
		makePart(model, "LidStrap", Vector3.new(0.55, 1.1, 3.6), o * CFrame.new(bx, cy + 3.02, 0), gold, M.SmoothPlastic)
		makePart(model, "LidStrapTop", Vector3.new(0.55, 0.65, 2.7), o * CFrame.new(bx, cy + 3.8, 0), gold, M.SmoothPlastic)
	end

	-- Front padlock & keyhole (offset forward cleanly to avoid Z-fighting)
	makePart(model, "LockPlate", Vector3.new(1.15, 1.4, 0.28), o * CFrame.new(0, cy + 2.15, -1.9), goldDark, M.SmoothPlastic)
	makePart(model, "LockBody", Vector3.new(0.85, 0.9, 0.3), o * CFrame.new(0, cy + 1.95, -2.1), gold, M.SmoothPlastic)
	makePart(model, "KeyholeTop", Vector3.new(0.24, 0.24, 0.12), o * CFrame.new(0, cy + 2.05, -2.28), keyholeDark, M.SmoothPlastic)
	makePart(model, "KeyholeSlot", Vector3.new(0.14, 0.34, 0.12), o * CFrame.new(0, cy + 1.82, -2.28), keyholeDark, M.SmoothPlastic)

	-- Floating BillboardGui above the chest: "FREE!" + "Group Reward"
	local bbAnchor = makePart(model, "ChestLabelAnchor", Vector3.new(0.4, 0.4, 0.4), o * CFrame.new(0, cy + 5.2, 0), gold, M.SmoothPlastic)
	bbAnchor.Transparency = 1
	bbAnchor.CanCollide = false
	bbAnchor.CanQuery = false
	bbAnchor.CanTouch = false

	local bb = makeFloatingBillboard(bbAnchor, "GroupRewardBillboard", 1.8, UDim2.fromScale(10.5, 4.0))
	addOutlinedText(bb, "FREE!", rgb(82, 255, 102), Enum.Font.FredokaOne, UDim2.fromScale(1, 0.62), UDim2.fromScale(0, 0), 5)
	addOutlinedText(bb, "Group Reward", rgb(255, 236, 130), Enum.Font.FredokaOne, UDim2.fromScale(1, 0.38), UDim2.fromScale(0, 0.60), 4)

	-- Tall dark-green board in a thicker green frame directly behind the chest (backed near the cliff)
	local boardZ = 7.5
	local boardW = 10.6
	local boardH = 13.6
	local boardCenterY = 7.4
	local frameT = 0.85
	local frameColor = rgb(52, 188, 78)
	local boardBg = rgb(20, 74, 38)

	-- Legs / pedestal
	makePart(model, "BoardFootLeft", Vector3.new(1.4, 1.0, 2.0), o * CFrame.new(4.2, 0.5, boardZ), frameColor, M.SmoothPlastic)
	makePart(model, "BoardFootRight", Vector3.new(1.4, 1.0, 2.0), o * CFrame.new(-4.2, 0.5, boardZ), frameColor, M.SmoothPlastic)

	-- Outer green frame (4 non-overlapping bars)
	makePart(model, "FrameTop", Vector3.new(boardW + frameT * 2, frameT, 1.3), o * CFrame.new(0, boardCenterY + boardH / 2 + frameT / 2, boardZ), frameColor, M.SmoothPlastic)
	makePart(model, "FrameBottom", Vector3.new(boardW + frameT * 2, frameT, 1.3), o * CFrame.new(0, boardCenterY - boardH / 2 - frameT / 2, boardZ), frameColor, M.SmoothPlastic)
	makePart(model, "FrameLeft", Vector3.new(frameT, boardH, 1.3), o * CFrame.new(boardW / 2 + frameT / 2, boardCenterY, boardZ), frameColor, M.SmoothPlastic)
	makePart(model, "FrameRight", Vector3.new(frameT, boardH, 1.3), o * CFrame.new(-boardW / 2 - frameT / 2, boardCenterY, boardZ), frameColor, M.SmoothPlastic)

	-- Dark green inner panel with SurfaceGui
	local boardPanel = makePart(model, "BoardPanel", Vector3.new(boardW, boardH, 0.8), o * CFrame.new(0, boardCenterY, boardZ + 0.05), boardBg, M.SmoothPlastic)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "GroupRewardBoardGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(540, 700)
	gui.LightInfluence = 0.1
	gui.Parent = boardPanel

	-- Top light-green header banner
	local headerBg = Instance.new("Frame")
	headerBg.Size = UDim2.new(0.88, 0, 0.16, 0)
	headerBg.Position = UDim2.new(0.06, 0, 0.05, 0)
	headerBg.BackgroundColor3 = rgb(84, 232, 108)
	headerBg.BorderSizePixel = 0
	headerBg.Parent = gui
	addCorner(headerBg, UDim.new(0, 18))

	local headerStroke = Instance.new("UIStroke")
	headerStroke.Color = rgb(24, 96, 42)
	headerStroke.Thickness = 5
	headerStroke.Parent = headerBg

	addOutlinedText(headerBg, "GROUP REWARD", rgb(255, 255, 255), Enum.Font.FredokaOne, UDim2.new(0.92, 0, 0.78, 0), UDim2.new(0.04, 0, 0.11, 0), 4)

	-- Center white labels
	addOutlinedText(gui, "Join our Group!", rgb(255, 255, 255), Enum.Font.FredokaOne, UDim2.new(0.88, 0, 0.12, 0), UDim2.new(0.06, 0, 0.27, 0), 4)
	addOutlinedText(gui, "Claim Free Reward", rgb(232, 255, 236), Enum.Font.GothamBlack, UDim2.new(0.86, 0, 0.09, 0), UDim2.new(0.07, 0, 0.40, 0), 3)

	-- Decorative banknote illustration built purely from UI Frames (zero external assets)
	local billOuter = Instance.new("Frame")
	billOuter.Name = "Banknote"
	billOuter.Size = UDim2.new(0.76, 0, 0.34, 0)
	billOuter.Position = UDim2.new(0.12, 0, 0.55, 0)
	billOuter.BackgroundColor3 = rgb(58, 198, 86)
	billOuter.BorderSizePixel = 0
	billOuter.Parent = gui
	addCorner(billOuter, UDim.new(0, 22))

	local billStroke = Instance.new("UIStroke")
	billStroke.Color = rgb(22, 104, 42)
	billStroke.Thickness = 6
	billStroke.Parent = billOuter

	local billInner = Instance.new("Frame")
	billInner.Size = UDim2.new(0.88, 0, 0.80, 0)
	billInner.Position = UDim2.new(0.06, 0, 0.10, 0)
	billInner.BackgroundColor3 = rgb(118, 236, 134)
	billInner.BorderSizePixel = 0
	billInner.Parent = billOuter
	addCorner(billInner, UDim.new(0, 16))

	-- 4 decorative corner dots on the banknote
	local dotCoords = {
		{ 0.05, 0.08 },
		{ 0.85, 0.08 },
		{ 0.05, 0.72 },
		{ 0.85, 0.72 },
	}
	for idx, dc in dotCoords do
		local dot = Instance.new("Frame")
		dot.Name = "CornerDot_" .. idx
		dot.Size = UDim2.new(0.10, 0, 0.20, 0)
		dot.Position = UDim2.new(dc[1], 0, dc[2], 0)
		dot.BackgroundColor3 = rgb(58, 198, 86)
		dot.BorderSizePixel = 0
		dot.Parent = billInner
		addCorner(dot, UDim.new(1, 0))
	end

	-- Center medallion with "$"
	local medallion = Instance.new("Frame")
	medallion.Size = UDim2.new(0.36, 0, 0.72, 0)
	medallion.Position = UDim2.new(0.32, 0, 0.14, 0)
	medallion.BackgroundColor3 = rgb(44, 174, 72)
	medallion.BorderSizePixel = 0
	medallion.Parent = billInner
	addCorner(medallion, UDim.new(1, 0))

	local medStroke = Instance.new("UIStroke")
	medStroke.Color = rgb(224, 255, 228)
	medStroke.Thickness = 4
	medStroke.Parent = medallion

	addOutlinedText(medallion, "$", rgb(255, 238, 108), Enum.Font.FredokaOne, UDim2.new(0.8, 0, 0.85, 0), UDim2.new(0.1, 0, 0.07, 0), 4)

	model.PrimaryPart = chestBody
	model.Parent = parent
end

-- 5. GlobalLeaderboard: massive candy-style 3D Top 100 ($/s) board in Safe Zone
-- Dark-navy/purple frame, glowing neon gold trim, swaying 3D golden crown on top,
-- and a clean BoardPanel adornee for the client's interactive scrollable SurfaceGui.
local function buildGlobalLeaderboard(parent: Instance, pos: Vector3, faceDir: Vector3)
	local model = Instance.new("Model")
	model.Name = "GlobalLeaderboard"
	local o = CFrame.lookAt(pos, pos + faceDir) -- local -Z = front toward courtyard

	local frameDark = rgb(24, 20, 50)
	local framePurple = rgb(40, 32, 82)
	local frameAccent = rgb(62, 48, 120)
	local neonGold = rgb(255, 212, 46)
	local crownGold = rgb(255, 196, 34)
	local crownGoldLight = rgb(255, 224, 78)
	local panelBg = rgb(24, 26, 36)

	local boardW = 14.0
	local boardH = 18.0
	local frameT = 1.05
	local centerY = 10.9

	-- Heavy stepped candy pedestal seated solidly at Y = 0
	makePart(model, "PedestalBase", Vector3.new(boardW + 3.2, 0.7, 3.4), o * CFrame.new(0, 0.35, 0), frameDark, M.SmoothPlastic)
	makePart(model, "PedestalTrim", Vector3.new(boardW + 2.4, 0.45, 2.8), o * CFrame.new(0, 0.925, 0), framePurple, M.SmoothPlastic)
	local baseNeon = makePart(model, "PedestalNeon", Vector3.new(boardW + 2.5, 0.18, 0.18), o * CFrame.new(0, 0.92, -1.44), neonGold, M.Neon)
	baseNeon.CanCollide = false

	makePart(model, "PedestalLeft", Vector3.new(2.2, 1.6, 2.4), o * CFrame.new(5.4, 1.35, 0), framePurple, M.SmoothPlastic)
	makePart(model, "PedestalRight", Vector3.new(2.2, 1.6, 2.4), o * CFrame.new(-5.4, 1.35, 0), framePurple, M.SmoothPlastic)

	-- Thick dark-navy / deep-purple outer frame (4 non-overlapping bars)
	makePart(model, "FrameTop", Vector3.new(boardW + frameT * 2, frameT, 1.7), o * CFrame.new(0, centerY + boardH / 2 + frameT / 2, 0), framePurple, M.SmoothPlastic)
	makePart(model, "FrameBottom", Vector3.new(boardW + frameT * 2, frameT, 1.7), o * CFrame.new(0, centerY - boardH / 2 - frameT / 2, 0), framePurple, M.SmoothPlastic)
	makePart(model, "FrameLeft", Vector3.new(frameT, boardH, 1.7), o * CFrame.new(boardW / 2 + frameT / 2, centerY, 0), framePurple, M.SmoothPlastic)
	makePart(model, "FrameRight", Vector3.new(frameT, boardH, 1.7), o * CFrame.new(-boardW / 2 - frameT / 2, centerY, 0), framePurple, M.SmoothPlastic)

	-- Solid back housing so the board looks clean from behind too
	makePart(model, "BackHousing", Vector3.new(boardW + 0.6, boardH + 0.6, 0.5), o * CFrame.new(0, centerY, 0.68), frameDark, M.SmoothPlastic)

	-- Chunky corner caps
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			makePart(
				model,
				"CornerCap",
				Vector3.new(1.35, 1.35, 1.95),
				o * CFrame.new(sx * (boardW / 2 + frameT / 2), centerY + sy * (boardH / 2 + frameT / 2), 0),
				frameAccent,
				M.SmoothPlastic
			)
		end
	end

	-- Glowing neon gold border strips along the front perimeter of the frame
	local neonTop = makePart(model, "NeonTop", Vector3.new(boardW + frameT * 2 - 0.5, 0.28, 0.2), o * CFrame.new(0, centerY + boardH / 2 + frameT / 2, -0.92), neonGold, M.Neon)
	local neonBottom = makePart(model, "NeonBottom", Vector3.new(boardW + frameT * 2 - 0.5, 0.28, 0.2), o * CFrame.new(0, centerY - boardH / 2 - frameT / 2, -0.92), neonGold, M.Neon)
	local neonLeft = makePart(model, "NeonLeft", Vector3.new(0.28, boardH + 0.3, 0.2), o * CFrame.new(boardW / 2 + frameT / 2, centerY, -0.92), neonGold, M.Neon)
	local neonRight = makePart(model, "NeonRight", Vector3.new(0.28, boardH + 0.3, 0.2), o * CFrame.new(-boardW / 2 - frameT / 2, centerY, -0.92), neonGold, M.Neon)
	neonTop.CanCollide = false
	neonBottom.CanCollide = false
	neonLeft.CanCollide = false
	neonRight.CanCollide = false

	-- Main dark screen backing (client attaches interactive scrollable SurfaceGui with PixelsPerStud = 50)
	local panel = makePart(model, "BoardPanel", Vector3.new(boardW, boardH, 0.9), o * CFrame.new(0, centerY, 0.08), panelBg, M.SmoothPlastic)

	-- Candy 3D Golden Crown perched on top (gently sways on client)
	local crown = Instance.new("Model")
	crown.Name = "TopCrown"
	local crownY = centerY + boardH / 2 + frameT + 1.1
	local crownOrigin = o * CFrame.new(0, crownY, -0.05)

	local crownBase = makePart(crown, "CrownBase", Vector3.new(5.8, 1.35, 2.0), crownOrigin, crownGold, M.SmoothPlastic)
	makePart(crown, "CrownRimBottom", Vector3.new(6.15, 0.34, 2.25), crownOrigin * CFrame.new(0, -0.58, 0), crownGoldLight, M.SmoothPlastic)
	makePart(crown, "CrownNeonBand", Vector3.new(5.96, 0.24, 2.12), crownOrigin * CFrame.new(0, 0.08, 0), neonGold, M.Neon)

	-- 5 chunky crown spires with glowing neon gold orbs on their tips
	local spireSpecs = {
		{ x = -2.35, h = 1.55, w = 0.95, orb = 0.62 },
		{ x = -1.2, h = 2.15, w = 1.0, orb = 0.72 },
		{ x = 0, h = 2.85, w = 1.2, orb = 0.92 },
		{ x = 1.2, h = 2.15, w = 1.0, orb = 0.72 },
		{ x = 2.35, h = 1.55, w = 0.95, orb = 0.62 },
	}
	for idx, sp in spireSpecs do
		makePart(
			crown,
			"CrownSpire_" .. idx,
			Vector3.new(sp.w, sp.h, 1.45),
			crownOrigin * CFrame.new(sp.x, 0.65 + sp.h / 2, 0),
			if idx == 3 then crownGoldLight else crownGold,
			M.SmoothPlastic
		)
		local orb = makePart(
			crown,
			"CrownOrb_" .. idx,
			Vector3.new(sp.orb, sp.orb, sp.orb),
			crownOrigin * CFrame.new(sp.x, 0.65 + sp.h + sp.orb * 0.42, 0),
			neonGold,
			M.Neon
		)
		orb.Shape = Enum.PartType.Ball
	end

	-- Colorful candy gems embedded on the front of the crown
	local gems = {
		{ x = 0, s = 0.68, c = rgb(255, 62, 92) },
		{ x = -1.65, s = 0.52, c = rgb(62, 232, 255) },
		{ x = 1.65, s = 0.52, c = rgb(78, 255, 122) },
	}
	for idx, g in gems do
		local gem = makePart(
			crown,
			"CrownGem_" .. idx,
			Vector3.new(g.s, g.s, 0.34),
			crownOrigin * CFrame.new(g.x, -0.02, -1.06) * CFrame.Angles(0, 0, math.rad(45)),
			g.c,
			M.Neon
		)
		gem.CanCollide = false
	end

	local crownLight = Instance.new("PointLight")
	crownLight.Color = neonGold
	crownLight.Brightness = 1.5
	crownLight.Range = 18
	crownLight.Parent = crownBase

	for _, desc in crown:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end
	crown.PrimaryPart = crownBase
	crown.Parent = model

	model.PrimaryPart = panel
	model.Parent = parent
end

-- Bold red boundary line + large flat "SAFE ZONE" strip on the floor (top Y = 0.15, exact 1:1 PixelsPerStud)
local function buildSafeBorder(parent: Instance)
	-- Bold, high-contrast red boundary line across the Zone 1 entrance (Z in [-89.9, -87.7], top Y = 0.15)
	local line = makePart(parent, "SafeLine", Vector3.new(OPENING, 0.15, 2.2), CFrame.new(0, 0.075, ZONE_START_Z + 1.2), rgb(255, 42, 54), M.Neon)
	line.CanCollide = false
	line.CanQuery = false
	line.CanTouch = false

	-- Enlarged (~50%) flat SAFE ZONE floor strip right in front of the red line (top Y = 0.15, exact 1:1 PixelsPerStud).
	-- Rotated 90° clockwise from above so Top-face SurfaceGui text reads horizontally left-to-right from SpawnZone toward Zone 1.
	local strip = makePart(
		parent,
		"SafeZoneStrip",
		Vector3.new(8.25, 0.15, 72),
		CFrame.new(0, 0.075, ZONE_START_Z + 7.2) * CFrame.Angles(0, -math.pi / 2, 0),
		rgb(58, 214, 118),
		M.SmoothPlastic
	)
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
	label.TextSize = 144
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(16, 22, 32)
	stroke.Thickness = 9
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
	folder:SetAttribute("MinZ", COURT_MIN_Z)
	folder:SetAttribute("MaxZ", COURT_MAX_Z)
	local ground = subFolder("Ground", folder)
	local walls = subFolder("Walls", folder)
	local decor = subFolder("Decor", folder)

	-- Bright lime-green SmoothPlastic checkerboard, non-overlapping 10 x 10 tiles (top Y = 0.0)
	local tile = 10
	local courtDepth = COURT_MAX_Z - COURT_MIN_Z
	local courtCenterZ = (COURT_MIN_Z + COURT_MAX_Z) / 2
	local cols, rows = (COURT_HALF_X * 2) // tile, courtDepth // tile
	for ix = 0, cols - 1 do
		for iz = 0, rows - 1 do
			local c = if (ix + iz) % 2 == 0 then rgb(116, 226, 76) else rgb(100, 210, 64)
			makePart(ground, "Tile", Vector3.new(tile, 1, tile), CFrame.new(-COURT_HALF_X + tile / 2 + ix * tile, -0.5, COURT_MIN_Z + tile / 2 + iz * tile), c, M.SmoothPlastic)
		end
	end

	-- cliffs around the courtyard (opening of OPENING studs on the -Z side)
	local theme = WALL_THEMES.Meadow
	local fullX = COURT_HALF_X + COURT_WALL_T
	buildCliff(walls, "CliffBack", Vector3.new(0, 0, COURT_MAX_Z + COURT_WALL_T / 2), Vector3.new(fullX * 2, 0, COURT_WALL_T), theme, Vector3.new(0, 0, -1))
	for _, side in { -1, 1 } do
		buildCliff(walls, "CliffSide", Vector3.new(side * (COURT_HALF_X + COURT_WALL_T / 2), 0, courtCenterZ), Vector3.new(COURT_WALL_T, 0, courtDepth), theme, Vector3.new(-side, 0, 0))
		-- front segment from the ravine wall (X = OPEN_HALF + RAVINE_WALL_T) to the outer corner
		local x0 = OPEN_HALF + RAVINE_WALL_T
		local len = fullX - x0
		buildCliff(walls, "CliffFront", Vector3.new(side * (x0 + len / 2), 0, COURT_MIN_Z - COURT_WALL_T / 2), Vector3.new(len, 0, COURT_WALL_T), theme, Vector3.new(0, 0, 1))
	end

	-- Varied, organically grouped props/trees on top of the cliffs (non-colliding)
	local zone1 = MeteorConfig.Zones[1]
	local rng = Random.new(2025)

	local function scatterCliffLine(startPos: Vector3, endPos: Vector3, depthAxis: Vector3)
		local totalLen = (endPos - startPos).Magnitude
		local dir = (endPos - startPos).Unit
		local dist = rng:NextNumber(2, 6)
		while dist < totalLen - 3 do
			local basePos = startPos + dir * dist + depthAxis * rng:NextNumber(2.5, 8.5)
			local scale = rng:NextNumber(1.15, 1.95)
			decorStyles.Meadow(decor, Vector3.new(basePos.X, WALL_H, basePos.Z), rng, zone1, scale)
			-- Occasional 2-tree/prop cluster for natural silhouette
			if rng:NextNumber() < 0.35 and dist + 6 < totalLen - 2 then
				local clusterPos = startPos + dir * (dist + rng:NextNumber(4.5, 7.0)) + depthAxis * rng:NextNumber(2.0, 8.5)
				decorStyles.Meadow(decor, Vector3.new(clusterPos.X, WALL_H, clusterPos.Z), rng, zone1, rng:NextNumber(1.05, 1.6))
			end
			dist += rng:NextNumber(11, 22)
		end
	end

	scatterCliffLine(Vector3.new(-COURT_HALF_X, 0, COURT_MAX_Z), Vector3.new(COURT_HALF_X, 0, COURT_MAX_Z), Vector3.new(0, 0, 1))
	for _, side in { -1, 1 } do
		scatterCliffLine(
			Vector3.new(side * COURT_HALF_X, 0, COURT_MIN_Z + 8),
			Vector3.new(side * COURT_HALF_X, 0, COURT_MAX_Z - 4),
			Vector3.new(side, 0, 0)
		)
		scatterCliffLine(
			Vector3.new(side * (OPEN_HALF + RAVINE_WALL_T + 4), 0, COURT_MIN_Z),
			Vector3.new(side * (COURT_HALF_X + 2), 0, COURT_MIN_Z),
			Vector3.new(0, 0, -1)
		)
	end

	-- Small non-colliding grass tufts scattered across the courtyard floor (zero overlap with pads/spawn/plots)
	local tuftSpots = {
		Vector3.new(-22, 0, -56),
		Vector3.new(25, 0, -52),
		Vector3.new(-46, 0, -64),
		Vector3.new(48, 0, -62),
		Vector3.new(-28, 0, -16),
		Vector3.new(26, 0, -14),
		Vector3.new(-24, 0, 22),
		Vector3.new(22, 0, 24),
		Vector3.new(-106, 0, 2),
		Vector3.new(106, 0, 2),
		Vector3.new(-58, 0, 62),
		Vector3.new(58, 0, 62),
		Vector3.new(0, 0, -34),
		Vector3.new(0, 0, 42),
	}
	for _, spot in tuftSpots do
		buildGrassTuft(decor, CFrame.new(spot), rng, rng:NextNumber(0.9, 1.25))
	end

	buildSafeBorder(folder)

	-- Shops, machines, group reward & leaderboard flanking the SAFE ZONE entrance, all facing +Z (courtyard centre)
	local faceCourtyard = Vector3.new(0, 0, 1)
	-- Left side of entrance (left cliff -> gate): FuseMachine, SellShop
	buildFuseMachine(folder, Vector3.new(-98.5, 0, -81.5), faceCourtyard)
	buildSellShopStall(folder, Vector3.new(-66, 0, -79), faceCourtyard)
	-- Right side of entrance (gate -> right cliff): PickaxeShop, GroupReward, GlobalLeaderboard
	buildPickaxeShopStall(folder, Vector3.new(66, 0, -79), faceCourtyard)
	buildGroupReward(folder, Vector3.new(89.5, 0, -79.5), faceCourtyard)
	buildGlobalLeaderboard(folder, Vector3.new(105.5, 0, -82.5), Vector3.new(-0.18, 0, 1).Unit)
end

-- PlotSpawns & TrainingStations ---------------------------------------------------
-- Compact horseshoe around the courtyard with comfortable gaps between fences
-- and clean clearance for Training_1..Training_6 and the enlarged shop line.
-- facing = direction from the base toward the courtyard; stationSide = local X side (-1 or +1) for the Practice Boulder.
local PLOTS = {
	{ pos = Vector3.new(-76, 0, -24), facing = Vector3.new(1, 0, 0), stationSide = -1 },
	{ pos = Vector3.new(-76, 0, 28), facing = Vector3.new(1, 0, 0), stationSide = -1 },
	{ pos = Vector3.new(-27, 0, 60), facing = Vector3.new(0, 0, -1), stationSide = -1 },
	{ pos = Vector3.new(27, 0, 60), facing = Vector3.new(0, 0, -1), stationSide = 1 },
	{ pos = Vector3.new(76, 0, 28), facing = Vector3.new(-1, 0, 0), stationSide = 1 },
	{ pos = Vector3.new(76, 0, -24), facing = Vector3.new(-1, 0, 0), stationSide = 1 },
}

-- Fence run between two local (x, z) points of the plot, along X or Z only.
-- Stored inside a named sub-folder so BaseUpgrade can smoothly lengthen & recolor fences.
local function buildFenceSegment(
	parent: Instance,
	segmentName: string,
	o: CFrame,
	ax: number,
	az: number,
	bx: number,
	bz: number,
	railColor: Color3,
	postColor: Color3,
	accentColor: Color3,
	accentMat: Enum.Material
)
	local segFolder = subFolder(segmentName, parent)
	local len = math.abs(bx - ax) + math.abs(bz - az)
	local mx, mz = (ax + bx) / 2, (az + bz) / 2
	local rot = if math.abs(bx - ax) > 0.01 then 0 else math.pi / 2
	local base = o * CFrame.new(mx, PLOT_FLOOR_TOP, mz) * CFrame.Angles(0, rot, 0)

	makePart(segFolder, "RailLow", Vector3.new(len, 0.5, 0.4), base * CFrame.new(0, 1.1, 0), railColor, M.SmoothPlastic)
	makePart(segFolder, "RailHigh", Vector3.new(len, 0.5, 0.4), base * CFrame.new(0, 2.3, 0), railColor, M.SmoothPlastic)

	local postsFolder = subFolder("Posts", segFolder)
	local posts = math.max(1, math.floor(len / 4))
	for i = 0, posts do
		local x = -len / 2 + len * i / posts
		makePart(postsFolder, "FencePost", Vector3.new(0.8, 3.4, 0.8), base * CFrame.new(x, 1.7, 0), postColor, M.SmoothPlastic)
		local cap = makePart(postsFolder, "PostCap", Vector3.new(0.96, 0.28, 0.96), base * CFrame.new(x, 3.54, 0), accentColor, accentMat)
		cap.CanCollide = false
	end
end

-- Shared chunky, heavy-duty 3D upgrade sign builder (thick ~1.1-stud multi-layer housing,
-- protruding 4-piece bezel framing a recessed BoardFace, twin steel legs on a heavy pedestal,
-- and armored metal corner caps + subtle neon side/top accents).
-- Front face (Enum.NormalId.Front of BoardFace) faces -Z local.
local function buildChunkyUpgradeSignModel(parent: Instance, modelName: string, signBase: CFrame, accentColor: Color3)
	local signModel = Instance.new("Model")
	signModel.Name = modelName

	local casingColor = rgb(24, 28, 38) -- dark graphite main body
	local frameColor = rgb(16, 19, 28) -- deep obsidian protruding bezel
	local boardBgColor = rgb(18, 22, 34) -- recessed screen backing
	local steelColor = rgb(58, 66, 84) -- brushed steel brackets, collars & trim
	local steelDark = rgb(36, 42, 56) -- dark heavy steel pillars & plinth

	-- Heavy multi-tier pedestal base seated flush on Y = 0
	makePart(signModel, "BasePlinth", Vector3.new(4.20, 0.36, 2.00), signBase * CFrame.new(0, 0.18, 0.12), steelDark, M.Metal)
	makePart(signModel, "BaseStep", Vector3.new(3.50, 0.28, 1.48), signBase * CFrame.new(0, 0.50, 0.12), casingColor, M.SmoothPlastic)
	makePart(signModel, "BaseTrimFront", Vector3.new(3.64, 0.14, 0.16), signBase * CFrame.new(0, 0.44, -0.66), steelColor, M.Metal)

	-- Twin solid steel legs with top/bottom collars and central crossbar
	for _, leg in { { "Left", -1 }, { "Right", 1 } } do
		local tag = leg[1] :: string
		local sx = leg[2] :: number
		makePart(signModel, "Leg" .. tag, Vector3.new(0.54, 1.86, 0.58), signBase * CFrame.new(sx * 1.25, 1.54, 0.12), steelDark, M.Metal)
		makePart(signModel, "LegCollarBottom" .. tag, Vector3.new(0.72, 0.24, 0.74), signBase * CFrame.new(sx * 1.25, 0.76, 0.12), steelColor, M.Metal)
		makePart(signModel, "LegCollarTop" .. tag, Vector3.new(0.72, 0.24, 0.74), signBase * CFrame.new(sx * 1.25, 2.12, 0.12), steelColor, M.Metal)
	end
	makePart(signModel, "LegCrossbar", Vector3.new(2.20, 0.28, 0.36), signBase * CFrame.new(0, 1.44, 0.12), steelColor, M.Metal)

	-- Thick multi-layer 3D housing (~1.10 studs total depth)
	local boardY = 4.10
	makePart(signModel, "BackCasing", Vector3.new(5.56, 3.66, 0.74), signBase * CFrame.new(0, boardY, 0.25), casingColor, M.SmoothPlastic)
	makePart(signModel, "BackPlate", Vector3.new(4.80, 2.90, 0.16), signBase * CFrame.new(0, boardY, 0.66), steelDark, M.Metal)

	-- Slightly recessed front screen panel (Front face at Z = -0.22, recessed 0.14 studs behind the outer frame)
	local boardFace = makePart(signModel, "BoardFace", Vector3.new(5.00, 3.10, 0.16), signBase * CFrame.new(0, boardY, -0.14), boardBgColor, M.SmoothPlastic)
	signModel.PrimaryPart = boardFace

	-- 4 separate protruding dark frame bars framing the recessed screen (front at Z = -0.36)
	makePart(signModel, "FrameTop", Vector3.new(5.76, 0.38, 0.34), signBase * CFrame.new(0, boardY + 1.74, -0.19), frameColor, M.SmoothPlastic)
	makePart(signModel, "FrameBottom", Vector3.new(5.76, 0.38, 0.34), signBase * CFrame.new(0, boardY - 1.74, -0.19), frameColor, M.SmoothPlastic)
	makePart(signModel, "FrameLeft", Vector3.new(0.38, 3.10, 0.34), signBase * CFrame.new(-2.69, boardY, -0.19), frameColor, M.SmoothPlastic)
	makePart(signModel, "FrameRight", Vector3.new(0.38, 3.10, 0.34), signBase * CFrame.new(2.69, boardY, -0.19), frameColor, M.SmoothPlastic)

	-- Armored steel corner caps around all 4 outer corners
	local corners = {
		{ "TL", -1, 1 },
		{ "TR", 1, 1 },
		{ "BL", -1, -1 },
		{ "BR", 1, -1 },
	}
	for _, c in corners do
		makePart(
			signModel,
			"CornerCap" .. (c[1] :: string),
			Vector3.new(0.56, 0.56, 0.44),
			signBase * CFrame.new((c[2] :: number) * 2.74, boardY + (c[3] :: number) * 1.80, -0.18),
			steelColor,
			M.Metal
		)
	end

	-- Heavy steel side mounting brackets + subtle neon accent strips
	for _, side in { { "Left", -1 }, { "Right", 1 } } do
		local tag = side[1] :: string
		local sx = side[2] :: number
		makePart(signModel, "SideBracket" .. tag, Vector3.new(0.22, 1.72, 0.64), signBase * CFrame.new(sx * 2.84, boardY, 0.18), steelColor, M.Metal)
		local sideNeon = makePart(signModel, "SideNeon" .. tag, Vector3.new(0.10, 1.14, 0.16), signBase * CFrame.new(sx * 2.96, boardY, 0.12), accentColor, M.Neon)
		sideNeon.CanCollide = false
	end

	local topAccent = makePart(signModel, "TopAccentBar", Vector3.new(2.90, 0.10, 0.16), signBase * CFrame.new(0, boardY + 1.96, -0.14), accentColor, M.Neon)
	topAccent.CanCollide = false

	signModel.Parent = parent
end

-- Chunky dark-graphite 3D "Upgrade Pen" sign placed parallel to the plot's front fence.
-- Front face (Enum.NormalId.Front of BoardFace) faces straight outward toward the courtyard.
local function buildUpgradePenSign(parent: Instance, plotCf: CFrame, stationSide: number)
	local half = PLOT_SIZE / 2
	-- Perfectly aligned and parallel to the front fence on the side opposite the treadmill, seated flush on Y = 0
	local signSide = -stationSide
	local signBase = plotCf * CFrame.new(signSide * 13.5, 0, -half - 1.6)
	buildChunkyUpgradeSignModel(parent, "UpgradePenSign", signBase, rgb(68, 178, 255))
end

local function buildPlots()
	local folder = newFolder("PlotSpawns", workspace)
	local half = PLOT_SIZE / 2
	local lvl1 = BaseUpgradeConfig.Get(1)

	for i, def in PLOTS do
		local o = CFrame.lookAt(def.pos, def.pos + def.facing) -- front (-Z local) = courtyard side
		local rng = Random.new(4100 + i * 37)

		local model = Instance.new("Model")
		model.Name = "Plot_" .. i

		-- Fixed invisible origin anchor at ground level (Y = 0) so pen extensions always align cleanly
		local originAnchor = makePart(model, "OriginAnchor", Vector3.new(0.4, 0.4, 0.4), o, rgb(255, 255, 255), M.SmoothPlastic)
		originAnchor.Transparency = 1
		originAnchor.CanCollide = false
		originAnchor.CanQuery = false
		originAnchor.CanTouch = false

		-- plot floor: bottom Y = 0.0, top Y = 0.3
		local base = makePart(model, "Base", Vector3.new(PLOT_SIZE, PLOT_FLOOR_TOP, PLOT_SIZE), o * CFrame.new(0, PLOT_FLOOR_TOP / 2, 0), lvl1.FloorColor, M.SmoothPlastic)
		model.PrimaryPart = base

		-- Structured starter fence (classic white-navy theme), wide entrance (16 studs) on courtyard side
		local fences = subFolder("Fences", model)
		buildFenceSegment(fences, "BackFence", o, -half, half, half, half, lvl1.RailColor, lvl1.PostColor, lvl1.AccentColor, lvl1.AccentMaterial)
		buildFenceSegment(fences, "LeftSide", o, -half, -half, -half, half, lvl1.RailColor, lvl1.PostColor, lvl1.AccentColor, lvl1.AccentMaterial)
		buildFenceSegment(fences, "RightSide", o, half, -half, half, half, lvl1.RailColor, lvl1.PostColor, lvl1.AccentColor, lvl1.AccentMaterial)
		buildFenceSegment(fences, "FrontLeft", o, -half, -half, -8, -half, lvl1.RailColor, lvl1.PostColor, lvl1.AccentColor, lvl1.AccentMaterial)
		buildFenceSegment(fences, "FrontRight", o, 8, -half, half, -half, lvl1.RailColor, lvl1.PostColor, lvl1.AccentColor, lvl1.AccentMaterial)

		-- Clean entrance arch (rests on plot floor Y = 0.3; occupied bases get a floating avatar billboard)
		makePart(model, "ArchLeft", Vector3.new(1.4, 9, 1.4), o * CFrame.new(-8.7, PLOT_FLOOR_TOP + 4.5, -half), lvl1.PostColor, M.SmoothPlastic)
		makePart(model, "ArchRight", Vector3.new(1.4, 9, 1.4), o * CFrame.new(8.7, PLOT_FLOOR_TOP + 4.5, -half), lvl1.PostColor, M.SmoothPlastic)
		makePart(model, "ArchBeam", Vector3.new(19, 1, 1.4), o * CFrame.new(0, PLOT_FLOOR_TOP + 9.5, -half), lvl1.RailColor, M.SmoothPlastic)
		local capL = makePart(model, "ArchCapLeft", Vector3.new(1.7, 0.45, 1.7), o * CFrame.new(-8.7, PLOT_FLOOR_TOP + 10.22, -half), lvl1.AccentColor, lvl1.AccentMaterial)
		local capR = makePart(model, "ArchCapRight", Vector3.new(1.7, 0.45, 1.7), o * CFrame.new(8.7, PLOT_FLOOR_TOP + 10.22, -half), lvl1.AccentColor, lvl1.AccentMaterial)
		capL.CanCollide = false
		capR.CanCollide = false

		-- Physical 3D "Upgrade Pen" sign right beside the entrance arch
		buildUpgradePenSign(model, o, def.stationSide)

		-- A couple of small non-colliding grass tufts inside the plot corners
		local innerTufts = {
			o * CFrame.new(-half + 4.2, PLOT_FLOOR_TOP, half - 4.5),
			o * CFrame.new(half - 4.8, PLOT_FLOOR_TOP, half - 5.2),
			o * CFrame.new(if i % 2 == 0 then -half + 5.0 else half - 5.0, PLOT_FLOOR_TOP, -half + 5.5),
		}
		for _, cf in innerTufts do
			buildGrassTuft(model, cf, rng, rng:NextNumber(0.75, 1.05))
		end

		-- Open floor for free-placement incubating orbs
		subFolder("IncubatingOrbs", model)

		model:SetAttribute("PlotIndex", i)
		model:SetAttribute("OwnerUserId", 0)
		model:SetAttribute("OwnerDisplayName", "")
		model:SetAttribute("BaseLevel", 1)
		model:SetAttribute("MaxGobblers", lvl1.MaxGobblers)
		model:SetAttribute("IsUpgrading", false)
		model:SetAttribute("StationSide", def.stationSide)
		model.Parent = folder
	end
end

-- Chunky dark-graphite 3D "Upgrade" sign placed squarely beside a treadmill.
-- Front face (Enum.NormalId.Front of BoardFace) faces straight toward the base entrance (+Z of originCf).
local function buildUpgradeSign(parent: Instance, originCf: CFrame, stationSide: number)
	-- Placed cleanly beside the treadmill, parallel to the plot front fence, facing straight toward the base entrance
	local signBase = originCf * CFrame.new(-stationSide * 6.2, 0, 0) * CFrame.Angles(0, math.pi, 0)
	buildChunkyUpgradeSignModel(parent, "UpgradeSign", signBase, rgb(68, 178, 255))
end

local function buildTrainingStations()
	local folder = newFolder("TrainingStations", workspace)
	local half = PLOT_SIZE / 2

	for i, def in PLOTS do
		local plotCf = CFrame.lookAt(def.pos, def.pos + def.facing)
		-- Positioned outside the plot with extra clearance from the entrance, facing the courtyard (-Z local)
		local so = plotCf * CFrame.new(def.stationSide * 15.0, 0, -half - 13.0)

		local model = Instance.new("Model")
		model.Name = "Training_" .. i

		-- Fixed invisible origin anchor at ground level (Y = 0) so upgrades always rebuild at the exact CFrame
		local anchor = makePart(model, "OriginAnchor", Vector3.new(0.4, 0.4, 0.4), so, rgb(255, 255, 255), M.SmoothPlastic)
		anchor.Transparency = 1
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		model.PrimaryPart = anchor

		-- Level 1 starter Wooden Treadmill
		local treadmill = TrainingConfig.BuildTreadmillModel(1, so)
		treadmill.Parent = model

		-- Physical dark-navy "Upgrade" sign beside the treadmill
		buildUpgradeSign(model, so, def.stationSide)

		model:SetAttribute("PlotIndex", i)
		model:SetAttribute("OwnerUserId", 0)
		model:SetAttribute("IsInUse", false)
		model:SetAttribute("IsUpgrading", false)
		model:SetAttribute("TrainingLevel", 1)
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
		-- on top of the cliffs (varied height, spacing, and occasional clusters)
		local zCursor = zStart - rng:NextNumber(4, 10)
		local zEnd = zStart - ZONE_L + 4
		while zCursor > zEnd do
			local scale = rng:NextNumber(1.2, 2.0)
			style(folder, Vector3.new(side * rng:NextNumber(OPEN_HALF + 2.2, OPEN_HALF + RAVINE_WALL_T - 2.2), WALL_H, zCursor), rng, zone, scale)
			if rng:NextNumber() < 0.35 and zCursor - 6 > zEnd then
				style(
					folder,
					Vector3.new(side * rng:NextNumber(OPEN_HALF + 2.2, OPEN_HALF + RAVINE_WALL_T - 2.2), WALL_H, zCursor - rng:NextNumber(4.5, 6.8)),
					rng,
					zone,
					rng:NextNumber(1.05, 1.55)
				)
			end
			zCursor -= rng:NextNumber(11, 20)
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
