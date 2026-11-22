--!strict
-- Candy-style Pickaxe Shop UI, proximity pad auto-open/close, spinning 3D card previews,
-- and lightweight client-side animations for the Safe Zone Pickaxe Shop stall (spinning roof pickaxe & NPC idle).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local PickaxeModel = require(Shared:WaitForChild("PickaxeModel"))
local CandyNotify = require(script.Parent.CandyNotify)

local PickaxeShop = {}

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

local function addStroke(parent: Instance, thickness: number, color: Color3?, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = if parent:IsA("TextLabel") or parent:IsA("TextButton")
		then Enum.ApplyStrokeMode.Contextual
		else Enum.ApplyStrokeMode.Border
	s.Color = color or rgb(16, 18, 26)
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	if transparency then
		s.Transparency = transparency
	end
	s.Parent = parent
	return s
end

local function addBorderStroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color or rgb(16, 18, 26)
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

-- Pure-UI diagonal semi-transparent stripes (zero rbxassetid)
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

type CardRef = {
	Config: PickaxeConfig.Pickaxe,
	Root: Frame,
	ActionBtn: TextButton,
	ActionGrad: UIGradient,
	ActionLabel: TextLabel,
	ActionBasePos: UDim2,
	PreviewModel: Model,
	PreviewCenterOffset: Vector3,
	Shaking: boolean,
}

function PickaxeShop.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local buyOrEquipRemote = remotes:WaitForChild("BuyOrEquipPickaxe") :: RemoteEvent
	local pickaxeDataUpdatedRemote = remotes:WaitForChild("PickaxeDataUpdated") :: RemoteEvent

	local leaderstats = player:WaitForChild("leaderstats")
	local cashValue = leaderstats:WaitForChild("Cash") :: NumberValue

	local ownedPickaxes: { [string]: boolean } = {
		[PickaxeConfig.DefaultId] = true,
	}
	local equippedPickaxeId: string = PickaxeConfig.DefaultId
	local attrEquipped = player:GetAttribute("EquippedPickaxeId")
	if type(attrEquipped) == "string" and PickaxeConfig.ById[attrEquipped] then
		equippedPickaxeId = attrEquipped
		ownedPickaxes[attrEquipped] = true
	end

	-- ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "PickaxeShopGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 15
	gui.Parent = playerGui

	-- Main centered candy window (~72% width, responsive)
	local window = Instance.new("Frame")
	window.Name = "ShopWindow"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromScale(0.72, 0.66)
	window.BackgroundColor3 = rgb(34, 36, 44) -- #22242C
	window.BorderSizePixel = 0
	window.ClipsDescendants = true
	window.Visible = false
	window.Parent = gui
	addCorner(window, 22)
	addBorderStroke(window, 5.5, rgb(14, 16, 22))

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(540, 350)
	sizeConstraint.MaxSize = Vector2.new(1020, 560)
	sizeConstraint.Parent = window

	local windowScale = Instance.new("UIScale")
	windowScale.Scale = 0.01
	windowScale.Parent = window

	-- Top Header Bar (~17% height) with purple-pink gradient and diagonal stripes
	local header = Instance.new("Frame")
	header.Name = "HeaderBar"
	header.Size = UDim2.new(1, 0, 0.17, 0)
	header.Position = UDim2.fromScale(0, 0)
	header.BackgroundColor3 = Color3.new(1, 1, 1)
	header.BorderSizePixel = 0
	header.ClipsDescendants = true
	header.ZIndex = 3
	header.Parent = window

	local headerGrad = Instance.new("UIGradient")
	headerGrad.Rotation = 0
	headerGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(217, 43, 255)), -- #D92BFF
		ColorSequenceKeypoint.new(1, rgb(255, 61, 200)), -- #FF3DC8
	})
	headerGrad.Parent = header

	addDiagonalStripes(header, 22, 24, 54, 0.85)

	-- Subtle dark divider at bottom of header
	local headerDivider = Instance.new("Frame")
	headerDivider.Name = "HeaderDivider"
	headerDivider.AnchorPoint = Vector2.new(0, 1)
	headerDivider.Position = UDim2.fromScale(0, 1)
	headerDivider.Size = UDim2.new(1, 0, 0, 5)
	headerDivider.BackgroundColor3 = rgb(14, 16, 22)
	headerDivider.BorderSizePixel = 0
	headerDivider.ZIndex = 5
	headerDivider.Parent = header

	-- Header left group: Title + Cash capsule
	local headerLeft = Instance.new("Frame")
	headerLeft.Name = "HeaderLeft"
	headerLeft.Size = UDim2.new(0.84, 0, 1, -5)
	headerLeft.Position = UDim2.fromOffset(22, 0)
	headerLeft.BackgroundTransparency = 1
	headerLeft.ZIndex = 4
	headerLeft.Parent = header

	local headerLeftLayout = Instance.new("UIListLayout")
	headerLeftLayout.FillDirection = Enum.FillDirection.Horizontal
	headerLeftLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	headerLeftLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headerLeftLayout.Padding = UDim.new(0, 18)
	headerLeftLayout.Parent = headerLeft

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.LayoutOrder = 1
	titleLabel.AutomaticSize = Enum.AutomaticSize.X
	titleLabel.Size = UDim2.new(0, 0, 0.78, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.Text = "Pickaxe Shop"
	titleLabel.TextColor3 = Color3.new(1, 1, 1)
	titleLabel.TextScaled = true
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.ZIndex = 5
	titleLabel.Parent = headerLeft
	addStroke(titleLabel, 4.5, rgb(14, 16, 22))

	local titleSizeLimit = Instance.new("UITextSizeConstraint")
	titleSizeLimit.MaxTextSize = 44
	titleSizeLimit.MinTextSize = 22
	titleSizeLimit.Parent = titleLabel

	-- Cash capsule next to title
	local cashPill = Instance.new("Frame")
	cashPill.Name = "CashPill"
	cashPill.LayoutOrder = 2
	cashPill.AutomaticSize = Enum.AutomaticSize.X
	cashPill.Size = UDim2.new(0, 0, 0.60, 0)
	cashPill.BackgroundColor3 = rgb(24, 28, 38)
	cashPill.BackgroundTransparency = 0.12
	cashPill.BorderSizePixel = 0
	cashPill.ZIndex = 5
	cashPill.Parent = headerLeft
	addCorner(cashPill, 999)
	addBorderStroke(cashPill, 3.5, rgb(14, 16, 22))

	local cashPillPad = Instance.new("UIPadding")
	cashPillPad.PaddingLeft = UDim.new(0, 16)
	cashPillPad.PaddingRight = UDim.new(0, 16)
	cashPillPad.Parent = cashPill

	local cashLabel = Instance.new("TextLabel")
	cashLabel.Name = "CashValue"
	cashLabel.AutomaticSize = Enum.AutomaticSize.X
	cashLabel.Size = UDim2.new(0, 0, 1, 0)
	cashLabel.BackgroundTransparency = 1
	cashLabel.Font = Enum.Font.FredokaOne
	cashLabel.Text = PickaxeConfig.FormatCash(cashValue.Value)
	cashLabel.TextColor3 = rgb(86, 255, 108)
	cashLabel.TextScaled = true
	cashLabel.ZIndex = 6
	cashLabel.Parent = cashPill
	addStroke(cashLabel, 3.2, rgb(12, 16, 22))

	local cashTextConstraint = Instance.new("UITextSizeConstraint")
	cashTextConstraint.MaxTextSize = 28
	cashTextConstraint.MinTextSize = 15
	cashTextConstraint.Parent = cashLabel

	-- Square red X close button in top-right corner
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
	closeGloss.Name = "Gloss"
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
	addStroke(closeText, 3.5, rgb(14, 16, 22))

	local closeScale = Instance.new("UIScale")
	closeScale.Scale = 1
	closeScale.Parent = closeBtn

	-- Body area + horizontal ScrollingFrame (3 full cards + peek of 4th card)
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.new(0, 0, 0.17, 0)
	body.Size = UDim2.new(1, 0, 0.83, 0)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.ZIndex = 2
	body.Parent = window

	local scrollFrame = Instance.new("ScrollingFrame")
	scrollFrame.Name = "CardsScroll"
	scrollFrame.Position = UDim2.fromOffset(14, 14)
	scrollFrame.Size = UDim2.new(1, -28, 1, -26)
	scrollFrame.BackgroundTransparency = 1
	scrollFrame.BorderSizePixel = 0
	scrollFrame.ScrollingDirection = Enum.ScrollingDirection.X
	scrollFrame.ScrollBarThickness = 8
	scrollFrame.ScrollBarImageColor3 = rgb(217, 78, 255)
	scrollFrame.ScrollBarImageTransparency = 0.25
	scrollFrame.CanvasSize = UDim2.fromOffset(0, 0)
	scrollFrame.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	scrollFrame.ZIndex = 3
	scrollFrame.Parent = body

	local CARD_GAP = 14
	local CARD_PAD_X = 6
	local cardsLayout = Instance.new("UIListLayout")
	cardsLayout.FillDirection = Enum.FillDirection.Horizontal
	cardsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	cardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardsLayout.Padding = UDim.new(0, CARD_GAP)
	cardsLayout.Parent = scrollFrame

	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingLeft = UDim.new(0, CARD_PAD_X)
	scrollPad.PaddingRight = UDim.new(0, CARD_PAD_X + 10)
	scrollPad.PaddingTop = UDim.new(0, 4)
	scrollPad.PaddingBottom = UDim.new(0, 14)
	scrollPad.Parent = scrollFrame

	local cardRefs: { CardRef } = {}

	local function shakeButton(ref: CardRef)
		if ref.Shaking then
			return
		end
		ref.Shaking = true
		local base = ref.ActionBasePos
		task.spawn(function()
			local offsets = { -9, 9, -6, 6, -3, 0 }
			for _, dx in offsets do
				if not ref.ActionBtn.Parent then
					break
				end
				TweenService:Create(
					ref.ActionBtn,
					TweenInfo.new(0.045, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Position = UDim2.new(base.X.Scale, base.X.Offset + dx, base.Y.Scale, base.Y.Offset) }
				):Play()
				task.wait(0.045)
			end
			if ref.ActionBtn.Parent then
				ref.ActionBtn.Position = base
			end
			ref.Shaking = false
		end)
	end

	local function refreshCards()
		local cash = cashValue.Value
		cashLabel.Text = PickaxeConfig.FormatCash(cash)

		for _, ref in cardRefs do
			local cfg = ref.Config
			local isOwned = ownedPickaxes[cfg.Id] == true
			local isEquipped = equippedPickaxeId == cfg.Id

			if isEquipped then
				ref.ActionLabel.Text = "Equipped ✓"
				ref.ActionLabel.TextColor3 = Color3.new(1, 1, 1)
				ref.ActionGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(66, 212, 255)),
					ColorSequenceKeypoint.new(1, rgb(255, 206, 52)),
				})
			elseif isOwned then
				ref.ActionLabel.Text = "Equip"
				ref.ActionLabel.TextColor3 = Color3.new(1, 1, 1)
				ref.ActionGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(76, 248, 108)),
					ColorSequenceKeypoint.new(1, rgb(28, 182, 62)),
				})
			elseif cash >= cfg.Price then
				ref.ActionLabel.Text = PickaxeConfig.FormatCash(cfg.Price)
				ref.ActionLabel.TextColor3 = Color3.new(1, 1, 1)
				ref.ActionGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(86, 255, 112)),
					ColorSequenceKeypoint.new(1, rgb(32, 192, 64)),
				})
			else
				ref.ActionLabel.Text = PickaxeConfig.FormatCash(cfg.Price)
				ref.ActionLabel.TextColor3 = rgb(235, 215, 220)
				ref.ActionGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(156, 82, 92)),
					ColorSequenceKeypoint.new(1, rgb(104, 52, 62)),
				})
			end
		end
	end

	-- Build the 5 shop cards
	for idx, cfg in PickaxeConfig.ShopList do
		local style = PickaxeConfig.GetRarityStyle(cfg.Rarity)

		local card = Instance.new("Frame")
		card.Name = "Card_" .. cfg.Id
		card.LayoutOrder = idx
		card.Size = UDim2.new(0, 210, 1, -8)
		card.BackgroundColor3 = Color3.new(1, 1, 1)
		card.BorderSizePixel = 0
		card.ClipsDescendants = true
		card.ZIndex = 3
		card.Parent = scrollFrame
		addCorner(card, 18)
		addBorderStroke(card, 4.5, rgb(14, 16, 22))

		local cardGrad = Instance.new("UIGradient")
		cardGrad.Rotation = 90
		cardGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, style.CardTop),
			ColorSequenceKeypoint.new(1, style.CardBottom),
		})
		cardGrad.Parent = card

		addDiagonalStripes(card, 10, 18, 42, 0.88)

		-- Top title: Pickaxe Name
		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "PickaxeName"
		nameLbl.AnchorPoint = Vector2.new(0.5, 0)
		nameLbl.Position = UDim2.new(0.5, 0, 0.03, 0)
		nameLbl.Size = UDim2.new(0.92, 0, 0.11, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.FredokaOne
		nameLbl.Text = cfg.Name
		nameLbl.TextColor3 = Color3.new(1, 1, 1)
		nameLbl.TextScaled = true
		nameLbl.ZIndex = 4
		nameLbl.Parent = card
		addStroke(nameLbl, 3.4, rgb(14, 16, 22))

		-- Rarity subtitle
		local rarityLbl = Instance.new("TextLabel")
		rarityLbl.Name = "RarityName"
		rarityLbl.AnchorPoint = Vector2.new(0.5, 0)
		rarityLbl.Position = UDim2.new(0.5, 0, 0.135, 0)
		rarityLbl.Size = UDim2.new(0.84, 0, 0.075, 0)
		rarityLbl.BackgroundTransparency = 1
		rarityLbl.Font = Enum.Font.FredokaOne
		rarityLbl.Text = cfg.Rarity
		rarityLbl.TextColor3 = style.Color:Lerp(Color3.new(1, 1, 1), 0.35)
		rarityLbl.TextScaled = true
		rarityLbl.ZIndex = 4
		rarityLbl.Parent = card
		addStroke(rarityLbl, 2.8, rgb(14, 16, 22))

		-- Middle: Large 3D ViewportFrame with spinning pickaxe
		local vp = Instance.new("ViewportFrame")
		vp.Name = "PickaxeViewport"
		vp.AnchorPoint = Vector2.new(0.5, 0.5)
		vp.Position = UDim2.new(0.5, 0, 0.44, 0)
		vp.Size = UDim2.new(0.90, 0, 0.44, 0)
		vp.BackgroundTransparency = 1
		vp.Ambient = rgb(232, 236, 248)
		vp.LightColor = rgb(255, 252, 244)
		vp.LightDirection = Vector3.new(-1, -1, -0.7)
		vp.ZIndex = 4
		vp.Parent = card

		local cam = Instance.new("Camera")
		cam.FieldOfView = 38
		cam.CFrame = CFrame.lookAt(Vector3.new(5.2, 0.25, 0.3), Vector3.new(0, 0, 0))
		cam.Parent = vp
		vp.CurrentCamera = cam

		local preview = PickaxeModel.CreatePreviewModel(cfg.Id, 1, false)
		preview.Parent = vp
		local bbCf = preview:GetBoundingBox()
		local centerOffset = preview:GetPivot():ToObjectSpace(bbCf).Position
		preview:PivotTo(CFrame.Angles(math.rad(-26), 0, 0) * CFrame.new(-centerOffset))

		-- Stat bar (dark gray with black outline): green "x1.5" + white " Strength"
		local statBar = Instance.new("Frame")
		statBar.Name = "StatBar"
		statBar.AnchorPoint = Vector2.new(0.5, 0)
		statBar.Position = UDim2.new(0.5, 0, 0.675, 0)
		statBar.Size = UDim2.new(0.88, 0, 0.115, 0)
		statBar.BackgroundColor3 = rgb(36, 40, 52)
		statBar.BorderSizePixel = 0
		statBar.ZIndex = 4
		statBar.Parent = card
		addCorner(statBar, 10)
		addBorderStroke(statBar, 3.2, rgb(14, 16, 22))

		local statLbl = Instance.new("TextLabel")
		statLbl.Name = "StatText"
		statLbl.Size = UDim2.new(0.94, 0, 0.88, 0)
		statLbl.Position = UDim2.new(0.03, 0, 0.06, 0)
		statLbl.BackgroundTransparency = 1
		statLbl.Font = Enum.Font.FredokaOne
		statLbl.RichText = true
		statLbl.Text = string.format('<font color="#52FF7A">%s</font> Strength', PickaxeConfig.FormatMult(cfg.StrengthMult))
		statLbl.TextColor3 = Color3.new(1, 1, 1)
		statLbl.TextScaled = true
		statLbl.ZIndex = 5
		statLbl.Parent = statBar
		addStroke(statLbl, 2.8, rgb(12, 14, 20))

		-- Bottom action button (large, glossy, black outline)
		local actionBasePos = UDim2.new(0.5, 0, 0.96, 0)
		local actionBtn = Instance.new("TextButton")
		actionBtn.Name = "ActionButton"
		actionBtn.AnchorPoint = Vector2.new(0.5, 1)
		actionBtn.Position = actionBasePos
		actionBtn.Size = UDim2.new(0.88, 0, 0.145, 0)
		actionBtn.BackgroundColor3 = Color3.new(1, 1, 1)
		actionBtn.BorderSizePixel = 0
		actionBtn.AutoButtonColor = false
		actionBtn.Text = ""
		actionBtn.ZIndex = 4
		actionBtn.Parent = card
		addCorner(actionBtn, 12)
		addBorderStroke(actionBtn, 3.8, rgb(14, 16, 22))

		local actionGrad = Instance.new("UIGradient")
		actionGrad.Rotation = 90
		actionGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(86, 255, 112)),
			ColorSequenceKeypoint.new(1, rgb(32, 192, 64)),
		})
		actionGrad.Parent = actionBtn

		local actionGloss = Instance.new("Frame")
		actionGloss.Name = "Gloss"
		actionGloss.AnchorPoint = Vector2.new(0.5, 0)
		actionGloss.Position = UDim2.new(0.5, 0, 0, 3)
		actionGloss.Size = UDim2.new(0.90, 0, 0.36, 0)
		actionGloss.BackgroundColor3 = Color3.new(1, 1, 1)
		actionGloss.BackgroundTransparency = 0.72
		actionGloss.BorderSizePixel = 0
		actionGloss.ZIndex = 5
		actionGloss.Parent = actionBtn
		addCorner(actionGloss, 8)

		local actionLbl = Instance.new("TextLabel")
		actionLbl.Name = "Label"
		actionLbl.Size = UDim2.new(0.92, 0, 0.86, 0)
		actionLbl.Position = UDim2.new(0.04, 0, 0.07, 0)
		actionLbl.BackgroundTransparency = 1
		actionLbl.Font = Enum.Font.FredokaOne
		actionLbl.Text = PickaxeConfig.FormatCash(cfg.Price)
		actionLbl.TextColor3 = Color3.new(1, 1, 1)
		actionLbl.TextScaled = true
		actionLbl.ZIndex = 6
		actionLbl.Parent = actionBtn
		addStroke(actionLbl, 3.2, rgb(14, 16, 22))

		local actionScale = Instance.new("UIScale")
		actionScale.Scale = 1
		actionScale.Parent = actionBtn

		local ref: CardRef = {
			Config = cfg,
			Root = card,
			ActionBtn = actionBtn,
			ActionGrad = actionGrad,
			ActionLabel = actionLbl,
			ActionBasePos = actionBasePos,
			PreviewModel = preview,
			PreviewCenterOffset = centerOffset,
			Shaking = false,
		}
		table.insert(cardRefs, ref)

		actionBtn.MouseEnter:Connect(function()
			TweenService:Create(actionScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.04 }):Play()
		end)
		actionBtn.MouseLeave:Connect(function()
			TweenService:Create(actionScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		end)

		actionBtn.Activated:Connect(function()
			local isOwned = ownedPickaxes[cfg.Id] == true
			local isEquipped = equippedPickaxeId == cfg.Id
			if isEquipped then
				return
			end
			if not isOwned and cashValue.Value < cfg.Price then
				shakeButton(ref)
				local missing = math.max(1, math.ceil(cfg.Price - cashValue.Value))
				CandyNotify.Show(string.format('💸 Need <font color="#FF5A68">%s</font> more Cash!', PickaxeConfig.FormatCash(missing)))
				return
			end
			-- Tactile pop feedback
			actionScale.Scale = 0.94
			TweenService:Create(actionScale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
			buyOrEquipRemote:FireServer(cfg.Id)
		end)
	end

	-- Responsive card layout: always display 3 full cards + a peek of the 4th card on the right
	local function updateCardSizes()
		local availW = scrollFrame.AbsoluteSize.X
		if availW <= 0 then
			return
		end
		-- 3.22 cards visible across width -> 3 full cards + clean ~22% peek of the 4th card
		local cardW = math.max(150, math.floor((availW - CARD_PAD_X * 2 - CARD_GAP * 3) / 3.22))
		for _, ref in cardRefs do
			ref.Root.Size = UDim2.new(0, cardW, 1, -8)
		end
		local totalW = CARD_PAD_X * 2 + 10 + (#cardRefs * cardW) + (math.max(0, #cardRefs - 1) * CARD_GAP)
		scrollFrame.CanvasSize = UDim2.fromOffset(totalW, 0)
	end
	scrollFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateCardSizes)

	-- Open / Close animations (Back scale-in / Quad scale-out)
	local isOpen = false
	local dismissedUntilExit = false
	local activeTween: Tween? = nil

	local function openShop()
		if isOpen then
			return
		end
		isOpen = true
		if activeTween then
			activeTween:Cancel()
		end
		refreshCards()
		window.Visible = true
		updateCardSizes()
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
		TweenService:Create(closeScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.08 }):Play()
	end)
	closeBtn.MouseLeave:Connect(function()
		TweenService:Create(closeScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
	end)
	closeBtn.Activated:Connect(function()
		closeShop(true)
	end)

	-- Sync with server pickaxe state & live Cash
	pickaxeDataUpdatedRemote.OnClientEvent:Connect(function(owned: any, equippedId: any)
		if type(owned) == "table" then
			ownedPickaxes = {}
			for id, has in owned do
				if type(id) == "string" and has then
					ownedPickaxes[id] = true
				end
			end
		end
		if type(equippedId) == "string" and PickaxeConfig.ById[equippedId] then
			equippedPickaxeId = equippedId
		end
		refreshCards()
	end)

	cashValue.Changed:Connect(refreshCards)
	player:GetAttributeChangedSignal("EquippedPickaxeId"):Connect(function()
		local attr = player:GetAttribute("EquippedPickaxeId")
		if type(attr) == "string" and PickaxeConfig.ById[attr] then
			equippedPickaxeId = attr
			ownedPickaxes[attr] = true
			refreshCards()
		end
	end)

	-- Request initial sync from server
	buyOrEquipRemote:FireServer("Sync")

	-- Locate 3D stall parts in workspace.SpawnZone.PickaxeShop
	local shopPad: BasePart? = nil
	local roofPickaxe: Model? = nil
	local roofBasePivot: CFrame? = nil
	local npcModel: Model? = nil
	local npcBasePivot: CFrame? = nil

	local function resolveStallRefs()
		if shopPad and shopPad.Parent then
			return
		end
		local spawnZone = workspace:FindFirstChild("SpawnZone")
		local stall = spawnZone and spawnZone:FindFirstChild("PickaxeShop")
		if not (stall and stall:IsA("Model")) then
			return
		end
		local pad = stall:FindFirstChild("PickaxeShopPad")
		if pad and pad:IsA("BasePart") then
			shopPad = pad
		end
		local roof = stall:FindFirstChild("RoofPickaxe")
		if roof and roof:IsA("Model") then
			roofPickaxe = roof
			roofBasePivot = roof:GetPivot()
		end
		local npc = stall:FindFirstChild("ShopkeeperNPC")
		if npc and npc:IsA("Model") then
			npcModel = npc
			npcBasePivot = npc:GetPivot()
		end
	end

	-- Main RenderStepped loop: proximity detection, spinning ViewportFrame pickaxes, and stall idle animations
	local startTime = os.clock()
	RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startTime
		resolveStallRefs()

		-- 1. Spin 3D pickaxes inside open shop cards
		if isOpen then
			for i, ref in cardRefs do
				local yaw = elapsed * 1.15 + i * 0.7
				ref.PreviewModel:PivotTo(
					CFrame.Angles(0, yaw, 0)
						* CFrame.Angles(math.rad(-28), 0, 0)
						* CFrame.new(-ref.PreviewCenterOffset)
				)
			end
		end

		-- 2. Animate spinning golden pickaxe on stall roof & gentle NPC idle
		if roofPickaxe and roofPickaxe.Parent and roofBasePivot then
			local bobY = math.sin(elapsed * 2.2) * 0.45
			local spin = CFrame.Angles(0, elapsed * 1.3, 0)
			roofPickaxe:PivotTo(CFrame.new(roofBasePivot.Position + Vector3.new(0, bobY, 0)) * spin * CFrame.Angles(0, 0, math.rad(18)))
		end
		if npcModel and npcModel.Parent and npcBasePivot then
			local idleBob = math.sin(elapsed * 2.4) * 0.14
			local idleSway = math.sin(elapsed * 1.2) * math.rad(3.5)
			npcModel:PivotTo(npcBasePivot * CFrame.new(0, idleBob, 0) * CFrame.Angles(0, idleSway, 0))
		end

		-- 3. Proximity X/Z check for PickaxeShopPad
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

	refreshCards()
end

return PickaxeShop
