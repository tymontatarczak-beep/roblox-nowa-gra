--!strict
-- Wide candy-style "Free Gift!" Group Reward UI with 3D pickaxe bouquet ViewportFrame,
-- 3 horizontal step tiles with animated red pointer arrows (zero emojis), and 2D confetti celebration.
-- Opens automatically when the player enters the GroupReward chest zone in SpawnZone.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GroupRewardConfig = require(Shared:WaitForChild("GroupRewardConfig"))
local PickaxeModel = require(Shared:WaitForChild("PickaxeModel"))
local UISounds = require(script.Parent:WaitForChild("UISounds"))

local GroupReward = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function addCorner(parent: Instance, px: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = parent
	return c
end

local function addStroke(parent: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function addTextStroke(parent: Instance, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = parent
	return s
end

local function addGradient(parent: Instance, topColor: Color3, bottomColor: Color3, rotation: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topColor),
		ColorSequenceKeypoint.new(1, bottomColor),
	})
	g.Rotation = rotation or 90
	g.Parent = parent
	return g
end

local function addTextConstraint(parent: Instance, minSize: number, maxSize: number): UITextSizeConstraint
	local c = Instance.new("UITextSizeConstraint")
	c.MinTextSize = minSize
	c.MaxTextSize = maxSize
	c.Parent = parent
	return c
end

-- Pure-UI diagonal semi-transparent candy stripes (matching PickaxeShop aesthetic)
local function addDiagonalStripes(parent: Instance, count: number, stripeWidthPx: number, spacingPx: number, transparency: number, zIndex: number)
	local holder = Instance.new("Frame")
	holder.Name = "StripeLayer"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.ClipsDescendants = true
	holder.ZIndex = zIndex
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
		strip.ZIndex = zIndex
		strip.Parent = holder
	end
end

-- Pure-UI vector-style Thumbs Up (or flipped Thumbs Down) icon
local function createThumbsIcon(parent: Instance, color: Color3, flipped: boolean, zIndex: number): Frame
	local icon = Instance.new("Frame")
	icon.Name = if flipped then "ThumbsDownIcon" else "ThumbsUpIcon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromOffset(26, 24)
	icon.BackgroundTransparency = 1
	icon.Rotation = if flipped then 180 else 0
	icon.ZIndex = zIndex
	icon.Parent = parent

	-- Wrist cuff (left)
	local cuff = Instance.new("Frame")
	cuff.Position = UDim2.fromOffset(1, 9)
	cuff.Size = UDim2.fromOffset(6, 13)
	cuff.BackgroundColor3 = color
	cuff.BorderSizePixel = 0
	cuff.ZIndex = zIndex
	cuff.Parent = icon
	addCorner(cuff, 2)

	-- Palm block (right)
	local palm = Instance.new("Frame")
	palm.Position = UDim2.fromOffset(9, 9)
	palm.Size = UDim2.fromOffset(15, 13)
	palm.BackgroundColor3 = color
	palm.BorderSizePixel = 0
	palm.ZIndex = zIndex
	palm.Parent = icon
	addCorner(palm, 4)

	-- Raised thumb
	local thumb = Instance.new("Frame")
	thumb.Position = UDim2.fromOffset(11, 2)
	thumb.Size = UDim2.fromOffset(6, 10)
	thumb.Rotation = 16
	thumb.BackgroundColor3 = color
	thumb.BorderSizePixel = 0
	thumb.ZIndex = zIndex
	thumb.Parent = icon
	addCorner(thumb, 3)

	return icon
end

-- Pure-UI chunky 5-point cartoon Star icon with dark outline
local function createStarIcon(parent: Instance, zIndex: number): Frame
	local star = Instance.new("Frame")
	star.Name = "StarIcon"
	star.AnchorPoint = Vector2.new(0.5, 0.5)
	star.Position = UDim2.fromScale(0.5, 0.38)
	star.Size = UDim2.fromOffset(38, 38)
	star.BackgroundTransparency = 1
	star.ZIndex = zIndex
	star.Parent = parent

	local outlineColor = rgb(146, 86, 8)
	local fillColor = rgb(255, 214, 42)
	local shineColor = rgb(255, 248, 168)

	-- 5 outline spikes
	for i = 0, 4 do
		local angle = i * 72
		local rad = math.rad(angle - 90)
		local spikeOut = Instance.new("Frame")
		spikeOut.AnchorPoint = Vector2.new(0.5, 0.5)
		spikeOut.Position = UDim2.new(0.5, math.cos(rad) * 7, 0.5, math.sin(rad) * 7)
		spikeOut.Size = UDim2.fromOffset(13, 21)
		spikeOut.Rotation = angle
		spikeOut.BackgroundColor3 = outlineColor
		spikeOut.BorderSizePixel = 0
		spikeOut.ZIndex = zIndex
		spikeOut.Parent = star
		addCorner(spikeOut, 5)
	end

	-- Center outline disc
	local centerOut = Instance.new("Frame")
	centerOut.AnchorPoint = Vector2.new(0.5, 0.5)
	centerOut.Position = UDim2.fromScale(0.5, 0.5)
	centerOut.Size = UDim2.fromOffset(22, 22)
	centerOut.BackgroundColor3 = outlineColor
	centerOut.BorderSizePixel = 0
	centerOut.ZIndex = zIndex
	centerOut.Parent = star
	addCorner(centerOut, 999)

	-- 5 bright gold fill spikes
	for i = 0, 4 do
		local angle = i * 72
		local rad = math.rad(angle - 90)
		local spike = Instance.new("Frame")
		spike.AnchorPoint = Vector2.new(0.5, 0.5)
		spike.Position = UDim2.new(0.5, math.cos(rad) * 6.5, 0.5, math.sin(rad) * 6.5)
		spike.Size = UDim2.fromOffset(9, 16)
		spike.Rotation = angle
		spike.BackgroundColor3 = fillColor
		spike.BorderSizePixel = 0
		spike.ZIndex = zIndex + 1
		spike.Parent = star
		addCorner(spike, 4)
	end

	-- Center gold disc + glossy highlight
	local centerFill = Instance.new("Frame")
	centerFill.AnchorPoint = Vector2.new(0.5, 0.5)
	centerFill.Position = UDim2.fromScale(0.5, 0.5)
	centerFill.Size = UDim2.fromOffset(17, 17)
	centerFill.BackgroundColor3 = fillColor
	centerFill.BorderSizePixel = 0
	centerFill.ZIndex = zIndex + 1
	centerFill.Parent = star
	addCorner(centerFill, 999)

	local shine = Instance.new("Frame")
	shine.AnchorPoint = Vector2.new(0.5, 0.5)
	shine.Position = UDim2.fromScale(0.42, 0.36)
	shine.Size = UDim2.fromOffset(6, 4)
	shine.Rotation = -25
	shine.BackgroundColor3 = shineColor
	shine.BorderSizePixel = 0
	shine.ZIndex = zIndex + 2
	shine.Parent = centerFill
	addCorner(shine, 999)

	return star
end

-- Pure-UI high-contrast red pointer arrow with thick black outline + pulsing nudge tween
local function createRedPointerArrow(parent: Instance, basePos: UDim2, angleDeg: number, zIndex: number): (Frame, Tween)
	local holder = Instance.new("Frame")
	holder.Name = "RedPointerArrow"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = basePos
	holder.Size = UDim2.fromOffset(48, 30)
	holder.Rotation = angleDeg
	holder.BackgroundTransparency = 1
	holder.ZIndex = zIndex
	holder.Parent = parent

	local outlineCol = rgb(16, 10, 14)
	local fillCol = rgb(255, 40, 52)
	local highlightCol = rgb(255, 198, 202)

	-- Black outline silhouette (slightly wider/taller behind red fill)
	local shaftOut = Instance.new("Frame")
	shaftOut.AnchorPoint = Vector2.new(0, 0.5)
	shaftOut.Position = UDim2.new(0, 1, 0.5, 0)
	shaftOut.Size = UDim2.fromOffset(29, 15)
	shaftOut.BackgroundColor3 = outlineCol
	shaftOut.BorderSizePixel = 0
	shaftOut.ZIndex = zIndex
	shaftOut.Parent = holder
	addCorner(shaftOut, 5)

	local wingTopOut = Instance.new("Frame")
	wingTopOut.AnchorPoint = Vector2.new(0.5, 0.5)
	wingTopOut.Position = UDim2.new(0, 32, 0.5, -5)
	wingTopOut.Size = UDim2.fromOffset(22, 13)
	wingTopOut.Rotation = 40
	wingTopOut.BackgroundColor3 = outlineCol
	wingTopOut.BorderSizePixel = 0
	wingTopOut.ZIndex = zIndex
	wingTopOut.Parent = holder
	addCorner(wingTopOut, 5)

	local wingBotOut = Instance.new("Frame")
	wingBotOut.AnchorPoint = Vector2.new(0.5, 0.5)
	wingBotOut.Position = UDim2.new(0, 32, 0.5, 5)
	wingBotOut.Size = UDim2.fromOffset(22, 13)
	wingBotOut.Rotation = -40
	wingBotOut.BackgroundColor3 = outlineCol
	wingBotOut.BorderSizePixel = 0
	wingBotOut.ZIndex = zIndex
	wingBotOut.Parent = holder
	addCorner(wingBotOut, 5)

	-- Bright red fill
	local shaftFill = Instance.new("Frame")
	shaftFill.AnchorPoint = Vector2.new(0, 0.5)
	shaftFill.Position = UDim2.new(0, 4, 0.5, 0)
	shaftFill.Size = UDim2.fromOffset(25, 9)
	shaftFill.BackgroundColor3 = fillCol
	shaftFill.BorderSizePixel = 0
	shaftFill.ZIndex = zIndex + 1
	shaftFill.Parent = holder
	addCorner(shaftFill, 3)

	local wingTopFill = Instance.new("Frame")
	wingTopFill.AnchorPoint = Vector2.new(0.5, 0.5)
	wingTopFill.Position = UDim2.new(0, 31, 0.5, -4)
	wingTopFill.Size = UDim2.fromOffset(17, 7)
	wingTopFill.Rotation = 40
	wingTopFill.BackgroundColor3 = fillCol
	wingTopFill.BorderSizePixel = 0
	wingTopFill.ZIndex = zIndex + 1
	wingTopFill.Parent = holder
	addCorner(wingTopFill, 3)

	local wingBotFill = Instance.new("Frame")
	wingBotFill.AnchorPoint = Vector2.new(0.5, 0.5)
	wingBotFill.Position = UDim2.new(0, 31, 0.5, 4)
	wingBotFill.Size = UDim2.fromOffset(17, 7)
	wingBotFill.Rotation = -40
	wingBotFill.BackgroundColor3 = fillCol
	wingBotFill.BorderSizePixel = 0
	wingBotFill.ZIndex = zIndex + 1
	wingBotFill.Parent = holder
	addCorner(wingBotFill, 3)

	local tipCap = Instance.new("Frame")
	tipCap.AnchorPoint = Vector2.new(0.5, 0.5)
	tipCap.Position = UDim2.new(0, 35, 0.5, 0)
	tipCap.Size = UDim2.fromOffset(8, 8)
	tipCap.Rotation = 45
	tipCap.BackgroundColor3 = fillCol
	tipCap.BorderSizePixel = 0
	tipCap.ZIndex = zIndex + 1
	tipCap.Parent = holder

	-- Gloss highlight along top edge of arrow shaft
	local gloss = Instance.new("Frame")
	gloss.AnchorPoint = Vector2.new(0, 0.5)
	gloss.Position = UDim2.new(0, 6, 0.5, -2)
	gloss.Size = UDim2.fromOffset(18, 2)
	gloss.BackgroundColor3 = highlightCol
	gloss.BackgroundTransparency = 0.25
	gloss.BorderSizePixel = 0
	gloss.ZIndex = zIndex + 2
	gloss.Parent = holder
	addCorner(gloss, 2)

	-- Gentle repeating nudge along pointing vector
	local rad = math.rad(angleDeg)
	local nudgePx = 6
	local targetPos = UDim2.new(
		basePos.X.Scale,
		basePos.X.Offset + math.round(math.cos(rad) * nudgePx),
		basePos.Y.Scale,
		basePos.Y.Offset + math.round(math.sin(rad) * nudgePx)
	)
	local tween = TweenService:Create(
		holder,
		TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Position = targetPos }
	)
	tween:Play()

	return holder, tween
