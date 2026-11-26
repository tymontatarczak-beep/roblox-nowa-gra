--!strict
-- Candy-style Sell Shop UI (Gobblers & Orbs tabs, Weight/Value sorting, Select All,
-- 4-column 3D ViewportFrame grid, live Total Value & Sell button), proximity pad auto-open/close,
-- and lightweight client-side animations for the Safe Zone Sell Shop stall.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))
local UISounds = require(script.Parent.UISounds)

type SellInventoryItem = {
	Id: string,
	ItemKind: "Core" | "Goober",
	ZoneIndex: number,
	MeteorId: number,
	MeteorType: string,
	Rarity: MeteorConfig.Rarity,
	Name: string?,
	CashPerSec: number?,
	WeightKg: number?,
	SellPrice: number?,
}

type TabMode = "Gobbler" | "Egg"
type SortField = "Value" | "Weight"

type CardEntry = {
	Item: SellInventoryItem,
	WeightKg: number,
	SellPrice: number,
	Button: TextButton,
	BorderStroke: UIStroke,
	CheckBadge: Frame,
	PreviewModel: Model?,
	PreviewCenterOffset: Vector3,
	IsGoober: boolean,
}

local SellShop = {}

local OPEN_DIST = 5.5
local CLOSE_DIST = 8.5

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function addCorner(parent: Instance, px: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = parent
	return c
end

local function addTextStroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Color = color or rgb(14, 16, 22)
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

local function addBorderStroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color or rgb(14, 16, 22)
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

-- Pure-UI diagonal semi-transparent glossy stripes (zero rbxassetid)
local function addDiagonalStripes(parent: Instance, count: number, stripeWidthPx: number, spacingPx: number, transparency: number)
	local holder = Instance.new("Frame")
	holder.Name = "StripeLayer"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.ClipsDescendants = true
	holder.ZIndex = 1
	holder.Parent = parent

	for i = 0, count - 1 do
		local strip = Instance.new("Frame")
		strip.Name = "Stripe_" .. tostring(i + 1)
		strip.AnchorPoint = Vector2.new(0.5, 0.5)
		strip.Size = UDim2.new(0, stripeWidthPx, 2.8, 0)
		strip.Position = UDim2.new(0, -40 + i * spacingPx, 0.5, 0)
		strip.Rotation = -24
		strip.BackgroundColor3 = Color3.new(1, 1, 1)
		strip.BackgroundTransparency = transparency
		strip.BorderSizePixel = 0
		strip.ZIndex = 1
		strip.Parent = holder
	end
end

local function getItemWeightKg(item: SellInventoryItem): number
	if type(item.WeightKg) == "number" and item.WeightKg > 0 then
		return math.round(item.WeightKg)
	end
	return 1
end

local function getItemSellPrice(item: SellInventoryItem): number
	if type(item.SellPrice) == "number" and item.SellPrice > 0 then
		return math.floor(item.SellPrice)
	end
	if item.ItemKind == "Goober" then
		local cps = item.CashPerSec
			or GooberConfig.CalculateCashPerSec(item.ZoneIndex, item.Rarity, getItemWeightKg(item), item.MeteorType)
		return math.max(1, math.floor(cps * 20))
	end
	local estCps = GooberConfig.CalculateCashPerSec(item.ZoneIndex, item.Rarity, getItemWeightKg(item), item.MeteorType)
	return math.max(5, math.floor(estCps * 5))
end

local function formatCash(amount: number): string
	return "$" .. GooberConfig.FormatNumber(math.max(0, math.floor(amount)))
end

local function buildItemViewport(parent: Instance, item: SellInventoryItem): (Model?, Vector3)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "ItemViewport"
	vp.AnchorPoint = Vector2.new(0.5, 0.5)
	vp.Position = UDim2.fromScale(0.5, 0.45)
	vp.Size = UDim2.fromScale(0.84, 0.56)
	vp.BackgroundTransparency = 1
	vp.Active = false
	vp.Ambient = rgb(232, 236, 248)
	vp.LightColor = rgb(255, 252, 244)
	vp.LightDirection = if item.ItemKind == "Goober" then Vector3.new(-0.8, -1.0, 0.9) else Vector3.new(-1, -1.1, -0.7)
	vp.ZIndex = 4
	vp.Parent = parent

	local cam = Instance.new("Camera")
	cam.FieldOfView = 36
	cam.Parent = vp
	vp.CurrentCamera = cam

	local model: Model?
	if item.ItemKind == "Goober" then
		model = GooberConfig.BuildGoober(item.ZoneIndex, item.MeteorId, 1, false, item.MeteorType)
	else
		model = CoreVisuals.BuildCore(item.ZoneIndex, item.MeteorId, 1, false, item.MeteorType)
	end

	if not model then
		return nil, Vector3.zero
	end

	model.Parent = vp
	local bbCFrame, bbSize = model:GetBoundingBox()
	local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
	local radius = math.max(0.85, bbSize.Magnitude * 0.5)
	local camDist = (radius / math.sin(math.rad(18))) * 0.86

	if item.ItemKind == "Goober" then
		-- Goober front face is -Z; angle slightly for a cute front-3/4 portrait
		model:PivotTo(CFrame.Angles(math.rad(-6), math.rad(18), 0) * CFrame.new(-centerOffset))
		cam.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.16, -camDist), Vector3.new(0, 0, 0))
	else
		model:PivotTo(CFrame.Angles(math.rad(-14), math.rad(28), 0) * CFrame.new(-centerOffset))
		cam.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.22, camDist), Vector3.new(0, 0, 0))
	end

	return model, centerOffset
end

