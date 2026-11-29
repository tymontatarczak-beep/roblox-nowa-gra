--!strict
-- Manages each player's 3D candy Pickaxe Tool (mining & training) AND 3D candy PvP Hammer Tool:
--   * Every player always receives their Pickaxe Tool + their PvP Hammer Tool (Starter Hammer on join/respawn,
--     or whichever higher tier Hammer they unlocked and equipped in the Gobbler Index).
--   * When a better Hammer is unlocked or selected in the Index, it cleanly replaces the old Hammer Tool in
--     the player's Backpack (or in hand if they were holding the Hammer).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HammerModel = require(Shared:WaitForChild("HammerModel"))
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

local function getTargetHammerTier(player: Player): number
	local tierAttr = player:GetAttribute("EquippedHammerTier")
	if type(tierAttr) == "number" then
		return math.clamp(math.floor(tierAttr), 0, 5)
	end
	local auraAttr = player:GetAttribute("IndexPickaxeAuraZone")
	if type(auraAttr) == "number" then
		return math.clamp(math.floor(auraAttr), 0, 5)
	end
	return 0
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

local function isHammerTool(inst: Instance): boolean
	if not inst:IsA("Tool") then
		return false
	end
	return inst:GetAttribute("HammerTier") ~= nil or inst:GetAttribute("IsHammer") == true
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

local function clearHammerTools(container: Instance?): boolean
	if not container then
		return false
	end
	local removed = false
	for _, child in container:GetChildren() do
		if isHammerTool(child) then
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

	local targetId = getTargetPickaxeId(player)
	local tool = PickaxeModel.CreateTool(targetId)
	tool.Parent = backpack

	local shouldEquip = (equipImmediately or wasEquipped) and not isBusyHoldingOther(player)
	if shouldEquip and character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			humanoid:EquipTool(tool)
		end
	end
end

local function giveHammer(player: Player, equipImmediately: boolean)
	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 10)
	if not backpack or not backpack:IsA("Backpack") then
		return
	end

	local character = player.Character
	local wasEquipped = clearHammerTools(character)
	clearHammerTools(backpack)

	local tier = getTargetHammerTier(player)
	local tool = HammerModel.CreateTool(tier)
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

function PickaxeTool.SwapHammer(player: Player, equipIfFree: boolean?)
	if player.Character then
		giveHammer(player, equipIfFree == true)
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

function PickaxeTool.EnsureHammerEquipped(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid and humanoid.Health > 0) then
		return
	end

	local targetTier = getTargetHammerTier(player)
	for _, child in character:GetChildren() do
		if isHammerTool(child) and child:GetAttribute("HammerTier") == targetTier then
			return
		end
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		local tool: Tool? = nil
		for _, child in backpack:GetChildren() do
			if isHammerTool(child) and child:GetAttribute("HammerTier") == targetTier then
				tool = child :: Tool
				break
			end
		end
		if tool then
			humanoid:EquipTool(tool)
			return
		end
	end

	giveHammer(player, true)
end

local function onCharacterAdded(player: Player, _character: Model)
	givePickaxe(player, false)
	giveHammer(player, false)
end

function PickaxeTool.RefreshAura(player: Player)
	PickaxeTool.SwapHammer(player, false)
end

local function setupPlayer(player: Player)
	if player:GetAttribute("EquippedHammerTier") == nil then
		local initTier = getTargetHammerTier(player)
		player:SetAttribute("EquippedHammerTier", initTier)
	end

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	player:GetAttributeChangedSignal("EquippedHammerTier"):Connect(function()
		PickaxeTool.SwapHammer(player, false)
	end)
	player:GetAttributeChangedSignal("IndexPickaxeAuraZone"):Connect(function()
		local auraTier = getTargetHammerTier(player)
		if player:GetAttribute("EquippedHammerTier") ~= auraTier then
			player:SetAttribute("EquippedHammerTier", auraTier)
		else
			PickaxeTool.SwapHammer(player, false)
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
