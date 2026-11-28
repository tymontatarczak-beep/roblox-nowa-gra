--!strict
-- Server-authoritative system for Goobers living & walking inside each player's base (Plot_1..Plot_6/ActiveGoobers):
-- 1) Placing a held Goober into the player's own base (PlaceGoober RemoteEvent) & unequipping exclusively via GUI (UnequipGobblerRequest).
-- 2) Safe interior bounds AI (Idle -> Walk -> Idle) strictly inside the fences, plus Celebrate state on egg hatch.
-- 3) Player CashPerSec attribute & exact 1.0s passive Cash payout loop (with Index & 2x Cash Gamepass multipliers).
-- 4) Full cleanup on PlayerRemoving or plot release.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))
local BaseUpgradeConfig = require(Shared:WaitForChild("BaseUpgradeConfig"))
local CoreInventory = require(script.Parent.CoreInventory)
local HeldItem = require(script.Parent.HeldItem)
local Remotes = require(script.Parent.Remotes)

local GOOBER_BASE_SCALE = 1.32
local PLOT_SAFE_MARGIN = 3.5
local PLAYER_PLOT_GRACE = 2.0
local IDLE_TIME_MIN = 1.5
local IDLE_TIME_MAX = 3.8
local WALK_DIST_MIN = 5.0
local WALK_DIST_MAX = 16.0
local WALK_SPEED_MIN = 5.5
local WALK_SPEED_MAX = 7.5
local CELEBRATE_DURATION = 2.8
local AI_TICK_INTERVAL = 0.1
local INCOME_INTERVAL = 1.0
local MAX_PICKUP_DIST = 16

type PlotBounds = {
	Plot: Model,
	Base: BasePart,
	FloorTopY: number,
	FullMinX: number,
	FullMaxX: number,
	FullMinZ: number,
	FullMaxZ: number,
	SafeMinX: number,
	SafeMaxX: number,
	SafeMinZ: number,
	SafeMaxZ: number,
}

type ActiveGooberEntry = {
	Model: Model,
	OwnerUserId: number,
	Plot: Model,
	Bounds: PlotBounds,
	ExtraMargin: number,
	Item: CoreInventory.CoreItem,
	StandY: number,
	State: "Idle" | "Walk" | "Celebrate",
	AnchorPos: Vector3,
	TargetPos: Vector3,
	Yaw: number,
	WalkSpeed: number,
	IdleUntil: number,
	CelebrateUntil: number,
	CelebrateTargetPos: Vector3?,
}

local BaseGoobers = {}

local rng = Random.new()
local plotBoundsByModel: { [Model]: PlotBounds } = {}
local activeEntries: { [Model]: ActiveGooberEntry } = {}
local lastActiveByUserId: { [number]: { CoreInventory.CoreItem } } = {}
local leavingByUserId: { [number]: boolean } = {}
local lastNoticeByPlayer: { [Player]: number } = {}
local lastEquipBestByPlayer: { [Player]: number } = {}
local cashRemainderByPlayer: { [Player]: number } = {}
local nextCelebrateId = 0
local initialized = false

local noticeRemote: RemoteEvent? = nil

local function sendNoticeThrottled(player: Player, message: string)
	if not noticeRemote or not player.Parent then
		return
	end
	local now = os.clock()
	if now - (lastNoticeByPlayer[player] or 0) < 1.2 then
		return
	end
	lastNoticeByPlayer[player] = now
	noticeRemote:FireClient(player, message)
end

local function computePlotBounds(plot: Model, forceRefresh: boolean?): PlotBounds?
	if not forceRefresh then
		local cached = plotBoundsByModel[plot]
		if cached and cached.Base.Parent then
			return cached
		end
	end

	local base = plot.PrimaryPart or plot:FindFirstChild("Base")
	if not (base and base:IsA("BasePart")) then
		return nil
	end

	-- Compute exact world-space AABB from all 4 local corners so rotated & lengthened plots are always accurate.
	local halfX = base.Size.X * 0.5
	local halfZ = base.Size.Z * 0.5
	local cf = base.CFrame
	local c1 = cf:PointToWorldSpace(Vector3.new(-halfX, 0, -halfZ))
	local c2 = cf:PointToWorldSpace(Vector3.new(halfX, 0, -halfZ))
	local c3 = cf:PointToWorldSpace(Vector3.new(-halfX, 0, halfZ))
	local c4 = cf:PointToWorldSpace(Vector3.new(halfX, 0, halfZ))

	local minX = math.min(c1.X, c2.X, c3.X, c4.X)
	local maxX = math.max(c1.X, c2.X, c3.X, c4.X)
	local minZ = math.min(c1.Z, c2.Z, c3.Z, c4.Z)
	local maxZ = math.max(c1.Z, c2.Z, c3.Z, c4.Z)
	local floorTopY = base.Position.Y + base.Size.Y * 0.5

	local bounds: PlotBounds = {
		Plot = plot,
		Base = base,
		FloorTopY = floorTopY,
		FullMinX = minX,
		FullMaxX = maxX,
		FullMinZ = minZ,
		FullMaxZ = maxZ,
		SafeMinX = minX + PLOT_SAFE_MARGIN,
		SafeMaxX = maxX - PLOT_SAFE_MARGIN,
		SafeMinZ = minZ + PLOT_SAFE_MARGIN,
		SafeMaxZ = maxZ - PLOT_SAFE_MARGIN,
	}

	plotBoundsByModel[plot] = bounds
	return bounds
