--!strict
-- Client-side Free-Placement Orb Incubator visuals, placement preview, counter pill, and 60 FPS animations:
-- 1) Placement preview when holding an Orb (Core): translucent glowing ground ring + ghost orb silhouette
--    (Green = valid spot on own plot, Red = invalid / too close / 15/15 full) + bottom capsule "Orbs on Plot: X / 15".
-- 2) Click / tap sends PlaceOrb to server with exact (X, Z) floor point.
-- 3) Smooth 60 FPS animations for all incubating orbs across all plots:
--    - 0.35s springy Back-ease placement pop-in (0.2x -> 1.0x) with hop + ground spark ring burst.
--    - Gentle alive breathing & side-to-side rocking (livelier in final 10s).
--    - x30 Meteor Shower boost: bright electric yellow/orange sparks & "⚡x30" badge beside timer.
--    - Ready (0s): energetic hopping, brighter glow, rarity sparkles, pulsing "✨ READY! (E) ✨" & owner-only HatchPrompt.
-- 4) Clean backgroundless 3D BillboardGui (MaxDistance = 42, FredokaOne + crisp black UIStroke).
-- ZERO external rbxassetid:// assets.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))
local PickaxeBar = require(script.Parent.PickaxeBar)

local MAX_INCUBATING_ORBS = MeteorConfig.MAX_INCUBATING_ORBS or 15
local PLOT_EDGE_MARGIN = 2.2
local CLIENT_MIN_ORB_SPACING = 4.0
local MIN_TREADMILL_CLEARANCE = 6.0
local MAX_PLACE_REACH = 65
local FALLBACK_PREVIEW_DIST = 5.0
local PLACE_ANIM_DURATION = 0.35
local START_SCALE = 0.78
local SHOWER_SPEED_MULT = 30
local ANIM_CULL_DIST = 180

local PREVIEW_GREEN = Color3.fromRGB(68, 245, 112)
local PREVIEW_RED = Color3.fromRGB(255, 76, 86)
local READY_GREEN = Color3.fromRGB(122, 255, 102)
local READY_GOLD = Color3.fromRGB(255, 224, 68)
local BOOST_YELLOW = Color3.fromRGB(255, 224, 58)
local BOOST_ORANGE = Color3.fromRGB(255, 148, 36)

type OrbLabelRig = {
	Anchor: Part,
	Billboard: BillboardGui,
	RarityLabel: TextLabel,
	StatusLabel: TextLabel,
	StatusScale: UIScale,
}

type OrbVisual = {
	Plot: Model,
	Orb: Model,
	Anchor: BasePart,
	CoreModel: Model,
	GroundRing: Part,
	LabelRig: OrbLabelRig,
	BaseHalfHeight: number,
	FloorTopY: number,
	StartScale: number,
	EndScale: number,
	Token: number,
	Duration: number,
	LastServerRemaining: number,
	LastServerSyncClock: number,
	Rarity: MeteorConfig.Rarity,
	RarityColor: Color3,
	State: string,
	PhaseOffset: number,
	Angle: number,
	PlaceAnimStart: number?,
	SparksAttachment: Attachment,
	Sparks: ParticleEmitter,
	Light: PointLight,
	LastScale: number,
	LastStatusText: string,
	SparkMode: "Normal" | "Urgent" | "Boost" | "Ready",
	Connections: { RBXScriptConnection },
}

type PreviewRig = {
	Model: Model,
	OuterRing: Part,
	InnerDisc: Part,
	GhostOuter: Part,
	GhostCore: Part,
	Light: PointLight,
}

local IncubatorVisuals = {}

local localPlayer = Players.LocalPlayer
local watchedPlots: { [Model]: boolean } = {}
local activeVisuals: { [Model]: OrbVisual } = {}
local currentPhase = "Active"
local fxFolder: Folder
local initialized = false

local function getPlayerMaxOrbs(): number
	local customMax = localPlayer:GetAttribute("MaxIncubatingOrbs")
	if type(customMax) == "number" and customMax >= 1 then
		return math.floor(customMax)
	end
	return MAX_INCUBATING_ORBS
end

