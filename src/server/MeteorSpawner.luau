--!strict
-- Meteor spawner: a wave of 9-12 meteors per biome is spawned ONLY at the start of each day (see DayCycle).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))
local MeteorVisuals = require(script.Parent.MeteorVisuals)
local Remotes = require(script.Parent.Remotes)

local EDGE_MARGIN = 7 -- studs kept free from the edge of the spawn area
local OBSTACLE_PADDING = 7 -- extra clearance around field decorations
local DROP_START_HEIGHT = 110 -- studs above ground when falling during Meteor Shower
local DROP_FALL_TIME_MIN = 0.65
local DROP_FALL_TIME_MAX = 0.9

type Obstacle = { pos: Vector3, radius: number }
type PlannedMeteor = {
	zoneIdx: number,
	pos: Vector3,
	groundY: number,
}

local MeteorSpawner = {}

local rng = Random.new()
local container: Folder
local waveToken = 0

local function waitForMap(): ()
	while workspace:GetAttribute("MapReady") ~= true do
		task.wait(0.25)
	end
end

local CHUNK_BREAK_THRESHOLDS = { 0.80, 0.60, 0.40, 0.20 }

local function addHealthbar(model: Model, body: BasePart, rarityColor: Color3, weightKg: number, visualScale: number)
	local bbCf, bbSize = model:GetBoundingBox()
	local top = (bbCf.Position.Y + bbSize.Y / 2) - body.Position.Y

	local gui = Instance.new("BillboardGui")
	gui.Name = "Healthbar"
	gui.Adornee = body
	gui.Size = UDim2.fromOffset(128, 32)
	gui.StudsOffsetWorldSpace = Vector3.new(0, top + 1.0, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 42 + math.max(0, visualScale - 1) * 8
	gui.Parent = body

	local weightLabel = Instance.new("TextLabel")
	weightLabel.Name = "WeightLabel"
	weightLabel.AnchorPoint = Vector2.new(0.5, 0)
	weightLabel.Position = UDim2.new(0.5, 0, 0, 0)
	weightLabel.Size = UDim2.new(1, 0, 0, 18)
	weightLabel.BackgroundTransparency = 1
	weightLabel.BorderSizePixel = 0
	weightLabel.Font = Enum.Font.FredokaOne
	weightLabel.Text = ZoneConfig.FormatWeightKg(weightKg)
	weightLabel.TextScaled = true
	weightLabel.TextColor3 = Color3.fromRGB(255, 232, 118)
	weightLabel.ZIndex = 2
	weightLabel.Parent = gui

	local weightStroke = Instance.new("UIStroke")
	weightStroke.Color = Color3.fromRGB(10, 12, 18)
	weightStroke.Thickness = 2.4
	weightStroke.LineJoinMode = Enum.LineJoinMode.Round
	weightStroke.Parent = weightLabel

	local back = Instance.new("Frame")
	back.Name = "Bar"
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.new(0.5, 0, 1, 0)
	back.Size = UDim2.fromOffset(96, 10)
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
	fill.BackgroundColor3 = rarityColor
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
	end
end

local function ejectShellChunk(chunk: Model, isFinalBreak: boolean)
	if chunk:GetAttribute("Broken") == true then
		return
	end
	if isFinalBreak then
		chunk:SetAttribute("FinalBreak", true)
	end
	-- Client detects Broken=true, clones the chunk for silky 60 FPS arc+spin+shrink debris, and hides the original locally.
	chunk:SetAttribute("Broken", true)

	for _, desc in chunk:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end

	task.delay(0.65, function()
		if chunk.Parent then
			chunk:Destroy()
		end
	end)
end

local function breakShellChunksForRatio(model: Model, ratio: number)
	local shellFolder = model:FindFirstChild("ShellChunks")
	if not shellFolder then
		return
	end

	local targetBroken = 0
	for _, threshold in CHUNK_BREAK_THRESHOLDS do
		if ratio <= threshold then
			targetBroken += 1
		end
	end

	local alreadyBroken = model:GetAttribute("BrokenChunks")
	local brokenCount = if type(alreadyBroken) == "number" then alreadyBroken else 0
	if targetBroken <= brokenCount then
		return
	end

	local intact: { Model } = {}
	for _, child in shellFolder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Broken") ~= true then
			table.insert(intact, child)
		end
	end

	local toBreak = math.min(targetBroken - brokenCount, #intact)
	for _ = 1, toBreak do
		if #intact == 0 then
			break
		end
		local pickIdx = rng:NextInteger(1, #intact)
		local chosen = table.remove(intact, pickIdx)
		if chosen then
			ejectShellChunk(chosen, false)
			brokenCount += 1
		end
	end

	model:SetAttribute("BrokenChunks", brokenCount)
end

local function addPrompt(body: BasePart, visualScale: number)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MinePrompt"
	prompt.ActionText = "Mine"
	prompt.ObjectText = ""
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.ClickablePrompt = true
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = MeteorConfig.PromptRange + math.max(0, visualScale - 1) * 3.0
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
	local marginX = math.min(EDGE_MARGIN, math.max(2, half.X - 2))
	local marginZ = math.min(EDGE_MARGIN + 1.5, math.max(2, half.Z - 2)) -- extra Z margin keeps Zone 2 meteors away from Zone 1 border
	local spacing = MeteorConfig.MinSpacing
	local best = area.Position
	local hasBest = false
	for attempt = 1, 96 do
		if attempt % 24 == 0 then
			spacing *= 0.82 -- area crowded: relax meteor-to-meteor spacing, never obstacle clearance
		end
		local x = rng:NextNumber(-half.X + marginX, half.X - marginX)
		local z = rng:NextNumber(-half.Z + marginZ, half.Z - marginZ)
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

local METEOR_RANDOM_SCALE_MIN = 0.75
local METEOR_RANDOM_SCALE_MAX = 1.45

local function buildMeteorAt(zoneIdx: number, pos: Vector3, groundY: number): (Model?, BasePart?, CFrame, MeteorConfig.Meteor?, number)
	local cfg = MeteorConfig.RandomType(zoneIdx, rng)
	local sizeLevel = ZoneConfig.RollMeteorSize()
	local visualScale = MeteorConfig.GetVisualScale(sizeLevel)
	local model = MeteorVisuals.Build(zoneIdx, cfg.Id, visualScale, true)
	if not model or not model.PrimaryPart then
		return nil, nil, CFrame.new(), nil, visualScale
	end
	local body = model.PrimaryPart

	-- Per-spawn random meteor scale (0.75x .. 1.45x) with exact ground seating after ScaleTo
	local randomScale = math.floor(rng:NextNumber(METEOR_RANDOM_SCALE_MIN, METEOR_RANDOM_SCALE_MAX) * 100 + 0.5) / 100
	model:ScaleTo(randomScale)
	local effectiveScale = visualScale * randomScale

	model:PivotTo(CFrame.new(pos.X, groundY + 10, pos.Z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	local bbCf, bbSize = model:GetBoundingBox()
	local targetCf = model:GetPivot() + Vector3.new(0, groundY - (bbCf.Position.Y - bbSize.Y / 2), 0)
	model:PivotTo(targetCf)

	-- Meteors on every map always have base Size in 1..10,000 (ZoneWeightMult applies ONLY on Orb -> Gobbler hatch).
	local baseSize = ZoneConfig.ClampSize(sizeLevel)
	local maxHp = MeteorConfig.CalculateHP(zoneIdx, cfg.Rarity, baseSize)
	model:SetAttribute("Zone", zoneIdx)
	model:SetAttribute("MeteorId", cfg.Id)
	model:SetAttribute("Rarity", cfg.Rarity)
	model:SetAttribute("SizeLevel", baseSize)
	model:SetAttribute("WeightKg", baseSize)
	model:SetAttribute("SizeMultiplier", effectiveScale)
	model:SetAttribute("RandomScale", randomScale)
	model:SetAttribute("MaxHP", maxHp)
	model:SetAttribute("HP", maxHp)
	model:SetAttribute("BrokenChunks", 0)
	model:SetAttribute("GroundY", groundY)

	return model, body, targetCf, cfg, effectiveScale
end

local function activateMeteor(model: Model, body: BasePart, cfg: MeteorConfig.Meteor)
	body.CanCollide = true
	local rawWeight = model:GetAttribute("WeightKg")
	local weightKg = if type(rawWeight) == "number" then rawWeight else 1
	local rawScale = model:GetAttribute("SizeMultiplier")
	local visualScale = if type(rawScale) == "number" then rawScale else 1
	addHealthbar(model, body, MeteorConfig.GetRarityColor(cfg.Rarity), weightKg, visualScale)
	addPrompt(body, visualScale)
	CollectionService:AddTag(model, MeteorConfig.Tag)

	-- Global server-wide announcement whenever a Secret spawns in Volcano (Zone 4) or an Eternal spawns in Cosmic (Zone 5)
	local zoneIdx = model:GetAttribute("Zone")
	if zoneIdx == 4 and cfg.Rarity == "Secret" then
		local displayName = GooberConfig.GetDisplayName(4, cfg.Id, cfg.VisualKey or cfg.GooberName)
		Remotes.Get("SecretSpawned"):FireAllClients(displayName, "Volcano")
	elseif zoneIdx == 5 and cfg.Rarity == "Eternal" then
		local displayName = GooberConfig.GetDisplayName(5, cfg.Id, cfg.VisualKey or cfg.GooberName)
		Remotes.Get("EternalSpawned"):FireAllClients(displayName, "Cosmic")
	end
end

local function attachFallTrail(body: BasePart, accentColor: Color3, size: number): () -> ()
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 1.3 * size, 0)
	a0.Parent = body

	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -1.3 * size, 0)
	a1.Parent = body

	local trail = Instance.new("Trail")
	trail.Name = "MeteorFallTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.45
	trail.MinLength = 0.1
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 170)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 130, 35)),
		ColorSequenceKeypoint.new(1, accentColor),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(1, 0),
	})
	trail.Parent = body

	local fire = Instance.new("ParticleEmitter")
	fire.Name = "MeteorFallFire"
	fire.LightEmission = 1
	fire.Rate = 55
	fire.Lifetime = NumberRange.new(0.25, 0.45)
	fire.Speed = NumberRange.new(4, 10)
	fire.SpreadAngle = Vector2.new(35, 35)
	fire.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 140)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 115, 30)),
		ColorSequenceKeypoint.new(1, accentColor),
	})
	fire.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.4 * size),
		NumberSequenceKeypoint.new(1, 0),
	})
	fire.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	fire.Parent = body

	return function()
		trail.Enabled = false
		fire.Enabled = false
		task.delay(0.6, function()
			if trail.Parent then
				trail:Destroy()
			end
			if fire.Parent then
				fire:Destroy()
			end
			if a0.Parent then
				a0:Destroy()
			end
			if a1.Parent then
				a1:Destroy()
			end
		end)
	end
