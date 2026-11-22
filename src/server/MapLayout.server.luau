--!strict
-- Map skeleton (greybox): SpawnZone, PlotSpawns (semicircle of 6 big bases), MeteorZones (5 big zones along -Z).
-- Every folder / object is generated only if it does not exist yet in Workspace. Ground level is Y = 0 (floor top = 0.5).

local CENTER = Vector3.new(0, 0, 0)

-- Plots
local PLOT_COUNT = 6
local PLOT_SIZE = Vector3.new(46, 1, 46)
local PLOT_RADIUS = 135
local PLOT_ANGLE_MAX = 75 -- degrees from +Z axis, -75..+75

-- Meteor zones
local ZONE_COUNT = 5
local ZONE_WIDTH = 110
local ZONE_LENGTH = 65
local ZONE_GAP = 6
local ZONE_START_Z = -45

local ZONES = {
	{ Name = "Zone_1", Sign = "ZONE 1 - STONE METEORS", Floor = Color3.fromRGB(70, 70, 74), Material = Enum.Material.Slate, Accent = Color3.fromRGB(120, 120, 125), Neon = false },
	{ Name = "Zone_2", Sign = "ZONE 2 - IRON METEORS", Floor = Color3.fromRGB(130, 138, 148), Material = Enum.Material.Metal, Accent = Color3.fromRGB(190, 200, 215), Neon = false },
	{ Name = "Zone_3", Sign = "ZONE 3 - CRYSTAL METEORS", Floor = Color3.fromRGB(25, 30, 45), Material = Enum.Material.Slate, Accent = Color3.fromRGB(110, 210, 255), Neon = true },
	{ Name = "Zone_4", Sign = "ZONE 4 - MAGMA METEORS", Floor = Color3.fromRGB(35, 22, 20), Material = Enum.Material.Basalt, Accent = Color3.fromRGB(255, 120, 20), Neon = true },
	{ Name = "Zone_5", Sign = "ZONE 5 - COSMIC METEORS", Floor = Color3.fromRGB(40, 15, 80), Material = Enum.Material.Slate, Accent = Color3.fromRGB(190, 90, 255), Neon = true },
}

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

local function buildZones()
	local folder = newFolder("MeteorZones", workspace)
	if not folder then
		return
	end

	local stride = ZONE_LENGTH + ZONE_GAP
	local totalEnd = ZONE_START_Z - (ZONE_COUNT - 1) * stride - ZONE_LENGTH
	local curbColor = Color3.fromRGB(60, 60, 65)

	for i = 1, ZONE_COUNT do
		local cfg = ZONES[i]
		local zStart = ZONE_START_Z - (i - 1) * stride -- entrance edge (closest to spawn)
		local zCenter = zStart - ZONE_LENGTH / 2

		local model = Instance.new("Model")
		model.Name = cfg.Name
		model:SetAttribute("Tier", i)

		local floor = makePart(model, "Floor", Vector3.new(ZONE_WIDTH, 1, ZONE_LENGTH), CFrame.new(0, 0, zCenter), cfg.Floor, cfg.Material)
		floor:SetAttribute("Tier", i)
		model.PrimaryPart = floor

		local area = makePart(model, "SpawnArea", Vector3.new(ZONE_WIDTH - 10, 1, ZONE_LENGTH - 10), CFrame.new(0, 1, zCenter), cfg.Accent, nil)
		area.Transparency = 1
		area.CanCollide = false
		area.CanQuery = false
		area.CanTouch = false
		area:SetAttribute("Tier", i)

		-- entrance gate
		local accentMat = if cfg.Neon then Enum.Material.Neon else Enum.Material.Metal
		local gz = zStart - 1
		local half = ZONE_WIDTH / 2 - 4
		makePart(model, "GateLeft", Vector3.new(3, 16, 3), CFrame.new(-half, 8.5, gz), curbColor, Enum.Material.Concrete)
		makePart(model, "GateRight", Vector3.new(3, 16, 3), CFrame.new(half, 8.5, gz), curbColor, Enum.Material.Concrete)
		makePart(model, "GateBeam", Vector3.new(half * 2 + 3, 2, 3), CFrame.new(0, 17, gz), curbColor, Enum.Material.Concrete)
		makePart(model, "GateAccent", Vector3.new(half * 2 + 3, 0.5, 3.2), CFrame.new(0, 15.75, gz), cfg.Accent, accentMat)
		local sign = makePart(model, "GateSign", Vector3.new(64, 7, 1), CFrame.new(0, 21.5, gz), Color3.fromRGB(20, 20, 25), Enum.Material.SmoothPlastic)
		-- readable from the spawn side (+Z) => Back face
		addSignText(sign, Enum.NormalId.Back, cfg.Sign, cfg.Accent)

		-- glowing edge strip along the zone entrance
		makePart(model, "EntranceStrip", Vector3.new(ZONE_WIDTH, 0.2, 1), CFrame.new(0, 0.55, zStart - 0.5), cfg.Accent, accentMat)

		model.Parent = folder
	end

	-- low curbs along both sides of the whole avenue
	local length = ZONE_START_Z - totalEnd
	local curbZ = (ZONE_START_Z + totalEnd) / 2
	local curbX = ZONE_WIDTH / 2 + 1
	for _, side in { -1, 1 } do
		makePart(folder, if side < 0 then "CurbLeft" else "CurbRight", Vector3.new(2, 2, length), CFrame.new(side * curbX, 1, curbZ), curbColor, Enum.Material.Concrete)
		makePart(folder, if side < 0 then "RailLeft" else "RailRight", Vector3.new(0.5, 0.5, length), CFrame.new(side * curbX, 2.25, curbZ), Color3.fromRGB(200, 200, 205), Enum.Material.Metal)
	end
end

buildSpawnZone()
buildPlots()
buildZones()
