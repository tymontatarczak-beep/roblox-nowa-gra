--!strict
-- Slide-out "Active Gobblers" HUD panel on the right edge of the screen:
-- 1) Compact orange-gold candy toggle button ("🐾") anchored at right-middle.
-- 2) Smooth slide-out panel with red ">" collapse tab on its left edge.
-- 3) Top bar: "[Active]/[Max] Active" counter + "+1 EQUIP [$Price]" button wired to UpgradeBase.
-- 4) Scrollable list of active Gobblers in the player's pen (3D ViewportFrame, rarity-colored name,
--    exact earnings "($X/s)", and raised red "Unequip" button).
-- 5) Chunky bright-green 3D "Equip Best" button at the bottom.
-- ZERO external rbxassetid:// assets — pure UI primitives & ViewportFrame 3D models.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BaseUpgradeConfig = require(Shared:WaitForChild("BaseUpgradeConfig"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CandyNotify = require(script.Parent.CandyNotify)

local ActiveGobblersHud = {}

local PANEL_WIDTH = 330
local PANEL_HEIGHT = 408
local COLLAPSE_TAB_W = 34
local CLOSED_X_OFFSET = PANEL_WIDTH + COLLAPSE_TAB_W + 24

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function addCorner(parent: Instance, px: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = parent
	return c
end

local function addStroke(parent: Instance, thickness: number, color: Color3?, borderMode: boolean?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color or rgb(14, 16, 22)
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	if borderMode then
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	elseif parent:IsA("TextLabel") or parent:IsA("TextButton") then
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	else
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	s.Parent = parent
	return s
end

local function addGradient(parent: Instance, topColor: Color3, bottomColor: Color3, rotation: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Rotation = rotation or 90
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topColor),
		ColorSequenceKeypoint.new(1, bottomColor),
	})
	g.Parent = parent
	return g
end

local function addGloss(parent: Instance, cornerPx: number, transparency: number?): Frame
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.AnchorPoint = Vector2.new(0.5, 0)
	gloss.Position = UDim2.new(0.5, 0, 0, 3)
	gloss.Size = UDim2.new(0.90, 0, 0.34, 0)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = transparency or 0.74
	gloss.BorderSizePixel = 0
	gloss.Active = false
	gloss.ZIndex = (parent:IsA("GuiObject") and parent.ZIndex or 1) + 1
	gloss.Parent = parent
	addCorner(gloss, cornerPx)
	return gloss
end

local function buildGooberViewport(
	parent: Instance,
	zoneIndex: number,
	meteorId: number,
	meteorType: string
): ViewportFrame
	local vp = Instance.new("ViewportFrame")
	vp.Name = "GooberViewport"
	vp.Size = UDim2.fromScale(1, 1)
	vp.BackgroundTransparency = 1
	vp.BorderSizePixel = 0
	vp.Active = false
	vp.Ambient = rgb(234, 238, 250)
	vp.LightColor = rgb(255, 252, 244)
	vp.LightDirection = Vector3.new(-0.8, -1.0, 0.9)
	vp.ZIndex = 7
	vp.Parent = parent

	local cam = Instance.new("Camera")
	cam.FieldOfView = 36
	cam.Parent = vp
	vp.CurrentCamera = cam

	local model = GooberConfig.BuildGoober(zoneIndex, meteorId, 1, false, meteorType)
	model.Parent = vp

	local bbCFrame, bbSize = model:GetBoundingBox()
	local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
	local radius = math.max(0.85, bbSize.Magnitude * 0.5)
	local camDist = (radius / math.sin(math.rad(18))) * 0.88

	-- Front face of Goober models is -Z; frame in a cute 3/4 portrait
	model:PivotTo(CFrame.Angles(math.rad(-6), math.rad(18), 0) * CFrame.new(-centerOffset))
	cam.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.16, -camDist), Vector3.new(0, 0, 0))

	return vp
end

type ActiveGobblerData = {
	Id: string,
	Name: string,
	Rarity: MeteorConfig.Rarity,
	ZoneIndex: number,
	MeteorId: number,
	MeteorType: string,
	CashPerSec: number,
}

