--!strict
-- Leaderstats (Strength, Cash) and EquippedPickaxeId / PickaxeStrengthMult attribute initialization.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PickaxeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickaxeConfig"))

local Stats = {}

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

	local defaultCfg = PickaxeConfig.GetOrDefault(PickaxeConfig.DefaultId)
	player:SetAttribute("EquippedPickaxeId", defaultCfg.Id)
	player:SetAttribute("EquippedPickaxe", defaultCfg.Id)
	player:SetAttribute("PickaxeStrengthMult", defaultCfg.StrengthMult)
	if player:GetAttribute("SpeedLevel") == nil then
		player:SetAttribute("SpeedLevel", 0)
	end
	if player:GetAttribute("OwnsFasterOrbs") == nil then
		player:SetAttribute("OwnsFasterOrbs", false)
	end
	if player:GetAttribute("OwnsDoubleCash") == nil then
		player:SetAttribute("OwnsDoubleCash", false)
	end
	if player:GetAttribute("HasPass_2098315931") == nil then
		player:SetAttribute("HasPass_2098315931", false)
	end
	if player:GetAttribute("HasPass_2101891216") == nil then
		player:SetAttribute("HasPass_2101891216", false)
	end
end

function Stats.Init()
	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

return Stats
