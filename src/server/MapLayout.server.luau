--!strict
-- Spacious, walled "simulator" map (Stage 2.5).
-- Strict Y-top hierarchy (prevents Z-fighting):
--   Ground / biome floors: Y = 0.0
--   Courtyard stone path:  Y = 0.08
--   Boundary / zone lines: Y = 0.15
--   Plot bases (1..6):     Y = 0.30
--   SpawnLocation:         Y = 0.40
--   TrainingPad frames:    Y = 0.50
--   TrainingPads & glows:  Y = 0.60
-- The whole map is rebuilt on every server start. Everything is Anchored.

local CollectionService = game:GetService("CollectionService")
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
local COURT_HALF_X = 105 -- courtyard 210 (X) x 150 (Z)
local COURT_HALF_Z = 75
local COURT_WALL_T = 10
local OPENING = 116 -- passage on the -Z side == ravine width
local OPEN_HALF = OPENING / 2
local RAVINE_WALL_T = 12

local ZONE_W = OPENING
local ZONE_L = 72
local ZONE_START_Z = -COURT_HALF_Z

local PLOT_SIZE = 38
local PLOT_FLOOR_TOP = 0.3
local PAD_SIZE = Vector3.new(10, 0.3, 10) -- sits on plot floor (0.3 -> 0.6)
local PAD_TAG = "TrainingPad"

local BLOCK = Enum.PartType.Block
local M = Enum.Material

-- Helpers ----------------------------------------------------------------------
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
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
local function blk(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, transparency: number?): Part
	local p = makePart(parent, "Decor", size, cf, color, material)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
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

-- Flat glowing circle lying on the ground (top surface at Y = 0.6).
local function glowCircle(parent: Instance, cf: CFrame, diameter: number, color: Color3)
	local p = makePart(parent, "GlowCircle", Vector3.new(0.6, diameter, diameter), cf * CFrame.Angles(0, 0, math.pi / 2), color, M.Neon)
	p.Shape = Enum.PartType.Cylinder
	p.Transparency = 0.25
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
end

-- Cliff walls --------------------------------------------------------------------
type Layer = { Color: Color3, Material: Enum.Material, Weight: number }
type WallTheme = { Layers: { Layer }, CapColor: Color3, CapMaterial: Enum.Material }

local function layer(color: Color3, material: Enum.Material, weight: number): Layer
	return { Color = color, Material = material, Weight = weight }
end

