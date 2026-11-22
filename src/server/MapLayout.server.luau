--!strict
-- Map skeleton (greybox): SpawnZone, PlotSpawns (semicircle of 6 big bases), MeteorZones (5 big zones along -Z).
-- Every folder / object is generated only if it does not exist yet in Workspace. Ground level is Y = 0 (floor top = 0.5).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))

local CENTER = Vector3.new(0, 0, 0)

-- Plots
local PLOT_COUNT = 6
local PLOT_SIZE = Vector3.new(46, 1, 46)
local PLOT_RADIUS = 135
local PLOT_ANGLE_MAX = 75 -- degrees from +Z axis, -75..+75

-- Meteor zones
local ZONE_WIDTH = 110
local ZONE_LENGTH = 65
local ZONE_GAP = 6
local ZONE_START_Z = -45

local function makePart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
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

local function newFolder(name: string, parent: Instance): Folder?
	if parent:FindFirstChild(name) then
		return nil
	end
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- SpawnZone -----------------------------------------------------------------

local function buildPickaxeShop(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "PickaxeShop"
	local origin = CFrame.lookAt(Vector3.new(22, 0, 0), Vector3.new(0, 0, 0)) -- front (-Z local) faces plaza center
	local wood = Color3.fromRGB(120, 80, 45)

	local counter = makePart(model, "Counter", Vector3.new(12, 4, 4), origin * CFrame.new(0, 2.5, 0), wood, Enum.Material.Wood)
	makePart(model, "PostLeft", Vector3.new(1, 10, 1), origin * CFrame.new(-5.5, 5.5, 2.5), wood, Enum.Material.Wood)
	makePart(model, "PostRight", Vector3.new(1, 10, 1), origin * CFrame.new(5.5, 5.5, 2.5), wood, Enum.Material.Wood)
	makePart(model, "Roof", Vector3.new(14, 1, 8), origin * CFrame.new(0, 10.5, 0), Color3.fromRGB(200, 50, 50), Enum.Material.Fabric)
	makePart(model, "BackWall", Vector3.new(12, 8, 1), origin * CFrame.new(0, 5, 3.5), wood, Enum.Material.Wood)
	local sign = makePart(model, "Sign", Vector3.new(14, 3.5, 0.6), origin * CFrame.new(0, 13, -3.2), Color3.fromRGB(30, 30, 30), Enum.Material.SmoothPlastic)
	addSignText(sign, Enum.NormalId.Front, "PICKAXE SHOP", Color3.fromRGB(255, 220, 60))
	makePart(model, "DisplayPickaxe", Vector3.new(0.6, 0.6, 3), origin * CFrame.new(0, 4.8, 0), Color3.fromRGB(180, 180, 190), Enum.Material.Metal)

	model.PrimaryPart = counter
	model.Parent = parent
end

local function buildSpawnZone()
	local folder = newFolder("SpawnZone", workspace)
	if folder then
		local grey = Color3.fromRGB(95, 100, 105)
		makePart(folder, "Plaza", Vector3.new(80, 1, 70), CFrame.new(0, 0, 0), grey, Enum.Material.Concrete)

		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "SpawnLocation"
		spawn.Size = Vector3.new(12, 1, 12)
		spawn.CFrame = CFrame.new(0, 1, 0) -- LookVector = -Z (toward meteor zones)
		spawn.Anchored = true
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Color = Color3.fromRGB(255, 255, 255)
		spawn.Material = Enum.Material.SmoothPlastic
		spawn.TopSurface = Enum.SurfaceType.Smooth
		spawn.Parent = folder

		buildPickaxeShop(folder)
	end

	-- TrainingPad lives directly in Workspace; move the existing one, create only if missing.
	local pad = workspace:FindFirstChild("TrainingPad")
	if not pad then
		local p = Instance.new("Part")
		p.Name = "TrainingPad"
		p.Parent = workspace
		pad = p
	end
	if pad:IsA("BasePart") then
		pad.Anchored = true
		pad.Size = Vector3.new(16, 1, 16)
		pad.CFrame = CFrame.new(-22, 1, 0)
		pad.Color = Color3.fromRGB(0, 140, 255)
		pad.Material = Enum.Material.Neon
	end
end

-- PlotSpawns ----------------------------------------------------------------

local function buildPlots()
	local folder = newFolder("PlotSpawns", workspace)
	if not folder then
		return
	end

	for i = 1, PLOT_COUNT do
		local angle = math.rad(-PLOT_ANGLE_MAX + (i - 1) * (2 * PLOT_ANGLE_MAX / (PLOT_COUNT - 1)))
		local pos = Vector3.new(math.sin(angle) * PLOT_RADIUS, 0, math.cos(angle) * PLOT_RADIUS)
		-- front (LookVector) points exactly at the plaza center
		local cf = CFrame.lookAt(pos, CENTER)

		local model = Instance.new("Model")
		model.Name = "Plot_" .. i

		local base = makePart(model, "Plot_" .. i, PLOT_SIZE, cf, Color3.fromRGB(85, 140, 85), Enum.Material.Grass)
		base.Name = "Base"
		model.PrimaryPart = base

		-- border around the edges
		local half = PLOT_SIZE.X / 2
		local borderColor = Color3.fromRGB(240, 200, 60)
		local t = 1
		local e = half - t / 2
		makePart(model, "BorderFront", Vector3.new(PLOT_SIZE.X, 1, t), cf * CFrame.new(0, 1, -e), borderColor, Enum.Material.Neon)
		makePart(model, "BorderBack", Vector3.new(PLOT_SIZE.X, 1, t), cf * CFrame.new(0, 1, e), borderColor, Enum.Material.Neon)
		makePart(model, "BorderLeft", Vector3.new(t, 1, PLOT_SIZE.Z - 2 * t), cf * CFrame.new(-e, 1, 0), borderColor, Enum.Material.Neon)
		makePart(model, "BorderRight", Vector3.new(t, 1, PLOT_SIZE.Z - 2 * t), cf * CFrame.new(e, 1, 0), borderColor, Enum.Material.Neon)

		-- signpost near the front edge, readable from the plaza
		makePart(model, "PostPole", Vector3.new(1.5, 12, 1.5), cf * CFrame.new(0, 6.5, -(half - 4)), Color3.fromRGB(60, 60, 65), Enum.Material.Metal)
		local board = makePart(model, "PostSign", Vector3.new(14, 5, 1), cf * CFrame.new(0, 14, -(half - 4)), Color3.fromRGB(25, 25, 30), Enum.Material.SmoothPlastic)
		addSignText(board, Enum.NormalId.Front, "BASE " .. i, Color3.fromRGB(255, 255, 255))

		model:SetAttribute("PlotIndex", i)
		model.Parent = folder
	end
end

-- MeteorZones ---------------------------------------------------------------
-- Generated in a loop straight from MeteorConfig.Zones (one biome per entry, each further along -Z).
-- Decorations stand on side strips OUTSIDE the walking area (beyond the curbs).

local CURB_X = ZONE_WIDTH / 2 + 1 -- curb centre
local STRIP_WIDTH = 12
local DECOR_X_MIN = ZONE_WIDTH / 2 + 4
local DECOR_X_MAX = ZONE_WIDTH / 2 + 12
local DECOR_PER_SIDE = 8
local GROUND = 0.5 -- floor top

local BLOCK = Enum.PartType.Block

local function decorPart(parent: Instance, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, transparency: number?): Part
	local p = makePart(parent, "Decor", size, cf, color, material)
	p.Shape = shape
	p.Transparency = transparency or 0
	return p
end

-- Each style places ONE decoration standing at ground position `at` (Y = ground).
local decorStyles: { [string]: (Folder, Vector3, Random, MeteorConfig.Zone) -> () } = {}

decorStyles.Meadow = function(f, at, rng, zone)
	local pick = rng:NextInteger(1, 3)
	if pick == 1 then -- pebbles
		for _ = 1, 3 do
			local s = rng:NextNumber(0.8, 2)
			decorPart(f, BLOCK, Vector3.new(s * 1.3, s, s * 1.1), CFrame.new(at + Vector3.new(rng:NextNumber(-2, 2), s / 2, rng:NextNumber(-2, 2))) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Color3.fromRGB(135, 135, 138), Enum.Material.Slate)
		end
	elseif pick == 2 then -- bush
		local s = rng:NextNumber(3, 5)
		decorPart(f, Enum.PartType.Ball, Vector3.one * s, CFrame.new(at + Vector3.new(0, s / 2.2, 0)), Color3.fromRGB(55, 130, 55), Enum.Material.Grass)
		decorPart(f, Enum.PartType.Ball, Vector3.one * s * 0.65, CFrame.new(at + Vector3.new(s * 0.5, s * 0.3, s * 0.2)), Color3.fromRGB(70, 150, 65), Enum.Material.Grass)
		decorPart(f, Enum.PartType.Ball, Vector3.one * 0.7, CFrame.new(at + Vector3.new(-s * 0.2, s * 0.85, s * 0.3)), zone.AccentColor, Enum.Material.SmoothPlastic)
	else -- tree stump + leaves
		local h = rng:NextNumber(5, 8)
		decorPart(f, BLOCK, Vector3.new(1.4, h, 1.4), CFrame.new(at + Vector3.new(0, h / 2, 0)), Color3.fromRGB(110, 75, 45), Enum.Material.Wood)
		decorPart(f, Enum.PartType.Ball, Vector3.one * 5.5, CFrame.new(at + Vector3.new(0, h + 1.5, 0)), Color3.fromRGB(60, 140, 60), Enum.Material.Grass)
	end
end

decorStyles.Desert = function(f, at, rng, zone)
	if rng:NextInteger(1, 2) == 1 then -- cactus
		local h = rng:NextNumber(5, 9)
		local green = Color3.fromRGB(70, 140, 70)
		decorPart(f, BLOCK, Vector3.new(1.4, h, 1.4), CFrame.new(at + Vector3.new(0, h / 2, 0)), green, Enum.Material.Grass)
		decorPart(f, BLOCK, Vector3.new(2.2, 0.9, 0.9), CFrame.new(at + Vector3.new(1.6, h * 0.5, 0)), green, Enum.Material.Grass)
		decorPart(f, BLOCK, Vector3.new(0.9, 2.6, 0.9), CFrame.new(at + Vector3.new(2.5, h * 0.5 + 1.2, 0)), green, Enum.Material.Grass)
		decorPart(f, BLOCK, Vector3.new(2, 0.9, 0.9), CFrame.new(at + Vector3.new(-1.5, h * 0.35, 0)), green, Enum.Material.Grass)
		decorPart(f, BLOCK, Vector3.new(0.9, 2.2, 0.9), CFrame.new(at + Vector3.new(-2.4, h * 0.35 + 1, 0)), green, Enum.Material.Grass)
		decorPart(f, Enum.PartType.Ball, Vector3.one * 0.8, CFrame.new(at + Vector3.new(0, h + 0.3, 0)), zone.AccentColor, Enum.Material.SmoothPlastic)
	else -- sandstone rocks
		local s = rng:NextNumber(3, 6)
		decorPart(f, BLOCK, Vector3.new(s, s * 0.8, s * 0.9), CFrame.new(at + Vector3.new(0, s * 0.4, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Color3.fromRGB(190, 140, 90), Enum.Material.Sandstone)
		decorPart(f, BLOCK, Vector3.new(s * 0.6, s * 0.5, s * 0.6), CFrame.new(at + Vector3.new(s * 0.7, s * 0.25, s * 0.3)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0.1), Color3.fromRGB(165, 115, 75), Enum.Material.Sandstone)
	end
end

decorStyles.Frost = function(f, at, rng, zone)
	local h = rng:NextNumber(7, 15)
	local w = rng:NextNumber(1.6, 2.8)
	decorPart(f, BLOCK, Vector3.new(w, h, w), CFrame.new(at + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Color3.fromRGB(175, 225, 250), Enum.Material.Ice, 0.15)
	-- pointed tip (rotated block = diamond top)
	decorPart(f, BLOCK, Vector3.new(w * 0.7, w * 0.7, w * 0.7), CFrame.new(at + Vector3.new(0, h + w * 0.2, 0)) * CFrame.Angles(0.78, 0.78, 0), Color3.fromRGB(215, 245, 255), Enum.Material.Ice, 0.1)
	decorPart(f, Enum.PartType.Ball, Vector3.one * rng:NextNumber(2.5, 4), CFrame.new(at + Vector3.new(w * 1.5, 1, 0)), Color3.fromRGB(240, 248, 255), Enum.Material.Snow)
	if rng:NextInteger(1, 3) == 1 then
		decorPart(f, BLOCK, Vector3.new(0.3, h * 0.6, 0.3), CFrame.new(at + Vector3.new(-w, h * 0.3, 0)), zone.AccentColor, Enum.Material.Neon, 0.2)
	end
end

decorStyles.Volcano = function(f, at, rng, zone)
	local s = rng:NextNumber(3.5, 7)
	local rot = CFrame.Angles(0, rng:NextNumber(0, 3), 0)
	decorPart(f, BLOCK, Vector3.new(s, s * 1.3, s * 0.9), CFrame.new(at + Vector3.new(0, s * 0.65, 0)) * rot * CFrame.Angles(0.05, 0, 0.08), Color3.fromRGB(50, 42, 42), Enum.Material.Basalt)
	decorPart(f, BLOCK, Vector3.new(s * 0.55, s * 0.9, s * 0.55), CFrame.new(at + Vector3.new(s * 0.8, s * 0.45, s * 0.2)) * rot, Color3.fromRGB(35, 30, 30), Enum.Material.Slate)
	-- glowing lava crack on the front
	decorPart(f, BLOCK, Vector3.new(0.25, s * 0.9, 0.25), CFrame.new(at + Vector3.new(0, s * 0.65, 0)) * rot * CFrame.new(0, 0, s * 0.46) * CFrame.Angles(0, 0, 0.3), zone.AccentColor, Enum.Material.Neon)
	if rng:NextInteger(1, 2) == 1 then
		decorPart(f, Enum.PartType.Ball, Vector3.one * 1.1, CFrame.new(at + Vector3.new(-s * 0.6, 0.6, 0.5)), Color3.fromRGB(255, 190, 60), Enum.Material.Neon)
	end
end

decorStyles.Void = function(f, at, rng, zone)
	local base = decorPart(f, BLOCK, Vector3.new(3, 1, 3), CFrame.new(at + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Color3.fromRGB(15, 8, 28), Enum.Material.Slate)
	local cyan = rng:NextInteger(1, 3) == 1
	for k = 1, rng:NextInteger(3, 5) do
		local a = rng:NextNumber(0, math.pi * 2)
		local len = rng:NextNumber(4, 11)
		local dir = Vector3.new(math.cos(a) * 0.35, 1, math.sin(a) * 0.35).Unit
		local pos = at + Vector3.new(0, 1, 0) + dir * (len / 2)
		local color = if k % 2 == 0 and cyan then Color3.fromRGB(60, 240, 255) else zone.AccentColor
		decorPart(f, BLOCK, Vector3.new(1.1, 1.1, len), CFrame.lookAt(pos, pos + dir), color, Enum.Material.Neon, 0.1)
	end
	local light = Instance.new("PointLight")
	light.Color = zone.AccentColor
	light.Range = 14
	light.Brightness = 1.5
	light.Parent = base
end

local function buildZoneDecor(model: Model, zone: MeteorConfig.Zone, zCenter: number)
	local folder = Instance.new("Folder")
	folder.Name = "Decor"
	local style = decorStyles[zone.DecorStyle] or decorStyles.Meadow
	for _, side in { -1, 1 } do
		local rng = Random.new(zone.Index * 1000 + (if side < 0 then 1 else 2))
		for k = 1, DECOR_PER_SIDE do
			-- evenly spread along the zone with jitter, kept off the very ends
			local zOff = (k - 0.5) / DECOR_PER_SIDE * (ZONE_LENGTH - 8) - (ZONE_LENGTH - 8) / 2 + rng:NextNumber(-2, 2)
			local x = side * rng:NextNumber(DECOR_X_MIN, DECOR_X_MAX)
			style(folder, Vector3.new(x, GROUND, zCenter + zOff), rng, zone)
		end
	end
	folder.Parent = model
end

local function buildZone(parent: Instance, zone: MeteorConfig.Zone, i: number)
	local stride = ZONE_LENGTH + ZONE_GAP
	local zStart = ZONE_START_Z - (i - 1) * stride -- entrance edge (closest to spawn)
	local zCenter = zStart - ZONE_LENGTH / 2

	local model = Instance.new("Model")
	model.Name = "Zone_" .. i
	model:SetAttribute("Zone", i)
	model:SetAttribute("Biome", zone.Name)

	local floor = makePart(model, "Floor", Vector3.new(ZONE_WIDTH, 1, ZONE_LENGTH), CFrame.new(0, 0, zCenter), zone.FloorColor, zone.FloorMaterial)
	model.PrimaryPart = floor

	-- invisible area used by the meteor spawner
	local area = makePart(model, "SpawnArea", Vector3.new(ZONE_WIDTH - 10, 1, ZONE_LENGTH - 10), CFrame.new(0, 1, zCenter), zone.AccentColor, nil)
	area.Transparency = 1
	area.CanCollide = false
	area.CanQuery = false
	area.CanTouch = false

	-- link between the previous area (plaza / previous zone) and this floor, so there are no holes
	local linkLen = if i == 1 then 10 else ZONE_GAP
	makePart(model, "Link", Vector3.new(ZONE_WIDTH, 1, linkLen), CFrame.new(0, 0, zStart + linkLen / 2), zone.FloorColor, zone.FloorMaterial)

	-- glowing accent lines along the inner floor edges + entrance
	for _, side in { -1, 1 } do
		makePart(model, "EdgeGlow", Vector3.new(0.8, 0.2, ZONE_LENGTH), CFrame.new(side * (ZONE_WIDTH / 2 - 1), 0.55, zCenter), zone.AccentColor, zone.AccentMaterial)
	end
	makePart(model, "EntranceStrip", Vector3.new(ZONE_WIDTH, 0.2, 1), CFrame.new(0, 0.55, zStart - 0.5), zone.AccentColor, zone.AccentMaterial)

	-- curbs + decoration strips on both sides (outside the walking area)
	for _, side in { -1, 1 } do
		makePart(model, "Curb", Vector3.new(2, 3, ZONE_LENGTH + linkLen), CFrame.new(side * CURB_X, 1.5, zCenter + linkLen / 2), zone.CurbColor, zone.CurbMaterial)
		makePart(model, "SideStrip", Vector3.new(STRIP_WIDTH, 1, ZONE_LENGTH + linkLen), CFrame.new(side * (ZONE_WIDTH / 2 + 2 + STRIP_WIDTH / 2), 0, zCenter + linkLen / 2), zone.FloorColor:Lerp(zone.CurbColor, 0.3), zone.FloorMaterial)
	end
	buildZoneDecor(model, zone, zCenter)

	-- entrance gate with a short sign (zone name only)
	local gz = zStart - 1
	local half = ZONE_WIDTH / 2 - 4
	makePart(model, "GateLeft", Vector3.new(3, 16, 3), CFrame.new(-half, 8.5, gz), zone.GateColor, zone.CurbMaterial)
	makePart(model, "GateRight", Vector3.new(3, 16, 3), CFrame.new(half, 8.5, gz), zone.GateColor, zone.CurbMaterial)
	makePart(model, "GateBeam", Vector3.new(half * 2 + 3, 2, 3), CFrame.new(0, 17, gz), zone.GateColor, zone.CurbMaterial)
	makePart(model, "GateAccent", Vector3.new(half * 2 + 3, 0.5, 3.2), CFrame.new(0, 15.75, gz), zone.AccentColor, zone.AccentMaterial)
	local sign = makePart(model, "GateSign", Vector3.new(64, 7, 1), CFrame.new(0, 21.5, gz), Color3.fromRGB(18, 18, 24), Enum.Material.SmoothPlastic)
	addSignText(sign, Enum.NormalId.Back, zone.SignText, zone.AccentColor) -- readable from the spawn side (+Z)

	model.Parent = parent
end

local function buildZones()
	local old = workspace:FindFirstChild("MeteorZones")
	if old then
		old:Destroy() -- always rebuilt so the biome look matches MeteorConfig.Zones
	end
	local folder = Instance.new("Folder")
	folder.Name = "MeteorZones"
	for i, zone in MeteorConfig.Zones do
		buildZone(folder, zone, i)
	end
	folder.Parent = workspace
end

buildSpawnZone()
buildPlots()
buildZones()
workspace:SetAttribute("MapReady", true)
