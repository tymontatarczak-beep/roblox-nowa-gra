--!strict
-- Server-authoritative Free-Placement Orb Incubator manager:
-- 1) Free placement of held Orbs (Cores) anywhere on the owner's plot floor (Plot_1..Plot_6/IncubatingOrbs)
--    via PlaceOrb RemoteEvent, with strict server validation:
--      - ownership of the Core in CoreInventory (never Goobers)
--      - active orb limit (MAX_INCUBATING_ORBS = 15, easy to raise via Gamepass)
--      - inside owner's Plot_X floor bounds (with fence clearance)
--      - minimum XZ spacing from other incubating orbs (~3.5 studs) & training treadmills
-- 2) Heartbeat-driven RemainingTime countdown with x30 speed boost during Meteor Shower (Phase == "Shower").
-- 3) State transition ("Incubating" -> "Ready") + owner-only HatchPrompt ("Hatch") that grants the Goober,
--    removes the orb (freeing its slot), celebrates with BaseGoobers, and broadcasts PlayHatchAnimation.
-- 4) Full plot cleanup on PlayerRemoving or plot release.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local ShopConfig = require(Shared:WaitForChild("ShopConfig"))
local TutorialConfig = require(Shared:WaitForChild("TutorialConfig"))
local CoreInventory = require(script.Parent.CoreInventory)
local HeldItem = require(script.Parent.HeldItem)
local BaseGoobers = require(script.Parent.BaseGoobers)
local Remotes = require(script.Parent.Remotes)
local TutorialService = require(script.Parent.TutorialService)

local magicRng = Random.new()

local MAX_INCUBATING_ORBS = MeteorConfig.MAX_INCUBATING_ORBS or 15
local PLOT_EDGE_MARGIN = 2.2
local MIN_ORB_SPACING = 3.5
local MIN_TREADMILL_CLEARANCE = 6.0
local MAX_PLACE_REACH = 65
local MAX_HATCH_DIST = 18
local ATTRIBUTE_SYNC_INTERVAL = 0.1
local SHOWER_SPEED_MULT = 30

type ActiveOrbState = {
	Orb: Model,
	Anchor: BasePart,
	Remaining: number,
	Duration: number,
	LastSyncTime: number,
}

local Incubator = {}

local activeOrbs: { [Model]: ActiveOrbState } = {}
local lastIncubatingByUserId: { [number]: { CoreInventory.CoreItem } } = {}
local leavingByUserId: { [number]: boolean } = {}
local lastNoticeByPlayer: { [Player]: number } = {}
local nextPlacementToken = 0
local initialized = false

local function getPlayerMaxOrbs(player: Player): number
	local customMax = player:GetAttribute("MaxIncubatingOrbs")
	if type(customMax) == "number" and customMax >= 1 then
		return math.floor(customMax)
	end
	return MAX_INCUBATING_ORBS
end

local function sendNoticeThrottled(noticeRemote: RemoteEvent, player: Player, message: string)
	if not player.Parent then
		return
	end
	local now = os.clock()
	if now - (lastNoticeByPlayer[player] or 0) < 1.2 then
		return
	end
	lastNoticeByPlayer[player] = now
	noticeRemote:FireClient(player, message)
end

local function getOrCreateOrbsFolder(plot: Model): Folder
	local existing = plot:FindFirstChild("IncubatingOrbs")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "IncubatingOrbs"
	folder.Parent = plot
	return folder
end

local function getPlayerPlot(player: Player): (Model?, BasePart?)
	local plotsFolder = workspace:FindFirstChild("PlotSpawns")
	if not plotsFolder then
		return nil, nil
	end

	local plotIndex = player:GetAttribute("AssignedPlotIndex")
	if type(plotIndex) == "number" then
		local plot = plotsFolder:FindFirstChild("Plot_" .. tostring(plotIndex))
		if plot and plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
			local base = plot.PrimaryPart or plot:FindFirstChild("Base")
			if base and base:IsA("BasePart") then
				return plot, base
			end
		end
	end

	for _, child in plotsFolder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
			local base = child.PrimaryPart or child:FindFirstChild("Base")
			if base and base:IsA("BasePart") then
				return child, base
			end
		end
	end

	return nil, nil
