--!strict
-- Server-authoritative Offline Cash system:
-- 1) Offline earnings rate = exactly 1/100 (1%) of current online Cash/s (including Index & 2x Cash multipliers),
--    so $/Day = offlinePerSec * 86400.
-- 2) Persists LastLeaveTime, LastOfflinePerSec, and UnclaimedCash in DataStore ("OfflineCash_LAUNCH_V1", pcall-safe).
--    Caps offline accumulation at 12 hours (43200s) per absence.
-- 3) Spawns a candy 3D Cash Mountain on the player's plot when PendingOfflineCash > 0.
--    Only the plot owner can claim it by walking into the pile (Touched + server verification).
-- 4) Broadcasts "OfflineCashClaimed" so clients play banknote rain, floating +$X popups, and cash sound.

-- =============================================================================
-- STUDIO TESTING SWITCH (only active when RunService:IsStudio() == true)
-- Set STUDIO_TEST_OFFLINE_SECONDS = 0 before publishing (ignored on live servers).
-- =============================================================================
local STUDIO_TEST_OFFLINE_SECONDS = 0
local STUDIO_TEST_FALLBACK_OFFLINE_PER_SEC = 25 -- Fallback rate in Studio if no saved rate yet ($25/s * 3600s = $90K)

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BaseUpgradeConfig = require(Shared:WaitForChild("BaseUpgradeConfig"))
local DevDataReset = require(script.Parent.DevDataReset)
local Remotes = require(script.Parent.Remotes)

local DATASTORE_NAME = "OfflineCash_LAUNCH_V1"
local AUTO_SAVE_INTERVAL = 75
local OFFLINE_RATE_DIVISOR = 100
local SECONDS_PER_DAY = 86400
local MAX_OFFLINE_SECONDS = 12 * 3600 -- 43200 seconds (12h max cap)
local PILE_LOCAL_Z = -7.5 -- Safe front-center spot right inside the entrance arch

local OfflineCash = {}

type StoredOfflineData = {
	LastLeaveTime: number,
	LastOfflinePerSec: number,
	UnclaimedCash: number,
}

local offlineStore: DataStore? = nil
do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and store then
		offlineStore = store :: DataStore
	end
end

local pendingCashByPlayer: { [Player]: number } = {}
local lastKnownOfflinePerSec: { [Player]: number } = {}
local loadedByUserId: { [number]: boolean } = {}
local leavingByUserId: { [number]: boolean } = {}
local claimingByPlayer: { [Player]: boolean } = {}
local pileByPlot: { [Model]: Model } = {}
local initialized = false

local offlineCashClaimedRemote: RemoteEvent

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp" }

