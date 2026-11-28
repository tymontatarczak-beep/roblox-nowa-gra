--!strict
-- Candy-styled Playtime Rewards UI & Active Potion Timers HUD:
-- 1) Left-side HUD "Gifts" button directly above "Shop" with pulsing red notification dot when a reward is ready.
-- 2) Centered candy "Playtime Rewards" modal with 3 clear tiles (5 min -> x2 Speed, 15 min -> x2 Strength, 30 min -> x2 Cash).
-- 3) Active Potion Timers HUD (glossy candy bottle icons with live MM:SS countdowns above the bottom hotbar).
-- ZERO external rbxassetid:// assets — pure UI primitives only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PotionConfig = require(Shared:WaitForChild("PotionConfig"))
local PlatformUI = require(script.Parent.PlatformUI)
local UISounds = require(script.Parent.UISounds)

local PlaytimeRewards = {}

-- Positioned cleanly above the Shop button (Shop is at Y_SCALE = 0.46, Y_OFFSET = -100, height = 56)
local HUD_BTN_Y_SCALE = 0.46
local HUD_BTN_Y_OFFSET = -166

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
	s.Color = color or rgb(14, 14, 22)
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
	gloss.Position = UDim2.new(0.5, 0, 0, 2)
	gloss.Size = UDim2.new(0.94, 0, 0.34, 0)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = transparency or 0.74
	gloss.BorderSizePixel = 0
	gloss.Active = false
	gloss.ZIndex = (if parent:IsA("GuiObject") then parent.ZIndex else 1) + 1
	gloss.Parent = parent
	addCorner(gloss, cornerPx)
	return gloss
end

-- Pure-UI candy gift box icon
local function buildGiftBoxIcon(parent: Instance, baseZ: number)
	local dark = rgb(16, 12, 22)
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.52)
	holder.Size = UDim2.fromScale(0.92, 0.92)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.ZIndex = baseZ
	holder.Parent = parent

	-- Box base
	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.Position = UDim2.fromScale(0.5, 0.94)
	box.Size = UDim2.fromScale(0.76, 0.54)
	box.BackgroundColor3 = rgb(255, 84, 146)
	box.BorderSizePixel = 0
	box.ZIndex = baseZ + 1
	box.Parent = holder
	addCorner(box, 5)
	addStroke(box, 2.4, dark, true)

	-- Box lid
	local lid = Instance.new("Frame")
	lid.AnchorPoint = Vector2.new(0.5, 0)
	lid.Position = UDim2.fromScale(0.5, 0.24)
	lid.Size = UDim2.fromScale(0.88, 0.24)
	lid.BackgroundColor3 = rgb(255, 114, 172)
	lid.BorderSizePixel = 0
	lid.ZIndex = baseZ + 3
	lid.Parent = holder
	addCorner(lid, 5)
	addStroke(lid, 2.4, dark, true)

	-- Golden vertical ribbon
	local ribbonV = Instance.new("Frame")
	ribbonV.AnchorPoint = Vector2.new(0.5, 0.5)
	ribbonV.Position = UDim2.fromScale(0.5, 0.58)
	ribbonV.Size = UDim2.fromScale(0.22, 0.72)
	ribbonV.BackgroundColor3 = rgb(255, 224, 62)
	ribbonV.BorderSizePixel = 0
	ribbonV.ZIndex = baseZ + 4
	ribbonV.Parent = holder
	addStroke(ribbonV, 1.8, dark, true)

	-- Bow loops on top
	for _, side in { -1, 1 } do
		local loop = Instance.new("Frame")
		loop.AnchorPoint = Vector2.new(0.5, 0.5)
		loop.Position = UDim2.fromScale(0.5 + side * 0.16, 0.16)
		loop.Size = UDim2.fromScale(0.28, 0.20)
		loop.Rotation = side * 18
		loop.BackgroundColor3 = rgb(255, 224, 62)
		loop.BorderSizePixel = 0
		loop.ZIndex = baseZ + 2
		loop.Parent = holder
		addCorner(loop, 99)
		addStroke(loop, 2.0, dark, true)
	end
end