end

-- Refreshes cached world bounds after a plot is upgraded / lengthened and updates all active Goobers on it.
function BaseGoobers.RefreshPlotBounds(plot: Model)
	local newBounds = computePlotBounds(plot, true)
	if not newBounds then
		return
	end
	for _, entry in activeEntries do
		if entry.Plot == plot then
			entry.Bounds = newBounds
		end
	end
end

local function getOrCreateActiveFolder(plot: Model): Folder
	local existing = plot:FindFirstChild("ActiveGoobers")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "ActiveGoobers"
	folder.Parent = plot
	return folder
end

local function getPlayerPlot(player: Player): Model?
	local plotsFolder = workspace:FindFirstChild("PlotSpawns")
	if not plotsFolder then
		return nil
	end

	local plotIndex = player:GetAttribute("AssignedPlotIndex")
	if type(plotIndex) == "number" then
		local plot = plotsFolder:FindFirstChild("Plot_" .. tostring(plotIndex))
		if plot and plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot
		end
	end

	for _, child in plotsFolder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
			return child
		end
	end

	return nil
end

local function isPositionInsidePlot(pos: Vector3, bounds: PlotBounds, grace: number): boolean
	return pos.X >= (bounds.FullMinX - grace)
		and pos.X <= (bounds.FullMaxX + grace)
		and pos.Z >= (bounds.FullMinZ - grace)
		and pos.Z <= (bounds.FullMaxZ + grace)
end

local function clampToSafeInterior(x: number, z: number, standY: number, bounds: PlotBounds, extraMargin: number?): Vector3
	local pad = math.max(0, extraMargin or 0)
	local minX = math.min(bounds.SafeMinX + pad, (bounds.SafeMinX + bounds.SafeMaxX) * 0.5)
	local maxX = math.max(bounds.SafeMaxX - pad, (bounds.SafeMinX + bounds.SafeMaxX) * 0.5)
	local minZ = math.min(bounds.SafeMinZ + pad, (bounds.SafeMinZ + bounds.SafeMaxZ) * 0.5)
	local maxZ = math.max(bounds.SafeMaxZ - pad, (bounds.SafeMinZ + bounds.SafeMaxZ) * 0.5)
	local cx = math.clamp(x, minX, maxX)
	local cz = math.clamp(z, minZ, maxZ)
	return Vector3.new(cx, standY, cz)
end

-- Computes Y rotation angle so the Goober's -Z front face looks toward (dx, dz).
local function yawToward(dx: number, dz: number, fallback: number): number
	if dx * dx + dz * dz < 1e-6 then
		return fallback
	end
	return math.atan2(-dx, -dz)
end

local function lerpAngle(a: number, b: number, alpha: number): number
	local diff = ((b - a + math.pi) % (math.pi * 2)) - math.pi
	return a + diff * alpha
end

local function pickNextWalkTarget(currentPos: Vector3, standY: number, bounds: PlotBounds, extraMargin: number?): Vector3
	local pad = math.max(0, extraMargin or 0)
	local minX = math.min(bounds.SafeMinX + pad, (bounds.SafeMinX + bounds.SafeMaxX) * 0.5)
	local maxX = math.max(bounds.SafeMaxX - pad, (bounds.SafeMinX + bounds.SafeMaxX) * 0.5)
	local minZ = math.min(bounds.SafeMinZ + pad, (bounds.SafeMinZ + bounds.SafeMaxZ) * 0.5)
	local maxZ = math.max(bounds.SafeMaxZ - pad, (bounds.SafeMinZ + bounds.SafeMaxZ) * 0.5)

	for _ = 1, 12 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(WALK_DIST_MIN, WALK_DIST_MAX)
		local tx = currentPos.X + math.cos(angle) * dist
		local tz = currentPos.Z + math.sin(angle) * dist
		if tx >= minX and tx <= maxX and tz >= minZ and tz <= maxZ then
			return Vector3.new(tx, standY, tz)
		end
	end

	-- Fallback: random point anywhere inside safe interior
	local rx = rng:NextNumber(minX, maxX)
	local rz = rng:NextNumber(minZ, maxZ)
	return Vector3.new(rx, standY, rz)
end

local function recalculatePlayerCashPerSec(player: Player)
	if not player.Parent then
		return
	end
	local plot = getPlayerPlot(player)
	if not plot then
		player:SetAttribute("CashPerSec", 0)
		return
	end

	local folder = plot:FindFirstChild("ActiveGoobers")
	if not folder then
		player:SetAttribute("CashPerSec", 0)
		return
	end

	local total = 0
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			local cps = child:GetAttribute("CashPerSec")
			if type(cps) == "number" and cps > 0 then
				total += cps
			end
		end
	end

	player:SetAttribute("CashPerSec", total)