local function formatCashCompact(amount: number): string
	local absN = math.abs(amount)
	if absN < 1000 then
		return "$" .. tostring(math.floor(amount + 0.5))
	end
	local tier = math.min(math.floor(math.log10(absN) / 3), #SUFFIXES - 1)
	local scaled = amount / (10 ^ (tier * 3))
	local text = string.format("%.1f", scaled):gsub("%.0$", "")
	return "$" .. text .. SUFFIXES[tier + 1]
end

local function getStoreKey(userId: number): string
	return "offline_" .. tostring(userId)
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

local function computeCurrentOnlineCashPerSec(player: Player): number
	local rawCps = player:GetAttribute("CashPerSec")
	local baseCps = if type(rawCps) == "number" and rawCps > 0 then rawCps else 0
	if baseCps <= 0 then
		return 0
	end
	local multAttr = player:GetAttribute("IndexCashMult")
	local indexMult = if type(multAttr) == "number" and multAttr >= 1 then multAttr else 1
	local gpMult = if player:GetAttribute("OwnsDoubleCash") == true then 2 else 1
	return baseCps * indexMult * gpMult
end

local function syncRateAttributes(player: Player)
	if not player.Parent or leavingByUserId[player.UserId] then
		return
	end
	local onlineCps = computeCurrentOnlineCashPerSec(player)
	local offlinePerSec = onlineCps / OFFLINE_RATE_DIVISOR
	local offlinePerDay = offlinePerSec * SECONDS_PER_DAY

	lastKnownOfflinePerSec[player] = offlinePerSec
	player:SetAttribute("OfflineCashPerSec", offlinePerSec)
	player:SetAttribute("OfflineCashPerDay", offlinePerDay)

	local plot = getPlayerPlot(player)
	if plot then
		plot:SetAttribute("OfflineCashPerSec", offlinePerSec)
		plot:SetAttribute("OfflineCashPerDay", offlinePerDay)
	end
end

local function destroyPlotPile(plot: Model)
	local existing = pileByPlot[plot]
	pileByPlot[plot] = nil
	if existing and existing.Parent then
		existing:Destroy()
	end
	local stray = plot:FindFirstChild("OfflineCashPile")
	if stray then
		stray:Destroy()
	end
end

local function addDollarSurface(part: BasePart, face: Enum.NormalId, textSize: number, textColor: Color3?)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "DollarPrint_" .. face.Name
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 36
	sg.LightInfluence = 0.25
	sg.AlwaysOnTop = false
	sg.Parent = part

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = "$"
	lbl.TextScaled = true
	lbl.TextColor3 = textColor or Color3.fromRGB(16, 108, 38)
	lbl.Parent = sg

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(220, 255, 224)
	stroke.Thickness = math.max(1.5, textSize * 0.08)
	stroke.Transparency = 0.35
	stroke.Parent = lbl
end

local function makePilePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function addBanknoteBundle(parent: Instance, cf: CFrame, scale: number, index: number)
	local billW = 2.0 * scale
	local billH = 0.58 * scale
	local billD = 1.05 * scale

	local stack = makePilePart(
		parent,
		"CashBundle_" .. tostring(index),
		Vector3.new(billW, billH, billD),
		cf,
		Color3.fromRGB(64, 214, 88),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block
	)
	addDollarSurface(stack, Enum.NormalId.Top, 28, Color3.fromRGB(18, 114, 40))

	-- Crisp cream/gold currency band wrapped around the middle of the bundle
	makePilePart(
		parent,
		"Band_" .. tostring(index),
		Vector3.new(billW * 0.24, billH + 0.05 * scale, billD + 0.05 * scale),
		cf,
		Color3.fromRGB(255, 240, 170),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block
	)
end

local function computePileScale(amount: number): number
	-- Scales smoothly from a modest pile for small amounts (~0.65) to a huge mountain for millions (~1.45)
	local logVal = math.log10(math.max(10, amount))
	return math.clamp(0.56 + (logVal - 1) * 0.14, 0.62, 1.48)
end

local function savePlayerDataNow(userId: number, offlinePerSec: number, unclaimedCash: number)
	if userId <= 0 or not offlineStore or DevDataReset.IsSaveSuppressed(userId) then
		return
	end
	local store = offlineStore :: DataStore
	local payload: StoredOfflineData = {
		LastLeaveTime = os.time(),
		LastOfflinePerSec = math.max(0, offlinePerSec),
		UnclaimedCash = math.max(0, math.floor(unclaimedCash)),
	}
	pcall(function()
		store:SetAsync(getStoreKey(userId), payload)
	end)
end

local function buildCashMountain(plot: Model, owner: Player, amount: number)
	destroyPlotPile(plot)
	if amount <= 0 or not plot.Parent then
		return
	end

	local originAnchor = plot:FindFirstChild("OriginAnchor")
	if not (originAnchor and originAnchor:IsA("BasePart")) then
		return
	end

	local floorTop = BaseUpgradeConfig.PLOT_FLOOR_TOP
	local baseCf = originAnchor.CFrame * CFrame.new(0, floorTop, PILE_LOCAL_Z)
	local scale = computePileScale(amount)

	local pileModel = Instance.new("Model")
	pileModel.Name = "OfflineCashPile"
	pileModel:SetAttribute("OwnerUserId", owner.UserId)
	pileModel:SetAttribute("Amount", amount)

	-- Invisible root/hitbox for reliable Touched claim detection
	local hitbox = Instance.new("Part")
	hitbox.Name = "ClaimHitbox"
	hitbox.Size = Vector3.new(8.2 * scale, 5.8 * scale, 8.2 * scale)
	hitbox.CFrame = baseCf * CFrame.new(0, 2.7 * scale, 0)
	hitbox.Transparency = 1
	hitbox.Anchored = true
	hitbox.CanCollide = false
	hitbox.CanQuery = false
	hitbox.CanTouch = true
	hitbox.Parent = pileModel
	pileModel.PrimaryPart = hitbox

	-- Cartoon green cash mound built from layered overlapping domes & lobes
	local GREEN_MAIN = Color3.fromRGB(48, 198, 76)
	local GREEN_LIGHT = Color3.fromRGB(78, 228, 98)
	local GREEN_DEEP = Color3.fromRGB(34, 166, 60)

	-- Broad central mound dome
	local core = makePilePart(
		pileModel,
		"MoundCore",
		Vector3.new(6.8 * scale, 4.4 * scale, 6.8 * scale),
		baseCf * CFrame.new(0, 1.35 * scale, 0),
		GREEN_MAIN,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	addDollarSurface(core, Enum.NormalId.Front, 34, Color3.fromRGB(16, 102, 34))
	addDollarSurface(core, Enum.NormalId.Back, 34, Color3.fromRGB(16, 102, 34))

	-- Peak dome for extra height
	local peak = makePilePart(
		pileModel,
		"MoundPeak",
		Vector3.new(4.2 * scale, 3.3 * scale, 4.2 * scale),
		baseCf * CFrame.new(0, 2.75 * scale, 0),
		GREEN_LIGHT,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)

	-- 6 surrounding rounded lobes to create an organic, chunky pile silhouette
	local lobeOffsets = {
		{ x = -2.4, y = 0.85, z = -1.6, sx = 3.8, sy = 2.5, sz = 3.6, col = GREEN_LIGHT },
		{ x = 2.5, y = 0.85, z = -1.4, sx = 3.7, sy = 2.4, sz = 3.6, col = GREEN_MAIN },
		{ x = -2.2, y = 0.90, z = 1.9, sx = 3.9, sy = 2.6, sz = 3.7, col = GREEN_DEEP },
		{ x = 2.3, y = 0.90, z = 1.8, sx = 3.8, sy = 2.5, sz = 3.8, col = GREEN_LIGHT },
		{ x = 0.0, y = 0.82, z = -2.5, sx = 4.1, sy = 2.3, sz = 3.4, col = GREEN_MAIN },
		{ x = 0.0, y = 0.92, z = 2.5, sx = 4.0, sy = 2.5, sz = 3.5, col = GREEN_DEEP },
	}
	for i, l in lobeOffsets do
		makePilePart(
			pileModel,
			"Lobe_" .. tostring(i),
			Vector3.new(l.sx * scale, l.sy * scale, l.sz * scale),
			baseCf * CFrame.new(l.x * scale, l.y * scale, l.z * scale),
			l.col,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
	end

	-- Protruding 3D banknote bundles sticking out around the hill and on the peak
	local bundleSpecs = {
		{ pos = Vector3.new(-2.4, 1.85, -1.8), rot = Vector3.new(0.28, 0.55, 0.24) },
		{ pos = Vector3.new(2.3, 1.90, -1.7), rot = Vector3.new(0.26, -0.62, -0.22) },
		{ pos = Vector3.new(-2.5, 1.75, 1.6), rot = Vector3.new(-0.25, -0.45, 0.28) },
		{ pos = Vector3.new(2.4, 1.85, 1.7), rot = Vector3.new(-0.24, 0.52, -0.26) },
		{ pos = Vector3.new(0.0, 2.05, -2.5), rot = Vector3.new(0.36, 0.12, 0.06) },
		{ pos = Vector3.new(0.1, 2.10, 2.4), rot = Vector3.new(-0.34, -0.18, -0.05) },
		{ pos = Vector3.new(-1.25, 3.25, -0.65), rot = Vector3.new(0.18, 0.85, 0.20) },
		{ pos = Vector3.new(1.25, 3.30, 0.55), rot = Vector3.new(-0.16, -0.78, -0.18) },
		{ pos = Vector3.new(0.0, 4.18, 0.0), rot = Vector3.new(0.05, 0.35, -0.08) },
	}
	for i, b in bundleSpecs do
		local bcf = baseCf
			* CFrame.new(b.pos * scale)
			* CFrame.Angles(b.rot.X, b.rot.Y, b.rot.Z)
		addBanknoteBundle(pileModel, bcf, scale, i)
	end

	-- Subtle emerald glow + idle sparkle particles
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(95, 255, 128)
	light.Brightness = 1.5
	light.Range = 16 * scale
	light.Parent = peak

	local idleSparkle = Instance.new("ParticleEmitter")
	idleSparkle.Name = "IdleCashSparkle"
	idleSparkle.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(165, 255, 178)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(82, 255, 114)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 248, 150)),
	})
	idleSparkle.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2 * scale),
		NumberSequenceKeypoint.new(0.4, 0.55 * scale),
		NumberSequenceKeypoint.new(1, 0),
	})
	idleSparkle.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.75, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	idleSparkle.Lifetime = NumberRange.new(1.0, 1.8)
	idleSparkle.Rate = 7
	idleSparkle.Speed = NumberRange.new(1.5, 3.5)
	idleSparkle.SpreadAngle = Vector2.new(45, 45)
	idleSparkle.EmissionDirection = Enum.NormalId.Top
	idleSparkle.LightEmission = 0.6
	idleSparkle.Parent = peak

	-- Crisp white cartoon outline + slight green highlight glow
	local highlight = Instance.new("Highlight")
	highlight.Name = "CandyOutline"
	highlight.Adornee = pileModel
	highlight.FillColor = Color3.fromRGB(115, 255, 132)
	highlight.FillTransparency = 0.86
	highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = pileModel

	-- Floating "OFFLINE CLAIM! / $X" BillboardGui above the mountain
	local bb = Instance.new("BillboardGui")
	bb.Name = "OfflineClaimBillboard"
	bb.Adornee = peak
	bb.Size = UDim2.fromScale(11.5, 4.4)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 2.35 * scale + 1.9, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 160
	bb.ResetOnSpawn = false
	bb.Parent = peak

	local headerLbl = Instance.new("TextLabel")
	headerLbl.Name = "HeaderLabel"
	headerLbl.Position = UDim2.fromScale(0, 0)
	headerLbl.Size = UDim2.fromScale(1, 0.44)
	headerLbl.BackgroundTransparency = 1
	headerLbl.Font = Enum.Font.FredokaOne
	headerLbl.Text = "OFFLINE CLAIM!"
	headerLbl.TextScaled = true
	headerLbl.TextColor3 = Color3.fromRGB(255, 232, 84)
	headerLbl.ZIndex = 2
	headerLbl.Parent = bb

	local headerStroke = Instance.new("UIStroke")
	headerStroke.Color = Color3.fromRGB(12, 16, 22)
	headerStroke.Thickness = 4.2
	headerStroke.LineJoinMode = Enum.LineJoinMode.Round
	headerStroke.Parent = headerLbl

	local amountLbl = Instance.new("TextLabel")
	amountLbl.Name = "AmountLabel"
	amountLbl.Position = UDim2.fromScale(0, 0.42)
	amountLbl.Size = UDim2.fromScale(1, 0.58)
	amountLbl.BackgroundTransparency = 1
	amountLbl.Font = Enum.Font.FredokaOne
	amountLbl.Text = formatCashCompact(amount)
	amountLbl.TextScaled = true
	amountLbl.TextColor3 = Color3.fromRGB(76, 255, 104)
	amountLbl.ZIndex = 2
	amountLbl.Parent = bb

	local amountStroke = Instance.new("UIStroke")
	amountStroke.Color = Color3.fromRGB(12, 16, 22)
	amountStroke.Thickness = 4.8
	amountStroke.LineJoinMode = Enum.LineJoinMode.Round
	amountStroke.Parent = amountLbl

	pileModel.Parent = plot
	pileByPlot[plot] = pileModel

	-- Owner-only Touched claim handler (server-verified & double-claim-proof)
	local claimed = false
	local function tryClaim(hit: BasePart)
		if claimed or not pileModel.Parent then
			return
		end
		local char = hit.Parent
		if not char then
			return
		end
		local touchingPlayer = Players:GetPlayerFromCharacter(char)
		if not touchingPlayer or touchingPlayer ~= owner then
			return
		end
		local humanoid = char:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return
		end
		if claimingByPlayer[owner] then
			return
		end
		local pending = pendingCashByPlayer[owner] or 0
		if pending <= 0 then
			return
		end

		claimed = true
		claimingByPlayer[owner] = true
		pendingCashByPlayer[owner] = 0
		hitbox.CanTouch = false

		owner:SetAttribute("PendingOfflineCash", 0)
		plot:SetAttribute("PendingOfflineCash", 0)

		-- Grant Cash to leaderstats
		local leaderstats = owner:FindFirstChild("leaderstats") or owner:WaitForChild("leaderstats", 3)
		local cashVal = leaderstats and leaderstats:FindFirstChild("Cash")
		if cashVal and (cashVal:IsA("NumberValue") or cashVal:IsA("IntValue")) then
			cashVal.Value += pending
		end

		-- Notify all clients for banknote rain explosion, floating +$X popups, and cash sound
		local burstPos = (baseCf * CFrame.new(0, 2.2 * scale, 0)).Position
		offlineCashClaimedRemote:FireAllClients(owner, burstPos, pending, scale)

		-- Persist cleared unclaimed balance asynchronously
		local rate = lastKnownOfflinePerSec[owner] or 0
		task.spawn(savePlayerDataNow, owner.UserId, rate, 0)

		-- Juicy vanish pop-shrink animation before destroying the pile
		idleSparkle.Enabled = false
		bb.Enabled = false
		local shrinkInfo = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		local collapsePos = baseCf.Position + Vector3.new(0, 0.3, 0)
		for _, desc in pileModel:GetDescendants() do
			if desc:IsA("BasePart") and desc ~= hitbox then
				TweenService:Create(desc, shrinkInfo, {
					Size = Vector3.new(0.1, 0.1, 0.1),
					Position = collapsePos,
					Transparency = 1,
				}):Play()
			end
		end

		task.delay(0.26, function()
			if pileByPlot[plot] == pileModel then
				pileByPlot[plot] = nil
			end
			if pileModel.Parent then
				pileModel:Destroy()
			end
			claimingByPlayer[owner] = nil
		end)
	end

	hitbox.Touched:Connect(tryClaim)
