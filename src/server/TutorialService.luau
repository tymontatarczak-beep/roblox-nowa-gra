--!strict
-- Server-authoritative New Player Interactive Tutorial service:
-- 1) Persists completion flag in DataStore ("PlayerTutorial_LAUNCH_V1").
--    Supports Studio-only `TutorialConfig.FORCE_TUTORIAL_IN_STUDIO = true` for easy testing.
-- 2) Step 1: Train to 10 Strength. At 5 Strength, freezes player & prompts purple Boost button click.
--    Clicking unfreezes, restores WalkSpeed (+50% base), and triggers 2x purple boost.
-- 3) Step 2: Spawns a personal Tutorial Meteor (server-tracked, client-rendered ONLY for that player)
--    near spawn/base entrance. Tuned to ~5s mining at 10 Strength; rewards a starter Orb directly to inventory.
-- 4) Step 3: Guides player to Base to place & hatch their first Orb. On hatch, completes & saves tutorial.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local SpeedConfig = require(Shared:WaitForChild("SpeedConfig"))
local TutorialConfig = require(Shared:WaitForChild("TutorialConfig"))

local CoreInventory = require(script.Parent.CoreInventory)
local DevDataReset = require(script.Parent.DevDataReset)
local PickaxeTool = require(script.Parent.PickaxeTool)
local Remotes = require(script.Parent.Remotes)
local Training = require(script.Parent.Training)

type PlayerTutorialState = {
	Completed: boolean,
	Loaded: boolean,
	Step: number,
	BoostPromptTriggered: boolean,
	BoostPromptDone: boolean,
	Frozen: boolean,
	MeteorPos: Vector3?,
	MeteorHitsLeft: number,
	MeteorMaxHits: number,
	MiningToken: number,
	IsMiningTutorial: boolean,
	StrengthConn: RBXScriptConnection?,
	CharConn: RBXScriptConnection?,
}

local TutorialService = {}

local tutorialStore: DataStore? = nil
do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(TutorialConfig.DATASTORE_NAME)
	end)
	if ok and store then
		tutorialStore = store :: DataStore
	end
end

local states: { [Player]: PlayerTutorialState } = {}
local pendingCompletionSave: { [number]: boolean } = {}
local initialized = false

local stateSyncRemote: RemoteEvent? = nil
local boostClickedRemote: RemoteEvent? = nil
local mineStartRemote: RemoteEvent? = nil
local mineStopRemote: RemoteEvent? = nil
local meteorHitRemote: RemoteEvent? = nil
local completedRemote: RemoteEvent? = nil
local requestStateRemote: RemoteEvent? = nil
local noticeRemote: RemoteEvent? = nil

local function getStoreKey(userId: number): string
	return "tutorial_" .. tostring(userId)
end

local function isForceTutorialInStudio(): boolean
	return RunService:IsStudio() and TutorialConfig.FORCE_TUTORIAL_IN_STUDIO == true
end

local function getStrength(player: Player): number
	local leaderstats = player:FindFirstChild("leaderstats")
	local strength = leaderstats and leaderstats:FindFirstChild("Strength")
	return if strength and strength:IsA("NumberValue") then strength.Value else 0
end