local WALL_THEMES: { [string]: WallTheme } = {
	Meadow = {
		Layers = { layer(rgb(112, 78, 48), M.Ground, 3), layer(rgb(130, 92, 58), M.Ground, 2), layer(rgb(104, 72, 45), M.Ground, 3), layer(rgb(124, 88, 54), M.Ground, 2) },
		CapColor = rgb(86, 172, 70),
		CapMaterial = M.Grass,
	},
	Desert = {
		Layers = { layer(rgb(196, 148, 90), M.Sandstone, 2), layer(rgb(222, 182, 120), M.Sandstone, 2), layer(rgb(176, 124, 74), M.Sandstone, 2), layer(rgb(214, 170, 108), M.Sandstone, 2), layer(rgb(190, 140, 84), M.Sandstone, 2) },
		CapColor = rgb(236, 205, 140),
		CapMaterial = M.Sand,
	},
	Frost = {
		Layers = { layer(rgb(238, 245, 252), M.Snow, 2), layer(rgb(150, 208, 245), M.Ice, 2), layer(rgb(225, 238, 250), M.Snow, 2), layer(rgb(120, 190, 235), M.Ice, 2), layer(rgb(235, 244, 252), M.Snow, 2) },
		CapColor = rgb(252, 253, 255),
		CapMaterial = M.Snow,
	},
	Volcano = {
		Layers = { layer(rgb(28, 24, 26), M.Basalt, 3), layer(rgb(44, 36, 36), M.Slate, 2), layer(rgb(24, 20, 22), M.Basalt, 3), layer(rgb(40, 33, 33), M.Slate, 2) },
		CapColor = rgb(62, 50, 50),
		CapMaterial = M.Slate,
	},
	Void = {
		Layers = { layer(rgb(30, 14, 52), M.Slate, 3), layer(rgb(20, 9, 38), M.Basalt, 2), layer(rgb(38, 18, 66), M.Slate, 3), layer(rgb(16, 8, 30), M.Basalt, 2) },
		CapColor = rgb(70, 36, 115),
		CapMaterial = M.Slate,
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

-- Biome decorations (all CanCollide = false) ----------------------------------------
-- Each style places ONE decoration standing at `at`; `k` scales it (cliff tops use bigger props).
type DecorFn = (Folder, Vector3, Random, MeteorConfig.Zone, number) -> ()
local decorStyles: { [string]: DecorFn } = {}

local function yaw(at: Vector3, rng: Random): CFrame
	return CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
end

decorStyles.Meadow = function(f, at, rng, zone, k)
	local base = yaw(at, rng)
	local pick = rng:NextInteger(1, 6)
	if pick <= 2 then -- blocky tree
		blk(f, Vector3.new(1.2, 5, 1.2) * k, base * CFrame.new(0, 2.5 * k, 0), rgb(110, 75, 45), M.Wood)
		blk(f, Vector3.new(5, 3, 5) * k, base * CFrame.new(0, 6.5 * k, 0), rgb(60, 145, 60), M.Grass)
		blk(f, Vector3.new(3, 2.5, 3) * k, base * CFrame.new(0, 9.2 * k, 0), rgb(75, 165, 70), M.Grass)
	elseif pick == 3 then -- bush
		blk(f, Vector3.new(3, 2, 3) * k, base * CFrame.new(0, 1 * k, 0), rgb(55, 135, 55), M.Grass)
		blk(f, Vector3.new(2, 1.6, 2) * k, base * CFrame.new(1.4 * k, 0.8 * k, 0.6 * k), rgb(70, 155, 65), M.Grass)
		blk(f, Vector3.new(0.7, 0.7, 0.7) * k, base * CFrame.new(-0.6 * k, 2.2 * k, 0.4 * k), zone.AccentColor, M.SmoothPlastic)
	elseif pick == 4 then -- grass tufts
		for _ = 1, 4 do
			local h = rng:NextNumber(0.9, 1.8) * k
			blk(f, Vector3.new(0.3, h, 0.3) * 1, base * CFrame.new(rng:NextNumber(-1, 1) * k, h / 2, rng:NextNumber(-1, 1) * k) * CFrame.Angles(0, 0, rng:NextNumber(-0.25, 0.25)), rgb(110, 195, 80), M.Grass)
		end
	else -- pebbles
		for _ = 1, 3 do
			local s = rng:NextNumber(0.7, 1.7) * k
			blk(f, Vector3.new(s * 1.3, s, s * 1.1), base * CFrame.new(rng:NextNumber(-2, 2) * k, s / 2, rng:NextNumber(-2, 2) * k) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), rgb(135, 135, 138), M.Slate)
		end
	end
end

decorStyles.Desert = function(f, at, rng, zone, k)
	local base = yaw(at, rng)
	local pick = rng:NextInteger(1, 5)
	if pick <= 2 then -- blocky cactus
		local h = rng:NextNumber(5, 8) * k
		local green = rgb(70, 140, 70)
		blk(f, Vector3.new(1.4, h, 1.4) * 1, base * CFrame.new(0, h / 2, 0), green, M.Grass)
		blk(f, Vector3.new(2.2, 0.9, 0.9) * 1, base * CFrame.new(1.6, h * 0.5, 0), green, M.Grass)
		blk(f, Vector3.new(0.9, 2.6, 0.9) * 1, base * CFrame.new(2.5, h * 0.5 + 1.2, 0), green, M.Grass)
		blk(f, Vector3.new(2, 0.9, 0.9) * 1, base * CFrame.new(-1.5, h * 0.35, 0), green, M.Grass)
		blk(f, Vector3.new(0.9, 2.2, 0.9) * 1, base * CFrame.new(-2.4, h * 0.35 + 1, 0), green, M.Grass)
		blk(f, Vector3.new(0.8, 0.8, 0.8), base * CFrame.new(0, h + 0.4, 0), zone.AccentColor, M.SmoothPlastic)
	elseif pick == 3 then -- small stepped pyramid
		for i = 0, 3 do
			local w = (6 - i * 1.4) * k
			blk(f, Vector3.new(w, 1.2 * k, w), base * CFrame.new(0, (0.6 + i * 1.2) * k, 0), rgb(222 - i * 8, 186 - i * 8, 120 - i * 6), M.Sandstone)
		end
	elseif pick == 4 then -- skull on a rock
		blk(f, Vector3.new(3, 1.2, 2.4) * k, base * CFrame.new(0, 0.6 * k, 0), rgb(175, 125, 80), M.Sandstone)
		blk(f, Vector3.new(1.8, 1.5, 1.6) * k, base * CFrame.new(0, 1.9 * k, 0), rgb(240, 236, 220), M.SmoothPlastic)
		blk(f, Vector3.new(1.1, 0.5, 1.2) * k, base * CFrame.new(0, 0.95 * k, 0), rgb(235, 230, 212), M.SmoothPlastic)
		blk(f, Vector3.new(0.45, 0.45, 0.2) * k, base * CFrame.new(-0.4 * k, 2.1 * k, -0.82 * k), rgb(20, 15, 15), M.SmoothPlastic)
		blk(f, Vector3.new(0.45, 0.45, 0.2) * k, base * CFrame.new(0.4 * k, 2.1 * k, -0.82 * k), rgb(20, 15, 15), M.SmoothPlastic)
	else -- sandstone rocks
		local s = rng:NextNumber(2.5, 4.5) * k
		blk(f, Vector3.new(s, s * 0.8, s * 0.9), base * CFrame.new(0, s * 0.4, 0), rgb(190, 140, 90), M.Sandstone)
		blk(f, Vector3.new(s * 0.6, s * 0.5, s * 0.6), base * CFrame.new(s * 0.7, s * 0.25, s * 0.3) * CFrame.Angles(0, 0.6, 0.1), rgb(165, 115, 75), M.Sandstone)
	end
end

decorStyles.Frost = function(f, at, rng, zone, k)
	local base = yaw(at, rng)
	local pick = rng:NextInteger(1, 5)
	if pick <= 2 then -- giant ice crystal cluster
		local h = rng:NextNumber(9, 14) * k
		local w = rng:NextNumber(2, 3) * k
		blk(f, Vector3.new(w, h, w), base * CFrame.new(0, h / 2, 0) * CFrame.Angles(0.08, 0, 0.06), rgb(165, 220, 250), M.Ice, 0.15)
		blk(f, Vector3.new(w * 0.72, w * 0.72, w * 0.72), base * CFrame.new(0, h + w * 0.1, 0) * CFrame.Angles(0.78, 0.78, 0), rgb(215, 245, 255), M.Ice, 0.1)
		blk(f, Vector3.new(w * 0.6, h * 0.55, w * 0.6), base * CFrame.new(w * 1.1, h * 0.27, 0.3) * CFrame.Angles(0, 0.4, -0.25), rgb(130, 200, 245), M.Ice, 0.2)
		blk(f, Vector3.new(w * 0.5, h * 0.4, w * 0.5), base * CFrame.new(-w * 1.0, h * 0.2, -0.4) * CFrame.Angles(0.2, 0.2, 0.3), rgb(190, 235, 255), M.Ice, 0.2)
		blk(f, Vector3.new(0.35, h * 0.5, 0.35), base * CFrame.new(0, h * 0.3, -w * 0.52), zone.AccentColor, M.Neon, 0.25)
	else -- snowy blocky pine
		blk(f, Vector3.new(1.2, 3, 1.2) * k, base * CFrame.new(0, 1.5 * k, 0), rgb(95, 65, 40), M.Wood)
		for i = 0, 2 do
			local w = (6 - i * 1.8) * k
			local y = (3.8 + i * 2.2) * k
			blk(f, Vector3.new(w, 2.2 * k, w), base * CFrame.new(0, y, 0), rgb(35, 105, 70), M.Grass)
			blk(f, Vector3.new(w * 0.92, 0.6 * k, w * 0.92), base * CFrame.new(0, y + 1.2 * k, 0), rgb(250, 252, 255), M.Snow)
		end
	end
end

local function addSmoke(part: Part)
	local e = Instance.new("ParticleEmitter")
	e.Rate = 3
	e.Lifetime = NumberRange.new(3, 5)
	e.Speed = NumberRange.new(3, 5)
	e.SpreadAngle = Vector2.new(15, 15)
	e.Acceleration = Vector3.new(0, 2, 0)
	e.Color = ColorSequence.new(rgb(70, 66, 66))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 5) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = part