local function ensureFxFolder(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	local existing = workspace:FindFirstChild("ClientIncubatorFX")
	if existing and existing:IsA("Folder") then
		fxFolder = existing
		return fxFolder
	end
	local folder = Instance.new("Folder")
	folder.Name = "ClientIncubatorFX"
	folder.Parent = workspace
	fxFolder = folder
	return folder
end

local function formatTime(seconds: number): string
	local clamped = math.max(0, math.ceil(seconds))
	local mins = clamped // 60
	local secs = clamped % 60
	return string.format("%02d:%02d", mins, secs)
end

local function computeEndScale(sizeLevel: number): number
	local tSize = math.clamp((sizeLevel - 1) / 999, 0, 1)
	return 1.15 + 0.70 * (tSize ^ 0.75) -- 1.15x..1.85x: readable & clean even with 15 orbs on plot
end

-- Back.Out overshoot easing (0 -> ~1.1 -> 1.0)
local function easeOutBack(t: number): number
	local c1 = 1.70158
	local c3 = c1 + 1
	local u = t - 1
	return 1 + c3 * (u * u * u) + c1 * (u * u)
end

local function addStroke(parent: Instance, thickness: number, color: Color3, applyMode: Enum.ApplyStrokeMode?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	if applyMode then
		stroke.ApplyStrokeMode = applyMode
	end
	stroke.Parent = parent
	return stroke
end

local function getOwnPlotAndBase(): (Model?, BasePart?)
	local plotsFolder = workspace:FindFirstChild("PlotSpawns")
	if not plotsFolder then
		return nil, nil
	end

	local plotIndex = localPlayer:GetAttribute("AssignedPlotIndex")
	if type(plotIndex) == "number" then
		local plot = plotsFolder:FindFirstChild("Plot_" .. tostring(plotIndex))
		if plot and plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == localPlayer.UserId then
			local base = plot.PrimaryPart or plot:FindFirstChild("Base")
			if base and base:IsA("BasePart") then
				return plot, base
			end
		end
	end

	for _, child in plotsFolder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == localPlayer.UserId then
			local base = child.PrimaryPart or child:FindFirstChild("Base")
			if base and base:IsA("BasePart") then
				return child, base
			end
		end
	end

	return nil, nil
end

local function countPlotOrbs(plot: Model?): number
	if not plot then
		return 0
	end
	local orbsFolder = plot:FindFirstChild("IncubatingOrbs")
	if not orbsFolder then
		return 0
	end
	local count = 0
	for _, child in orbsFolder:GetChildren() do
		if child:IsA("Model") then
			count += 1
		end
	end
	return count
end

local function isHoldingOrb(): (boolean, PickaxeBar.InventoryItem?)
	if localPlayer:GetAttribute("CarriedRockZone") ~= nil or localPlayer:GetAttribute("CarriedRockId") ~= nil then
		return false, nil
	end
	if localPlayer:GetAttribute("IsTraining") == true then
		return false, nil
	end
	local selected = PickaxeBar.GetSelectedItem()
	if selected and selected.ItemKind == "Core" then
		return true, selected
	end
	return false, nil
end

-- One-shot colorful spark ring + particle pop on the floor when an orb lands
local function spawnPlaceBurst(worldX: number, floorTopY: number, worldZ: number, rarityColor: Color3)
	local folder = ensureFxFolder()
	local brightColor = rarityColor:Lerp(Color3.new(1, 1, 1), 0.45)

	local ring = Instance.new("Part")
	ring.Name = "OrbPlaceRingFX"
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = brightColor
	ring.Transparency = 0.12
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Size = Vector3.new(0.1, 0.8, 0.8)
	ring.CFrame = CFrame.new(worldX, floorTopY + 0.08, worldZ) * CFrame.Angles(0, 0, math.pi * 0.5)
	ring.Parent = folder

	TweenService:Create(ring, TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.04, 4.8, 4.8),
		Transparency = 1,
		Color = rarityColor,
	}):Play()

	local burstAnchor = Instance.new("Part")
	burstAnchor.Name = "OrbPlaceBurstAnchor"
	burstAnchor.Size = Vector3.new(0.2, 0.2, 0.2)
	burstAnchor.CFrame = CFrame.new(worldX, floorTopY + 0.25, worldZ)
	burstAnchor.Transparency = 1
	burstAnchor.Anchored = true
	burstAnchor.CanCollide = false
	burstAnchor.CanQuery = false
	burstAnchor.CanTouch = false
	burstAnchor.CastShadow = false
	burstAnchor.Parent = folder

	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.4, brightColor),
		ColorSequenceKeypoint.new(1, rarityColor),
	})
	sparks.LightEmission = 1
	sparks.Rate = 0
	sparks.Lifetime = NumberRange.new(0.28, 0.52)
	sparks.Speed = NumberRange.new(5, 11)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.SpreadAngle = Vector2.new(75, 75)
	sparks.Acceleration = Vector3.new(0, -14, 0)
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.34),
		NumberSequenceKeypoint.new(0.6, 0.18),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Parent = burstAnchor
	sparks:Emit(16)

	task.delay(0.62, function()
		if ring.Parent then
			ring:Destroy()
		end
		if burstAnchor.Parent then
			burstAnchor:Destroy()
		end
	end)
end

local function applySparkMode(vis: OrbVisual, mode: "Normal" | "Urgent" | "Boost" | "Ready")
	if vis.SparkMode == mode then
		return
	end
	vis.SparkMode = mode

	if mode == "Boost" then
		vis.Sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.35, BOOST_YELLOW),
			ColorSequenceKeypoint.new(0.75, BOOST_ORANGE),
			ColorSequenceKeypoint.new(1, vis.RarityColor),
		})
		vis.Sparks.Rate = 32
		vis.Sparks.Speed = NumberRange.new(3.8, 7.0)
		vis.Sparks.Lifetime = NumberRange.new(0.45, 0.85)
		vis.Sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.32),
			NumberSequenceKeypoint.new(0.55, 0.2),
			NumberSequenceKeypoint.new(1, 0),
		})
		vis.Light.Color = BOOST_YELLOW:Lerp(BOOST_ORANGE, 0.35)
		vis.Light.Brightness = 2.1
		vis.Light.Range = 12
		vis.GroundRing.Color = BOOST_YELLOW
		vis.GroundRing.Transparency = 0.2
	elseif mode == "Ready" then
		vis.Sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.35, READY_GOLD),
			ColorSequenceKeypoint.new(0.7, vis.RarityColor),
			ColorSequenceKeypoint.new(1, READY_GREEN),
		})
		vis.Sparks.Rate = 24
		vis.Sparks.Speed = NumberRange.new(3.2, 5.6)
		vis.Sparks.Lifetime = NumberRange.new(0.65, 1.15)
		vis.Sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.32),
			NumberSequenceKeypoint.new(0.6, 0.2),
			NumberSequenceKeypoint.new(1, 0),
		})
		vis.Light.Color = vis.RarityColor:Lerp(READY_GOLD, 0.35)
		vis.Light.Brightness = 2.3
		vis.Light.Range = 13
		vis.GroundRing.Color = READY_GREEN:Lerp(READY_GOLD, 0.35)
		vis.GroundRing.Transparency = 0.18
	elseif mode == "Urgent" then
		vis.Sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.45, vis.RarityColor),
			ColorSequenceKeypoint.new(1, vis.RarityColor:Lerp(Color3.new(1, 1, 1), 0.35)),
		})
		vis.Sparks.Rate = 16
		vis.Sparks.Speed = NumberRange.new(2.5, 4.6)
		vis.Sparks.Lifetime = NumberRange.new(0.6, 1.05)
		vis.Sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.26),
			NumberSequenceKeypoint.new(0.6, 0.16),
			NumberSequenceKeypoint.new(1, 0),
		})
		vis.Light.Color = vis.RarityColor
		vis.Light.Brightness = 1.5
		vis.Light.Range = 10
		vis.GroundRing.Color = vis.RarityColor
		vis.GroundRing.Transparency = 0.32
	else
		vis.Sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.45, vis.RarityColor),
			ColorSequenceKeypoint.new(1, vis.RarityColor:Lerp(Color3.new(1, 1, 1), 0.25)),
		})
		vis.Sparks.Rate = 8
		vis.Sparks.Speed = NumberRange.new(1.8, 3.4)
		vis.Sparks.Lifetime = NumberRange.new(0.75, 1.25)
		vis.Sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22),
			NumberSequenceKeypoint.new(0.6, 0.14),
			NumberSequenceKeypoint.new(1, 0),
		})
		vis.Light.Color = vis.RarityColor
		vis.Light.Brightness = 1.0
		vis.Light.Range = 8.5
		vis.GroundRing.Color = vis.RarityColor
		vis.GroundRing.Transparency = 0.48
	end
