--!strict
-- Assigns each joining player a free base (Plot_1..Plot_6) and its Practice Boulder (Training_1..Training_6),
-- updates OwnerUserId / OwnerDisplayName attributes, releases on leave, and teleports players to their base entrance on spawn / day end.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrainingConfig = require(Shared:WaitForChild("TrainingConfig"))

local PLOT_COUNT = 6

local PlotManager = {}

local ownerByIndex: { [number]: Player } = {}
local indexByPlayer: { [Player]: number } = {}
local ready = false

local function getPlot(index: number): Model?
	local folder = workspace:FindFirstChild("PlotSpawns")
	local plot = folder and folder:FindFirstChild("Plot_" .. index)
	return if plot and plot:IsA("Model") then plot else nil
end

local function getStation(index: number): Model?
	local folder = workspace:FindFirstChild("TrainingStations")
	local station = folder and folder:FindFirstChild("Training_" .. index)
	return if station and station:IsA("Model") then station else nil
end

local function disableStationSparks(station: Model)
	for _, desc in station:GetDescendants() do
		if desc:IsA("ParticleEmitter") then
			desc.Enabled = false
		end
	end
end

local function syncStationTreadmill(station: Model, level: number)
	local targetLevel = TrainingConfig.Get(level).Level
	station:SetAttribute("TrainingLevel", targetLevel)
	station:SetAttribute("IsUpgrading", false)

	local existing = station:FindFirstChild("TreadmillModel")
	local existingLevel = if existing then existing:GetAttribute("TrainingLevel") else nil
	if existingLevel ~= targetLevel then
		local anchor = station:FindFirstChild("OriginAnchor")
		local originCf = if anchor and anchor:IsA("BasePart")
			then anchor.CFrame
			elseif station.PrimaryPart then station.PrimaryPart.CFrame
			else nil
		if originCf then
			if existing then
				existing:Destroy()
			end
			local model = TrainingConfig.BuildTreadmillModel(targetLevel, originCf)
			model.Parent = station
		end
	end

	local sign = station:FindFirstChild("UpgradeSign")
	local prompt = sign and sign:FindFirstChild("UpgradePrompt", true)
	if prompt and prompt:IsA("ProximityPrompt") then
		local nextCfg = TrainingConfig.GetNext(targetLevel)
		if nextCfg then
			prompt.ActionText = string.format("Upgrade (%s)", TrainingConfig.FormatCash(nextCfg.Price))
			prompt.ObjectText = nextCfg.Name
		else
			prompt.ActionText = "MAX LEVEL"
			prompt.ObjectText = "Treadmill"
		end
	end

	disableStationSparks(station)
end

function PlotManager.TeleportToBase(player: Player): boolean
	local index = indexByPlayer[player]
	if not index then
		return false
	end
	local plot = getPlot(index)
	local base = plot and (plot.PrimaryPart or plot:FindFirstChild("Base"))
	if not base or not base:IsA("BasePart") then
		return false
	end
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not hrp or not hrp:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return false
	end

	-- Place safely in front of the base entrance arch, facing out toward the courtyard (-Z local)
	local targetCf = base.CFrame * CFrame.new(0, base.Size.Y / 2 + 3.5, -(base.Size.Z / 2) - 4)
	character:PivotTo(targetCf)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	return true
end

local function scheduleSpawnTeleport(player: Player, character: Model)
	task.spawn(function()
		local hrp = character:WaitForChild("HumanoidRootPart", 5)
		if not hrp or player.Character ~= character then
			return
		end
		-- Defer one frame so Roblox's default SpawnLocation placement finishes first
		task.defer(function()
			if player.Character == character then
				PlotManager.TeleportToBase(player)
			end
		end)
	end)
end

local function assignPlayer(player: Player)
	if indexByPlayer[player] then
		return
	end

	local freeIndex: number? = nil
	for i = 1, PLOT_COUNT do
		if ownerByIndex[i] == nil then
			freeIndex = i
			break
		end
	end
	if not freeIndex then
		return
	end

	ownerByIndex[freeIndex] = player
	indexByPlayer[player] = freeIndex
	player:SetAttribute("AssignedPlotIndex", freeIndex)

	local plot = getPlot(freeIndex)
	if plot then
		plot:SetAttribute("OwnerDisplayName", player.DisplayName)
		plot:SetAttribute("OwnerUserId", player.UserId)
	end

	local station = getStation(freeIndex)
	if station then
		station:SetAttribute("OwnerUserId", player.UserId)
		station:SetAttribute("IsInUse", false)
		local rawLevel = player:GetAttribute("TrainingLevel")
		local playerLevel = if type(rawLevel) == "number" then rawLevel else 1
		syncStationTreadmill(station, playerLevel)
	end

	player.CharacterAdded:Connect(function(character)
		scheduleSpawnTeleport(player, character)
	end)
	if player.Character then
		scheduleSpawnTeleport(player, player.Character)
	end
end

local function releasePlayer(player: Player)
	local index = indexByPlayer[player]
	if not index then
		return
	end
	indexByPlayer[player] = nil
	if ownerByIndex[index] == player then
		ownerByIndex[index] = nil
	end

	local plot = getPlot(index)
	if plot then
		plot:SetAttribute("OwnerDisplayName", "")
		plot:SetAttribute("OwnerUserId", 0)
	end

	local station = getStation(index)
	if station then
		station:SetAttribute("OwnerUserId", 0)
		station:SetAttribute("IsInUse", false)
		syncStationTreadmill(station, 1)
	end
end

function PlotManager.Init()
	if ready then
		return
	end
	ready = true

	task.spawn(function()
		while workspace:GetAttribute("MapReady") ~= true do
			task.wait(0.1)
		end

		Players.PlayerAdded:Connect(assignPlayer)
		Players.PlayerRemoving:Connect(releasePlayer)

		for _, player in Players:GetPlayers() do
			assignPlayer(player)
		end
	end)
end

return PlotManager