end

decorStyles.Volcano = function(f, at, rng, zone, k)
	local base = yaw(at, rng)
	local pick = rng:NextInteger(1, 4)
	local s = rng:NextNumber(3.5, 6) * k
	if pick <= 2 then -- smoking basalt rock with glowing crack
		local rock = blk(f, Vector3.new(s, s * 1.3, s * 0.9), base * CFrame.new(0, s * 0.65, 0) * CFrame.Angles(0.05, 0, 0.08), rgb(50, 42, 42), M.Basalt)
		blk(f, Vector3.new(s * 0.55, s * 0.9, s * 0.55), base * CFrame.new(s * 0.8, s * 0.45, 0.2 * s), rgb(35, 30, 30), M.Slate)
		blk(f, Vector3.new(0.3, s * 0.9, 0.3), base * CFrame.new(0, s * 0.65, -s * 0.47) * CFrame.Angles(0, 0, 0.3), zone.AccentColor, M.Neon)
		if rng:NextInteger(1, 2) == 1 then
			addSmoke(rock)
		end
	elseif pick == 3 then -- glowing embers on dark stones
		blk(f, Vector3.new(s, s * 0.6, s), base * CFrame.new(0, s * 0.3, 0), rgb(38, 32, 32), M.Slate)
		for _ = 1, 4 do
			local e = rng:NextNumber(0.5, 1) * k
			blk(f, Vector3.new(e, e, e), base * CFrame.new(rng:NextNumber(-s, s) * 0.6, s * 0.6 + e * 0.4, rng:NextNumber(-s, s) * 0.6) * CFrame.Angles(0.5, 0.5, 0), rgb(255, 150 + rng:NextInteger(0, 60), 40), M.Neon)
		end
	else -- obsidian spikes with lava veins
		for i = -1, 1 do
			local h = rng:NextNumber(4, 8) * k
			blk(f, Vector3.new(1.4 * k, h, 1.4 * k), base * CFrame.new(i * 1.6 * k, h / 2, 0) * CFrame.Angles(0, 0.3 * i, 0.1 * i), rgb(25, 20, 24), M.Basalt)
			blk(f, Vector3.new(0.25, h * 0.7, 0.25), base * CFrame.new(i * 1.6 * k, h * 0.4, -0.72 * k), zone.AccentColor, M.Neon)
		end
	end
end