end

local function createLabelRig(orb: Model, pos: Vector3, rarity: MeteorConfig.Rarity, rarityColor: Color3): OrbLabelRig
	local anchor = Instance.new("Part")
	anchor.Name = "OrbLabelAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.CFrame = CFrame.new(pos)
	anchor.Parent = orb

	local bb = Instance.new("BillboardGui")
	bb.Name = "OrbStatusGui"
	bb.Adornee = anchor
	bb.Size = UDim2.fromOffset(210, 56)
	bb.StudsOffset = Vector3.zero
	bb.StudsOffsetWorldSpace = Vector3.zero
	bb.AlwaysOnTop = true
	bb.MaxDistance = 42
	bb.ResetOnSpawn = false
	bb.Parent = anchor

	local rarityLabel = Instance.new("TextLabel")
	rarityLabel.Name = "RarityText"
	rarityLabel.AnchorPoint = Vector2.new(0.5, 0)
	rarityLabel.Position = UDim2.new(0.5, 0, 0, 0)
	rarityLabel.Size = UDim2.new(1, 0, 0, 24)
	rarityLabel.BackgroundTransparency = 1
	rarityLabel.BorderSizePixel = 0
	rarityLabel.Font = Enum.Font.FredokaOne
	rarityLabel.Text = rarity .. " Orb"
	rarityLabel.TextScaled = true
	rarityLabel.TextColor3 = rarityColor:Lerp(Color3.new(1, 1, 1), 0.16)
	rarityLabel.ZIndex = 2
	rarityLabel.Parent = bb
	addStroke(rarityLabel, 3.4, Color3.fromRGB(10, 12, 18))

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "StatusText"
	statusLabel.AnchorPoint = Vector2.new(0.5, 0)
	statusLabel.Position = UDim2.new(0.5, 0, 0, 24)
	statusLabel.Size = UDim2.new(1, 0, 0, 30)
	statusLabel.BackgroundTransparency = 1
	statusLabel.BorderSizePixel = 0
	statusLabel.Font = Enum.Font.FredokaOne
	statusLabel.RichText = true
	statusLabel.Text = "00:00"
	statusLabel.TextScaled = true
	statusLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	statusLabel.ZIndex = 3
	statusLabel.Parent = bb
	addStroke(statusLabel, 3.8, Color3.fromRGB(10, 12, 18))

	local statusScale = Instance.new("UIScale")
	statusScale.Scale = 1
	statusScale.Parent = statusLabel

	return {
		Anchor = anchor,
		Billboard = bb,
		RarityLabel = rarityLabel,
		StatusLabel = statusLabel,
		StatusScale = statusScale,
	}
end

local function updateOrbPrompt(plot: Model, orb: Model)
	local anchor = orb.PrimaryPart or orb:FindFirstChild("OrbAnchor")
	if not (anchor and anchor:IsA("BasePart")) then
		return
	end
	local hatchPrompt = anchor:FindFirstChild("HatchPrompt")
	if not (hatchPrompt and hatchPrompt:IsA("ProximityPrompt")) then
		return
	end
	local isOwn = plot:GetAttribute("OwnerUserId") == localPlayer.UserId
		and orb:GetAttribute("OwnerUserId") == localPlayer.UserId
	local isReady = orb:GetAttribute("State") == "Ready"
	local carrying = localPlayer:GetAttribute("CarriedRockZone") ~= nil or localPlayer:GetAttribute("CarriedRockId") ~= nil
	hatchPrompt.Enabled = isOwn and isReady and not carrying
end

local function destroyOrbVisual(orb: Model)
	local vis = activeVisuals[orb]
	if not vis then
		return
	end
	activeVisuals[orb] = nil

	for _, conn in vis.Connections do
		conn:Disconnect()
	end
	if vis.CoreModel.Parent then
		vis.CoreModel:Destroy()
	end
	if vis.GroundRing.Parent then
		vis.GroundRing:Destroy()
	end
	if vis.SparksAttachment.Parent then
		vis.SparksAttachment:Destroy()
	end
	if vis.LabelRig.Anchor.Parent then
		vis.LabelRig.Anchor:Destroy()
	end
end