end

local function playImpactEffect(pos: Vector3, groundY: number, accentColor: Color3, size: number)
	-- Expanding neon shockwave ring on the ground
	local ring = Instance.new("Part")
	ring.Name = "ImpactRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 175, 65):Lerp(accentColor, 0.35)
	ring.Transparency = 0.15
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	local startDiam = math.max(2.2, 2.4 * size)
	local endDiam = math.max(11, 13 * size)
	ring.Size = Vector3.new(0.32, startDiam, startDiam)
	ring.CFrame = CFrame.new(pos.X, groundY + 0.22, pos.Z) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Parent = workspace

	local ringTween = TweenService:Create(
		ring,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(0.12, endDiam, endDiam),
			Transparency = 1,
		}
	)
	ringTween:Play()

	-- Particle burst at impact point
	local fxAnchor = Instance.new("Part")
	fxAnchor.Name = "ImpactBurst"
	fxAnchor.Size = Vector3.new(1, 1, 1)
	fxAnchor.CFrame = CFrame.new(pos.X, groundY + 0.6, pos.Z)
	fxAnchor.Transparency = 1
	fxAnchor.Anchored = true
	fxAnchor.CanCollide = false
	fxAnchor.CanQuery = false
	fxAnchor.CanTouch = false
	fxAnchor.Parent = workspace

	local burst = Instance.new("ParticleEmitter")
	burst.LightEmission = 1
	burst.Rate = 0
	burst.Lifetime = NumberRange.new(0.35, 0.7)
	burst.Speed = NumberRange.new(16, 30)
	burst.SpreadAngle = Vector2.new(80, 80)
	burst.Acceleration = Vector3.new(0, -35, 0)
	burst.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 150)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 120, 35)),
		ColorSequenceKeypoint.new(1, accentColor),
	})
	burst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.35 * size),
		NumberSequenceKeypoint.new(1, 0),
	})
	burst.Parent = fxAnchor
	burst:Emit(22)

	task.delay(0.5, function()
		if ring.Parent then
			ring:Destroy()
		end
	end)
	task.delay(0.95, function()
		if fxAnchor.Parent then
			fxAnchor:Destroy()
		end
	end)