local function getRootAndHumanoid(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and hrp and hrp:IsA("BasePart") then
		return hrp, humanoid
	end
	return nil, nil
end

local function applyPlayerAttributes(player: Player, st: PlayerTutorialState)
	if not player.Parent then
		return
	end
	player:SetAttribute("TutorialActive", not st.Completed and st.Step > 0)
	player:SetAttribute("TutorialStep", st.Step)
	player:SetAttribute("TutorialBoostPrompt", st.BoostPromptTriggered and not st.BoostPromptDone)
	player:SetAttribute("TutorialFrozen", st.Frozen)
end

local function syncClient(player: Player)
	local st = states[player]
	if not st or not player.Parent or not stateSyncRemote then
		return
	end
	stateSyncRemote:FireClient(player, {
		Completed = st.Completed,
		Step = st.Step,
		BoostPromptActive = st.BoostPromptTriggered and not st.BoostPromptDone,
		Frozen = st.Frozen,
		MeteorPos = st.MeteorPos,
		MeteorHitsLeft = st.MeteorHitsLeft,
		MeteorMaxHits = st.MeteorMaxHits,
		MeteorZone = TutorialConfig.METEOR_ZONE,
		MeteorId = TutorialConfig.METEOR_ID,
		MeteorSizeLevel = TutorialConfig.METEOR_SIZE_LEVEL,
	})
end

local function setFrozen(player: Player, st: PlayerTutorialState, frozen: boolean)
	st.Frozen = frozen
	applyPlayerAttributes(player, st)

	local _, humanoid = getRootAndHumanoid(player)
	if not humanoid then
		return
	end

	if frozen then
		humanoid.WalkSpeed = 0
	else
		-- Restore new +50% WalkSpeed unless currently locked on treadmill or carrying a rock
		if player:GetAttribute("IsTraining") ~= true and player:GetAttribute("CarriedRockZone") == nil then
			humanoid.WalkSpeed = SpeedConfig.GetEffectiveWalkSpeed(player)
		end
	end
end

local MEADOW_EDGE_MARGIN = 8
local MEADOW_OBSTACLE_PADDING = 7.5
local MEADOW_METEOR_PADDING = 9
local MEADOW_MIN_PLAYER_DIST = 7

type MeadowObstacle = { pos: Vector3, radius: number }

local function getMeadowObstacles(zoneModel: Instance): { MeadowObstacle }
	local list: { MeadowObstacle } = {}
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

local function getActiveMeteorPositions(): { Vector3 }
	local list: { Vector3 } = {}
	local activeFolder = workspace:FindFirstChild("ActiveMeteors")
	if not activeFolder then
		return list
	end
	for _, child in activeFolder:GetChildren() do
		if child:IsA("Model") then
			local pos = if child.PrimaryPart then child.PrimaryPart.Position else child:GetPivot().Position
			table.insert(list, Vector3.new(pos.X, 0, pos.Z))
		end
	end
	return list
end

local function isClearOfMeadowObstacles(worldPos: Vector3, obstacles: { MeadowObstacle }): boolean
	local flat = Vector3.new(worldPos.X, 0, worldPos.Z)
	for _, obs in obstacles do
		if (flat - obs.pos).Magnitude < obs.radius + MEADOW_OBSTACLE_PADDING then
			return false
		end
	end
	return true
end

local function isClearOfActiveMeteors(worldPos: Vector3, activeMeteors: { Vector3 }): boolean
	local flat = Vector3.new(worldPos.X, 0, worldPos.Z)
	for _, mPos in activeMeteors do
		if (flat - mPos).Magnitude < MEADOW_METEOR_PADDING then
			return false
		end
	end
	return true
end

local function getPlayerReferencePosition(player: Player): Vector3
	local hrp = getRootAndHumanoid(player)
	if hrp then
		return hrp.Position
	end
	local plotsFolder = workspace:FindFirstChild("PlotSpawns")
	local plotIndex = player:GetAttribute("AssignedPlotIndex")
	if plotsFolder and type(plotIndex) == "number" then
		local plot = plotsFolder:FindFirstChild("Plot_" .. tostring(plotIndex))
		if plot and plot:IsA("Model") then
			local base = plot.PrimaryPart or plot:FindFirstChild("Base")
			if base and base:IsA("BasePart") then
				return base.Position
			end
		end
	end
	return TutorialConfig.METEOR_FALLBACK_POS
end

local function computeTutorialMeteorPosition(player: Player): Vector3
	-- Wait briefly if map is still initializing
	local waitStart = os.clock()
	while workspace:GetAttribute("MapReady") ~= true and (os.clock() - waitStart) < 5 do
		task.wait(0.1)
	end

	local zonesFolder = workspace:FindFirstChild("MeteorZones")
	local meadowZone = zonesFolder and zonesFolder:FindFirstChild("Zone_1")
	local area = meadowZone and meadowZone:FindFirstChild("SpawnArea")
	local floor = meadowZone and meadowZone:FindFirstChild("Floor")
	if not (meadowZone and area and floor and area:IsA("BasePart") and floor:IsA("BasePart")) then
		return TutorialConfig.METEOR_FALLBACK_POS
	end

	local groundY = floor.Position.Y + floor.Size.Y / 2
	local half = area.Size / 2
	local marginX = math.min(MEADOW_EDGE_MARGIN, math.max(2, half.X - 2))
	local marginZ = math.min(MEADOW_EDGE_MARGIN, math.max(2, half.Z - 2))
	local minLocalX, maxLocalX = -half.X + marginX, half.X - marginX
	local minLocalZ, maxLocalZ = -half.Z + marginZ, half.Z - marginZ

	local obstacles = getMeadowObstacles(meadowZone)
	local activeMeteors = getActiveMeteorPositions()
	local playerPos = getPlayerReferencePosition(player)
	local playerFlat = Vector3.new(playerPos.X, 0, playerPos.Z)

	-- Project player's current position into the safe open interior of Meadow
	local localPlayer = area.CFrame:PointToObjectSpace(playerPos)
	local anchorLocalX = math.clamp(localPlayer.X, minLocalX, maxLocalX)
	local anchorLocalZ = math.clamp(localPlayer.Z, minLocalZ, maxLocalZ)

	local function evalCandidate(lx: number, lz: number, checkMeteors: boolean): (Vector3?, number)
		if lx < minLocalX or lx > maxLocalX or lz < minLocalZ or lz > maxLocalZ then
			return nil, math.huge
		end
		local worldPos = area.CFrame:PointToWorldSpace(Vector3.new(lx, 0, lz))
		local candidate = Vector3.new(worldPos.X, groundY, worldPos.Z)
		local flat = Vector3.new(candidate.X, 0, candidate.Z)
		local distToPlayer = (flat - playerFlat).Magnitude
		if distToPlayer < MEADOW_MIN_PLAYER_DIST then
			return nil, math.huge
		end
		if not isClearOfMeadowObstacles(candidate, obstacles) then
			return nil, math.huge
		end
		if checkMeteors and not isClearOfActiveMeteors(candidate, activeMeteors) then
			return nil, math.huge
		end
		return candidate, distToPlayer
	end

	-- 1) First check the direct nearest point in Meadow to the player
	local directPos = evalCandidate(anchorLocalX, anchorLocalZ, true)
	if directPos then
		return directPos
	end

	-- 2) Search expanding rings around the nearest Meadow point to find the closest open, safe spot
	local ringRadii = { 6, 10, 14, 18, 24, 32, 42, 54 }
	local angleSteps = 16

	for _, checkMeteors in { true, false } do
		local bestPos: Vector3? = nil
		local bestDist = math.huge

		-- Also test the direct anchor when relaxing active-meteor overlap
		if not checkMeteors then
			local relaxedDirect, relaxedDist = evalCandidate(anchorLocalX, anchorLocalZ, false)
			if relaxedDirect and relaxedDist < bestDist then
				bestPos = relaxedDirect
				bestDist = relaxedDist
			end
		end

		for _, radius in ringRadii do
			for step = 0, angleSteps - 1 do
				local angle = (step / angleSteps) * math.pi * 2
				local lx = anchorLocalX + math.cos(angle) * radius
				local lz = anchorLocalZ + math.sin(angle) * radius
				local cand, dist = evalCandidate(lx, lz, checkMeteors)
				if cand and dist < bestDist then
					bestPos = cand
					bestDist = dist
				end
			end
			if bestPos then
				return bestPos
			end
		end
	end

	-- Final guaranteed in-bounds Meadow fallback
	local fallbackWorld = area.CFrame:PointToWorldSpace(Vector3.new(anchorLocalX, 0, anchorLocalZ))
	return Vector3.new(fallbackWorld.X, groundY, fallbackWorld.Z)
