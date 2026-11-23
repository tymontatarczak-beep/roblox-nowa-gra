--!strict
-- Server-authoritative 3D held item in the player's right hand (visible to all players):
-- Equips the exact selected Orb (Core) or Goober from CoreInventory via EquipHotbarItem RemoteEvent.
-- Automatically cleans up on pickaxe equip, deselect, incubator placement, Carry Mode, training, death, or respawn.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))
local CoreInventory = require(script.Parent.CoreInventory)
local RockCarry = require(script.Parent.RockCarry)
local Remotes = require(script.Parent.Remotes)

local MODEL_NAME = "HeldHotbarItem"
local TARGET_ORB_SIZE = 1.4 -- ~1.4 studs diameter in hand
local TARGET_GOOBER_SIZE = 1.6 -- ~1.6 studs size in hand

local HeldItem = {}

local heldItemByPlayer: { [Player]: string? } = {}
local charConnsByPlayer: { [Player]: { RBXScriptConnection } } = {}
local initialized = false

local function destroyHandModel(character: Model?)
	if not character then
		return
	end
	local existing = character:FindFirstChild(MODEL_NAME)
	if existing then
		existing:Destroy()
	end
end

function HeldItem.GetHeldItemId(player: Player): string?
	return heldItemByPlayer[player]
end

function HeldItem.Clear(player: Player)
	heldItemByPlayer[player] = nil
	if player.Parent then
		player:SetAttribute("HeldHotbarItemId", nil)
	end
	destroyHandModel(player.Character)
end

function HeldItem.ClearIfHolding(player: Player, itemId: string)
	if heldItemByPlayer[player] == itemId then
		HeldItem.Clear(player)
	end
end

local function buildHeldModel(item: CoreInventory.CoreItem, targetCFrame: CFrame): (Model?, BasePart?)
	local rawModel: Model?
	local targetExtent: number

	local handScale = ZoneConfig.GetHandVisualScale(item.SizeLevel)
	if item.ItemKind == "Goober" then
		rawModel = GooberConfig.BuildGoober(item.ZoneIndex, item.MeteorId, 1.0, true, item.MeteorType)
		targetExtent = TARGET_GOOBER_SIZE * handScale
	else
		rawModel = CoreVisuals.BuildCore(item.ZoneIndex, item.MeteorId, 1.0, true)
		targetExtent = TARGET_ORB_SIZE * handScale
	end

	if not rawModel then
		return nil, nil
	end
	rawModel.Name = MODEL_NAME

	-- Normalize size nicely for hand holding
	local bbCFrame, bbSize = rawModel:GetBoundingBox()
	local maxAxis = math.max(bbSize.X, bbSize.Y, bbSize.Z, 0.01)
	local scaleFactor = targetExtent / maxAxis
	rawModel:ScaleTo(scaleFactor)

	-- Recompute bounding box after scaling and recenter all parts around origin (0, 0, 0)
	bbCFrame, _ = rawModel:GetBoundingBox()
	local centerOffset = bbCFrame.Position
	for _, desc in rawModel:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CFrame = desc.CFrame - centerOffset
		end
	end

	-- Create invisible GripRoot at model center and set as PrimaryPart
	local gripRoot = Instance.new("Part")
	gripRoot.Name = "GripRoot"
	gripRoot.Size = Vector3.new(0.2, 0.2, 0.2)
	gripRoot.CFrame = CFrame.new()
	gripRoot.Transparency = 1
	gripRoot.CanCollide = false
	gripRoot.CanQuery = false
	gripRoot.CanTouch = false
	gripRoot.Massless = true
	gripRoot.Anchored = true
	gripRoot.Parent = rawModel

	rawModel.PrimaryPart = gripRoot

	-- Move the ENTIRE model rigidly to the hand target CFrame BEFORE creating any WeldConstraints
	rawModel:PivotTo(targetCFrame)

	-- Configure physics flags on every BasePart and weld all sub-parts to GripRoot
	for _, desc in rawModel:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
			desc.Massless = true
			desc.Anchored = false

			if desc ~= gripRoot then
				local wc = Instance.new("WeldConstraint")
				wc.Part0 = gripRoot
				wc.Part1 = desc
				wc.Parent = desc
			end
		end
	end

	return rawModel, gripRoot
end