end

local function loadAndSpawnForPlayer(player: Player)
	if not player.Parent then
		return
	end
	local userId = player.UserId
	DevDataReset.WaitForPreloadReset(userId)
	if not player.Parent then
		return
	end

	-- Load saved offline timestamp & rate from DataStore (pcall-protected)
	local savedLeaveTime = 0
	local savedOfflinePerSec = 0
	local savedUnclaimed = 0

	if userId > 0 and offlineStore then
		local store = offlineStore :: DataStore
		local ok, saved = pcall(function()
			return store:GetAsync(getStoreKey(userId))
		end)
		if ok and type(saved) == "table" then
			if type(saved.LastLeaveTime) == "number" and saved.LastLeaveTime > 0 then
				savedLeaveTime = saved.LastLeaveTime
			end
			if type(saved.LastOfflinePerSec) == "number" and saved.LastOfflinePerSec > 0 then
				savedOfflinePerSec = saved.LastOfflinePerSec
			end
			if type(saved.UnclaimedCash) == "number" and saved.UnclaimedCash > 0 then
				savedUnclaimed = saved.UnclaimedCash
			end
		end
	end

	if not player.Parent or leavingByUserId[userId] then
		return
	end

	loadedByUserId[userId] = true

	-- Calculate elapsed offline seconds (capped at MAX_OFFLINE_SECONDS)
	local elapsedSeconds = 0
	if savedLeaveTime > 0 then
		elapsedSeconds = math.clamp(os.time() - savedLeaveTime, 0, MAX_OFFLINE_SECONDS)
	end

	local effectiveOfflinePerSec = savedOfflinePerSec

	-- Studio test override: simulate offline time immediately on join
	if RunService:IsStudio() and STUDIO_TEST_OFFLINE_SECONDS > 0 then
		elapsedSeconds = math.clamp(STUDIO_TEST_OFFLINE_SECONDS, 0, MAX_OFFLINE_SECONDS)
		if effectiveOfflinePerSec <= 0 then
			effectiveOfflinePerSec = STUDIO_TEST_FALLBACK_OFFLINE_PER_SEC
		end
	end

	local earnedOffline = math.floor(elapsedSeconds * effectiveOfflinePerSec + 0.5)
	local totalPending = math.max(0, math.floor(savedUnclaimed + earnedOffline))

	pendingCashByPlayer[player] = totalPending
	player:SetAttribute("PendingOfflineCash", totalPending)

	-- Wait for MapReady and plot assignment
	local deadline = os.clock() + 15
	while player.Parent and not leavingByUserId[userId] and os.clock() < deadline do
		local plot = getPlayerPlot(player)
		if plot then
			syncRateAttributes(player)
			plot:SetAttribute("PendingOfflineCash", totalPending)
			if totalPending > 0 then
				buildCashMountain(plot, player, totalPending)
			end
			return
		end
		task.wait(0.15)
	end