decorStyles.Void = function(f, at, rng, zone, k)
	local base = yaw(at, rng)
	local pick = rng:NextInteger(1, 5)
	local cyan = rgb(60, 240, 255)
	if pick <= 2 then -- levitating crystal
		local h = rng:NextNumber(4, 6) * k
		local hover = rng:NextNumber(5, 8) * k
		blk(f, Vector3.new(2.6 * k, 0.4, 2.6 * k), base * CFrame.new(0, 0.2, 0), rgb(15, 8, 28), M.Slate)
		blk(f, Vector3.new(0.3, 0.3, 0.3) * k, base * CFrame.new(0, 1, 0), zone.AccentColor, M.Neon)
		blk(f, Vector3.new(1.8 * k, h, 1.8 * k), base * CFrame.new(0, hover + h / 2, 0) * CFrame.Angles(0.5, 0.8, 0.5), if pick == 1 then zone.AccentColor else cyan, M.Neon, 0.1)
		blk(f, Vector3.new(0.8 * k, 1.6 * k, 0.8 * k), base * CFrame.new(1.8 * k, hover + 1.5 * k, 0.6 * k) * CFrame.Angles(0.4, 0.2, 0.7), zone.AccentColor, M.Neon, 0.2)
	elseif pick == 3 then -- cosmic light pillar
		local h = if k > 1 then 18 else 28
		local pillar = blk(f, Vector3.new(1.4, h, 1.4), base * CFrame.new(0, h / 2, 0), zone.AccentColor, M.Neon, 0.55)
		blk(f, Vector3.new(3.4, 0.8, 3.4), base * CFrame.new(0, 0.4, 0), rgb(15, 8, 28), M.Slate)
		blk(f, Vector3.new(0.5, h, 0.5), base * CFrame.new(0, h / 2, 0), rgb(255, 255, 255), M.Neon, 0.2)
		local light = Instance.new("PointLight")
		light.Color = zone.AccentColor
		light.Range = 16
		light.Brightness = 1.5
		light.Parent = pillar
	else -- floating shards
		for _ = 1, 4 do
			local sz = rng:NextNumber(0.7, 1.5) * k
			blk(f, Vector3.new(sz, sz * 1.6, sz), base * CFrame.new(rng:NextNumber(-2.5, 2.5) * k, rng:NextNumber(2, 8) * k, rng:NextNumber(-2.5, 2.5) * k) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0), if rng:NextInteger(1, 2) == 1 then zone.AccentColor else cyan, M.Neon, 0.1)
		end
	end
end

-- Vertical lava stripes (Volcano) / neon cracks (Void) on the inner face of a ravine wall.
local function wallExtras(folder: Folder, zone: MeteorConfig.Zone, side: number, zStart: number, rng: Random)
	local x = side * (OPEN_HALF - 1) -- just in front of the inner wall face
	if zone.DecorStyle == "Volcano" then
		for _ = 1, 6 do
			local h = rng:NextNumber(8, 22)
			local z = zStart - rng:NextNumber(3, ZONE_L - 3)
			blk(folder, Vector3.new(0.6, h, rng:NextNumber(0.8, 1.4)), CFrame.new(x, rng:NextNumber(1, WALL_H - 2 - h) + h / 2, z), zone.AccentColor, M.Neon)
		end
	elseif zone.DecorStyle == "Void" then
		for _ = 1, 4 do
			local y = rng:NextNumber(2, 18)
			local z = zStart - rng:NextNumber(6, ZONE_L - 6)
			for _ = 1, 3 do
				local len = rng:NextNumber(4, 7)
				local theta = rng:NextNumber(-0.7, 0.7)
				local dirY, dirZ = math.cos(theta), math.sin(theta)
				blk(folder, Vector3.new(0.5, len, 0.7), CFrame.new(x, y + dirY * len / 2, z + dirZ * len / 2) * CFrame.Angles(theta, 0, 0), if rng:NextInteger(1, 3) == 1 then rgb(60, 240, 255) else zone.AccentColor, M.Neon)
				y += dirY * len
				z += dirZ * len
			end
		end
	end
end

-- SpawnZone ------------------------------------------------------------------------

local function buildStall(parent: Instance, name: string, pos: Vector3, faceDir: Vector3, signText: string, stripeA: Color3, stripeB: Color3, glow: Color3, signColor: Color3, speedy: boolean)
	local model = Instance.new("Model")
	model.Name = name
	local o = CFrame.lookAt(pos, pos + faceDir) -- front (-Z local) faces the courtyard centre
	local wood = rgb(120, 80, 45)

	local counter = makePart(model, "Counter", Vector3.new(10, 3.4, 3), o * CFrame.new(0, 1.7, 0), wood, M.Wood)
	makePart(model, "BackWall", Vector3.new(10, 8, 0.8), o * CFrame.new(0, 4, 2.2), wood, M.Wood)
	makePart(model, "PostLeft", Vector3.new(0.9, 9, 0.9), o * CFrame.new(-4.7, 4.5, -1.8), wood, M.Wood)
	makePart(model, "PostRight", Vector3.new(0.9, 9, 0.9), o * CFrame.new(4.7, 4.5, -1.8), wood, M.Wood)

	-- striped awning (tilted roof + hanging valance)
	local stripeW = 12 / 8
	for i = 0, 7 do
		local color = if i % 2 == 0 then stripeA else stripeB
		local x = -6 + stripeW / 2 + i * stripeW
		makePart(model, "Awning", Vector3.new(stripeW, 0.5, 6.4), o * CFrame.new(x, 9.2, -0.7) * CFrame.Angles(-0.12, 0, 0), color, M.Fabric)
		makePart(model, "Valance", Vector3.new(stripeW, 1.2, 0.3), o * CFrame.new(x, 8.3, -3.95), color, M.Fabric)
	end

	local sign = makePart(model, "Sign", Vector3.new(11, 3, 0.6), o * CFrame.new(0, 11.7, -0.7), rgb(28, 28, 34), M.SmoothPlastic)
	addSignText(sign, Enum.NormalId.Front, signText, signColor)
	makePart(model, "SignSupportLeft", Vector3.new(0.5, 1.6, 0.5), o * CFrame.new(-4.5, 10.3, -0.7), wood, M.Wood)
	makePart(model, "SignSupportRight", Vector3.new(0.5, 1.6, 0.5), o * CFrame.new(4.5, 10.3, -0.7), wood, M.Wood)

	if speedy then -- lightning bolt + boots on the counter
		local bolt = rgb(255, 235, 60)
		makePart(model, "BoltTop", Vector3.new(0.8, 3, 0.3), o * CFrame.new(-0.4, 5.6, 1.7) * CFrame.Angles(0, 0, -0.35), bolt, M.Neon)
		makePart(model, "BoltBottom", Vector3.new(0.8, 3, 0.3), o * CFrame.new(0.5, 4.0, 1.7) * CFrame.Angles(0, 0, -0.35), bolt, M.Neon)
		makePart(model, "BootLeft", Vector3.new(1.4, 1, 2.2), o * CFrame.new(-2.2, 3.9, -0.3), rgb(60, 140, 255), M.SmoothPlastic)
		makePart(model, "BootRight", Vector3.new(1.4, 1, 2.2), o * CFrame.new(2.2, 3.9, -0.3), rgb(60, 140, 255), M.SmoothPlastic)
	else -- display pickaxe
		makePart(model, "PickHandle", Vector3.new(0.5, 0.5, 4), o * CFrame.new(0, 4.4, -0.3) * CFrame.Angles(0, 0.4, 0), rgb(130, 90, 50), M.Wood)
		makePart(model, "PickHead", Vector3.new(3.4, 0.7, 0.7), o * CFrame.new(0, 4.4, -2.1) * CFrame.Angles(0, 0.4, 0), rgb(185, 190, 200), M.Metal)
	end

	glowCircle(model, o * CFrame.new(0, 0.3, -8), 10, glow)
	model.PrimaryPart = counter
	model.Parent = parent