-- Pure-UI candy potion flask icon
local function buildPotionBottle(parent: Instance, liquidColor: Color3, baseZ: number)
	local dark = rgb(14, 14, 22)
	local f = Instance.new("Frame")
	f.Name = "Bottle"
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = UDim2.fromScale(0.84, 0.92)
	f.Rotation = -8
	f.BackgroundTransparency = 1
	f.Active = false
	f.ZIndex = baseZ
	f.Parent = parent

	local cork = Instance.new("Frame")
	cork.AnchorPoint = Vector2.new(0.5, 0)
	cork.Position = UDim2.fromScale(0.5, 0.02)
	cork.Size = UDim2.fromScale(0.32, 0.16)
	cork.BackgroundColor3 = rgb(212, 146, 82)
	cork.BorderSizePixel = 0
	cork.ZIndex = baseZ + 1
	cork.Parent = f
	addCorner(cork, 4)
	addStroke(cork, 2.0, dark, true)

	local neck = Instance.new("Frame")
	neck.AnchorPoint = Vector2.new(0.5, 0)
	neck.Position = UDim2.fromScale(0.5, 0.16)
	neck.Size = UDim2.fromScale(0.42, 0.16)
	neck.BackgroundColor3 = rgb(230, 246, 255)
	neck.BorderSizePixel = 0
	neck.ZIndex = baseZ + 2
	neck.Parent = f
	addCorner(neck, 4)
	addStroke(neck, 2.0, dark, true)

	local bulb = Instance.new("Frame")
	bulb.AnchorPoint = Vector2.new(0.5, 1)
	bulb.Position = UDim2.fromScale(0.5, 0.98)
	bulb.Size = UDim2.fromScale(0.92, 0.70)
	bulb.BackgroundColor3 = liquidColor
	bulb.BorderSizePixel = 0
	bulb.ClipsDescendants = true
	bulb.ZIndex = baseZ + 1
	bulb.Parent = f
	addCorner(bulb, 99)
	addStroke(bulb, 2.4, dark, true)
	addGradient(bulb, liquidColor:Lerp(Color3.new(1, 1, 1), 0.30), liquidColor:Lerp(rgb(18, 16, 32), 0.25), 90)

	local shine = Instance.new("Frame")
	shine.Position = UDim2.fromScale(0.18, 0.18)
	shine.Size = UDim2.fromScale(0.24, 0.34)
	shine.Rotation = 18
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.32
	shine.BorderSizePixel = 0
	shine.ZIndex = baseZ + 3
	shine.Parent = bulb
	addCorner(shine, 99)
end