local function registerOrb(plot: Model, orb: Instance)
	if not orb:IsA("Model") or activeVisuals[orb] then
		return
	end

	local anchor = orb.PrimaryPart or orb:FindFirstChild("OrbAnchor")
	if not (anchor and anchor:IsA("BasePart")) then
		task.spawn(function()
			for _ = 1, 20 do
				if not orb.Parent then
					return
				end
				local found = orb.PrimaryPart or orb:FindFirstChild("OrbAnchor")
				if found and found:IsA("BasePart") then
					registerOrb(plot, orb)
					return
				end
				task.wait(0.05)
			end
		end)
		return
	end

	local rawZone = orb:GetAttribute("CoreZone")
	local rawMeteorId = orb:GetAttribute("CoreMeteorId")
	local rawRarity = orb:GetAttribute("CoreRarity")
	local rawSizeLevel = orb:GetAttribute("CoreSizeLevel")
	local rawDuration = orb:GetAttribute("Duration")
	local rawRemaining = orb:GetAttribute("RemainingTime")
	local rawStartTime = orb:GetAttribute("StartTime")
	local rawToken = orb:GetAttribute("IncubationToken")
	local rawFloorTopY = orb:GetAttribute("FloorTopY")
	local rawState = orb:GetAttribute("State")

	if type(rawZone) ~= "number" or type(rawMeteorId) ~= "number" or type(rawDuration) ~= "number" then
		return
	end

	local rarity: MeteorConfig.Rarity = if type(rawRarity) == "string" then (rawRarity :: any) else "Common"
	local rarityColor = MeteorConfig.GetRarityColor(rarity)
	local sizeLevel = if type(rawSizeLevel) == "number" then rawSizeLevel else 1
	local state = if type(rawState) == "string" then rawState else "Incubating"
	local duration = math.max(1, rawDuration)
	local remaining = if type(rawRemaining) == "number" then math.clamp(rawRemaining, 0, duration) else duration
	local token = if type(rawToken) == "number" then rawToken else 0
	local floorTopY = if type(rawFloorTopY) == "number" then rawFloorTopY else anchor.Position.Y

	local coreModel = CoreVisuals.BuildCore(rawZone, rawMeteorId, 1.0, true)
	if not coreModel then
		return
	end
	coreModel.Name = "IncubatingOrbClient"

	for _, desc in coreModel:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end

	local bbCFrame, bbSize = coreModel:GetBoundingBox()
	local pivotOffset = coreModel:GetPivot():ToObjectSpace(bbCFrame).Position
	if pivotOffset.Magnitude > 0.001 then
		for _, desc in coreModel:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.CFrame = desc.CFrame - pivotOffset
			end
		end
	end
	local baseHalfHeight = math.max(0.55, bbSize.Y * 0.5)
	coreModel.Parent = orb

	-- Subtle flat neon ring grounding the orb on the plot floor (zero Z-fighting)
	local groundRing = Instance.new("Part")
	groundRing.Name = "OrbGroundRing"
	groundRing.Shape = Enum.PartType.Cylinder
	groundRing.Material = Enum.Material.Neon
	groundRing.Color = rarityColor
	groundRing.Transparency = 0.48
	groundRing.Anchored = true
	groundRing.CanCollide = false
	groundRing.CanQuery = false
	groundRing.CanTouch = false
	groundRing.CastShadow = false
	groundRing.Size = Vector3.new(0.06, 2.5, 2.5)
	groundRing.CFrame = CFrame.new(anchor.Position.X, floorTopY + 0.05, anchor.Position.Z) * CFrame.Angles(0, 0, math.pi * 0.5)
	groundRing.Parent = orb

	-- Rising sparks + soft rarity PointLight
	local att = Instance.new("Attachment")
	att.Name = "OrbSparksAttachment"
	att.Position = Vector3.new(0, 0.25, 0)
	att.Parent = anchor

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "OrbEnergySparks"
	sparks.LightEmission = 0.9
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.SpreadAngle = Vector2.new(42, 42)
	sparks.Drag = 1.4
	sparks.Parent = att

	local light = Instance.new("PointLight")
	light.Name = "OrbLight"
	light.Parent = att

	local endScale = computeEndScale(sizeLevel)
	local isFreshPlacement = type(rawStartTime) == "number"
		and (workspace:GetServerTimeNow() - (rawStartTime :: number)) < 1.6
	local initialScale = if isFreshPlacement
		then START_SCALE * 0.2
		elseif state == "Ready" then endScale
		else START_SCALE

	local initialCoreY = floorTopY + 0.24 + baseHalfHeight * initialScale
	coreModel:ScaleTo(math.max(0.05, initialScale))
	coreModel:PivotTo(CFrame.new(anchor.Position.X, initialCoreY, anchor.Position.Z))

	local labelPos = Vector3.new(anchor.Position.X, initialCoreY + baseHalfHeight * initialScale + 1.45, anchor.Position.Z)
	local labelRig = createLabelRig(orb, labelPos, rarity, rarityColor)

	local phaseOffset = (token % 37) * 1.17
	local conns: { RBXScriptConnection } = {}

	local vis: OrbVisual = {
		Plot = plot,
		Orb = orb,
		Anchor = anchor,
		CoreModel = coreModel,
		GroundRing = groundRing,
		LabelRig = labelRig,
		BaseHalfHeight = baseHalfHeight,
		FloorTopY = floorTopY,
		StartScale = START_SCALE,
		EndScale = endScale,
		Token = token,
		Duration = duration,
		LastServerRemaining = remaining,
		LastServerSyncClock = os.clock(),
		Rarity = rarity,
		RarityColor = rarityColor,
		State = state,
		PhaseOffset = phaseOffset,
		Angle = phaseOffset,
		PlaceAnimStart = if isFreshPlacement then os.clock() else nil,
		SparksAttachment = att,
		Sparks = sparks,
		Light = light,
		LastScale = initialScale,
		LastStatusText = "",
		SparkMode = "Urgent", -- force initial applySparkMode
		Connections = conns,
	}

	applySparkMode(vis, if state == "Ready" then "Ready" else "Normal")

	if isFreshPlacement then
		spawnPlaceBurst(anchor.Position.X, floorTopY, anchor.Position.Z, rarityColor)
	end

	table.insert(
		conns,
		orb:GetAttributeChangedSignal("State"):Connect(function()
			local s = orb:GetAttribute("State")
			if type(s) == "string" then
				vis.State = s
			end
			updateOrbPrompt(plot, orb)
		end)
	)
	table.insert(
		conns,
		orb:GetAttributeChangedSignal("RemainingTime"):Connect(function()
			local r = orb:GetAttribute("RemainingTime")
			if type(r) == "number" then
				vis.LastServerRemaining = math.clamp(r, 0, vis.Duration)
				vis.LastServerSyncClock = os.clock()
			end
		end)
	)
	table.insert(
		conns,
		anchor.ChildAdded:Connect(function(child)
			if child.Name == "HatchPrompt" then
				updateOrbPrompt(plot, orb)
			end
		end)
	)
	table.insert(
		conns,
		orb.AncestryChanged:Connect(function(_, parent)
			if not parent then
				destroyOrbVisual(orb)
			end
		end)
	)

	activeVisuals[orb] = vis
	updateOrbPrompt(plot, orb)
