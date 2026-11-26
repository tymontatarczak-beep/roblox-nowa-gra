--!strict
-- Server-authoritative 3D held item carried in front of the player's chest ("Steal an Egg" style, visible to all players):
-- Equips the exact selected Orb (Core) or Goober from CoreInventory via EquipHotbarItem RemoteEvent.
-- Attached to HumanoidRootPart via Motor6D with size-proportional forward/upward clearance and animated client-side.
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
local TARGET_ORB_SIZE = 1.6 -- base diameter at 1.0x hand scale (scales proportionally with WeightKg)
local TARGET_GOOBER_SIZE = 1.8 -- base size at 1.0x hand scale (scales proportionally with WeightKg)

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

local function buildHeldModel(item: CoreInventory.CoreItem): (Model?, BasePart?, Vector3)
	local rawModel: Model?
	local targetExtent: number

	if item.ItemKind == "Goober" then
		local handScale = ZoneConfig.GetHandVisualScale(item.SizeLevel, item.ZoneIndex)
		rawModel = GooberConfig.BuildGoober(item.ZoneIndex, item.MeteorId, 1.0, true, item.MeteorType)
		targetExtent = TARGET_GOOBER_SIZE * handScale
	else
		local handScale = ZoneConfig.GetHandVisualScale(item.SizeLevel, nil)
		rawModel = CoreVisuals.BuildCore(item.ZoneIndex, item.MeteorId, 1.0, true, item.MeteorType)
		targetExtent = TARGET_ORB_SIZE * handScale
	end

	if not rawModel then
		return nil, nil, Vector3.zero
	end
	rawModel.Name = MODEL_NAME

	-- Scale proportionally to actual WeightKg / SizeLevel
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

	-- Measure final model extents for dynamic front-carry spacing
	local extents = rawModel:GetExtentsSize()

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
	return rawModel, gripRoot, extents
end

local function finalizeAndAttachHeldModel(rawModel: Model, gripRoot: BasePart, hrp: BasePart, baseC0: CFrame)
	-- Move the ENTIRE model rigidly to the front-carry CFrame BEFORE welding
	rawModel:PivotTo(hrp.CFrame * baseC0)

	-- Guarantee physics safety on every BasePart (CanCollide=false, Massless=true, Anchored=false) and weld to GripRoot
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

	-- Attach GripRoot to HumanoidRootPart via Motor6D so client can smoothly animate idle bob + running lean/bounce/sway
	local motor = Instance.new("Motor6D")
	motor.Name = "HeldItemMotor"
	motor.Part0 = hrp
	motor.Part1 = gripRoot
	motor.C0 = baseC0
	motor.C1 = CFrame.identity
	motor:SetAttribute("BaseX", baseC0.Position.X)
	motor:SetAttribute("BaseY", baseC0.Position.Y)
	motor:SetAttribute("BaseZ", baseC0.Position.Z)
	motor.Parent = gripRoot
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

	-- Locate HumanoidRootPart for front-of-chest carry
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		HeldItem.Clear(player)
		return
	end

	-- Build and scale the model first so we know its exact extents for dynamic front-carry spacing
	local model, gripRoot, extents = buildHeldModel(item)
	if not (model and gripRoot) then
		HeldItem.Clear(player)
		return
	end

	-- Dynamic spacing directly in front of the player's chest (HRP -Z is LookVector):
	--   Forward: 2.2 + (extents.Z * 0.55) so even giant 5k–12k Kg models clear the player's body cleanly
	--   Upward:  at chest level for small models, rising smoothly so the bottom edge of giant models stays well above ground
	local forwardDist = 2.2 + (extents.Z * 0.55)
	local upOffset = math.max(0.35, extents.Y * 0.5 - 1.45)
	local baseC0 = CFrame.new(0, upOffset, -forwardDist)

	finalizeAndAttachHeldModel(model, gripRoot, hrp, baseC0)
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