end

local function buildMachine(parent: Instance, name: string, pos: Vector3, faceDir: Vector3, signText: string, accent: Color3, icon: string)
	local model = Instance.new("Model")
	model.Name = name
	local o = CFrame.lookAt(pos, pos + faceDir)
	local metal = rgb(72, 78, 90)

	local body = makePart(model, "Body", Vector3.new(8, 7, 6), o * CFrame.new(0, 3.5, 0), metal, M.Metal)
	makePart(model, "Top", Vector3.new(9, 1, 7), o * CFrame.new(0, 7.5, 0), accent, M.SmoothPlastic)
	makePart(model, "Panel", Vector3.new(6, 4.6, 0.4), o * CFrame.new(0, 3.9, -3.1), rgb(30, 32, 40), M.SmoothPlastic)
	makePart(model, "FootLeft", Vector3.new(1.4, 0.6, 6.6), o * CFrame.new(-3.4, 0.3, 0), rgb(40, 42, 50), M.Metal)
	makePart(model, "FootRight", Vector3.new(1.4, 0.6, 6.6), o * CFrame.new(3.4, 0.3, 0), rgb(40, 42, 50), M.Metal)

	if icon == "gear" then
		local center = o * CFrame.new(0, 3.9, -3.5)
		local disc = makePart(model, "GearDisc", Vector3.new(0.5, 2.6, 2.6), center * CFrame.Angles(0, math.pi / 2, 0), accent, M.Neon)
		disc.Shape = Enum.PartType.Cylinder
		for i = 0, 7 do
			local a = i * math.pi / 4
			makePart(model, "GearTooth", Vector3.new(0.8, 0.8, 0.5), center * CFrame.new(math.cos(a) * 1.6, math.sin(a) * 1.6, 0) * CFrame.Angles(0, 0, a), accent, M.Neon)
		end
		local hole = makePart(model, "GearHole", Vector3.new(0.6, 1, 1), center * CFrame.new(0, 0, -0.05) * CFrame.Angles(0, math.pi / 2, 0), rgb(30, 32, 40), M.SmoothPlastic)
		hole.Shape = Enum.PartType.Cylinder
		makePart(model, "Chimney", Vector3.new(1.4, 3, 1.4), o * CFrame.new(2.6, 9.5, 1.5), rgb(55, 58, 68), M.Metal)
	else -- coin
		local coin = makePart(model, "Coin", Vector3.new(0.5, 3.2, 3.2), o * CFrame.new(0, 3.9, -3.45) * CFrame.Angles(0, math.pi / 2, 0), rgb(255, 205, 40), M.Neon)
		coin.Shape = Enum.PartType.Cylinder
		local plate = makePart(model, "CoinPlate", Vector3.new(2.2, 2.2, 0.2), o * CFrame.new(0, 3.9, -3.75), rgb(255, 215, 70), M.SmoothPlastic)
		addSignText(plate, Enum.NormalId.Front, "$", rgb(120, 80, 0))
		makePart(model, "Hopper", Vector3.new(4.6, 1.2, 4.6), o * CFrame.new(0, 8.6, 0), rgb(55, 58, 68), M.Metal)
		makePart(model, "HopperRim", Vector3.new(5.4, 0.5, 5.4), o * CFrame.new(0, 9.4, 0), accent, M.Neon)
	end

	local sign = makePart(model, "Sign", Vector3.new(11, 2.6, 0.5), o * CFrame.new(0, 11.3, 0), rgb(28, 28, 34), M.SmoothPlastic)
	addSignText(sign, Enum.NormalId.Front, signText, accent)
	makePart(model, "SignSupportLeft", Vector3.new(0.5, 2.6, 0.5), o * CFrame.new(-4.5, 9.3, 0), metal, M.Metal)
	makePart(model, "SignSupportRight", Vector3.new(0.5, 2.6, 0.5), o * CFrame.new(4.5, 9.3, 0), metal, M.Metal)

	glowCircle(model, o * CFrame.new(0, 0.3, -8), 10, accent)
	model.PrimaryPart = body
	model.Parent = parent