end

local function enterStep2(player: Player, st: PlayerTutorialState)
	if st.Step ~= TutorialConfig.STEP_TRAIN then
		return
	end

	-- Ensure any freeze is cleared before moving to Step 2
	if st.Frozen then
		setFrozen(player, st, false)
	end
	st.BoostPromptDone = true

	-- Gently exit the training station so the player can run straight to their personal meteor
	if player:GetAttribute("IsTraining") == true then
		Training.Stop(player, true)
	end

	local maxHits = TutorialConfig.METEOR_MAX_HITS
	local meteorPos = computeTutorialMeteorPosition(player)

	st.Step = TutorialConfig.STEP_METEOR
	st.MeteorPos = meteorPos
	st.MeteorMaxHits = maxHits
	st.MeteorHitsLeft = maxHits
	st.IsMiningTutorial = false
	st.MiningToken += 1

	print(string.format(
		"[Tutorial] %s -> Step 2 (Strength: %d >= %d) | Spawning Tutorial Meteor at (%.1f, %.1f, %.1f) with %d hits",
		player.Name,
		math.floor(getStrength(player)),
		TutorialConfig.TARGET_STRENGTH,
		meteorPos.X,
		meteorPos.Y,
		meteorPos.Z,
		maxHits
	))

	applyPlayerAttributes(player, st)
	syncClient(player)

	if noticeRemote and player.Parent then
		noticeRemote:FireClient(
			player,
			'☄️ A <font color="#FFD43B">Tutorial Meteor</font> landed in <font color="#7CFF7A">Meadow</font>! Follow the arrow & break it!'
		)
	end
