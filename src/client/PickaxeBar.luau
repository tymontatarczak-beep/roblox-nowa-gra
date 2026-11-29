--!strict
-- Candy-style bottom hotbar:
--   Slot 1: Current pickaxe with 3D ViewportFrame icon (click or press 1 to equip/unequip).
--   Slots 2..9: Dynamic inventory slots (up to 8 shown) for both Meteor Cores ("Core") and hatched Goobers ("Goober"):
--     - Core slot: rarity-colored UIStroke, 3D ViewportFrame of the core, subtle "CORE" label (no SizeLevel shown!).
--     - Goober slot: rarity-colored UIStroke, 3D ViewportFrame of the Goober facing front-3/4, bright green "$X/s" earnings badge.
--   Hovering or selecting a Goober slot shows a clean candy tooltip above the hotbar (e.g. "Blossom Goober • $14/s").
-- Hides completely during Carry Mode and returns immediately after securing the core.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GobblerIndexConfig = require(Shared:WaitForChild("GobblerIndexConfig"))
local HammerModel = require(Shared:WaitForChild("HammerModel"))
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local PickaxeModel = require(Shared:WaitForChild("PickaxeModel"))
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local PlatformUI = require(script.Parent.PlatformUI)

export type InventoryItem = {
	Id: string,
	ItemKind: "Core" | "Goober",
	ZoneIndex: number,
	MeteorId: number,
	MeteorType: string,
	Rarity: MeteorConfig.Rarity,
	Name: string?,
	CashPerSec: number?,
	WeightKg: number?,
}

type ItemSlotHandle = {
	Item: InventoryItem,
	RarityColor: Color3,
	Button: TextButton,
	Stroke: UIStroke,
	UiScale: UIScale,
}

local PickaxeBar = {}

local MAX_VISIBLE_ITEMS = 7
local PICKAXE_SLOT_SIZE = 68
local PICKAXE_SLOT_SIZE_EQUIPPED = 72
local ITEM_SLOT_SIZE = 66
local ITEM_SLOT_SIZE_SELECTED = 70

local STROKE_IDLE_COLOR = Color3.fromRGB(235, 240, 255)
local STROKE_EQUIPPED_COLOR = Color3.fromRGB(96, 245, 128)
local BG_IDLE_COLOR = Color3.fromRGB(24, 28, 42)
local BG_EQUIPPED_COLOR = Color3.fromRGB(30, 44, 42)
local CASH_TEXT_COLOR = Color3.fromRGB(92, 255, 112)
local CORE_TAG_COLOR = Color3.fromRGB(220, 232, 255)
local HAMMER_TAG_COLOR = Color3.fromRGB(255, 214, 102)

local KEY_CODES_ITEMS: { Enum.KeyCode } = {
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
	Enum.KeyCode.Seven,
	Enum.KeyCode.Eight,
	Enum.KeyCode.Nine,
}

local selectedItemId: string? = nil
local hoveredGooberItem: InventoryItem? = nil
local itemSlots: { ItemSlotHandle } = {}
local latestRawItems: { InventoryItem } = {}
local pendingRevealIds: { [string]: boolean } = {}
local alreadyRevealedIds: { [string]: boolean } = {}
local pendingPopInIds: { [string]: boolean } = {}
local rebuildVisibleSlotsFn: (() -> ())? = nil
local getSelectedItemFn: (() -> InventoryItem?)? = nil
local setTooltipLiftFn: ((number) -> ())? = nil
local selectItemFn: ((string) -> boolean)? = nil

function PickaxeBar.GetSelectedCoreId(): string?
	return selectedItemId
end

function PickaxeBar.GetSelectedItem(): InventoryItem?
	if getSelectedItemFn then
		return getSelectedItemFn()
	end
	return nil
end

function PickaxeBar.SetTooltipLift(offsetPx: number)
	if setTooltipLiftFn then
		setTooltipLiftFn(offsetPx)
	end
end

-- Used by the Backpack window: select (hold) / deselect an item by Id exactly like a hotbar slot.
function PickaxeBar.SelectItem(itemId: string): boolean
	if selectItemFn then
		return selectItemFn(itemId)
	end
	return false
end

function PickaxeBar.IsItemHidden(itemId: string): boolean
	return pendingRevealIds[itemId] == true
end

local function playPopInOnHandle(handle: ItemSlotHandle)
	handle.UiScale.Scale = 0.25
	local popUp = TweenService:Create(
		handle.UiScale,
		TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1.18 }
	)
	popUp.Completed:Once(function()
		if handle.UiScale.Parent then
			TweenService:Create(
				handle.UiScale,
				TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1 }
			):Play()
		end
	end)
	popUp:Play()
end

local function playBounceOnHandle(handle: ItemSlotHandle)
	handle.UiScale.Scale = 1
	local popUp = TweenService:Create(
		handle.UiScale,
		TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Scale = 1.24 }
	)
	popUp.Completed:Once(function()
		if handle.UiScale.Parent then
			TweenService:Create(
				handle.UiScale,
				TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			):Play()
		end
	end)
	popUp:Play()