end

local function buildSafeGate(parent: Instance, zone: MeteorConfig.Zone)
	local z = ZONE_START_Z + 1.5
	local green = rgb(70, 235, 110)
	-- boundary line on the ground (top Y = 0.15): red / white hazard tiles across the full passage
	local tileW = 4
	local tileCount = OPENING // tileW
	for i = 0, tileCount - 1 do
		local x = -OPEN_HALF + tileW / 2 + i * tileW
		local c = if i % 2 == 0 then rgb(235, 60, 60) else rgb(250, 250, 250)
		local t = makePart(parent, "SafeLine", Vector3.new(tileW, 0.15, 1.6), CFrame.new(x, 0.075, ZONE_START_Z + 4), c, M.SmoothPlastic)
		t.CanCollide = false
	end
	local wood = rgb(70, 74, 84)
	makePart(parent, "SafeGatePostLeft", Vector3.new(3, 12, 3), CFrame.new(-(OPEN_HALF - 2.5), 6, z), wood, M.Metal)
	makePart(parent, "SafeGatePostRight", Vector3.new(3, 12, 3), CFrame.new(OPEN_HALF - 2.5, 6, z), wood, M.Metal)
	makePart(parent, "SafeGateBeam", Vector3.new(OPENING - 2, 1.6, 3), CFrame.new(0, 12.8, z), wood, M.Metal)
	makePart(parent, "SafeGateGlow", Vector3.new(OPENING - 2, 0.4, 3.2), CFrame.new(0, 11.8, z), green, M.Neon)
	local sign = makePart(parent, "SafeGateSign", Vector3.new(34, 5, 1), CFrame.new(0, 16.1, z), rgb(18, 24, 20), M.SmoothPlastic)
	addSignText(sign, Enum.NormalId.Back, "SAFE ZONE", green) -- read from the courtyard (+Z side)
	addSignText(sign, Enum.NormalId.Front, "METEOR ZONES", zone.AccentColor) -- read from the ravine
end

local function buildSpawnZone()
	local old = workspace:FindFirstChild("TrainingPad") -- legacy shared pad (pads now live inside bases)
	if old then
		old:Destroy()
	end

	local folder = newFolder("SpawnZone", workspace)
	local ground = subFolder("Ground", folder)
	local walls = subFolder("Walls", folder)
	local decor = subFolder("Decor", folder)

	-- checkerboard grass, non-overlapping 10 x 10 tiles (top Y = 0.0)
	local tile = 10
	local cols, rows = (COURT_HALF_X * 2) // tile, (COURT_HALF_Z * 2) // tile
	for ix = 0, cols - 1 do
		for iz = 0, rows - 1 do
			local c = if (ix + iz) % 2 == 0 then rgb(98, 178, 74) else rgb(86, 163, 64)
			makePart(ground, "Tile", Vector3.new(tile, 1, tile), CFrame.new(-COURT_HALF_X + tile / 2 + ix * tile, -0.5, -COURT_HALF_Z + tile / 2 + iz * tile), c, M.Grass)
		end
	end
	-- stone path from SpawnLocation (+4) to SafeLine (-70.2), top Y = 0.08 (no overlap with either)
	local path = makePart(ground, "Path", Vector3.new(14, 0.08, 74), CFrame.new(0, 0.04, -33.1), rgb(200, 182, 140), M.Pavement)
	path.CanCollide = false

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "SpawnLocation"
	spawn.Size = Vector3.new(12, 0.4, 12)
	spawn.CFrame = CFrame.new(0, 0.2, 10) -- LookVector = -Z (toward the ravine), top Y = 0.4
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Color = rgb(255, 245, 200)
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

	buildSafeGate(folder, zone1)

	-- symmetrical line along the -Z wall on both sides of the gate, facing +Z (courtyard centre)
	-- left of gate: Pickaxe Shop + Crafting Machine; right of gate: Speed Shop + Sell Machine
	buildStall(folder, "PickaxeShop", Vector3.new(-69, 0, -70), Vector3.new(0, 0, 1), "PICKAXE SHOP", rgb(220, 50, 50), rgb(250, 250, 250), rgb(255, 90, 90), rgb(255, 220, 60), false)
	buildMachine(folder, "CraftingMachine", Vector3.new(-89, 0, -70), Vector3.new(0, 0, 1), "CRAFTING MACHINE", rgb(255, 160, 40), "gear")
	buildStall(folder, "SpeedShop", Vector3.new(69, 0, -70), Vector3.new(0, 0, 1), "SPEED SHOP", rgb(250, 210, 40), rgb(250, 250, 250), rgb(255, 235, 80), rgb(120, 200, 255), true)
	buildMachine(folder, "SellMachine", Vector3.new(89, 0, -70), Vector3.new(0, 0, 1), "SELL MACHINE", rgb(90, 235, 120), "coin")
end