end

local function watchPlot(plot: Instance)
	if not plot:IsA("Model") or watchedPlots[plot] then
		return
	end
	watchedPlots[plot] = true

	local function hookOrbsFolder(folder: Instance)
		folder.ChildAdded:Connect(function(child)
			registerOrb(plot, child)
		end)
		folder.ChildRemoved:Connect(function(child)
			if child:IsA("Model") then
				destroyOrbVisual(child)
			end
		end)
		for _, child in folder:GetChildren() do
			registerOrb(plot, child)
		end
	end

	local existing = plot:FindFirstChild("IncubatingOrbs")
	if existing then
		hookOrbsFolder(existing)
	end
	plot.ChildAdded:Connect(function(child)
		if child.Name == "IncubatingOrbs" then
			hookOrbsFolder(child)
		end
	end)
	plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
		local orbsFolder = plot:FindFirstChild("IncubatingOrbs")
		if orbsFolder then
			for _, child in orbsFolder:GetChildren() do
				if child:IsA("Model") then
					updateOrbPrompt(plot, child)
				end
			end
		end
	end)
end

-- ============================================================================
-- PLACEMENT PREVIEW & BOTTOM COUNTER CAPSULE
-- ============================================================================

local function createPreviewRig(): PreviewRig
	local model = Instance.new("Model")
	model.Name = "OrbPlacementPreview"

	local outerRing = Instance.new("Part")
	outerRing.Name = "PreviewOuterRing"
	outerRing.Shape = Enum.PartType.Cylinder
	outerRing.Material = Enum.Material.Neon
	outerRing.Color = PREVIEW_GREEN
	outerRing.Transparency = 0.28
	outerRing.Anchored = true
	outerRing.CanCollide = false
	outerRing.CanQuery = false
	outerRing.CanTouch = false
	outerRing.CastShadow = false
	outerRing.Size = Vector3.new(0.08, 3.2, 3.2)
	outerRing.Parent = model

	local innerDisc = Instance.new("Part")
	innerDisc.Name = "PreviewInnerDisc"
	innerDisc.Shape = Enum.PartType.Cylinder
	innerDisc.Material = Enum.Material.Neon
	innerDisc.Color = PREVIEW_GREEN
	innerDisc.Transparency = 0.72
	innerDisc.Anchored = true
	innerDisc.CanCollide = false
	innerDisc.CanQuery = false
	innerDisc.CanTouch = false
	innerDisc.CastShadow = false
	innerDisc.Size = Vector3.new(0.05, 2.5, 2.5)
	innerDisc.Parent = model

	local ghostOuter = Instance.new("Part")
	ghostOuter.Name = "PreviewGhostOuter"
	ghostOuter.Shape = Enum.PartType.Ball
	ghostOuter.Material = Enum.Material.Neon
	ghostOuter.Color = PREVIEW_GREEN
	ghostOuter.Transparency = 0.62
	ghostOuter.Anchored = true
	ghostOuter.CanCollide = false
	ghostOuter.CanQuery = false
	ghostOuter.CanTouch = false
	ghostOuter.CastShadow = false
	ghostOuter.Size = Vector3.one * 1.65
	ghostOuter.Parent = model

	local ghostCore = Instance.new("Part")
	ghostCore.Name = "PreviewGhostCore"
	ghostCore.Shape = Enum.PartType.Ball
	ghostCore.Material = Enum.Material.SmoothPlastic
	ghostCore.Color = Color3.new(1, 1, 1)
	ghostCore.Transparency = 0.45
	ghostCore.Anchored = true
	ghostCore.CanCollide = false
	ghostCore.CanQuery = false
	ghostCore.CanTouch = false
	ghostCore.CastShadow = false
	ghostCore.Size = Vector3.one * 0.92
	ghostCore.Parent = model

	local light = Instance.new("PointLight")
	light.Color = PREVIEW_GREEN
	light.Brightness = 1.3
	light.Range = 8
	light.Parent = ghostOuter

	model.PrimaryPart = outerRing
	return {
		Model = model,
		OuterRing = outerRing,
		InnerDisc = innerDisc,
		GhostOuter = ghostOuter,
		GhostCore = ghostCore,
		Light = light,
	}
end