end

local function markPendingReveal(itemId: string)
	if type(itemId) ~= "string" or itemId == "" then
		return
	end
	if alreadyRevealedIds[itemId] or pendingRevealIds[itemId] then
		return
	end
	pendingRevealIds[itemId] = true

	-- Safety fallback: if the hatch animation is interrupted, still reveal after 3.5s
	task.delay(3.5, function()
		if pendingRevealIds[itemId] then
			PickaxeBar.RevealItem(itemId)
		end
	end)
end

function PickaxeBar.HidePendingItem(itemId: string)
	if type(itemId) ~= "string" or itemId == "" then
		return
	end
	local wasPending = pendingRevealIds[itemId] == true
	markPendingReveal(itemId)
	if not wasPending and pendingRevealIds[itemId] and rebuildVisibleSlotsFn then
		rebuildVisibleSlotsFn()
	end
end

-- Called by HatchAnimation when a newly hatched Goober lands on the local player.
function PickaxeBar.RevealItem(itemId: string)
	if type(itemId) ~= "string" or itemId == "" then
		return
	end
	alreadyRevealedIds[itemId] = true
	local wasHidden = pendingRevealIds[itemId] == true
	pendingRevealIds[itemId] = nil

	if wasHidden and rebuildVisibleSlotsFn then
		pendingPopInIds[itemId] = true
		rebuildVisibleSlotsFn()
		return
	end

	for _, handle in itemSlots do
		if handle.Item.Id == itemId then
			playBounceOnHandle(handle)
			return
		end
	end
	pendingPopInIds[itemId] = true
end

function PickaxeBar.BounceSlot(itemId: string)
	PickaxeBar.RevealItem(itemId)
end

local function disableDefaultBackpack()
	task.spawn(function()
		for _ = 1, 15 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			end)
			if ok then
				break
			end
			task.wait(0.2)
		end
	end)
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

local function getCurrentHammerSpec(player: Player): GobblerIndexConfig.HammerSpec
	local tierAttr = player:GetAttribute("EquippedHammerTier")
	if type(tierAttr) == "number" then
		return GobblerIndexConfig.GetHammerOrDefault(tierAttr)
	end
	local auraAttr = player:GetAttribute("IndexPickaxeAuraZone")
	if type(auraAttr) == "number" then
		return GobblerIndexConfig.GetHammerOrDefault(auraAttr)
	end
	return GobblerIndexConfig.GetHammerOrDefault(0)
end

local function getCurrentPickaxeConfig(player: Player): PickaxeConfig.Pickaxe
	local idAttr = player:GetAttribute("EquippedPickaxeId")
	if type(idAttr) == "string" then
		local cfg = PickaxeConfig.Get(idAttr)
		if cfg then
			return cfg
		end
	end
	local legacyAttr = player:GetAttribute("EquippedPickaxe")
	if type(legacyAttr) == "string" then
		local cfg = PickaxeConfig.Get(legacyAttr)
		if cfg then
			return cfg
		end
	end
	return PickaxeConfig.GetOrDefault(PickaxeConfig.DefaultId)
end

local function styleCandySlot(button: TextButton, strokeColor: Color3): UIStroke
	button.BackgroundColor3 = BG_IDLE_COLOR
	button.BackgroundTransparency = 0.2
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = ""

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = button

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 200, 225)),
	})
	gradient.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Color = strokeColor
	stroke.Thickness = 2.5
	stroke.Transparency = 0.2
	stroke.Parent = button

	return stroke
end

local function addSlotKeyLabel(parent: Instance, text: string)
	local keyLabel = Instance.new("TextLabel")
	keyLabel.Name = "KeyNumber"
	keyLabel.Position = UDim2.fromOffset(7, 4)
	keyLabel.Size = UDim2.fromOffset(20, 18)
	keyLabel.BackgroundTransparency = 1
	keyLabel.Active = false
	keyLabel.Font = Enum.Font.FredokaOne
	keyLabel.Text = text
	keyLabel.TextSize = 15
	keyLabel.TextColor3 = Color3.fromRGB(245, 248, 255)
	keyLabel.TextXAlignment = Enum.TextXAlignment.Left
	keyLabel.TextYAlignment = Enum.TextYAlignment.Top
	keyLabel.ZIndex = 4
	keyLabel.Parent = parent

	local keyStroke = Instance.new("UIStroke")
	keyStroke.Color = Color3.fromRGB(14, 16, 26)
	keyStroke.Thickness = 2
	keyStroke.LineJoinMode = Enum.LineJoinMode.Round
	keyStroke.Parent = keyLabel
end

