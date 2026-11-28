--!strict
-- Server-side Training Treadmill Upgrade system:
-- Tracks TrainingLevel (1..5), validates Cash & 2.2s animation lock,
-- handles RemoteEvent ("UpgradeTraining") triggered by clicking the owner's SurfaceGui sign,
-- swaps TreadmillModel mid-smoke at 1.35s, and notifies clients via "TrainingUpgraded".
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrainingConfig = require(Shared:WaitForChild("TrainingConfig"))
local Remotes = require(script.Parent.Remotes)
local Training = require(script.Parent.Training)

local UPGRADE_LOCK_DURATION = 2.2
local SWAP_DELAY = 1.35
local FINALIZE_DELAY = 0.75

local upgradeTrainingRemote = Remotes.Get("UpgradeTraining")
local trainingUpgradedRemote = Remotes.Get("TrainingUpgraded")
local noticeRemote = Remotes.Get("Notice")

local trainingLevels: { [Player]: number } = {}
local upgradingUntil: { [Player]: number } = {}
local upgradeTokens: { [Player]: number } = {}

local function getCashValue(player: Player): NumberValue?
	local leaderstats = player:FindFirstChild("leaderstats")
	local cash = leaderstats and leaderstats:FindFirstChild("Cash")
	if cash and cash:IsA("NumberValue") then
		return cash
	end
	return nil
end

local function findOwnedStation(player: Player): Model?
	local folder = workspace:FindFirstChild("TrainingStations")
	if not folder then
		return nil
	end
	for _, child in folder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
			return child
		end
	end
	return nil
end

local function getStationOrigin(station: Model): CFrame?
	local anchor = station:FindFirstChild("OriginAnchor")
	if anchor and anchor:IsA("BasePart") then
		return anchor.CFrame
	end
	if station.PrimaryPart then
		return station.PrimaryPart.CFrame
	end
	return nil
end

local function swapTreadmillModel(station: Model, newLevel: number, initialScale: number): Model?
	local originCf = getStationOrigin(station)
	if not originCf then
		return nil
	end

	local oldModel = station:FindFirstChild("TreadmillModel")
	if oldModel then
		oldModel:Destroy()
	end

	local newModel = TrainingConfig.BuildTreadmillModel(newLevel, originCf)
	if initialScale ~= 1 then
		newModel:ScaleTo(initialScale)
	end
	newModel.Parent = station
	return newModel
end

local function initPlayer(player: Player)
	local rawAttr = player:GetAttribute("TrainingLevel")
	local attrLevel = if type(rawAttr) == "number"
		then math.clamp(math.floor(rawAttr), 1, TrainingConfig.MAX_LEVEL)
		else 1
	if trainingLevels[player] == nil then
		trainingLevels[player] = attrLevel
	elseif attrLevel > trainingLevels[player] then
		trainingLevels[player] = attrLevel
	end
	player:SetAttribute("TrainingLevel", trainingLevels[player])
end

Players.PlayerAdded:Connect(initPlayer)
for _, player in Players:GetPlayers() do
	initPlayer(player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	trainingLevels[player] = nil
	upgradingUntil[player] = nil
	upgradeTokens[player] = nil
end)

local function handleUpgradeRequest(player: Player, explicitStation: Model?)
	initPlayer(player)

	local now = os.clock()
	if now < (upgradingUntil[player] or 0) then
		return
	end

	local station = explicitStation or findOwnedStation(player)
	if not station then
		return
	end
	if station:GetAttribute("OwnerUserId") ~= player.UserId then
		return
	end
	if station:GetAttribute("IsUpgrading") == true then
		return
	end

	local currentLevel = trainingLevels[player] or 1
	if currentLevel >= TrainingConfig.MAX_LEVEL then
		return
	end

	local nextCfg = TrainingConfig.GetNext(currentLevel)
	if not nextCfg then
		return
	end

	local cashVal = getCashValue(player)
	if not cashVal then
		return
	end

	if cashVal.Value < nextCfg.Price then
		local missing = math.max(1, math.ceil(nextCfg.Price - cashVal.Value))
		noticeRemote:FireClient(
			player,
			string.format('💸 Need <font color="#FF5A68">%s</font> more Cash!', TrainingConfig.FormatCash(missing))
		)
		return
	end

	-- Stop active training so player is never stuck inside the rebuilding treadmill
	Training.Stop(player)

	cashVal.Value -= nextCfg.Price
	local newLevel = currentLevel + 1
	trainingLevels[player] = newLevel
	upgradingUntil[player] = now + UPGRADE_LOCK_DURATION

	player:SetAttribute("TrainingLevel", newLevel)
	station:SetAttribute("TrainingLevel", newLevel)
	station:SetAttribute("IsUpgrading", true)

	trainingUpgradedRemote:FireAllClients(player, station, currentLevel, newLevel)

	local ownerUserId = player.UserId
	local token = (upgradeTokens[player] or 0) + 1
	upgradeTokens[player] = token
	task.spawn(function()
		task.wait(SWAP_DELAY)
		if upgradeTokens[player] ~= token or not station.Parent or station:GetAttribute("OwnerUserId") ~= ownerUserId then
			return
		end

		local newModel = swapTreadmillModel(station, newLevel, 0.15)

		task.wait(FINALIZE_DELAY)
		if upgradeTokens[player] ~= token then
			return
		end
		if newModel and newModel.Parent == station then
			newModel:ScaleTo(1.0)
		end
		if station.Parent and station:GetAttribute("OwnerUserId") == ownerUserId then
			station:SetAttribute("IsUpgrading", false)
		end
	end)