function HeldItem.Equip(player: Player, itemId: string?)
	if type(itemId) ~= "string" or itemId == "" then
		HeldItem.Clear(player)
		return
	end

	-- Block holding hotbar items during Carry Mode or Training
	if RockCarry.IsCarrying(player) or player:GetAttribute("IsTraining") == true then
		HeldItem.Clear(player)
		return
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid and humanoid.Health > 0) then
		HeldItem.Clear(player)
		return
	end

	-- Verify player actually owns this item
	local item = CoreInventory.GetById(player, itemId)
	if not item then
		HeldItem.Clear(player)
		return
	end

	-- Already holding this exact item with model intact
	if heldItemByPlayer[player] == item.Id and character:FindFirstChild(MODEL_NAME) ~= nil then
		return
	end

	-- Clear previous held model and unequip pickaxe tool
	destroyHandModel(character)
	humanoid:UnequipTools()

	-- Locate RightHand (R15) or Right Arm (R6)
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not (hand and hand:IsA("BasePart")) then
		HeldItem.Clear(player)
		return
	end

	-- Compute target hand position before welding
	local gripAttachment = hand:FindFirstChild("RightGripAttachment")
	local baseCFrame = if gripAttachment and gripAttachment:IsA("Attachment")
		then gripAttachment.WorldCFrame
		else hand.CFrame * CFrame.new(0, -0.35, -0.65)

	-- Orient upright and facing the player's forward look direction (Goober front is -Z, matching HumanoidRootPart -Z)
	local hrp = character:FindFirstChild("HumanoidRootPart")
	local facingRotation = if hrp and hrp:IsA("BasePart") then hrp.CFrame.Rotation else hand.CFrame.Rotation
	local targetCFrame: CFrame
	if gripAttachment and gripAttachment:IsA("Attachment") then
		targetCFrame = CFrame.new(baseCFrame.Position) * facingRotation * CFrame.new(0, 0.1, -0.35)
	else
		targetCFrame = CFrame.new(baseCFrame.Position) * facingRotation
	end

	local model, gripRoot = buildHeldModel(item, targetCFrame)
	if not (model and gripRoot) then
		HeldItem.Clear(player)
		return
	end

	-- Weld GripRoot to hand ONLY AFTER PivotTo has positioned the entire model at the hand
	local handWeld = Instance.new("WeldConstraint")
	handWeld.Name = "HeldItemHandWeld"
	handWeld.Part0 = hand
	handWeld.Part1 = gripRoot
	handWeld.Parent = gripRoot

	model.Parent = character

	heldItemByPlayer[player] = item.Id
	player:SetAttribute("HeldHotbarItemId", item.Id)
end

local function clearCharConnections(player: Player)
	local conns = charConnsByPlayer[player]
	if conns then
		for _, c in conns do
			c:Disconnect()
		end
		charConnsByPlayer[player] = nil
	end
end

local function hookCharacter(player: Player, character: Model)
	clearCharConnections(player)
	HeldItem.Clear(player)

	local conns: { RBXScriptConnection } = {}

	-- If any Tool (e.g. pickaxe) is equipped onto the character, immediately clear the held Orb/Goober
	table.insert(
		conns,
		character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") and heldItemByPlayer[player] ~= nil then
				HeldItem.Clear(player)
			end
		end)
	)

	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if humanoid and humanoid:IsA("Humanoid") then
		table.insert(
			conns,
			humanoid.Died:Connect(function()
				HeldItem.Clear(player)
			end)
		)
	end

	charConnsByPlayer[player] = conns
end

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		hookCharacter(player, character)
	end)
	player.CharacterRemoving:Connect(function()
		clearCharConnections(player)
		HeldItem.Clear(player)
	end)

	-- Automatically clear held hand item when entering Carry Mode or Training
	player:GetAttributeChangedSignal("CarriedRockZone"):Connect(function()
		if RockCarry.IsCarrying(player) then
			HeldItem.Clear(player)
		end
	end)
	player:GetAttributeChangedSignal("IsTraining"):Connect(function()
		if player:GetAttribute("IsTraining") == true then
			HeldItem.Clear(player)
		end
	end)

	if player.Character then
		task.spawn(hookCharacter, player, player.Character)
	end
end

function HeldItem.Init()
	if initialized then
		return
	end
	initialized = true

	local equipRemote = Remotes.Get("EquipHotbarItem")
	equipRemote.OnServerEvent:Connect(function(player: Player, itemId: any)
		if type(itemId) == "string" and itemId ~= "" then
			HeldItem.Equip(player, itemId)
		else
			HeldItem.Clear(player)
		end
	end)

	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		clearCharConnections(player)
		heldItemByPlayer[player] = nil
	end)
end

return HeldItem