function ActiveGobblersHud.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local upgradeBaseRemote = remotes:WaitForChild("UpgradeBase") :: RemoteEvent
	local unequipRemote = remotes:WaitForChild("UnequipGobblerRequest") :: RemoteEvent
	local equipBestRemote = remotes:WaitForChild("EquipBestRequest") :: RemoteEvent

	local cashValue: NumberValue? = nil
	local ownedPlot: Model? = nil
	local activeFolderConns: { RBXScriptConnection } = {}
	local isOpen = false
	local refreshQueued = false

	local gui = Instance.new("ScreenGui")
	gui.Name = "ActiveGobblersHudGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10
	gui.Parent = playerGui

	-- =========================================================================
	-- A) Compact Orange-Gold Candy Toggle Button ("🐾") on the right edge
	-- =========================================================================
	local toggleBasePos = UDim2.new(1, -12, 0.5, 0)
	local toggleHiddenPos = UDim2.new(1, 84, 0.5, 0)

	local toggleHolder = Instance.new("Frame")
	toggleHolder.Name = "ToggleButtonHolder"
	toggleHolder.AnchorPoint = Vector2.new(1, 0.5)
	toggleHolder.Position = toggleBasePos
	toggleHolder.Size = UDim2.fromOffset(60, 62)
	toggleHolder.BackgroundTransparency = 1
	toggleHolder.BorderSizePixel = 0
	toggleHolder.ZIndex = 4
	toggleHolder.Parent = gui

	local toggleBevel = Instance.new("Frame")
	toggleBevel.Name = "Bevel"
	toggleBevel.Position = UDim2.fromOffset(0, 5)
	toggleBevel.Size = UDim2.new(1, 0, 1, -5)
	toggleBevel.BackgroundColor3 = rgb(168, 70, 12)
	toggleBevel.BorderSizePixel = 0
	toggleBevel.ZIndex = 4
	toggleBevel.Parent = toggleHolder
	addCorner(toggleBevel, 15)
	addStroke(toggleBevel, 4, rgb(28, 14, 8), true)

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Name = "ActiveGobblersToggle"
	toggleBtn.Position = UDim2.fromOffset(0, 0)
	toggleBtn.Size = UDim2.new(1, 0, 1, -5)
	toggleBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	toggleBtn.BorderSizePixel = 0
	toggleBtn.AutoButtonColor = false
	toggleBtn.Text = ""
	toggleBtn.ZIndex = 5
	toggleBtn.Parent = toggleHolder
	addCorner(toggleBtn, 15)
	addStroke(toggleBtn, 4, rgb(28, 14, 8), true)
	addGradient(toggleBtn, rgb(255, 184, 77), rgb(255, 123, 28), 90) -- #FFB84D -> #FF7B1C
	addGloss(toggleBtn, 10, 0.72)

	local pawIcon = Instance.new("TextLabel")
	pawIcon.Name = "PawIcon"
	pawIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	pawIcon.Position = UDim2.fromScale(0.5, 0.5)
	pawIcon.Size = UDim2.fromScale(0.76, 0.76)
	pawIcon.BackgroundTransparency = 1
	pawIcon.Font = Enum.Font.FredokaOne
	pawIcon.Text = "🐾"
	pawIcon.TextColor3 = Color3.new(1, 1, 1)
	pawIcon.TextScaled = true
	pawIcon.ZIndex = 7
	pawIcon.Parent = toggleBtn
	addStroke(pawIcon, 3.8, rgb(12, 10, 14), false)

	local toggleScale = Instance.new("UIScale")
	toggleScale.Scale = 1
	toggleScale.Parent = toggleHolder

	toggleBtn.MouseEnter:Connect(function()
		TweenService:Create(toggleScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.07 }):Play()
	end)
	toggleBtn.MouseLeave:Connect(function()
		TweenService:Create(toggleScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		toggleBtn.Position = UDim2.fromOffset(0, 0)
	end)
	toggleBtn.MouseButton1Down:Connect(function()
		toggleBtn.Position = UDim2.fromOffset(0, 4)
	end)
	toggleBtn.MouseButton1Up:Connect(function()
		toggleBtn.Position = UDim2.fromOffset(0, 0)
	end)

	-- =========================================================================
	-- B) Slide-Out Panel Container (anchored right-middle)
	-- =========================================================================
	local openPanelPos = UDim2.new(1, -12, 0.5, 0)
	local closedPanelPos = UDim2.new(1, CLOSED_X_OFFSET, 0.5, 0)

	local panelWrapper = Instance.new("Frame")
	panelWrapper.Name = "ActiveGobblersWrapper"
	panelWrapper.AnchorPoint = Vector2.new(1, 0.5)
	panelWrapper.Position = closedPanelPos
	panelWrapper.Size = UDim2.fromOffset(PANEL_WIDTH, PANEL_HEIGHT)
	panelWrapper.BackgroundTransparency = 1
	panelWrapper.BorderSizePixel = 0
	panelWrapper.Visible = false
	panelWrapper.ZIndex = 4
	panelWrapper.Parent = gui

	-- Red ">" collapse button docked to the left edge of the open panel
	local collapseBtn = Instance.new("TextButton")
	collapseBtn.Name = "CollapseButton"
	collapseBtn.AnchorPoint = Vector2.new(1, 0.5)
	collapseBtn.Position = UDim2.new(0, 4, 0.5, 0)
	collapseBtn.Size = UDim2.fromOffset(COLLAPSE_TAB_W, 64)
	collapseBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	collapseBtn.BorderSizePixel = 0
	collapseBtn.AutoButtonColor = false
	collapseBtn.Text = ""
	collapseBtn.ZIndex = 4
	collapseBtn.Parent = panelWrapper
	addCorner(collapseBtn, 12)
	addStroke(collapseBtn, 4, rgb(14, 16, 22), true)
	addGradient(collapseBtn, rgb(255, 92, 104), rgb(214, 28, 44), 90)
	addGloss(collapseBtn, 8, 0.74)

	local collapseLbl = Instance.new("TextLabel")
	collapseLbl.Name = "Arrow"
	collapseLbl.Size = UDim2.fromScale(1, 1)
	collapseLbl.BackgroundTransparency = 1
	collapseLbl.Font = Enum.Font.FredokaOne
	collapseLbl.Text = ">"
	collapseLbl.TextColor3 = Color3.new(1, 1, 1)
	collapseLbl.TextSize = 28
	collapseLbl.ZIndex = 6
	collapseLbl.Parent = collapseBtn
	addStroke(collapseLbl, 3.5, rgb(14, 16, 22), false)

	local collapseScale = Instance.new("UIScale")
	collapseScale.Scale = 1
	collapseScale.Parent = collapseBtn
	collapseBtn.MouseEnter:Connect(function()
		TweenService:Create(collapseScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.07 }):Play()
	end)
	collapseBtn.MouseLeave:Connect(function()
		TweenService:Create(collapseScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
	end)

	-- Main Candy Panel Card (contains Top Bar + List)
	local mainCard = Instance.new("Frame")
	mainCard.Name = "PanelCard"
	mainCard.Position = UDim2.fromOffset(0, 0)
	mainCard.Size = UDim2.new(1, 0, 1, -66)
	mainCard.BackgroundColor3 = Color3.new(1, 1, 1)
	mainCard.BorderSizePixel = 0
	mainCard.ClipsDescendants = true
	mainCard.ZIndex = 5
	mainCard.Parent = panelWrapper
	addCorner(mainCard, 18)
	addStroke(mainCard, 4.5, rgb(14, 16, 22), true)
	addGradient(mainCard, rgb(42, 54, 88), rgb(22, 28, 48), 90)

	-- Top Header Bar inside card
	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Position = UDim2.fromOffset(0, 0)
	topBar.Size = UDim2.new(1, 0, 0, 54)
	topBar.BackgroundColor3 = Color3.new(1, 1, 1)
	topBar.BorderSizePixel = 0
	topBar.ZIndex = 6
	topBar.Parent = mainCard
	addGradient(topBar, rgb(255, 184, 77), rgb(255, 123, 28), 90)

	local topDivider = Instance.new("Frame")
	topDivider.Name = "Divider"
	topDivider.AnchorPoint = Vector2.new(0, 1)
	topDivider.Position = UDim2.fromScale(0, 1)
	topDivider.Size = UDim2.new(1, 0, 0, 4)
	topDivider.BackgroundColor3 = rgb(14, 16, 22)
	topDivider.BorderSizePixel = 0
	topDivider.ZIndex = 7
	topDivider.Parent = topBar

	-- Left: "[Active]/[Max] Active"
	local activeCountLbl = Instance.new("TextLabel")
	activeCountLbl.Name = "ActiveCountLabel"
	activeCountLbl.AnchorPoint = Vector2.new(0, 0.5)
	activeCountLbl.Position = UDim2.new(0, 12, 0.5, -2)
	activeCountLbl.Size = UDim2.new(0.45, -12, 0, 34)
	activeCountLbl.BackgroundTransparency = 1
	activeCountLbl.Font = Enum.Font.FredokaOne
	activeCountLbl.Text = "0/5 Active"
	activeCountLbl.TextColor3 = Color3.new(1, 1, 1)
	activeCountLbl.TextScaled = true
	activeCountLbl.TextXAlignment = Enum.TextXAlignment.Left
	activeCountLbl.ZIndex = 8
	activeCountLbl.Parent = topBar
	addStroke(activeCountLbl, 3.8, rgb(14, 16, 22), false)

	local countTextLimit = Instance.new("UITextSizeConstraint")
	countTextLimit.MaxTextSize = 24
	countTextLimit.MinTextSize = 13
	countTextLimit.Parent = activeCountLbl

	-- Right: "+1 EQUIP [$3.5K]" button (wired to UpgradeBase)
	local plusEquipBasePos = UDim2.new(1, -10, 0.5, -2)
	local plusEquipHolder = Instance.new("Frame")
	plusEquipHolder.Name = "PlusEquipHolder"
	plusEquipHolder.AnchorPoint = Vector2.new(1, 0.5)
	plusEquipHolder.Position = plusEquipBasePos
	plusEquipHolder.Size = UDim2.new(0.52, -4, 0, 38)
	plusEquipHolder.BackgroundTransparency = 1
	plusEquipHolder.BorderSizePixel = 0
	plusEquipHolder.ZIndex = 8
	plusEquipHolder.Parent = topBar

	local plusEquipBevel = Instance.new("Frame")
	plusEquipBevel.Name = "Bevel"
	plusEquipBevel.Position = UDim2.fromOffset(0, 4)
	plusEquipBevel.Size = UDim2.new(1, 0, 1, -4)
	plusEquipBevel.BackgroundColor3 = rgb(14, 132, 34)
	plusEquipBevel.BorderSizePixel = 0
	plusEquipBevel.ZIndex = 8
	plusEquipBevel.Parent = plusEquipHolder
	addCorner(plusEquipBevel, 10)
	addStroke(plusEquipBevel, 3.2, rgb(14, 16, 22), true)

	local plusEquipBtn = Instance.new("TextButton")
	plusEquipBtn.Name = "PlusEquipButton"
	plusEquipBtn.Position = UDim2.fromOffset(0, 0)
	plusEquipBtn.Size = UDim2.new(1, 0, 1, -4)
	plusEquipBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	plusEquipBtn.BorderSizePixel = 0
	plusEquipBtn.AutoButtonColor = false
	plusEquipBtn.Text = ""
	plusEquipBtn.ZIndex = 9
	plusEquipBtn.Parent = plusEquipHolder
	addCorner(plusEquipBtn, 10)
	addStroke(plusEquipBtn, 3.2, rgb(14, 16, 22), true)
	local plusEquipGrad = addGradient(plusEquipBtn, rgb(92, 255, 106), rgb(24, 201, 56), 90)
	addGloss(plusEquipBtn, 7, 0.72)

	local plusEquipLbl = Instance.new("TextLabel")
	plusEquipLbl.Name = "Label"
	plusEquipLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	plusEquipLbl.Position = UDim2.fromScale(0.5, 0.5)
	plusEquipLbl.Size = UDim2.new(0.92, 0, 0.84, 0)
	plusEquipLbl.BackgroundTransparency = 1
	plusEquipLbl.Font = Enum.Font.FredokaOne
	plusEquipLbl.Text = "+1 EQUIP [$3.5K]"
	plusEquipLbl.TextColor3 = Color3.new(1, 1, 1)
	plusEquipLbl.TextScaled = true
	plusEquipLbl.ZIndex = 11
	plusEquipLbl.Parent = plusEquipBtn
	addStroke(plusEquipLbl, 3, rgb(12, 14, 20), false)

	local plusEquipLimit = Instance.new("UITextSizeConstraint")
	plusEquipLimit.MaxTextSize = 18
	plusEquipLimit.MinTextSize = 10
	plusEquipLimit.Parent = plusEquipLbl

	plusEquipBtn.MouseButton1Down:Connect(function()
		plusEquipBtn.Position = UDim2.fromOffset(0, 3)
	end)
	plusEquipBtn.MouseButton1Up:Connect(function()
		plusEquipBtn.Position = UDim2.fromOffset(0, 0)
	end)
	plusEquipBtn.MouseLeave:Connect(function()
		plusEquipBtn.Position = UDim2.fromOffset(0, 0)
	end)

	local plusShaking = false
	local function shakePlusEquip()
		if plusShaking then
			return
		end
		plusShaking = true
		task.spawn(function()
			local offsets = { -7, 7, -5, 5, -2, 0 }
			for _, dx in offsets do
				if not plusEquipHolder.Parent then
					break
				end
				plusEquipHolder.Position = UDim2.new(
					plusEquipBasePos.X.Scale,
					plusEquipBasePos.X.Offset + dx,
					plusEquipBasePos.Y.Scale,
					plusEquipBasePos.Y.Offset
				)
				task.wait(0.035)
			end
			if plusEquipHolder.Parent then
				plusEquipHolder.Position = plusEquipBasePos
			end
			plusShaking = false
		end)
	end

	-- Scrollable list of Active Gobblers
	local listContainer = Instance.new("Frame")
	listContainer.Name = "ListContainer"
	listContainer.Position = UDim2.fromOffset(10, 62)
	listContainer.Size = UDim2.new(1, -20, 1, -72)
	listContainer.BackgroundColor3 = rgb(16, 21, 36)
	listContainer.BorderSizePixel = 0
	listContainer.ClipsDescendants = true
	listContainer.ZIndex = 6
	listContainer.Parent = mainCard
	addCorner(listContainer, 12)
	addStroke(listContainer, 3, rgb(12, 14, 22), true)

	local scrollFrame = Instance.new("ScrollingFrame")
	scrollFrame.Name = "GobblersList"
	scrollFrame.Position = UDim2.fromOffset(4, 4)
	scrollFrame.Size = UDim2.new(1, -8, 1, -8)
	scrollFrame.BackgroundTransparency = 1
	scrollFrame.BorderSizePixel = 0
	scrollFrame.ScrollBarThickness = 6
	scrollFrame.ScrollBarImageColor3 = rgb(255, 174, 66)
	scrollFrame.ScrollBarImageTransparency = 0.2
	scrollFrame.CanvasSize = UDim2.fromOffset(0, 0)
	scrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scrollFrame.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	scrollFrame.ZIndex = 6
	scrollFrame.Parent = listContainer

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 7)
	listLayout.Parent = scrollFrame

	local listPad = Instance.new("UIPadding")
	listPad.PaddingTop = UDim.new(0, 4)
	listPad.PaddingBottom = UDim.new(0, 6)
	listPad.PaddingLeft = UDim.new(0, 3)
	listPad.PaddingRight = UDim.new(0, 8)
	listPad.Parent = scrollFrame

	local emptyLabel = Instance.new("TextLabel")
	emptyLabel.Name = "EmptyState"
	emptyLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	emptyLabel.Position = UDim2.fromScale(0.5, 0.5)
	emptyLabel.Size = UDim2.new(0.88, 0, 0, 68)
	emptyLabel.BackgroundTransparency = 1
	emptyLabel.Font = Enum.Font.FredokaOne
	emptyLabel.Text = "No active Gobblers in your pen!\nTap Equip Best below!"
	emptyLabel.TextColor3 = rgb(196, 210, 238)
	emptyLabel.TextSize = 18
	emptyLabel.TextWrapped = true
	emptyLabel.Visible = true
	emptyLabel.ZIndex = 7
	emptyLabel.Parent = listContainer
	addStroke(emptyLabel, 2.8, rgb(10, 12, 18), false)

	-- =========================================================================
	-- Bottom Chunky Bright-Green 3D "Equip Best" Button (below the list card)
	-- =========================================================================
	local equipBestHolder = Instance.new("Frame")
	equipBestHolder.Name = "EquipBestHolder"
	equipBestHolder.AnchorPoint = Vector2.new(0.5, 1)
	equipBestHolder.Position = UDim2.new(0.5, 0, 1, 0)
	equipBestHolder.Size = UDim2.new(1, 0, 0, 56)
	equipBestHolder.BackgroundTransparency = 1
	equipBestHolder.BorderSizePixel = 0
	equipBestHolder.ZIndex = 5
	equipBestHolder.Parent = panelWrapper

	local equipBestBevel = Instance.new("Frame")
	equipBestBevel.Name = "Bevel"
	equipBestBevel.Position = UDim2.fromOffset(0, 6)
	equipBestBevel.Size = UDim2.new(1, 0, 1, -6)
	equipBestBevel.BackgroundColor3 = rgb(14, 132, 34)
	equipBestBevel.BorderSizePixel = 0
	equipBestBevel.ZIndex = 5
	equipBestBevel.Parent = equipBestHolder
	addCorner(equipBestBevel, 15)
	addStroke(equipBestBevel, 4.5, rgb(12, 14, 20), true)

	local equipBestBtn = Instance.new("TextButton")
	equipBestBtn.Name = "EquipBestButton"
	equipBestBtn.Position = UDim2.fromOffset(0, 0)
	equipBestBtn.Size = UDim2.new(1, 0, 1, -6)
	equipBestBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	equipBestBtn.BorderSizePixel = 0
	equipBestBtn.AutoButtonColor = false
	equipBestBtn.Text = ""
	equipBestBtn.ZIndex = 6
	equipBestBtn.Parent = equipBestHolder
	addCorner(equipBestBtn, 15)
	addStroke(equipBestBtn, 4.5, rgb(12, 14, 20), true)
	addGradient(equipBestBtn, rgb(96, 255, 112), rgb(24, 198, 56), 90)
	addGloss(equipBestBtn, 10, 0.70)

	local equipBestLbl = Instance.new("TextLabel")
	equipBestLbl.Name = "Label"
	equipBestLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	equipBestLbl.Position = UDim2.fromScale(0.5, 0.5)
	equipBestLbl.Size = UDim2.new(0.92, 0, 0.80, 0)
	equipBestLbl.BackgroundTransparency = 1
	equipBestLbl.Font = Enum.Font.FredokaOne
	equipBestLbl.Text = "Equip Best"
	equipBestLbl.TextColor3 = Color3.new(1, 1, 1)
	equipBestLbl.TextScaled = true
	equipBestLbl.ZIndex = 8
	equipBestLbl.Parent = equipBestBtn
	addStroke(equipBestLbl, 4.2, rgb(12, 14, 20), false)

	local equipBestLimit = Instance.new("UITextSizeConstraint")
	equipBestLimit.MaxTextSize = 28
	equipBestLimit.MinTextSize = 16
	equipBestLimit.Parent = equipBestLbl

	local equipBestScale = Instance.new("UIScale")
	equipBestScale.Scale = 1
	equipBestScale.Parent = equipBestHolder

	equipBestBtn.MouseEnter:Connect(function()
		TweenService:Create(equipBestScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.03 }):Play()
	end)
	equipBestBtn.MouseLeave:Connect(function()
		TweenService:Create(equipBestScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		TweenService:Create(equipBestBtn, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 0) }):Play()
	end)
	equipBestBtn.MouseButton1Down:Connect(function()
		TweenService:Create(equipBestBtn, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 5) }):Play()
	end)
	equipBestBtn.MouseButton1Up:Connect(function()
		TweenService:Create(equipBestBtn, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 0) }):Play()
	end)
	equipBestBtn.Activated:Connect(function()
		equipBestScale.Scale = 0.95
		TweenService:Create(equipBestScale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		equipBestRemote:FireServer()
	end)

	-- =========================================================================
	-- Open / Close Slide Animations
	-- =========================================================================
	local panelTween: Tween? = nil
	local toggleTween: Tween? = nil

	local function setPanelOpen(open: boolean)
		if isOpen == open then
			return
		end
		isOpen = open

		if panelTween then
			panelTween:Cancel()
		end
		if toggleTween then
			toggleTween:Cancel()
		end

		if open then
			panelWrapper.Visible = true
			panelTween = TweenService:Create(
				panelWrapper,
				TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Position = openPanelPos }
			)
			toggleTween = TweenService:Create(
				toggleHolder,
				TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = toggleHiddenPos }
			)
			panelTween:Play()
			toggleTween:Play()
		else
			local t = TweenService:Create(
				panelWrapper,
				TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = closedPanelPos }
			)
			panelTween = t
			t.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and not isOpen then
					panelWrapper.Visible = false
				end
			end)
			toggleTween = TweenService:Create(
				toggleHolder,
				TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Position = toggleBasePos }
			)
			t:Play()
			toggleTween:Play()
		end
	end

	toggleBtn.Activated:Connect(function()
		setPanelOpen(true)
	end)

	collapseBtn.Activated:Connect(function()
		setPanelOpen(false)
	end)

	-- =========================================================================
	-- Data & UI Refresh
	-- =========================================================================
	local function getBaseLevel(): number
		local raw = player:GetAttribute("BaseLevel")
		if type(raw) == "number" then
			return math.clamp(math.floor(raw), 1, BaseUpgradeConfig.MAX_LEVEL)
		end
		if ownedPlot then
			local pRaw = ownedPlot:GetAttribute("BaseLevel")
			if type(pRaw) == "number" then
				return math.clamp(math.floor(pRaw), 1, BaseUpgradeConfig.MAX_LEVEL)
			end
		end
		return 1
	end

	local function getCurrentCash(): number
		return if cashValue then cashValue.Value else 0
	end

	local function collectActiveGobblers(): { ActiveGobblerData }
		local items: { ActiveGobblerData } = {}
		if not (ownedPlot and ownedPlot.Parent) then
			return items
		end
		local activeFolder = ownedPlot:FindFirstChild("ActiveGoobers")
		if not activeFolder then
			return items
		end

		for _, child in activeFolder:GetChildren() do
			if not child:IsA("Model") then
				continue
			end
			local gooberId = child:GetAttribute("GooberId")
			if type(gooberId) ~= "string" or gooberId == "" then
				continue
			end
			local zoneIndex = child:GetAttribute("ZoneIndex")
			local meteorId = child:GetAttribute("MeteorId")
			local meteorType = child:GetAttribute("MeteorType")
			local rarity = child:GetAttribute("Rarity")
			local cashPerSec = child:GetAttribute("CashPerSec")
			local displayName = child:GetAttribute("GooberName")

			local zIdx = if type(zoneIndex) == "number" then zoneIndex else 1
			local mId = if type(meteorId) == "number" then meteorId else 1
			local mType = if type(meteorType) == "string" then meteorType else "MossStone"
			local rar: MeteorConfig.Rarity = if type(rarity) == "string" then (rarity :: MeteorConfig.Rarity) else "Common"
			local cps = if type(cashPerSec) == "number" then cashPerSec else 1
			local nameStr = if type(displayName) == "string" and displayName ~= ""
				then displayName
				else GooberConfig.GetDisplayName(zIdx, mId, mType)

			table.insert(items, {
				Id = gooberId,
				Name = nameStr,
				Rarity = rar,
				ZoneIndex = zIdx,
				MeteorId = mId,
				MeteorType = mType,
				CashPerSec = cps,
			})
		end

		table.sort(items, function(a: ActiveGobblerData, b: ActiveGobblerData)
			if a.CashPerSec ~= b.CashPerSec then
				return a.CashPerSec > b.CashPerSec
			end
			return a.Id < b.Id
		end)

		return items
	end

	local function refreshHeader(activeCount: number)
		local level = getBaseLevel()
		local maxSlots = BaseUpgradeConfig.GetMaxGobblers(level)
		activeCountLbl.Text = string.format("%d/%d Active", activeCount, maxSlots)

		local nextCfg = BaseUpgradeConfig.GetNext(level)
		if not nextCfg then
			plusEquipLbl.Text = "MAX SLOTS"
			plusEquipGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 226, 89)),
				ColorSequenceKeypoint.new(1, rgb(255, 148, 34)),
			})
			plusEquipBevel.BackgroundColor3 = rgb(166, 92, 10)
			return
		end

		plusEquipLbl.Text = string.format("+1 EQUIP [%s]", BaseUpgradeConfig.FormatCash(nextCfg.Price))
		local canAfford = getCurrentCash() >= nextCfg.Price
		if canAfford then
			plusEquipGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(92, 255, 106)),
				ColorSequenceKeypoint.new(1, rgb(24, 201, 56)),
			})
			plusEquipBevel.BackgroundColor3 = rgb(14, 132, 34)
		else
			plusEquipGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 94, 108)),
				ColorSequenceKeypoint.new(1, rgb(214, 28, 44)),
			})
			plusEquipBevel.BackgroundColor3 = rgb(138, 16, 26)
		end
	end

	local function createGobblerRow(data: ActiveGobblerData, order: number): Frame
		local rarityColor = MeteorConfig.GetRarityColor(data.Rarity)

		local row = Instance.new("Frame")
		row.Name = "Row_" .. data.Id
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, 66)
		row.BackgroundColor3 = Color3.new(1, 1, 1)
		row.BorderSizePixel = 0
		row.ZIndex = 7
		addCorner(row, 12)
		addStroke(row, 3, rgb(12, 14, 20), true)
		addGradient(
			row,
			rarityColor:Lerp(rgb(42, 50, 74), 0.72),
			rarityColor:Lerp(rgb(24, 30, 48), 0.84),
			90
		)

		-- Left: Square 3D ViewportFrame inside a rounded icon slot
		local iconBox = Instance.new("Frame")
		iconBox.Name = "IconBox"
		iconBox.AnchorPoint = Vector2.new(0, 0.5)
		iconBox.Position = UDim2.new(0, 6, 0.5, 0)
		iconBox.Size = UDim2.fromOffset(54, 54)
		iconBox.BackgroundColor3 = rarityColor:Lerp(rgb(22, 28, 44), 0.65)
		iconBox.BorderSizePixel = 0
		iconBox.ZIndex = 7
		iconBox.Parent = row
		addCorner(iconBox, 10)
		addStroke(iconBox, 2.5, rgb(14, 16, 22), true)

		buildGooberViewport(iconBox, data.ZoneIndex, data.MeteorId, data.MeteorType)

		-- Center: Rarity-colored Name + exact earnings "($X/s)"
		local infoCol = Instance.new("Frame")
		infoCol.Name = "Info"
		infoCol.Position = UDim2.new(0, 68, 0, 6)
		infoCol.Size = UDim2.new(1, -158, 1, -12)
		infoCol.BackgroundTransparency = 1
		infoCol.BorderSizePixel = 0
		infoCol.ZIndex = 8
		infoCol.Parent = row

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "NameLabel"
		nameLbl.Position = UDim2.fromScale(0, 0.02)
		nameLbl.Size = UDim2.fromScale(1, 0.52)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.FredokaOne
		nameLbl.Text = data.Name
		nameLbl.TextColor3 = rarityColor:Lerp(Color3.new(1, 1, 1), 0.16)
		nameLbl.TextScaled = true
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.ZIndex = 8
		nameLbl.Parent = infoCol
		addStroke(nameLbl, 2.8, rgb(10, 12, 18), false)

		local nameLimit = Instance.new("UITextSizeConstraint")
		nameLimit.MaxTextSize = 19
		nameLimit.MinTextSize = 11
		nameLimit.Parent = nameLbl

		local earnLbl = Instance.new("TextLabel")
		earnLbl.Name = "EarningsLabel"
		earnLbl.Position = UDim2.fromScale(0, 0.54)
		earnLbl.Size = UDim2.fromScale(1, 0.44)
		earnLbl.BackgroundTransparency = 1
		earnLbl.Font = Enum.Font.FredokaOne
		earnLbl.Text = "(" .. GooberConfig.FormatCashPerSec(data.CashPerSec) .. ")"
		earnLbl.TextColor3 = rgb(92, 255, 112)
		earnLbl.TextScaled = true
		earnLbl.TextXAlignment = Enum.TextXAlignment.Left
		earnLbl.ZIndex = 8
		earnLbl.Parent = infoCol
		addStroke(earnLbl, 2.6, rgb(10, 12, 18), false)

		local earnLimit = Instance.new("UITextSizeConstraint")
		earnLimit.MaxTextSize = 17
		earnLimit.MinTextSize = 11
		earnLimit.Parent = earnLbl

		-- Right: Chunky raised red "Unequip" button
		local unequipHolder = Instance.new("Frame")
		unequipHolder.Name = "UnequipHolder"
		unequipHolder.AnchorPoint = Vector2.new(1, 0.5)
		unequipHolder.Position = UDim2.new(1, -8, 0.5, 0)
		unequipHolder.Size = UDim2.fromOffset(78, 38)
		unequipHolder.BackgroundTransparency = 1
		unequipHolder.BorderSizePixel = 0
		unequipHolder.ZIndex = 8
		unequipHolder.Parent = row

		local unequipBevel = Instance.new("Frame")
		unequipBevel.Name = "Bevel"
		unequipBevel.Position = UDim2.fromOffset(0, 4)
		unequipBevel.Size = UDim2.new(1, 0, 1, -4)
		unequipBevel.BackgroundColor3 = rgb(142, 16, 26)
		unequipBevel.BorderSizePixel = 0
		unequipBevel.ZIndex = 8
		unequipBevel.Parent = unequipHolder
		addCorner(unequipBevel, 9)
		addStroke(unequipBevel, 2.8, rgb(14, 16, 22), true)

		local unequipBtn = Instance.new("TextButton")
		unequipBtn.Name = "UnequipButton"
		unequipBtn.Position = UDim2.fromOffset(0, 0)
		unequipBtn.Size = UDim2.new(1, 0, 1, -4)
		unequipBtn.BackgroundColor3 = Color3.new(1, 1, 1)
		unequipBtn.BorderSizePixel = 0
		unequipBtn.AutoButtonColor = false
		unequipBtn.Text = ""
		unequipBtn.ZIndex = 9
		unequipBtn.Parent = unequipHolder
		addCorner(unequipBtn, 9)
		addStroke(unequipBtn, 2.8, rgb(14, 16, 22), true)
		addGradient(unequipBtn, rgb(255, 92, 104), rgb(214, 28, 44), 90)
		addGloss(unequipBtn, 6, 0.72)

		local unequipLbl = Instance.new("TextLabel")
		unequipLbl.Name = "Label"
		unequipLbl.Size = UDim2.new(0.92, 0, 0.84, 0)
		unequipLbl.Position = UDim2.new(0.04, 0, 0.08, 0)
		unequipLbl.BackgroundTransparency = 1
		unequipLbl.Font = Enum.Font.FredokaOne
		unequipLbl.Text = "Unequip"
		unequipLbl.TextColor3 = Color3.new(1, 1, 1)
		unequipLbl.TextScaled = true
		unequipLbl.ZIndex = 11
		unequipLbl.Parent = unequipBtn
		addStroke(unequipLbl, 2.6, rgb(14, 16, 22), false)

		local unequipLimit = Instance.new("UITextSizeConstraint")
		unequipLimit.MaxTextSize = 15
		unequipLimit.MinTextSize = 10
		unequipLimit.Parent = unequipLbl

		unequipBtn.MouseButton1Down:Connect(function()
			unequipBtn.Position = UDim2.fromOffset(0, 3)
		end)
		unequipBtn.MouseButton1Up:Connect(function()
			unequipBtn.Position = UDim2.fromOffset(0, 0)
		end)
		unequipBtn.MouseLeave:Connect(function()
			unequipBtn.Position = UDim2.fromOffset(0, 0)
		end)
		unequipBtn.Activated:Connect(function()
			unequipRemote:FireServer(data.Id)
		end)

		return row
	end

	local lastActiveCount = 0

	local function rebuildList()
		for _, child in scrollFrame:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end

		local activeItems = collectActiveGobblers()
		lastActiveCount = #activeItems
		emptyLabel.Visible = (#activeItems == 0)

		for idx, item in activeItems do
			local row = createGobblerRow(item, idx)
			row.Parent = scrollFrame
		end

		refreshHeader(lastActiveCount)
	end

	local function queueRefresh()
		if refreshQueued then
			return
		end
		refreshQueued = true
		task.defer(function()
			refreshQueued = false
			rebuildList()
		end)
	end

	-- "+1 EQUIP" click -> triggers existing server UpgradeBase system
	plusEquipBtn.Activated:Connect(function()
		local level = getBaseLevel()
		local nextCfg = BaseUpgradeConfig.GetNext(level)
		if not nextCfg then
			return
		end
		if ownedPlot and ownedPlot:GetAttribute("IsUpgrading") == true then
			return
		end
		local cash = getCurrentCash()
		if cash < nextCfg.Price then
			shakePlusEquip()
			local missing = math.max(1, math.ceil(nextCfg.Price - cash))
			CandyNotify.Show(
				string.format('💸 Need <font color="#FF5A68">%s</font> more Cash!', BaseUpgradeConfig.FormatCash(missing))
			)
			return
		end
		upgradeBaseRemote:FireServer()
	end)

	-- Bind to owned plot's ActiveGoobers folder
	local function disconnectActiveFolder()
		for _, conn in activeFolderConns do
			conn:Disconnect()
		end
		table.clear(activeFolderConns)
	end

	local function bindActiveFolder(folder: Instance)
		disconnectActiveFolder()
		table.insert(activeFolderConns, folder.ChildAdded:Connect(queueRefresh))
		table.insert(activeFolderConns, folder.ChildRemoved:Connect(queueRefresh))
		queueRefresh()
	end

	local function setOwnedPlot(plot: Model?)
		if ownedPlot == plot then
			return
		end
		disconnectActiveFolder()
		ownedPlot = plot
		if plot then
			local activeFolder = plot:FindFirstChild("ActiveGoobers")
			if activeFolder then
				bindActiveFolder(activeFolder)
			end
			table.insert(activeFolderConns, plot.ChildAdded:Connect(function(child)
				if child.Name == "ActiveGoobers" then
					bindActiveFolder(child)
				end
			end))
		end
		queueRefresh()
	end

	local function bindPlot(plot: Instance)
		if not plot:IsA("Model") then
			return
		end
		local function checkOwner()
			if plot:GetAttribute("OwnerUserId") == player.UserId then
				setOwnedPlot(plot)
			elseif ownedPlot == plot then
				setOwnedPlot(nil)
			end
		end
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(checkOwner)
		plot:GetAttributeChangedSignal("BaseLevel"):Connect(function()
			if ownedPlot == plot then
				refreshHeader(lastActiveCount)
			end
		end)
		checkOwner()
	end

	task.spawn(function()
		local plotsFolder = workspace:WaitForChild("PlotSpawns")
		plotsFolder.ChildAdded:Connect(bindPlot)
		for _, child in plotsFolder:GetChildren() do
			bindPlot(child)
		end
	end)

	-- Watch Cash, BaseLevel, MaxGobblers
	task.spawn(function()
		local leaderstats = player:WaitForChild("leaderstats", 30)
		if not leaderstats then
			return
		end
		local cash = leaderstats:WaitForChild("Cash", 30)
		if cash and cash:IsA("NumberValue") then
			cashValue = cash
			cash.Changed:Connect(function()
				refreshHeader(lastActiveCount)
			end)
			refreshHeader(lastActiveCount)
		end
	end)

	player:GetAttributeChangedSignal("BaseLevel"):Connect(function()
		refreshHeader(lastActiveCount)
	end)
	player:GetAttributeChangedSignal("MaxGobblers"):Connect(function()
		refreshHeader(lastActiveCount)
	end)

	refreshHeader(0)
end

return ActiveGobblersHud
