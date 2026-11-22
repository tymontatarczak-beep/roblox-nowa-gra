--!strict
-- Meteor spawner: keeps MeteorsPerZone meteors alive in each Workspace/MeteorZones/Zone_N (tier N).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))

local MeteorSpawner = {}

local active: { [number]: { Model } } = {}
local container: Folder

-- Zone helpers ----------------------------------------------------------------

local function getZoneArea(zone: Instance): (CFrame, Vector3, number)
	local floor = zone:FindFirstChild("Floor")
	local area = zone:FindFirstChild("SpawnArea") or floor
	if not (area and area:IsA("BasePart")) then
		if zone:IsA("Model") then
			local cf, size = zone:GetBoundingBox()
			return cf, size, cf.Position.Y + size.Y / 2
		end
		area = zone
	end
	local part = area :: BasePart
	local ground = if floor and floor:IsA("BasePart") then floor.Position.Y + floor.Size.Y / 2 else part.Position.Y + part.Size.Y / 2
	return part.CFrame, part.Size, ground
end

-- Model building ----------------------------------------------------------------

local function newPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function buildTestModel(cfg: MeteorConfig.Meteor): Model
	local s = cfg.Scale
	local model = Instance.new("Model")
	model.Name = cfg.Name
	local rng = Random.new()

	local base = CFrame.new(0, 10, 0) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), rng:NextNumber(0, math.pi * 2), rng:NextNumber(-0.25, 0.25))
	local body = newPart(model, "Body", Vector3.new(4, 3.4, 4) * s, base, cfg.Color, cfg.Material)
	newPart(model, "Chunk", Vector3.new(3, 2.6, 3) * s, base * CFrame.new(1.3 * s, 0.7 * s, -0.8 * s) * CFrame.Angles(0.5, 0.7, 0.3), cfg.Color:Lerp(Color3.new(0, 0, 0), 0.15), cfg.Material)
	local accent = newPart(model, "Accent", Vector3.new(1.6, 1.2, 1.6) * s, base * CFrame.new(-0.9 * s, 1.5 * s, 0.7 * s) * CFrame.Angles(0.3, 0.9, 0.6), cfg.AccentColor, Enum.Material.Neon)
	newPart(model, "AccentSmall", Vector3.new(0.9, 0.9, 0.9) * s, base * CFrame.new(1.6 * s, -0.4 * s, 1.5 * s) * CFrame.Angles(0.8, 0.2, 0.5), cfg.AccentColor, Enum.Material.Neon)

	local light = Instance.new("PointLight")
	light.Color = cfg.AccentColor
	light.Range = 8 + 2 * s
	light.Brightness = 1.5
	light.Parent = accent

	model.PrimaryPart = body
	return model
end

local function createModel(cfg: MeteorConfig.Meteor): Model
	local templates = ReplicatedStorage:FindFirstChild("Templates")
	local meteors = templates and templates:FindFirstChild("Meteors")
	local template = meteors and meteors:FindFirstChild(cfg.Name)
	local model: Model
	if template and template:IsA("Model") then
		model = template:Clone()
		if not model.PrimaryPart then
			local biggest: BasePart? = nil
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and (not biggest or d.Size.Magnitude > biggest.Size.Magnitude) then
					biggest = d
				end
			end
			model.PrimaryPart = biggest
		end
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
	end
	if not (template and template:IsA("Model") and model.PrimaryPart) then
		model = buildTestModel(cfg)
	end
	return model
end