-- PlotSpawns ----------------------------------------------------------------------
-- Horseshoe along the back and side cliffs with 14-15 stud gaps between all adjacent plots
-- and 7-stud clearance from the cliffs. facing = direction from the base toward the courtyard.
local PLOTS = {
	{ pos = Vector3.new(-79, 0, -27), facing = Vector3.new(1, 0, 0) },
	{ pos = Vector3.new(-79, 0, 25), facing = Vector3.new(1, 0, 0) },
	{ pos = Vector3.new(-26, 0, 49), facing = Vector3.new(0, 0, -1) },
	{ pos = Vector3.new(26, 0, 49), facing = Vector3.new(0, 0, -1) },
	{ pos = Vector3.new(79, 0, 25), facing = Vector3.new(-1, 0, 0) },
	{ pos = Vector3.new(79, 0, -27), facing = Vector3.new(-1, 0, 0) },
}
local PLOT_COLORS = {
	rgb(235, 80, 80),
	rgb(255, 160, 50),
	rgb(250, 215, 60),
	rgb(90, 200, 90),
	rgb(70, 160, 255),
	rgb(180, 100, 240),
}

-- Fence run between two local (x, z) points of the plot, along X or Z only.
local function fenceRun(model: Model, o: CFrame, ax: number, az: number, bx: number, bz: number, color: Color3)
	local len = math.abs(bx - ax) + math.abs(bz - az)
	local mx, mz = (ax + bx) / 2, (az + bz) / 2
	local rot = if math.abs(bx - ax) > 0.01 then 0 else math.pi / 2
	local base = o * CFrame.new(mx, PLOT_FLOOR_TOP, mz) * CFrame.Angles(0, rot, 0)
	makePart(model, "RailLow", Vector3.new(len, 0.5, 0.4), base * CFrame.new(0, 1.1, 0), color, M.SmoothPlastic)
	makePart(model, "RailHigh", Vector3.new(len, 0.5, 0.4), base * CFrame.new(0, 2.3, 0), color, M.SmoothPlastic)
	local posts = math.max(1, math.floor(len / 4))
	for i = 0, posts do
		local x = -len / 2 + len * i / posts
		makePart(model, "FencePost", Vector3.new(0.8, 3.4, 0.8), base * CFrame.new(x, 1.7, 0), rgb(112, 76, 44), M.Wood)
	end
end

local function buildPlots()
	local folder = newFolder("PlotSpawns", workspace)
	local half = PLOT_SIZE / 2
	local wood = rgb(112, 76, 44)

	for i, def in PLOTS do
		local color = PLOT_COLORS[i]
		local o = CFrame.lookAt(def.pos, def.pos + def.facing) -- front (-Z local) = courtyard side

		local model = Instance.new("Model")
		model.Name = "Plot_" .. i

		-- plot floor: bottom Y = 0.0, top Y = 0.3
		local base = makePart(model, "Base", Vector3.new(PLOT_SIZE, PLOT_FLOOR_TOP, PLOT_SIZE), o * CFrame.new(0, PLOT_FLOOR_TOP / 2, 0), rgb(124, 184, 96), M.Grass)
		model.PrimaryPart = base

		-- low coloured fence, wide entrance (16 studs) on the courtyard side
		fenceRun(model, o, -half, half, half, half, color) -- back
		fenceRun(model, o, -half, -half, -half, half, color) -- left
		fenceRun(model, o, half, -half, half, half, color) -- right
		fenceRun(model, o, -half, -half, -8, -half, color) -- front left
		fenceRun(model, o, 8, -half, half, -half, color) -- front right

		-- entrance arch + sign (rests on plot floor Y = 0.3)
		makePart(model, "ArchLeft", Vector3.new(1.4, 9, 1.4), o * CFrame.new(-8.7, PLOT_FLOOR_TOP + 4.5, -half), wood, M.Wood)
		makePart(model, "ArchRight", Vector3.new(1.4, 9, 1.4), o * CFrame.new(8.7, PLOT_FLOOR_TOP + 4.5, -half), wood, M.Wood)
		makePart(model, "ArchBeam", Vector3.new(19, 1, 1.4), o * CFrame.new(0, PLOT_FLOOR_TOP + 9.5, -half), color, M.SmoothPlastic)
		local board = makePart(model, "PostSign", Vector3.new(12, 3.4, 0.6), o * CFrame.new(0, PLOT_FLOOR_TOP + 11.7, -half), rgb(25, 25, 30), M.SmoothPlastic)
		addSignText(board, Enum.NormalId.Front, "BASE " .. i, rgb(255, 255, 255))

		-- TrainingPad inside the base: frame top Y = 0.5, pad top Y = 0.6
		local padCf = o * CFrame.new(-11.5, PLOT_FLOOR_TOP + PAD_SIZE.Y / 2, -11)
		makePart(model, "TrainingPadFrame", Vector3.new(11.4, 0.2, 11.4), o * CFrame.new(-11.5, PLOT_FLOOR_TOP + 0.1, -11), rgb(30, 32, 40), M.SmoothPlastic)
		local pad = makePart(model, "TrainingPad", PAD_SIZE, padCf, rgb(0, 200, 255), M.Neon)
		pad.CanCollide = true
		CollectionService:AddTag(pad, PAD_TAG)

		-- small blocky trees in the back corners
		for _, sx in { -1, 1 } do
			local t = o * CFrame.new(sx * (half - 4), PLOT_FLOOR_TOP, half - 3.5)
			makePart(model, "TreeTrunk", Vector3.new(1.2, 5, 1.2), t * CFrame.new(0, 2.5, 0), rgb(110, 75, 45), M.Wood)
			makePart(model, "TreeLeaves", Vector3.new(5, 3, 5), t * CFrame.new(0, 6.5, 0), rgb(60, 145, 60), M.Grass)
			makePart(model, "TreeTop", Vector3.new(3, 2.5, 3), t * CFrame.new(0, 9.2, 0), rgb(75, 165, 70), M.Grass)
		end

		model:SetAttribute("PlotIndex", i)
		model.Parent = folder
	end
