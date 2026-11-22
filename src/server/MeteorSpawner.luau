--!strict
-- Meteor spawner: a wave of 9-12 meteors per biome is spawned ONLY at the start of each day (see DayCycle).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))
local MeteorVisuals = require(script.Parent.MeteorVisuals)

local EDGE_MARGIN = 7 -- studs kept free from the edge of the spawn area
local OBSTACLE_PADDING = 7 -- extra clearance around field decorations

type Obstacle = { pos: Vector3, radius: number }

local MeteorSpawner = {}

local rng = Random.new()
local container: Folder

local function waitForMap(): ()
	while workspace:GetAttribute("MapReady") ~= true do
		task.wait(0.25)
	end
end

local function addHealthbar(model: Model, body: BasePart)
	local bbCf, bbSize = model:GetBoundingBox()
	local top = (bbCf.Position.Y + bbSize.Y / 2) - body.Position.Y

	local gui = Instance.new("BillboardGui")
	gui.Name = "Healthbar"
	gui.Adornee = body
	gui.Size = UDim2.fromOffset(96, 10)
	gui.StudsOffsetWorldSpace = Vector3.new(0, top + 0.9, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 150
	gui.Parent = body

	local back = Instance.new("Frame") -- bar only: no text, no name, no numbers
	back.Name = "Bar"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	back.BorderSizePixel = 0
	back.Parent = gui
	local backCorner = Instance.new("UICorner")
	backCorner.CornerRadius = UDim.new(0, 5)
	backCorner.Parent = back
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(0, 0, 0)
	stroke.Parent = back

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(80, 220, 90)
	fill.BorderSizePixel = 0
	fill.Parent = back
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 5)
	fillCorner.Parent = fill
end

local function updateHealthbar(model: Model, ratio: number)
	local body = model.PrimaryPart
	local fill = if body then body:FindFirstChild("Fill", true) else nil
	if fill and fill:IsA("Frame") then
		fill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
		fill.BackgroundColor3 = Color3.fromRGB(230, 60, 60):Lerp(Color3.fromRGB(80, 220, 90), math.clamp(ratio, 0, 1))
	end
end

local function addPrompt(body: BasePart)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MinePrompt"
	prompt.ActionText = "Mine"
	prompt.ObjectText = ""
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = MeteorConfig.PromptRange
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
end

local function getObstacles(zoneModel: Instance): { Obstacle }
	local list: { Obstacle } = {}
	local folder = zoneModel:FindFirstChild("Obstacles")
	if not folder then
		return list
	end
	for _, child in folder:GetChildren() do
		if child:IsA("Vector3Value") then
			local v = child.Value
			table.insert(list, {
				pos = Vector3.new(v.X, 0, v.Z),
				radius = v.Y,
			})
		end
	end
	return list
end

local function isClearOfObstacles(pos: Vector3, obstacles: { Obstacle }): boolean
	local flat = Vector3.new(pos.X, 0, pos.Z)
	for _, obs in obstacles do
		if (flat - obs.pos).Magnitude < obs.radius + OBSTACLE_PADDING then
			return false
		end
	end
	return true
end

local function pickPosition(area: BasePart, taken: { Vector3 }, obstacles: { Obstacle }): Vector3
	local half = area.Size / 2
	local spacing = MeteorConfig.MinSpacing
	local best = area.Position
	local hasBest = false
	for attempt = 1, 80 do
		if attempt % 20 == 0 then
			spacing *= 0.8 -- area crowded: relax meteor-to-meteor spacing, never obstacle clearance
		end
		local x = rng:NextNumber(-half.X + EDGE_MARGIN, half.X - EDGE_MARGIN)
		local z = rng:NextNumber(-half.Z + EDGE_MARGIN, half.Z - EDGE_MARGIN)
		local pos = area.CFrame:PointToWorldSpace(Vector3.new(x, 0, z))
		if not isClearOfObstacles(pos, obstacles) then
			continue
		end
		if not hasBest then
			best = pos
			hasBest = true
		end
		local ok = true
		for _, other in taken do
			if (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(other.X, 0, other.Z)).Magnitude < spacing then
				ok = false
				break
			end
		end
		if ok then
			return pos
		end
		best = pos
	end
	return best
end

