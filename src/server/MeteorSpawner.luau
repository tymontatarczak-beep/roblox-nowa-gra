--!strict
-- Meteor spawner: a wave of 9-12+ meteors per biome is spawned ONLY at the start of each day (see DayCycle).
-- Each player has an independent HP pool and mining progress per meteor (reset to 100% if mining is interrupted).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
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
	forcedCfg: MeteorConfig.Meteor?,
}

local MeteorSpawner = {}

local rng = Random.new()
local container: Folder
local waveToken = 0
local playerMeteorHp: { [Player]: { [Model]: number } } = {}

local function waitForMap(): ()
	while workspace:GetAttribute("MapReady") ~= true do
		task.wait(0.25)
	end
end

local function addHealthbar(
	model: Model,
	body: BasePart,
	rarity: MeteorConfig.Rarity,
	rarityColor: Color3,
	weightKg: number,
	visualScale: number
)
	local bbCf, bbSize = model:GetBoundingBox()
	local top = (bbCf.Position.Y + bbSize.Y / 2) - body.Position.Y

	local gui = Instance.new("BillboardGui")
	gui.Name = "Healthbar"
	gui.Adornee = body
	gui.Size = UDim2.fromOffset(148, 52)
	gui.StudsOffsetWorldSpace = Vector3.new(0, top + 1.4, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 46 + math.max(0, visualScale - 1) * 8
	gui.Parent = body

	-- Candy rarity title above the healthbar (rounded FredokaOne font, thick dark UIStroke, vivid rarity color, no aggressive glow)
	local rarityLabel = Instance.new("TextLabel")
	rarityLabel.Name = "RarityLabel"
	rarityLabel.AnchorPoint = Vector2.new(0.5, 0)
	rarityLabel.Position = UDim2.new(0.5, 0, 0, 0)
	rarityLabel.Size = UDim2.new(1, 0, 0, 20)
	rarityLabel.BackgroundTransparency = 1
	rarityLabel.BorderSizePixel = 0
	rarityLabel.Font = Enum.Font.FredokaOne
	rarityLabel.Text = string.upper(tostring(rarity))
	rarityLabel.TextScaled = true
	rarityLabel.TextColor3 = rarityColor
	rarityLabel.ZIndex = 2
	rarityLabel.Parent = gui

	local rarityStroke = Instance.new("UIStroke")
	rarityStroke.Color = Color3.fromRGB(10, 12, 18)
	rarityStroke.Thickness = 2.6
	rarityStroke.LineJoinMode = Enum.LineJoinMode.Round
	rarityStroke.Parent = rarityLabel

	local weightLabel = Instance.new("TextLabel")
	weightLabel.Name = "WeightLabel"
	weightLabel.AnchorPoint = Vector2.new(0.5, 0)
	weightLabel.Position = UDim2.new(0.5, 0, 0, 19)
	weightLabel.Size = UDim2.new(1, 0, 0, 17)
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
	back.Size = UDim2.fromOffset(104, 12)
	back.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	back.BorderSizePixel = 0
	back.Parent = gui
	local backCorner = Instance.new("UICorner")
	backCorner.CornerRadius = UDim.new(0, 6)
	backCorner.Parent = back
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.2
	stroke.Color = Color3.fromRGB(10, 12, 18)
	stroke.Parent = back

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = rarityColor
	fill.BorderSizePixel = 0
	fill.Parent = back
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 6)
	fillCorner.Parent = fill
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