local function addClickOverlay(parent: Instance): TextButton
	local overlay = Instance.new("TextButton")
	overlay.Name = "ClickOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.Position = UDim2.fromScale(0, 0)
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.AutoButtonColor = false
	overlay.Text = ""
	overlay.Active = true
	overlay.ZIndex = 10
	overlay.Parent = parent
	return overlay
end

local function buildCoreViewport(parent: Instance, item: InventoryItem)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "CoreViewport"
	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.Position = UDim2.fromScale(0.5, 0.46)
	viewport.Size = UDim2.fromScale(0.84, 0.84)
	viewport.BackgroundTransparency = 1
	viewport.Active = false
	viewport.Ambient = Color3.fromRGB(228, 232, 244)
	viewport.LightColor = Color3.fromRGB(255, 252, 245)
	viewport.LightDirection = Vector3.new(-1, -1.1, -0.7)
	viewport.ZIndex = 2
	viewport.Parent = parent

	local camera = Instance.new("Camera")
	camera.FieldOfView = 36
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local model = CoreVisuals.BuildCore(item.ZoneIndex, item.MeteorId, 1, false, item.MeteorType)
	if model then
		model.Parent = viewport
		local bbCFrame, bbSize = model:GetBoundingBox()
		local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
		model:PivotTo(CFrame.Angles(math.rad(-14), math.rad(28), 0) * CFrame.new(-centerOffset))

		local radius = math.max(0.8, bbSize.Magnitude * 0.5)
		local camDist = (radius / math.sin(math.rad(18))) * 0.84
		camera.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.22, camDist), Vector3.new(0, 0, 0))
	end
end

local function buildGooberViewport(parent: Instance, item: InventoryItem)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "GooberViewport"
	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.Position = UDim2.fromScale(0.5, 0.42)
	viewport.Size = UDim2.fromScale(0.88, 0.84)
	viewport.BackgroundTransparency = 1
	viewport.Active = false
	viewport.Ambient = Color3.fromRGB(234, 238, 248)
	viewport.LightColor = Color3.fromRGB(255, 252, 245)
	viewport.LightDirection = Vector3.new(-0.8, -1.0, 0.9)
	viewport.ZIndex = 2
	viewport.Parent = parent

	local camera = Instance.new("Camera")
	camera.FieldOfView = 36
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local model = GooberConfig.BuildGoober(item.ZoneIndex, item.MeteorId, 1, false, item.MeteorType)
	model.Parent = viewport
	local bbCFrame, bbSize = model:GetBoundingBox()
	local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
	-- Goober face is on -Z; angle slightly for a cute front-3/4 portrait
	model:PivotTo(CFrame.Angles(math.rad(-6), math.rad(18), 0) * CFrame.new(-centerOffset))

	local radius = math.max(0.85, bbSize.Magnitude * 0.5)
	local camDist = (radius / math.sin(math.rad(18))) * 0.86
	camera.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.16, -camDist), Vector3.new(0, 0, 0))
end