local function spawnMeteor(zoneIdx: number, area: BasePart, groundY: number, taken: { Vector3 }, obstacles: { Obstacle })
	local cfg = MeteorConfig.RandomType(zoneIdx, rng)
	local size = MeteorConfig.RandomSize(rng)
	local model = MeteorVisuals.Build(zoneIdx, cfg.Id, size, true)
	if not model or not model.PrimaryPart then
		return
	end
	local body = model.PrimaryPart

	local pos = pickPosition(area, taken, obstacles)
	table.insert(taken, pos)
	model:PivotTo(CFrame.new(pos.X, groundY + 10, pos.Z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	local bbCf, bbSize = model:GetBoundingBox()
	model:PivotTo(model:GetPivot() + Vector3.new(0, groundY - (bbCf.Position.Y - bbSize.Y / 2), 0))

	local maxHp = math.max(1, math.ceil(cfg.BaseHP * size))
	model:SetAttribute("Zone", zoneIdx)
	model:SetAttribute("MeteorId", cfg.Id)
	model:SetAttribute("SizeMultiplier", size)
	model:SetAttribute("MaxHP", maxHp)
	model:SetAttribute("HP", maxHp)

	addHealthbar(model, body)
	addPrompt(body)
	model.Parent = container
	CollectionService:AddTag(model, MeteorConfig.Tag)
end

-- Spawns a full wave (9-12 meteors in every biome). Call only at the start of a day.
function MeteorSpawner.SpawnWave()
	waitForMap()
	local zones = workspace:WaitForChild("MeteorZones")
	for _, zoneCfg in MeteorConfig.Zones do
		local zoneModel = zones:FindFirstChild("Zone_" .. zoneCfg.Index)
		local area = zoneModel and zoneModel:FindFirstChild("SpawnArea")
		local floor = zoneModel and zoneModel:FindFirstChild("Floor")
		if zoneModel and area and floor and area:IsA("BasePart") and floor:IsA("BasePart") then
			local groundY = floor.Position.Y + floor.Size.Y / 2
			local obstacles = getObstacles(zoneModel)
			local taken: { Vector3 } = {}
			for _ = 1, rng:NextInteger(MeteorConfig.MeteorsPerZoneMin, MeteorConfig.MeteorsPerZoneMax) do
				spawnMeteor(zoneCfg.Index, area, groundY, taken, obstacles)
			end
		end
	end
end

-- Removes every meteor still on the field.
function MeteorSpawner.ClearAll()
	for _, child in container:GetChildren() do
		child:Destroy()
	end
end

-- Applies damage. Returns true if this hit destroyed the meteor.
function MeteorSpawner.Damage(model: Model, amount: number): boolean
	local hp = model:GetAttribute("HP")
	local maxHp = model:GetAttribute("MaxHP")
	if type(hp) ~= "number" or type(maxHp) ~= "number" or hp <= 0 then
		return false
	end
	hp = math.max(hp - amount, 0)
	model:SetAttribute("HP", hp)
	updateHealthbar(model, hp / maxHp)
	if hp > 0 then
		return false
	end

	CollectionService:RemoveTag(model, MeteorConfig.Tag)
	local body = model.PrimaryPart
	if body then
		local prompt = body:FindFirstChild("MinePrompt")
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.Enabled = false
		end
		local gui = body:FindFirstChild("Healthbar")
		if gui then
			gui:Destroy()
		end
		local zone, id = model:GetAttribute("Zone"), model:GetAttribute("MeteorId")
		local cfg = if type(zone) == "number" and type(id) == "number" then MeteorConfig.Get(zone, id) else nil
		if cfg then
			local burst = Instance.new("ParticleEmitter")
			burst.Color = ColorSequence.new(cfg.AccentColor)
			burst.LightEmission = 1
			burst.Rate = 0
			burst.Lifetime = NumberRange.new(0.4, 0.8)
			burst.Speed = NumberRange.new(12, 24)
			burst.SpreadAngle = Vector2.new(180, 180)
			burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
			burst.Parent = body
			burst:Emit(25)
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			TweenService:Create(d, TweenInfo.new(0.2), { Transparency = 1 }):Play()
		end
	end
	task.delay(0.9, function()
		model:Destroy()
	end)
	return true
end

function MeteorSpawner.Init()
	local existing = workspace:FindFirstChild("ActiveMeteors")
	if existing then
		existing:Destroy()
	end
	container = Instance.new("Folder")
	container.Name = "ActiveMeteors"
	container.Parent = workspace
end

return MeteorSpawner