end

local function clearPlotOrbs(plot: Model)
	local orbsFolder = plot:FindFirstChild("IncubatingOrbs")
	if not orbsFolder then
		return
	end
	for _, orb in orbsFolder:GetChildren() do
		if orb:IsA("Model") then
			activeOrbs[orb] = nil
			orb:Destroy()
		end
	end
end

local function countPlotOrbs(orbsFolder: Folder): number
	local count = 0
	for _, child in orbsFolder:GetChildren() do
		if child:IsA("Model") then
			count += 1
		end
	end
	return count
end

local function isInsidePlotFloor(worldPos: Vector3, base: BasePart): boolean
	-- Transform into base local space so rotated or axis-aligned plots both validate accurately
	local localPos = base.CFrame:PointToObjectSpace(worldPos)
	local halfX = base.Size.X * 0.5 - PLOT_EDGE_MARGIN
	local halfZ = base.Size.Z * 0.5 - PLOT_EDGE_MARGIN
	return math.abs(localPos.X) <= halfX and math.abs(localPos.Z) <= halfZ
end

local function hasCollisionWithOrbsOrTreadmills(worldX: number, worldZ: number, orbsFolder: Folder): boolean
	-- 1) Check spacing against every existing orb on this plot
	for _, orb in orbsFolder:GetChildren() do
		if orb:IsA("Model") then
			local anchor = orb.PrimaryPart or orb:FindFirstChild("OrbAnchor")
			if anchor and anchor:IsA("BasePart") then
				local dx = anchor.Position.X - worldX
				local dz = anchor.Position.Z - worldZ
				if (dx * dx + dz * dz) < (MIN_ORB_SPACING * MIN_ORB_SPACING) then
					return true
				end
			end
		end
	end

	-- 2) Check clearance against all training treadmills (safety check)
	local stationsFolder = workspace:FindFirstChild("TrainingStations")
	if stationsFolder then
		for _, station in stationsFolder:GetChildren() do
			if station:IsA("Model") then
				local origin = station:FindFirstChild("OriginAnchor") or station.PrimaryPart
				if origin and origin:IsA("BasePart") then
					local dx = origin.Position.X - worldX
					local dz = origin.Position.Z - worldZ
					if (dx * dx + dz * dz) < (MIN_TREADMILL_CLEARANCE * MIN_TREADMILL_CLEARANCE) then
						return true
					end
				end
			end
		end
	end

	return false
end

-- Resolves a clean placement spot at (desiredX, desiredZ) or nudges slightly outward in rings
-- if the player is standing right next to another orb or treadmill.
local NUDGE_RADII = { 1.6, 2.8, 3.8, 4.8 }
local NUDGE_ANGLES = 12

local function resolvePlacementSpot(
	desiredX: number,
	desiredZ: number,
	base: BasePart,
	orbsFolder: Folder
): (number?, number?)
	local floorTopY = base.Position.Y + base.Size.Y * 0.5
	local exactPos = Vector3.new(desiredX, floorTopY, desiredZ)
	if isInsidePlotFloor(exactPos, base) and not hasCollisionWithOrbsOrTreadmills(desiredX, desiredZ, orbsFolder) then
		return desiredX, desiredZ
	end

	for _, radius in NUDGE_RADII do
		for i = 0, NUDGE_ANGLES - 1 do
			local angle = (i / NUDGE_ANGLES) * (math.pi * 2)
			local candX = desiredX + math.cos(angle) * radius
			local candZ = desiredZ + math.sin(angle) * radius
			local candPos = Vector3.new(candX, floorTopY, candZ)
			if isInsidePlotFloor(candPos, base) and not hasCollisionWithOrbsOrTreadmills(candX, candZ, orbsFolder) then
				return candX, candZ
			end
		end
	end

	return nil, nil
end