end

local function clearPlotGoobers(plot: Model)
	local folder = plot:FindFirstChild("ActiveGoobers")
	if not folder then
		return
	end
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			activeEntries[child] = nil
			child:Destroy()
		end
	end
end

local function addInfoBillboard(
	primary: BasePart,
	displayName: string,
	rarity: MeteorConfig.Rarity,
	weightKg: number,
	cashPerSec: number,
	topOffset: number
)
	local bb = Instance.new("BillboardGui")
	bb.Name = "GooberInfoBillboard"
	bb.Adornee = primary
	bb.Size = UDim2.fromOffset(186, 62)
	bb.StudsOffsetWorldSpace = Vector3.new(0, topOffset + 0.95, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 28 + math.max(0, topOffset - 1.5) * 3
	bb.ResetOnSpawn = false

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.Position = UDim2.fromScale(0, 0)
	nameLabel.Size = UDim2.fromScale(1, 0.38)
	nameLabel.BackgroundTransparency = 1
	nameLabel.BorderSizePixel = 0
	nameLabel.Font = Enum.Font.FredokaOne
	nameLabel.Text = displayName
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = MeteorConfig.GetRarityColor(rarity):Lerp(Color3.new(1, 1, 1), 0.14)
	nameLabel.ZIndex = 2
	nameLabel.Parent = bb

	local nameStroke = Instance.new("UIStroke")
	nameStroke.Color = if rarity == "Eternal"
		then Color3.fromRGB(36, 12, 74)
		elseif rarity == "Secret" then Color3.fromRGB(10, 12, 18)
		elseif rarity == "Cosmic" then Color3.fromRGB(48, 8, 118)
		elseif rarity == "Mythic" then Color3.fromRGB(92, 10, 20)
		else Color3.fromRGB(10, 12, 18)
	nameStroke.Thickness = if rarity == "Eternal" then 4.0 elseif rarity == "Secret" then 3.8 elseif rarity == "Cosmic" then 3.5 elseif rarity == "Mythic" then 3.2 else 2.8
	nameStroke.LineJoinMode = Enum.LineJoinMode.Round
	nameStroke.Parent = nameLabel

	if rarity == "Eternal" then
		nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		local eternalGrad = Instance.new("UIGradient")
		eternalGrad.Rotation = 90
		eternalGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(112, 255, 236)),
			ColorSequenceKeypoint.new(0.48, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(214, 118, 255)),
		})
		eternalGrad.Parent = nameLabel
	elseif rarity == "Secret" then
		nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		local secretGrad = Instance.new("UIGradient")
		secretGrad.Rotation = 90
		secretGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(238, 244, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(218, 230, 248)),
		})
		secretGrad.Parent = nameLabel
	end

	local weightLabel = Instance.new("TextLabel")
	weightLabel.Name = "WeightLabel"
	weightLabel.Position = UDim2.fromScale(0, 0.36)
	weightLabel.Size = UDim2.fromScale(1, 0.31)
	weightLabel.BackgroundTransparency = 1
	weightLabel.BorderSizePixel = 0
	weightLabel.Font = Enum.Font.FredokaOne
	weightLabel.Text = ZoneConfig.FormatWeightKg(weightKg)
	weightLabel.TextScaled = true
	weightLabel.TextColor3 = Color3.fromRGB(255, 232, 118)
	weightLabel.ZIndex = 2
	weightLabel.Parent = bb

	local weightStroke = Instance.new("UIStroke")
	weightStroke.Color = Color3.fromRGB(10, 12, 18)
	weightStroke.Thickness = 2.5
	weightStroke.LineJoinMode = Enum.LineJoinMode.Round
	weightStroke.Parent = weightLabel

	local cashLabel = Instance.new("TextLabel")
	cashLabel.Name = "CashLabel"
	cashLabel.Position = UDim2.fromScale(0, 0.67)
	cashLabel.Size = UDim2.fromScale(1, 0.33)
	cashLabel.BackgroundTransparency = 1
	cashLabel.BorderSizePixel = 0
	cashLabel.Font = Enum.Font.FredokaOne
	cashLabel.Text = GooberConfig.FormatCashPerSec(cashPerSec)
	cashLabel.TextScaled = true
	cashLabel.TextColor3 = Color3.fromRGB(92, 255, 112)
	cashLabel.ZIndex = 2
	cashLabel.Parent = bb

	local cashStroke = Instance.new("UIStroke")
	cashStroke.Color = Color3.fromRGB(10, 12, 18)
	cashStroke.Thickness = 2.8
	cashStroke.LineJoinMode = Enum.LineJoinMode.Round
	cashStroke.Parent = cashLabel

	bb.Parent = primary
end