end

-- Builds a heroic 3-pickaxe 3D bouquet (CandyPickaxe center + SolarPickaxe & AquaPickaxe flanked) + neon sparkles
local function createRewardBouquetModel(): (Model, Vector3)
	local bouquet = Instance.new("Model")
	bouquet.Name = "FreeGiftPickaxeBouquet"

	local specs = {
		{ id = "CandyPickaxe", scale = 1.06, cf = CFrame.new(0, 0.14, 0.25) * CFrame.Angles(math.rad(-8), 0, 0) * CFrame.Angles(0, math.rad(90), 0) },
		{ id = "SolarPickaxe", scale = 0.88, cf = CFrame.new(-1.18, -0.10, -0.30) * CFrame.Angles(0, 0, math.rad(26)) * CFrame.Angles(0, math.rad(90), 0) },
		{ id = "AquaPickaxe", scale = 0.88, cf = CFrame.new(1.18, -0.10, -0.30) * CFrame.Angles(0, 0, math.rad(-26)) * CFrame.Angles(0, math.rad(90), 0) },
	}

	local anchorPart: BasePart? = nil

	for _, spec in specs do
		local subModel = PickaxeModel.CreatePreviewModel(spec.id, spec.scale, false)
		subModel:PivotTo(spec.cf)
		for _, desc in subModel:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
				desc.Parent = bouquet
				if not anchorPart and spec.id == "CandyPickaxe" and desc.Name == "Handle" then
					anchorPart = desc
				end
			end
		end
		subModel:Destroy()
	end

	-- Floating neon candy sparkles around the bouquet
	local sparkleSpecs = {
		{ pos = Vector3.new(-1.65, 1.35, 0.35), sz = 0.22, col = rgb(255, 224, 64) },
		{ pos = Vector3.new(1.68, 1.28, 0.28), sz = 0.24, col = rgb(0, 245, 255) },
		{ pos = Vector3.new(-1.50, -1.05, 0.45), sz = 0.18, col = rgb(255, 108, 206) },
		{ pos = Vector3.new(1.52, -0.95, 0.40), sz = 0.20, col = rgb(255, 232, 88) },
		{ pos = Vector3.new(0.15, 2.02, 0.20), sz = 0.22, col = rgb(255, 255, 255) },
	}
	for idx, sp in sparkleSpecs do
		local p = Instance.new("Part")
		p.Name = "BouquetSparkle_" .. tostring(idx)
		p.Size = Vector3.new(sp.sz, sp.sz, sp.sz)
		p.CFrame = CFrame.new(sp.pos) * CFrame.Angles(math.rad(45), math.rad(45), 0)
		p.Color = sp.col
		p.Material = Enum.Material.Neon
		p.Anchored = true
		p.CanCollide = false
		p.CastShadow = false
		p.Parent = bouquet
	end

	if anchorPart then
		bouquet.PrimaryPart = anchorPart
	end

	local bbCf = bouquet:GetBoundingBox()
	local centerOffset = bouquet:GetPivot():ToObjectSpace(bbCf).Position
	return bouquet, centerOffset