local function createOrbInstance(
	orbsFolder: Folder,
	ownerUserId: number,
	core: CoreInventory.CoreItem,
	worldX: number,
	floorTopY: number,
	worldZ: number,
	duration: number,
	startTime: number,
	token: number
): (Model, BasePart)
	local orbModel = Instance.new("Model")
	orbModel.Name = "Orb_" .. tostring(token)

	-- Lightweight invisible server anchor at exact floor position; all 3D orb visuals are client-rendered.
	local anchor = Instance.new("Part")
	anchor.Name = "OrbAnchor"
	anchor.Size = Vector3.new(1.2, 1.2, 1.2)
	anchor.CFrame = CFrame.new(worldX, floorTopY, worldZ)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Parent = orbModel

	local isInstant = duration <= 0
	local isMagicOrb = core.MeteorType == "MagicOrb"

	local hatchPrompt = Instance.new("ProximityPrompt")
	hatchPrompt.Name = "HatchPrompt"
	hatchPrompt.ActionText = "Hatch!"
	hatchPrompt.ObjectText = if isMagicOrb then "Magic Orb" else (core.Rarity .. " Orb")
	hatchPrompt.Style = Enum.ProximityPromptStyle.Custom
	hatchPrompt.KeyboardKeyCode = Enum.KeyCode.E
	hatchPrompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	hatchPrompt.ClickablePrompt = true
	hatchPrompt.HoldDuration = 0
	hatchPrompt.MaxActivationDistance = 10
	hatchPrompt.RequiresLineOfSight = false
	hatchPrompt.Enabled = isInstant
	hatchPrompt.Parent = anchor

	orbModel.PrimaryPart = anchor

	orbModel:SetAttribute("OwnerUserId", ownerUserId)
	orbModel:SetAttribute("CoreZone", core.ZoneIndex)
	orbModel:SetAttribute("CoreMeteorId", core.MeteorId)
	orbModel:SetAttribute("CoreType", core.MeteorType)
	orbModel:SetAttribute("CoreRarity", core.Rarity)
	orbModel:SetAttribute("CoreSizeLevel", core.SizeLevel)
	orbModel:SetAttribute("StartTime", startTime)
	orbModel:SetAttribute("Duration", duration)
	orbModel:SetAttribute("RemainingTime", if isInstant then 0 else duration)
	orbModel:SetAttribute("IncubationToken", token)
	orbModel:SetAttribute("FloorTopY", floorTopY)
	orbModel:SetAttribute("State", if isInstant then "Ready" else "Incubating")

	orbModel.Parent = orbsFolder
	return orbModel, anchor
end

