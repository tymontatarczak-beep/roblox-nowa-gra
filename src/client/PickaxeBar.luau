--!strict
-- Minimalist candy-style bottom hotbar slot (Slot 1) with a live 3D ViewportFrame pickaxe icon.
-- Replaces the default Roblox Backpack GUI; click or press 1 to equip/unequip.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local PickaxeModel = require(Shared:WaitForChild("PickaxeModel"))

local PickaxeBar = {}

local SLOT_SIZE = 68
local SLOT_SIZE_EQUIPPED = 72
local STROKE_IDLE_COLOR = Color3.fromRGB(235, 240, 255)
local STROKE_EQUIPPED_COLOR = Color3.fromRGB(96, 245, 128)
local BG_IDLE_COLOR = Color3.fromRGB(24, 28, 42)
local BG_EQUIPPED_COLOR = Color3.fromRGB(30, 44, 42)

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

function PickaxeBar.Init()
	disableDefaultBackpack()

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "PickaxeBarGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local slot = Instance.new("TextButton")
	slot.Name = "PickaxeSlot1"
	slot.AnchorPoint = Vector2.new(0.5, 1)
	slot.Position = UDim2.new(0.5, 0, 1, -18)
	slot.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
	slot.BackgroundColor3 = BG_IDLE_COLOR
	slot.BackgroundTransparency = 0.2
	slot.BorderSizePixel = 0
	slot.AutoButtonColor = false
	slot.Text = ""
	slot.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = slot

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 200, 225)),
	})
	gradient.Parent = slot

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Color = STROKE_IDLE_COLOR
	stroke.Thickness = 2.5
	stroke.Transparency = 0.2
	stroke.Parent = slot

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

	-- Keybind number "1" in the top-left corner
	local keyLabel = Instance.new("TextLabel")
	keyLabel.Name = "KeyNumber"
	keyLabel.Position = UDim2.fromOffset(7, 4)
	keyLabel.Size = UDim2.fromOffset(18, 18)
	keyLabel.BackgroundTransparency = 1
	keyLabel.Font = Enum.Font.FredokaOne
	keyLabel.Text = "1"
	keyLabel.TextSize = 15
	keyLabel.TextColor3 = Color3.fromRGB(245, 248, 255)
	keyLabel.TextXAlignment = Enum.TextXAlignment.Left
	keyLabel.TextYAlignment = Enum.TextYAlignment.Top
	keyLabel.ZIndex = 3
	keyLabel.Parent = slot

	local keyStroke = Instance.new("UIStroke")
	keyStroke.Color = Color3.fromRGB(14, 16, 26)
	keyStroke.Thickness = 2
	keyStroke.LineJoinMode = Enum.LineJoinMode.Round
	keyStroke.Parent = keyLabel

	local previewModel: Model? = nil

	local function refreshViewportModel()
		if previewModel then
			previewModel:Destroy()
			previewModel = nil
		end

		local pickaxeName = getCurrentPickaxeName(player)
		local model = PickaxeModel.CreatePreviewModel(pickaxeName)
		model.Parent = viewport

		-- Center the bounding box at the origin, then tilt 45 degrees diagonally for a crisp icon silhouette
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

	local function refreshEquippedStyle()
		local equipped = isEquipped()
		local targetSize = if equipped then SLOT_SIZE_EQUIPPED else SLOT_SIZE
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
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not (character and humanoid and humanoid.Health > 0) then
			return
		end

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

	slot.Activated:Connect(togglePickaxe)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.One then
			togglePickaxe()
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

	-- Carry Mode focus: hide pickaxe slot while carrying a meteor core
	local function refreshCarryVisibility()
		local carrying = player:GetAttribute("CarriedRockId") ~= nil or player:GetAttribute("CarriedRockZone") ~= nil
		slot.Visible = not carrying
	end
	refreshCarryVisibility()
	player:GetAttributeChangedSignal("CarriedRockId"):Connect(refreshCarryVisibility)
	player:GetAttributeChangedSignal("CarriedRockZone"):Connect(refreshCarryVisibility)

	refreshViewportModel()
	refreshEquippedStyle()
end

return PickaxeBar
