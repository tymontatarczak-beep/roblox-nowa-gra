--!strict
-- Manages each player's 3D candy pickaxe Tool (spawn, EquippedPickaxeId changes, instant swap, and auto-equip helper).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local PickaxeModel = require(Shared:WaitForChild("PickaxeModel"))

local PickaxeTool = {}

local function getTargetPickaxeId(player: Player): string
	local idAttr = player:GetAttribute("EquippedPickaxeId")
	if type(idAttr) == "string" then
		local cfg = PickaxeConfig.Get(idAttr)
		if cfg then
			return cfg.Id
		end
	end
	local legacyAttr = player:GetAttribute("EquippedPickaxe")
	if type(legacyAttr) == "string" then
		local cfg = PickaxeConfig.Get(legacyAttr)
		if cfg then
			return cfg.Id
		end
	end
	return PickaxeConfig.DefaultId
end

local function isPickaxeTool(inst: Instance): boolean
	if not inst:IsA("Tool") then
		return false
	end
	if inst:GetAttribute("PickaxeId") ~= nil then
		return true
	end
	return PickaxeConfig.Get(inst.Name) ~= nil
end

local function isBusyHoldingOther(player: Player): boolean
	if player:GetAttribute("CarriedRockId") ~= nil or player:GetAttribute("CarriedRockZone") ~= nil then
		return true
	end
	if player:GetAttribute("HeldHotbarItemId") ~= nil then
		return true
	end
	return false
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

local function getAuraZone(player: Player): number
	local attr = player:GetAttribute("IndexPickaxeAuraZone")
	if type(attr) == "number" and attr > 0 then
		return math.floor(attr)
	end
	return 0
end

local function applyAuraToContainer(container: Instance?, auraZone: number)
	if not container then
		return
	end
	for _, child in container:GetChildren() do
		if isPickaxeTool(child) then
			PickaxeModel.ApplyIndexAura(child, auraZone)
		end
	end
end

local function givePickaxe(player: Player, equipImmediately: boolean)
	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 10)
	if not backpack or not backpack:IsA("Backpack") then
		return
	end

	local character = player.Character
	local wasEquipped = clearPickaxeTools(character)
	clearPickaxeTools(backpack)

	local targetId = getTargetPickaxeId(player)
	local tool = PickaxeModel.CreateTool(targetId)
	PickaxeModel.ApplyIndexAura(tool, getAuraZone(player))
	tool.Parent = backpack

	local shouldEquip = (equipImmediately or wasEquipped) and not isBusyHoldingOther(player)
	if shouldEquip and character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			humanoid:EquipTool(tool)
		end
	end
end

function PickaxeTool.SwapPickaxe(player: Player, equipIfFree: boolean?)
	if player.Character then
		givePickaxe(player, equipIfFree == true)
	end
end

function PickaxeTool.EnsureEquipped(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid and humanoid.Health > 0) then
		return
	end

	local targetId = getTargetPickaxeId(player)
	for _, child in character:GetChildren() do
		if isPickaxeTool(child) and child:GetAttribute("PickaxeId") == targetId then
			return
		end
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		local tool: Tool? = nil
		for _, child in backpack:GetChildren() do
			if isPickaxeTool(child) and child:GetAttribute("PickaxeId") == targetId then
				tool = child :: Tool
				break
			end
		end
		if tool then
			humanoid:EquipTool(tool)
			return
		end
	end

	-- Fallback if player somehow lost their pickaxe tool or has an outdated model
	givePickaxe(player, true)
end

local function onCharacterAdded(player: Player, _character: Model)
	givePickaxe(player, false)
end

function PickaxeTool.RefreshAura(player: Player)
	local auraZone = getAuraZone(player)
	applyAuraToContainer(player.Character, auraZone)
	applyAuraToContainer(player:FindFirstChildOfClass("Backpack"), auraZone)
end

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	player:GetAttributeChangedSignal("IndexPickaxeAuraZone"):Connect(function()
		PickaxeTool.RefreshAura(player)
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