end

local function watchPlayer(player: Player)
	leavingByUserId[player.UserId] = nil
	lastKnownOfflinePerSec[player] = 0
	player:SetAttribute("OfflineCashPerSec", 0)
	player:SetAttribute("OfflineCashPerDay", 0)
	player:SetAttribute("PendingOfflineCash", 0)

	player:GetAttributeChangedSignal("CashPerSec"):Connect(function()
		syncRateAttributes(player)
	end)
	player:GetAttributeChangedSignal("IndexCashMult"):Connect(function()
		syncRateAttributes(player)
	end)
	player:GetAttributeChangedSignal("OwnsDoubleCash"):Connect(function()
		syncRateAttributes(player)
	end)
	player:GetAttributeChangedSignal("AssignedPlotIndex"):Connect(function()
		syncRateAttributes(player)
	end)

	task.spawn(loadAndSpawnForPlayer, player)
end

local function cleanupPlayer(player: Player)
	local userId = player.UserId
	leavingByUserId[userId] = true

	local rate = lastKnownOfflinePerSec[player] or 0
	local unclaimed = pendingCashByPlayer[player] or 0

	local plot = getPlayerPlot(player)
	if plot then
		destroyPlotPile(plot)
		plot:SetAttribute("OfflineCashPerSec", 0)
		plot:SetAttribute("OfflineCashPerDay", 0)
		plot:SetAttribute("PendingOfflineCash", 0)
	end

	if loadedByUserId[userId] then
		savePlayerDataNow(userId, rate, unclaimed)
	end

	pendingCashByPlayer[player] = nil
	lastKnownOfflinePerSec[player] = nil
	claimingByPlayer[player] = nil
	loadedByUserId[userId] = nil
