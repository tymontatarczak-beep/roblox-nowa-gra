--!strict
-- Statystyki graczy (leaderstats), atrybut kilofa i obsługa TrainStrength
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PickaxeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickaxeConfig"))

local COOLDOWN = 0.4

local Stats = {}

local lastTrain: { [Player]: number } = {}

local function setupPlayer(player: Player)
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
	player:SetAttribute("Pickaxe", PickaxeConfig.Default)
end

local function onTrain(player: Player)
	local now = os.clock()
	if now - (lastTrain[player] or 0) < COOLDOWN then
		return
	end

	-- gracz musi trzymać swój aktualny kilof
	local pickaxeName = player:GetAttribute("Pickaxe")
	local config = if type(pickaxeName) == "string" then PickaxeConfig.ByName[pickaxeName] else nil
	if not config then
		return
	end
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	if not tool or tool.Name ~= config.Name then
		return
	end

	local leaderstats = player:FindFirstChild("leaderstats")
	local strength = leaderstats and leaderstats:FindFirstChild("Strength")
	if not strength or not strength:IsA("NumberValue") then
		return
	end

	lastTrain[player] = now
	strength.Value += config.StrengthGain
end

function Stats.Init()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end

	local trainRemote = remotes:FindFirstChild("TrainStrength")
	if not trainRemote then
		trainRemote = Instance.new("RemoteEvent")
		trainRemote.Name = "TrainStrength"
		trainRemote.Parent = remotes
	end
	(trainRemote :: RemoteEvent).OnServerEvent:Connect(onTrain)

	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastTrain[player] = nil
	end)
end

return Stats
