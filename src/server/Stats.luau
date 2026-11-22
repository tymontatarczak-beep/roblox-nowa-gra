--!strict
-- Leaderstats, equipped pickaxe attribute and auto-training loop (any part tagged "TrainingPad", see MapLayout)
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PickaxeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickaxeConfig"))

local TICK = 0.5
local PAD_TAG = "TrainingPad"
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

local function isOnAnyPad(player: Player): boolean
	for _, inst in CollectionService:GetTagged(PAD_TAG) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(workspace) and isOnPad(player, inst) then
			return true
		end
	end
	return false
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
			for _, player in Players:GetPlayers() do
				local leaderstats = player:FindFirstChild("leaderstats")
				local strength = leaderstats and leaderstats:FindFirstChild("Strength")
				if not strength or not strength:IsA("NumberValue") then
					continue
				end
				local name = player:GetAttribute("EquippedPickaxe")
				local config = if type(name) == "string" then PickaxeConfig.ByName[name] else nil
				if config and isOnAnyPad(player) then
					strength.Value += config.StrengthGain
					remote:FireClient(player, config.StrengthGain)
				end
			end
		end
	end)
end

return Stats