local function spawnGooberInPlot(
	player: Player,
	plot: Model,
	bounds: PlotBounds,
	item: CoreInventory.CoreItem,
	desiredWorldPos: Vector3?,
	lookFromPos: Vector3?
): Model?
	local activeFolder = getOrCreateActiveFolder(plot)

	-- Build 3D Goober model scaled proportionally to hatched WeightKg (SizeLevel * ZoneWeightMult)
	local gooberScale = GOOBER_BASE_SCALE * ZoneConfig.GetGooberVisualScale(item.SizeLevel, item.ZoneIndex)
	local model = GooberConfig.BuildGoober(item.ZoneIndex, item.MeteorId, gooberScale, true, item.MeteorType)
	local primary = model.PrimaryPart
	if not primary then
		model:Destroy()
		return nil
	end

	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = (desc == primary)
		end
	end

	-- Compute exact standing height so feet rest flush on the plot floor (zero sinking or floating)
	local pivot = model:GetPivot()
	local bbCFrame, bbSize = model:GetBoundingBox()
	local minY = bbCFrame.Position.Y - bbSize.Y * 0.5
	local maxY = bbCFrame.Position.Y + bbSize.Y * 0.5
	local pivotToBottom = pivot.Position.Y - minY
	local pivotToTop = maxY - pivot.Position.Y
	local standY = bounds.FloorTopY + pivotToBottom
	local extraMargin = math.max(0, math.max(bbSize.X, bbSize.Z) * 0.45 - 1.0)

	-- Determine initial spawn position clamped inside safe interior
	local spawnX: number
	local spawnZ: number
	if desiredWorldPos and isPositionInsidePlot(desiredWorldPos, bounds, 1.0) then
		spawnX = desiredWorldPos.X
		spawnZ = desiredWorldPos.Z
	else
		local pad = math.max(0, extraMargin)
		local minX = math.min(bounds.SafeMinX + pad, (bounds.SafeMinX + bounds.SafeMaxX) * 0.5)
		local maxX = math.max(bounds.SafeMaxX - pad, (bounds.SafeMinX + bounds.SafeMaxX) * 0.5)
		local minZ = math.min(bounds.SafeMinZ + pad, (bounds.SafeMinZ + bounds.SafeMaxZ) * 0.5)
		local maxZ = math.max(bounds.SafeMaxZ - pad, (bounds.SafeMinZ + bounds.SafeMaxZ) * 0.5)
		spawnX = rng:NextNumber(minX, maxX)
		spawnZ = rng:NextNumber(minZ, maxZ)
	end

	local spawnPos = clampToSafeInterior(spawnX, spawnZ, standY, bounds, extraMargin)
	local initialYaw = if lookFromPos
		then yawToward(lookFromPos.X - spawnPos.X, lookFromPos.Z - spawnPos.Z, rng:NextNumber(-math.pi, math.pi))
		else rng:NextNumber(-math.pi, math.pi)

	local displayName = item.Name or GooberConfig.GetDisplayName(item.ZoneIndex, item.MeteorId, item.MeteorType)
	local cashPerSec = item.CashPerSec
		or GooberConfig.CalculateCashPerSec(item.ZoneIndex, item.Rarity, item.SizeLevel, item.MeteorType)
	local weightKg = GooberConfig.CalculateWeightKg(item.SizeLevel, item.ZoneIndex)

	model.Name = "Goober_" .. item.Id
	model:PivotTo(CFrame.new(spawnPos) * CFrame.Angles(0, initialYaw, 0))

	model:SetAttribute("GooberId", item.Id)
	model:SetAttribute("GooberName", displayName)
	model:SetAttribute("MeteorId", item.MeteorId)
	model:SetAttribute("MeteorType", item.MeteorType)
	model:SetAttribute("Rarity", item.Rarity)
	model:SetAttribute("ZoneIndex", item.ZoneIndex)
	model:SetAttribute("SizeLevel", item.SizeLevel)
	model:SetAttribute("WeightKg", weightKg)
	model:SetAttribute("CashPerSec", cashPerSec)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("PlotName", plot.Name)
	model:SetAttribute("State", "Idle")
	model:SetAttribute("AnchorPos", spawnPos)
	model:SetAttribute("TargetPos", spawnPos)
	model:SetAttribute("Yaw", initialYaw)
	model:SetAttribute("WalkSpeed", WALK_SPEED_MIN)
	model:SetAttribute("TopOffset", pivotToTop)

	addInfoBillboard(primary, displayName, item.Rarity, weightKg, cashPerSec, pivotToTop)

	model.Parent = activeFolder

	local entry: ActiveGooberEntry = {
		Model = model,
		OwnerUserId = player.UserId,
		Plot = plot,
		Bounds = bounds,
		ExtraMargin = extraMargin,
		Item = item,
		StandY = standY,
		State = "Idle",
		AnchorPos = spawnPos,
		TargetPos = spawnPos,
		Yaw = initialYaw,
		WalkSpeed = rng:NextNumber(WALK_SPEED_MIN, WALK_SPEED_MAX),
		IdleUntil = os.clock() + rng:NextNumber(0.9, 2.0),
		CelebrateUntil = 0,
		CelebrateTargetPos = nil,
	}
	activeEntries[model] = entry
	return model