local function addBillboard(model: Model, cfg: MeteorConfig.Meteor)
	local body = model.PrimaryPart :: BasePart
	local _, extents = model:GetBoundingBox()

	local gui = Instance.new("BillboardGui")
	gui.Name = "MeteorGui"
	gui.Adornee = body
	gui.Size = UDim2.fromOffset(200, 62)
	gui.StudsOffsetWorldSpace = Vector3.new(0, extents.Y / 2 + 3, 0)
	gui.MaxDistance = 140
	gui.LightInfluence = 0
	gui.Parent = body

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.Size = UDim2.new(1, 0, 0, 30)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBlack
	nameLabel.TextScaled = true
	nameLabel.Text = cfg.Name
	nameLabel.TextColor3 = cfg.AccentColor
	nameLabel.TextStrokeTransparency = 0.2
	nameLabel.Parent = gui

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Position = UDim2.new(0, 0, 0, 34)
	bar.Size = UDim2.new(1, 0, 0, 24)
	bar.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
	bar.BorderSizePixel = 0
	bar.Parent = gui
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(0, 8)
	barCorner.Parent = bar
	local barStroke = Instance.new("UIStroke")
	barStroke.Color = Color3.new(0, 0, 0)
	barStroke.Thickness = 2
	barStroke.Parent = bar

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(80, 220, 90)
	fill.BorderSizePixel = 0
	fill.Parent = bar
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 8)
	fillCorner.Parent = fill

	local hpText = Instance.new("TextLabel")
	hpText.Name = "HPText"
	hpText.Size = UDim2.fromScale(1, 1)
	hpText.BackgroundTransparency = 1
	hpText.Font = Enum.Font.GothamBold
	hpText.TextSize = 16
	hpText.TextColor3 = Color3.new(1, 1, 1)
	hpText.TextStrokeTransparency = 0.3
	hpText.ZIndex = 2
	hpText.Text = ("%s / %s HP"):format(MeteorConfig.FormatNumber(cfg.MaxHP), MeteorConfig.FormatNumber(cfg.MaxHP))
	hpText.Parent = bar
end

local function updateBillboard(model: Model, hp: number, maxHp: number)
	local body = model.PrimaryPart
	local gui = body and body:FindFirstChild("MeteorGui")
	local bar = gui and gui:FindFirstChild("Bar")
	if not bar then
		return
	end
	local fill = bar:FindFirstChild("Fill") :: Frame?
	local text = bar:FindFirstChild("HPText") :: TextLabel?
	if fill then
		fill.Size = UDim2.fromScale(math.clamp(hp / maxHp, 0, 1), 1)
	end
	if text then
		text.Text = ("%s / %s HP"):format(MeteorConfig.FormatNumber(hp), MeteorConfig.FormatNumber(maxHp))
	end
end

-- Placement + falling ----------------------------------------------------------------

local function pickPosition(zone: Instance, tier: number): (Vector3, number)
	local cf, size, ground = getZoneArea(zone)
	local margin = 8 * (MeteorConfig.ByTier[tier] :: MeteorConfig.Meteor).Scale
	local halfX = math.max(size.X / 2 - margin, 0)
	local halfZ = math.max(size.Z / 2 - margin, 0)
	local minDist = 12 + 4 * (MeteorConfig.ByTier[tier] :: MeteorConfig.Meteor).Scale

	local best = cf.Position
	for _ = 1, 25 do
		local candidate = cf:PointToWorldSpace(Vector3.new(math.random() * 2 * halfX - halfX, 0, math.random() * 2 * halfZ - halfZ))
		best = candidate
		local ok = true
		for _, other in active[tier] do
			local op = other:GetPivot().Position
			if Vector3.new(op.X - candidate.X, 0, op.Z - candidate.Z).Magnitude < minDist then
				ok = false
				break
			end
		end
		if ok then
			break
		end
	end
	return best, ground
end

local function impactEffect(position: Vector3, color: Color3, scale: number)
	local ring = Instance.new("Part")
	ring.Name = "ImpactRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.3
	ring.Size = Vector3.new(0.3, 2, 2)
	ring.CFrame = CFrame.new(position + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	local d = 14 * scale
	TweenService:Create(ring, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.3, d, d),
		Transparency = 1,
	}):Play()
	task.delay(0.6, function()
		ring:Destroy()
	end)
end