function SellShop.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local inventoryUpdatedRemote = remotes:WaitForChild("InventoryUpdated") :: RemoteEvent
	local requestInventoryRemote = remotes:WaitForChild("RequestInventory") :: RemoteEvent
	local sellItemsRemote = remotes:WaitForChild("SellItemsRequest") :: RemoteEvent

	local allItems: { SellInventoryItem } = {}
	local activeTab: TabMode = "Gobbler"
	local sortField: SortField = "Value"
	local sortDescending = true
	local selectedIds: { [string]: boolean } = {}
	local cardEntries: { CardEntry } = {}

	-- ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "SellShopGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 16
	gui.Parent = playerGui

	-- Main centered candy window (~74% width, responsive)
	local window = Instance.new("Frame")
	window.Name = "SellShopWindow"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromScale(0.74, 0.72)
	window.BackgroundColor3 = rgb(34, 37, 46) -- #22252E
	window.BorderSizePixel = 0
	window.ClipsDescendants = true
	window.Visible = false
	window.Parent = gui
	addCorner(window, 22)
	addBorderStroke(window, 5.5, rgb(14, 16, 22))

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(580, 380)
	sizeConstraint.MaxSize = Vector2.new(1080, 620)
	sizeConstraint.Parent = window

	local windowScale = Instance.new("UIScale")
	windowScale.Scale = 0.01
	windowScale.Parent = window

	-- =========================================================================
	-- TOP HEADER BAR (~15% height): Lime-green gradient + diagonal stripes + tabs + red X
	-- =========================================================================
	local header = Instance.new("Frame")
	header.Name = "HeaderBar"
	header.Size = UDim2.new(1, 0, 0.15, 0)
	header.Position = UDim2.fromScale(0, 0)
	header.BackgroundColor3 = Color3.new(1, 1, 1)
	header.BorderSizePixel = 0
	header.ClipsDescendants = true
	header.ZIndex = 3
	header.Parent = window

	local headerGrad = Instance.new("UIGradient")
	headerGrad.Rotation = 0
	headerGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(140, 255, 46)), -- #8CFF2E
		ColorSequenceKeypoint.new(1, rgb(58, 212, 25)), -- #3AD419
	})
	headerGrad.Parent = header

	addDiagonalStripes(header, 24, 24, 54, 0.84)

	local headerDivider = Instance.new("Frame")
	headerDivider.Name = "HeaderDivider"
	headerDivider.AnchorPoint = Vector2.new(0, 1)
	headerDivider.Position = UDim2.fromScale(0, 1)
	headerDivider.Size = UDim2.new(1, 0, 0, 5)
	headerDivider.BackgroundColor3 = rgb(14, 16, 22)
	headerDivider.BorderSizePixel = 0
	headerDivider.ZIndex = 5
	headerDivider.Parent = header

	local headerLeft = Instance.new("Frame")
	headerLeft.Name = "HeaderLeft"
	headerLeft.Size = UDim2.new(0.86, 0, 1, -5)
	headerLeft.Position = UDim2.fromOffset(20, 0)
	headerLeft.BackgroundTransparency = 1
	headerLeft.ZIndex = 4
	headerLeft.Parent = header

	local headerLeftLayout = Instance.new("UIListLayout")
	headerLeftLayout.FillDirection = Enum.FillDirection.Horizontal
	headerLeftLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	headerLeftLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headerLeftLayout.Padding = UDim.new(0, 14)
	headerLeftLayout.Parent = headerLeft

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.LayoutOrder = 1
	titleLabel.AutomaticSize = Enum.AutomaticSize.X
	titleLabel.Size = UDim2.new(0, 0, 0.78, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.Text = "💰 Sell Shop"
	titleLabel.TextColor3 = Color3.new(1, 1, 1)
	titleLabel.TextScaled = true
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.ZIndex = 5
	titleLabel.Parent = headerLeft
	addTextStroke(titleLabel, 4.5, rgb(14, 16, 22))

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 42
	titleConstraint.MinTextSize = 20
	titleConstraint.Parent = titleLabel

	local function createTabButton(name: string, labelText: string, order: number): (TextButton, UIGradient, TextLabel)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.LayoutOrder = order
		btn.Size = UDim2.new(0, 134, 0.64, 0)
		btn.BackgroundColor3 = Color3.new(1, 1, 1)
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.ZIndex = 5
		btn.Parent = headerLeft
		addCorner(btn, 12)
		addBorderStroke(btn, 3.8, rgb(14, 16, 22))

		local grad = Instance.new("UIGradient")
		grad.Rotation = 90
		grad.Parent = btn

		local gloss = Instance.new("Frame")
		gloss.Name = "Gloss"
		gloss.AnchorPoint = Vector2.new(0.5, 0)
		gloss.Position = UDim2.new(0.5, 0, 0, 3)
		gloss.Size = UDim2.new(0.88, 0, 0.34, 0)
		gloss.BackgroundColor3 = Color3.new(1, 1, 1)
		gloss.BackgroundTransparency = 0.75
		gloss.BorderSizePixel = 0
		gloss.ZIndex = 6
		gloss.Parent = btn
		addCorner(gloss, 8)

		local lbl = Instance.new("TextLabel")
		lbl.Name = "Label"
		lbl.Size = UDim2.new(0.92, 0, 0.84, 0)
		lbl.Position = UDim2.new(0.04, 0, 0.08, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = labelText
		lbl.TextColor3 = Color3.new(1, 1, 1)
		lbl.TextScaled = true
		lbl.ZIndex = 7
		lbl.Parent = btn
		addTextStroke(lbl, 3, rgb(14, 16, 22))

		local scale = Instance.new("UIScale")
		scale.Scale = 1
		scale.Parent = btn
		btn.MouseEnter:Connect(function()
			TweenService:Create(scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.05 }):Play()
		end)
		btn.MouseLeave:Connect(function()
			TweenService:Create(scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		end)

		return btn, grad, lbl
	end

	local gobblersTabBtn, gobblersTabGrad, gobblersTabLbl = createTabButton("GobblersTab", "Gobblers", 2)
	local eggsTabBtn, eggsTabGrad, eggsTabLbl = createTabButton("OrbsTab", "Orbs", 3)

	-- Square red X close button
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -14, 0.5, -2)
	closeBtn.Size = UDim2.new(0.70, 0, 0.70, 0)
	closeBtn.SizeConstraint = Enum.SizeConstraint.RelativeYY
	closeBtn.BackgroundColor3 = rgb(255, 58, 72)
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = false
	closeBtn.Text = ""
	closeBtn.ZIndex = 6
	closeBtn.Parent = header
	addCorner(closeBtn, 12)
	addBorderStroke(closeBtn, 4, rgb(14, 16, 22))

	local closeGrad = Instance.new("UIGradient")
	closeGrad.Rotation = 90
	closeGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(255, 102, 112)),
		ColorSequenceKeypoint.new(1, rgb(214, 28, 44)),
	})
	closeGrad.Parent = closeBtn

	local closeGloss = Instance.new("Frame")
	closeGloss.AnchorPoint = Vector2.new(0.5, 0)
	closeGloss.Position = UDim2.new(0.5, 0, 0, 3)
	closeGloss.Size = UDim2.new(0.84, 0, 0.34, 0)
	closeGloss.BackgroundColor3 = Color3.new(1, 1, 1)
	closeGloss.BackgroundTransparency = 0.72
	closeGloss.BorderSizePixel = 0
	closeGloss.ZIndex = 7
	closeGloss.Parent = closeBtn
	addCorner(closeGloss, 8)

	local closeText = Instance.new("TextLabel")
	closeText.Size = UDim2.fromScale(1, 1)
	closeText.BackgroundTransparency = 1
	closeText.Font = Enum.Font.FredokaOne
	closeText.Text = "X"
	closeText.TextColor3 = Color3.new(1, 1, 1)
	closeText.TextScaled = true
	closeText.ZIndex = 8
	closeText.Parent = closeBtn
	addTextStroke(closeText, 3.5, rgb(14, 16, 22))

	local closeScale = Instance.new("UIScale")
	closeScale.Scale = 1
	closeScale.Parent = closeBtn

	-- =========================================================================
	-- MIDDLE CONTENT (69% height): Left Sidebar (22%) + Right 4-Col Grid (78%)
	-- =========================================================================
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.fromScale(0, 0.15)
	content.Size = UDim2.fromScale(1, 0.69)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.ZIndex = 2
	content.Parent = window

	-- Left Sort Sidebar (~22% width)
	local sidebar = Instance.new("Frame")
	sidebar.Name = "Sidebar"
	sidebar.Position = UDim2.fromScale(0, 0)
	sidebar.Size = UDim2.fromScale(0.22, 1)
	sidebar.BackgroundColor3 = rgb(27, 30, 38)
	sidebar.BorderSizePixel = 0
	sidebar.ZIndex = 3
	sidebar.Parent = content

	local sidebarDivider = Instance.new("Frame")
	sidebarDivider.AnchorPoint = Vector2.new(1, 0)
	sidebarDivider.Position = UDim2.fromScale(1, 0)
	sidebarDivider.Size = UDim2.new(0, 4, 1, 0)
	sidebarDivider.BackgroundColor3 = rgb(14, 16, 22)
	sidebarDivider.BorderSizePixel = 0
	sidebarDivider.ZIndex = 4
	sidebarDivider.Parent = sidebar

	local sidebarInner = Instance.new("Frame")
	sidebarInner.Size = UDim2.new(1, -24, 1, -24)
	sidebarInner.Position = UDim2.fromOffset(10, 12)
	sidebarInner.BackgroundTransparency = 1
	sidebarInner.ZIndex = 4
	sidebarInner.Parent = sidebar

	local sideLayout = Instance.new("UIListLayout")
	sideLayout.FillDirection = Enum.FillDirection.Vertical
	sideLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	sideLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sideLayout.Padding = UDim.new(0, 12)
	sideLayout.Parent = sidebarInner

	local sortHeading = Instance.new("TextLabel")
	sortHeading.Name = "SortHeading"
	sortHeading.LayoutOrder = 1
	sortHeading.Size = UDim2.new(1, 0, 0, 32)
	sortHeading.BackgroundTransparency = 1
	sortHeading.Font = Enum.Font.FredokaOne
	sortHeading.Text = "Sort By:"
	sortHeading.TextColor3 = Color3.new(1, 1, 1)
	sortHeading.TextScaled = true
	sortHeading.ZIndex = 5
	sortHeading.Parent = sidebarInner
	addTextStroke(sortHeading, 3.2, rgb(14, 16, 22))

	local function createSidebarButton(name: string, text: string, order: number): (TextButton, UIGradient, TextLabel)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.LayoutOrder = order
		btn.Size = UDim2.new(1, 0, 0, 46)
		btn.BackgroundColor3 = Color3.new(1, 1, 1)
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.ZIndex = 5
		btn.Parent = sidebarInner
		addCorner(btn, 12)
		addBorderStroke(btn, 3.8, rgb(14, 16, 22))

		local grad = Instance.new("UIGradient")
		grad.Rotation = 90
		grad.Parent = btn

		local gloss = Instance.new("Frame")
		gloss.AnchorPoint = Vector2.new(0.5, 0)
		gloss.Position = UDim2.new(0.5, 0, 0, 3)
		gloss.Size = UDim2.new(0.88, 0, 0.34, 0)
		gloss.BackgroundColor3 = Color3.new(1, 1, 1)
		gloss.BackgroundTransparency = 0.76
		gloss.BorderSizePixel = 0
		gloss.ZIndex = 6
		gloss.Parent = btn
		addCorner(gloss, 8)

		local lbl = Instance.new("TextLabel")
		lbl.Name = "Label"
		lbl.Size = UDim2.new(0.90, 0, 0.78, 0)
		lbl.Position = UDim2.new(0.05, 0, 0.11, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = text
		lbl.TextColor3 = Color3.new(1, 1, 1)
		lbl.TextScaled = true
		lbl.ZIndex = 7
		lbl.Parent = btn
		addTextStroke(lbl, 3, rgb(14, 16, 22))

		local scale = Instance.new("UIScale")
		scale.Scale = 1
		scale.Parent = btn
		btn.MouseEnter:Connect(function()
			TweenService:Create(scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.04 }):Play()
		end)
		btn.MouseLeave:Connect(function()
			TweenService:Create(scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		end)

		return btn, grad, lbl
	end

	local weightBtn, weightGrad, weightLbl = createSidebarButton("WeightSortBtn", "Weight ↓", 2)
	local valueBtn, valueGrad, valueLbl = createSidebarButton("ValueSortBtn", "Value ↓", 3)

	local spacer = Instance.new("Frame")
	spacer.Name = "Spacer"
	spacer.LayoutOrder = 4
	spacer.Size = UDim2.new(1, 0, 0, 10)
	spacer.BackgroundTransparency = 1
	spacer.Parent = sidebarInner

	local selectAllBtn, selectAllGrad, selectAllLbl = createSidebarButton("SelectAllBtn", "✓ Select All", 5)

	-- Right Grid Area (~78% width)
	local gridContainer = Instance.new("Frame")
	gridContainer.Name = "GridContainer"
	gridContainer.Position = UDim2.fromScale(0.22, 0)
	gridContainer.Size = UDim2.fromScale(0.78, 1)
	gridContainer.BackgroundTransparency = 1
	gridContainer.BorderSizePixel = 0
	gridContainer.ZIndex = 3
	gridContainer.Parent = content

	local scrollFrame = Instance.new("ScrollingFrame")
	scrollFrame.Name = "ItemsScroll"
	scrollFrame.Position = UDim2.fromOffset(12, 10)
	scrollFrame.Size = UDim2.new(1, -24, 1, -20)
	scrollFrame.BackgroundTransparency = 1
	scrollFrame.BorderSizePixel = 0
	scrollFrame.ScrollingDirection = Enum.ScrollingDirection.Y
	scrollFrame.ScrollBarThickness = 8
	scrollFrame.ScrollBarImageColor3 = rgb(92, 240, 88)
	scrollFrame.ScrollBarImageTransparency = 0.25
	scrollFrame.CanvasSize = UDim2.fromOffset(0, 0)
	scrollFrame.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	scrollFrame.ZIndex = 3
	scrollFrame.Parent = gridContainer

	local GRID_GAP = 12
	local GRID_PAD = 6
	local gridPad = Instance.new("UIPadding")
	gridPad.PaddingLeft = UDim.new(0, GRID_PAD)
	gridPad.PaddingRight = UDim.new(0, GRID_PAD + 8)
	gridPad.PaddingTop = UDim.new(0, GRID_PAD)
	gridPad.PaddingBottom = UDim.new(0, GRID_PAD + 6)
	gridPad.Parent = scrollFrame

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellPadding = UDim2.fromOffset(GRID_GAP, GRID_GAP)
	gridLayout.CellSize = UDim2.fromOffset(145, 166)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	gridLayout.StartCorner = Enum.StartCorner.TopLeft
	gridLayout.Parent = scrollFrame

	local emptyLabel = Instance.new("TextLabel")
	emptyLabel.Name = "EmptyState"
	emptyLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	emptyLabel.Position = UDim2.fromScale(0.5, 0.5)
	emptyLabel.Size = UDim2.new(0.86, 0, 0, 48)
	emptyLabel.BackgroundTransparency = 1
	emptyLabel.Font = Enum.Font.FredokaOne
	emptyLabel.Text = "No Gobblers in inventory!"
	emptyLabel.TextColor3 = rgb(195, 205, 224)
	emptyLabel.TextScaled = true
	emptyLabel.Visible = false
	emptyLabel.ZIndex = 5
	emptyLabel.Parent = gridContainer
	addTextStroke(emptyLabel, 3.2, rgb(14, 16, 22))

	local emptyConstraint = Instance.new("UITextSizeConstraint")
	emptyConstraint.MaxTextSize = 30
	emptyConstraint.MinTextSize = 16
	emptyConstraint.Parent = emptyLabel

	-- =========================================================================
	-- BOTTOM BAR (pinned at bottom, ~16% height): Total Value + Sell button
	-- =========================================================================
	local bottomBar = Instance.new("Frame")
	bottomBar.Name = "BottomBar"
	bottomBar.AnchorPoint = Vector2.new(0, 1)
	bottomBar.Position = UDim2.fromScale(0, 1)
	bottomBar.Size = UDim2.fromScale(1, 0.16)
	bottomBar.BackgroundColor3 = rgb(25, 28, 36)
	bottomBar.BorderSizePixel = 0
	bottomBar.ZIndex = 4
	bottomBar.Parent = window

	local bottomDivider = Instance.new("Frame")
	bottomDivider.Size = UDim2.new(1, 0, 0, 4)
	bottomDivider.Position = UDim2.fromScale(0, 0)
	bottomDivider.BackgroundColor3 = rgb(14, 16, 22)
	bottomDivider.BorderSizePixel = 0
	bottomDivider.ZIndex = 5
	bottomDivider.Parent = bottomBar

	local totalGroup = Instance.new("Frame")
	totalGroup.Name = "TotalValueGroup"
	totalGroup.Position = UDim2.new(0, 22, 0, 4)
	totalGroup.Size = UDim2.new(0.62, 0, 1, -4)
	totalGroup.BackgroundTransparency = 1
	totalGroup.ZIndex = 5
	totalGroup.Parent = bottomBar

	local totalLayout = Instance.new("UIListLayout")
	totalLayout.FillDirection = Enum.FillDirection.Horizontal
	totalLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	totalLayout.SortOrder = Enum.SortOrder.LayoutOrder
	totalLayout.Padding = UDim.new(0, 12)
	totalLayout.Parent = totalGroup

	local totalTitleLbl = Instance.new("TextLabel")
	totalTitleLbl.LayoutOrder = 1
	totalTitleLbl.AutomaticSize = Enum.AutomaticSize.X
	totalTitleLbl.Size = UDim2.new(0, 0, 0.68, 0)
	totalTitleLbl.BackgroundTransparency = 1
	totalTitleLbl.Font = Enum.Font.FredokaOne
	totalTitleLbl.Text = "Total Value:"
	totalTitleLbl.TextColor3 = Color3.new(1, 1, 1)
	totalTitleLbl.TextScaled = true
	totalTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
	totalTitleLbl.ZIndex = 5
	totalTitleLbl.Parent = totalGroup
	addTextStroke(totalTitleLbl, 3.6, rgb(14, 16, 22))

	local totalTitleConstraint = Instance.new("UITextSizeConstraint")
	totalTitleConstraint.MaxTextSize = 32
	totalTitleConstraint.MinTextSize = 16
	totalTitleConstraint.Parent = totalTitleLbl

	local totalAmountLbl = Instance.new("TextLabel")
	totalAmountLbl.Name = "TotalAmount"
	totalAmountLbl.LayoutOrder = 2
	totalAmountLbl.AutomaticSize = Enum.AutomaticSize.X
	totalAmountLbl.Size = UDim2.new(0, 0, 0.76, 0)
	totalAmountLbl.BackgroundTransparency = 1
	totalAmountLbl.Font = Enum.Font.FredokaOne
	totalAmountLbl.Text = "💵 $0"
	totalAmountLbl.TextColor3 = rgb(98, 255, 118)
	totalAmountLbl.TextScaled = true
	totalAmountLbl.TextXAlignment = Enum.TextXAlignment.Left
	totalAmountLbl.ZIndex = 5
	totalAmountLbl.Parent = totalGroup
	addTextStroke(totalAmountLbl, 3.8, rgb(14, 16, 22))

	local totalAmtConstraint = Instance.new("UITextSizeConstraint")
	totalAmtConstraint.MaxTextSize = 36
	totalAmtConstraint.MinTextSize = 18
	totalAmtConstraint.Parent = totalAmountLbl

	-- Sell Button (right side of bottom bar)
	local sellBtn = Instance.new("TextButton")
	sellBtn.Name = "SellButton"
	sellBtn.AnchorPoint = Vector2.new(1, 0.5)
	sellBtn.Position = UDim2.new(1, -20, 0.5, 2)
	sellBtn.Size = UDim2.new(0.27, 0, 0.72, 0)
	sellBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	sellBtn.BorderSizePixel = 0
	sellBtn.AutoButtonColor = false
	sellBtn.Text = ""
	sellBtn.ZIndex = 5
	sellBtn.Parent = bottomBar
	addCorner(sellBtn, 14)
	addBorderStroke(sellBtn, 4.2, rgb(14, 16, 22))

	local sellGrad = Instance.new("UIGradient")
	sellGrad.Rotation = 90
	sellGrad.Parent = sellBtn

	local sellGloss = Instance.new("Frame")
	sellGloss.AnchorPoint = Vector2.new(0.5, 0)
	sellGloss.Position = UDim2.new(0.5, 0, 0, 3)
	sellGloss.Size = UDim2.new(0.90, 0, 0.34, 0)
	sellGloss.BackgroundColor3 = Color3.new(1, 1, 1)
	sellGloss.BackgroundTransparency = 0.74
	sellGloss.BorderSizePixel = 0
	sellGloss.ZIndex = 6
	sellGloss.Parent = sellBtn
	addCorner(sellGloss, 9)

	local sellLbl = Instance.new("TextLabel")
	sellLbl.Name = "Label"
	sellLbl.Size = UDim2.new(0.92, 0, 0.84, 0)
	sellLbl.Position = UDim2.new(0.04, 0, 0.08, 0)
	sellLbl.BackgroundTransparency = 1
	sellLbl.Font = Enum.Font.FredokaOne
	sellLbl.Text = "Sell"
	sellLbl.TextColor3 = Color3.new(1, 1, 1)
	sellLbl.TextScaled = true
	sellLbl.ZIndex = 7
	sellLbl.Parent = sellBtn
	addTextStroke(sellLbl, 3.6, rgb(14, 16, 22))

	local sellScale = Instance.new("UIScale")
	sellScale.Scale = 1
	sellScale.Parent = sellBtn

	-- =========================================================================
	-- STATE & REFRESH LOGIC
	-- =========================================================================
	local selectedCount = 0
	local selectedTotalValue = 0

	local function updateGridCellSize()
		local availW = scrollFrame.AbsoluteSize.X
		if availW <= 0 then
			return
		end
		local usableW = availW - (GRID_PAD * 2 + 8) - (GRID_GAP * 3)
		local cellW = math.max(96, math.floor(usableW / 4))
		local cellH = math.floor(cellW * 1.16)
		gridLayout.CellSize = UDim2.fromOffset(cellW, cellH)
		local contentH = gridLayout.AbsoluteContentSize.Y + GRID_PAD * 2 + 12
		scrollFrame.CanvasSize = UDim2.fromOffset(0, contentH)
	end
	scrollFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateGridCellSize)
	gridLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		scrollFrame.CanvasSize = UDim2.fromOffset(0, gridLayout.AbsoluteContentSize.Y + GRID_PAD * 2 + 12)
	end)

	local function refreshTabsAndSortVisuals()
		-- Tabs
		local gobblersActive = activeTab == "Gobbler"
		if gobblersActive then
			gobblersTabGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 232, 76)),
				ColorSequenceKeypoint.new(1, rgb(242, 174, 24)),
			})
			gobblersTabLbl.TextColor3 = Color3.new(1, 1, 1)
			eggsTabGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(52, 118, 48)),
				ColorSequenceKeypoint.new(1, rgb(34, 82, 34)),
			})
			eggsTabLbl.TextColor3 = rgb(216, 238, 214)
		else
			eggsTabGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 232, 76)),
				ColorSequenceKeypoint.new(1, rgb(242, 174, 24)),
			})
			eggsTabLbl.TextColor3 = Color3.new(1, 1, 1)
			gobblersTabGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(52, 118, 48)),
				ColorSequenceKeypoint.new(1, rgb(34, 82, 34)),
			})
			gobblersTabLbl.TextColor3 = rgb(216, 238, 214)
		end

		-- Sort buttons
		local arrow = if sortDescending then "↓" else "↑"
		local activeGrad = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(124, 255, 76)),
			ColorSequenceKeypoint.new(1, rgb(42, 198, 52)),
		})
		local inactiveGrad = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(78, 84, 102)),
			ColorSequenceKeypoint.new(1, rgb(54, 58, 72)),
		})

		if sortField == "Weight" then
			weightGrad.Color = activeGrad
			weightLbl.Text = "Weight " .. arrow
			weightLbl.TextColor3 = Color3.new(1, 1, 1)

			valueGrad.Color = inactiveGrad
			valueLbl.Text = "Value ↓"
			valueLbl.TextColor3 = rgb(210, 216, 230)
		else
			valueGrad.Color = activeGrad
			valueLbl.Text = "Value " .. arrow
			valueLbl.TextColor3 = Color3.new(1, 1, 1)

			weightGrad.Color = inactiveGrad
			weightLbl.Text = "Weight ↓"
			weightLbl.TextColor3 = rgb(210, 216, 230)
		end
	end

	local function refreshSelectionSummary()
		selectedCount = 0
		selectedTotalValue = 0

		for _, entry in cardEntries do
			local isSel = selectedIds[entry.Item.Id] == true
			if isSel then
				selectedCount += 1
				selectedTotalValue += entry.SellPrice
				entry.BorderStroke.Color = rgb(86, 255, 112)
				entry.BorderStroke.Thickness = 4.5
				entry.Button.BackgroundColor3 = rgb(34, 48, 40)
				entry.CheckBadge.Visible = true
			else
				entry.BorderStroke.Color = rgb(12, 14, 20)
				entry.BorderStroke.Thickness = 4
				entry.Button.BackgroundColor3 = rgb(27, 30, 38) -- #1B1E26
				entry.CheckBadge.Visible = false
			end
		end

		totalAmountLbl.Text = "💵 " .. formatCash(selectedTotalValue)

		-- Select All / Deselect All button state
		local allSelected = #cardEntries > 0 and selectedCount == #cardEntries
		if allSelected then
			selectAllLbl.Text = "Deselect All"
			selectAllGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 152, 68)),
				ColorSequenceKeypoint.new(1, rgb(218, 92, 34)),
			})
		else
			selectAllLbl.Text = "✓ Select All"
			selectAllGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(92, 252, 108)),
				ColorSequenceKeypoint.new(1, rgb(34, 190, 56)),
			})
		end

		-- Sell button active / inactive styling
		if selectedCount > 0 then
			sellGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(126, 255, 76)),
				ColorSequenceKeypoint.new(1, rgb(42, 204, 52)),
			})
			sellLbl.TextColor3 = Color3.new(1, 1, 1)
			sellGloss.Visible = true
		else
			sellGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(84, 90, 106)),
				ColorSequenceKeypoint.new(1, rgb(58, 62, 74)),
			})
			sellLbl.TextColor3 = rgb(186, 192, 206)
			sellGloss.Visible = false
		end
	end

	local function rebuildGrid()
		-- Clear previous cards
		for _, entry in cardEntries do
			if entry.Button.Parent then
				entry.Button:Destroy()
			end
		end
		table.clear(cardEntries)

		local expectedKind = if activeTab == "Gobbler" then "Goober" else "Core"
		local filtered: { SellInventoryItem } = {}
		local validIdSet: { [string]: boolean } = {}

		for _, item in allItems do
			if item.ItemKind == expectedKind then
				table.insert(filtered, item)
				validIdSet[item.Id] = true
			end
		end

		-- Prune any selected IDs that are no longer in the visible list
		for id in selectedIds do
			if not validIdSet[id] then
				selectedIds[id] = nil
			end
		end

		-- Sort filtered list
		table.sort(filtered, function(a: SellInventoryItem, b: SellInventoryItem): boolean
			local va: number
			local vb: number
			if sortField == "Weight" then
				va = getItemWeightKg(a)
				vb = getItemWeightKg(b)
				if va == vb then
					va = getItemSellPrice(a)
					vb = getItemSellPrice(b)
				end
			else
				va = getItemSellPrice(a)
				vb = getItemSellPrice(b)
				if va == vb then
					va = getItemWeightKg(a)
					vb = getItemWeightKg(b)
				end
			end
			if va == vb then
				return a.Id < b.Id
			end
			if sortDescending then
				return va > vb
			end
			return va < vb
		end)

		emptyLabel.Visible = (#filtered == 0)
		if #filtered == 0 then
			emptyLabel.Text = if activeTab == "Gobbler" then "No Gobblers in inventory!" else "No Orbs in inventory!"
		end

		for idx, item in filtered do
			local weightKg = getItemWeightKg(item)
			local sellPrice = getItemSellPrice(item)

			local card = Instance.new("TextButton")
			card.Name = "Card_" .. item.Id
			card.LayoutOrder = idx
			card.BackgroundColor3 = rgb(27, 30, 38) -- #1B1E26
			card.BorderSizePixel = 0
			card.AutoButtonColor = false
			card.Text = ""
			card.ClipsDescendants = true
			card.ZIndex = 4
			card.Parent = scrollFrame
			addCorner(card, 14)
			local borderStroke = addBorderStroke(card, 4, rgb(12, 14, 20))

			-- Top-left weight label: e.g. "(12Kg)", "(9,840Kg)"
			local weightTag = Instance.new("TextLabel")
			weightTag.Name = "WeightTag"
			weightTag.Position = UDim2.fromOffset(8, 5)
			weightTag.Size = UDim2.new(0.72, 0, 0, 22)
			weightTag.BackgroundTransparency = 1
			weightTag.Font = Enum.Font.FredokaOne
			weightTag.Text = ZoneConfig.FormatWeightCompact(weightKg)
			weightTag.TextColor3 = Color3.new(1, 1, 1)
			weightTag.TextScaled = true
			weightTag.TextXAlignment = Enum.TextXAlignment.Left
			weightTag.ZIndex = 6
			weightTag.Parent = card
			addTextStroke(weightTag, 2.5, rgb(12, 14, 20))

			-- Top-right green checkmark badge (shown when selected)
			local checkBadge = Instance.new("Frame")
			checkBadge.Name = "CheckBadge"
			checkBadge.AnchorPoint = Vector2.new(1, 0)
			checkBadge.Position = UDim2.new(1, -6, 0, 6)
			checkBadge.Size = UDim2.fromOffset(26, 26)
			checkBadge.BackgroundColor3 = rgb(72, 242, 98)
			checkBadge.BorderSizePixel = 0
			checkBadge.Visible = false
			checkBadge.ZIndex = 7
			checkBadge.Parent = card
			addCorner(checkBadge, 999)
			addBorderStroke(checkBadge, 2.5, rgb(12, 14, 20))

			local checkLbl = Instance.new("TextLabel")
			checkLbl.Size = UDim2.fromScale(1, 1)
			checkLbl.BackgroundTransparency = 1
			checkLbl.Font = Enum.Font.FredokaOne
			checkLbl.Text = "✓"
			checkLbl.TextColor3 = Color3.new(1, 1, 1)
			checkLbl.TextScaled = true
			checkLbl.ZIndex = 8
			checkLbl.Parent = checkBadge
			addTextStroke(checkLbl, 2.2, rgb(12, 14, 20))

			-- Center 3D ViewportFrame
			local previewModel, centerOffset = buildItemViewport(card, item)

			-- Bottom info stack (Earnings/Rarity + Sell Price)
			local topStatLbl = Instance.new("TextLabel")
			topStatLbl.Name = "TopStat"
			topStatLbl.AnchorPoint = Vector2.new(0.5, 1)
			topStatLbl.Position = UDim2.new(0.5, 0, 0.85, 0)
			topStatLbl.Size = UDim2.new(0.92, 0, 0.14, 0)
			topStatLbl.BackgroundTransparency = 1
			topStatLbl.Font = Enum.Font.FredokaOne
			topStatLbl.TextScaled = true
			topStatLbl.ZIndex = 6
			topStatLbl.Parent = card
			addTextStroke(topStatLbl, 2.6, rgb(12, 14, 20))

			if item.ItemKind == "Goober" then
				local cps = item.CashPerSec
					or GooberConfig.CalculateCashPerSec(item.ZoneIndex, item.Rarity, weightKg, item.MeteorType)
				topStatLbl.Text = GooberConfig.FormatCashPerSec(cps)
				topStatLbl.TextColor3 = rgb(86, 255, 112)
			else
				topStatLbl.Text = item.Rarity
				topStatLbl.TextColor3 = MeteorConfig.GetRarityColor(item.Rarity)
			end

			local priceLbl = Instance.new("TextLabel")
			priceLbl.Name = "SellPrice"
			priceLbl.AnchorPoint = Vector2.new(0.5, 1)
			priceLbl.Position = UDim2.new(0.5, 0, 0.97, 0)
			priceLbl.Size = UDim2.new(0.92, 0, 0.14, 0)
			priceLbl.BackgroundTransparency = 1
			priceLbl.Font = Enum.Font.FredokaOne
			priceLbl.Text = "💵 " .. formatCash(sellPrice)
			priceLbl.TextColor3 = Color3.new(1, 1, 1)
			priceLbl.TextScaled = true
			priceLbl.ZIndex = 6
			priceLbl.Parent = card
			addTextStroke(priceLbl, 2.6, rgb(12, 14, 20))

			local cardScale = Instance.new("UIScale")
			cardScale.Scale = 1
			cardScale.Parent = card

			card.Activated:Connect(function()
				if selectedIds[item.Id] then
					selectedIds[item.Id] = nil
				else
					selectedIds[item.Id] = true
				end
				cardScale.Scale = 0.94
				TweenService:Create(cardScale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
				refreshSelectionSummary()
			end)

			table.insert(cardEntries, {
				Item = item,
				WeightKg = weightKg,
				SellPrice = sellPrice,
				Button = card,
				BorderStroke = borderStroke,
				CheckBadge = checkBadge,
				PreviewModel = previewModel,
				PreviewCenterOffset = centerOffset,
				IsGoober = item.ItemKind == "Goober",
			})
		end

		updateGridCellSize()
		refreshTabsAndSortVisuals()
		refreshSelectionSummary()
	end

	-- Button interactions
	gobblersTabBtn.Activated:Connect(function()
		if activeTab == "Gobbler" then
			return
		end
		UISounds.PlayTab()
		activeTab = "Gobbler"
		table.clear(selectedIds)
		rebuildGrid()
	end)

	eggsTabBtn.Activated:Connect(function()
		if activeTab == "Egg" then
			return
		end
		UISounds.PlayTab()
		activeTab = "Egg"
		table.clear(selectedIds)
		rebuildGrid()
	end)

	weightBtn.Activated:Connect(function()
		UISounds.PlayClick()
		if sortField == "Weight" then
			sortDescending = not sortDescending
		else
			sortField = "Weight"
			sortDescending = true
		end
		rebuildGrid()
	end)

	valueBtn.Activated:Connect(function()
		UISounds.PlayClick()
		if sortField == "Value" then
			sortDescending = not sortDescending
		else
			sortField = "Value"
			sortDescending = true
		end
		rebuildGrid()
	end)

	selectAllBtn.Activated:Connect(function()
		if #cardEntries == 0 then
			return
		end
		UISounds.PlayClick()
		local allSelected = selectedCount == #cardEntries
		table.clear(selectedIds)
		if not allSelected then
			for _, entry in cardEntries do
				selectedIds[entry.Item.Id] = true
			end
		end
		refreshSelectionSummary()
	end)

	sellBtn.MouseEnter:Connect(function()
		if selectedCount > 0 then
			UISounds.PlayHover()
			TweenService:Create(sellScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.04 }):Play()
		end
	end)
	sellBtn.MouseLeave:Connect(function()
		TweenService:Create(sellScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
	end)

	sellBtn.Activated:Connect(function()
		if selectedCount <= 0 then
			return
		end
		local idsToSell: { string } = {}
		for _, entry in cardEntries do
			if selectedIds[entry.Item.Id] then
				table.insert(idsToSell, entry.Item.Id)
			end
		end
		if #idsToSell == 0 then
			return
		end

		UISounds.PlayBuy()
		sellScale.Scale = 0.94
		TweenService:Create(sellScale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()

		table.clear(selectedIds)
		refreshSelectionSummary()
		sellItemsRemote:FireServer(idsToSell, activeTab)
	end)

	-- =========================================================================
	-- OPEN / CLOSE ANIMATIONS (Back scale-in / Quad scale-out)
	-- =========================================================================
	local isOpen = false
	local dismissedUntilExit = false
	local activeTween: Tween? = nil

	local function openShop()
		if isOpen then
			return
		end
		isOpen = true
		UISounds.PlayOpen()
		if activeTween then
			activeTween:Cancel()
		end
		rebuildGrid()
		window.Visible = true
		updateGridCellSize()
		windowScale.Scale = 0.25
		activeTween = TweenService:Create(
			windowScale,
			TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1.0 }
		)
		activeTween:Play()
	end

	local function closeShop(manualClose: boolean)
		if manualClose then
			dismissedUntilExit = true
		end
		if not isOpen then
			return
		end
		isOpen = false
		UISounds.PlayClose()
		if activeTween then
			activeTween:Cancel()
		end
		local t = TweenService:Create(
			windowScale,
			TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = 0.01 }
		)
		activeTween = t
		t.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and not isOpen then
				window.Visible = false
			end
		end)
		t:Play()
	end

	closeBtn.MouseEnter:Connect(function()
		UISounds.PlayHover()
		TweenService:Create(closeScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.08 }):Play()
	end)
	closeBtn.MouseLeave:Connect(function()
		TweenService:Create(closeScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
	end)
	closeBtn.Activated:Connect(function()
		closeShop(true)
	end)

	-- Sync live inventory updates
	inventoryUpdatedRemote.OnClientEvent:Connect(function(items: any)
		if type(items) ~= "table" then
			return
		end
		allItems = items :: { SellInventoryItem }
		if isOpen then
			rebuildGrid()
		end
	end)
	requestInventoryRemote:FireServer()

	-- =========================================================================
	-- 3D STALL ANIMATIONS & PROXIMITY PAD DETECTION
	-- =========================================================================
	local shopPad: BasePart? = nil
	local roofCashStack: Model? = nil
	local roofBasePivot: CFrame? = nil
	local npcModel: Model? = nil
	local npcBasePivot: CFrame? = nil

	local function resolveStallRefs()
		if shopPad and shopPad.Parent then
			return
		end
		local spawnZone = workspace:FindFirstChild("SpawnZone")
		local stall = spawnZone and spawnZone:FindFirstChild("SellShop")
		if not (stall and stall:IsA("Model")) then
			return
		end
		local pad = stall:FindFirstChild("SellShopPad")
		if pad and pad:IsA("BasePart") then
			shopPad = pad
		end
		local roof = stall:FindFirstChild("RoofCashStack")
		if roof and roof:IsA("Model") then
			roofCashStack = roof
			roofBasePivot = roof:GetPivot()
		end
		local npc = stall:FindFirstChild("SellerNPC")
		if npc and npc:IsA("Model") then
			npcModel = npc
			npcBasePivot = npc:GetPivot()
		end
	end

	local startTime = os.clock()
	RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startTime
		resolveStallRefs()

		-- 1. Subtle gentle sway on 3D preview models while Sell Shop is open
		if isOpen then
			for i, entry in cardEntries do
				local m = entry.PreviewModel
				if m and m.Parent then
					if entry.IsGoober then
						local sway = math.sin(elapsed * 1.8 + i * 0.6) * math.rad(14)
						m:PivotTo(
							CFrame.Angles(math.rad(-6), math.rad(18) + sway, 0)
								* CFrame.new(-entry.PreviewCenterOffset)
						)
					else
						local yaw = elapsed * 0.9 + i * 0.55
						m:PivotTo(
							CFrame.Angles(math.rad(-14), yaw, 0)
								* CFrame.new(-entry.PreviewCenterOffset)
						)
					end
				end
			end
		end

		-- 2. Animate spinning 3D cash & coin stack on roof + gentle seller NPC idle
		if roofCashStack and roofCashStack.Parent and roofBasePivot then
			local bobY = math.sin(elapsed * 2.1) * 0.42
			local spin = CFrame.Angles(0, elapsed * 1.15, 0)
			roofCashStack:PivotTo(CFrame.new(roofBasePivot.Position + Vector3.new(0, bobY, 0)) * spin)
		end
		if npcModel and npcModel.Parent and npcBasePivot then
			local idleBob = math.sin(elapsed * 2.3) * 0.14
			local idleSway = math.sin(elapsed * 1.15) * math.rad(3.5)
			npcModel:PivotTo(npcBasePivot * CFrame.new(0, idleBob, 0) * CFrame.Angles(0, idleSway, 0))
		end

		-- 3. Proximity X/Z check for SellShopPad
		local pad = shopPad
		if not (pad and pad.Parent) then
			return
		end
		local character = player.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart")
		if not (hrp and hrp:IsA("BasePart")) then
			return
		end

		-- Do not auto-open while carrying a meteor core
		local carrying = player:GetAttribute("CarriedRockId") ~= nil or player:GetAttribute("CarriedRockZone") ~= nil
		if carrying then
			if isOpen then
				closeShop(false)
			end
			return
		end

		local dx = hrp.Position.X - pad.Position.X
		local dz = hrp.Position.Z - pad.Position.Z
		local distXZ = math.sqrt(dx * dx + dz * dz)

		if distXZ <= OPEN_DIST then
			if not isOpen and not dismissedUntilExit then
				openShop()
			end
		elseif distXZ > CLOSE_DIST then
			dismissedUntilExit = false
			if isOpen then
				closeShop(false)
			end
		end
	end)

	refreshTabsAndSortVisuals()
	refreshSelectionSummary()
end

return SellShop