function PickaxeBar.Init()
	disableDefaultBackpack()

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local inventoryUpdatedRemote = remotes:WaitForChild("InventoryUpdated") :: RemoteEvent
	local requestInventoryRemote = remotes:WaitForChild("RequestInventory") :: RemoteEvent
	local equipHotbarItemRemote = remotes:WaitForChild("EquipHotbarItem") :: RemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "PickaxeBarGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- Hover / selected Goober tooltip centered right above the hotbar
	local tooltipLabel = Instance.new("TextLabel")
	tooltipLabel.Name = "GooberTooltip"
	tooltipLabel.AnchorPoint = Vector2.new(0.5, 1)
	tooltipLabel.Position = UDim2.new(0.5, 0, 1, -100)
	tooltipLabel.Size = UDim2.new(0.65, 0, 0, 30)
	tooltipLabel.BackgroundTransparency = 1
	tooltipLabel.Font = Enum.Font.FredokaOne
	tooltipLabel.Text = ""
	tooltipLabel.TextSize = 23
	tooltipLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	tooltipLabel.Visible = false
	tooltipLabel.ZIndex = 6
	tooltipLabel.Parent = gui
	PlatformUI.EnsureTextScaled(tooltipLabel, 23, 11)

	local tooltipSizeC = Instance.new("UISizeConstraint")
	tooltipSizeC.MaxSize = Vector2.new(440, 32)
	tooltipSizeC.MinSize = Vector2.new(180, 20)
	tooltipSizeC.Parent = tooltipLabel

	local tooltipStroke = Instance.new("UIStroke")
	tooltipStroke.Color = Color3.fromRGB(12, 14, 22)
	tooltipStroke.Thickness = 3.5
	tooltipStroke.LineJoinMode = Enum.LineJoinMode.Round
	tooltipStroke.Parent = tooltipLabel

	-- Centered horizontal hotbar container (Slot 1 + dynamic Slots 2..9)
	local barContainer = Instance.new("Frame")
	barContainer.Name = "HotbarContainer"
	barContainer.AnchorPoint = Vector2.new(0.5, 1)
	barContainer.Position = UDim2.new(0.5, 0, 1, -18)
	barContainer.AutomaticSize = Enum.AutomaticSize.X
	barContainer.Size = UDim2.fromOffset(0, 76)
	barContainer.BackgroundTransparency = 1
	barContainer.BorderSizePixel = 0
	barContainer.Parent = gui

	local barScale = Instance.new("UIScale")
	barScale.Scale = 1
	barScale.Parent = barContainer

	PlatformUI.BindViewportChanged(function(vp: Vector2)
		if PlatformUI.IsMobileLayout() then
			barContainer.Position = UDim2.new(0.5, 0, 1, -8)
			barScale.Scale = if vp.X < 700 then 0.64 elseif vp.X < 900 then 0.78 else 0.88
		else
			barContainer.Position = UDim2.new(0.5, 0, 1, -18)
			barScale.Scale = 1
		end
	end)

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Horizontal
	listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	listLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 9)
	listLayout.Parent = barContainer

	-- Slot 1: Pickaxe
	local slot = Instance.new("TextButton")
	slot.Name = "PickaxeSlot1"
	slot.LayoutOrder = 1
	slot.Size = UDim2.fromOffset(PICKAXE_SLOT_SIZE, PICKAXE_SLOT_SIZE)
	slot.Parent = barContainer

	local stroke = styleCandySlot(slot, STROKE_IDLE_COLOR)
	addSlotKeyLabel(slot, "1")

	-- 3D ViewportFrame displaying the current pickaxe tilted at 45 degrees
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "PickaxeViewport"
	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.Position = UDim2.fromScale(0.5, 0.5)
	viewport.Size = UDim2.fromScale(0.92, 0.92)
	viewport.BackgroundTransparency = 1
	viewport.Active = false
	viewport.Ambient = Color3.fromRGB(220, 224, 238)
	viewport.LightColor = Color3.fromRGB(255, 252, 245)
	viewport.LightDirection = Vector3.new(-1, -1, -0.6)
	viewport.ZIndex = 2
	viewport.Parent = slot

	local slotClickOverlay = addClickOverlay(slot)

	local camera = Instance.new("Camera")
	camera.FieldOfView = 38
	camera.CFrame = CFrame.lookAt(Vector3.new(4.9, 0.15, 0.2), Vector3.new(0, 0, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	-- Slot 2: PvP Hammer (Starter Hammer or equipped Index Hammer)
	local hammerSlot = Instance.new("TextButton")
	hammerSlot.Name = "HammerSlot2"
	hammerSlot.LayoutOrder = 2
	hammerSlot.Size = UDim2.fromOffset(PICKAXE_SLOT_SIZE, PICKAXE_SLOT_SIZE)
	hammerSlot.Parent = barContainer

	local hammerStroke = styleCandySlot(hammerSlot, STROKE_IDLE_COLOR)
	addSlotKeyLabel(hammerSlot, "2")

	local hammerViewport = Instance.new("ViewportFrame")
	hammerViewport.Name = "HammerViewport"
	hammerViewport.AnchorPoint = Vector2.new(0.5, 0.5)
	hammerViewport.Position = UDim2.fromScale(0.5, 0.46)
	hammerViewport.Size = UDim2.fromScale(0.90, 0.88)
	hammerViewport.BackgroundTransparency = 1
	hammerViewport.Active = false
	hammerViewport.Ambient = Color3.fromRGB(228, 232, 244)
	hammerViewport.LightColor = Color3.fromRGB(255, 252, 245)
	hammerViewport.LightDirection = Vector3.new(-1, -1, -0.6)
	hammerViewport.ZIndex = 2
	hammerViewport.Parent = hammerSlot

	local hammerTag = Instance.new("TextLabel")
	hammerTag.Name = "HammerTag"
	hammerTag.AnchorPoint = Vector2.new(0.5, 1)
	hammerTag.Position = UDim2.new(0.5, 0, 1, -3)
	hammerTag.Size = UDim2.new(1, -8, 0, 14)
	hammerTag.BackgroundTransparency = 1
	hammerTag.Active = false
	hammerTag.Font = Enum.Font.FredokaOne
	hammerTag.Text = "PvP"
	hammerTag.TextSize = 11
	hammerTag.TextColor3 = HAMMER_TAG_COLOR
	hammerTag.TextXAlignment = Enum.TextXAlignment.Center
	hammerTag.TextYAlignment = Enum.TextYAlignment.Bottom
	hammerTag.ZIndex = 4
	hammerTag.Parent = hammerSlot

	local hammerTagStroke = Instance.new("UIStroke")
	hammerTagStroke.Color = Color3.fromRGB(12, 14, 22)
	hammerTagStroke.Thickness = 1.8
	hammerTagStroke.LineJoinMode = Enum.LineJoinMode.Round
	hammerTagStroke.Parent = hammerTag

	local hammerClickOverlay = addClickOverlay(hammerSlot)

	local hammerCamera = Instance.new("Camera")
	hammerCamera.FieldOfView = 38
	hammerCamera.CFrame = CFrame.lookAt(Vector3.new(4.9, 0.15, 0.2), Vector3.new(0, 0, 0))
	hammerCamera.Parent = hammerViewport
	hammerViewport.CurrentCamera = hammerCamera

	local previewModel: Model? = nil
	local hammerPreviewModel: Model? = nil
	local currentItems: { InventoryItem } = {}

	local function isCarrying(): boolean
		return player:GetAttribute("CarriedRockId") ~= nil or player:GetAttribute("CarriedRockZone") ~= nil
	end

	local function refreshTooltip()
		if isCarrying() then
			tooltipLabel.Visible = false
			return
		end

		local target: InventoryItem? = hoveredGooberItem
		if not target and selectedItemId then
			for _, item in currentItems do
				if item.Id == selectedItemId and item.ItemKind == "Goober" then
					target = item
					break
				end
			end
		end

		if target and target.ItemKind == "Goober" then
			local displayName = target.Name or GooberConfig.GetDisplayName(target.ZoneIndex, target.MeteorId, target.MeteorType)
			local cashText = GooberConfig.FormatCashPerSec(target.CashPerSec or 1)
			if type(target.WeightKg) == "number" and target.WeightKg > 0 then
				tooltipLabel.Text = displayName .. " • " .. GooberConfig.FormatWeightKg(target.WeightKg) .. " • " .. cashText
			else
				tooltipLabel.Text = displayName .. " • " .. cashText
			end
			tooltipLabel.TextColor3 = MeteorConfig.GetRarityColor(target.Rarity):Lerp(Color3.new(1, 1, 1), 0.35)
			tooltipLabel.Visible = true
		else
			tooltipLabel.Visible = false
		end
	end

	local function refreshViewportModel()
		if previewModel then
			previewModel:Destroy()
			previewModel = nil
		end

		local cfg = getCurrentPickaxeConfig(player)
		local model = PickaxeModel.CreatePreviewModel(cfg.Id)
		model.Parent = viewport

		local bbCFrame, bbSize = model:GetBoundingBox()
		local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
		model:PivotTo(CFrame.Angles(math.rad(-45), math.rad(-14), 0) * CFrame.new(-centerOffset))

		local radius = math.max(1.4, bbSize.Magnitude * 0.5)
		local camDist = (radius / math.sin(math.rad(19))) * 0.78
		camera.CFrame = CFrame.lookAt(Vector3.new(camDist, camDist * 0.03, camDist * 0.04), Vector3.new(0, 0, 0))

		previewModel = model
	end

	local function refreshHammerViewportModel()
		if hammerPreviewModel then
			hammerPreviewModel:Destroy()
			hammerPreviewModel = nil
		end

		local spec = getCurrentHammerSpec(player)
		local model = HammerModel.CreatePreviewModel(spec.Tier)
		model.Parent = hammerViewport

		local bbCFrame, bbSize = model:GetBoundingBox()
		local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
		model:PivotTo(CFrame.Angles(math.rad(-42), math.rad(-18), 0) * CFrame.new(-centerOffset))

		local radius = math.max(1.4, bbSize.Magnitude * 0.5)
		local camDist = (radius / math.sin(math.rad(19))) * 0.80
		hammerCamera.CFrame = CFrame.lookAt(Vector3.new(camDist, camDist * 0.05, camDist * 0.06), Vector3.new(0, 0, 0))

		hammerPreviewModel = model
	end

	local function isEquipped(): boolean
		local character = player.Character
		if not character then
			return false
		end
		for _, child in character:GetChildren() do
			if isPickaxeTool(child) then
				return true
			end
		end
		return false
	end

	local function isHammerEquipped(): boolean
		local character = player.Character
		if not character then
			return false
		end
		for _, child in character:GetChildren() do
			if isHammerTool(child) then
				return true
			end
		end
		return false
	end

	local function refreshItemSlotStyles()
		local tweenInfo = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		for _, handle in itemSlots do
			local selected = selectedItemId == handle.Item.Id
			local targetSize = if selected then ITEM_SLOT_SIZE_SELECTED else ITEM_SLOT_SIZE
			local bgColor = if selected then BG_IDLE_COLOR:Lerp(handle.RarityColor, 0.22) else BG_IDLE_COLOR
			local strokeColor = if selected then handle.RarityColor:Lerp(Color3.new(1, 1, 1), 0.22) else handle.RarityColor

			TweenService:Create(handle.Button, tweenInfo, {
				Size = UDim2.fromOffset(targetSize, targetSize),
				BackgroundColor3 = bgColor,
				BackgroundTransparency = if selected then 0.1 else 0.22,
			}):Play()

			TweenService:Create(handle.Stroke, tweenInfo, {
				Color = strokeColor,
				Thickness = if selected then 4.2 else 2.6,
				Transparency = if selected then 0 else 0.16,
			}):Play()
		end
		refreshTooltip()
	end

	local function setSelectedItem(itemId: string?, notifyServer: boolean, _itemKind: string?)
		local serverHeld = player:GetAttribute("HeldHotbarItemId")
		if selectedItemId == itemId and (not notifyServer or serverHeld == itemId) then
			return
		end
		selectedItemId = itemId
		if notifyServer then
			equipHotbarItemRemote:FireServer(itemId)
		end
		refreshItemSlotStyles()
	end

	local function refreshEquippedStyle()
		local equipped = isEquipped()
		local cfg = getCurrentPickaxeConfig(player)
		local rarityColor = PickaxeConfig.GetRarityColor(cfg.Rarity)
		local strokeColor = if equipped then rarityColor:Lerp(Color3.new(1, 1, 1), 0.22) else rarityColor
		local bgColor = if equipped then BG_IDLE_COLOR:Lerp(rarityColor, 0.24) else BG_IDLE_COLOR
		local targetSize = if equipped then PICKAXE_SLOT_SIZE_EQUIPPED else PICKAXE_SLOT_SIZE
		local tweenInfo = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

		TweenService:Create(slot, tweenInfo, {
			Size = UDim2.fromOffset(targetSize, targetSize),
			BackgroundColor3 = bgColor,
			BackgroundTransparency = if equipped then 0.12 else 0.22,
		}):Play()

		TweenService:Create(stroke, tweenInfo, {
			Color = strokeColor,
			Thickness = if equipped then 4.2 else 2.8,
			Transparency = if equipped then 0 else 0.14,
		}):Play()

		local hammerEquipped = isHammerEquipped()
		local hammerSpec = getCurrentHammerSpec(player)
		local hammerColor = hammerSpec.PrimaryColor
		local hStrokeColor = if hammerEquipped then hammerColor:Lerp(Color3.new(1, 1, 1), 0.25) else hammerColor
		local hBgColor = if hammerEquipped then BG_IDLE_COLOR:Lerp(hammerColor, 0.26) else BG_IDLE_COLOR
		local hTargetSize = if hammerEquipped then PICKAXE_SLOT_SIZE_EQUIPPED else PICKAXE_SLOT_SIZE

		TweenService:Create(hammerSlot, tweenInfo, {
			Size = UDim2.fromOffset(hTargetSize, hTargetSize),
			BackgroundColor3 = hBgColor,
			BackgroundTransparency = if hammerEquipped then 0.12 else 0.22,
		}):Play()

		TweenService:Create(hammerStroke, tweenInfo, {
			Color = hStrokeColor,
			Thickness = if hammerEquipped then 4.2 else 2.8,
			Transparency = if hammerEquipped then 0 else 0.14,
		}):Play()
	end

	local function togglePickaxe()
		if isCarrying() then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not (character and humanoid and humanoid.Health > 0) then
			return
		end

		setSelectedItem(nil, true, nil)

		if isEquipped() then
			humanoid:UnequipTools()
			return
		end

		local backpack = player:FindFirstChildOfClass("Backpack")
		if not backpack then
			return
		end
		local targetCfg = getCurrentPickaxeConfig(player)
		local tool: Tool? = nil
		for _, child in backpack:GetChildren() do
			if isPickaxeTool(child) and (child:GetAttribute("PickaxeId") == targetCfg.Id or child.Name == targetCfg.Name) then
				tool = child :: Tool
				break
			end
		end
		if not tool then
			for _, child in backpack:GetChildren() do
				if isPickaxeTool(child) then
					tool = child :: Tool
					break
				end
			end
		end
		if tool then
			humanoid:EquipTool(tool)
		end
	end

	local function toggleHammer()
		if isCarrying() then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not (character and humanoid and humanoid.Health > 0) then
			return
		end

		setSelectedItem(nil, true, nil)

		if isHammerEquipped() then
			humanoid:UnequipTools()
			return
		end

		local backpack = player:FindFirstChildOfClass("Backpack")
		if not backpack then
			return
		end
		local tool: Tool? = nil
		for _, child in backpack:GetChildren() do
			if isHammerTool(child) then
				tool = child :: Tool
				break
			end
		end
		if tool then
			humanoid:EquipTool(tool)
		end
	end

	local function toggleItemSlot(slotIndex: number)
		if isCarrying() then
			return
		end
		local item = currentItems[slotIndex]
		if not item then
			return
		end

		if selectedItemId == item.Id then
			setSelectedItem(nil, true, nil)
			return
		end

		-- Unequip pickaxe when selecting a core or Goober slot
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:UnequipTools()
		end

		setSelectedItem(item.Id, true, item.ItemKind)
	end

	local function rebuildVisibleSlots()
		for _, handle in itemSlots do
			handle.Button:Destroy()
		end
		table.clear(itemSlots)
		hoveredGooberItem = nil

		local visibleItems: { InventoryItem } = {}
		for _, it in latestRawItems do
			if not pendingRevealIds[it.Id] then
				table.insert(visibleItems, it)
			end
		end

		currentItems = visibleItems

		-- Clear selection if the previously selected item was removed
		if selectedItemId then
			local stillExists = false
			for _, it in visibleItems do
				if it.Id == selectedItemId then
					stillExists = true
					break
				end
			end
			if not stillExists then
				selectedItemId = nil
				equipHotbarItemRemote:FireServer(nil)
			end
		end

		local visibleCount = math.min(#visibleItems, MAX_VISIBLE_ITEMS)
		for i = 1, visibleCount do
			local item = visibleItems[i]
			local itemKind = item.ItemKind or "Core"
			item.ItemKind = itemKind
			local slotNumber = i + 2 -- 3..9 (Slot 1 = Pickaxe, Slot 2 = Hammer)
			local rarityColor = MeteorConfig.GetRarityColor(item.Rarity)

			local itemBtn = Instance.new("TextButton")
			itemBtn.Name = "ItemSlot" .. tostring(slotNumber)
			itemBtn.LayoutOrder = slotNumber
			itemBtn.Size = UDim2.fromOffset(ITEM_SLOT_SIZE, ITEM_SLOT_SIZE)
			itemBtn.Parent = barContainer

			local uiScale = Instance.new("UIScale")
			uiScale.Scale = 1
			uiScale.Parent = itemBtn

			local itemStroke = styleCandySlot(itemBtn, rarityColor)
			addSlotKeyLabel(itemBtn, tostring(slotNumber))

			local clickOverlay = addClickOverlay(itemBtn)

			if itemKind == "Goober" then
				buildGooberViewport(itemBtn, item)

				-- Clear bright green $/s earnings label at the bottom of the slot
				local cashLabel = Instance.new("TextLabel")
				cashLabel.Name = "CashPerSecLabel"
				cashLabel.AnchorPoint = Vector2.new(0.5, 1)
				cashLabel.Position = UDim2.new(0.5, 0, 1, -3)
				cashLabel.Size = UDim2.new(1, -6, 0, 18)
				cashLabel.BackgroundTransparency = 1
				cashLabel.Active = false
				cashLabel.Font = Enum.Font.FredokaOne
				cashLabel.Text = GooberConfig.FormatCashPerSec(item.CashPerSec or 1)
				cashLabel.TextScaled = true
				cashLabel.TextColor3 = CASH_TEXT_COLOR
				cashLabel.TextXAlignment = Enum.TextXAlignment.Center
				cashLabel.TextYAlignment = Enum.TextYAlignment.Bottom
				cashLabel.ZIndex = 4
				cashLabel.Parent = itemBtn

				local cashStroke = Instance.new("UIStroke")
				cashStroke.Color = Color3.fromRGB(10, 14, 20)
				cashStroke.Thickness = 2.6
				cashStroke.LineJoinMode = Enum.LineJoinMode.Round
				cashStroke.Parent = cashLabel

				local capturedItem = item
				clickOverlay.MouseEnter:Connect(function()
					hoveredGooberItem = capturedItem
					refreshTooltip()
				end)
				clickOverlay.MouseLeave:Connect(function()
					if hoveredGooberItem == capturedItem then
						hoveredGooberItem = nil
						refreshTooltip()
					end
				end)
			else
				buildCoreViewport(itemBtn, item)

				-- Subtle "CORE" tag (NO SizeLevel displayed anywhere!)
				local coreTag = Instance.new("TextLabel")
				coreTag.Name = "CoreTag"
				coreTag.AnchorPoint = Vector2.new(0.5, 1)
				coreTag.Position = UDim2.new(0.5, 0, 1, -3)
				coreTag.Size = UDim2.new(1, -8, 0, 14)
				coreTag.BackgroundTransparency = 1
				coreTag.Active = false
				coreTag.Font = Enum.Font.FredokaOne
				coreTag.Text = "CORE"
				coreTag.TextSize = 11
				coreTag.TextColor3 = CORE_TAG_COLOR
				coreTag.TextTransparency = 0.15
				coreTag.TextXAlignment = Enum.TextXAlignment.Center
				coreTag.TextYAlignment = Enum.TextYAlignment.Bottom
				coreTag.ZIndex = 4
				coreTag.Parent = itemBtn

				local tagStroke = Instance.new("UIStroke")
				tagStroke.Color = Color3.fromRGB(12, 14, 22)
				tagStroke.Thickness = 1.8
				tagStroke.LineJoinMode = Enum.LineJoinMode.Round
				tagStroke.Parent = coreTag
			end

			local idx = i
			clickOverlay.Activated:Connect(function()
				toggleItemSlot(idx)
			end)

			local handle: ItemSlotHandle = {
				Item = item,
				RarityColor = rarityColor,
				Button = itemBtn,
				Stroke = itemStroke,
				UiScale = uiScale,
			}
			table.insert(itemSlots, handle)

			if pendingPopInIds[item.Id] then
				pendingPopInIds[item.Id] = nil
				playPopInOnHandle(handle)
			end
		end

		refreshItemSlotStyles()
	end

	rebuildVisibleSlotsFn = rebuildVisibleSlots
	selectItemFn = function(itemId: string): boolean
		if isCarrying() then
			return false
		end
		local found: InventoryItem? = nil
		for _, it in latestRawItems do
			if it.Id == itemId then
				found = it
				break
			end
		end
		if not found then
			return false
		end
		if selectedItemId == itemId then
			setSelectedItem(nil, true, nil)
			return true
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:UnequipTools()
		end
		setSelectedItem(itemId, true, found.ItemKind)
		return true
	end
	getSelectedItemFn = function(): InventoryItem?
		if not selectedItemId then
			return nil
		end
		for _, item in currentItems do
			if item.Id == selectedItemId then
				return item
			end
		end
		return nil
	end
	setTooltipLiftFn = function(offsetPx: number)
		tooltipLabel.Position = UDim2.new(0.5, 0, 1, -100 - offsetPx)
	end

	slotClickOverlay.Activated:Connect(togglePickaxe)
	hammerClickOverlay.Activated:Connect(toggleHammer)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or isCarrying() then
			return
		end
		if input.KeyCode == Enum.KeyCode.One then
			togglePickaxe()
			return
		end
		if input.KeyCode == Enum.KeyCode.Two then
			toggleHammer()
			return
		end
		for i, keyCode in KEY_CODES_ITEMS do
			if input.KeyCode == keyCode then
				toggleItemSlot(i)
				return
			end
		end
	end)

	inventoryUpdatedRemote.OnClientEvent:Connect(function(items: any, pendingRevealId: any)
		if type(pendingRevealId) == "string" and pendingRevealId ~= "" then
			markPendingReveal(pendingRevealId)
		end
		if type(items) == "table" then
			latestRawItems = items :: { InventoryItem }
			rebuildVisibleSlots()
		end
	end)

	-- Keep local selection synced if server clears the held hand item (e.g., training, mining, respawn)
	player:GetAttributeChangedSignal("HeldHotbarItemId"):Connect(function()
		local serverHeld = player:GetAttribute("HeldHotbarItemId")
		if serverHeld == nil and selectedItemId ~= nil then
			selectedItemId = nil
			refreshItemSlotStyles()
		end
	end)

	local charAddedConn: RBXScriptConnection? = nil
	local charRemovedConn: RBXScriptConnection? = nil

	local function hookCharacter(character: Model)
		if charAddedConn then
			charAddedConn:Disconnect()
		end
		if charRemovedConn then
			charRemovedConn:Disconnect()
		end
		charAddedConn = character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") then
				if (isPickaxeTool(child) or isHammerTool(child)) and selectedItemId ~= nil then
					setSelectedItem(nil, true)
				end
				refreshEquippedStyle()
			end
		end)
		charRemovedConn = character.ChildRemoved:Connect(function(child)
			if child:IsA("Tool") then
				refreshEquippedStyle()
			end
		end)
		refreshEquippedStyle()
	end

	player.CharacterAdded:Connect(hookCharacter)
	if player.Character then
		hookCharacter(player.Character)
	end

	local function onPickaxeChanged()
		refreshViewportModel()
		refreshEquippedStyle()
	end
	local function onHammerChanged()
		refreshHammerViewportModel()
		refreshEquippedStyle()
	end
	player:GetAttributeChangedSignal("EquippedPickaxeId"):Connect(onPickaxeChanged)
	player:GetAttributeChangedSignal("EquippedPickaxe"):Connect(onPickaxeChanged)
	player:GetAttributeChangedSignal("EquippedHammerTier"):Connect(onHammerChanged)
	player:GetAttributeChangedSignal("IndexPickaxeAuraZone"):Connect(onHammerChanged)

	-- Carry Mode focus: hide entire hotbar & tooltip while carrying a meteor core
	local function refreshCarryVisibility()
		local carrying = isCarrying()
		barContainer.Visible = not carrying
		if carrying then
			hoveredGooberItem = nil
			tooltipLabel.Visible = false
			if selectedItemId ~= nil then
				setSelectedItem(nil, true)
			end
		else
			refreshTooltip()
		end
	end
	refreshCarryVisibility()
	player:GetAttributeChangedSignal("CarriedRockId"):Connect(refreshCarryVisibility)
	player:GetAttributeChangedSignal("CarriedRockZone"):Connect(refreshCarryVisibility)

	refreshViewportModel()
	refreshHammerViewportModel()
	refreshEquippedStyle()
	requestInventoryRemote:FireServer()
end

return PickaxeBar