local function setHidden(model: Model, hidden: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanQuery = not hidden
		end
	end
end

local spawnMeteor: (number) -> ()

local function scheduleRefill(tier: number)
	task.delay(MeteorConfig.RespawnDelay, function()
		spawnMeteor(tier)
	end)
end

spawnMeteor = function(tier: number)
	local cfg = MeteorConfig.ByTier[tier]
	local zones = workspace:FindFirstChild("MeteorZones")
	local zone = zones and zones:FindFirstChild(cfg.ZoneName)
	if not zone then
		task.delay(2, spawnMeteor, tier) -- zone not ready yet (map still loading)
		return
	end
	if #active[tier] >= MeteorConfig.MeteorsPerZone then
		return
	end

	local position, ground = pickPosition(zone, tier)
	local model = createModel(cfg)
	model:PivotTo(CFrame.new(position.X, ground + 20, position.Z) * model:GetPivot().Rotation)
	local bbCf, bbSize = model:GetBoundingBox()
	local landed = model:GetPivot() + Vector3.new(0, ground - (bbCf.Position.Y - bbSize.Y / 2), 0)
	model:PivotTo(landed)

	model:SetAttribute("Tier", tier)
	model:SetAttribute("MaxHP", cfg.MaxHP)
	model:SetAttribute("HP", cfg.MaxHP)
	model:SetAttribute("Landed", false)
	addBillboard(model, cfg)
	CollectionService:AddTag(model, MeteorConfig.Tag)
	table.insert(active[tier], model)

	-- falling from the sky
	local startCf = landed + Vector3.new(0, MeteorConfig.FallHeight, 0)
	model:PivotTo(startCf)
	model.Parent = container

	local trail = Instance.new("ParticleEmitter")
	trail.Color = ColorSequence.new(cfg.AccentColor)
	trail.LightEmission = 1
	trail.Rate = 60
	trail.Lifetime = NumberRange.new(0.4, 0.7)
	trail.Speed = NumberRange.new(2, 6)
	trail.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5 * cfg.Scale), NumberSequenceKeypoint.new(1, 0) })
	trail.Parent = model.PrimaryPart

	task.spawn(function()
		local t0 = os.clock()
		while model.Parent do
			local a = math.min((os.clock() - t0) / MeteorConfig.FallTime, 1)
			model:PivotTo(startCf:Lerp(landed, a * a))
			if a >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		if not model.Parent then
			return
		end
		trail:Destroy()
		model:SetAttribute("Landed", true)
		impactEffect(landed.Position, cfg.AccentColor, cfg.Scale)
	end)
end

-- Public API ----------------------------------------------------------------

-- Applies damage to a meteor. Returns true if this hit destroyed it.
function MeteorSpawner.Damage(model: Model, amount: number): boolean
	local hp = model:GetAttribute("HP")
	local tier = model:GetAttribute("Tier")
	if type(hp) ~= "number" or type(tier) ~= "number" or hp <= 0 then
		return false
	end
	local maxHp = model:GetAttribute("MaxHP") :: number
	hp = math.max(hp - amount, 0)
	model:SetAttribute("HP", hp)
	updateBillboard(model, hp, maxHp)
	if hp > 0 then
		return false
	end

	local list = active[tier]
	local idx = table.find(list, model)
	if idx then
		table.remove(list, idx)
	end
	CollectionService:RemoveTag(model, MeteorConfig.Tag)
	setHidden(model, true)

	local body = model.PrimaryPart
	local gui = body and body:FindFirstChild("MeteorGui")
	if gui then
		gui:Destroy()
	end
	local cfg = MeteorConfig.ByTier[tier]
	if body then
		local burst = Instance.new("ParticleEmitter")
		burst.Color = ColorSequence.new(cfg.AccentColor)
		burst.LightEmission = 1
		burst.Rate = 0
		burst.Lifetime = NumberRange.new(0.4, 0.8)
		burst.Speed = NumberRange.new(12, 24)
		burst.SpreadAngle = Vector2.new(180, 180)
		burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2 * cfg.Scale), NumberSequenceKeypoint.new(1, 0) })
		burst.Parent = body
		burst:Emit(25)
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			TweenService:Create(d, TweenInfo.new(0.2), { Transparency = 1 }):Play()
		end
	end
	task.delay(0.9, function()
		model:Destroy()
	end)
	scheduleRefill(tier)
	return true
end

function MeteorSpawner.Init()
	container = workspace:FindFirstChild("ActiveMeteors") :: Folder
	if not container then
		container = Instance.new("Folder")
		container.Name = "ActiveMeteors"
		container.Parent = workspace
	end

	for _, cfg in MeteorConfig.List do
		active[cfg.Tier] = {}
	end
	for _, cfg in MeteorConfig.List do
		task.spawn(function()
			for _ = 1, MeteorConfig.MeteorsPerZone do
				spawnMeteor(cfg.Tier)
				task.wait(0.3)
			end
		end)
	end
end

return MeteorSpawner
