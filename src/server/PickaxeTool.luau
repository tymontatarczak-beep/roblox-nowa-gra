--!strict
-- Testowy kilof (placeholder z 2 części) dawany do Backpack przy spawnie
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PickaxeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickaxeConfig"))

local PickaxeTool = {}

local function createTool(name: string): Tool
	local tool = Instance.new("Tool")
	tool.Name = name
	tool.ToolTip = name .. " kilof"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.Grip = CFrame.new(0, -1, 0) * CFrame.Angles(math.rad(90), 0, 0)

	-- trzonek
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 3.5, 0.4)
	handle.Color = Color3.fromRGB(121, 85, 48)
	handle.Material = Enum.Material.Wood
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool

	-- głowica
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(2.4, 0.5, 0.5)
	head.Color = Color3.fromRGB(130, 130, 130)
	head.Material = Enum.Material.Slate
	head.CanCollide = false
	head.Massless = true
	head.CFrame = handle.CFrame * CFrame.new(0, 1.6, 0)
	head.Parent = tool

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = head
	weld.Parent = handle

	return tool
end

local function onCharacterAdded(player: Player, _character: Model)
	local backpack = player:WaitForChild("Backpack", 10)
	if not backpack then
		return
	end
	-- Backpack jest czyszczony przy respawnie, więc dajemy nowy kilof
	local name = player:GetAttribute("Pickaxe")
	if type(name) ~= "string" then
		name = PickaxeConfig.Default
	end
	createTool(name :: string).Parent = backpack
end

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

function PickaxeTool.Init()
	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

return PickaxeTool