local function isClientSpotValid(worldPos: Vector3, plot: Model?, base: BasePart?, orbCount: number, maxOrbs: number): boolean
	if not (plot and base) then
		return false
	end
	if orbCount >= maxOrbs then
		return false
	end

	-- Inside own plot floor bounds (with fence margin)
	local localPos = base.CFrame:PointToObjectSpace(worldPos)
	local halfX = base.Size.X * 0.5 - PLOT_EDGE_MARGIN
	local halfZ = base.Size.Z * 0.5 - PLOT_EDGE_MARGIN
	if math.abs(localPos.X) > halfX or math.abs(localPos.Z) > halfZ then
		return false
	end

	-- Within comfortable placement reach of player
	local character = localPlayer.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return false
	end
	if (Vector3.new(worldPos.X, hrp.Position.Y, worldPos.Z) - hrp.Position).Magnitude > MAX_PLACE_REACH then
		return false
	end

	-- Minimum spacing from other orbs on the plot (~4 studs)
	local orbsFolder = plot:FindFirstChild("IncubatingOrbs")
	if orbsFolder then
		for _, child in orbsFolder:GetChildren() do
			if child:IsA("Model") then
				local anchor = child.PrimaryPart or child:FindFirstChild("OrbAnchor")
				if anchor and anchor:IsA("BasePart") then
					local dx = anchor.Position.X - worldPos.X
					local dz = anchor.Position.Z - worldPos.Z
					if (dx * dx + dz * dz) < (CLIENT_MIN_ORB_SPACING * CLIENT_MIN_ORB_SPACING) then
						return false
					end
				end
			end
		end
	end

	-- Clearance from any training treadmill
	local stationsFolder = workspace:FindFirstChild("TrainingStations")
	if stationsFolder then
		for _, station in stationsFolder:GetChildren() do
			if station:IsA("Model") then
				local origin = station:FindFirstChild("OriginAnchor") or station.PrimaryPart
				if origin and origin:IsA("BasePart") then
					local dx = origin.Position.X - worldPos.X
					local dz = origin.Position.Z - worldPos.Z
					if (dx * dx + dz * dz) < (MIN_TREADMILL_CLEARANCE * MIN_TREADMILL_CLEARANCE) then
						return false
					end
				end
			end
		end
	end

	return true
end

local function buildExcludeList(previewModel: Model): { Instance }
	local exclude: { Instance } = { ensureFxFolder(), previewModel }
	if localPlayer.Character then
		table.insert(exclude, localPlayer.Character)
	end
	local plotsFolder = workspace:FindFirstChild("PlotSpawns")
	if plotsFolder then
		for _, plot in plotsFolder:GetChildren() do
			local activeGoobers = plot:FindFirstChild("ActiveGoobers")
			if activeGoobers then
				table.insert(exclude, activeGoobers)
			end
			local incubatingOrbs = plot:FindFirstChild("IncubatingOrbs")
			if incubatingOrbs then
				table.insert(exclude, incubatingOrbs)
			end
		end
	end
	return exclude
end

local function computeFallbackPosition(floorTopY: number): Vector3?
	local character = localPlayer.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return nil
	end
	local look = hrp.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end
	local ahead = hrp.Position + flatLook * FALLBACK_PREVIEW_DIST
	return Vector3.new(ahead.X, floorTopY, ahead.Z)
end

local function raycastFloorPoint(screenX: number, screenY: number, floorTopY: number, previewModel: Model, useScreenPoint: boolean?): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray = if useScreenPoint
		then camera:ScreenPointToRay(screenX, screenY)
		else camera:ViewportPointToRay(screenX, screenY)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = buildExcludeList(previewModel)

	local result = workspace:Raycast(ray.Origin, ray.Direction * 140, params)
	if result and result.Position.Y <= 2.2 and result.Normal.Y >= 0.5 then
		return Vector3.new(result.Position.X, floorTopY, result.Position.Z)
	end
	return nil
end

