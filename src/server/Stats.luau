--!strict
-- Leaderstats, equipped pickaxe attribute and owner-only auto-training loop (Workspace/TrainingStations)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PickaxeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickaxeConfig"))

local TICK = 0.5
local MAX_HEIGHT_ABOVE = 8 -- max studs between pad top and HumanoidRootPart center

local Stats = {}

local function ensureRemote(): RemoteEvent
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local remote = remotes:FindFirstChild("StrengthGained")
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = "StrengthGained"
		remote.Parent = remotes
	end
	return remote :: RemoteEvent
end

local function setupPlayer(player: Player)
	if player:FindFirstChild("leaderstats") then
		return
	end
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"

	local strength = Instance.new("NumberValue")
	strength.Name = "Strength"
	strength.Value = 0
	strength.Parent = leaderstats

	local cash = Instance.new("NumberValue")
	cash.Name = "Cash"
	cash.Value = 0
	cash.Parent = leaderstats

	leaderstats.Parent = player
	player:SetAttribute("EquippedPickaxe", PickaxeConfig.Default)
end

local function isOnPad(player: Player, pad: BasePart): boolean
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return false
	end
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		return false
	end
	local rel = pad.CFrame:PointToObjectSpace(hrp.Position)
	local half = pad.Size / 2
	return math.abs(rel.X) <= half.X
		and math.abs(rel.Z) <= half.Z
		and rel.Y >= half.Y
		and rel.Y <= half.Y + MAX_HEIGHT_ABOVE
end

local function getOwnedStation(player: Player, stationsFolder: Instance): Model?
	local plotIndex = player:GetAttribute("AssignedPlotIndex")
	if type(plotIndex) == "number" then
		local station = stationsFolder:FindFirstChild("Training_" .. plotIndex)
		if station and station:IsA("Model") and station:GetAttribute("OwnerUserId") == player.UserId then
			return station
		end
	end
	for _, child in stationsFolder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
			return child
		end
	end
	return nil
end

local function setStationSparks(station: Model, enabled: boolean)
	local boulder = station:FindFirstChild("Boulder")
	local sparks = boulder and boulder:FindFirstChild("TrainingSparks")
	if sparks and sparks:IsA("ParticleEmitter") and sparks.Enabled ~= enabled then
		sparks.Enabled = enabled
	end
end

function Stats.Init()
	local remote = ensureRemote()

	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	task.spawn(function()
		while true do
			task.wait(TICK)
			local stationsFolder = workspace:FindFirstChild("TrainingStations")
			if not stationsFolder then
				continue
			end

			local activeStations: { [Model]: boolean } = {}

			for _, player in Players:GetPlayers() do
				local station = getOwnedStation(player, stationsFolder)
				if not station then
					continue
				end
				local pad = station:FindFirstChild("TrainingPad")
				if not pad or not pad:IsA("BasePart") or not isOnPad(player, pad) then
					continue
				end

				activeStations[station] = true

				local leaderstats = player:FindFirstChild("leaderstats")
				local strength = leaderstats and leaderstats:FindFirstChild("Strength")
				if not strength or not strength:IsA("NumberValue") then
					continue
				end
				local name = player:GetAttribute("EquippedPickaxe")
				local config = if type(name) == "string" then PickaxeConfig.ByName[name] else nil
				if config then
					strength.Value += config.StrengthGain
					remote:FireClient(player, config.StrengthGain)
				end
			end

			for _, child in stationsFolder:GetChildren() do
				if not child:IsA("Model") then
					continue
				end
				local nowInUse = activeStations[child] == true
				if child:GetAttribute("IsInUse") ~= nowInUse then
					child:SetAttribute("IsInUse", nowInUse)
				end
				setStationSparks(child, nowInUse)
			end
		end
	end)
end

return Stats
