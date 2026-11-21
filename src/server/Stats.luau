--!strict
-- Leaderstats, equipped pickaxe attribute, TrainingPad and auto-training loop
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PickaxeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickaxeConfig"))

local TICK = 0.5
local PAD_SIZE = Vector3.new(12, 1, 12)
local MAX_HEIGHT_ABOVE = 8 -- max studs between pad top and HumanoidRootPart center

local Stats = {}

local function ensurePad(): Part
	local existing = workspace:FindFirstChild("TrainingPad")
	if existing and existing:IsA("Part") then
		return existing
	end

	local pad = Instance.new("Part")
	pad.Name = "TrainingPad"
	pad.Size = PAD_SIZE
	pad.Anchored = true
	pad.Color = Color3.fromRGB(0, 140, 255)
	pad.Material = Enum.Material.Neon

	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawn then
		local groundY = spawn.Position.Y - spawn.Size.Y / 2
		local pos = (spawn.CFrame * CFrame.new(0, 0, -15)).Position
		pad.Position = Vector3.new(pos.X, groundY + PAD_SIZE.Y / 2, pos.Z)
	else
		pad.Position = Vector3.new(0, 0.5, -15)
	end
	pad.Parent = workspace
	return pad
end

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

local function isOnPad(player: Player, pad: Part): boolean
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

function Stats.Init()
	local pad = ensurePad()
	local remote = ensureRemote()

	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	task.spawn(function()
		while true do
			task.wait(TICK)
			for _, player in Players:GetPlayers() do
				if not pad.Parent then
					pad = ensurePad()
				end
				local leaderstats = player:FindFirstChild("leaderstats")
				local strength = leaderstats and leaderstats:FindFirstChild("Strength")
				if not strength or not strength:IsA("NumberValue") then
					continue
				end
				local name = player:GetAttribute("EquippedPickaxe")
				local config = if type(name) == "string" then PickaxeConfig.ByName[name] else nil
				if config and isOnPad(player, pad) then
					strength.Value += config.StrengthGain
					remote:FireClient(player, config.StrengthGain)
				end
			end
		end
	end)
end

return Stats