end

local function spawnMeteor(zoneIdx: number, area: BasePart, groundY: number, taken: { Vector3 }, obstacles: { Obstacle })
	local pos = pickPosition(area, taken, obstacles)
	table.insert(taken, pos)
	local model, body, _, cfg = buildMeteorAt(zoneIdx, pos, groundY)
	if not (model and body and cfg) then
		return
	end
	model.Parent = container
	activateMeteor(model, body, cfg)
end

local function dropMeteorFromSky(plan: PlannedMeteor, token: number, onImpact: ((Vector3) -> ())?)
	if token ~= waveToken then
		return
	end
	local model, body, targetCf, cfg, size = buildMeteorAt(plan.zoneIdx, plan.pos, plan.groundY)
	if not (model and body and cfg) then
		return
	end

	body.CanCollide = false
	local skyOffset = Vector3.new(rng:NextNumber(-16, 16), DROP_START_HEIGHT, rng:NextNumber(-16, 16))
	local startCf = CFrame.new(targetCf.Position + skyOffset) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), rng:NextNumber(0, 3))
	model:PivotTo(startCf)
	model.Parent = container

	local cleanupTrail = attachFallTrail(body, cfg.AccentColor, size)

	local cfValue = Instance.new("CFrameValue")
	cfValue.Value = startCf
	local conn = cfValue.Changed:Connect(function(newCf: CFrame)
		if model.Parent then
			model:PivotTo(newCf)
		end
	end)

	local fallTime = rng:NextNumber(DROP_FALL_TIME_MIN, DROP_FALL_TIME_MAX)
	local tween = TweenService:Create(cfValue, TweenInfo.new(fallTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Value = targetCf,
	})
	tween.Completed:Once(function()
		conn:Disconnect()
		cfValue:Destroy()
		cleanupTrail()
		if token ~= waveToken or not model.Parent then
			if model.Parent then
				model:Destroy()
			end
			return
		end
		model:PivotTo(targetCf)
		activateMeteor(model, body, cfg)
		playImpactEffect(plan.pos, plan.groundY, cfg.AccentColor, size)
		if onImpact then
			onImpact(plan.pos)
		end
	end)
	tween:Play()
