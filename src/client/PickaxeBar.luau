--!strict
-- Candy-style bottom hotbar:
--   Slot 1: Current pickaxe with 3D ViewportFrame icon (click or press 1 to equip/unequip).
--   Slots 2..9: Dynamic core inventory slots (up to 8 shown), each with rarity-colored UIStroke,
--               3D ViewportFrame of the exact core model, slot number, and "Sz N" size badge.
-- Hides completely during Carry Mode and returns immediately after securing the core.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local PickaxeModel = require(Shared:WaitForChild("PickaxeModel"))
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))

type CoreItem = {
	Id: string,
	ZoneIndex: number,
	MeteorId: number,
	MeteorType: string,
	Rarity: MeteorConfig.Rarity,
	SizeLevel: number,
}

type CoreSlotHandle = {
	CoreId: string,
	RarityColor: Color3,
	Button: TextButton,
	Stroke: UIStroke,
}

local PickaxeBar = {}

local MAX_VISIBLE_CORES = 8
local PICKAXE_SLOT_SIZE = 68
local PICKAXE_SLOT_SIZE_EQUIPPED = 72
local CORE_SLOT_SIZE = 66
local CORE_SLOT_SIZE_SELECTED = 70

local STROKE_IDLE_COLOR = Color3.fromRGB(235, 240, 255)
local STROKE_EQUIPPED_COLOR = Color3.fromRGB(96, 245, 128)
local BG_IDLE_COLOR = Color3.fromRGB(24, 28, 42)
local BG_EQUIPPED_COLOR = Color3.fromRGB(30, 44, 42)

local KEY_CODES_2_TO_9: { Enum.KeyCode } = {
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
	Enum.KeyCode.Seven,
	Enum.KeyCode.Eight,
	Enum.KeyCode.Nine,
}

local selectedCoreId: string? = nil

function PickaxeBar.GetSelectedCoreId(): string?
	return selectedCoreId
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
	return inst:IsA("Tool") and PickaxeConfig.ByName[inst.Name] ~= nil
end

local function getCurrentPickaxeName(player: Player): string
	local attr = player:GetAttribute("EquippedPickaxe")
	if type(attr) == "string" and PickaxeConfig.ByName[attr] then
		return attr
	end
	return PickaxeConfig.Default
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

local function buildCoreViewport(parent: Instance, core: CoreItem)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "CoreViewport"
	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.Position = UDim2.fromScale(0.5, 0.5)
	viewport.Size = UDim2.fromScale(0.9, 0.9)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(228, 232, 244)
	viewport.LightColor = Color3.fromRGB(255, 252, 245)
	viewport.LightDirection = Vector3.new(-1, -1.1, -0.7)
	viewport.ZIndex = 2
	viewport.Parent = parent

	local camera = Instance.new("Camera")
	camera.FieldOfView = 36
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local model = CoreVisuals.BuildCore(core.ZoneIndex, core.MeteorId, 1, false)
	if model then
		model.Parent = viewport
		local bbCFrame, bbSize = model:GetBoundingBox()
		local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
		model:PivotTo(CFrame.Angles(math.rad(-14), math.rad(28), 0) * CFrame.new(-centerOffset))

		local radius = math.max(0.8, bbSize.Magnitude * 0.5)
		local camDist = (radius / math.sin(math.rad(18))) * 0.82
		camera.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.22, camDist), Vector3.new(0, 0, 0))
	end
end