end

local function handlePlaceGoober(player: Player, gooberId: any, desiredWorldPos: any)
	if type(gooberId) ~= "string" or gooberId == "" then
		return
	end

	-- Block during Carry Mode or Training
	if player:GetAttribute("CarriedRockZone") ~= nil or player:GetAttribute("IsTraining") == true then
		return
	end

	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (hrp and hrp:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return
	end

	-- Validate player owns this Goober
	local existingItem = CoreInventory.GetById(player, gooberId)
	if not existingItem or existingItem.ItemKind ~= "Goober" then
		return
	end

	local plot = getPlayerPlot(player)
	local bounds = plot and computePlotBounds(plot)
	if not (plot and bounds) then
		sendNoticeThrottled(player, '🏠 Go to your <font color="#52FF7A">Base</font> to place Goobers! 🐾')
		return
	end

	-- Player must be standing in their own base (or clicking inside their own base while near it)
	local playerInBase = isPositionInsidePlot(hrp.Position, bounds, PLAYER_PLOT_GRACE)
	local clickedInBase = typeof(desiredWorldPos) == "Vector3"
		and isPositionInsidePlot(desiredWorldPos :: Vector3, bounds, 0.5)
		and ((desiredWorldPos :: Vector3) - hrp.Position).Magnitude <= 32

	if not playerInBase and not clickedInBase then
		sendNoticeThrottled(player, '🏠 Go to your <font color="#52FF7A">Base</font> to place Goobers! 🐾')
		return
	end

	local activeFolder = getOrCreateActiveFolder(plot)
	local currentCount = 0
	for _, child in activeFolder:GetChildren() do
		if child:IsA("Model") then
			currentCount += 1
		end
	end

	local rawBaseLevel = player:GetAttribute("BaseLevel")
	local baseLevel = if type(rawBaseLevel) == "number" then rawBaseLevel else 1
	local maxGobblers = BaseUpgradeConfig.GetMaxGobblers(baseLevel)

	if currentCount >= maxGobblers then
		if baseLevel < BaseUpgradeConfig.MAX_LEVEL then
			sendNoticeThrottled(
				player,
				string.format(
					'⚠️ Pen full! (<font color="#FFD43B">%d/%d Gobblers</font>) — Upgrade your Pen!',
					currentCount,
					maxGobblers
				)
			)
		else
			sendNoticeThrottled(
				player,
				string.format(
					'⚠️ Pen full! (<font color="#FFD43B">%d/%d Gobblers</font>) Unequip a Gobbler in Active Gobblers first!',
					currentCount,
					maxGobblers
				)
			)
		end
		return
	end

	-- Atomically remove from inventory & hand
	local removed = CoreInventory.RemoveGooberById(player, gooberId)
	if not removed then
		return
	end
	HeldItem.ClearIfHolding(player, gooberId)

	local spawnTarget = if typeof(desiredWorldPos) == "Vector3" and isPositionInsidePlot(desiredWorldPos :: Vector3, bounds, 1.0)
		then desiredWorldPos :: Vector3
		else hrp.Position + hrp.CFrame.LookVector * 3.5

	local spawned = spawnGooberInPlot(player, plot, bounds, removed, spawnTarget, hrp.Position)
	if not spawned then
		CoreInventory.RestoreGoober(player, removed)
		return
	end

	recalculatePlayerCashPerSec(player)
end

local function handleUnequipGobbler(player: Player, gooberId: any)
	if type(gooberId) ~= "string" or gooberId == "" then
		return
	end

	local plot = getPlayerPlot(player)
	if not plot then
		return
	end

	local targetModel: Model? = nil
	local targetEntry: ActiveGooberEntry? = nil
	for model, entry in activeEntries do
		if entry.OwnerUserId == player.UserId and entry.Plot == plot and entry.Item.Id == gooberId and model.Parent then
			targetModel = model
			targetEntry = entry
			break
		end
	end

	if not (targetModel and targetEntry) then
		return
	end

	local restored, err = CoreInventory.RestoreGoober(player, targetEntry.Item)
	if not restored then
		if err == "InventoryFull" then
			sendNoticeThrottled(player, '🎒 Bag Full! <font color="#FF6B6B">Make room in your bag</font> first! ✨')
		end
		return
	end

	activeEntries[targetModel] = nil
	targetModel:Destroy()
	recalculatePlayerCashPerSec(player)
end

type EquipCandidate = {
	Item: CoreInventory.CoreItem,
	CashPerSec: number,
	IsActive: boolean,
	Entry: ActiveGooberEntry?,
}

local function handleEquipBest(player: Player)
	local now = os.clock()
	if now - (lastEquipBestByPlayer[player] or 0) < 0.35 then
		return
	end
	lastEquipBestByPlayer[player] = now

	local plot = getPlayerPlot(player)
	local bounds = plot and computePlotBounds(plot)
	if not (plot and bounds) then
		return
	end

	local rawBaseLevel = player:GetAttribute("BaseLevel")
	local baseLevel = if type(rawBaseLevel) == "number" then rawBaseLevel else 1
	local maxGobblers = BaseUpgradeConfig.GetMaxGobblers(baseLevel)

	-- Collect all Gobblers (both active in pen and stored in inventory)
	local candidates: { EquipCandidate } = {}
	local activeById: { [string]: ActiveGooberEntry } = {}

	for model, entry in activeEntries do
		if entry.OwnerUserId == player.UserId and entry.Plot == plot and model.Parent then
			local cps = entry.Item.CashPerSec
				or GooberConfig.CalculateCashPerSec(
					entry.Item.ZoneIndex,
					entry.Item.Rarity,
					entry.Item.SizeLevel,
					entry.Item.MeteorType
				)
			activeById[entry.Item.Id] = entry
			table.insert(candidates, {
				Item = entry.Item,
				CashPerSec = cps,
				IsActive = true,
				Entry = entry,
			})
		end
	end

	for _, item in CoreInventory.GetAll(player) do
		if item.ItemKind == "Goober" and not activeById[item.Id] then
			local cps = item.CashPerSec
				or GooberConfig.CalculateCashPerSec(item.ZoneIndex, item.Rarity, item.SizeLevel, item.MeteorType)
			table.insert(candidates, {
				Item = item,
				CashPerSec = cps,
				IsActive = false,
				Entry = nil,
			})
		end
	end

	if #candidates == 0 then
		if noticeRemote then
			noticeRemote:FireClient(player, '🐾 You have no Gobblers yet! <font color="#FFD43B">Hatch an Orb</font> first!')
		end
		return
	end

	-- Sort descending by CashPerSec, then SizeLevel, preferring already-active on exact ties to avoid pointless respawns
	table.sort(candidates, function(a: EquipCandidate, b: EquipCandidate)
		if a.CashPerSec ~= b.CashPerSec then
			return a.CashPerSec > b.CashPerSec
		end
		if a.Item.SizeLevel ~= b.Item.SizeLevel then
			return a.Item.SizeLevel > b.Item.SizeLevel
		end
		if a.IsActive ~= b.IsActive then
			return a.IsActive
		end
		return a.Item.Id < b.Item.Id
	end)

	local topCount = math.min(maxGobblers, #candidates)
	local desiredIds: { [string]: boolean } = {}
	local equipIds: { string } = {}
	for i = 1, topCount do
		local c = candidates[i]
		desiredIds[c.Item.Id] = true
		if not c.IsActive then
			table.insert(equipIds, c.Item.Id)
		end
	end

	local toUnequip: { ActiveGooberEntry } = {}
	for id, entry in activeById do
		if not desiredIds[id] then
			table.insert(toUnequip, entry)
		end
	end

	-- Best set is already 100% equipped — skip unnecessary respawn
	if #toUnequip == 0 and #equipIds == 0 then
		if noticeRemote then
			noticeRemote:FireClient(player, "✅ Your best Gobblers are already equipped!")
		end
		return
	end

	-- Step 1: Remove incoming best Gobblers from inventory first so bag space is freed before restoring weaker ones
	local removedForEquip = if #equipIds > 0 then CoreInventory.RemoveBatchByIds(player, equipIds, "Goober") else {}
	for _, item in removedForEquip do
		HeldItem.ClearIfHolding(player, item.Id)
	end

	-- Step 2: Return weaker active Gobblers to inventory
	for _, entry in toUnequip do
		local restored = CoreInventory.RestoreGoober(player, entry.Item)
		if restored then
			activeEntries[entry.Model] = nil
			entry.Model:Destroy()
		end
	end

	-- Step 3: Spawn the newly equipped best Gobblers in the pen
	for _, item in removedForEquip do
		local spawned = spawnGooberInPlot(player, plot, bounds, item, nil, nil)
		if not spawned then
			CoreInventory.RestoreGoober(player, item)
		end
	end

	recalculatePlayerCashPerSec(player)

	if noticeRemote then
		noticeRemote:FireClient(player, '✨ <font color="#52FF7A">Equipped Best</font> Gobblers! 🚀')
	end
end

local function collectActiveItemsForUserId(userId: number): { CoreInventory.CoreItem }
	local items: { CoreInventory.CoreItem } = {}
	for model, entry in activeEntries do
		if entry.OwnerUserId == userId and model.Parent then
			table.insert(items, {
				Id = entry.Item.Id,
				ItemKind = "Goober",
				ZoneIndex = entry.Item.ZoneIndex,
				MeteorId = entry.Item.MeteorId,
				MeteorType = entry.Item.MeteorType,
				Rarity = entry.Item.Rarity,
				SizeLevel = entry.Item.SizeLevel,
				Name = entry.Item.Name,
				CashPerSec = entry.Item.CashPerSec,
			})
		end
	end
	return items
end

-- Race-safe snapshot of active Gobblers for DataStore persistence.
function BaseGoobers.GetActiveItemsForSave(player: Player): { CoreInventory.CoreItem }
	local uid = player.UserId
	if leavingByUserId[uid] then
		return lastActiveByUserId[uid] or {}
	end
	return collectActiveItemsForUserId(uid)
end

-- Restores saved active Gobblers onto the player's plot on join (overflow falls back to inventory).
function BaseGoobers.RestoreActiveItems(player: Player, items: { CoreInventory.CoreItem })
	if #items == 0 or not player.Parent then
		return
	end
	task.spawn(function()
		local deadline = os.clock() + 15
		while player.Parent and not leavingByUserId[player.UserId] and os.clock() < deadline do
			local plot = getPlayerPlot(player)
			local bounds = plot and computePlotBounds(plot, true)
			if plot and bounds then
				local rawBaseLevel = player:GetAttribute("BaseLevel")
				local baseLevel = if type(rawBaseLevel) == "number" then rawBaseLevel else 1
				local maxGobblers = BaseUpgradeConfig.GetMaxGobblers(baseLevel)

				local activeFolder = getOrCreateActiveFolder(plot)
				local currentCount = 0
				for _, child in activeFolder:GetChildren() do
					if child:IsA("Model") then
						currentCount += 1
					end
				end

				for _, item in items do
					if not player.Parent or leavingByUserId[player.UserId] then
						return
					end
					if currentCount < maxGobblers then
						local spawned = spawnGooberInPlot(player, plot, bounds, item, nil, nil)
						if spawned then
							currentCount += 1
						else
							CoreInventory.RestoreLoadedItems(player, { item })
						end
					else
						CoreInventory.RestoreLoadedItems(player, { item })
					end
				end

				recalculatePlayerCashPerSec(player)
				return
			end
			task.wait(0.15)
		end
	end)
end

-- Switches all Goobers currently standing in the given plot into "Celebrate" state.
function BaseGoobers.CelebratePlot(plot: Model?, padPos: Vector3, durationOverride: number?)
	if not plot then
		return
	end

	nextCelebrateId += 1
	local now = os.clock()
	local duration = if type(durationOverride) == "number" and durationOverride > 0 then durationOverride else CELEBRATE_DURATION
	local celebrateUntil = now + duration

	for model, entry in activeEntries do
		if entry.Plot == plot and model.Parent then
			entry.State = "Celebrate"
			entry.CelebrateUntil = celebrateUntil
			entry.CelebrateTargetPos = padPos
			entry.TargetPos = entry.AnchorPos
			entry.Yaw = yawToward(padPos.X - entry.AnchorPos.X, padPos.Z - entry.AnchorPos.Z, entry.Yaw)

			model:SetAttribute("CelebrateTargetPos", padPos)
			model:SetAttribute("CelebrateId", nextCelebrateId)
			model:SetAttribute("TargetPos", entry.AnchorPos)
			model:SetAttribute("Yaw", entry.Yaw)
			model:SetAttribute("State", "Celebrate")
			model:PivotTo(CFrame.new(entry.AnchorPos) * CFrame.Angles(0, entry.Yaw, 0))
		end
	end
end

local function stepAI(dt: number, now: number)
	for model, entry in activeEntries do
		if not model.Parent then
			activeEntries[model] = nil
			continue
		end

		if entry.State == "Celebrate" then
			if now >= entry.CelebrateUntil then
				entry.State = "Idle"
				entry.CelebrateTargetPos = nil
				entry.IdleUntil = now + rng:NextNumber(0.8, 2.0)
				model:SetAttribute("State", "Idle")
			end
			continue
		end

		if entry.State == "Idle" then
			if now >= entry.IdleUntil then
				local target = pickNextWalkTarget(entry.AnchorPos, entry.StandY, entry.Bounds, entry.ExtraMargin)
				entry.TargetPos = target
				entry.WalkSpeed = rng:NextNumber(WALK_SPEED_MIN, WALK_SPEED_MAX)
				entry.State = "Walk"

				model:SetAttribute("TargetPos", target)
				model:SetAttribute("WalkSpeed", entry.WalkSpeed)
				model:SetAttribute("State", "Walk")
			end
			continue
		end

		-- State == "Walk"
		local delta = Vector3.new(entry.TargetPos.X - entry.AnchorPos.X, 0, entry.TargetPos.Z - entry.AnchorPos.Z)
		local dist = delta.Magnitude
		local stepDist = entry.WalkSpeed * dt

		if dist <= stepDist or dist < 0.15 then
			entry.AnchorPos = Vector3.new(entry.TargetPos.X, entry.StandY, entry.TargetPos.Z)
			entry.State = "Idle"
			entry.IdleUntil = now + rng:NextNumber(IDLE_TIME_MIN, IDLE_TIME_MAX)

			model:SetAttribute("AnchorPos", entry.AnchorPos)
			model:SetAttribute("Yaw", entry.Yaw)
			model:SetAttribute("State", "Idle")
			model:PivotTo(CFrame.new(entry.AnchorPos) * CFrame.Angles(0, entry.Yaw, 0))
		else
			local dir = delta / dist
			local nextPos = clampToSafeInterior(
				entry.AnchorPos.X + dir.X * stepDist,
				entry.AnchorPos.Z + dir.Z * stepDist,
				entry.StandY,
				entry.Bounds,
				entry.ExtraMargin
			)
			local desiredYaw = yawToward(dir.X, dir.Z, entry.Yaw)
			entry.Yaw = lerpAngle(entry.Yaw, desiredYaw, math.min(1, dt * 8))
			entry.AnchorPos = nextPos

			model:SetAttribute("AnchorPos", nextPos)
			model:SetAttribute("Yaw", entry.Yaw)
			model:PivotTo(CFrame.new(nextPos) * CFrame.Angles(0, entry.Yaw, 0))
		end
	end
end

function BaseGoobers.Init()
	if initialized then
		return
	end
	initialized = true

	noticeRemote = Remotes.Get("Notice")
	local placeGooberRemote = Remotes.Get("PlaceGoober")
	local unequipGobblerRemote = Remotes.Get("UnequipGobblerRequest")
	local equipBestRemote = Remotes.Get("EquipBestRequest")

	placeGooberRemote.OnServerEvent:Connect(handlePlaceGoober)
	unequipGobblerRemote.OnServerEvent:Connect(handleUnequipGobbler)
	equipBestRemote.OnServerEvent:Connect(handleEquipBest)

	Players.PlayerAdded:Connect(function(player: Player)
		leavingByUserId[player.UserId] = nil
		lastActiveByUserId[player.UserId] = nil
		player:SetAttribute("CashPerSec", 0)
	end)
	for _, player in Players:GetPlayers() do
		leavingByUserId[player.UserId] = nil
		if player:GetAttribute("CashPerSec") == nil then
			player:SetAttribute("CashPerSec", 0)
		end
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local uid = player.UserId
		leavingByUserId[uid] = true
		lastActiveByUserId[uid] = collectActiveItemsForUserId(uid)
		task.delay(15, function()
			if not Players:GetPlayerByUserId(uid) then
				lastActiveByUserId[uid] = nil
				leavingByUserId[uid] = nil
			end
		end)

		lastNoticeByPlayer[player] = nil
		lastEquipBestByPlayer[player] = nil
		cashRemainderByPlayer[player] = nil
		player:SetAttribute("CashPerSec", 0)

		local plotsFolder = workspace:FindFirstChild("PlotSpawns")
		if plotsFolder then
			for _, plot in plotsFolder:GetChildren() do
				if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
					clearPlotGoobers(plot)
				end
			end
		end
	end)

	-- Prepare ActiveGoobers folder on all plots and watch OwnerUserId changes for cleanup
	task.spawn(function()
		while workspace:GetAttribute("MapReady") ~= true do
			task.wait(0.1)
		end

		local plotsFolder = workspace:WaitForChild("PlotSpawns")
		local function watchPlot(plot: Instance)
			if not plot:IsA("Model") then
				return
			end
			getOrCreateActiveFolder(plot)
			computePlotBounds(plot)
			plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
				local ownerId = plot:GetAttribute("OwnerUserId")
				if type(ownerId) ~= "number" or ownerId == 0 then
					clearPlotGoobers(plot)
				end
			end)
		end

		plotsFolder.ChildAdded:Connect(watchPlot)
		for _, plot in plotsFolder:GetChildren() do
			watchPlot(plot)
		end
	end)

	-- Lightweight 10 Hz server AI loop
	task.spawn(function()
		local lastTick = os.clock()
		while true do
			task.wait(AI_TICK_INTERVAL)
			local now = os.clock()
			local dt = math.min(now - lastTick, 0.25)
			lastTick = now
			stepAI(dt, now)
		end
	end)

	-- Exact 1.0s passive Cash income loop (applies permanent Gobbler Index +0.5%/zone multiplier with fractional carryover)
	task.spawn(function()
		while true do
			task.wait(INCOME_INTERVAL)
			for _, player in Players:GetPlayers() do
				local cps = player:GetAttribute("CashPerSec")
				if type(cps) == "number" and cps > 0 then
					local leaderstats = player:FindFirstChild("leaderstats")
					local cash = leaderstats and leaderstats:FindFirstChild("Cash")
					if cash and cash:IsA("NumberValue") then
						local multAttr = player:GetAttribute("IndexCashMult")
						local cashMult = if type(multAttr) == "number" and multAttr >= 1 then multAttr else 1
						local gpCashMult = if player:GetAttribute("OwnsDoubleCash") == true then 2 else 1
						local potionCashMult = if player:GetAttribute("PotionCashActive") == true then 2 else 1
						local friendAttr = player:GetAttribute("FriendBoostMult")
						local friendCashMult = if type(friendAttr) == "number" and friendAttr >= 1 then friendAttr else 1
						local exactGain = cps * cashMult * gpCashMult * potionCashMult * friendCashMult + (cashRemainderByPlayer[player] or 0)
						local wholeGain = math.floor(exactGain)
						cashRemainderByPlayer[player] = exactGain - wholeGain
						if wholeGain > 0 then
							cash.Value += wholeGain
						end
					end
				end
			end
		end
	end)
end

return BaseGoobers