end

local function getZoneMeteorCount(zoneCfg: MeteorConfig.Zone): number
	local minCount = zoneCfg.MeteorsMin or MeteorConfig.MeteorsPerZoneMin
	local maxCount = math.max(minCount, zoneCfg.MeteorsMax or MeteorConfig.MeteorsPerZoneMax)
	return rng:NextInteger(minCount, maxCount)
end

local function planFullWave(): { PlannedMeteor }
	waitForMap()
	local zones = workspace:WaitForChild("MeteorZones")
	local planned: { PlannedMeteor } = {}
	for _, zoneCfg in MeteorConfig.Zones do
		local zoneModel = zones:FindFirstChild("Zone_" .. zoneCfg.Index)
		local area = zoneModel and zoneModel:FindFirstChild("SpawnArea")
		local floor = zoneModel and zoneModel:FindFirstChild("Floor")
		if zoneModel and area and floor and area:IsA("BasePart") and floor:IsA("BasePart") then
			local groundY = floor.Position.Y + floor.Size.Y / 2
			local obstacles = getObstacles(zoneModel)
			local taken: { Vector3 } = {}
			local count = getZoneMeteorCount(zoneCfg)
			for _ = 1, count do
				local pos = pickPosition(area, taken, obstacles)
				table.insert(taken, pos)
				table.insert(planned, {
					zoneIdx = zoneCfg.Index,
					pos = pos,
					groundY = groundY,
				})
			end
		end
	end
	return planned
end

-- Spawns a full wave (per-zone configured count, e.g. 9-12 in Zone 1 and 18-22 in Zone 2) immediately. Used on Day 1 start.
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
			local count = getZoneMeteorCount(zoneCfg)
			for _ = 1, count do
				spawnMeteor(zoneCfg.Index, area, groundY, taken, obstacles)
			end
		end
	end
end