end

local function onStrengthChanged(player: Player, st: PlayerTutorialState)
	if st.Completed or st.Step ~= TutorialConfig.STEP_TRAIN then
		return
	end
	local strength = getStrength(player)

	-- Advance to Step 2 whenever Strength >= 10 (handles jumps like 8 -> 11 or 9 -> 12)
	if strength >= TutorialConfig.TARGET_STRENGTH then
		if st.BoostPromptTriggered and not st.BoostPromptDone then
			-- Never let the 5-Strength prompt block advancing to Step 2
			st.BoostPromptDone = true
			setFrozen(player, st, false)
		end
		enterStep2(player, st)
		return
	end

	-- Trigger 5-Strength purple boost highlight + freeze once
	if strength >= TutorialConfig.BOOST_PROMPT_STRENGTH and not st.BoostPromptTriggered then
		st.BoostPromptTriggered = true
		print(string.format("[Tutorial] %s reached %d Strength -> Purple Boost prompt", player.Name, math.floor(strength)))
		setFrozen(player, st, true)
		syncClient(player)
	end
end

local function handleBoostClicked(player: Player)
	local st = states[player]
	if not st or st.Completed or st.Step ~= TutorialConfig.STEP_TRAIN then
		return
	end

	local curStrength = getStrength(player)
	if not st.BoostPromptTriggered or st.BoostPromptDone then
		-- Safety: ensure never stuck frozen and advance if already >= 10 Strength
		if st.Frozen then
			setFrozen(player, st, false)
			syncClient(player)
		end
		if curStrength >= TutorialConfig.TARGET_STRENGTH then
			enterStep2(player, st)
		end
		return
	end

	st.BoostPromptDone = true
	setFrozen(player, st, false)
	print(string.format("[Tutorial] %s clicked Purple Boost (Strength: %d)", player.Name, math.floor(curStrength)))

	-- If Strength already >= 10 when clicking the purple boost, transition immediately to Step 2
	if curStrength >= TutorialConfig.TARGET_STRENGTH then
		enterStep2(player, st)
		return
	end

	-- Activate the real 2x purple training boost on the server if currently on the Training Rock
	Training.TriggerTutorialBoost(player)
	syncClient(player)
end

local function stopTutorialMining(st: PlayerTutorialState)
	st.IsMiningTutorial = false
	st.MiningToken += 1
end

local function handleMineStart(player: Player)
	local st = states[player]
	if not st or st.Completed or st.Step ~= TutorialConfig.STEP_METEOR then
		return
	end
	if not st.MeteorPos or st.MeteorHitsLeft <= 0 then
		return
	end
	if st.IsMiningTutorial then
		return
	end

	local hrp, humanoid = getRootAndHumanoid(player)
	if not hrp or not humanoid then
		return
	end

	local meteorPos = st.MeteorPos
	local dist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(meteorPos.X, 0, meteorPos.Z)).Magnitude
	if dist > MeteorConfig.StopMineRange + 3 then
		return
	end

	st.IsMiningTutorial = true
	st.MiningToken += 1
	local myToken = st.MiningToken

	PickaxeTool.EnsureEquipped(player)
	local flatTarget = Vector3.new(meteorPos.X, hrp.Position.Y, meteorPos.Z)
	if (flatTarget - hrp.Position).Magnitude > 0.1 then
		hrp.CFrame = CFrame.lookAt(hrp.Position, flatTarget)
	end

	task.spawn(function()
		while states[player] == st and st.IsMiningTutorial and st.MiningToken == myToken and st.Step == TutorialConfig.STEP_METEOR do
			local curHrp, curHum = getRootAndHumanoid(player)
			if not curHrp or not curHum or st.MeteorHitsLeft <= 0 then
				break
			end

			local curDist = (Vector3.new(curHrp.Position.X, 0, curHrp.Position.Z) - Vector3.new(meteorPos.X, 0, meteorPos.Z)).Magnitude
			if curDist > MeteorConfig.StopMineRange + 3 then
				break
			end

			PickaxeTool.EnsureEquipped(player)
			if curHum.MoveDirection.Magnitude < 0.05 then
				local lookTarget = Vector3.new(meteorPos.X, curHrp.Position.Y, meteorPos.Z)
				if (lookTarget - curHrp.Position).Magnitude > 0.1 then
					curHrp.CFrame = CFrame.lookAt(curHrp.Position, lookTarget)
				end
			end

			-- Fixed 5-hit Tutorial Meteor: every pickaxe hit removes exactly 1 hit
			st.MeteorHitsLeft = math.max(0, st.MeteorHitsLeft - 1)
			local destroyed = st.MeteorHitsLeft <= 0

			if meteorHitRemote and player.Parent then
				meteorHitRemote:FireClient(player, st.MeteorHitsLeft, st.MeteorMaxHits, destroyed)
			end

			if destroyed then
				st.IsMiningTutorial = false
				-- Grant starter Orb directly to the player's inventory
				CoreInventory.Add(
					player,
					TutorialConfig.METEOR_ZONE,
					TutorialConfig.METEOR_ID,
					TutorialConfig.METEOR_SIZE_LEVEL
				)

				st.Step = TutorialConfig.STEP_HATCH
				st.MeteorPos = nil
				print(string.format("[Tutorial] %s broke Tutorial Meteor (%d/%d) -> Step 3 (Hatch Orb)", player.Name, st.MeteorMaxHits, st.MeteorMaxHits))
				applyPlayerAttributes(player, st)
				syncClient(player)

				if noticeRemote and player.Parent then
					noticeRemote:FireClient(
						player,
						'🥚 Got your <font color="#52FF7A">Starter Orb</font>! Go to your Base & hatch it! 🏠'
					)
				end
				break
			end

			task.wait(TutorialConfig.METEOR_HIT_INTERVAL)
		end

		if states[player] == st and st.MiningToken == myToken then
			st.IsMiningTutorial = false
		end
	end)