local function buildMeteorAt(
	zoneIdx: number,
	pos: Vector3,
	groundY: number,
	forcedCfg: MeteorConfig.Meteor?
): (Model?, BasePart?, CFrame, MeteorConfig.Meteor?, number)
	local cfg = forcedCfg or MeteorConfig.RandomType(zoneIdx, rng)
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

	-- Compute true ground seating using only physical shell/body parts (excluding wide tilted OrbitRings / OrbitShards)
	-- so high-tier meteors (Legendary, Mythic, Cosmic, Secret, Eternal) never hover or clip into the floor.
	model:PivotTo(CFrame.new(pos.X, groundY + 10, pos.Z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	local orbitRingsFolder = model:FindFirstChild("OrbitRings")
	local orbitShardsFolder = model:FindFirstChild("OrbitShards")
	local lowestY = math.huge
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			if (orbitRingsFolder and desc:IsDescendantOf(orbitRingsFolder))
				or (orbitShardsFolder and desc:IsDescendantOf(orbitShardsFolder))
			then
				continue
			end
			local partBottom = desc.Position.Y - desc.Size.Y * 0.5
			if partBottom < lowestY then
				lowestY = partBottom
			end
		end
	end
	if lowestY == math.huge then
		local bbCf, bbSize = model:GetBoundingBox()
		lowestY = bbCf.Position.Y - bbSize.Y * 0.5
	end
	local targetCf = model:GetPivot() + Vector3.new(0, groundY - lowestY, 0)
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
	addHealthbar(model, body, cfg.Rarity, MeteorConfig.GetRarityColor(cfg.Rarity), weightKg, visualScale)
	addPrompt(body, visualScale)
	CollectionService:AddTag(model, MeteorConfig.Tag)

	-- Global server-wide announcement whenever ANY Secret or Eternal meteor spawns
	local rawZone = model:GetAttribute("Zone")
	local zoneIdx = if type(rawZone) == "number" then rawZone else 5
	local zoneCfg = MeteorConfig.GetZone(zoneIdx)
	local zoneName = if zoneCfg then zoneCfg.Name else "Cosmic"
	if cfg.Rarity == "Secret" then
		local displayName = GooberConfig.GetDisplayName(zoneIdx, cfg.Id, cfg.VisualKey or cfg.GooberName)
		Remotes.Get("SecretSpawned"):FireAllClients(displayName, zoneName)
	elseif cfg.Rarity == "Eternal" then
		local displayName = GooberConfig.GetDisplayName(zoneIdx, cfg.Id, cfg.VisualKey or cfg.GooberName)
		Remotes.Get("EternalSpawned"):FireAllClients(displayName, zoneName)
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
	local model, body, targetCf, cfg, size = buildMeteorAt(plan.zoneIdx, plan.pos, plan.groundY, plan.forcedCfg)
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
					forcedCfg = MeteorConfig.RandomType(zoneCfg.Index, rng),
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
-- Any ultra-rare Secret or Eternal meteors rolled in the wave are prioritized at the start of the drop schedule
-- so they always land and activate well before the 10s Meteor Shower ends.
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

	-- Move any Secret / Eternal meteors to the front of the wave so they land immediately
	local writeIdx = 1
	for i = 1, #planned do
		local cfg = planned[i].forcedCfg
		if cfg and (cfg.Rarity == "Secret" or cfg.Rarity == "Eternal") then
			planned[writeIdx], planned[i] = planned[i], planned[writeIdx]
			writeIdx += 1
		end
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
	for _, map in playerMeteorHp do
		table.clear(map)
	end
	for _, child in container:GetChildren() do
		child:Destroy()
	end
end

local function clearMeteorFromAllPlayerProgress(model: Model)
	for _, map in playerMeteorHp do
		map[model] = nil
	end
end

-- Resets a specific player's mining progress on a meteor back to 100% MaxHP and notifies their client UI.
function MeteorSpawner.ResetPlayerProgress(player: Player, model: Model)
	local map = playerMeteorHp[player]
	if map then
		map[model] = nil
	end
	if player.Parent and model.Parent then
		local maxHp = model:GetAttribute("MaxHP")
		local fullHp = if type(maxHp) == "number" and maxHp > 0 then maxHp else 100
		Remotes.Get("MeteorPlayerHP"):FireClient(player, model, fullHp, fullHp, true)
	end
end

-- Applies damage to `model` for `player`'s independent HP pool.
-- Returns (destroyed, currentPlayerHp, maxHp).
function MeteorSpawner.Damage(player: Player, model: Model, amount: number): (boolean, number, number)
	local maxHp = model:GetAttribute("MaxHP")
	local globalHp = model:GetAttribute("HP")
	if type(maxHp) ~= "number" or maxHp <= 0 or type(globalHp) ~= "number" or globalHp <= 0 then
		return false, 0, 0
	end
	if not model.Parent or not CollectionService:HasTag(model, MeteorConfig.Tag) then
		return false, 0, maxHp
	end

	local map = playerMeteorHp[player]
	if not map then
		map = {}
		playerMeteorHp[player] = map
	end

	local curHp = map[model]
	if type(curHp) ~= "number" then
		curHp = maxHp
	end
	curHp = math.max(curHp - amount, 0)
	map[model] = curHp

	if player.Parent then
		Remotes.Get("MeteorPlayerHP"):FireClient(player, model, curHp, maxHp, false)
	end

	if curHp > 0 then
		return false, curHp, maxHp
	end

	-- This player reached 0 HP first and breaks the meteor!
	clearMeteorFromAllPlayerProgress(model)
	model:SetAttribute("HP", 0)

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
	return true, 0, maxHp
end

function MeteorSpawner.Init()
	Remotes.Get("MeteorBreak")
	Remotes.Get("MeteorPlayerHP")
	Remotes.Get("SecretSpawned")
	Remotes.Get("EternalSpawned")
	Players.PlayerRemoving:Connect(function(player: Player)
		playerMeteorHp[player] = nil
	end)
	local existing = workspace:FindFirstChild("ActiveMeteors")
	if existing then
		existing:Destroy()
	end
	container = Instance.new("Folder")
	container.Name = "ActiveMeteors"
	container.Parent = workspace
end

return MeteorSpawner