function PlaytimeRewards.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")

	local requestStateRemote = remotes:WaitForChild("RequestPlaytimeState") :: RemoteEvent
	local claimRemote = remotes:WaitForChild("ClaimPlaytimeReward") :: RemoteEvent
	local stateSyncRemote = remotes:WaitForChild("PlaytimeStateSync") :: RemoteEvent
	local claimResultRemote = remotes:WaitForChild("PlaytimeClaimResult") :: RemoteEvent

	local isOpen = false
	local sessionJoinTime = workspace:GetServerTimeNow()
	local claimedSet: { [number]: boolean } = {}

	local gui = Instance.new("ScreenGui")
	gui.Name = "PlaytimeRewardsGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 16
	gui.Parent = playerGui

	-- =========================================================================
	-- 1) LEFT-SIDE HUD "Gifts" BUTTON (above Shop) + RED NOTIFICATION DOT
	-- =========================================================================
	local hudBtnHolder = Instance.new("Frame")
	hudBtnHolder.Name = "GiftsHudButtonHolder"
	hudBtnHolder.AnchorPoint = Vector2.new(0, 0.5)
	hudBtnHolder.Position = UDim2.new(0, 12, HUD_BTN_Y_SCALE, HUD_BTN_Y_OFFSET)
	hudBtnHolder.Size = UDim2.fromOffset(146, 56)
	hudBtnHolder.BackgroundTransparency = 1
	hudBtnHolder.BorderSizePixel = 0
	hudBtnHolder.ZIndex = 5
	hudBtnHolder.Parent = gui

	local hudBtnScale = Instance.new("UIScale")
	hudBtnScale.Scale = 1
	hudBtnScale.Parent = hudBtnHolder

	local hudBaseScale = 1
	PlatformUI.BindViewportChanged(function(vp: Vector2)
		if PlatformUI.IsMobileLayout() then
			hudBtnHolder.Position = UDim2.new(0.015, 0, 0.31, 0)
			hudBaseScale = if vp.X < 720 then 0.68 else 0.78
		else
			hudBtnHolder.Position = UDim2.new(0, 12, HUD_BTN_Y_SCALE, HUD_BTN_Y_OFFSET)
			hudBaseScale = 1
		end
		hudBtnScale.Scale = hudBaseScale
	end)

	local hudBevel = Instance.new("Frame")
	hudBevel.Position = UDim2.fromOffset(0, 4)
	hudBevel.Size = UDim2.new(1, 0, 1, -4)
	hudBevel.BackgroundColor3 = rgb(166, 26, 94)
	hudBevel.BorderSizePixel = 0
	hudBevel.ZIndex = 5
	hudBevel.Parent = hudBtnHolder
	addCorner(hudBevel, 12)
	addStroke(hudBevel, 3.8, rgb(42, 10, 28), true)

	local hudBtn = Instance.new("TextButton")
	hudBtn.Name = "GiftsButton"
	hudBtn.Position = UDim2.fromOffset(0, 0)
	hudBtn.Size = UDim2.new(1, 0, 1, -4)
	hudBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	hudBtn.BorderSizePixel = 0
	hudBtn.AutoButtonColor = false
	hudBtn.Text = ""
	hudBtn.ClipsDescendants = true
	hudBtn.ZIndex = 6
	hudBtn.Parent = hudBtnHolder
	addCorner(hudBtn, 12)
	addStroke(hudBtn, 3.8, rgb(42, 10, 28), true)
	addGradient(hudBtn, rgb(255, 118, 206), rgb(228, 42, 134), 90)
	addGloss(hudBtn, 9, 0.72)

	local innerRim = Instance.new("Frame")
	innerRim.Size = UDim2.new(1, -6, 1, -6)
	innerRim.Position = UDim2.fromOffset(3, 3)
	innerRim.BackgroundTransparency = 1
	innerRim.Active = false
	innerRim.ZIndex = 7
	innerRim.Parent = hudBtn
	addCorner(innerRim, 9)
	addStroke(innerRim, 2.0, rgb(255, 204, 236), true)

	local hudIconHost = Instance.new("Frame")
	hudIconHost.AnchorPoint = Vector2.new(0, 0.5)
	hudIconHost.Position = UDim2.new(0, 10, 0.5, 0)
	hudIconHost.Size = UDim2.fromOffset(38, 38)
	hudIconHost.BackgroundTransparency = 1
	hudIconHost.ZIndex = 8
	hudIconHost.Parent = hudBtn
	buildGiftBoxIcon(hudIconHost, 8)

	local hudLabel = Instance.new("TextLabel")
	hudLabel.AnchorPoint = Vector2.new(0, 0.5)
	hudLabel.Position = UDim2.new(0, 54, 0.5, -1)
	hudLabel.Size = UDim2.new(1, -60, 0.85, 0)
	hudLabel.BackgroundTransparency = 1
	hudLabel.Font = Enum.Font.FredokaOne
	hudLabel.Text = "Gifts"
	hudLabel.TextColor3 = Color3.new(1, 1, 1)
	hudLabel.TextScaled = true
	hudLabel.TextXAlignment = Enum.TextXAlignment.Left
	hudLabel.ZIndex = 9
	hudLabel.Parent = hudBtn
	addStroke(hudLabel, 3.6, rgb(14, 12, 18), false)

	local hudLabelConstraint = Instance.new("UITextSizeConstraint")
	hudLabelConstraint.MaxTextSize = 28
	hudLabelConstraint.MinTextSize = 14
	hudLabelConstraint.Parent = hudLabel

	-- Red notification dot (visible whenever at least one milestone is ready to claim)
	local notifDot = Instance.new("Frame")
	notifDot.Name = "NotificationDot"
	notifDot.AnchorPoint = Vector2.new(0.5, 0.5)
	notifDot.Position = UDim2.new(1, -4, 0, 2)
	notifDot.Size = UDim2.fromOffset(22, 22)
	notifDot.BackgroundColor3 = rgb(255, 44, 58)
	notifDot.BorderSizePixel = 0
	notifDot.Visible = false
	notifDot.ZIndex = 12
	notifDot.Parent = hudBtnHolder
	addCorner(notifDot, 99)
	addStroke(notifDot, 2.6, Color3.new(1, 1, 1), true)

	local notifText = Instance.new("TextLabel")
	notifText.Size = UDim2.fromScale(1, 1)
	notifText.BackgroundTransparency = 1
	notifText.Font = Enum.Font.FredokaOne
	notifText.Text = "!"
	notifText.TextColor3 = Color3.new(1, 1, 1)
	notifText.TextScaled = true
	notifText.ZIndex = 13
	notifText.Parent = notifDot
	addStroke(notifText, 2.0, rgb(18, 12, 14), false)

	local notifScale = Instance.new("UIScale")
	notifScale.Scale = 1
	notifScale.Parent = notifDot

	hudBtn.MouseEnter:Connect(function()
		UISounds.PlayHover()
		TweenService:Create(hudBtnScale, TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = hudBaseScale * 1.07 }):Play()
	end)
	hudBtn.MouseLeave:Connect(function()
		TweenService:Create(hudBtnScale, TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = hudBaseScale }):Play()
		hudBtn.Position = UDim2.fromOffset(0, 0)
	end)
	hudBtn.MouseButton1Down:Connect(function()
		hudBtn.Position = UDim2.fromOffset(0, 3)
		TweenService:Create(hudBtnScale, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = hudBaseScale * 0.96 }):Play()
	end)
	hudBtn.MouseButton1Up:Connect(function()
		hudBtn.Position = UDim2.fromOffset(0, 0)
		TweenService:Create(hudBtnScale, TweenInfo.new(0.1, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = hudBaseScale * 1.05 }):Play()
	end)

	-- Active potion timers are now rendered directly on the main HUD (Hud.luau)
	-- above Strength, above Cash, and cleanly above the HUD stack for Speed.

	-- =========================================================================
	-- 2) PLAYTIME REWARDS MODAL WINDOW (3 CANDY TILES)
	-- =========================================================================
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = 1
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Visible = false
	backdrop.ZIndex = 20
	backdrop.Parent = gui

	local modal = Instance.new("Frame")
	modal.Name = "PlaytimeModal"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.fromOffset(620, 340)
	modal.BackgroundColor3 = rgb(44, 48, 64)
	modal.BorderSizePixel = 0
	modal.ClipsDescendants = true
	modal.Visible = false
	modal.ZIndex = 22
	modal.Parent = gui
	addCorner(modal, 18)
	addStroke(modal, 4.5, rgb(14, 16, 22), true)

	local modalScale = Instance.new("UIScale")
	modalScale.Scale = 0.85
	modalScale.Parent = modal

	-- Top Candy Pink Header Bar
	local topBar = Instance.new("Frame")
	topBar.Size = UDim2.new(1, 0, 0, 56)
	topBar.BackgroundColor3 = Color3.new(1, 1, 1)
	topBar.BorderSizePixel = 0
	topBar.ClipsDescendants = true
	topBar.ZIndex = 25
	topBar.Parent = modal
	addGradient(topBar, rgb(255, 116, 206), rgb(224, 42, 134), 90)
	addGloss(topBar, 10, 0.72)

	local topDivider = Instance.new("Frame")
	topDivider.AnchorPoint = Vector2.new(0, 1)
	topDivider.Position = UDim2.fromScale(0, 1)
	topDivider.Size = UDim2.new(1, 0, 0, 4)
	topDivider.BackgroundColor3 = rgb(14, 16, 22)
	topDivider.BorderSizePixel = 0
	topDivider.ZIndex = 26
	topDivider.Parent = topBar

	local titleLbl = Instance.new("TextLabel")
	titleLbl.AnchorPoint = Vector2.new(0, 0.5)
	titleLbl.Position = UDim2.new(0, 18, 0.5, -2)
	titleLbl.Size = UDim2.new(1, -80, 0.82, 0)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.FredokaOne
	titleLbl.Text = "🎁 Playtime Rewards"
	titleLbl.TextColor3 = Color3.new(1, 1, 1)
	titleLbl.TextScaled = true
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.ZIndex = 27
	titleLbl.Parent = topBar
	addStroke(titleLbl, 3.8, rgb(14, 12, 20), false)

	local closeBtn = Instance.new("TextButton")
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -10, 0.5, -2)
	closeBtn.Size = UDim2.fromOffset(40, 38)
	closeBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = false
	closeBtn.Font = Enum.Font.FredokaOne
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.TextSize = 26
	closeBtn.ZIndex = 28
	closeBtn.Parent = topBar
	addCorner(closeBtn, 9)
	addStroke(closeBtn, 3.2, rgb(16, 14, 22), true)
	addGradient(closeBtn, rgb(255, 86, 86), rgb(214, 26, 36), 90)

	local subtitleLbl = Instance.new("TextLabel")
	subtitleLbl.AnchorPoint = Vector2.new(0.5, 0)
	subtitleLbl.Position = UDim2.new(0.5, 0, 0, 64)
	subtitleLbl.Size = UDim2.new(1, -32, 0, 24)
	subtitleLbl.BackgroundTransparency = 1
	subtitleLbl.Font = Enum.Font.FredokaOne
	subtitleLbl.Text = "Stay in-game to unlock FREE 5-Minute x2 Potions!"
	subtitleLbl.TextColor3 = rgb(255, 238, 122)
	subtitleLbl.TextScaled = true
	subtitleLbl.ZIndex = 24
	subtitleLbl.Parent = modal
	addStroke(subtitleLbl, 2.4, rgb(14, 14, 22), false)

	local cardsRow = Instance.new("Frame")
	cardsRow.Position = UDim2.fromOffset(18, 96)
	cardsRow.Size = UDim2.new(1, -36, 1, -114)
	cardsRow.BackgroundTransparency = 1
	cardsRow.ZIndex = 24
	cardsRow.Parent = modal

	local cardsLayout = Instance.new("UIListLayout")
	cardsLayout.FillDirection = Enum.FillDirection.Horizontal
	cardsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cardsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	cardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardsLayout.Padding = UDim.new(0, 14)
	cardsLayout.Parent = cardsRow

	type MilestoneCard = {
		Milestone: PotionConfig.PlaytimeMilestone,
		ActionBtn: TextButton,
		ActionGrad: UIGradient,
		ActionLbl: TextLabel,
	}
	local milestoneCards: { MilestoneCard } = {}

	for idx, milestone in PotionConfig.PlaytimeMilestones do
		local spec = PotionConfig.Get(milestone.PotionKey)
		if not spec then
			continue
		end

		local card = Instance.new("Frame")
		card.Name = "Reward_" .. tostring(milestone.Id)
		card.LayoutOrder = idx
		card.Size = UDim2.new(0.333, -10, 1, 0)
		card.BackgroundColor3 = Color3.new(1, 1, 1)
		card.BorderSizePixel = 0
		card.ZIndex = 25
		card.Parent = cardsRow
		addCorner(card, 16)
		addStroke(card, 3.4, rgb(16, 18, 28), true)
		addGradient(card, spec.ColorTop, spec.ColorBot, 90)
		addGloss(card, 12, 0.76)

		-- Top time badge ("5 min" / "15 min" / "30 min")
		local timeBadge = Instance.new("TextLabel")
		timeBadge.AnchorPoint = Vector2.new(0.5, 0)
		timeBadge.Position = UDim2.new(0.5, 0, 0, 8)
		timeBadge.Size = UDim2.fromOffset(88, 24)
		timeBadge.BackgroundColor3 = rgb(22, 26, 42)
		timeBadge.BackgroundTransparency = 0.2
		timeBadge.BorderSizePixel = 0
		timeBadge.Font = Enum.Font.FredokaOne
		timeBadge.Text = milestone.TimeLabel
		timeBadge.TextColor3 = rgb(255, 232, 84)
		timeBadge.TextSize = 16
		timeBadge.ZIndex = 27
		timeBadge.Parent = card
		addCorner(timeBadge, 8)
		addStroke(timeBadge, 2.2, rgb(14, 14, 22), true)

		local bottleHost = Instance.new("Frame")
		bottleHost.AnchorPoint = Vector2.new(0.5, 0)
		bottleHost.Position = UDim2.new(0.5, 0, 0, 38)
		bottleHost.Size = UDim2.fromOffset(66, 68)
		bottleHost.BackgroundTransparency = 1
		bottleHost.ZIndex = 27
		bottleHost.Parent = card
		buildPotionBottle(bottleHost, spec.LiquidColor, 27)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Position = UDim2.new(0, 8, 0, 108)
		nameLbl.Size = UDim2.new(1, -16, 0, 24)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.FredokaOne
		nameLbl.Text = spec.DisplayName
		nameLbl.TextColor3 = Color3.new(1, 1, 1)
		nameLbl.TextScaled = true
		nameLbl.ZIndex = 27
		nameLbl.Parent = card
		addStroke(nameLbl, 2.8, rgb(12, 14, 20), false)

		local durSub = Instance.new("TextLabel")
		durSub.Position = UDim2.new(0, 8, 0, 132)
		durSub.Size = UDim2.new(1, -16, 0, 18)
		durSub.BackgroundTransparency = 1
		durSub.Font = Enum.Font.FredokaOne
		durSub.Text = "(5 min)"
		durSub.TextColor3 = rgb(255, 244, 152)
		durSub.TextScaled = true
		durSub.ZIndex = 27
		durSub.Parent = card
		addStroke(durSub, 2.2, rgb(12, 14, 20), false)

		local actionBtn = Instance.new("TextButton")
		actionBtn.Name = "ClaimButton"
		actionBtn.AnchorPoint = Vector2.new(0.5, 1)
		actionBtn.Position = UDim2.new(0.5, 0, 1, -10)
		actionBtn.Size = UDim2.new(1, -20, 0, 44)
		actionBtn.BackgroundColor3 = Color3.new(1, 1, 1)
		actionBtn.BorderSizePixel = 0
		actionBtn.AutoButtonColor = false
		actionBtn.Text = ""
		actionBtn.ZIndex = 28
		actionBtn.Parent = card
		addCorner(actionBtn, 10)
		addStroke(actionBtn, 3.0, rgb(14, 18, 22), true)
		local actionGrad = addGradient(actionBtn, rgb(120, 130, 150), rgb(78, 86, 102), 90)
		addGloss(actionBtn, 8, 0.74)

		local actionLbl = Instance.new("TextLabel")
		actionLbl.Size = UDim2.fromScale(1, 1)
		actionLbl.BackgroundTransparency = 1
		actionLbl.Font = Enum.Font.FredokaOne
		actionLbl.Text = "05:00"
		actionLbl.TextColor3 = Color3.new(1, 1, 1)
		actionLbl.TextSize = 22
		actionLbl.ZIndex = 30
		actionLbl.Parent = actionBtn
		addStroke(actionLbl, 3.0, rgb(12, 14, 20), false)

		actionBtn.Activated:Connect(function()
			if claimedSet[milestone.Id] then
				return
			end
			local elapsed = workspace:GetServerTimeNow() - sessionJoinTime
			if elapsed >= milestone.RequiredSeconds then
				UISounds.PlayClick()
				claimRemote:FireServer(milestone.Id)
			else
				UISounds.PlayError()
			end
		end)

		table.insert(milestoneCards, {
			Milestone = milestone,
			ActionBtn = actionBtn,
			ActionGrad = actionGrad,
			ActionLbl = actionLbl,
		})
	end

	-- =========================================================================
	-- OPEN / CLOSE MODAL + MOBILE SCALE & GAMEPAD NAVIGATION
	-- =========================================================================
	local function getPlaytimeTargetScale(): number
		return PlatformUI.GetModalScale(620, 340, 0.85)
	end

	local modalHandle: { OnOpened: () -> (), OnClosed: () -> () }

	local function setOpen(open: boolean)
		if isOpen == open then
			return
		end
		isOpen = open
		if open then
			UISounds.PlayOpen()
			requestStateRemote:FireServer()
			local targetScale = getPlaytimeTargetScale()
			backdrop.Visible = true
			modal.Visible = true
			modalScale.Scale = targetScale * 0.84
			TweenService:Create(backdrop, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.45 }):Play()
			TweenService:Create(modalScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = targetScale }):Play()
			modalHandle.OnOpened()
		else
			UISounds.PlayClose()
			modalHandle.OnClosed()
			local targetScale = getPlaytimeTargetScale()
			TweenService:Create(backdrop, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 }):Play()
			local closeTw = TweenService:Create(modalScale, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = targetScale * 0.86 })
			closeTw.Completed:Once(function()
				if not isOpen then
					backdrop.Visible = false
					modal.Visible = false
				end
			end)
			closeTw:Play()
		end
	end

	modalHandle = PlatformUI.RegisterModal({
		Name = "PlaytimeRewards",
		Frame = modal,
		IsOpen = function()
			return isOpen
		end,
		Close = function()
			setOpen(false)
		end,
	})

	PlatformUI.BindViewportChanged(function()
		if isOpen then
			modalScale.Scale = getPlaytimeTargetScale()
		end
	end)

	hudBtn.Activated:Connect(function()
		setOpen(not isOpen)
	end)
	closeBtn.Activated:Connect(function()
		setOpen(false)
	end)
	backdrop.Activated:Connect(function()
		setOpen(false)
	end)

	-- =========================================================================
	-- REMOTES & CARRY VISIBILITY
	-- =========================================================================
	stateSyncRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if type(payload.JoinTime) == "number" and payload.JoinTime > 0 then
			sessionJoinTime = payload.JoinTime
		end
		if type(payload.Claimed) == "table" then
			table.clear(claimedSet)
			for _, id in payload.Claimed do
				if type(id) == "number" then
					claimedSet[id] = true
				end
			end
		end
	end)

	claimResultRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if payload.Success == true then
			if type(payload.Id) == "number" then
				claimedSet[payload.Id] = true
			end
			UISounds.PlayUpgradeCelebration()
		else
			UISounds.PlayError()
		end
	end)

	local function updateCarryVisibility()
		local carrying = player:GetAttribute("CarriedRockZone") ~= nil
		hudBtnHolder.Visible = not carrying
		if carrying and isOpen then
			setOpen(false)
		end
	end
	player:GetAttributeChangedSignal("CarriedRockZone"):Connect(updateCarryVisibility)
	updateCarryVisibility()

	-- =========================================================================
	-- LIVE TIMER LOOP (Active Potion HUD + Playtime Milestone Countdowns + Red Dot)
	-- =========================================================================
	local accum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < 0.15 then
			return
		end
		accum = 0

		local now = workspace:GetServerTimeNow()

		-- Update Playtime Rewards cards & red notification dot
		local elapsed = math.max(0, now - sessionJoinTime)
		local anyReady = false

		for _, entry in milestoneCards do
			local id = entry.Milestone.Id
			local isClaimed = claimedSet[id] == true
			local remaining = entry.Milestone.RequiredSeconds - elapsed

			if isClaimed then
				entry.ActionLbl.Text = "CLAIMED ✓"
				entry.ActionGrad.Color = ColorSequence.new(rgb(255, 224, 72), rgb(232, 148, 22))
			elseif remaining <= 0 then
				anyReady = true
				entry.ActionLbl.Text = "CLAIM!"
				entry.ActionGrad.Color = ColorSequence.new(rgb(114, 255, 62), rgb(34, 206, 28))
			else
				entry.ActionLbl.Text = PotionConfig.FormatMMSS(remaining)
				entry.ActionGrad.Color = ColorSequence.new(rgb(122, 132, 152), rgb(78, 86, 102))
			end
		end

		notifDot.Visible = anyReady
		if anyReady then
			notifScale.Scale = 1 + math.sin(os.clock() * 7) * 0.12
		end
	end)

	requestStateRemote:FireServer()
end

return PlaytimeRewards