end

local function saveCompletionByUserId(userId: number)
	if userId <= 0 or not tutorialStore or DevDataReset.IsSaveSuppressed(userId) then
		pendingCompletionSave[userId] = nil
		return
	end
	local ok = pcall(function()
		(tutorialStore :: DataStore):SetAsync(getStoreKey(userId), {
			Completed = true,
			CompletedAt = os.time(),
		})
	end)
	if ok then
		pendingCompletionSave[userId] = nil
	end
end

local function saveCompletion(player: Player)
	pendingCompletionSave[player.UserId] = true
	saveCompletionByUserId(player.UserId)
end

-- Called by Incubator when a player hatches any Orb
function TutorialService.NotifyOrbHatched(player: Player)
	local st = states[player]
	if not st or st.Completed then
		return
	end
	if st.Step ~= TutorialConfig.STEP_HATCH then
		return
	end

	st.Completed = true
	st.Step = TutorialConfig.STEP_NONE
	st.Frozen = false
	st.BoostPromptDone = true
	stopTutorialMining(st)
	print(string.format("[Tutorial] %s hatched Orb -> Tutorial Completed!", player.Name))

	applyPlayerAttributes(player, st)
	syncClient(player)

	if completedRemote and player.Parent then
		completedRemote:FireClient(player)
	end

	task.spawn(saveCompletion, player)
end