local function handlePlaceOrb(player: Player, orbId: any, worldPos: any, noticeRemote: RemoteEvent)
	if type(orbId) ~= "string" or orbId == "" then
		return
	end
	if typeof(worldPos) ~= "Vector3" then
		return
	end
	local targetPos = worldPos :: Vector3
	if targetPos.X ~= targetPos.X or targetPos.Y ~= targetPos.Y or targetPos.Z ~= targetPos.Z then
		return -- reject NaN
	end

	-- Block placement during Carry Mode or Training
	if player:GetAttribute("CarriedRockZone") ~= nil or player:GetAttribute("IsTraining") == true then
		return
	end

	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (hrp and hrp:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return
	end

	-- Verify player owns this exact Orb (Core)
	local existingItem = CoreInventory.GetById(player, orbId)
	if not existingItem then
		return
	end
	if existingItem.ItemKind ~= "Core" then
		sendNoticeThrottled(noticeRemote, player, '🐣 Hold an <font color="#C77DFF">Orb</font> to incubate!')
		return
	end

	local plot, base = getPlayerPlot(player)
	if not (plot and base) then
		sendNoticeThrottled(noticeRemote, player, '🏠 Go to your <font color="#52FF7A">Plot</font> to place Orbs!')
		return
	end

	local orbsFolder = getOrCreateOrbsFolder(plot)
	local maxOrbs = getPlayerMaxOrbs(player)
	local currentCount = countPlotOrbs(orbsFolder)
	if currentCount >= maxOrbs then
		sendNoticeThrottled(noticeRemote, player, string.format("⚠️ Plot full! (%d/%d Orbs)", maxOrbs, maxOrbs))
		return
	end

	if (Vector3.new(targetPos.X, hrp.Position.Y, targetPos.Z) - hrp.Position).Magnitude > MAX_PLACE_REACH then
		sendNoticeThrottled(noticeRemote, player, '🏠 Move closer to your <font color="#52FF7A">Plot</font> to place Orbs!')
		return
	end

	if not isInsidePlotFloor(targetPos, base) then
		sendNoticeThrottled(noticeRemote, player, '🏠 Stand inside your own <font color="#52FF7A">Plot</font> to place Orbs!')
		return
	end

	local placeX, placeZ = resolvePlacementSpot(targetPos.X, targetPos.Z, base, orbsFolder)
	if not (placeX and placeZ) then
		sendNoticeThrottled(noticeRemote, player, "⚠️ Too close to another Orb or object!")
		return
	end

	-- Atomically remove Orb from inventory & clear hand model
	local chosenCore = CoreInventory.RemoveCoreById(player, orbId)
	if not chosenCore then
		return
	end
	HeldItem.ClearIfHolding(player, orbId)

	local floorTopY = base.Position.Y + base.Size.Y * 0.5
	local isMagicOrb = chosenCore.MeteorType == "MagicOrb"
	-- Magic Orb has 0s cooldown: immediately ready to hatch upon placement!
	-- Regular Orbs hatch 2x faster for owners of the "2x Faster Orbs" Gamepass.
	local baseDuration = if isMagicOrb
		then 0
		else MeteorConfig.CalculateIncubationTime(chosenCore.ZoneIndex, chosenCore.Rarity, chosenCore.SizeLevel)
	local ownsFasterOrbs = player:GetAttribute("HasPass_2098315931") == true and player:GetAttribute("OwnsFasterOrbs") == true
	local duration = if baseDuration > 0 and ownsFasterOrbs
		then math.max(1, math.ceil(baseDuration * 0.5))
		else baseDuration
	-- Snappy tutorial Orb hatch time so new players don't wait 45s during Step 3
	if player:GetAttribute("TutorialStep") == TutorialConfig.STEP_HATCH and duration > TutorialConfig.TUTORIAL_ORB_INCUBATION_SECONDS then
		duration = TutorialConfig.TUTORIAL_ORB_INCUBATION_SECONDS
	end
	local startTime = workspace:GetServerTimeNow()
	nextPlacementToken += 1

	local orbModel, anchor = createOrbInstance(
		orbsFolder,
		player.UserId,
		chosenCore,
		placeX,
		floorTopY,
		placeZ,
		duration,
		startTime,
		nextPlacementToken
	)
	if ownsFasterOrbs and baseDuration > 0 then
		orbModel:SetAttribute("FasterOrbsApplied", true)
	end

	if duration > 0 then
		activeOrbs[orbModel] = {
			Orb = orbModel,
			Anchor = anchor,
			Remaining = duration,
			Duration = duration,
			LastSyncTime = os.clock(),
		}
	end
end

local function validateHatchPrompt(prompt: ProximityPrompt, player: Player): (BasePart?, Model?, Model?)
	local anchor = prompt.Parent
	local orb = anchor and anchor.Parent
	local orbsFolder = orb and orb.Parent
	local plot = orbsFolder and orbsFolder.Parent
	if not (
		anchor
		and anchor:IsA("BasePart")
		and orb
		and orb:IsA("Model")
		and orbsFolder
		and orbsFolder.Name == "IncubatingOrbs"
		and plot
		and plot:IsA("Model")
	) then
		return nil, nil, nil
	end

	-- Only the base owner may hatch their orbs
	if plot:GetAttribute("OwnerUserId") ~= player.UserId or orb:GetAttribute("OwnerUserId") ~= player.UserId then
		return nil, nil, nil
	end

	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (hrp and hrp:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return nil, nil, nil
	end
	if (hrp.Position - anchor.Position).Magnitude > MAX_HATCH_DIST then
		return nil, nil, nil
	end

	return anchor, orb, plot
end

local function executeHatch(
	player: Player,
	anchor: BasePart,
	orb: Model,
	plot: Model,
	noticeRemote: RemoteEvent,
	hatchAnimRemote: RemoteEvent
)
	if orb:GetAttribute("State") ~= "Ready" then
		return
	end

	local rawZone = orb:GetAttribute("CoreZone")
	local rawMeteorId = orb:GetAttribute("CoreMeteorId")
	local rawCoreType = orb:GetAttribute("CoreType")
	local rawRarity = orb:GetAttribute("CoreRarity")
	local rawSizeLevel = orb:GetAttribute("CoreSizeLevel")
	local rawFloorTopY = orb:GetAttribute("FloorTopY")

	local zoneIndex = if type(rawZone) == "number" then rawZone else 1
	local meteorId = if type(rawMeteorId) == "number" then rawMeteorId else 1
	local meteorType = if type(rawCoreType) == "string" then rawCoreType else nil
	local rarity: MeteorConfig.Rarity = if type(rawRarity) == "string" then (rawRarity :: any) else "Common"
	local sizeLevel = if type(rawSizeLevel) == "number" then rawSizeLevel else 1
	local orbPos = anchor.Position
	local floorTopY = if type(rawFloorTopY) == "number" then rawFloorTopY else orbPos.Y

	local orbVisualType: string? = nil
	if meteorType == "MagicOrb" then
		-- Roll one of the 6 exclusive Magic Orb Gobblers on hatch
		local rolledPet = ShopConfig.RollMagicOrbPet(magicRng)
		zoneIndex = rolledPet.ZoneIndex
		meteorId = rolledPet.MeteorId
		meteorType = rolledPet.Key
		rarity = rolledPet.Rarity
		sizeLevel = math.max(ShopConfig.MagicOrb.MinSizeRoll, sizeLevel)
		orbVisualType = "MagicOrb"
	end

	local addedGoober, err = CoreInventory.AddGoober(player, zoneIndex, meteorId, sizeLevel, meteorType, rarity, true)
	if not addedGoober then
		if err == "InventoryFull" then
			sendNoticeThrottled(noticeRemote, player, CoreInventory.GetFullMessage("Goober"))
		end
		return
	end

	-- Remove the hatched orb immediately so its slot (out of 15) is freed
	activeOrbs[orb] = nil
	orb:Destroy()

	BaseGoobers.CelebratePlot(plot, orbPos)
	TutorialService.NotifyOrbHatched(player)

	hatchAnimRemote:FireAllClients(
		player,
		orbPos,
		floorTopY,
		addedGoober.ZoneIndex,
		addedGoober.MeteorId,
		addedGoober.MeteorType,
		addedGoober.Rarity,
		addedGoober.Name or "Goober",
		addedGoober.CashPerSec or 1,
		sizeLevel,
		addedGoober.Id,
		orbVisualType
	)
end

local function handleHatchTriggered(prompt: ProximityPrompt, player: Player, noticeRemote: RemoteEvent, hatchAnimRemote: RemoteEvent)
	local anchor, orb, plot = validateHatchPrompt(prompt, player)
	if not (anchor and orb and plot) then
		return
	end
	executeHatch(player, anchor, orb, plot, noticeRemote, hatchAnimRemote)
end

local function handleHatchOrbRequest(player: Player, orbInst: any, noticeRemote: RemoteEvent, hatchAnimRemote: RemoteEvent)
	if typeof(orbInst) ~= "Instance" or not orbInst:IsA("Model") then
		return
	end
	local orb = orbInst :: Model
	local orbsFolder = orb.Parent
	local plot = orbsFolder and orbsFolder.Parent
	local anchor = orb.PrimaryPart or orb:FindFirstChild("OrbAnchor")
	if not (
		anchor
		and anchor:IsA("BasePart")
		and orbsFolder
		and orbsFolder.Name == "IncubatingOrbs"
		and plot
		and plot:IsA("Model")
	) then
		return
	end

	if plot:GetAttribute("OwnerUserId") ~= player.UserId or orb:GetAttribute("OwnerUserId") ~= player.UserId then
		return
	end

	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (hrp and hrp:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return
	end
	if (hrp.Position - anchor.Position).Magnitude > MAX_HATCH_DIST then
		return
	end

	executeHatch(player, anchor, orb, plot, noticeRemote, hatchAnimRemote)
end

local function collectIncubatingCoresForUserId(userId: number): { CoreInventory.CoreItem }
	local cores: { CoreInventory.CoreItem } = {}
	local plotsFolder = workspace:FindFirstChild("PlotSpawns")
	if not plotsFolder then
		return cores
	end
	for _, plot in plotsFolder:GetChildren() do
		if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == userId then
			local orbsFolder = plot:FindFirstChild("IncubatingOrbs")
			if orbsFolder then
				for _, orb in orbsFolder:GetChildren() do
					if orb:IsA("Model") and orb:GetAttribute("OwnerUserId") == userId then
						local zoneIndex = orb:GetAttribute("CoreZone")
						local meteorId = orb:GetAttribute("CoreMeteorId")
						local coreType = orb:GetAttribute("CoreType")
						local rarity = orb:GetAttribute("CoreRarity")
						local sizeLevel = orb:GetAttribute("CoreSizeLevel")
						if
							type(zoneIndex) == "number"
							and type(meteorId) == "number"
							and type(coreType) == "string"
							and type(rarity) == "string"
							and type(sizeLevel) == "number"
						then
							table.insert(cores, {
								Id = "",
								ItemKind = "Core",
								ZoneIndex = zoneIndex,
								MeteorId = meteorId,
								MeteorType = coreType,
								Rarity = rarity :: MeteorConfig.Rarity,
								SizeLevel = sizeLevel,
								Name = if coreType == "MagicOrb" then "Magic Orb" else nil,
								CashPerSec = nil,
							})
						end
					end
				end
			end
		end
	end
	return cores
end

-- Race-safe snapshot of currently incubating Orbs (returned as CoreItems so leaving mid-incubation never loses Orbs).
function Incubator.GetIncubatingCoresForSave(player: Player): { CoreInventory.CoreItem }
	local uid = player.UserId
	if leavingByUserId[uid] then
		return lastIncubatingByUserId[uid] or {}
	end
	return collectIncubatingCoresForUserId(uid)
end

local function applyFasterOrbsToActive(player: Player)
	if player:GetAttribute("HasPass_2098315931") ~= true or player:GetAttribute("OwnsFasterOrbs") ~= true then
		return
	end
	for orb, state in activeOrbs do
		if orb.Parent and orb:GetAttribute("OwnerUserId") == player.UserId and orb:GetAttribute("FasterOrbsApplied") ~= true then
			orb:SetAttribute("FasterOrbsApplied", true)
			state.Duration = math.max(1, math.ceil(state.Duration * 0.5))
			state.Remaining = math.max(0, state.Remaining * 0.5)
			orb:SetAttribute("Duration", state.Duration)
			orb:SetAttribute("RemainingTime", state.Remaining)
		end
	end
end

function Incubator.Init()
	if initialized then
		return
	end
	initialized = true

	local placeOrbRemote = Remotes.Get("PlaceOrb")
	local hatchOrbRemote = Remotes.Get("HatchOrb")
	local noticeRemote = Remotes.Get("Notice")
	local hatchAnimRemote = Remotes.Get("PlayHatchAnimation")

	placeOrbRemote.OnServerEvent:Connect(function(player: Player, orbId: any, worldPos: any)
		handlePlaceOrb(player, orbId, worldPos, noticeRemote)
	end)

	hatchOrbRemote.OnServerEvent:Connect(function(player: Player, orbInst: any)
		handleHatchOrbRequest(player, orbInst, noticeRemote, hatchAnimRemote)
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == "HatchPrompt" then
			handleHatchTriggered(prompt, player, noticeRemote, hatchAnimRemote)
		end
	end)

	local function hookPlayerFasterOrbs(player: Player)
		leavingByUserId[player.UserId] = nil
		lastIncubatingByUserId[player.UserId] = nil
		player:GetAttributeChangedSignal("OwnsFasterOrbs"):Connect(function()
			applyFasterOrbsToActive(player)
		end)
		player:GetAttributeChangedSignal("HasPass_2098315931"):Connect(function()
			applyFasterOrbsToActive(player)
		end)
	end
	Players.PlayerAdded:Connect(hookPlayerFasterOrbs)
	for _, player in Players:GetPlayers() do
		hookPlayerFasterOrbs(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local uid = player.UserId
		leavingByUserId[uid] = true
		lastIncubatingByUserId[uid] = collectIncubatingCoresForUserId(uid)
		task.delay(15, function()
			if not Players:GetPlayerByUserId(uid) then
				lastIncubatingByUserId[uid] = nil
				leavingByUserId[uid] = nil
			end
		end)

		lastNoticeByPlayer[player] = nil

		local plotsFolder = workspace:FindFirstChild("PlotSpawns")
		if plotsFolder then
			for _, plot in plotsFolder:GetChildren() do
				if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
					clearPlotOrbs(plot)
				end
			end
		end
	end)

	-- Watch PlotSpawns OwnerUserId changes so any released plot always cleans up cleanly
	task.spawn(function()
		while workspace:GetAttribute("MapReady") ~= true do
			task.wait(0.1)
		end

		local plotsFolder = workspace:WaitForChild("PlotSpawns")
		local function watchPlot(plot: Instance)
			if not plot:IsA("Model") then
				return
			end
			getOrCreateOrbsFolder(plot)
			plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
				local ownerId = plot:GetAttribute("OwnerUserId")
				if type(ownerId) ~= "number" or ownerId == 0 then
					clearPlotOrbs(plot)
				end
			end)
		end

		plotsFolder.ChildAdded:Connect(watchPlot)
		for _, plot in plotsFolder:GetChildren() do
			watchPlot(plot)
		end
	end)

	-- Track ReplicatedStorage/GameState/Phase for x30 Meteor Shower incubation boost
	local phaseValue: StringValue? = nil
	local lastPhase = "Active"
	task.spawn(function()
		local gameState = ReplicatedStorage:WaitForChild("GameState")
		local phase = gameState:WaitForChild("Phase")
		if phase:IsA("StringValue") then
			phaseValue = phase
			lastPhase = phase.Value
		end
	end)

	-- Heartbeat-driven server incubation countdown (1x in Active, 30x during Shower)
	RunService.Heartbeat:Connect(function(dt: number)
		local currentPhase = if phaseValue then phaseValue.Value else "Active"
		local phaseChanged = currentPhase ~= lastPhase
		lastPhase = currentPhase

		local speed = if currentPhase == "Shower" then SHOWER_SPEED_MULT else 1
		local now = os.clock()
		local clampedDt = math.min(dt, 0.25)

		for orb, state in activeOrbs do
			if not orb.Parent or orb:GetAttribute("State") ~= "Incubating" then
				activeOrbs[orb] = nil
				continue
			end

			state.Remaining = math.max(0, state.Remaining - clampedDt * speed)

			if state.Remaining <= 0 then
				activeOrbs[orb] = nil
				orb:SetAttribute("RemainingTime", 0)
				orb:SetAttribute("State", "Ready")
				local hatchPrompt = state.Anchor:FindFirstChild("HatchPrompt")
				if hatchPrompt and hatchPrompt:IsA("ProximityPrompt") then
					hatchPrompt.Enabled = true
				end
			elseif phaseChanged or (now - state.LastSyncTime >= ATTRIBUTE_SYNC_INTERVAL) then
				state.LastSyncTime = now
				orb:SetAttribute("RemainingTime", state.Remaining)
			end
		end
	end)
end

return Incubator
