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
local SpeedConfig = require(Shared:WaitForChild("SpeedConfig"))
local CandyNotify = require(script.Parent.CandyNotify)
local UISounds = require(script.Parent.UISounds)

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
	CardScale: UIScale,
	CardStroke: UIStroke,
	StrokeGrad: UIGradient?,
	SheenGrad: UIGradient?,
	BaseStrokeColor: Color3,
	BaseStrokeThickness: number,
	ShimmerSpeed: number,
	FlashOverlay: Frame,
	ActionHolder: Frame,
	ActionBevel: Frame,
	ActionBtn: TextButton,
	ActionGrad: UIGradient,
	ActionLabel: TextLabel,
	ActionBasePos: UDim2,
	PreviewModel: Model,
	PreviewCenterOffset: Vector3,
	PreviewBaseYaw: number,
	Shaking: boolean,
}

function PickaxeShop.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local buyOrEquipRemote = remotes:WaitForChild("BuyOrEquipPickaxe") :: RemoteEvent
	local pickaxeDataUpdatedRemote = remotes:WaitForChild("PickaxeDataUpdated") :: RemoteEvent
	local buySpeedRemote = remotes:WaitForChild("BuySpeedUpgradeRequest") :: RemoteEvent

	local leaderstats = player:WaitForChild("leaderstats")
	local cashValue = leaderstats:WaitForChild("Cash") :: NumberValue

	local activeTab: "Pickaxes" | "Speed" = "Pickaxes"
	local speedLevel: number = SpeedConfig.ClampLevel(player:GetAttribute("SpeedLevel"))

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

	-- Subtle dark candy backdrop behind the shop window
	local backdrop = Instance.new("Frame")
	backdrop.Name = "ShopBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = rgb(14, 10, 28)
	backdrop.BackgroundTransparency = 1
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.ZIndex = 1
	backdrop.Parent = gui

	-- Outer wrapper for drop shadow + scale pop-in animation
	local windowWrapper = Instance.new("Frame")
	windowWrapper.Name = "ShopWindowWrapper"
	windowWrapper.AnchorPoint = Vector2.new(0.5, 0.5)
	windowWrapper.Position = UDim2.fromScale(0.5, 0.5)
	windowWrapper.Size = UDim2.fromScale(0.74, 0.68)
	windowWrapper.BackgroundTransparency = 1
	windowWrapper.BorderSizePixel = 0
	windowWrapper.Visible = false
	windowWrapper.ZIndex = 2
	windowWrapper.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(560, 370)
	sizeConstraint.MaxSize = Vector2.new(1060, 590)
	sizeConstraint.Parent = windowWrapper

	local windowScale = Instance.new("UIScale")
	windowScale.Scale = 0.01
	windowScale.Parent = windowWrapper

	-- Soft candy drop shadow behind window
	local windowShadow = Instance.new("Frame")
	windowShadow.Name = "DropShadow"
	windowShadow.AnchorPoint = Vector2.new(0.5, 0.5)
	windowShadow.Position = UDim2.new(0.5, 0, 0.5, 10)
	windowShadow.Size = UDim2.new(1, 14, 1, 14)
	windowShadow.BackgroundColor3 = rgb(10, 6, 22)
	windowShadow.BackgroundTransparency = 0.42
	windowShadow.BorderSizePixel = 0
	windowShadow.ZIndex = 1
	windowShadow.Parent = windowWrapper
	addCorner(windowShadow, 26)

	-- Main centered candy window (~74% width, responsive)
	local window = Instance.new("Frame")
	window.Name = "ShopWindow"
	window.Size = UDim2.fromScale(1, 1)
	window.BackgroundColor3 = Color3.new(1, 1, 1)
	window.BorderSizePixel = 0
	window.ClipsDescendants = true
	window.ZIndex = 2
	window.Parent = windowWrapper
	addCorner(window, 24)
	addBorderStroke(window, 5.5, rgb(14, 10, 26))

	local windowBgGrad = Instance.new("UIGradient")
	windowBgGrad.Rotation = 90
	windowBgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(42, 30, 74)),
		ColorSequenceKeypoint.new(1, rgb(22, 16, 44)),
	})
	windowBgGrad.Parent = window

	-- Subtle pastel inner rim glow on the main window
	local windowInnerRim = Instance.new("Frame")
	windowInnerRim.Name = "InnerRim"
	windowInnerRim.AnchorPoint = Vector2.new(0.5, 0.5)
	windowInnerRim.Position = UDim2.fromScale(0.5, 0.5)
	windowInnerRim.Size = UDim2.new(1, -6, 1, -6)
	windowInnerRim.BackgroundTransparency = 1
	windowInnerRim.ZIndex = 12
	windowInnerRim.Parent = window
	addCorner(windowInnerRim, 20)
	local innerRimStroke = addBorderStroke(windowInnerRim, 2, rgb(255, 182, 255))
	innerRimStroke.Transparency = 0.72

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
		ColorSequenceKeypoint.new(0, rgb(186, 48, 255)), -- vibrant candy purple
		ColorSequenceKeypoint.new(0.55, rgb(255, 62, 198)), -- hot candy pink
		ColorSequenceKeypoint.new(1, rgb(255, 118, 176)), -- strawberry-pink highlight
	})
	headerGrad.Parent = header

	addDiagonalStripes(header, 22, 24, 54, 0.84)

	-- Soft glossy top sheen across the header bar
	local headerGloss = Instance.new("Frame")
	headerGloss.Name = "HeaderGloss"
	headerGloss.Position = UDim2.fromOffset(0, 0)
	headerGloss.Size = UDim2.new(1, 0, 0.42, 0)
	headerGloss.BackgroundColor3 = Color3.new(1, 1, 1)
	headerGloss.BackgroundTransparency = 0.84
	headerGloss.BorderSizePixel = 0
	headerGloss.ZIndex = 2
	headerGloss.Parent = header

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

	-- Header left group: Title + Candy Tabs + Cash capsule
	local headerLeft = Instance.new("Frame")
	headerLeft.Name = "HeaderLeft"
	headerLeft.Size = UDim2.new(1, -86, 1, -5)
	headerLeft.Position = UDim2.fromOffset(20, 0)
	headerLeft.BackgroundTransparency = 1
	headerLeft.ZIndex = 4
	headerLeft.Parent = header

	local headerLeftLayout = Instance.new("UIListLayout")
	headerLeftLayout.FillDirection = Enum.FillDirection.Horizontal
	headerLeftLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	headerLeftLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headerLeftLayout.Padding = UDim.new(0, 12)
	headerLeftLayout.Parent = headerLeft

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.LayoutOrder = 1
	titleLabel.AutomaticSize = Enum.AutomaticSize.X
	titleLabel.Size = UDim2.new(0, 0, 0.78, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.Text = "Upgrade Shop"
	titleLabel.TextColor3 = Color3.new(1, 1, 1)
	titleLabel.TextScaled = true
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.ZIndex = 5
	titleLabel.Parent = headerLeft
	addStroke(titleLabel, 4.5, rgb(14, 16, 22))

	local titleSizeLimit = Instance.new("UITextSizeConstraint")
	titleSizeLimit.MaxTextSize = 40
	titleSizeLimit.MinTextSize = 20
	titleSizeLimit.Parent = titleLabel

	-- Candy tab button factory (matches Sell Shop Gobblers / Orbs tab style)
	local function createTabButton(name: string, labelText: string, order: number, widthPx: number): (TextButton, UIGradient, TextLabel)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.LayoutOrder = order
		btn.Size = UDim2.new(0, widthPx, 0.64, 0)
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
		lbl.Size = UDim2.new(0.90, 0, 0.84, 0)
		lbl.Position = UDim2.new(0.05, 0, 0.08, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = labelText
		lbl.TextColor3 = Color3.new(1, 1, 1)
		lbl.TextScaled = true
		lbl.ZIndex = 7
		lbl.Parent = btn
		addStroke(lbl, 3, rgb(14, 16, 22))

		local scale = Instance.new("UIScale")
		scale.Scale = 1
		scale.Parent = btn
		btn.MouseEnter:Connect(function()
			UISounds.PlayHover()
			TweenService:Create(scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.05 }):Play()
		end)
		btn.MouseLeave:Connect(function()
			TweenService:Create(scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		end)

		return btn, grad, lbl
	end

	local pickaxesTabBtn, pickaxesTabGrad, pickaxesTabLbl = createTabButton("PickaxesTab", "⛏️ Pickaxes", 2, 138)
	local speedTabBtn, speedTabGrad, speedTabLbl = createTabButton("SpeedTab", "⚡ Speed", 3, 120)

	-- Cash capsule next to tabs
	local cashPill = Instance.new("Frame")
	cashPill.Name = "CashPill"
	cashPill.LayoutOrder = 4
	cashPill.AutomaticSize = Enum.AutomaticSize.X
	cashPill.Size = UDim2.new(0, 0, 0.58, 0)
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

	local CARD_GAP = 16
	local CARD_PAD_X = 10
	local cardsLayout = Instance.new("UIListLayout")
	cardsLayout.FillDirection = Enum.FillDirection.Horizontal
	cardsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	cardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardsLayout.Padding = UDim.new(0, CARD_GAP)
	cardsLayout.Parent = scrollFrame

	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingLeft = UDim.new(0, CARD_PAD_X)
	scrollPad.PaddingRight = UDim.new(0, CARD_PAD_X + 12)
	scrollPad.PaddingTop = UDim.new(0, 12)
	scrollPad.PaddingBottom = UDim.new(0, 18)
	scrollPad.Parent = scrollFrame

	local cardRefs: { CardRef } = {}
	local cardRefsById: { [string]: CardRef } = {}

	local function playPurchaseFeedback(cardId: string, isNewPurchase: boolean)
		local ref = cardRefsById[cardId]
		if not ref then
			return
		end
		if isNewPurchase then
			UISounds.PlayBuy()
		else
			UISounds.PlayEquip()
		end

		-- Brief celebratory white-gold flash across the card
		ref.FlashOverlay.BackgroundColor3 = if isNewPurchase then rgb(255, 244, 176) else rgb(172, 248, 255)
		ref.FlashOverlay.BackgroundTransparency = 0.18
		ref.FlashOverlay.Visible = true
		local flashTween = TweenService:Create(
			ref.FlashOverlay,
			TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		)
		flashTween.Completed:Once(function()
			if ref.FlashOverlay.Parent then
				ref.FlashOverlay.Visible = false
			end
		end)
		flashTween:Play()

		-- Celebratory card bounce
		ref.CardScale.Scale = 1.07
		TweenService:Create(
			ref.CardScale,
			TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1.0 }
		):Play()
	end

	local function shakeButton(ref: CardRef)
		if ref.Shaking then
			return
		end
		ref.Shaking = true
		UISounds.PlayError()
		local base = ref.ActionBasePos
		task.spawn(function()
			local offsets = { -9, 9, -6, 6, -3, 0 }
			for _, dx in offsets do
				if not ref.ActionHolder.Parent then
					break
				end
				TweenService:Create(
					ref.ActionHolder,
					TweenInfo.new(0.045, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Position = UDim2.new(base.X.Scale, base.X.Offset + dx, base.Y.Scale, base.Y.Offset) }
				):Play()
				task.wait(0.045)
			end
			if ref.ActionHolder.Parent then
				ref.ActionHolder.Position = base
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
				ref.ActionLabel.Text = "✓ EQUIPPED"
				ref.ActionLabel.TextColor3 = Color3.new(1, 1, 1)
				ref.ActionGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(64, 224, 255)),
					ColorSequenceKeypoint.new(1, rgb(255, 202, 48)),
				})
				ref.ActionBevel.BackgroundColor3 = rgb(168, 118, 18)
			elseif isOwned then
				ref.ActionLabel.Text = "EQUIP"
				ref.ActionLabel.TextColor3 = Color3.new(1, 1, 1)
				ref.ActionGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(74, 212, 255)),
					ColorSequenceKeypoint.new(1, rgb(28, 126, 242)),
				})
				ref.ActionBevel.BackgroundColor3 = rgb(16, 78, 168)
			elseif cash >= cfg.Price then
				ref.ActionLabel.Text = "BUY • " .. PickaxeConfig.FormatCash(cfg.Price)
				ref.ActionLabel.TextColor3 = Color3.new(1, 1, 1)
				ref.ActionGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(92, 255, 114)),
					ColorSequenceKeypoint.new(1, rgb(28, 196, 62)),
				})
				ref.ActionBevel.BackgroundColor3 = rgb(14, 126, 36)
			else
				ref.ActionLabel.Text = PickaxeConfig.FormatCash(cfg.Price)
				ref.ActionLabel.TextColor3 = rgb(244, 224, 232)
				ref.ActionGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(166, 86, 108)),
					ColorSequenceKeypoint.new(1, rgb(112, 52, 72)),
				})
				ref.ActionBevel.BackgroundColor3 = rgb(74, 30, 46)
			end
		end
	end

	-- Build the shop cards (Pet Simulator 99 candy card style)
	local maxMult = math.max(1, PickaxeConfig.MaxStrengthMult)
	for idx, cfg in PickaxeConfig.ShopList do
		local style = PickaxeConfig.GetRarityStyle(cfg.Rarity)
		local isFeatured = cfg.Featured == true
		local isLegendary = cfg.Rarity == "Legendary"
		local isCosmic = cfg.Rarity == "Cosmic"
		local hasAnimatedBorder = isLegendary or isCosmic
		local baseStrokeThickness = if isCosmic then 5.4 elseif isLegendary then 4.8 else 4.2
		-- White stroke color when using a UIGradient so the gradient renders at full vibrancy
		local baseStrokeColor = if hasAnimatedBorder then Color3.new(1, 1, 1) else style.StrokeColor

		local card = Instance.new("Frame")
		card.Name = "Card_" .. cfg.Id
		card.LayoutOrder = idx
		card.Size = UDim2.new(0, 210, 1, -12)
		card.BackgroundColor3 = Color3.new(1, 1, 1)
		card.BorderSizePixel = 0
		card.ClipsDescendants = true
		card.ZIndex = 3
		card.Parent = scrollFrame
		addCorner(card, 20)
		local cardStroke = addBorderStroke(card, baseStrokeThickness, baseStrokeColor)

		local strokeGrad: UIGradient? = nil
		local sheenGrad: UIGradient? = nil
		local shimmerSpeed = 0
		if hasAnimatedBorder then
			local grad = Instance.new("UIGradient")
			grad.Name = "BorderShimmerGradient"
			grad.Rotation = 35
			if isCosmic then
				-- Luminous animated gold border gradient for Cosmic (Candy Pickaxe)
				grad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(255, 184, 34)),
					ColorSequenceKeypoint.new(0.26, rgb(255, 232, 96)),
					ColorSequenceKeypoint.new(0.5, rgb(255, 255, 236)),
					ColorSequenceKeypoint.new(0.74, rgb(255, 212, 58)),
					ColorSequenceKeypoint.new(1, rgb(255, 162, 26)),
				})
				shimmerSpeed = 128
			else
				-- Molten gold-orange shimmer border gradient for Legendary
				grad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(255, 152, 18)),
					ColorSequenceKeypoint.new(0.30, rgb(255, 218, 66)),
					ColorSequenceKeypoint.new(0.5, rgb(255, 252, 212)),
					ColorSequenceKeypoint.new(0.70, rgb(255, 198, 42)),
					ColorSequenceKeypoint.new(1, rgb(242, 128, 12)),
				})
				shimmerSpeed = 92
			end
			grad.Parent = cardStroke
			strokeGrad = grad
		end

		local cardScale = Instance.new("UIScale")
		cardScale.Scale = 1
		cardScale.Parent = card

		local cardGrad = Instance.new("UIGradient")
		cardGrad.Rotation = 90
		cardGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, style.CardTop),
			ColorSequenceKeypoint.new(1, style.CardBottom),
		})
		cardGrad.Parent = card

		addDiagonalStripes(card, 10, 18, 42, 0.87)

		if hasAnimatedBorder then
			-- Subtle sweeping sheen across Legendary & Cosmic cards
			local shimmerOverlay = Instance.new("Frame")
			shimmerOverlay.Name = "RarityShimmerOverlay"
			shimmerOverlay.Size = UDim2.fromScale(1, 1)
			shimmerOverlay.BackgroundColor3 = if isCosmic then rgb(255, 244, 198) else rgb(255, 248, 214)
			shimmerOverlay.BackgroundTransparency = 0
			shimmerOverlay.BorderSizePixel = 0
			shimmerOverlay.ZIndex = 2
			shimmerOverlay.Parent = card
			addCorner(shimmerOverlay, 20)

			local sg = Instance.new("UIGradient")
			sg.Name = "ShimmerSweep"
			sg.Rotation = 28
			sg.Offset = Vector2.new(-1.3, 0)
			sg.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.38, 1),
				NumberSequenceKeypoint.new(0.5, if isCosmic then 0.78 else 0.84),
				NumberSequenceKeypoint.new(0.62, 1),
				NumberSequenceKeypoint.new(1, 1),
			})
			sg.Parent = shimmerOverlay
			sheenGrad = sg
		end

		-- Soft top sheen on card
		local cardSheen = Instance.new("Frame")
		cardSheen.Name = "TopSheen"
		cardSheen.Position = UDim2.fromOffset(0, 0)
		cardSheen.Size = UDim2.new(1, 0, 0.24, 0)
		cardSheen.BackgroundColor3 = Color3.new(1, 1, 1)
		cardSheen.BackgroundTransparency = 0.86
		cardSheen.BorderSizePixel = 0
		cardSheen.ZIndex = 2
		cardSheen.Parent = card

		-- Top Rarity Pill Badge
		local rarityPill = Instance.new("Frame")
		rarityPill.Name = "RarityPill"
		rarityPill.AnchorPoint = Vector2.new(0.5, 0)
		rarityPill.Position = UDim2.new(0.5, 0, 0.032, 0)
		rarityPill.Size = UDim2.new(0.58, 0, 0.082, 0)
		rarityPill.BackgroundColor3 = style.PillBg
		rarityPill.BackgroundTransparency = 0.08
		rarityPill.BorderSizePixel = 0
		rarityPill.ZIndex = 5
		rarityPill.Parent = card
		addCorner(rarityPill, 999)
		addBorderStroke(rarityPill, 2.8, style.StrokeColor)

		local rarityLbl = Instance.new("TextLabel")
		rarityLbl.Name = "RarityName"
		rarityLbl.Size = UDim2.new(0.88, 0, 0.86, 0)
		rarityLbl.Position = UDim2.new(0.06, 0, 0.07, 0)
		rarityLbl.BackgroundTransparency = 1
		rarityLbl.Font = Enum.Font.FredokaOne
		rarityLbl.Text = string.upper(cfg.Rarity)
		rarityLbl.TextColor3 = style.PillText
		rarityLbl.TextScaled = true
		rarityLbl.ZIndex = 6
		rarityLbl.Parent = rarityPill
		addStroke(rarityLbl, 2.4, rgb(12, 10, 20))

		-- Optional Featured / NEW badge (e.g. CandyPickaxe)
		if cfg.Badge and cfg.Badge ~= "" then
			local newBadge = Instance.new("Frame")
			newBadge.Name = "FeaturedBadge"
			newBadge.AnchorPoint = Vector2.new(1, 0)
			newBadge.Position = UDim2.new(0.96, 0, 0.024, 0)
			newBadge.Size = UDim2.new(0.32, 0, 0.082, 0)
			newBadge.Rotation = 7
			newBadge.BackgroundColor3 = Color3.new(1, 1, 1)
			newBadge.BorderSizePixel = 0
			newBadge.ZIndex = 8
			newBadge.Parent = card
			addCorner(newBadge, 999)
			addBorderStroke(newBadge, 2.6, rgb(18, 12, 26))

			local badgeGrad = Instance.new("UIGradient")
			badgeGrad.Rotation = 90
			badgeGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 232, 74)),
				ColorSequenceKeypoint.new(1, rgb(255, 114, 184)),
			})
			badgeGrad.Parent = newBadge

			local badgeLbl = Instance.new("TextLabel")
			badgeLbl.Size = UDim2.new(0.88, 0, 0.86, 0)
			badgeLbl.Position = UDim2.new(0.06, 0, 0.07, 0)
			badgeLbl.BackgroundTransparency = 1
			badgeLbl.Font = Enum.Font.FredokaOne
			badgeLbl.Text = "★ " .. cfg.Badge
			badgeLbl.TextColor3 = Color3.new(1, 1, 1)
			badgeLbl.TextScaled = true
			badgeLbl.ZIndex = 9
			badgeLbl.Parent = newBadge
			addStroke(badgeLbl, 2.4, rgb(18, 10, 24))
		end

		-- Pickaxe Name
		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "PickaxeName"
		nameLbl.AnchorPoint = Vector2.new(0.5, 0)
		nameLbl.Position = UDim2.new(0.5, 0, 0.125, 0)
		nameLbl.Size = UDim2.new(0.92, 0, 0.105, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.FredokaOne
		nameLbl.Text = cfg.Name
		nameLbl.TextColor3 = Color3.new(1, 1, 1)
		nameLbl.TextScaled = true
		nameLbl.ZIndex = 5
		nameLbl.Parent = card
		addStroke(nameLbl, 3.4, rgb(14, 12, 24))

		-- Glowing circular candy stage behind the 3D ViewportFrame
		local stageBg = Instance.new("Frame")
		stageBg.Name = "PreviewStage"
		stageBg.AnchorPoint = Vector2.new(0.5, 0.5)
		stageBg.Position = UDim2.new(0.5, 0, 0.445, 0)
		stageBg.Size = UDim2.new(0.41, 0, 0.41, 0)
		stageBg.SizeConstraint = Enum.SizeConstraint.RelativeYY
		stageBg.BackgroundColor3 = Color3.new(1, 1, 1)
		stageBg.BackgroundTransparency = if isFeatured then 0.72 else 0.80
		stageBg.BorderSizePixel = 0
		stageBg.ZIndex = 3
		stageBg.Parent = card
		addCorner(stageBg, 999)
		local stageStroke = addBorderStroke(stageBg, 3, if isFeatured then rgb(255, 232, 138) else Color3.new(1, 1, 1))
		stageStroke.Transparency = if isFeatured then 0.28 else 0.55

		-- Middle: Large 3D ViewportFrame with spinning pickaxe
		local vp = Instance.new("ViewportFrame")
		vp.Name = "PickaxeViewport"
		vp.AnchorPoint = Vector2.new(0.5, 0.5)
		vp.Position = UDim2.new(0.5, 0, 0.445, 0)
		vp.Size = UDim2.new(0.92, 0, 0.44, 0)
		vp.BackgroundTransparency = 1
		vp.Ambient = rgb(242, 238, 255)
		vp.LightColor = rgb(255, 250, 238)
		vp.LightDirection = Vector3.new(-0.9, -1.0, -0.75)
		vp.ZIndex = 5
		vp.Parent = card

		local preview = PickaxeModel.CreatePreviewModel(cfg.Id, 1, false)
		preview.Parent = vp
		local bbCf, bbSize = preview:GetBoundingBox()
		local centerOffset = preview:GetPivot():ToObjectSpace(bbCf).Position
		-- Guarantee the full pickaxe silhouette (blades + front crystal) faces the +X camera
		local previewBaseYaw = if bbSize.X > bbSize.Z * 1.12 then math.rad(90) else 0
		preview:PivotTo(
			CFrame.Angles(0, previewBaseYaw, 0)
				* CFrame.Angles(math.rad(-18), 0, math.rad(8))
				* CFrame.new(-centerOffset)
		)

		-- Auto-frame camera cleanly based on bounding box so every procedural pickaxe pops
		local radius = math.max(1.4, bbSize.Magnitude * 0.5)
		local fovDeg = 38
		local camDist = (radius / math.sin(math.rad(fovDeg * 0.5))) * 0.82
		local cam = Instance.new("Camera")
		cam.FieldOfView = fovDeg
		cam.CFrame = CFrame.lookAt(Vector3.new(camDist, camDist * 0.06, camDist * 0.08), Vector3.new(0, 0, 0))
		cam.Parent = vp
		vp.CurrentCamera = cam

		-- Stat box with multiplier + visual power progress bar
		local statBar = Instance.new("Frame")
		statBar.Name = "StatBar"
		statBar.AnchorPoint = Vector2.new(0.5, 0)
		statBar.Position = UDim2.new(0.5, 0, 0.665, 0)
		statBar.Size = UDim2.new(0.88, 0, 0.132, 0)
		statBar.BackgroundColor3 = rgb(24, 20, 42)
		statBar.BackgroundTransparency = 0.12
		statBar.BorderSizePixel = 0
		statBar.ZIndex = 5
		statBar.Parent = card
		addCorner(statBar, 12)
		addBorderStroke(statBar, 3.2, rgb(14, 12, 24))

		local statLbl = Instance.new("TextLabel")
		statLbl.Name = "StatText"
		statLbl.Size = UDim2.new(0.92, 0, 0.56, 0)
		statLbl.Position = UDim2.new(0.04, 0, 0.05, 0)
		statLbl.BackgroundTransparency = 1
		statLbl.Font = Enum.Font.FredokaOne
		statLbl.RichText = true
		statLbl.Text = string.format('⚡ <font color="#5EFF82">%s</font> Strength', PickaxeConfig.FormatMult(cfg.StrengthMult))
		statLbl.TextColor3 = Color3.new(1, 1, 1)
		statLbl.TextScaled = true
		statLbl.ZIndex = 6
		statLbl.Parent = statBar
		addStroke(statLbl, 2.6, rgb(12, 10, 20))

		local powerTrack = Instance.new("Frame")
		powerTrack.Name = "PowerTrack"
		powerTrack.AnchorPoint = Vector2.new(0.5, 1)
		powerTrack.Position = UDim2.new(0.5, 0, 0.90, 0)
		powerTrack.Size = UDim2.new(0.88, 0, 0.24, 0)
		powerTrack.BackgroundColor3 = rgb(14, 12, 26)
		powerTrack.BorderSizePixel = 0
		powerTrack.ClipsDescendants = true
		powerTrack.ZIndex = 6
		powerTrack.Parent = statBar
		addCorner(powerTrack, 999)

		local powerFill = Instance.new("Frame")
		powerFill.Name = "PowerFill"
		powerFill.Size = UDim2.fromScale(math.clamp(cfg.StrengthMult / maxMult, 0.14, 1), 1)
		powerFill.BackgroundColor3 = Color3.new(1, 1, 1)
		powerFill.BorderSizePixel = 0
		powerFill.ZIndex = 7
		powerFill.Parent = powerTrack
		addCorner(powerFill, 999)

		local powerFillGrad = Instance.new("UIGradient")
		powerFillGrad.Color = if isFeatured
			then ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(0, 245, 255)),
				ColorSequenceKeypoint.new(0.5, rgb(206, 78, 255)),
				ColorSequenceKeypoint.new(1, rgb(255, 206, 62)),
			})
			else ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(64, 245, 126)),
				ColorSequenceKeypoint.new(1, rgb(255, 218, 66)),
			})
		powerFillGrad.Parent = powerFill

		-- Bottom 3D chunky candy action button (with bevel + press animation)
		local actionBasePos = UDim2.new(0.5, 0, 0.968, 0)
		local actionHolder = Instance.new("Frame")
		actionHolder.Name = "ActionHolder"
		actionHolder.AnchorPoint = Vector2.new(0.5, 1)
		actionHolder.Position = actionBasePos
		actionHolder.Size = UDim2.new(0.88, 0, 0.148, 0)
		actionHolder.BackgroundTransparency = 1
		actionHolder.BorderSizePixel = 0
		actionHolder.ZIndex = 5
		actionHolder.Parent = card

		local actionBevel = Instance.new("Frame")
		actionBevel.Name = "Bevel"
		actionBevel.Position = UDim2.fromOffset(0, 4)
		actionBevel.Size = UDim2.new(1, 0, 1, -4)
		actionBevel.BackgroundColor3 = rgb(14, 126, 36)
		actionBevel.BorderSizePixel = 0
		actionBevel.ZIndex = 5
		actionBevel.Parent = actionHolder
		addCorner(actionBevel, 13)
		addBorderStroke(actionBevel, 3.6, rgb(14, 12, 24))

		local actionBtn = Instance.new("TextButton")
		actionBtn.Name = "ActionButton"
		actionBtn.Position = UDim2.fromOffset(0, 0)
		actionBtn.Size = UDim2.new(1, 0, 1, -4)
		actionBtn.BackgroundColor3 = Color3.new(1, 1, 1)
		actionBtn.BorderSizePixel = 0
		actionBtn.AutoButtonColor = false
		actionBtn.Text = ""
		actionBtn.ZIndex = 6
		actionBtn.Parent = actionHolder
		addCorner(actionBtn, 13)
		addBorderStroke(actionBtn, 3.6, rgb(14, 12, 24))

		local actionGrad = Instance.new("UIGradient")
		actionGrad.Rotation = 90
		actionGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(92, 255, 114)),
			ColorSequenceKeypoint.new(1, rgb(28, 196, 62)),
		})
		actionGrad.Parent = actionBtn

		local actionGloss = Instance.new("Frame")
		actionGloss.Name = "Gloss"
		actionGloss.AnchorPoint = Vector2.new(0.5, 0)
		actionGloss.Position = UDim2.new(0.5, 0, 0, 3)
		actionGloss.Size = UDim2.new(0.90, 0, 0.36, 0)
		actionGloss.BackgroundColor3 = Color3.new(1, 1, 1)
		actionGloss.BackgroundTransparency = 0.70
		actionGloss.BorderSizePixel = 0
		actionGloss.ZIndex = 7
		actionGloss.Parent = actionBtn
		addCorner(actionGloss, 8)

		local actionLbl = Instance.new("TextLabel")
		actionLbl.Name = "Label"
		actionLbl.Size = UDim2.new(0.90, 0, 0.84, 0)
		actionLbl.Position = UDim2.new(0.05, 0, 0.08, 0)
		actionLbl.BackgroundTransparency = 1
		actionLbl.Font = Enum.Font.FredokaOne
		actionLbl.Text = PickaxeConfig.FormatCash(cfg.Price)
		actionLbl.TextColor3 = Color3.new(1, 1, 1)
		actionLbl.TextScaled = true
		actionLbl.ZIndex = 8
		actionLbl.Parent = actionBtn
		addStroke(actionLbl, 3.2, rgb(14, 12, 24))

		local actionScale = Instance.new("UIScale")
		actionScale.Scale = 1
		actionScale.Parent = actionHolder

		-- Purchase flash overlay
		local flashOverlay = Instance.new("Frame")
		flashOverlay.Name = "PurchaseFlash"
		flashOverlay.Size = UDim2.fromScale(1, 1)
		flashOverlay.BackgroundColor3 = Color3.new(1, 1, 1)
		flashOverlay.BackgroundTransparency = 1
		flashOverlay.BorderSizePixel = 0
		flashOverlay.Visible = false
		flashOverlay.ZIndex = 12
		flashOverlay.Parent = card
		addCorner(flashOverlay, 20)

		local ref: CardRef = {
			Config = cfg,
			Root = card,
			CardScale = cardScale,
			CardStroke = cardStroke,
			StrokeGrad = strokeGrad,
			SheenGrad = sheenGrad,
			BaseStrokeColor = baseStrokeColor,
			BaseStrokeThickness = baseStrokeThickness,
			ShimmerSpeed = shimmerSpeed,
			FlashOverlay = flashOverlay,
			ActionHolder = actionHolder,
			ActionBevel = actionBevel,
			ActionBtn = actionBtn,
			ActionGrad = actionGrad,
			ActionLabel = actionLbl,
			ActionBasePos = actionBasePos,
			PreviewModel = preview,
			PreviewCenterOffset = centerOffset,
			PreviewBaseYaw = previewBaseYaw,
			Shaking = false,
		}
		table.insert(cardRefs, ref)
		cardRefsById[cfg.Id] = ref

		-- Smooth card hover pop + highlight
		card.MouseEnter:Connect(function()
			UISounds.PlayHover()
			TweenService:Create(cardScale, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.035 }):Play()
			if hasAnimatedBorder then
				TweenService:Create(cardStroke, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Thickness = baseStrokeThickness + 1.2,
				}):Play()
			else
				TweenService:Create(cardStroke, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Color = Color3.new(1, 1, 1),
				}):Play()
			end
		end)
		card.MouseLeave:Connect(function()
			TweenService:Create(cardScale, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
			if hasAnimatedBorder then
				TweenService:Create(cardStroke, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Thickness = baseStrokeThickness,
				}):Play()
			else
				TweenService:Create(cardStroke, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Color = baseStrokeColor,
				}):Play()
			end
		end)

		-- Tactile button hover & press-down micro-animations
		actionBtn.MouseEnter:Connect(function()
			UISounds.PlayHover()
			TweenService:Create(actionScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.04 }):Play()
		end)
		actionBtn.MouseLeave:Connect(function()
			TweenService:Create(actionScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
			TweenService:Create(actionBtn, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 0) }):Play()
		end)
		actionBtn.MouseButton1Down:Connect(function()
			TweenService:Create(actionBtn, TweenInfo.new(0.05, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 3) }):Play()
		end)
		actionBtn.MouseButton1Up:Connect(function()
			TweenService:Create(actionBtn, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 0) }):Play()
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
			-- Tactile pop feedback + immediate request
			UISounds.PlayClick()
			actionScale.Scale = 0.93
			TweenService:Create(actionScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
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
		local cardW = math.max(156, math.floor((availW - CARD_PAD_X * 2 - CARD_GAP * 3) / 3.22))
		for _, ref in cardRefs do
			ref.Root.Size = UDim2.new(0, cardW, 1, -12)
		end
		local totalW = CARD_PAD_X * 2 + 12 + (#cardRefs * cardW) + (math.max(0, #cardRefs - 1) * CARD_GAP)
		scrollFrame.CanvasSize = UDim2.fromOffset(totalW, 0)
	end
	scrollFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateCardSizes)

	-- =========================================================================
	-- "⚡ Speed" TAB VIEW: Full-bleed candy simulator "Walk Speed" upgrade panel
	-- =========================================================================
	local speedContainer = Instance.new("Frame")
	speedContainer.Name = "SpeedTabContainer"
	speedContainer.Size = UDim2.fromScale(1, 1)
	speedContainer.BackgroundTransparency = 1
	speedContainer.BorderSizePixel = 0
	speedContainer.ClipsDescendants = true
	speedContainer.Visible = false
	speedContainer.ZIndex = 3
	speedContainer.Parent = body

	-- Full-bleed candy background filling 100% under the pink header bar.
	-- Shifted up by 22px inside ClipsDescendants container so top edge is flush
	-- with the header divider while bottom corners match window's 22px UICorner.
	local speedBg = Instance.new("Frame")
	speedBg.Name = "CandyBackground"
	speedBg.Position = UDim2.fromOffset(0, -22)
	speedBg.Size = UDim2.new(1, 0, 1, 22)
	speedBg.BackgroundColor3 = Color3.new(1, 1, 1)
	speedBg.BorderSizePixel = 0
	speedBg.ClipsDescendants = true
	speedBg.ZIndex = 3
	speedBg.Parent = speedContainer
	addCorner(speedBg, 22)

	local speedBgGrad = Instance.new("UIGradient")
	speedBgGrad.Rotation = 90
	speedBgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(76, 242, 255)), -- #4CF2FF
		ColorSequenceKeypoint.new(1, rgb(26, 132, 255)), -- #1A84FF
	})
	speedBgGrad.Parent = speedBg

	-- Semi-transparent diagonal candy stripes across the full background
	addDiagonalStripes(speedBg, 28, 28, 54, 0.92)

	-- Soft top sheen below the header bar
	local speedTopSheen = Instance.new("Frame")
	speedTopSheen.Name = "TopSheen"
	speedTopSheen.Position = UDim2.fromOffset(0, 22)
	speedTopSheen.Size = UDim2.new(1, 0, 0.24, 0)
	speedTopSheen.BackgroundColor3 = Color3.new(1, 1, 1)
	speedTopSheen.BackgroundTransparency = 0.88
	speedTopSheen.BorderSizePixel = 0
	speedTopSheen.ZIndex = 4
	speedTopSheen.Parent = speedBg

	local speedSheenGrad = Instance.new("UIGradient")
	speedSheenGrad.Rotation = 90
	speedSheenGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	speedSheenGrad.Parent = speedTopSheen

	-- =========================================================================
	-- A) LEFT COLUMN (~42% width): Glowing emblem + 3D bolt + sparkles + level pill
	-- =========================================================================
	local speedLeftCol = Instance.new("Frame")
	speedLeftCol.Name = "LeftColumn"
	speedLeftCol.Position = UDim2.fromScale(0.02, 0.04)
	speedLeftCol.Size = UDim2.fromScale(0.42, 0.92)
	speedLeftCol.BackgroundTransparency = 1
	speedLeftCol.BorderSizePixel = 0
	speedLeftCol.ZIndex = 5
	speedLeftCol.Parent = speedContainer

	-- Soft outer ambient glow behind the emblem circle
	local speedOuterGlow = Instance.new("Frame")
	speedOuterGlow.Name = "OuterGlow"
	speedOuterGlow.AnchorPoint = Vector2.new(0.5, 0.5)
	speedOuterGlow.Position = UDim2.fromScale(0.5, 0.43)
	speedOuterGlow.Size = UDim2.fromScale(0.84, 0.84)
	speedOuterGlow.SizeConstraint = Enum.SizeConstraint.RelativeYY
	speedOuterGlow.BackgroundColor3 = Color3.new(1, 1, 1)
	speedOuterGlow.BackgroundTransparency = 0.84
	speedOuterGlow.BorderSizePixel = 0
	speedOuterGlow.ZIndex = 5
	speedOuterGlow.Parent = speedLeftCol
	addCorner(speedOuterGlow, 999)

	-- Main glowing candy emblem circle
	local speedEmblem = Instance.new("Frame")
	speedEmblem.Name = "EmblemCircle"
	speedEmblem.AnchorPoint = Vector2.new(0.5, 0.5)
	speedEmblem.Position = UDim2.fromScale(0.5, 0.43)
	speedEmblem.Size = UDim2.fromScale(0.71, 0.71)
	speedEmblem.SizeConstraint = Enum.SizeConstraint.RelativeYY
	speedEmblem.BackgroundColor3 = Color3.new(1, 1, 1)
	speedEmblem.BackgroundTransparency = 0.72
	speedEmblem.BorderSizePixel = 0
	speedEmblem.ZIndex = 6
	speedEmblem.Parent = speedLeftCol
	addCorner(speedEmblem, 999)
	local speedEmblemStroke = addBorderStroke(speedEmblem, 6, rgb(224, 252, 255))

	-- Inner highlight ring inside emblem for extra candy sheen
	local speedEmblemInner = Instance.new("Frame")
	speedEmblemInner.Name = "InnerHighlight"
	speedEmblemInner.AnchorPoint = Vector2.new(0.5, 0.5)
	speedEmblemInner.Position = UDim2.fromScale(0.5, 0.5)
	speedEmblemInner.Size = UDim2.fromScale(0.86, 0.86)
	speedEmblemInner.BackgroundColor3 = Color3.new(1, 1, 1)
	speedEmblemInner.BackgroundTransparency = 0.84
	speedEmblemInner.BorderSizePixel = 0
	speedEmblemInner.ZIndex = 6
	speedEmblemInner.Parent = speedEmblem
	addCorner(speedEmblemInner, 999)

	-- 3D candy running Speed Boots pair inside ViewportFrame
	local function createSpeedPreviewModel(): (Model, Vector3)
		local model = Instance.new("Model")
		model.Name = "SpeedBootsPreview"

		local function makePart(
			name: string,
			size: Vector3,
			cf: CFrame,
			color: Color3,
			material: Enum.Material,
			shape: Enum.PartType?
		): Part
			local p = Instance.new("Part")
			p.Name = name
			p.Shape = shape or Enum.PartType.Block
			p.Size = size
			p.CFrame = cf
			p.Color = color
			p.Material = material
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
			p.Parent = model
			return p
		end

		local bootRed = rgb(255, 52, 76)
		local bootRedDark = rgb(214, 24, 52)
		local bootGold = rgb(255, 212, 42)
		local soleWhite = rgb(252, 254, 255)
		local soleCyan = rgb(72, 238, 255)
		local wingWhite = rgb(250, 253, 255)
		local sparkYellow = rgb(255, 236, 54)
		local sparkWhite = rgb(255, 255, 236)

		-- Anchor part at model center so pivot/rotation feels balanced
		local rootAnchor = makePart("CenterAnchor", Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, 0, 0), bootGold, Enum.Material.SmoothPlastic)
		rootAnchor.Transparency = 1
		model.PrimaryPart = rootAnchor

		local function buildSingleBoot(prefix: string, baseCf: CFrame, wingSide: number)
			-- Chunky rounded white rubber sole (heel + mid + rounded toe)
			makePart(prefix .. "_SoleMid", Vector3.new(0.96, 0.34, 1.56), baseCf * CFrame.new(0, -0.58, -0.05), soleWhite, Enum.Material.SmoothPlastic)
			makePart(prefix .. "_SoleToe", Vector3.new(0.92, 0.34, 0.78), baseCf * CFrame.new(0, -0.57, 0.74), soleWhite, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			makePart(prefix .. "_SoleHeel", Vector3.new(0.94, 0.38, 0.68), baseCf * CFrame.new(0, -0.56, -0.78), soleWhite, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			-- Neon cyan midsole speed accent
			makePart(prefix .. "_SoleStripe", Vector3.new(1.00, 0.11, 1.66), baseCf * CFrame.new(0, -0.46, 0.0), soleCyan, Enum.Material.Neon)

			-- Rounded sporty red upper (heel, vamp, toe cap)
			makePart(prefix .. "_UpperMid", Vector3.new(0.86, 0.66, 1.24), baseCf * CFrame.new(0, -0.10, -0.10), bootRed, Enum.Material.SmoothPlastic)
			makePart(prefix .. "_ToeCap", Vector3.new(0.84, 0.56, 0.88), baseCf * CFrame.new(0, -0.18, 0.68), bootRed, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			makePart(prefix .. "_HeelCup", Vector3.new(0.88, 0.78, 0.72), baseCf * CFrame.new(0, 0.04, -0.68), bootRedDark, Enum.Material.SmoothPlastic, Enum.PartType.Ball)

			-- High-top ankle cuff + gold collar trim + tongue
			makePart(prefix .. "_AnkleCuff", Vector3.new(0.84, 0.68, 0.82), baseCf * CFrame.new(0, 0.42, -0.46), bootRed, Enum.Material.SmoothPlastic)
			makePart(prefix .. "_CollarPad", Vector3.new(0.92, 0.22, 0.90), baseCf * CFrame.new(0, 0.76, -0.46), bootGold, Enum.Material.SmoothPlastic)
			makePart(prefix .. "_CollarHole", Vector3.new(0.62, 0.10, 0.60), baseCf * CFrame.new(0, 0.84, -0.46), rgb(44, 18, 28), Enum.Material.SmoothPlastic)
			makePart(
				prefix .. "_Tongue",
				Vector3.new(0.56, 0.54, 0.22),
				baseCf * CFrame.new(0, 0.46, -0.02) * CFrame.Angles(math.rad(-22), 0, 0),
				bootGold,
				Enum.Material.SmoothPlastic
			)
			-- Gold pull-tab on back of heel
			makePart(
				prefix .. "_HeelTab",
				Vector3.new(0.24, 0.34, 0.18),
				baseCf * CFrame.new(0, 0.78, -0.90) * CFrame.Angles(math.rad(22), 0, 0),
				bootGold,
				Enum.Material.Neon
			)

			-- Side neon gold speed chevron stripes on both sides
			for _, s in { -1, 1 } do
				makePart(
					prefix .. "_SideBolt_" .. (if s < 0 then "L" else "R"),
					Vector3.new(0.08, 0.20, 0.92),
					baseCf * CFrame.new(s * 0.44, -0.08, 0.06) * CFrame.Angles(math.rad(-14), 0, 0),
					bootGold,
					Enum.Material.Neon
				)
			end

			-- Crisp white sporty shoelaces (3 bars across the vamp)
			local lacePositions = {
				{ y = 0.26, z = 0.12, w = 0.64 },
				{ y = 0.16, z = 0.34, w = 0.68 },
				{ y = 0.06, z = 0.56, w = 0.66 },
			}
			for lIdx, lp in lacePositions do
				makePart(
					prefix .. "_Lace_" .. tostring(lIdx),
					Vector3.new(lp.w, 0.10, 0.12),
					baseCf * CFrame.new(0, lp.y, lp.z) * CFrame.Angles(math.rad(24), 0, 0),
					soleWhite,
					Enum.Material.SmoothPlastic
				)
			end

			-- Small white candy speed wing on the outer ankle (3 swept-back feathers + gold clasp)
			makePart(
				prefix .. "_WingClasp",
				Vector3.new(0.16, 0.36, 0.26),
				baseCf * CFrame.new(wingSide * 0.47, 0.32, -0.50),
				bootGold,
				Enum.Material.SmoothPlastic
			)
			local feathers = {
				{ y = 0.52, z = -0.84, len = 0.78, h = 0.22, rotX = 18, rotY = 18 },
				{ y = 0.34, z = -0.80, len = 0.64, h = 0.20, rotX = 6, rotY = 20 },
				{ y = 0.18, z = -0.74, len = 0.48, h = 0.18, rotX = -6, rotY = 22 },
			}
			for fIdx, f in feathers do
				local fCf = baseCf
					* CFrame.new(wingSide * (0.56 + fIdx * 0.03), f.y, f.z)
					* CFrame.Angles(math.rad(f.rotX), wingSide * math.rad(-f.rotY), wingSide * math.rad(-14))
				makePart(
					prefix .. "_Wing_" .. tostring(fIdx),
					Vector3.new(0.14, f.h, f.len),
					fCf,
					wingWhite,
					Enum.Material.SmoothPlastic
				)
				makePart(
					prefix .. "_WingTip_" .. tostring(fIdx),
					Vector3.new(0.16, f.h * 0.45, f.len * 0.55),
					fCf * CFrame.new(0, f.h * 0.2, -f.len * 0.16),
					soleCyan,
					Enum.Material.Neon
				)
			end
		end

		-- Dynamic mid-stride pair of Speed Boots (facing +Z/+X slightly for a hero 3D silhouette)
		local leftBootCf = CFrame.new(-0.72, 0.14, 0.24) * CFrame.Angles(math.rad(-12), math.rad(14), math.rad(4))
		local rightBootCf = CFrame.new(0.72, -0.14, -0.26) * CFrame.Angles(math.rad(16), math.rad(-10), math.rad(-5))
		buildSingleBoot("LeftBoot", leftBootCf, -1)
		buildSingleBoot("RightBoot", rightBootCf, 1)

		-- Floating yellow & white neon speed sparkles around the boots
		local sparkSpecs = {
			{ name = "Spark1", pos = Vector3.new(-1.42, 0.92, 0.35), sz = 0.24, color = sparkYellow },
			{ name = "Spark2", pos = Vector3.new(1.46, 0.78, -0.22), sz = 0.20, color = sparkWhite },
			{ name = "Spark3", pos = Vector3.new(1.32, -0.82, 0.48), sz = 0.22, color = sparkYellow },
			{ name = "Spark4", pos = Vector3.new(-1.26, -0.68, -0.52), sz = 0.18, color = soleCyan },
			{ name = "Spark5", pos = Vector3.new(0.08, 1.16, -0.35), sz = 0.20, color = sparkYellow },
		}
		for _, sp in sparkSpecs do
			makePart(
				sp.name,
				Vector3.new(sp.sz, sp.sz, sp.sz),
				CFrame.new(sp.pos) * CFrame.Angles(math.rad(45), math.rad(45), 0),
				sp.color,
				Enum.Material.Neon
			)
		end

		local bbCf = model:GetBoundingBox()
		local centerOffset = model:GetPivot():ToObjectSpace(bbCf).Position
		return model, centerOffset
	end

	local speedViewport = Instance.new("ViewportFrame")
	speedViewport.Name = "SpeedViewport"
	speedViewport.AnchorPoint = Vector2.new(0.5, 0.5)
	speedViewport.Position = UDim2.fromScale(0.5, 0.5)
	speedViewport.Size = UDim2.fromScale(1.18, 1.18)
	speedViewport.BackgroundTransparency = 1
	speedViewport.BorderSizePixel = 0
	speedViewport.Ambient = rgb(236, 242, 255)
	speedViewport.LightColor = rgb(255, 254, 248)
	speedViewport.LightDirection = Vector3.new(-0.8, -1, -0.9)
	speedViewport.ZIndex = 7
	speedViewport.Parent = speedEmblem

	local speedCam = Instance.new("Camera")
	speedCam.FieldOfView = 36
	speedCam.CFrame = CFrame.lookAt(Vector3.new(0, 0.75, 5.85), Vector3.new(0, 0, 0))
	speedCam.Parent = speedViewport
	speedViewport.CurrentCamera = speedCam

	local speedPreviewModel, speedPreviewCenterOffset = createSpeedPreviewModel()
	speedPreviewModel.Parent = speedViewport
	speedPreviewModel:PivotTo(CFrame.Angles(math.rad(12), math.rad(28), math.rad(-5)) * CFrame.new(-speedPreviewCenterOffset))

	-- 4 decorative UI sparkles around the emblem (yellow & white)
	type SparkleRef = { Scale: UIScale, Phase: number }
	local speedSparkles: { SparkleRef } = {}
	local sparkleSpecs = {
		{ pos = UDim2.fromScale(0.12, 0.15), size = 0.125, color = rgb(255, 236, 72), phase = 0.0, rot = -12 },
		{ pos = UDim2.fromScale(0.87, 0.19), size = 0.105, color = Color3.new(1, 1, 1), phase = 1.6, rot = 14 },
		{ pos = UDim2.fromScale(0.14, 0.67), size = 0.095, color = Color3.new(1, 1, 1), phase = 3.1, rot = 10 },
		{ pos = UDim2.fromScale(0.86, 0.66), size = 0.120, color = rgb(255, 236, 72), phase = 4.5, rot = -10 },
	}
	for idx, sp in sparkleSpecs do
		local spark = Instance.new("TextLabel")
		spark.Name = "Sparkle_" .. tostring(idx)
		spark.AnchorPoint = Vector2.new(0.5, 0.5)
		spark.Position = sp.pos
		spark.Size = UDim2.fromScale(sp.size, sp.size)
		spark.SizeConstraint = Enum.SizeConstraint.RelativeYY
		spark.Rotation = sp.rot
		spark.BackgroundTransparency = 1
		spark.Font = Enum.Font.FredokaOne
		spark.Text = "✨"
		spark.TextColor3 = sp.color
		spark.TextScaled = true
		spark.ZIndex = 8
		spark.Parent = speedLeftCol
		addStroke(spark, 2.2, rgb(14, 18, 30))

		local spScale = Instance.new("UIScale")
		spScale.Scale = 1
		spScale.Parent = spark
		table.insert(speedSparkles, { Scale = spScale, Phase = sp.phase })
	end

	-- Candy level capsule beneath the emblem circle
	local speedLevelPill = Instance.new("Frame")
	speedLevelPill.Name = "LevelCapsule"
	speedLevelPill.AnchorPoint = Vector2.new(0.5, 1)
	speedLevelPill.Position = UDim2.fromScale(0.5, 0.965)
	speedLevelPill.Size = UDim2.fromScale(0.84, 0.145)
	speedLevelPill.BackgroundColor3 = rgb(16, 32, 68)
	speedLevelPill.BorderSizePixel = 0
	speedLevelPill.ZIndex = 7
	speedLevelPill.Parent = speedLeftCol
	addCorner(speedLevelPill, 999)
	addBorderStroke(speedLevelPill, 4.2, rgb(11, 13, 18))

	local speedLevelPillGloss = Instance.new("Frame")
	speedLevelPillGloss.Name = "Gloss"
	speedLevelPillGloss.AnchorPoint = Vector2.new(0.5, 0)
	speedLevelPillGloss.Position = UDim2.new(0.5, 0, 0, 3)
	speedLevelPillGloss.Size = UDim2.new(0.84, 0, 0.30, 0)
	speedLevelPillGloss.BackgroundColor3 = Color3.new(1, 1, 1)
	speedLevelPillGloss.BackgroundTransparency = 0.86
	speedLevelPillGloss.BorderSizePixel = 0
	speedLevelPillGloss.ZIndex = 8
	speedLevelPillGloss.Parent = speedLevelPill
	addCorner(speedLevelPillGloss, 999)

	local function addTextGradient(parent: TextLabel, topColor: Color3, bottomColor: Color3): UIGradient
		local grad = Instance.new("UIGradient")
		grad.Rotation = 90
		grad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, topColor),
			ColorSequenceKeypoint.new(1, bottomColor),
		})
		grad.Parent = parent
		return grad
	end

	local speedLevelLbl = Instance.new("TextLabel")
	speedLevelLbl.Name = "LevelText"
	speedLevelLbl.Size = UDim2.new(0.90, 0, 0.84, 0)
	speedLevelLbl.Position = UDim2.new(0.05, 0, 0.08, 0)
	speedLevelLbl.BackgroundTransparency = 1
	speedLevelLbl.Font = Enum.Font.FredokaOne
	speedLevelLbl.Text = "⭐ LEVEL 0 / 10"
	speedLevelLbl.TextColor3 = Color3.new(1, 1, 1)
	speedLevelLbl.TextScaled = true
	speedLevelLbl.ZIndex = 9
	speedLevelLbl.Parent = speedLevelPill
	addStroke(speedLevelLbl, 4.4, rgb(8, 10, 16))
	local speedLevelGrad = addTextGradient(speedLevelLbl, rgb(255, 254, 210), rgb(255, 194, 34))

	local speedLevelConstraint = Instance.new("UITextSizeConstraint")
	speedLevelConstraint.MaxTextSize = 24
	speedLevelConstraint.MinTextSize = 12
	speedLevelConstraint.Parent = speedLevelLbl

	-- =========================================================================
	-- B) RIGHT COLUMN (~54% width): Title, Stat Capsule, 10-Seg Bar, 3D Buy Button
	-- =========================================================================
	local speedRightCol = Instance.new("Frame")
	speedRightCol.Name = "RightColumn"
	speedRightCol.Position = UDim2.fromScale(0.445, 0.05)
	speedRightCol.Size = UDim2.fromScale(0.535, 0.90)
	speedRightCol.BackgroundTransparency = 1
	speedRightCol.BorderSizePixel = 0
	speedRightCol.ZIndex = 5
	speedRightCol.Parent = speedContainer

	-- 1. Title & Subtitle
	local speedTitleLbl = Instance.new("TextLabel")
	speedTitleLbl.Name = "SpeedTitle"
	speedTitleLbl.Position = UDim2.fromScale(0, 0.0)
	speedTitleLbl.Size = UDim2.fromScale(1, 0.165)
	speedTitleLbl.BackgroundTransparency = 1
	speedTitleLbl.Font = Enum.Font.FredokaOne
	speedTitleLbl.Text = "⚡ Walk Speed"
	speedTitleLbl.TextColor3 = Color3.new(1, 1, 1)
	speedTitleLbl.TextScaled = true
	speedTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
	speedTitleLbl.ZIndex = 6
	speedTitleLbl.Parent = speedRightCol
	addStroke(speedTitleLbl, 5.2, rgb(8, 10, 16))
	addTextGradient(speedTitleLbl, rgb(255, 255, 255), rgb(255, 236, 128))

	local speedTitleConstraint = Instance.new("UITextSizeConstraint")
	speedTitleConstraint.MaxTextSize = 46
	speedTitleConstraint.MinTextSize = 20
	speedTitleConstraint.Parent = speedTitleLbl

	local speedSubtitleLbl = Instance.new("TextLabel")
	speedSubtitleLbl.Name = "SpeedSubtitle"
	speedSubtitleLbl.Position = UDim2.fromScale(0.01, 0.16)
	speedSubtitleLbl.Size = UDim2.fromScale(0.99, 0.08)
	speedSubtitleLbl.BackgroundTransparency = 1
	speedSubtitleLbl.Font = Enum.Font.FredokaOne
	speedSubtitleLbl.Text = "Run faster across the map!"
	speedSubtitleLbl.TextColor3 = Color3.new(1, 1, 1)
	speedSubtitleLbl.TextScaled = true
	speedSubtitleLbl.TextXAlignment = Enum.TextXAlignment.Left
	speedSubtitleLbl.ZIndex = 6
	speedSubtitleLbl.Parent = speedRightCol
	addStroke(speedSubtitleLbl, 4.2, rgb(8, 10, 16))
	addTextGradient(speedSubtitleLbl, rgb(255, 255, 255), rgb(164, 244, 255))

	local speedSubConstraint = Instance.new("UITextSizeConstraint")
	speedSubConstraint.MaxTextSize = 22
	speedSubConstraint.MinTextSize = 12
	speedSubConstraint.Parent = speedSubtitleLbl

	-- 2. Candy Stat Comparison Capsule ("100% >>> 110%" / "🔥 200% MAX!")
	local speedStatCapsule = Instance.new("Frame")
	speedStatCapsule.Name = "StatCapsule"
	speedStatCapsule.Position = UDim2.fromScale(0, 0.275)
	speedStatCapsule.Size = UDim2.fromScale(1, 0.235)
	speedStatCapsule.BackgroundColor3 = rgb(14, 34, 78)
	speedStatCapsule.BackgroundTransparency = 0.22
	speedStatCapsule.BorderSizePixel = 0
	speedStatCapsule.ZIndex = 6
	speedStatCapsule.Parent = speedRightCol
	addCorner(speedStatCapsule, 14)
	addBorderStroke(speedStatCapsule, 4, rgb(11, 13, 18))

	local speedStatGloss = Instance.new("Frame")
	speedStatGloss.Name = "Gloss"
	speedStatGloss.AnchorPoint = Vector2.new(0.5, 0)
	speedStatGloss.Position = UDim2.new(0.5, 0, 0, 4)
	speedStatGloss.Size = UDim2.new(0.95, 0, 0.30, 0)
	speedStatGloss.BackgroundColor3 = Color3.new(1, 1, 1)
	speedStatGloss.BackgroundTransparency = 0.88
	speedStatGloss.BorderSizePixel = 0
	speedStatGloss.ZIndex = 7
	speedStatGloss.Parent = speedStatCapsule
	addCorner(speedStatGloss, 10)

	local speedCurStatLbl = Instance.new("TextLabel")
	speedCurStatLbl.Name = "CurrentSpeed"
	speedCurStatLbl.Position = UDim2.fromScale(0.03, 0.08)
	speedCurStatLbl.Size = UDim2.fromScale(0.35, 0.84)
	speedCurStatLbl.BackgroundTransparency = 1
	speedCurStatLbl.Font = Enum.Font.FredokaOne
	speedCurStatLbl.Text = "100%"
	speedCurStatLbl.TextColor3 = Color3.new(1, 1, 1)
	speedCurStatLbl.TextScaled = true
	speedCurStatLbl.ZIndex = 8
	speedCurStatLbl.Parent = speedStatCapsule
	addStroke(speedCurStatLbl, 4.8, rgb(8, 10, 16))
	addTextGradient(speedCurStatLbl, rgb(255, 255, 255), rgb(156, 238, 255))

	local speedCurLimit = Instance.new("UITextSizeConstraint")
	speedCurLimit.MaxTextSize = 42
	speedCurLimit.MinTextSize = 18
	speedCurLimit.Parent = speedCurStatLbl

	local speedArrowLbl = Instance.new("TextLabel")
	speedArrowLbl.Name = "Arrow"
	speedArrowLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	speedArrowLbl.Position = UDim2.fromScale(0.5, 0.5)
	speedArrowLbl.Size = UDim2.fromScale(0.22, 0.72)
	speedArrowLbl.BackgroundTransparency = 1
	speedArrowLbl.Font = Enum.Font.FredokaOne
	speedArrowLbl.Text = ">>>"
	speedArrowLbl.TextColor3 = Color3.new(1, 1, 1)
	speedArrowLbl.TextScaled = true
	speedArrowLbl.ZIndex = 8
	speedArrowLbl.Parent = speedStatCapsule
	addStroke(speedArrowLbl, 4.6, rgb(8, 10, 16))
	addTextGradient(speedArrowLbl, rgb(255, 252, 168), rgb(255, 178, 26))

	local speedArrowLimit = Instance.new("UITextSizeConstraint")
	speedArrowLimit.MaxTextSize = 36
	speedArrowLimit.MinTextSize = 16
	speedArrowLimit.Parent = speedArrowLbl

	local speedArrowScale = Instance.new("UIScale")
	speedArrowScale.Scale = 1
	speedArrowScale.Parent = speedArrowLbl

	local speedNextStatLbl = Instance.new("TextLabel")
	speedNextStatLbl.Name = "NextSpeed"
	speedNextStatLbl.Position = UDim2.fromScale(0.62, 0.08)
	speedNextStatLbl.Size = UDim2.fromScale(0.35, 0.84)
	speedNextStatLbl.BackgroundTransparency = 1
	speedNextStatLbl.Font = Enum.Font.FredokaOne
	speedNextStatLbl.Text = "110%"
	speedNextStatLbl.TextColor3 = Color3.new(1, 1, 1)
	speedNextStatLbl.TextScaled = true
	speedNextStatLbl.ZIndex = 8
	speedNextStatLbl.Parent = speedStatCapsule
	addStroke(speedNextStatLbl, 4.8, rgb(8, 10, 16))
	addTextGradient(speedNextStatLbl, rgb(224, 255, 224), rgb(52, 255, 92))

	local speedNextLimit = Instance.new("UITextSizeConstraint")
	speedNextLimit.MaxTextSize = 42
	speedNextLimit.MinTextSize = 18
	speedNextLimit.Parent = speedNextStatLbl

	local speedMaxStatLbl = Instance.new("TextLabel")
	speedMaxStatLbl.Name = "MaxSpeedStat"
	speedMaxStatLbl.Position = UDim2.fromScale(0.04, 0.08)
	speedMaxStatLbl.Size = UDim2.fromScale(0.92, 0.84)
	speedMaxStatLbl.BackgroundTransparency = 1
	speedMaxStatLbl.Font = Enum.Font.FredokaOne
	speedMaxStatLbl.Text = "🔥 200% MAX!"
	speedMaxStatLbl.TextColor3 = Color3.new(1, 1, 1)
	speedMaxStatLbl.TextScaled = true
	speedMaxStatLbl.Visible = false
	speedMaxStatLbl.ZIndex = 8
	speedMaxStatLbl.Parent = speedStatCapsule
	addStroke(speedMaxStatLbl, 5.0, rgb(8, 10, 16))
	addTextGradient(speedMaxStatLbl, rgb(255, 254, 198), rgb(255, 174, 28))

	local speedMaxLimit = Instance.new("UITextSizeConstraint")
	speedMaxLimit.MaxTextSize = 42
	speedMaxLimit.MinTextSize = 18
	speedMaxLimit.Parent = speedMaxStatLbl

	-- 3. 10-Segment Candy Progress Bar
	local speedProgressBar = Instance.new("Frame")
	speedProgressBar.Name = "ProgressBar"
	speedProgressBar.Position = UDim2.fromScale(0, 0.55)
	speedProgressBar.Size = UDim2.fromScale(1, 0.13)
	speedProgressBar.BackgroundColor3 = rgb(14, 24, 48)
	speedProgressBar.BackgroundTransparency = 0.14
	speedProgressBar.BorderSizePixel = 0
	speedProgressBar.ZIndex = 6
	speedProgressBar.Parent = speedRightCol
	addCorner(speedProgressBar, 11)
	addBorderStroke(speedProgressBar, 3.8, rgb(11, 13, 18))

	local speedProgPad = Instance.new("UIPadding")
	speedProgPad.PaddingLeft = UDim.new(0, 6)
	speedProgPad.PaddingRight = UDim.new(0, 6)
	speedProgPad.PaddingTop = UDim.new(0, 5)
	speedProgPad.PaddingBottom = UDim.new(0, 5)
	speedProgPad.Parent = speedProgressBar

	type SegmentRef = { Frame: Frame, Grad: UIGradient, Gloss: Frame }
	local speedSegments: { SegmentRef } = {}
	local segCount = SpeedConfig.MAX_LEVEL
	local segGap = 0.012
	local segWidth = (1 - (segCount - 1) * segGap) / segCount

	for i = 1, segCount do
		local seg = Instance.new("Frame")
		seg.Name = "Segment_" .. tostring(i)
		seg.Position = UDim2.fromScale((i - 1) * (segWidth + segGap), 0)
		seg.Size = UDim2.fromScale(segWidth, 1)
		seg.BackgroundColor3 = Color3.new(1, 1, 1)
		seg.BorderSizePixel = 0
		seg.ZIndex = 7
		seg.Parent = speedProgressBar
		addCorner(seg, 6)
		addBorderStroke(seg, 2.2, rgb(11, 13, 18))

		local segGrad = Instance.new("UIGradient")
		segGrad.Rotation = 90
		segGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(24, 52, 104)),
			ColorSequenceKeypoint.new(1, rgb(14, 32, 68)),
		})
		segGrad.Parent = seg

		local segGloss = Instance.new("Frame")
		segGloss.Name = "Gloss"
		segGloss.AnchorPoint = Vector2.new(0.5, 0)
		segGloss.Position = UDim2.new(0.5, 0, 0, 2)
		segGloss.Size = UDim2.new(0.84, 0, 0.34, 0)
		segGloss.BackgroundColor3 = Color3.new(1, 1, 1)
		segGloss.BackgroundTransparency = 0.72
		segGloss.BorderSizePixel = 0
		segGloss.Visible = false
		segGloss.ZIndex = 8
		segGloss.Parent = seg
		addCorner(segGloss, 4)

		table.insert(speedSegments, { Frame = seg, Grad = segGrad, Gloss = segGloss })
	end

	-- 4. Big Chunky 3D Candy Buy Button (full width of right column)
	local speedBuyBasePos = UDim2.fromScale(0.5, 0.985)
	local speedBuyHolder = Instance.new("Frame")
	speedBuyHolder.Name = "BuyButtonHolder"
	speedBuyHolder.AnchorPoint = Vector2.new(0.5, 1)
	speedBuyHolder.Position = speedBuyBasePos
	speedBuyHolder.Size = UDim2.fromScale(1, 0.245)
	speedBuyHolder.BackgroundTransparency = 1
	speedBuyHolder.BorderSizePixel = 0
	speedBuyHolder.ZIndex = 6
	speedBuyHolder.Parent = speedRightCol

	local speedBuyBevel = Instance.new("Frame")
	speedBuyBevel.Name = "Bevel"
	speedBuyBevel.Position = UDim2.fromOffset(0, 5)
	speedBuyBevel.Size = UDim2.new(1, 0, 1, -5)
	speedBuyBevel.BackgroundColor3 = rgb(14, 132, 34)
	speedBuyBevel.BorderSizePixel = 0
	speedBuyBevel.ZIndex = 6
	speedBuyBevel.Parent = speedBuyHolder
	addCorner(speedBuyBevel, 14)
	addBorderStroke(speedBuyBevel, 4.5, rgb(11, 13, 18))

	local speedBuyBtn = Instance.new("TextButton")
	speedBuyBtn.Name = "SpeedBuyButton"
	speedBuyBtn.Position = UDim2.fromOffset(0, 0)
	speedBuyBtn.Size = UDim2.new(1, 0, 1, -5)
	speedBuyBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	speedBuyBtn.BorderSizePixel = 0
	speedBuyBtn.AutoButtonColor = false
	speedBuyBtn.Text = ""
	speedBuyBtn.ZIndex = 7
	speedBuyBtn.Parent = speedBuyHolder
	addCorner(speedBuyBtn, 14)
	addBorderStroke(speedBuyBtn, 4.5, rgb(11, 13, 18))

	local speedBuyGrad = Instance.new("UIGradient")
	speedBuyGrad.Rotation = 90
	speedBuyGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(92, 255, 106)), -- #5CFF6A
		ColorSequenceKeypoint.new(1, rgb(24, 201, 56)), -- #18C938
	})
	speedBuyGrad.Parent = speedBuyBtn

	local speedBuyGloss = Instance.new("Frame")
	speedBuyGloss.Name = "Gloss"
	speedBuyGloss.AnchorPoint = Vector2.new(0.5, 0)
	speedBuyGloss.Position = UDim2.new(0.5, 0, 0, 4)
	speedBuyGloss.Size = UDim2.new(0.94, 0, 0.34, 0)
	speedBuyGloss.BackgroundColor3 = Color3.new(1, 1, 1)
	speedBuyGloss.BackgroundTransparency = 0.72
	speedBuyGloss.BorderSizePixel = 0
	speedBuyGloss.ZIndex = 8
	speedBuyGloss.Parent = speedBuyBtn
	addCorner(speedBuyGloss, 10)

	local speedBuyLbl = Instance.new("TextLabel")
	speedBuyLbl.Name = "Label"
	speedBuyLbl.Size = UDim2.new(0.92, 0, 0.80, 0)
	speedBuyLbl.Position = UDim2.new(0.04, 0, 0.10, 0)
	speedBuyLbl.BackgroundTransparency = 1
	speedBuyLbl.Font = Enum.Font.FredokaOne
	speedBuyLbl.Text = "💵 $500"
	speedBuyLbl.TextColor3 = Color3.new(1, 1, 1)
	speedBuyLbl.TextScaled = true
	speedBuyLbl.ZIndex = 9
	speedBuyLbl.Parent = speedBuyBtn
	addStroke(speedBuyLbl, 4.8, rgb(8, 10, 16))
	addTextGradient(speedBuyLbl, rgb(255, 255, 255), rgb(255, 244, 174))

	local speedBuyTextLimit = Instance.new("UITextSizeConstraint")
	speedBuyTextLimit.MaxTextSize = 36
	speedBuyTextLimit.MinTextSize = 18
	speedBuyTextLimit.Parent = speedBuyLbl

	local speedBuyScale = Instance.new("UIScale")
	speedBuyScale.Scale = 1
	speedBuyScale.Parent = speedBuyHolder

	local speedShaking = false
	local function shakeSpeedButton()
		if speedShaking then
			return
		end
		speedShaking = true
		UISounds.PlayError()
		task.spawn(function()
			local offsets = { -9, 9, -6, 6, -3, 0 }
			for _, dx in offsets do
				if not speedBuyHolder.Parent then
					break
				end
				TweenService:Create(
					speedBuyHolder,
					TweenInfo.new(0.045, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Position = UDim2.new(speedBuyBasePos.X.Scale, speedBuyBasePos.X.Offset + dx, speedBuyBasePos.Y.Scale, speedBuyBasePos.Y.Offset) }
				):Play()
				task.wait(0.045)
			end
			if speedBuyHolder.Parent then
				speedBuyHolder.Position = speedBuyBasePos
			end
			speedShaking = false
		end)
	end

	local function refreshSpeedCard()
		local cash = cashValue.Value
		local lvl = SpeedConfig.ClampLevel(speedLevel)
		local isMax = lvl >= SpeedConfig.MAX_LEVEL
		local curPct = SpeedConfig.GetPercent(lvl)

		-- Update 10-segment candy progress bar
		for i, seg in speedSegments do
			local filled = i <= lvl
			seg.Gloss.Visible = filled
			if filled then
				if isMax then
					seg.Grad.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, rgb(255, 242, 108)),
						ColorSequenceKeypoint.new(1, rgb(255, 178, 32)),
					})
				else
					seg.Grad.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, rgb(255, 212, 59)), -- #FFD43B
						ColorSequenceKeypoint.new(1, rgb(92, 255, 106)), -- #5CFF6A
					})
				end
			else
				seg.Grad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(24, 52, 104)),
					ColorSequenceKeypoint.new(1, rgb(14, 32, 68)),
				})
			end
		end

		if isMax then
			speedBgGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 226, 89)), -- #FFE259
				ColorSequenceKeypoint.new(1, rgb(255, 140, 36)), -- #FF8C24
			})
			speedEmblemStroke.Color = rgb(255, 246, 186)
			speedLevelPill.BackgroundColor3 = rgb(72, 36, 10)
			speedLevelLbl.Text = "👑 MAX LEVEL"
			speedLevelLbl.TextColor3 = Color3.new(1, 1, 1)
			speedLevelGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 255, 224)),
				ColorSequenceKeypoint.new(1, rgb(255, 214, 68)),
			})

			speedStatCapsule.BackgroundColor3 = rgb(78, 36, 10)
			speedCurStatLbl.Visible = false
			speedArrowLbl.Visible = false
			speedNextStatLbl.Visible = false
			speedMaxStatLbl.Visible = true
			speedMaxStatLbl.Text = string.format("🔥 %d%% MAX!", curPct)

			speedBuyLbl.Text = "✨ MAXED OUT ✨"
			speedBuyLbl.TextColor3 = Color3.new(1, 1, 1)
			speedBuyGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 226, 89)), -- #FFE259
				ColorSequenceKeypoint.new(1, rgb(255, 140, 36)), -- #FF8C24
			})
			speedBuyBevel.BackgroundColor3 = rgb(166, 92, 10)
		else
			local nextPct = SpeedConfig.GetPercent(lvl + 1)
			local price = SpeedConfig.GetNextPrice(lvl) or 0

			speedBgGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(76, 242, 255)), -- #4CF2FF
				ColorSequenceKeypoint.new(1, rgb(26, 132, 255)), -- #1A84FF
			})
			speedEmblemStroke.Color = rgb(224, 252, 255)
			speedLevelPill.BackgroundColor3 = rgb(16, 32, 68)
			speedLevelLbl.Text = string.format("⭐ LEVEL %d / %d", lvl, SpeedConfig.MAX_LEVEL)
			speedLevelLbl.TextColor3 = Color3.new(1, 1, 1)
			speedLevelGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 254, 210)),
				ColorSequenceKeypoint.new(1, rgb(255, 194, 34)),
			})

			speedStatCapsule.BackgroundColor3 = rgb(14, 34, 78)
			speedCurStatLbl.Visible = true
			speedArrowLbl.Visible = true
			speedNextStatLbl.Visible = true
			speedMaxStatLbl.Visible = false
			speedCurStatLbl.Text = string.format("%d%%", curPct)
			speedNextStatLbl.Text = string.format("%d%%", nextPct)

			speedBuyLbl.Text = "💵 " .. SpeedConfig.FormatCash(price)
			speedBuyLbl.TextColor3 = Color3.new(1, 1, 1)

			if cash >= price then
				speedBuyGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(92, 255, 106)), -- #5CFF6A
					ColorSequenceKeypoint.new(1, rgb(24, 201, 56)), -- #18C938
				})
				speedBuyBevel.BackgroundColor3 = rgb(14, 132, 34)
			else
				speedBuyGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(255, 94, 108)), -- #FF5E6C
					ColorSequenceKeypoint.new(1, rgb(214, 28, 44)), -- #D61C2C
				})
				speedBuyBevel.BackgroundColor3 = rgb(140, 14, 24)
			end
		end
	end

	speedBuyBtn.MouseEnter:Connect(function()
		if speedLevel >= SpeedConfig.MAX_LEVEL then
			return
		end
		UISounds.PlayHover()
		TweenService:Create(speedBuyScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.04 }):Play()
	end)
	speedBuyBtn.MouseLeave:Connect(function()
		TweenService:Create(speedBuyScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		TweenService:Create(speedBuyBtn, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 0) }):Play()
	end)
	speedBuyBtn.MouseButton1Down:Connect(function()
		if speedLevel >= SpeedConfig.MAX_LEVEL then
			return
		end
		TweenService:Create(speedBuyBtn, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 4) }):Play()
	end)
	speedBuyBtn.MouseButton1Up:Connect(function()
		TweenService:Create(speedBuyBtn, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 0) }):Play()
	end)
	speedBuyBtn.Activated:Connect(function()
		if speedLevel >= SpeedConfig.MAX_LEVEL then
			return
		end
		local price = SpeedConfig.GetNextPrice(speedLevel)
		if not price then
			return
		end
		if cashValue.Value < price then
			shakeSpeedButton()
			local missing = math.max(1, math.ceil(price - cashValue.Value))
			CandyNotify.Show(string.format('💸 Need <font color="#FF5A68">%s</font> more Cash!', SpeedConfig.FormatCash(missing)))
			return
		end
		UISounds.PlayClick()
		speedBuyScale.Scale = 0.95
		TweenService:Create(speedBuyScale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		buySpeedRemote:FireServer()
	end)

	-- Tab switching visuals & visibility
	local function refreshTabs()
		local pickaxesActive = activeTab == "Pickaxes"
		scrollFrame.Visible = pickaxesActive
		speedContainer.Visible = not pickaxesActive

		local activeGrad = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 232, 76)),
			ColorSequenceKeypoint.new(1, rgb(242, 174, 24)),
		})
		local inactiveGrad = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(104, 42, 148)),
			ColorSequenceKeypoint.new(1, rgb(68, 24, 102)),
		})

		if pickaxesActive then
			pickaxesTabGrad.Color = activeGrad
			pickaxesTabLbl.TextColor3 = Color3.new(1, 1, 1)
			speedTabGrad.Color = inactiveGrad
			speedTabLbl.TextColor3 = rgb(230, 214, 245)
		else
			speedTabGrad.Color = activeGrad
			speedTabLbl.TextColor3 = Color3.new(1, 1, 1)
			pickaxesTabGrad.Color = inactiveGrad
			pickaxesTabLbl.TextColor3 = rgb(230, 214, 245)
		end
	end

	pickaxesTabBtn.Activated:Connect(function()
		if activeTab == "Pickaxes" then
			return
		end
		UISounds.PlayTab()
		activeTab = "Pickaxes"
		refreshTabs()
		updateCardSizes()
	end)

	speedTabBtn.Activated:Connect(function()
		if activeTab == "Speed" then
			return
		end
		UISounds.PlayTab()
		activeTab = "Speed"
		refreshTabs()
		refreshSpeedCard()
	end)

	local function refreshAll()
		refreshCards()
		refreshSpeedCard()
	end

	-- Open / Close animations (Back scale-in / Quad scale-out)
	local isOpen = false
	local dismissedUntilExit = false
	local activeTween: Tween? = nil
	local shopSpinStartTime = os.clock()

	local function openShop()
		if isOpen then
			return
		end
		isOpen = true
		shopSpinStartTime = os.clock()
		UISounds.PlayOpen()
		if activeTween then
			activeTween:Cancel()
		end
		refreshTabs()
		refreshAll()
		backdrop.Visible = true
		backdrop.BackgroundTransparency = 1
		TweenService:Create(backdrop, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0.52,
		}):Play()
		windowWrapper.Visible = true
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
		UISounds.PlayClose()
		if activeTween then
			activeTween:Cancel()
		end
		TweenService:Create(backdrop, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			BackgroundTransparency = 1,
		}):Play()
		local t = TweenService:Create(
			windowScale,
			TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = 0.01 }
		)
		activeTween = t
		t.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and not isOpen then
				windowWrapper.Visible = false
				backdrop.Visible = false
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

	-- Sync with server pickaxe state & live Cash (with purchase/equip flash + chime feedback)
	local hasSyncedOnce = false
	pickaxeDataUpdatedRemote.OnClientEvent:Connect(function(owned: any, equippedId: any)
		local prevOwned = ownedPickaxes
		local prevEquipped = equippedPickaxeId
		local newlyBoughtId: string? = nil

		if type(owned) == "table" then
			ownedPickaxes = {}
			for id, has in owned do
				if type(id) == "string" and has then
					ownedPickaxes[id] = true
					if hasSyncedOnce and not prevOwned[id] then
						newlyBoughtId = id
					end
				end
			end
		end
		if type(equippedId) == "string" and PickaxeConfig.ById[equippedId] then
			equippedPickaxeId = equippedId
		end
		refreshCards()

		if hasSyncedOnce and isOpen then
			if newlyBoughtId then
				playPurchaseFeedback(newlyBoughtId, true)
			elseif equippedPickaxeId ~= prevEquipped then
				playPurchaseFeedback(equippedPickaxeId, false)
			end
		end
		hasSyncedOnce = true
	end)

	cashValue.Changed:Connect(refreshAll)
	player:GetAttributeChangedSignal("EquippedPickaxeId"):Connect(function()
		local attr = player:GetAttribute("EquippedPickaxeId")
		if type(attr) == "string" and PickaxeConfig.ById[attr] then
			equippedPickaxeId = attr
			ownedPickaxes[attr] = true
			refreshCards()
		end
	end)
	player:GetAttributeChangedSignal("SpeedLevel"):Connect(function()
		local prevLevel = speedLevel
		speedLevel = SpeedConfig.ClampLevel(player:GetAttribute("SpeedLevel"))
		refreshSpeedCard()
		if isOpen and speedLevel > prevLevel then
			UISounds.PlayBuy()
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

		-- 1. Spin 3D previews inside open shop cards (gentle float + slow showcase rotation)
		if isOpen then
			if activeTab == "Pickaxes" then
				local spinElapsed = os.clock() - shopSpinStartTime
				for i, ref in cardRefs do
					local yaw = ref.PreviewBaseYaw + spinElapsed * 0.58 + (i - 1) * 0.35
					local bobY = math.sin(elapsed * 2.2 + i * 0.8) * 0.07
					ref.PreviewModel:PivotTo(
						CFrame.new(0, bobY, 0)
							* CFrame.Angles(0, yaw, 0)
							* CFrame.Angles(math.rad(-18), 0, math.rad(8))
							* CFrame.new(-ref.PreviewCenterOffset)
					)
					if ref.StrokeGrad then
						ref.StrokeGrad.Rotation = (elapsed * ref.ShimmerSpeed + i * 45) % 360
					end
					if ref.SheenGrad then
						local sweep = -1.35 + ((elapsed * 0.58 + i * 0.37) % 2.7)
						ref.SheenGrad.Offset = Vector2.new(sweep, 0)
					end
				end
			else
				local yaw = elapsed * 1.35
				local bobY = math.sin(elapsed * 2.8) * 0.12
				speedPreviewModel:PivotTo(
					CFrame.new(0, bobY, 0)
						* CFrame.Angles(math.rad(12), yaw, math.rad(-5))
						* CFrame.new(-speedPreviewCenterOffset)
				)
				if speedArrowLbl.Visible then
					speedArrowScale.Scale = 1 + math.sin(elapsed * 5.2) * 0.08
				end
				for _, sp in speedSparkles do
					sp.Scale.Scale = 0.88 + math.sin(elapsed * 3.4 + sp.Phase) * 0.18
				end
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

	refreshTabs()
	refreshAll()
end

return PickaxeShop