local function setupPlayer(player: Player)
	DevDataReset.WaitForPreloadReset(player.UserId)
	if not player.Parent then
		return
	end
	local st: PlayerTutorialState = {
		Completed = false,
		Loaded = false,
		Step = TutorialConfig.STEP_NONE,
		BoostPromptTriggered = false,
		BoostPromptDone = false,
		Frozen = false,
		MeteorPos = nil,
		MeteorHitsLeft = 0,
		MeteorMaxHits = 0,
		MiningToken = 0,
		IsMiningTutorial = false,
		StrengthConn = nil,
		CharConn = nil,
	}
	states[player] = st

	-- Load completion flag from DataStore (overridden in Studio when FORCE_TUTORIAL_IN_STUDIO = true)
	local completed = false
	if not isForceTutorialInStudio() and tutorialStore then
		local ok, saved = pcall(function()
			return (tutorialStore :: DataStore):GetAsync(getStoreKey(player.UserId))
		end)
		if ok and type(saved) == "table" and saved.Completed == true then
			completed = true
		end
	end

	if not player.Parent or states[player] ~= st then
		return
	end

	st.Loaded = true
	st.Completed = completed

	if completed then
		st.Step = TutorialConfig.STEP_NONE
		applyPlayerAttributes(player, st)
		syncClient(player)
		return
	end

	-- Wait briefly for leaderstats & plot assignment so everything is ready
	local leaderstats = player:WaitForChild("leaderstats", 10)
	local strengthVal = leaderstats and leaderstats:WaitForChild("Strength", 10)
	if not player.Parent or states[player] ~= st then
		return
	end

	-- Start at Step 1 (or skip straight to Step 2 if player already has >= 10 Strength)
	local curStrength = if strengthVal and strengthVal:IsA("NumberValue") then strengthVal.Value else 0
	if curStrength >= TutorialConfig.TARGET_STRENGTH then
		st.Step = TutorialConfig.STEP_TRAIN
		enterStep2(player, st)
	else
		st.Step = TutorialConfig.STEP_TRAIN
		print(string.format("[Tutorial] %s started Step 1 (Strength: %d/%d)", player.Name, math.floor(curStrength), TutorialConfig.TARGET_STRENGTH))
		applyPlayerAttributes(player, st)
		syncClient(player)
	end

	if strengthVal and strengthVal:IsA("NumberValue") then
		st.StrengthConn = strengthVal.Changed:Connect(function()
			onStrengthChanged(player, st)
		end)
	else
		warn("[Tutorial] Could not find leaderstats.Strength for " .. player.Name)
	end

	-- Safety: if player dies/respawns while frozen or mining, handle cleanly with zero soft-lock
	st.CharConn = player.CharacterAdded:Connect(function(character: Model)
		stopTutorialMining(st)
		if st.Frozen then
			local hum = character:WaitForChild("Humanoid", 5)
			if hum and hum:IsA("Humanoid") and st.Frozen then
				hum.WalkSpeed = 0
			end
		end
	end)
end

local function cleanupPlayer(player: Player)
	local st = states[player]
	if not st then
		return
	end
	stopTutorialMining(st)
	if st.StrengthConn then
		st.StrengthConn:Disconnect()
		st.StrengthConn = nil
	end
	if st.CharConn then
		st.CharConn:Disconnect()
		st.CharConn = nil
	end
	states[player] = nil
end

function TutorialService.Init()
	if initialized then
		return
	end
	initialized = true

	DevDataReset.RegisterCacheReset("TutorialService", function(userId: number, onlinePlayer: Player?)
		pendingCompletionSave[userId] = nil
		if onlinePlayer then
			cleanupPlayer(onlinePlayer)
			if onlinePlayer.Parent then
				onlinePlayer:SetAttribute("TutorialActive", false)
				onlinePlayer:SetAttribute("TutorialStep", TutorialConfig.STEP_NONE)
				onlinePlayer:SetAttribute("TutorialBoostPrompt", false)
				onlinePlayer:SetAttribute("TutorialFrozen", false)
			end
		end
	end)

	stateSyncRemote = Remotes.Get("TutorialStateSync")
	boostClickedRemote = Remotes.Get("TutorialBoostClicked")
	mineStartRemote = Remotes.Get("TutorialMineStart")
	mineStopRemote = Remotes.Get("TutorialMineStop")
	meteorHitRemote = Remotes.Get("TutorialMeteorHit")
	completedRemote = Remotes.Get("TutorialCompleted")
	requestStateRemote = Remotes.Get("RequestTutorialState")
	noticeRemote = Remotes.Get("Notice")

	;(boostClickedRemote :: RemoteEvent).OnServerEvent:Connect(handleBoostClicked)
	;(mineStartRemote :: RemoteEvent).OnServerEvent:Connect(handleMineStart)
	;(mineStopRemote :: RemoteEvent).OnServerEvent:Connect(function(player: Player)
		local st = states[player]
		if st then
			stopTutorialMining(st)
		end
	end)
	;(requestStateRemote :: RemoteEvent).OnServerEvent:Connect(function(player: Player)
		syncClient(player)
	end)

	Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(setupPlayer, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local uid = player.UserId
		local st = states[player]
		if st and st.Completed and pendingCompletionSave[uid] then
			saveCompletionByUserId(uid)
		end
		cleanupPlayer(player)
	end)

	game:BindToClose(function()
		local userIds: { number } = {}
		for uid, needsSave in pendingCompletionSave do
			if needsSave then
				table.insert(userIds, uid)
			end
		end
		if #userIds == 0 then
			return
		end
		local remaining = #userIds
		for _, uid in userIds do
			task.spawn(function()
				saveCompletionByUserId(uid)
				remaining -= 1
			end)
		end
		local deadline = os.clock() + 5.0
		while remaining > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return TutorialService
