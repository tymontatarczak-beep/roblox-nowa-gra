--!strict
-- Manages each player's blocky pickaxe Tool (spawn, EquippedPickaxe changes, and auto-equip helper).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local PickaxeModel = require(Shared:WaitForChild("PickaxeModel"))

local PickaxeTool = {}

local function getTargetPickaxeName(player: Player): string
	local name = player:GetAttribute("EquippedPickaxe")
	if type(name) == "string" and PickaxeConfig.ByName[name] then
		return name
	end
	return PickaxeConfig.Default
end

local function isPickaxeTool(inst: Instance): boolean
	return inst:IsA("Tool") and PickaxeConfig.ByName[inst.Name] ~= nil
end

local function clearPickaxeTools(container: Instance?): boolean
	if not container then
		return false
	end
	local removed = false
	for _, child in container:GetChildren() do
		if isPickaxeTool(child) then
			child:Destroy()
			removed = true
		end
	end
	return removed
end

local function givePickaxe(player: Player, equipImmediately: boolean)
	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 10)
	if not backpack or not backpack:IsA("Backpack") then
		return
	end

	local character = player.Character
	local wasEquipped = clearPickaxeTools(character)
	clearPickaxeTools(backpack)

	local tool = PickaxeModel.CreateTool(getTargetPickaxeName(player))
	tool.Parent = backpack

	if (equipImmediately or wasEquipped) and character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			humanoid:EquipTool(tool)
		end
	end
end

function PickaxeTool.EnsureEquipped(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid and humanoid.Health > 0) then
		return
	end

	local targetName = getTargetPickaxeName(player)
	local held = character:FindFirstChild(targetName)
	if held and held:IsA("Tool") then
		return
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		local tool = backpack:FindFirstChild(targetName)
		if not (tool and tool:IsA("Tool")) then
			for _, child in backpack:GetChildren() do
				if isPickaxeTool(child) then
					tool = child
					break
				end
			end
		end
		if tool and tool:IsA("Tool") then
			humanoid:EquipTool(tool)
			return
		end
	end

	-- Fallback if player somehow lost their pickaxe tool
	givePickaxe(player, true)
end

local function onCharacterAdded(player: Player, _character: Model)
	givePickaxe(player, false)
end

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	player:GetAttributeChangedSignal("EquippedPickaxe"):Connect(function()
		if player.Character then
			givePickaxe(player, false)
		end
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