end

upgradeTrainingRemote.OnServerEvent:Connect(function(player: Player)
	handleUpgradeRequest(player, nil)
end)

-- Server-only BindableFunction for Robux Shop instant Training Rock upgrades (skips Cash check, plays full animation)
local function executeFreeUpgrade(player: Player): (boolean, number, string?)
	initPlayer(player)

	local currentLevel = trainingLevels[player] or 1
	if currentLevel >= TrainingConfig.MAX_LEVEL then
		return false, currentLevel, "AlreadyMaxed"
	end

	local station = findOwnedStation(player)
	if not station then
		-- Still level up the player's TrainingLevel even if station isn't spawned yet
		local newLevel = currentLevel + 1
		trainingLevels[player] = newLevel
		player:SetAttribute("TrainingLevel", newLevel)
		return true, newLevel, nil
	end

	Training.Stop(player)

	local now = os.clock()
	local newLevel = currentLevel + 1
	trainingLevels[player] = newLevel
	upgradingUntil[player] = now + UPGRADE_LOCK_DURATION

	player:SetAttribute("TrainingLevel", newLevel)
	station:SetAttribute("TrainingLevel", newLevel)
	station:SetAttribute("IsUpgrading", true)

	trainingUpgradedRemote:FireAllClients(player, station, currentLevel, newLevel)

	local ownerUserId = player.UserId
	local token = (upgradeTokens[player] or 0) + 1
	upgradeTokens[player] = token
	task.spawn(function()
		task.wait(SWAP_DELAY)
		if upgradeTokens[player] ~= token or not station.Parent or station:GetAttribute("OwnerUserId") ~= ownerUserId then
			return
		end

		local newModel = swapTreadmillModel(station, newLevel, 0.15)

		task.wait(FINALIZE_DELAY)
		if upgradeTokens[player] ~= token then
			return
		end
		if newModel and newModel.Parent == station then
			newModel:ScaleTo(1.0)
		end
		if station.Parent and station:GetAttribute("OwnerUserId") == ownerUserId then
			station:SetAttribute("IsUpgrading", false)
		end
	end)

	return true, newLevel, nil
end

local forceUpgradeFn = Instance.new("BindableFunction")
forceUpgradeFn.Name = "ForceUpgradeTrainingRock"
forceUpgradeFn.OnInvoke = function(player: Player)
	return executeFreeUpgrade(player)
end
forceUpgradeFn.Parent = ServerStorage

-- Server-only BindableFunction to restore persisted Training Rock level on join
local restoreLevelFn = Instance.new("BindableFunction")
restoreLevelFn.Name = "RestoreTrainingRockLevel"
restoreLevelFn.OnInvoke = function(player: Player, savedLevel: number)
	initPlayer(player)
	local clamped = math.clamp(math.floor(savedLevel), 1, TrainingConfig.MAX_LEVEL)
	if clamped <= (trainingLevels[player] or 1) then
		return trainingLevels[player] or 1
	end
	trainingLevels[player] = clamped
	player:SetAttribute("TrainingLevel", clamped)

	task.spawn(function()
		for _ = 1, 20 do
			local station = findOwnedStation(player)
			if station and station.Parent then
				station:SetAttribute("TrainingLevel", clamped)
				swapTreadmillModel(station, clamped, 1.0)
				break
			end
			task.wait(0.25)
		end
	end)
	return clamped
end
restoreLevelFn.Parent = ServerStorage