-- Drops a full wave gradually from the sky over `spreadDuration` seconds (used during Meteor Shower).
function MeteorSpawner.SpawnShowerWave(spreadDuration: number, onImpact: ((Vector3) -> ())?)
	local token = waveToken
	local planned = planFullWave()
	if #planned == 0 then
		return
	end

	-- Fisher-Yates shuffle so all biomes rain meteors simultaneously
	for i = #planned, 2, -1 do
		local j = rng:NextInteger(1, i)
		planned[i], planned[j] = planned[j], planned[i]
	end

	local span = math.max(spreadDuration, 0.5)
	for i, plan in planned do
		local baseDelay = ((i - 1) / math.max(#planned - 1, 1)) * span
		local jitter = rng:NextNumber(-0.12, 0.12)
		local delaySec = math.clamp(baseDelay + jitter, 0, span)
		task.delay(delaySec, function()
			dropMeteorFromSky(plan, token, onImpact)
		end)
	end
end

-- Removes every meteor still on the field and cancels any in-flight shower drops.
function MeteorSpawner.ClearAll()
	waveToken += 1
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
	local ratio = hp / maxHp
	updateHealthbar(model, ratio)
	if hp > 0 then
		breakShellChunksForRatio(model, ratio)
		return false
	end

	local body = model.PrimaryPart
	local meteorCf = if body then body.CFrame else model:GetPivot()

	-- Pop any remaining shell chunks outward explosively BEFORE removing the Meteor tag
	-- so client chunk listeners fire cleanly on final break.
	local shellFolder = model:FindFirstChild("ShellChunks")
	local hasShellChunks = shellFolder ~= nil
	if shellFolder then
		for _, child in shellFolder:GetChildren() do
			if child:IsA("Model") and child:GetAttribute("Broken") ~= true then
				ejectShellChunk(child, true)
			end
		end
	end

	CollectionService:RemoveTag(model, MeteorConfig.Tag)

	local rawRarity = model:GetAttribute("Rarity")
	local rarity = if type(rawRarity) == "string" then rawRarity else "Common"
	local rawGroundY = model:GetAttribute("GroundY")
	local groundY = if type(rawGroundY) == "number" then rawGroundY else (meteorCf.Position.Y - 1.4)
	local rawSize = model:GetAttribute("SizeMultiplier")
	local size = if type(rawSize) == "number" then rawSize else 1
	local zone, id = model:GetAttribute("Zone"), model:GetAttribute("MeteorId")
	local cfg = if type(zone) == "number" and type(id) == "number" then MeteorConfig.Get(zone, id) else nil
	local accentColor = if cfg then cfg.AccentColor else MeteorConfig.GetRarityColor(rarity :: MeteorConfig.Rarity)

	-- Trigger client-side rarity shockwave ring + spark burst revealing the Core
	Remotes.Get("MeteorBreak"):FireAllClients(meteorCf.Position, groundY, rarity, accentColor, size, hasShellChunks)

	if body then
		local prompt = body:FindFirstChild("MinePrompt")
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.Enabled = false
		end
		local gui = body:FindFirstChild("Healthbar")
		if gui then
			gui:Destroy()
		end
	end

	-- Disable collisions immediately; fade out non-chunk visuals cleanly (briefly exposing Core before cleanup)
	local core = model:FindFirstChild("Core")
	for _, d in model:GetDescendants() do
		if shellFolder and d:IsDescendantOf(shellFolder) then
			continue
		end
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			if not (core and d:IsDescendantOf(core)) then
				TweenService:Create(d, TweenInfo.new(0.18), { Transparency = 1 }):Play()
			end
		elseif d:IsA("Beam") then
			d.Enabled = false
		elseif d:IsA("ParticleEmitter") then
			d.Enabled = false
		end
	end

	if core then
		task.delay(0.16, function()
			if not core.Parent then
				return
			end
			for _, d in core:GetDescendants() do
				if d:IsA("BasePart") then
					TweenService:Create(d, TweenInfo.new(0.22), { Transparency = 1 }):Play()
				end
			end
		end)
	end

	task.delay(0.8, function()
		if model.Parent then
			model:Destroy()
		end
	end)
	return true
end

function MeteorSpawner.Init()
	Remotes.Get("MeteorBreak")
	Remotes.Get("SecretSpawned")
	Remotes.Get("EternalSpawned")
	local existing = workspace:FindFirstChild("ActiveMeteors")
	if existing then
		existing:Destroy()
	end
	container = Instance.new("Folder")
	container.Name = "ActiveMeteors"
	container.Parent = workspace
end

return MeteorSpawner