end

function OfflineCash.Init()
	if initialized then
		return
	end
	initialized = true

	DevDataReset.RegisterCacheReset("OfflineCash", function(userId: number, onlinePlayer: Player?)
		loadedByUserId[userId] = nil
		leavingByUserId[userId] = nil
		if onlinePlayer then
			pendingCashByPlayer[onlinePlayer] = 0
			lastKnownOfflinePerSec[onlinePlayer] = 0
			claimingByPlayer[onlinePlayer] = nil
			if onlinePlayer.Parent then
				onlinePlayer:SetAttribute("PendingOfflineCash", 0)
				onlinePlayer:SetAttribute("OfflineCashPerSec", 0)
				onlinePlayer:SetAttribute("OfflineCashPerDay", 0)
				local plot = getPlayerPlot(onlinePlayer)
				if plot then
					destroyPlotPile(plot)
					plot:SetAttribute("PendingOfflineCash", 0)
					plot:SetAttribute("OfflineCashPerSec", 0)
					plot:SetAttribute("OfflineCashPerDay", 0)
				end
			end
		end
	end)

	offlineCashClaimedRemote = Remotes.Get("OfflineCashClaimed")

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	Players.PlayerRemoving:Connect(cleanupPlayer)

	-- Periodic auto-save (~75s) so LastLeaveTime & LastOfflinePerSec stay fresh even on crashes
	task.spawn(function()
		while true do
			task.wait(AUTO_SAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				local userId = player.UserId
				if loadedByUserId[userId] and not leavingByUserId[userId] then
					local rate = lastKnownOfflinePerSec[player] or 0
					local unclaimed = pendingCashByPlayer[player] or 0
					task.spawn(savePlayerDataNow, userId, rate, unclaimed)
				end
			end
		end
	end)

	game:BindToClose(function()
		local toSave: { { userId: number, rate: number, unclaimed: number } } = {}
		for _, player in Players:GetPlayers() do
			local userId = player.UserId
			if loadedByUserId[userId] and not leavingByUserId[userId] then
				leavingByUserId[userId] = true
				table.insert(toSave, {
					userId = userId,
					rate = lastKnownOfflinePerSec[player] or 0,
					unclaimed = pendingCashByPlayer[player] or 0,
				})
			end
		end
		if #toSave == 0 then
			return
		end
		local remaining = #toSave
		for _, entry in toSave do
			task.spawn(function()
				savePlayerDataNow(entry.userId, entry.rate, entry.unclaimed)
				remaining -= 1
			end)
		end
		local deadline = os.clock() + 5.0
		while remaining > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)

	-- Clean up pile & reset attributes whenever a plot is released
	task.spawn(function()
		while workspace:GetAttribute("MapReady") ~= true do
			task.wait(0.1)
		end
		local plotsFolder = workspace:WaitForChild("PlotSpawns")
		local function watchPlot(plot: Instance)
			if not plot:IsA("Model") then
				return
			end
			plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
				local ownerId = plot:GetAttribute("OwnerUserId")
				if type(ownerId) ~= "number" or ownerId == 0 then
					destroyPlotPile(plot)
					plot:SetAttribute("OfflineCashPerSec", 0)
					plot:SetAttribute("OfflineCashPerDay", 0)
					plot:SetAttribute("PendingOfflineCash", 0)
				end
			end)
		end
		plotsFolder.ChildAdded:Connect(watchPlot)
		for _, plot in plotsFolder:GetChildren() do
			watchPlot(plot)
		end
	end)
end

return OfflineCash