function PickaxeBar.Init()
	disableDefaultBackpack()

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local inventoryUpdatedRemote = remotes:WaitForChild("InventoryUpdated") :: RemoteEvent
	local requestInventoryRemote = remotes:WaitForChild("RequestInventory") :: RemoteEvent
	local selectCoreRemote = remotes:WaitForChild("SelectCore") :: RemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "PickaxeBarGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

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
	viewport.Ambient = Color3.fromRGB(220, 224, 238)
	viewport.LightColor = Color3.fromRGB(255, 252, 245)
	viewport.LightDirection = Vector3.new(-1, -1, -0.6)
	viewport.ZIndex = 2
	viewport.Parent = slot

	local camera = Instance.new("Camera")
	camera.FieldOfView = 38
	camera.CFrame = CFrame.lookAt(Vector3.new(4.9, 0.15, 0.2), Vector3.new(0, 0, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local previewModel: Model? = nil
	local currentCores: { CoreItem } = {}
	local coreSlots: { CoreSlotHandle } = {}

	local function isCarrying(): boolean
		return player:GetAttribute("CarriedRockId") ~= nil or player:GetAttribute("CarriedRockZone") ~= nil
	end

	local function refreshViewportModel()
		if previewModel then
			previewModel:Destroy()
			previewModel = nil
		end

		local pickaxeName = getCurrentPickaxeName(player)
		local model = PickaxeModel.CreatePreviewModel(pickaxeName)
		model.Parent = viewport

		local bbCFrame = model:GetBoundingBox()
		local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
		model:PivotTo(CFrame.Angles(math.rad(-45), math.rad(-14), 0) * CFrame.new(-centerOffset))

		previewModel = model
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

	local function refreshCoreSlotStyles()
		local tweenInfo = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		for _, handle in coreSlots do
			local selected = selectedCoreId == handle.CoreId
			local targetSize = if selected then CORE_SLOT_SIZE_SELECTED else CORE_SLOT_SIZE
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
	end

	local function setSelectedCore(coreId: string?, notifyServer: boolean)
		if selectedCoreId == coreId then
			return
		end
		selectedCoreId = coreId
		if notifyServer then
			selectCoreRemote:FireServer(coreId)
		end
		refreshCoreSlotStyles()
	end

	local function refreshEquippedStyle()
		local equipped = isEquipped()
		local targetSize = if equipped then PICKAXE_SLOT_SIZE_EQUIPPED else PICKAXE_SLOT_SIZE
		local tweenInfo = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

		TweenService:Create(slot, tweenInfo, {
			Size = UDim2.fromOffset(targetSize, targetSize),
			BackgroundColor3 = if equipped then BG_EQUIPPED_COLOR else BG_IDLE_COLOR,
			BackgroundTransparency = if equipped then 0.14 else 0.22,
		}):Play()

		TweenService:Create(stroke, tweenInfo, {
			Color = if equipped then STROKE_EQUIPPED_COLOR else STROKE_IDLE_COLOR,
			Thickness = if equipped then 3.8 else 2.5,
			Transparency = if equipped then 0 else 0.22,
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

		setSelectedCore(nil, true)

		if isEquipped() then
			humanoid:UnequipTools()
			return
		end

		local backpack = player:FindFirstChildOfClass("Backpack")
		if not backpack then
			return
		end
		local targetName = getCurrentPickaxeName(player)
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
		end
	end

	local function toggleCoreSlot(slotIndex: number)
		if isCarrying() then
			return
		end
		local core = currentCores[slotIndex]
		if not core then
			return
		end

		if selectedCoreId == core.Id then
			setSelectedCore(nil, true)
			return
		end

		-- Unequip pickaxe when selecting a core
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:UnequipTools()
		end

		setSelectedCore(core.Id, true)
	end

	local function rebuildCoreSlots(cores: { CoreItem })
		for _, handle in coreSlots do
			handle.Button:Destroy()
		end
		table.clear(coreSlots)

		currentCores = cores

		-- Clear selection if the previously selected core was removed (e.g. placed on a pad)
		if selectedCoreId then
			local stillExists = false
			for _, c in cores do
				if c.Id == selectedCoreId then
					stillExists = true
					break
				end
			end
			if not stillExists then
				selectedCoreId = nil
				selectCoreRemote:FireServer(nil)
			end
		end

		local visibleCount = math.min(#cores, MAX_VISIBLE_CORES)
		for i = 1, visibleCount do
			local core = cores[i]
			local slotNumber = i + 1 -- 2..9
			local rarityColor = MeteorConfig.GetRarityColor(core.Rarity)

			local coreBtn = Instance.new("TextButton")
			coreBtn.Name = "CoreSlot" .. tostring(slotNumber)
			coreBtn.LayoutOrder = slotNumber
			coreBtn.Size = UDim2.fromOffset(CORE_SLOT_SIZE, CORE_SLOT_SIZE)
			coreBtn.Parent = barContainer

			local coreStroke = styleCandySlot(coreBtn, rarityColor)
			addSlotKeyLabel(coreBtn, tostring(slotNumber))
			buildCoreViewport(coreBtn, core)

			-- Bottom-right size badge ("Sz 42")
			local sizeLabel = Instance.new("TextLabel")
			sizeLabel.Name = "SizeLabel"
			sizeLabel.AnchorPoint = Vector2.new(1, 1)
			sizeLabel.Position = UDim2.new(1, -5, 1, -3)
			sizeLabel.Size = UDim2.fromOffset(56, 18)
			sizeLabel.BackgroundTransparency = 1
			sizeLabel.Font = Enum.Font.FredokaOne
			sizeLabel.Text = "Sz " .. tostring(core.SizeLevel)
			sizeLabel.TextSize = 13
			sizeLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
			sizeLabel.TextXAlignment = Enum.TextXAlignment.Right
			sizeLabel.TextYAlignment = Enum.TextYAlignment.Bottom
			sizeLabel.ZIndex = 4
			sizeLabel.Parent = coreBtn

			local sizeStroke = Instance.new("UIStroke")
			sizeStroke.Color = Color3.fromRGB(12, 14, 22)
			sizeStroke.Thickness = 2
			sizeStroke.LineJoinMode = Enum.LineJoinMode.Round
			sizeStroke.Parent = sizeLabel

			local idx = i
			coreBtn.Activated:Connect(function()
				toggleCoreSlot(idx)
			end)

			table.insert(coreSlots, {
				CoreId = core.Id,
				RarityColor = rarityColor,
				Button = coreBtn,
				Stroke = coreStroke,
			})
		end

		refreshCoreSlotStyles()
	end

	slot.Activated:Connect(togglePickaxe)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or isCarrying() then
			return
		end
		if input.KeyCode == Enum.KeyCode.One then
			togglePickaxe()
			return
		end
		for i, keyCode in KEY_CODES_2_TO_9 do
			if input.KeyCode == keyCode then
				toggleCoreSlot(i)
				return
			end
		end
	end)

	inventoryUpdatedRemote.OnClientEvent:Connect(function(cores: any)
		if type(cores) == "table" then
			rebuildCoreSlots(cores :: { CoreItem })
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
				if isPickaxeTool(child) and selectedCoreId ~= nil then
					setSelectedCore(nil, true)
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

	player:GetAttributeChangedSignal("EquippedPickaxe"):Connect(function()
		refreshViewportModel()
		refreshEquippedStyle()
	end)

	-- Carry Mode focus: hide entire hotbar while carrying a meteor core
	local function refreshCarryVisibility()
		local carrying = isCarrying()
		barContainer.Visible = not carrying
		if carrying and selectedCoreId ~= nil then
			setSelectedCore(nil, true)
		end
	end
	refreshCarryVisibility()
	player:GetAttributeChangedSignal("CarriedRockId"):Connect(refreshCarryVisibility)
	player:GetAttributeChangedSignal("CarriedRockZone"):Connect(refreshCarryVisibility)

	refreshViewportModel()
	refreshEquippedStyle()
	requestInventoryRemote:FireServer()
end

return PickaxeBar