end

-- MeteorZones -----------------------------------------------------------------------
-- Closed ravine from the Safe Zone line toward -Z; one biome per MeteorConfig.Zones entry.

local function buildZoneDecor(model: Model, zone: MeteorConfig.Zone, zStart: number)
	local folder = subFolder("Decor", model)
	local style = decorStyles[zone.DecorStyle] or decorStyles.Meadow
	for _, side in { -1, 1 } do
		local rng = Random.new(zone.Index * 1000 + (if side < 0 then 1 else 2))
		-- along the cliff foot (outside the meteor spawn area, hugging the new ravine edges)
		local ground = 10
		for k = 1, ground do
			local z = zStart - 8 - (k - 0.5) / ground * (ZONE_L - 12) + rng:NextNumber(-1, 1)
			style(folder, Vector3.new(side * rng:NextNumber(OPEN_HALF - 3.4, OPEN_HALF - 1.6), 0, z), rng, zone, 1)
		end
		-- on top of the cliffs
		local top = 7
		for k = 1, top do
			local z = zStart - (k - 0.5) / top * ZONE_L + rng:NextNumber(-1.5, 1.5)
			style(folder, Vector3.new(side * rng:NextNumber(OPEN_HALF + 2, OPEN_HALF + RAVINE_WALL_T - 2), WALL_H, z), rng, zone, 1.6)
		end
		wallExtras(folder, zone, side, zStart, rng)
	end
end

local function buildZone(parent: Instance, zone: MeteorConfig.Zone, i: number)
	local zStart = ZONE_START_Z - (i - 1) * ZONE_L -- entrance edge (closest to spawn)
	local zCenter = zStart - ZONE_L / 2
	local theme = WALL_THEMES[zone.DecorStyle] or WALL_THEMES.Meadow

	local model = Instance.new("Model")
	model.Name = "Zone_" .. i
	model:SetAttribute("Zone", i)
	model:SetAttribute("Biome", zone.Name)

	-- floor top = Y 0; no gaps between zones
	local floor = makePart(model, "Floor", Vector3.new(ZONE_W, 1, ZONE_L), CFrame.new(0, -0.5, zCenter), zone.FloorColor, zone.FloorMaterial)
	model.PrimaryPart = floor

	-- invisible area used by the meteor spawner: kept well inside the floor (decor starts near |X| = OPEN_HALF - 3.4)
	local area = makePart(model, "SpawnArea", Vector3.new(ZONE_W - 10, 1, ZONE_L - 6), CFrame.new(0, -0.5, zCenter), zone.AccentColor, nil)
	area.Transparency = 1
	area.CanCollide = false
	area.CanQuery = false
	area.CanTouch = false

	-- border strip at the zone entrance + glowing edges (top Y = 0.15, non-overlapping)
	local strip = makePart(model, "EntranceStrip", Vector3.new(ZONE_W, 0.15, 1.5), CFrame.new(0, 0.075, zStart - 0.75), zone.AccentColor, zone.AccentMaterial)
	strip.CanCollide = false
	for _, side in { -1, 1 } do
		local glow = makePart(model, "EdgeGlow", Vector3.new(0.6, 0.15, ZONE_L - 1.5), CFrame.new(side * (OPEN_HALF - 5.5), 0.075, zCenter - 0.75), zone.AccentColor, zone.AccentMaterial)
		glow.CanCollide = false
	end

	-- cliff walls on both sides, themed per biome
	local walls = subFolder("Walls", model)
	for _, side in { -1, 1 } do
		buildCliff(walls, "Cliff", Vector3.new(side * (OPEN_HALF + RAVINE_WALL_T / 2), 0, zCenter), Vector3.new(RAVINE_WALL_T, 0, ZONE_L), theme, Vector3.new(-side, 0, 0))
	end

	buildZoneDecor(model, zone, zStart)

	-- light gate with the zone name (read from the spawn side)
	local gz = zStart - 3
	local px = OPEN_HALF - 2.5
	makePart(model, "GateLeft", Vector3.new(3, 25, 3), CFrame.new(-px, 12.5, gz), zone.GateColor, zone.CurbMaterial)
	makePart(model, "GateRight", Vector3.new(3, 25, 3), CFrame.new(px, 12.5, gz), zone.GateColor, zone.CurbMaterial)
	makePart(model, "GateBeam", Vector3.new(OPENING - 2, 2, 3), CFrame.new(0, 25, gz), zone.GateColor, zone.CurbMaterial)
	makePart(model, "GateAccent", Vector3.new(OPENING - 2, 0.4, 3.2), CFrame.new(0, 23.9, gz), zone.AccentColor, zone.AccentMaterial)
	local sign = makePart(model, "GateSign", Vector3.new(34, 5, 1), CFrame.new(0, 28.6, gz), rgb(18, 18, 24), M.SmoothPlastic)
	addSignText(sign, Enum.NormalId.Back, zone.SignText, zone.AccentColor)

	model.Parent = parent
end

local function buildZones()
	local old = workspace:FindFirstChild("MeteorZones")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "MeteorZones"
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

buildSpawnZone()
buildPlots()
buildZones()
workspace:SetAttribute("MapReady", true)