function IncubatorVisuals.Init()
	if initialized then
		return
	end
	initialized = true

	ensureFxFolder()

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local placeOrbRemote = remotes:WaitForChild("PlaceOrb") :: RemoteEvent
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	-- Clean capsule pill at bottom of screen showing "Orbs on Plot: X / 15" when holding an Orb
	local counterGui = Instance.new("ScreenGui")
	counterGui.Name = "OrbPlacementHudGui"
	counterGui.ResetOnSpawn = false
	counterGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	counterGui.DisplayOrder = 10
	counterGui.Parent = playerGui

	local capsule = Instance.new("Frame")
	capsule.Name = "OrbCountCapsule"
	capsule.AnchorPoint = Vector2.new(0.5, 1)
	capsule.Position = UDim2.new(0.5, 0, 1, -104)
	capsule.Size = UDim2.fromOffset(248, 38)
	capsule.BackgroundColor3 = Color3.fromRGB(20, 24, 38)
	capsule.BackgroundTransparency = 0.22
	capsule.BorderSizePixel = 0
	capsule.Visible = false
	capsule.ZIndex = 6
	capsule.Parent = counterGui

	local capCorner = Instance.new("UICorner")
	capCorner.CornerRadius = UDim.new(1, 0)
	capCorner.Parent = capsule

	local capStroke = addStroke(capsule, 2.8, Color3.fromRGB(115, 215, 255), Enum.ApplyStrokeMode.Border)

	local capLabel = Instance.new("TextLabel")
	capLabel.Name = "CounterText"
	capLabel.Size = UDim2.fromScale(1, 1)
	capLabel.BackgroundTransparency = 1
	capLabel.BorderSizePixel = 0
	capLabel.Font = Enum.Font.FredokaOne
	capLabel.Text = "Orbs on Plot: 0 / 15"
	capLabel.TextSize = 20
	capLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	capLabel.ZIndex = 7
	capLabel.Parent = capsule
	addStroke(capLabel, 2.8, Color3.fromRGB(10, 12, 18))

	local previewRig = createPreviewRig()
	local lastPreviewPos: Vector3? = nil
	local lastPlaceClick = 0

	-- Refresh HatchPrompts when Carry Mode toggles
	local function refreshAllPrompts()
		for _, vis in activeVisuals do
			updateOrbPrompt(vis.Plot, vis.Orb)
		end
	end
	localPlayer:GetAttributeChangedSignal("CarriedRockId"):Connect(refreshAllPrompts)
	localPlayer:GetAttributeChangedSignal("CarriedRockZone"):Connect(refreshAllPrompts)

	-- Track ReplicatedStorage/GameState/Phase for x30 Meteor Shower visual feedback
	task.spawn(function()
		local gameState = ReplicatedStorage:WaitForChild("GameState")
		local phaseObj = gameState:WaitForChild("Phase")
		if phaseObj:IsA("StringValue") then
			currentPhase = phaseObj.Value
			phaseObj.Changed:Connect(function(newPhase: string)
				currentPhase = newPhase
			end)
		end
	end)

	task.spawn(function()
		while workspace:GetAttribute("MapReady") ~= true do
			task.wait(0.1)
		end
		local plotsFolder = workspace:WaitForChild("PlotSpawns")
		plotsFolder.ChildAdded:Connect(watchPlot)
		for _, child in plotsFolder:GetChildren() do
			watchPlot(child)
		end
	end)

	-- Left click / Tap to place held Orb at preview floor position
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end

		local holding, item = isHoldingOrb()
		if not (holding and item) then
			return
		end

		local now = os.clock()
		if now - lastPlaceClick < 0.22 then
			return
		end

		local _plot, base = getOwnPlotAndBase()
		local floorTopY = if base then (base.Position.Y + base.Size.Y * 0.5) else 0.3

		local targetPos: Vector3? = nil
		if input.UserInputType == Enum.UserInputType.Touch then
			targetPos = raycastFloorPoint(input.Position.X, input.Position.Y, floorTopY, previewRig.Model, true)
				or lastPreviewPos
				or computeFallbackPosition(floorTopY)
		else
			targetPos = lastPreviewPos
				or raycastFloorPoint(input.Position.X, input.Position.Y, floorTopY, previewRig.Model, true)
				or computeFallbackPosition(floorTopY)
		end

		if not targetPos then
			return
		end

		lastPlaceClick = now
		placeOrbRemote:FireServer(item.Id, targetPos)
	end)

	-- Unified 60 FPS RenderStepped loop for placement preview + all incubating orb animations
	local lastCapsuleCount = -1
	local lastCapsuleMax = -1
	local lastCapsuleFull = false

	RunService.RenderStepped:Connect(function(dt: number)
		local animClock = os.clock()
		local clampedDt = math.min(dt, 0.05)
		local isShower = currentPhase == "Shower"
		local speed = if isShower then SHOWER_SPEED_MULT else 1
		local camera = workspace.CurrentCamera
		local camPos = if camera then camera.CFrame.Position else Vector3.zero

		-- 1) Update Placement Preview & Counter Capsule when holding an Orb
		local holding = isHoldingOrb()
		if holding then
			local ownPlot, ownBase = getOwnPlotAndBase()
			local floorTopY = if ownBase then (ownBase.Position.Y + ownBase.Size.Y * 0.5) else 0.3
			local orbCount = countPlotOrbs(ownPlot)
			local maxOrbs = getPlayerMaxOrbs()
			local isFull = orbCount >= maxOrbs

			capsule.Visible = true
			if orbCount ~= lastCapsuleCount or maxOrbs ~= lastCapsuleMax or isFull ~= lastCapsuleFull then
				lastCapsuleCount = orbCount
				lastCapsuleMax = maxOrbs
				lastCapsuleFull = isFull
				capLabel.Text = string.format("Orbs on Plot: %d / %d", orbCount, maxOrbs)
				capLabel.TextColor3 = if isFull then Color3.fromRGB(255, 118, 118) else Color3.fromRGB(255, 255, 255)
				capStroke.Color = if isFull then PREVIEW_RED else Color3.fromRGB(115, 215, 255)
			end

			local targetPos: Vector3? = nil
			local touchOnly = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
			if not touchOnly then
				local mouseLoc = UserInputService:GetMouseLocation()
				targetPos = raycastFloorPoint(mouseLoc.X, mouseLoc.Y, floorTopY, previewRig.Model)
			end
			if not targetPos then
				targetPos = computeFallbackPosition(floorTopY)
			end

			if targetPos then
				lastPreviewPos = targetPos
				local valid = isClientSpotValid(targetPos, ownPlot, ownBase, orbCount, maxOrbs)
				local color = if valid then PREVIEW_GREEN else PREVIEW_RED

				if previewRig.Model.Parent ~= ensureFxFolder() then
					previewRig.Model.Parent = ensureFxFolder()
				end

				local pulse = 1 + 0.05 * math.sin(animClock * 5.2)
				local bob = math.sin(animClock * 4.0) * 0.14
				local ringY = floorTopY + 0.06
				local ghostY = floorTopY + 1.05 + bob

				previewRig.OuterRing.Color = color
				previewRig.OuterRing.Size = Vector3.new(0.08, 3.2 * pulse, 3.2 * pulse)
				previewRig.OuterRing.CFrame = CFrame.new(targetPos.X, ringY, targetPos.Z) * CFrame.Angles(0, 0, math.pi * 0.5)

				previewRig.InnerDisc.Color = color
				previewRig.InnerDisc.Size = Vector3.new(0.05, 2.45 * pulse, 2.45 * pulse)
				previewRig.InnerDisc.CFrame = CFrame.new(targetPos.X, ringY + 0.02, targetPos.Z) * CFrame.Angles(0, 0, math.pi * 0.5)

				previewRig.GhostOuter.Color = color
				previewRig.GhostOuter.Size = Vector3.one * (1.58 * pulse)
				previewRig.GhostOuter.CFrame = CFrame.new(targetPos.X, ghostY, targetPos.Z)

				previewRig.GhostCore.Color = color:Lerp(Color3.new(1, 1, 1), 0.55)
				previewRig.GhostCore.CFrame = CFrame.new(targetPos.X, ghostY, targetPos.Z)

				previewRig.Light.Color = color
			else
				lastPreviewPos = nil
				if previewRig.Model.Parent then
					previewRig.Model.Parent = nil
				end
			end
		else
			lastPreviewPos = nil
			if capsule.Visible then
				capsule.Visible = false
			end
			if previewRig.Model.Parent then
				previewRig.Model.Parent = nil
			end
		end

		-- 2) Animate all active Incubating Orbs across all plots
		for orb, vis in activeVisuals do
			if not orb.Parent or not vis.CoreModel.Parent or not vis.LabelRig.Anchor.Parent then
				destroyOrbVisual(orb)
				continue
			end

			local anchorPos = vis.Anchor.Position
			if (anchorPos - camPos).Magnitude > ANIM_CULL_DIST then
				continue
			end

			local rig = vis.LabelRig
			local sinceSync = math.max(0, animClock - vis.LastServerSyncClock)
			local remaining = math.clamp(vis.LastServerRemaining - sinceSync * speed, 0, vis.Duration)
			local progress = math.clamp(1 - (remaining / vis.Duration), 0, 1)
			local isReady = vis.State == "Ready" or remaining <= 0.001
			local isUrgent = (not isReady) and (remaining <= 10)

			-- Placement pop-in (0.35s): 0.2x -> 1.0x Back overshoot + lively landing hop
			local placeScaleMult = 1.0
			local placeHopY = 0
			if vis.PlaceAnimStart then
				local pElapsed = animClock - vis.PlaceAnimStart
				if pElapsed >= PLACE_ANIM_DURATION then
					vis.PlaceAnimStart = nil
				else
					local t = math.clamp(pElapsed / PLACE_ANIM_DURATION, 0, 1)
					local eased = easeOutBack(t)
					placeScaleMult = math.max(0.15, 0.2 + 0.8 * eased)
					placeHopY = math.sin(t * math.pi) * 0.72
				end
			end

			local baseScale: number
			local animScaleMult = 1.0
			local offsetY = 0
			local tiltX = 0
			local tiltZ = 0
			local rotSpeed = 0.55

			if isReady then
				-- Energetic ready-to-hatch hopping + squash-and-stretch + bright sparkles
				applySparkMode(vis, "Ready")
				baseScale = vis.EndScale
				rotSpeed = 1.15

				local hopCycle = animClock * 2.5 + vis.PhaseOffset
				local u = hopCycle - math.floor(hopCycle)
				local parabola = 4 * u * (1 - u) -- 0 -> 1 -> 0 crisp bounce
				offsetY = parabola * 0.92
				-- Subtle pop stretch at peak & gentle squash at landing
				animScaleMult = 1 + (parabola - 0.35) * 0.08
				tiltZ = math.sin(hopCycle * math.pi) * math.rad(10)

				local readyText = "✨ READY! (E) ✨"
				if vis.LastStatusText ~= readyText then
					vis.LastStatusText = readyText
					rig.StatusLabel.Text = readyText
				end
				local pulse01 = 0.5 + 0.5 * math.sin(animClock * 6.5 + vis.PhaseOffset)
				rig.StatusLabel.TextColor3 = READY_GREEN:Lerp(READY_GOLD, pulse01)
				rig.StatusScale.Scale = 0.96 + 0.08 * pulse01
			else
				baseScale = vis.StartScale + (vis.EndScale - vis.StartScale) * progress

				if isShower then
					applySparkMode(vis, "Boost")
					rotSpeed = 3.0
				elseif isUrgent then
					applySparkMode(vis, "Urgent")
					rotSpeed = 1.05
				else
					applySparkMode(vis, "Normal")
					rotSpeed = 0.55
				end

				-- Alive breathing pulse + gentle side-to-side sway (livelier in final 10s or during x30)
				local breathFreq = if isShower then 6.2 elseif isUrgent then 5.2 else 2.8
				local breathAmp = if isShower then 0.065 elseif isUrgent then 0.055 else 0.032
				local rockFreq = if isShower then 5.0 elseif isUrgent then 4.4 else 2.1
				local rockAmp = if isShower then math.rad(9) elseif isUrgent then math.rad(8.5) else math.rad(4.2)

				animScaleMult = 1 + math.sin(animClock * breathFreq + vis.PhaseOffset) * breathAmp
				tiltZ = math.sin(animClock * rockFreq + vis.PhaseOffset) * rockAmp
				tiltX = math.cos(animClock * rockFreq * 0.82 + vis.PhaseOffset) * (rockAmp * 0.5)
				offsetY = (math.sin(animClock * breathFreq * 0.85 + vis.PhaseOffset) * 0.5 + 0.5) * (if isUrgent then 0.24 else 0.14)

				local timeStr = formatTime(remaining)
				local statusText = if isShower
					then string.format('%s <font color="#FFD43B">⚡x30</font>', timeStr)
					else timeStr
				if vis.LastStatusText ~= statusText then
					vis.LastStatusText = statusText
					rig.StatusLabel.Text = statusText
				end
				rig.StatusLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
				rig.StatusScale.Scale = if isShower then (0.98 + 0.04 * math.sin(animClock * 9 + vis.PhaseOffset)) else 1.0
			end

			local finalScale = math.max(0.08, baseScale * animScaleMult * placeScaleMult)
			if math.abs(finalScale - vis.LastScale) > 0.002 then
				vis.LastScale = finalScale
				vis.CoreModel:ScaleTo(finalScale)
			end

			vis.Angle += clampedDt * rotSpeed
			local coreY = vis.FloorTopY + 0.24 + vis.BaseHalfHeight * finalScale + offsetY + placeHopY

			vis.CoreModel:PivotTo(
				CFrame.new(anchorPos.X, coreY, anchorPos.Z)
					* CFrame.Angles(0, vis.Angle, 0)
					* CFrame.Angles(tiltX, 0, tiltZ)
			)

			-- Gently pulse the ground ring to match orb scale
			local ringDiam = math.clamp(1.75 * finalScale, 1.2, 3.2)
			vis.GroundRing.Size = Vector3.new(0.06, ringDiam, ringDiam)

			-- Keep unrotated 3D BillboardGui cleanly above the top of the orb
			local topOfOrbY = coreY + vis.BaseHalfHeight * finalScale
			rig.Anchor.CFrame = CFrame.new(anchorPos.X, topOfOrbY + 1.45, anchorPos.Z)
		end
	end)
end

return IncubatorVisuals