end

local CONFETTI_COLORS = {
	rgb(255, 72, 102), -- candy red-pink
	rgb(255, 214, 48), -- sunny gold
	rgb(74, 240, 118), -- bright lime
	rgb(68, 206, 255), -- sky cyan
	rgb(206, 104, 255), -- candy purple
	rgb(255, 146, 54), -- tangerine
	rgb(255, 255, 255), -- sparkle white
}

type ConfettiPiece = {
	frame: Frame,
	x: number,
	y: number,
	vx: number,
	vy: number,
	rot: number,
	vrot: number,
	life: number,
	maxLife: number,
}

function GroupReward.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
	local claimRemote = remotesFolder:WaitForChild("ClaimGroupReward") :: RemoteEvent
	local resultRemote = remotesFolder:WaitForChild("GroupRewardResult") :: RemoteEvent

	local existing = playerGui:FindFirstChild("GroupRewardGui")
	if existing then
		existing:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "GroupRewardGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = 35
	screenGui.Parent = playerGui

	-- Confetti overlay layer (full-screen, non-blocking)
	local confettiLayer = Instance.new("Frame")
	confettiLayer.Name = "ConfettiLayer"
	confettiLayer.Size = UDim2.fromScale(1, 1)
	confettiLayer.BackgroundTransparency = 1
	confettiLayer.BorderSizePixel = 0
	confettiLayer.ZIndex = 60
	confettiLayer.Parent = screenGui

	-- Dimmed backdrop (click outside to close)
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = rgb(10, 12, 26)
	backdrop.BackgroundTransparency = 0.44
	backdrop.BorderSizePixel = 0
	backdrop.Text = ""
	backdrop.AutoButtonColor = false
	backdrop.Visible = false
	backdrop.ZIndex = 1
	backdrop.Parent = screenGui

	-- =========================================================================
	-- MAIN WIDE CANDY WINDOW CONTAINER (AspectRatio ~1.46)
	-- =========================================================================
	local cardHolder = Instance.new("Frame")
	cardHolder.Name = "CardHolder"
	cardHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	cardHolder.Position = UDim2.fromScale(0.5, 0.5)
	cardHolder.Size = UDim2.fromScale(0.56, 0.64)
	cardHolder.BackgroundTransparency = 1
	cardHolder.Visible = false
	cardHolder.ZIndex = 5
	cardHolder.Parent = screenGui

	local aspectConstraint = Instance.new("UIAspectRatioConstraint")
	aspectConstraint.AspectRatio = 1.46
	aspectConstraint.AspectType = Enum.AspectType.FitWithinMaxSize
	aspectConstraint.DominantAxis = Enum.DominantAxis.Width
	aspectConstraint.Parent = cardHolder

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(520, 356)
	sizeConstraint.MaxSize = Vector2.new(900, 616)
	sizeConstraint.Parent = cardHolder

	local cardScale = Instance.new("UIScale")
	cardScale.Scale = 1
	cardScale.Parent = cardHolder

	-- Outer chunky 3D shadow behind window
	local cardShadow = Instance.new("Frame")
	cardShadow.Name = "CardShadow"
	cardShadow.AnchorPoint = Vector2.new(0.5, 0.5)
	cardShadow.Position = UDim2.new(0.5, 0, 0.5, 10)
	cardShadow.Size = UDim2.new(1, 10, 1, 10)
	cardShadow.BackgroundColor3 = rgb(12, 16, 36)
	cardShadow.BackgroundTransparency = 0.35
	cardShadow.BorderSizePixel = 0
	cardShadow.ZIndex = 5
	cardShadow.Parent = cardHolder
	addCorner(cardShadow, 26)

	-- Main candy window body
	local card = Instance.new("Frame")
	card.Name = "Card"
	card.Size = UDim2.fromScale(1, 1)
	card.BackgroundColor3 = Color3.new(1, 1, 1)
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.ZIndex = 6
	card.Parent = cardHolder
	addCorner(card, 24)
	addStroke(card, rgb(18, 22, 42), 5.5)
	addGradient(card, rgb(246, 251, 255), rgb(208, 232, 255), 90)
	addDiagonalStripes(card, 18, 28, 72, 0.88, 6)

	-- Soft inner pastel highlight rim
	local innerRim = Instance.new("Frame")
	innerRim.Name = "InnerRim"
	innerRim.AnchorPoint = Vector2.new(0.5, 0.5)
	innerRim.Position = UDim2.fromScale(0.5, 0.5)
	innerRim.Size = UDim2.new(1, -6, 1, -6)
	innerRim.BackgroundTransparency = 1
	innerRim.ZIndex = 20
	innerRim.Parent = card
	addCorner(innerRim, 20)
	addStroke(innerRim, Color3.new(1, 1, 1), 2, 0.55)

	-- =========================================================================
	-- TOP HEADER BAR: Glossy Candy Blue-Turquoise + "Free Gift!" + Red X
	-- =========================================================================
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0.165, 0)
	header.Position = UDim2.fromScale(0, 0)
	header.BackgroundColor3 = Color3.new(1, 1, 1)
	header.BorderSizePixel = 0
	header.ClipsDescendants = true
	header.ZIndex = 8
	header.Parent = card

	local headerGrad = Instance.new("UIGradient")
	headerGrad.Rotation = 0
	headerGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(32, 212, 255)),
		ColorSequenceKeypoint.new(0.52, rgb(42, 154, 255)),
		ColorSequenceKeypoint.new(1, rgb(118, 92, 255)),
	})
	headerGrad.Parent = header

	addDiagonalStripes(header, 22, 22, 52, 0.84, 8)

	local headerGloss = Instance.new("Frame")
	headerGloss.Name = "HeaderGloss"
	headerGloss.Size = UDim2.new(1, 0, 0.44, 0)
	headerGloss.Position = UDim2.fromScale(0, 0)
	headerGloss.BackgroundColor3 = Color3.new(1, 1, 1)
	headerGloss.BackgroundTransparency = 0.80
	headerGloss.BorderSizePixel = 0
	headerGloss.ZIndex = 9
	headerGloss.Parent = header

	local headerDivider = Instance.new("Frame")
	headerDivider.Name = "HeaderDivider"
	headerDivider.AnchorPoint = Vector2.new(0, 1)
	headerDivider.Position = UDim2.fromScale(0, 1)
	headerDivider.Size = UDim2.new(1, 0, 0, 5)
	headerDivider.BackgroundColor3 = rgb(18, 22, 42)
	headerDivider.BorderSizePixel = 0
	headerDivider.ZIndex = 11
	headerDivider.Parent = header

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.AnchorPoint = Vector2.new(0, 0.5)
	titleLabel.Position = UDim2.new(0, 24, 0.48, 0)
	titleLabel.Size = UDim2.new(0.76, 0, 0.74, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.Text = "Free Gift!"
	titleLabel.TextColor3 = Color3.new(1, 1, 1)
	titleLabel.TextScaled = true
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.ZIndex = 12
	titleLabel.Parent = header
	addTextStroke(titleLabel, rgb(16, 26, 56), 4.2)
	addTextConstraint(titleLabel, 22, 44)

	-- Chunky red close button X
	local closeBtnHolder = Instance.new("Frame")
	closeBtnHolder.Name = "CloseBtnHolder"
	closeBtnHolder.AnchorPoint = Vector2.new(1, 0.5)
	closeBtnHolder.Position = UDim2.new(1, -14, 0.47, 0)
	closeBtnHolder.Size = UDim2.fromScale(0.11, 0.74)
	closeBtnHolder.BackgroundColor3 = rgb(154, 18, 30)
	closeBtnHolder.BorderSizePixel = 0
	closeBtnHolder.ZIndex = 12
	closeBtnHolder.Parent = header
	addCorner(closeBtnHolder, 13)

	local closeAspect = Instance.new("UIAspectRatioConstraint")
	closeAspect.AspectRatio = 1
	closeAspect.Parent = closeBtnHolder

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.new(1, 0, 1, -5)
	closeBtn.Position = UDim2.fromOffset(0, 0)
	closeBtn.BackgroundColor3 = rgb(246, 54, 68)
	closeBtn.BorderSizePixel = 0
	closeBtn.Font = Enum.Font.FredokaOne
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.TextScaled = true
	closeBtn.AutoButtonColor = false
	closeBtn.ZIndex = 13
	closeBtn.Parent = closeBtnHolder
	addCorner(closeBtn, 13)
	addStroke(closeBtn, rgb(24, 12, 18), 3.5)
	addGradient(closeBtn, rgb(255, 92, 102), rgb(222, 32, 48), 90)
	addTextStroke(closeBtn, rgb(92, 10, 18), 3)
	addTextConstraint(closeBtn, 16, 30)

	-- =========================================================================
	-- BODY CONTAINER (Hero Left/Right + 3 Horizontal Tiles + Feedback + CLAIM!)
	-- =========================================================================
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromScale(0, 0.165)
	body.Size = UDim2.fromScale(1, 0.835)
	body.BackgroundTransparency = 1
	body.ZIndex = 8
	body.Parent = card

	local bodyPad = Instance.new("UIPadding")
	bodyPad.PaddingTop = UDim.new(0, 10)
	bodyPad.PaddingBottom = UDim.new(0, 14)
	bodyPad.PaddingLeft = UDim.new(0, 20)
	bodyPad.PaddingRight = UDim.new(0, 20)
	bodyPad.Parent = body

	-- =========================================================================
	-- UPPER HERO SECTION (Left: 3D Pickaxe Bouquet ViewportFrame, Right: Text)
	-- =========================================================================
	local heroRow = Instance.new("Frame")
	heroRow.Name = "HeroRow"
	heroRow.Position = UDim2.fromScale(0, 0)
	heroRow.Size = UDim2.fromScale(1, 0.37)
	heroRow.BackgroundTransparency = 1
	heroRow.ZIndex = 8
	heroRow.Parent = body

	-- Left Column: Golden Sunburst + 3D Spinning Bouquet ViewportFrame
	local previewCol = Instance.new("Frame")
	previewCol.Name = "PreviewCol"
	previewCol.Position = UDim2.fromScale(0, 0)
	previewCol.Size = UDim2.fromScale(0.36, 1)
	previewCol.BackgroundTransparency = 1
	previewCol.ZIndex = 8
	previewCol.Parent = heroRow

	local sunburstBadge = Instance.new("Frame")
	sunburstBadge.Name = "SunburstBadge"
	sunburstBadge.AnchorPoint = Vector2.new(0.5, 0.5)
	sunburstBadge.Position = UDim2.fromScale(0.5, 0.5)
	sunburstBadge.Size = UDim2.fromScale(0.96, 0.96)
	sunburstBadge.BackgroundColor3 = rgb(255, 228, 108)
	sunburstBadge.BorderSizePixel = 0
	sunburstBadge.ClipsDescendants = true
	sunburstBadge.ZIndex = 8
	sunburstBadge.Parent = previewCol
	addCorner(sunburstBadge, 999)
	addStroke(sunburstBadge, rgb(238, 152, 18), 4)
	addGradient(sunburstBadge, rgb(255, 248, 168), rgb(255, 186, 46), 90)

	local sunburstAspect = Instance.new("UIAspectRatioConstraint")
	sunburstAspect.AspectRatio = 1
	sunburstAspect.Parent = sunburstBadge

	-- Rotating golden light rays inside the circular glow stage
	local raysSpinner = Instance.new("Frame")
	raysSpinner.Name = "RaysSpinner"
	raysSpinner.AnchorPoint = Vector2.new(0.5, 0.5)
	raysSpinner.Position = UDim2.fromScale(0.5, 0.5)
	raysSpinner.Size = UDim2.fromScale(1.4, 1.4)
	raysSpinner.BackgroundTransparency = 1
	raysSpinner.ZIndex = 9
	raysSpinner.Parent = sunburstBadge

	for i = 0, 5 do
		local ray = Instance.new("Frame")
		ray.Name = "Ray_" .. tostring(i + 1)
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.fromScale(0.14, 1.2)
		ray.Rotation = i * 30
		ray.BackgroundColor3 = Color3.new(1, 1, 1)
		ray.BackgroundTransparency = 0.68
		ray.BorderSizePixel = 0
		ray.ZIndex = 9
		ray.Parent = raysSpinner
	end

	-- 3D ViewportFrame showcasing Candy Pickaxe + Solar & Aqua Pickaxe bouquet
	local rewardViewport = Instance.new("ViewportFrame")
	rewardViewport.Name = "RewardViewport"
	rewardViewport.AnchorPoint = Vector2.new(0.5, 0.5)
	rewardViewport.Position = UDim2.fromScale(0.5, 0.5)
	rewardViewport.Size = UDim2.fromScale(1.16, 1.16)
	rewardViewport.BackgroundTransparency = 1
	rewardViewport.BorderSizePixel = 0
	rewardViewport.Ambient = rgb(246, 244, 255)
	rewardViewport.LightColor = rgb(255, 252, 238)
	rewardViewport.LightDirection = Vector3.new(-0.7, -1.0, -0.8)
	rewardViewport.ZIndex = 11
	rewardViewport.Parent = previewCol

	local vpCamera = Instance.new("Camera")
	vpCamera.FieldOfView = 35
	vpCamera.CFrame = CFrame.lookAt(Vector3.new(0, 0.25, 6.8), Vector3.new(0, 0.1, 0))
	vpCamera.Parent = rewardViewport
	rewardViewport.CurrentCamera = vpCamera

	local bouquetModel, bouquetCenterOffset = createRewardBouquetModel()
	bouquetModel.Parent = rewardViewport
	bouquetModel:PivotTo(CFrame.new(-bouquetCenterOffset))

	-- Right Column: "~ LIMITED TIME! ~" + Huge "+1,000 STRENGTH!"
	local heroTextCol = Instance.new("Frame")
	heroTextCol.Name = "HeroTextCol"
	heroTextCol.Position = UDim2.fromScale(0.38, 0)
	heroTextCol.Size = UDim2.fromScale(0.62, 1)
	heroTextCol.BackgroundTransparency = 1
	heroTextCol.ZIndex = 9
	heroTextCol.Parent = heroRow

	local limitedLabel = Instance.new("TextLabel")
	limitedLabel.Name = "LimitedTimeLabel"
	limitedLabel.AnchorPoint = Vector2.new(0.5, 0)
	limitedLabel.Position = UDim2.fromScale(0.5, 0.08)
	limitedLabel.Size = UDim2.fromScale(0.96, 0.28)
	limitedLabel.BackgroundTransparency = 1
	limitedLabel.Font = Enum.Font.FredokaOne
	limitedLabel.Text = "~ LIMITED TIME! ~"
	limitedLabel.TextColor3 = Color3.new(1, 1, 1)
	limitedLabel.TextScaled = true
	limitedLabel.ZIndex = 10
	limitedLabel.Parent = heroTextCol
	addTextStroke(limitedLabel, rgb(22, 10, 14), 3.6)
	addGradient(limitedLabel, rgb(255, 148, 128), rgb(255, 56, 86), 90)
	addTextConstraint(limitedLabel, 16, 30)

	local rewardAmountLabel = Instance.new("TextLabel")
	rewardAmountLabel.Name = "RewardAmountLabel"
	rewardAmountLabel.AnchorPoint = Vector2.new(0.5, 0)
	rewardAmountLabel.Position = UDim2.fromScale(0.5, 0.36)
	rewardAmountLabel.Size = UDim2.fromScale(0.98, 0.56)
	rewardAmountLabel.BackgroundTransparency = 1
	rewardAmountLabel.Font = Enum.Font.FredokaOne
	rewardAmountLabel.Text = "+1,000 STRENGTH!"
	rewardAmountLabel.TextColor3 = Color3.new(1, 1, 1)
	rewardAmountLabel.TextScaled = true
	rewardAmountLabel.ZIndex = 10
	rewardAmountLabel.Parent = heroTextCol
	addTextStroke(rewardAmountLabel, rgb(26, 14, 6), 4.6)
	addTextConstraint(rewardAmountLabel, 24, 58)

	local rewardGrad = Instance.new("UIGradient")
	rewardGrad.Rotation = 90
	rewardGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(255, 252, 144)),
		ColorSequenceKeypoint.new(0.52, rgb(255, 198, 36)),
		ColorSequenceKeypoint.new(1, rgb(255, 126, 18)),
	})
	rewardGrad.Parent = rewardAmountLabel

	-- =========================================================================
	-- LOWER SECTION: 3 EQUAL HORIZONTAL STEP TILES WITH RED POINTER ARROWS
	-- =========================================================================
	local stepsRow = Instance.new("Frame")
	stepsRow.Name = "StepsRow"
	stepsRow.Position = UDim2.fromScale(0, 0.395)
	stepsRow.Size = UDim2.fromScale(1, 0.375)
	stepsRow.BackgroundTransparency = 1
	stepsRow.ZIndex = 8
	stepsRow.Parent = body

	local stepsLayout = Instance.new("UIListLayout")
	stepsLayout.FillDirection = Enum.FillDirection.Horizontal
	stepsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	stepsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	stepsLayout.Padding = UDim.new(0.02, 0)
	stepsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	stepsLayout.Parent = stepsRow

	local function createStepCard(order: number, title: string, bannerTop: Color3, bannerBot: Color3, bgTop: Color3, bgBot: Color3, borderCol: Color3): (Frame, Frame)
		local tile = Instance.new("Frame")
		tile.Name = "StepTile_" .. tostring(order)
		tile.LayoutOrder = order
		tile.Size = UDim2.fromScale(0.32, 1)
		tile.BackgroundColor3 = Color3.new(1, 1, 1)
		tile.BorderSizePixel = 0
		tile.ClipsDescendants = true
		tile.ZIndex = 9
		tile.Parent = stepsRow
		addCorner(tile, 16)
		addStroke(tile, rgb(20, 28, 52), 3.6)
		addGradient(tile, bgTop, bgBot, 90)

		-- Colored top title bar inside tile
		local topBar = Instance.new("Frame")
		topBar.Name = "TileHeader"
		topBar.Size = UDim2.fromScale(1, 0.30)
		topBar.Position = UDim2.fromScale(0, 0)
		topBar.BackgroundColor3 = Color3.new(1, 1, 1)
		topBar.BorderSizePixel = 0
		topBar.ZIndex = 10
		topBar.Parent = tile
		addGradient(topBar, bannerTop, bannerBot, 90)

		local topDivider = Instance.new("Frame")
		topDivider.AnchorPoint = Vector2.new(0, 1)
		topDivider.Position = UDim2.fromScale(0, 1)
		topDivider.Size = UDim2.new(1, 0, 0, 3)
		topDivider.BackgroundColor3 = borderCol
		topDivider.BorderSizePixel = 0
		topDivider.ZIndex = 11
		topDivider.Parent = topBar

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Name = "StepTitle"
		titleLbl.AnchorPoint = Vector2.new(0.5, 0.5)
		titleLbl.Position = UDim2.fromScale(0.5, 0.46)
		titleLbl.Size = UDim2.fromScale(0.92, 0.78)
		titleLbl.BackgroundTransparency = 1
		titleLbl.Font = Enum.Font.FredokaOne
		titleLbl.Text = title
		titleLbl.TextColor3 = Color3.new(1, 1, 1)
		titleLbl.TextScaled = true
		titleLbl.ZIndex = 12
		titleLbl.Parent = topBar
		addTextStroke(titleLbl, rgb(18, 22, 38), 2.8)
		addTextConstraint(titleLbl, 12, 22)

		-- Content stage below title bar
		local stage = Instance.new("Frame")
		stage.Name = "MockupStage"
		stage.Position = UDim2.fromScale(0, 0.30)
		stage.Size = UDim2.fromScale(1, 0.70)
		stage.BackgroundTransparency = 1
		stage.ZIndex = 10
		stage.Parent = tile

		return tile, stage
	end

	-- -------------------------------------------------------------------------
	-- TILE 1: "1. Like the game!" — Roblox rating bar + Thumbs Up + Red Arrow
	-- -------------------------------------------------------------------------
	local _, stage1 = createStepCard(
		1,
		"1. Like the game!",
		rgb(66, 206, 255),
		rgb(36, 148, 242),
		rgb(242, 250, 255),
		rgb(214, 236, 255),
		rgb(24, 92, 168)
	)

	local likeCard = Instance.new("Frame")
	likeCard.Name = "RobloxLikeMockup"
	likeCard.AnchorPoint = Vector2.new(0.5, 0.5)
	likeCard.Position = UDim2.fromScale(0.46, 0.50)
	likeCard.Size = UDim2.fromScale(0.80, 0.68)
	likeCard.BackgroundColor3 = rgb(32, 36, 46)
	likeCard.BorderSizePixel = 0
	likeCard.ZIndex = 11
	likeCard.Parent = stage1
	addCorner(likeCard, 12)
	addStroke(likeCard, rgb(18, 20, 28), 2.8)

	-- Highlighted green Thumbs Up pill
	local likeBtnMock = Instance.new("Frame")
	likeBtnMock.Name = "LikeButtonMock"
	likeBtnMock.AnchorPoint = Vector2.new(0.5, 0.5)
	likeBtnMock.Position = UDim2.fromScale(0.30, 0.42)
	likeBtnMock.Size = UDim2.fromScale(0.42, 0.58)
	likeBtnMock.BackgroundColor3 = rgb(36, 198, 92)
	likeBtnMock.BorderSizePixel = 0
	likeBtnMock.ZIndex = 12
	likeBtnMock.Parent = likeCard
	addCorner(likeBtnMock, 9)
	addStroke(likeBtnMock, rgb(14, 118, 48), 2.2)
	addGradient(likeBtnMock, rgb(66, 228, 116), rgb(28, 174, 76), 90)
	createThumbsIcon(likeBtnMock, Color3.new(1, 1, 1), false, 13)

	-- Muted grey Thumbs Down pill
	local dislikeBtnMock = Instance.new("Frame")
	dislikeBtnMock.Name = "DislikeButtonMock"
	dislikeBtnMock.AnchorPoint = Vector2.new(0.5, 0.5)
	dislikeBtnMock.Position = UDim2.fromScale(0.74, 0.42)
	dislikeBtnMock.Size = UDim2.fromScale(0.34, 0.52)
	dislikeBtnMock.BackgroundColor3 = rgb(52, 56, 68)
	dislikeBtnMock.BorderSizePixel = 0
	dislikeBtnMock.ZIndex = 12
	dislikeBtnMock.Parent = likeCard
	addCorner(dislikeBtnMock, 8)
	createThumbsIcon(dislikeBtnMock, rgb(134, 140, 156), true, 13)

	-- Roblox green vote ratio bar underneath
	local ratioTrack = Instance.new("Frame")
	ratioTrack.AnchorPoint = Vector2.new(0.5, 1)
	ratioTrack.Position = UDim2.fromScale(0.5, 0.88)
	ratioTrack.Size = UDim2.fromScale(0.84, 0.13)
	ratioTrack.BackgroundColor3 = rgb(72, 76, 88)
	ratioTrack.BorderSizePixel = 0
	ratioTrack.ZIndex = 12
	ratioTrack.Parent = likeCard
	addCorner(ratioTrack, 999)

	local ratioFill = Instance.new("Frame")
	ratioFill.Size = UDim2.fromScale(0.86, 1)
	ratioFill.BackgroundColor3 = rgb(48, 222, 108)
	ratioFill.BorderSizePixel = 0
	ratioFill.ZIndex = 13
	ratioFill.Parent = ratioTrack
	addCorner(ratioFill, 999)

	-- Vivid Red Arrow pointing right-up/left-up directly at the Like button
	createRedPointerArrow(stage1, UDim2.fromScale(0.68, 0.66), -148, 16)

	-- -------------------------------------------------------------------------
	-- TILE 2: "2. Add to Favorites!" — Roblox Star Favorite button + Red Arrow
	-- -------------------------------------------------------------------------
	local _, stage2 = createStepCard(
		2,
		"2. Add to Favorites!",
		rgb(255, 206, 54),
		rgb(242, 148, 22),
		rgb(255, 250, 232),
		rgb(255, 236, 186),
		rgb(174, 96, 10)
	)

	local favCard = Instance.new("Frame")
	favCard.Name = "RobloxFavoriteMockup"
	favCard.AnchorPoint = Vector2.new(0.5, 0.5)
	favCard.Position = UDim2.fromScale(0.46, 0.50)
	favCard.Size = UDim2.fromScale(0.76, 0.72)
	favCard.BackgroundColor3 = rgb(32, 36, 46)
	favCard.BorderSizePixel = 0
	favCard.ZIndex = 11
	favCard.Parent = stage2
	addCorner(favCard, 12)
	addStroke(favCard, rgb(18, 20, 28), 2.8)

	-- Soft golden glow behind the star
	local starGlow = Instance.new("Frame")
	starGlow.AnchorPoint = Vector2.new(0.5, 0.5)
	starGlow.Position = UDim2.fromScale(0.5, 0.38)
	starGlow.Size = UDim2.fromOffset(44, 44)
	starGlow.BackgroundColor3 = rgb(255, 214, 62)
	starGlow.BackgroundTransparency = 0.72
	starGlow.BorderSizePixel = 0
	starGlow.ZIndex = 11
	starGlow.Parent = favCard
	addCorner(starGlow, 999)

	createStarIcon(favCard, 12)

	local favText = Instance.new("TextLabel")
	favText.AnchorPoint = Vector2.new(0.5, 1)
	favText.Position = UDim2.fromScale(0.5, 0.92)
	favText.Size = UDim2.fromScale(0.88, 0.28)
	favText.BackgroundTransparency = 1
	favText.Font = Enum.Font.GothamBold
	favText.Text = "Favorite"
	favText.TextColor3 = Color3.new(1, 1, 1)
	favText.TextScaled = true
	favText.ZIndex = 12
	favText.Parent = favCard
	addTextConstraint(favText, 11, 16)

	-- Vivid Red Arrow pointing straight at the golden Star
	createRedPointerArrow(stage2, UDim2.fromScale(0.76, 0.56), -155, 16)

	-- -------------------------------------------------------------------------
	-- TILE 3: "3. Join the Group!" — Roblox Blue "Join Community" + Red Arrow
	-- -------------------------------------------------------------------------
	local _, stage3 = createStepCard(
		3,
		"3. Join the Group!",
		rgb(82, 224, 116),
		rgb(34, 178, 76),
		rgb(236, 255, 240),
		rgb(202, 246, 214),
		rgb(20, 122, 48)
	)

	local groupCard = Instance.new("Frame")
	groupCard.Name = "RobloxGroupMockup"
	groupCard.AnchorPoint = Vector2.new(0.5, 0.5)
	groupCard.Position = UDim2.fromScale(0.50, 0.50)
	groupCard.Size = UDim2.fromScale(0.86, 0.74)
	groupCard.BackgroundColor3 = rgb(32, 36, 46)
	groupCard.BorderSizePixel = 0
	groupCard.ZIndex = 11
	groupCard.Parent = stage3
	addCorner(groupCard, 12)
	addStroke(groupCard, rgb(18, 20, 28), 2.8)

	local groupNameLbl = Instance.new("TextLabel")
	groupNameLbl.Name = "GroupNameLabel"
	groupNameLbl.AnchorPoint = Vector2.new(0.5, 0)
	groupNameLbl.Position = UDim2.fromScale(0.5, 0.10)
	groupNameLbl.Size = UDim2.fromScale(0.90, 0.30)
	groupNameLbl.BackgroundTransparency = 1
	groupNameLbl.Font = Enum.Font.GothamBold
	groupNameLbl.Text = GroupRewardConfig.GROUP_NAME or "Hype Simulators"
	groupNameLbl.TextColor3 = rgb(222, 232, 250)
	groupNameLbl.TextScaled = true
	groupNameLbl.ZIndex = 12
	groupNameLbl.Parent = groupCard
	addTextConstraint(groupNameLbl, 10, 15)

	-- Official-style Roblox Blue "Join Community" button
	local joinBtnMock = Instance.new("Frame")
	joinBtnMock.Name = "JoinCommunityMock"
	joinBtnMock.AnchorPoint = Vector2.new(0.5, 1)
	joinBtnMock.Position = UDim2.fromScale(0.5, 0.88)
	joinBtnMock.Size = UDim2.fromScale(0.88, 0.44)
	joinBtnMock.BackgroundColor3 = rgb(51, 95, 255)
	joinBtnMock.BorderSizePixel = 0
	joinBtnMock.ZIndex = 12
	joinBtnMock.Parent = groupCard
	addCorner(joinBtnMock, 8)
	addStroke(joinBtnMock, rgb(24, 52, 168), 2.2)
	addGradient(joinBtnMock, rgb(74, 122, 255), rgb(44, 84, 242), 90)

	local joinBtnLbl = Instance.new("TextLabel")
	joinBtnLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	joinBtnLbl.Position = UDim2.fromScale(0.5, 0.5)
	joinBtnLbl.Size = UDim2.fromScale(0.92, 0.72)
	joinBtnLbl.BackgroundTransparency = 1
	joinBtnLbl.Font = Enum.Font.GothamBold
	joinBtnLbl.Text = "Join Community"
	joinBtnLbl.TextColor3 = Color3.new(1, 1, 1)
	joinBtnLbl.TextScaled = true
	joinBtnLbl.ZIndex = 13
	joinBtnLbl.Parent = joinBtnMock
	addTextConstraint(joinBtnLbl, 9, 14)

	-- Vivid Red Arrow pointing straight at the blue "Join Community" button
	createRedPointerArrow(stage3, UDim2.fromScale(0.76, 0.40), 132, 16)

	-- =========================================================================
	-- FEEDBACK STATUS MESSAGE ("Join the group first!" / "Thanks!")
	-- =========================================================================
	local feedbackLabel = Instance.new("TextLabel")
	feedbackLabel.Name = "FeedbackLabel"
	feedbackLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	feedbackLabel.Position = UDim2.fromScale(0.5, 0.805)
	feedbackLabel.Size = UDim2.fromScale(0.96, 0.068)
	feedbackLabel.BackgroundTransparency = 1
	feedbackLabel.Font = Enum.Font.FredokaOne
	feedbackLabel.Text = ""
	feedbackLabel.TextColor3 = rgb(242, 42, 58)
	feedbackLabel.TextScaled = true
	feedbackLabel.Visible = false
	feedbackLabel.ZIndex = 15
	feedbackLabel.Parent = body
	local feedbackStroke = addTextStroke(feedbackLabel, rgb(74, 8, 16), 2.8)
	addTextConstraint(feedbackLabel, 14, 24)

	-- =========================================================================
	-- BOTTOM WIDE 3D-BEVELED GREEN CLAIM! BUTTON (changes to CLAIMED!)
	-- =========================================================================
	local claimBasePos = UDim2.new(0.5, 0, 1, 0)
	local claimBtnHolder = Instance.new("Frame")
	claimBtnHolder.Name = "ClaimBtnHolder"
	claimBtnHolder.AnchorPoint = Vector2.new(0.5, 1)
	claimBtnHolder.Position = claimBasePos
	claimBtnHolder.Size = UDim2.fromScale(0.54, 0.155)
	claimBtnHolder.BackgroundColor3 = rgb(18, 124, 42)
	claimBtnHolder.BorderSizePixel = 0
	claimBtnHolder.ZIndex = 10
	claimBtnHolder.Parent = body
	addCorner(claimBtnHolder, 18)

	local claimBtn = Instance.new("TextButton")
	claimBtn.Name = "ClaimButton"
	claimBtn.Size = UDim2.new(1, 0, 1, -7)
	claimBtn.Position = UDim2.fromOffset(0, 0)
	claimBtn.BackgroundColor3 = rgb(52, 224, 88)
	claimBtn.BorderSizePixel = 0
	claimBtn.Font = Enum.Font.FredokaOne
	claimBtn.Text = "CLAIM!"
	claimBtn.TextColor3 = Color3.new(1, 1, 1)
	claimBtn.TextScaled = true
	claimBtn.AutoButtonColor = false
	claimBtn.ZIndex = 11
	claimBtn.Parent = claimBtnHolder
	addCorner(claimBtn, 18)
	local claimBtnStroke = addStroke(claimBtn, rgb(16, 48, 24), 4)
	local claimBtnGrad = addGradient(claimBtn, rgb(94, 250, 122), rgb(32, 194, 68), 90)
	local claimTextStroke = addTextStroke(claimBtn, rgb(12, 74, 24), 4)
	addTextConstraint(claimBtn, 20, 38)

	-- Glossy top shine pill on CLAIM! button
	local claimGloss = Instance.new("Frame")
	claimGloss.Name = "ClaimGloss"
	claimGloss.AnchorPoint = Vector2.new(0.5, 0)
	claimGloss.Position = UDim2.new(0.5, 0, 0, 4)
	claimGloss.Size = UDim2.new(0.92, 0, 0.32, 0)
	claimGloss.BackgroundColor3 = Color3.new(1, 1, 1)
	claimGloss.BackgroundTransparency = 0.72
	claimGloss.BorderSizePixel = 0
	claimGloss.ZIndex = 12
	claimGloss.Parent = claimBtn
	addCorner(claimGloss, 12)

	-- =========================================================================
	-- STATE, CONFETTI & ANIMATIONS
	-- =========================================================================
	local isOpen = false
	local dismissedUntilExit = false
	local isClaimed = player:GetAttribute("GroupRewardClaimed") == true
	local isWaitingServer = false
	local feedbackToken = 0
	local openSpinStart = os.clock()

	local activeConfetti: { ConfettiPiece } = {}
	local rng = Random.new()

	local function spawnConfettiBurst()
		local vpSize = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		local originX = vpSize.X * 0.5
		local originY = vpSize.Y * 0.44

		for i = 1, 72 do
			local f = Instance.new("Frame")
			f.Name = "Confetti_" .. tostring(i)
			local w = rng:NextInteger(10, 18)
			local h = rng:NextInteger(6, 14)
			f.Size = UDim2.fromOffset(w, h)
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.BackgroundColor3 = CONFETTI_COLORS[rng:NextInteger(1, #CONFETTI_COLORS)]
			f.BorderSizePixel = 0
			f.ZIndex = 65
			f.Parent = confettiLayer
			if i % 3 == 0 then
				addCorner(f, 4)
			end

			local angle = rng:NextNumber(-math.pi * 0.92, -math.pi * 0.08)
			local speed = rng:NextNumber(260, 780)
			local startX = originX + rng:NextNumber(-160, 160)
			local startY = originY + rng:NextNumber(-50, 50)
			f.Position = UDim2.fromOffset(startX, startY)

			table.insert(activeConfetti, {
				frame = f,
				x = startX,
				y = startY,
				vx = math.cos(angle) * speed + rng:NextNumber(-90, 90),
				vy = math.sin(angle) * speed - rng:NextNumber(80, 220),
				rot = rng:NextNumber(0, 360),
				vrot = rng:NextNumber(-460, 460),
				life = 0,
				maxLife = rng:NextNumber(1.7, 2.6),
			})
		end
	end

	local function refreshClaimButtonVisual()
		if isClaimed then
			claimBtn.Text = "CLAIMED!"
			claimBtnHolder.BackgroundColor3 = rgb(62, 86, 70)
			claimBtn.BackgroundColor3 = rgb(108, 148, 120)
			claimBtnStroke.Color = rgb(44, 66, 52)
			claimBtnGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(128, 168, 140)),
				ColorSequenceKeypoint.new(1, rgb(88, 124, 100)),
			})
			claimTextStroke.Color = rgb(36, 56, 44)
			claimGloss.BackgroundTransparency = 0.84
		elseif isWaitingServer then
			claimBtn.Text = "CHECKING..."
			claimBtnHolder.BackgroundColor3 = rgb(30, 124, 64)
			claimBtn.BackgroundColor3 = rgb(68, 206, 104)
			claimBtnStroke.Color = rgb(20, 92, 46)
			claimBtnGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(96, 232, 128)),
				ColorSequenceKeypoint.new(1, rgb(52, 184, 86)),
			})
			claimTextStroke.Color = rgb(16, 76, 34)
			claimGloss.BackgroundTransparency = 0.76
		else
			claimBtn.Text = "CLAIM!"
			claimBtnHolder.BackgroundColor3 = rgb(18, 124, 42)
			claimBtn.BackgroundColor3 = rgb(52, 224, 88)
			claimBtnStroke.Color = rgb(16, 48, 24)
			claimBtnGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(94, 250, 122)),
				ColorSequenceKeypoint.new(1, rgb(32, 194, 68)),
			})
			claimTextStroke.Color = rgb(12, 74, 24)
			claimGloss.BackgroundTransparency = 0.72
		end
	end

	local function showFeedback(text: string, isSuccess: boolean, duration: number)
		feedbackToken += 1
		local myToken = feedbackToken
		feedbackLabel.Text = text
		feedbackLabel.Visible = true
		if isSuccess then
			feedbackLabel.TextColor3 = rgb(44, 218, 86)
			feedbackStroke.Color = rgb(12, 76, 26)
		else
			feedbackLabel.TextColor3 = rgb(242, 40, 56)
			feedbackStroke.Color = rgb(78, 10, 18)
		end

		task.delay(duration, function()
			if feedbackToken == myToken then
				feedbackLabel.Visible = false
			end
		end)
	end

	local function shakeClaimButton()
		task.spawn(function()
			for _, offsetX in { -9, 9, -6, 6, -3, 0 } do
				if not claimBtnHolder.Parent then
					return
				end
				claimBtnHolder.Position = UDim2.new(0.5, offsetX, 1, 0)
				task.wait(0.035)
			end
			if claimBtnHolder.Parent then
				claimBtnHolder.Position = claimBasePos
			end
		end)
	end

	local function openModal()
		if isOpen then
			return
		end
		isOpen = true
		openSpinStart = os.clock()
		isClaimed = player:GetAttribute("GroupRewardClaimed") == true
		refreshClaimButtonVisual()

		backdrop.Visible = true
		cardHolder.Visible = true

		cardScale.Scale = 0.84
		TweenService:Create(cardScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
		UISounds.PlayOpen()
	end

	local function closeModal(userDismissed: boolean)
		if not isOpen then
			return
		end
		isOpen = false
		if userDismissed then
			dismissedUntilExit = true
			UISounds.PlayClose()
		end
		backdrop.Visible = false
		cardHolder.Visible = false
	end

	-- Button interactions
	closeBtn.MouseEnter:Connect(function()
		UISounds.PlayHover()
		closeBtn.Position = UDim2.fromOffset(0, -1)
	end)
	closeBtn.MouseLeave:Connect(function()
		closeBtn.Position = UDim2.fromOffset(0, 0)
	end)
	closeBtn.MouseButton1Down:Connect(function()
		closeBtn.Position = UDim2.fromOffset(0, 3)
	end)
	closeBtn.MouseButton1Up:Connect(function()
		closeBtn.Position = UDim2.fromOffset(0, 0)
	end)
	closeBtn.MouseButton1Click:Connect(function()
		closeModal(true)
	end)
	backdrop.MouseButton1Click:Connect(function()
		closeModal(true)
	end)

	claimBtn.MouseEnter:Connect(function()
		if not isClaimed and not isWaitingServer then
			UISounds.PlayHover()
			claimBtn.Position = UDim2.fromOffset(0, -2)
		end
	end)
	claimBtn.MouseLeave:Connect(function()
		claimBtn.Position = UDim2.fromOffset(0, 0)
	end)
	claimBtn.MouseButton1Down:Connect(function()
		if not isClaimed and not isWaitingServer then
			claimBtn.Position = UDim2.fromOffset(0, 5)
		end
	end)
	claimBtn.MouseButton1Up:Connect(function()
		claimBtn.Position = UDim2.fromOffset(0, 0)
	end)
	claimBtn.MouseButton1Click:Connect(function()
		if isClaimed or isWaitingServer then
			if isClaimed then
				UISounds.PlayClick()
			end
			return
		end
		isWaitingServer = true
		refreshClaimButtonVisual()
		UISounds.PlayClick()
		claimRemote:FireServer()
	end)

	-- Listen to server result
	resultRemote.OnClientEvent:Connect(function(payload: any)
		isWaitingServer = false
		if type(payload) ~= "table" then
			refreshClaimButtonVisual()
			return
		end

		if payload.Success then
			isClaimed = true
			refreshClaimButtonVisual()
			showFeedback("Thanks!", true, 3.0)
			spawnConfettiBurst()
			UISounds.PlayBuy()
			task.delay(0.12, function()
				UISounds.PlayHatchReveal("Legendary")
			end)
		elseif payload.AlreadyClaimed then
			isClaimed = true
			refreshClaimButtonVisual()
			showFeedback("Already claimed!", false, 2.2)
			UISounds.PlayError()
		else
			refreshClaimButtonVisual()
			local msg = if type(payload.Message) == "string" and payload.Message ~= ""
				then payload.Message
				else "Join the group first!"
			showFeedback(msg, false, 2.6)
			shakeClaimButton()
			UISounds.PlayError()
		end
	end)

	player:GetAttributeChangedSignal("GroupRewardClaimed"):Connect(function()
		isClaimed = player:GetAttribute("GroupRewardClaimed") == true
		refreshClaimButtonVisual()
	end)

	-- =========================================================================
	-- PROXIMITY DETECTION TO SpawnZone/GroupReward + 3D PREVIEW & CONFETTI LOOP
	-- =========================================================================
	local chestAnchor: BasePart? = nil

	local function resolveChestAnchor()
		if chestAnchor and chestAnchor.Parent then
			return
		end
		local spawnZone = workspace:FindFirstChild("SpawnZone")
		local groupModel = spawnZone and spawnZone:FindFirstChild("GroupReward")
		if groupModel and groupModel:IsA("Model") then
			local bodyPart = groupModel.PrimaryPart or groupModel:FindFirstChild("ChestBody")
			if bodyPart and bodyPart:IsA("BasePart") then
				chestAnchor = bodyPart
			end
		end
	end

	RunService.RenderStepped:Connect(function(dt: number)
		-- 1. Rotate 3D Pickaxe Bouquet & golden sunburst rays while modal is open
		if isOpen then
			local elapsed = os.clock() - openSpinStart
			raysSpinner.Rotation = (elapsed * 18) % 360
			local yaw = elapsed * 0.72
			local bobY = math.sin(elapsed * 2.4) * 0.10
			bouquetModel:PivotTo(
				CFrame.new(0, bobY, 0)
					* CFrame.Angles(0, yaw, 0)
					* CFrame.Angles(math.rad(-8), 0, 0)
					* CFrame.new(-bouquetCenterOffset)
			)
		end

		-- 2. Step 2D confetti pieces
		if #activeConfetti > 0 then
			local i = 1
			while i <= #activeConfetti do
				local c = activeConfetti[i]
				c.life += dt
				if c.life >= c.maxLife or not c.frame.Parent then
					if c.frame.Parent then
						c.frame:Destroy()
					end
					table.remove(activeConfetti, i)
				else
					c.vy += 980 * dt
					c.vx *= (1 - math.min(0.95, 0.85 * dt))
					c.x += c.vx * dt
					c.y += c.vy * dt
					c.rot += c.vrot * dt

					local fadeStart = c.maxLife * 0.65
					local alpha = if c.life > fadeStart
						then math.clamp((c.life - fadeStart) / (c.maxLife - fadeStart), 0, 1)
						else 0

					c.frame.Position = UDim2.fromOffset(c.x, c.y)
					c.frame.Rotation = c.rot
					c.frame.BackgroundTransparency = alpha
					i += 1
				end
			end
		end

		-- 3. Proximity X/Z check for GroupReward chest
		resolveChestAnchor()
		local anchor = chestAnchor
		if not (anchor and anchor.Parent) then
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
				closeModal(false)
			end
			return
		end

		local dx = hrp.Position.X - anchor.Position.X
		local dz = hrp.Position.Z - anchor.Position.Z
		local distXZ = math.sqrt(dx * dx + dz * dz)

		if distXZ <= GroupRewardConfig.OPEN_DIST then
			if not isOpen and not dismissedUntilExit then
				openModal()
			end
		elseif distXZ > GroupRewardConfig.CLOSE_DIST then
			dismissedUntilExit = false
			if isOpen then
				closeModal(false)
			end
		end
	end)

	refreshClaimButtonVisual()
end

return GroupReward
