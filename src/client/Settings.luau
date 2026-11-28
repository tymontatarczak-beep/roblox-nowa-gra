--!strict
-- Candy-styled Settings modal + top-left HUD gear button directly next to the Backpack icon.
-- Controls:
--   1) Music slider (0%..100%) -> live BackgroundMusic volume
--   2) SFX slider (0%..100%)   -> live UISounds / DayHud volume scaling
--   3) View Other's Gobblers   -> local ON/OFF visibility for other players' Gobblers
--   4) View Your Gobblers      -> local ON/OFF visibility for local player's own Gobblers
--   5) Redeem Codes            -> server-verified promo code redemption with candy feedback
-- Zero external assets: pure UI shapes, gradients, strokes, and FredokaOne.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local BackgroundMusic = require(script.Parent.BackgroundMusic)
local BaseGoobersVisuals = require(script.Parent.BaseGoobersVisuals)
local CandyNotify = require(script.Parent.CandyNotify)
local PlatformUI = require(script.Parent.PlatformUI)
local UISounds = require(script.Parent.UISounds)

local Settings = {}

local BLACK = Color3.fromRGB(14, 18, 26)
local WHITE = Color3.new(1, 1, 1)
local BUTTON_BG = Color3.fromRGB(26, 26, 26) -- Exact match with Backpack button
local WINDOW_BG = Color3.fromRGB(48, 56, 72)
local TILE_BG_TOP = Color3.fromRGB(72, 84, 106)
local TILE_BG_BOTTOM = Color3.fromRGB(56, 66, 86)
local TRACK_BG = Color3.fromRGB(26, 32, 44)

local YELLOW_TOP = Color3.fromRGB(255, 236, 118)
local YELLOW_BOTTOM = Color3.fromRGB(255, 202, 46)

local GREEN_TOP = Color3.fromRGB(98, 238, 114)
local GREEN_BOTTOM = Color3.fromRGB(44, 188, 68)
local RED_TOP = Color3.fromRGB(255, 76, 76)
local RED_BOTTOM = Color3.fromRGB(218, 34, 38)

local initialized = false

local function addCorner(parent: Instance, radiusPx: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radiusPx)
	c.Parent = parent
	return c
end

local function addStroke(parent: Instance, thickness: number, color: Color3, borderMode: boolean?, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.LineJoinMode = Enum.LineJoinMode.Round
	if borderMode then
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	s.Parent = parent
	return s
end

local function addTextStroke(parent: Instance, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = BLACK
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = parent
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

-- Subtle Roblox-stud dot overlay on dark slate panels (pure UI, low instance count)
local function addStudGrid(parent: Instance, cols: number, rows: number, transparency: number?)
	local grid = Instance.new("Frame")
	grid.Name = "StudGrid"
	grid.Size = UDim2.fromScale(1, 1)
	grid.BackgroundTransparency = 1
	grid.ClipsDescendants = true
	grid.ZIndex = 1
	grid.Parent = parent

	local t = transparency or 0.86
	for r = 1, rows do
		for c = 1, cols do
			local dot = Instance.new("Frame")
			dot.Name = "S"
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Position = UDim2.fromScale((c - 0.5) / cols, (r - 0.5) / rows)
			dot.Size = UDim2.fromOffset(8, 8)
			dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			dot.BackgroundTransparency = t
			dot.BorderSizePixel = 0
			dot.ZIndex = 1
			dot.Parent = grid
			addCorner(dot, 2)
		end
	end
end

-- Crisp white/light-grey gear/cogwheel icon with thick black outline built from pure UI shapes.
local function buildGearIcon(parent: Instance): Frame
	local gear = Instance.new("Frame")
	gear.Name = "GearIcon"
	gear.AnchorPoint = Vector2.new(0.5, 0.5)
	gear.Position = UDim2.fromScale(0.5, 0.5)
	gear.Size = UDim2.fromOffset(26, 26)
	gear.BackgroundTransparency = 1
	gear.BorderSizePixel = 0
	gear.ZIndex = 2
	gear.Parent = parent

	local gearFill = Color3.fromRGB(240, 244, 252)
	local angles = { 0, 45, 90, 135 }

	-- Back outline layer (black silhouette slightly larger than fill)
	for _, deg in angles do
		local toothOut = Instance.new("Frame")
		toothOut.Name = "ToothOut_" .. tostring(deg)
		toothOut.AnchorPoint = Vector2.new(0.5, 0.5)
		toothOut.Position = UDim2.fromScale(0.5, 0.5)
		toothOut.Size = UDim2.fromOffset(9, 27)
		toothOut.Rotation = deg
		toothOut.BackgroundColor3 = BLACK
		toothOut.BorderSizePixel = 0
		toothOut.ZIndex = 2
		toothOut.Parent = gear
		addCorner(toothOut, 3)
	end

	local bodyOut = Instance.new("Frame")
	bodyOut.Name = "BodyOut"
	bodyOut.AnchorPoint = Vector2.new(0.5, 0.5)
	bodyOut.Position = UDim2.fromScale(0.5, 0.5)
	bodyOut.Size = UDim2.fromOffset(21, 21)
	bodyOut.BackgroundColor3 = BLACK
	bodyOut.BorderSizePixel = 0
	bodyOut.ZIndex = 2
	bodyOut.Parent = gear
	addCorner(bodyOut, 99)

	-- Front fill layer (crisp light-grey/white gear)
	for _, deg in angles do
		local tooth = Instance.new("Frame")
		tooth.Name = "Tooth_" .. tostring(deg)
		tooth.AnchorPoint = Vector2.new(0.5, 0.5)
		tooth.Position = UDim2.fromScale(0.5, 0.5)
		tooth.Size = UDim2.fromOffset(5, 23)
		tooth.Rotation = deg
		tooth.BackgroundColor3 = gearFill
		tooth.BorderSizePixel = 0
		tooth.ZIndex = 3
		tooth.Parent = gear
		addCorner(tooth, 2)
	end

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Position = UDim2.fromScale(0.5, 0.5)
	body.Size = UDim2.fromOffset(17, 17)
	body.BackgroundColor3 = gearFill
	body.BorderSizePixel = 0
	body.ZIndex = 4
	body.Parent = gear
	addCorner(body, 99)

	-- Center cutout hole with thick black outline
	local hole = Instance.new("Frame")
	hole.Name = "Hole"
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(0.5, 0.5)
	hole.Size = UDim2.fromOffset(7, 7)
	hole.BackgroundColor3 = BUTTON_BG
	hole.BorderSizePixel = 0
	hole.ZIndex = 5
	hole.Parent = gear
	addCorner(hole, 99)
	addStroke(hole, 2, BLACK, true)

	return gear
end

local function createTile(parent: Instance, name: string, heightPx: number, layoutOrder: number): Frame
	local tile = Instance.new("Frame")
	tile.Name = name
	tile.Size = UDim2.new(1, 0, 0, heightPx)
	tile.BackgroundColor3 = WHITE
	tile.BorderSizePixel = 0
	tile.LayoutOrder = layoutOrder
	tile.ZIndex = 2
	tile.Parent = parent
	addCorner(tile, 10)
	addGradient(tile, TILE_BG_TOP, TILE_BG_BOTTOM, 90)
	addStroke(tile, 3, BLACK, true)

	-- Subtle inner rim highlight
	local rim = Instance.new("Frame")
	rim.Name = "Rim"
	rim.AnchorPoint = Vector2.new(0.5, 0.5)
	rim.Position = UDim2.fromScale(0.5, 0.5)
	rim.Size = UDim2.new(1, -4, 1, -4)
	rim.BackgroundTransparency = 1
	rim.BorderSizePixel = 0
	rim.ZIndex = 2
	rim.Parent = tile
	addCorner(rim, 8)
	addStroke(rim, 1.5, Color3.fromRGB(145, 168, 204), true, 0.72)

	addStudGrid(tile, 16, 2, 0.91)

	return tile
end

function Settings.Init()
	if initialized then
		return
	end
	initialized = true

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local settingsSyncRemote = remotes:WaitForChild("SettingsSync") :: RemoteEvent
	local updateSettingsRemote = remotes:WaitForChild("UpdateSettings") :: RemoteEvent
	local redeemCodeRequestRemote = remotes:WaitForChild("RedeemCodeRequest") :: RemoteEvent
	local redeemCodeResultRemote = remotes:WaitForChild("RedeemCodeResult") :: RemoteEvent

	-- Current settings state (defaults)
	local state = {
		Music = 1.0,
		SFX = 1.0,
		ViewOthers = true,
		ViewYours = true,
	}

	local function pushSettingsToServer()
		updateSettingsRemote:FireServer({
			Music = state.Music,
			SFX = state.SFX,
			ViewOthers = state.ViewOthers,
			ViewYours = state.ViewYours,
		})
	end

	-- =========================================================================
	-- 1. TOP-LEFT HUD SETTINGS BUTTON (directly right of Backpack icon)
	-- =========================================================================
	local topbarGui = Instance.new("ScreenGui")
	topbarGui.Name = "SettingsTopbarGui"
	topbarGui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
	topbarGui.ResetOnSpawn = false
	topbarGui.DisplayOrder = 10
	topbarGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	topbarGui.Parent = playerGui

	local hudButton = Instance.new("TextButton")
	hudButton.Name = "SettingsButton"
	hudButton.Size = UDim2.fromOffset(44, 44)
	hudButton.AnchorPoint = Vector2.new(0, 0.5)
	hudButton.Position = UDim2.new(0, 60, 0.5, 0) -- 8px right of the 44px Backpack button (X = 8..52)
	hudButton.BackgroundColor3 = BUTTON_BG
	hudButton.BackgroundTransparency = 0.25
	hudButton.BorderSizePixel = 0
	hudButton.AutoButtonColor = false
	hudButton.Text = ""
	hudButton.Parent = topbarGui
	addCorner(hudButton, 99)

	local gearIcon = buildGearIcon(hudButton)
	local hudScale = Instance.new("UIScale")
	hudScale.Scale = 1
	hudScale.Parent = hudButton

	local baseGearRotation = 0
	local isHoveringHud = false

	hudButton.MouseEnter:Connect(function()
		isHoveringHud = true
		UISounds.PlayHover()
		TweenService:Create(hudScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Scale = 1.08,
		}):Play()
		TweenService:Create(gearIcon, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Rotation = baseGearRotation + 45,
		}):Play()
		hudButton.BackgroundTransparency = 0.12
	end)

	hudButton.MouseLeave:Connect(function()
		isHoveringHud = false
		TweenService:Create(hudScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Scale = 1.0,
		}):Play()
		TweenService:Create(gearIcon, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Rotation = baseGearRotation,
		}):Play()
		hudButton.BackgroundTransparency = 0.25
	end)

	-- =========================================================================
	-- 2. CENTERED CANDY SETTINGS WINDOW
	-- =========================================================================
	local modalGui = Instance.new("ScreenGui")
	modalGui.Name = "SettingsGui"
	modalGui.ResetOnSpawn = false
	modalGui.IgnoreGuiInset = true
	modalGui.DisplayOrder = 30
	modalGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	modalGui.Parent = playerGui

	-- Subtle dimmer behind modal (clicking it closes the window)
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(8, 12, 20)
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Visible = false
	backdrop.ZIndex = 1
	backdrop.Parent = modalGui

	local window = Instance.new("Frame")
	window.Name = "SettingsWindow"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(580, 505)
	window.BackgroundColor3 = WINDOW_BG
	window.BorderSizePixel = 0
	window.Visible = false
	window.ClipsDescendants = true
	window.ZIndex = 2
	window.Parent = modalGui
	addCorner(window, 14)
	addStroke(window, 4, BLACK, true)

	local windowScale = Instance.new("UIScale")
	windowScale.Scale = 1
	windowScale.Parent = window

	-- Keep window comfortably sized on smaller viewports / mobile (<= 0.85 on <900px)
	local function updateResponsiveScale(): number
		return PlatformUI.GetModalScale(580, 505, 0.85)
	end

	-- Stud texture on main dark body
	addStudGrid(window, 16, 12, 0.93)

	-- ===================== HEADER BAR (Blue-White Diagonal Candy Style) =====================
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 68)
	header.BackgroundColor3 = WHITE
	header.BorderSizePixel = 0
	header.ClipsDescendants = true
	header.ZIndex = 4
	header.Parent = window
	addGradient(header, Color3.fromRGB(238, 245, 255), Color3.fromRGB(168, 198, 232), 90)

	-- Diagonal glossy blue/white stripes inside header (like the screenshot)
	local stripeConfigs = {
		{ x = 0.34, w = 44, col = Color3.fromRGB(124, 162, 212), transp = 0.58 },
		{ x = 0.48, w = 26, col = Color3.fromRGB(255, 255, 255), transp = 0.35 },
		{ x = 0.56, w = 52, col = Color3.fromRGB(98, 144, 204), transp = 0.52 },
		{ x = 0.69, w = 22, col = Color3.fromRGB(255, 255, 255), transp = 0.40 },
		{ x = 0.78, w = 36, col = Color3.fromRGB(120, 162, 214), transp = 0.60 },
	}
	for i, sc in stripeConfigs do
		local stripe = Instance.new("Frame")
		stripe.Name = "Stripe_" .. tostring(i)
		stripe.AnchorPoint = Vector2.new(0.5, 0.5)
		stripe.Position = UDim2.fromScale(sc.x, 0.5)
		stripe.Size = UDim2.fromOffset(sc.w, 130)
		stripe.Rotation = 26
		stripe.BackgroundColor3 = sc.col
		stripe.BackgroundTransparency = sc.transp
		stripe.BorderSizePixel = 0
		stripe.ZIndex = 4
		stripe.Parent = header
	end

	-- Header bottom divider
	local headerDivider = Instance.new("Frame")
	headerDivider.Name = "Divider"
	headerDivider.AnchorPoint = Vector2.new(0, 1)
	headerDivider.Position = UDim2.fromScale(0, 1)
	headerDivider.Size = UDim2.new(1, 0, 0, 4)
	headerDivider.BackgroundColor3 = BLACK
	headerDivider.BorderSizePixel = 0
	headerDivider.ZIndex = 6
	headerDivider.Parent = header

	-- Title: "Settings"
	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.AnchorPoint = Vector2.new(0, 0.5)
	titleLabel.Position = UDim2.new(0, 18, 0.5, -2)
	titleLabel.Size = UDim2.new(0.65, 0, 0, 48)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.Text = "Settings"
	titleLabel.TextSize = 40
	titleLabel.TextColor3 = WHITE
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.ZIndex = 6
	titleLabel.Parent = header
	addTextStroke(titleLabel, 3.6)

	-- Red X close button
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -12, 0.5, -2)
	closeBtn.Size = UDim2.fromOffset(46, 46)
	closeBtn.BackgroundColor3 = WHITE
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = false
	closeBtn.Font = Enum.Font.FredokaOne
	closeBtn.Text = "X"
	closeBtn.TextSize = 30
	closeBtn.TextColor3 = WHITE
	closeBtn.ZIndex = 6
	closeBtn.Parent = header
	addCorner(closeBtn, 8)
	addGradient(closeBtn, RED_TOP, RED_BOTTOM, 90)
	addStroke(closeBtn, 3, BLACK, true)
	addTextStroke(closeBtn, 2.5)

	local closeScale = Instance.new("UIScale")
	closeScale.Parent = closeBtn
	closeBtn.MouseEnter:Connect(function()
		UISounds.PlayHover()
		TweenService:Create(closeScale, TweenInfo.new(0.1), { Scale = 1.08 }):Play()
	end)
	closeBtn.MouseLeave:Connect(function()
		TweenService:Create(closeScale, TweenInfo.new(0.1), { Scale = 1.0 }):Play()
	end)

	-- ===================== SCROLLING LIST =====================
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "SettingsList"
	scroll.Position = UDim2.fromOffset(0, 68)
	scroll.Size = UDim2.new(1, 0, 1, -68)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Color3.fromRGB(185, 198, 220)
	scroll.ScrollBarImageTransparency = 0.2
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ZIndex = 3
	scroll.Parent = window

	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingTop = UDim.new(0, 12)
	scrollPad.PaddingBottom = UDim.new(0, 14)
	scrollPad.PaddingLeft = UDim.new(0, 14)
	scrollPad.PaddingRight = UDim.new(0, 16)
	scrollPad.Parent = scroll

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 10)
	listLayout.Parent = scroll

	-- =========================================================================
	-- HELPER: YELLOW SLIDER ROW (Music & SFX)
	-- =========================================================================
	local function createSliderRow(
		name: string,
		title: string,
		subtitle: string,
		layoutOrder: number,
		onValueChanged: (number) -> (),
		onRelease: (number) -> ()
	): (number) -> ()
		local tile = createTile(scroll, name, 82, layoutOrder)

		local lbl = Instance.new("TextLabel")
		lbl.Name = "Title"
		lbl.Position = UDim2.fromOffset(16, 10)
		lbl.Size = UDim2.fromOffset(230, 34)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = title
		lbl.TextSize = 30
		lbl.TextColor3 = WHITE
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.ZIndex = 4
		lbl.Parent = tile
		addTextStroke(lbl, 2.8)

		local sub = Instance.new("TextLabel")
		sub.Name = "Subtitle"
		sub.Position = UDim2.fromOffset(16, 46)
		sub.Size = UDim2.fromOffset(230, 22)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.FredokaOne
		sub.Text = subtitle
		sub.TextSize = 16
		sub.TextColor3 = Color3.fromRGB(240, 245, 255)
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.ZIndex = 4
		sub.Parent = tile
		addTextStroke(sub, 2.0)

		-- Slider hit area + visual track on the right
		local track = Instance.new("Frame")
		track.Name = "SliderTrack"
		track.AnchorPoint = Vector2.new(1, 0.5)
		track.Position = UDim2.new(1, -18, 0.5, 0)
		track.Size = UDim2.fromOffset(256, 22)
		track.BackgroundColor3 = TRACK_BG
		track.BorderSizePixel = 0
		track.ZIndex = 4
		track.Parent = tile
		addCorner(track, 6)
		addStroke(track, 3, BLACK, true)

		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Position = UDim2.fromOffset(0, 0)
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = WHITE
		fill.BorderSizePixel = 0
		fill.ZIndex = 5
		fill.Parent = track
		addCorner(fill, 5)
		addGradient(fill, YELLOW_TOP, YELLOW_BOTTOM, 90)

		local thumb = Instance.new("Frame")
		thumb.Name = "Thumb"
		thumb.AnchorPoint = Vector2.new(0.5, 0.5)
		thumb.Position = UDim2.fromScale(1, 0.5)
		thumb.Size = UDim2.fromOffset(24, 30)
		thumb.BackgroundColor3 = WHITE
		thumb.BorderSizePixel = 0
		thumb.ZIndex = 6
		thumb.Parent = track
		addCorner(thumb, 6)
		addGradient(thumb, YELLOW_TOP, YELLOW_BOTTOM, 90)
		addStroke(thumb, 3, BLACK, true)

		-- Invisible larger hit button for effortless grabbing
		local hitBtn = Instance.new("TextButton")
		hitBtn.Name = "HitArea"
		hitBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		hitBtn.Position = UDim2.fromScale(0.5, 0.5)
		hitBtn.Size = UDim2.new(1, 24, 1, 20)
		hitBtn.BackgroundTransparency = 1
		hitBtn.Text = ""
		hitBtn.AutoButtonColor = false
		hitBtn.ZIndex = 7
		hitBtn.Parent = track

		local currentVal = 1.0
		local dragging = false

		local function setVisual(val: number)
			currentVal = math.clamp(val, 0, 1)
			fill.Size = UDim2.fromScale(currentVal, 1)
			fill.Visible = currentVal > 0.005
			-- Keep thumb nicely inside track bounds
			local minX = 12
			local maxX = math.max(minX, track.AbsoluteSize.X - 12)
			if track.AbsoluteSize.X > 0 then
				local px = minX + (maxX - minX) * currentVal
				thumb.Position = UDim2.new(0, px, 0.5, 0)
			else
				thumb.Position = UDim2.fromScale(currentVal, 0.5)
			end
		end

		local function updateFromScreenX(screenX: number)
			local absPos = track.AbsolutePosition.X
			local absSize = track.AbsoluteSize.X
			if absSize <= 0 then
				return
			end
			local raw = math.clamp((screenX - absPos) / absSize, 0, 1)
			local snapped = math.floor(raw * 100 + 0.5) / 100
			if snapped ~= currentVal then
				setVisual(snapped)
				onValueChanged(snapped)
			end
		end

		hitBtn.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				updateFromScreenX(input.Position.X)
			end
		end)

		UserInputService.InputChanged:Connect(function(input: InputObject)
			if not dragging then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
				updateFromScreenX(input.Position.X)
			end
		end)

		UserInputService.InputEnded:Connect(function(input: InputObject)
			if not dragging then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
				onRelease(currentVal)
			end
		end)

		track:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			setVisual(currentVal)
		end)

		setVisual(1.0)
		return setVisual
	end

	-- =========================================================================
	-- HELPER: ON / OFF TOGGLE ROW (View Other's / View Your Gobblers)
	-- =========================================================================
	local function createToggleRow(
		name: string,
		title: string,
		layoutOrder: number,
		onToggled: (boolean) -> ()
	): (boolean) -> ()
		local tile = createTile(scroll, name, 74, layoutOrder)

		local lbl = Instance.new("TextLabel")
		lbl.Name = "Title"
		lbl.AnchorPoint = Vector2.new(0, 0.5)
		lbl.Position = UDim2.new(0, 16, 0.5, 0)
		lbl.Size = UDim2.new(0.62, 0, 0, 38)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = title
		lbl.TextSize = 25
		lbl.TextColor3 = WHITE
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.ZIndex = 4
		lbl.Parent = tile
		addTextStroke(lbl, 2.8)

		local statusLabel = Instance.new("TextLabel")
		statusLabel.Name = "StatusText"
		statusLabel.AnchorPoint = Vector2.new(1, 0.5)
		statusLabel.Position = UDim2.new(1, -114, 0.5, 0)
		statusLabel.Size = UDim2.fromOffset(64, 34)
		statusLabel.BackgroundTransparency = 1
		statusLabel.Font = Enum.Font.FredokaOne
		statusLabel.Text = "ON"
		statusLabel.TextSize = 24
		statusLabel.TextColor3 = Color3.fromRGB(110, 255, 130)
		statusLabel.TextXAlignment = Enum.TextXAlignment.Right
		statusLabel.ZIndex = 4
		statusLabel.Parent = tile
		addTextStroke(statusLabel, 2.6)

		local switchBtn = Instance.new("TextButton")
		switchBtn.Name = "ToggleSwitch"
		switchBtn.AnchorPoint = Vector2.new(1, 0.5)
		switchBtn.Position = UDim2.new(1, -18, 0.5, 0)
		switchBtn.Size = UDim2.fromOffset(86, 36)
		switchBtn.BackgroundColor3 = TRACK_BG
		switchBtn.BorderSizePixel = 0
		switchBtn.AutoButtonColor = false
		switchBtn.Text = ""
		switchBtn.ZIndex = 4
		switchBtn.Parent = tile
		addCorner(switchBtn, 8)
		addStroke(switchBtn, 3, BLACK, true)

		local knob = Instance.new("Frame")
		knob.Name = "Knob"
		knob.AnchorPoint = Vector2.new(0, 0.5)
		knob.Position = UDim2.new(1, -44, 0.5, 0)
		knob.Size = UDim2.fromOffset(40, 28)
		knob.BackgroundColor3 = WHITE
		knob.BorderSizePixel = 0
		knob.ZIndex = 5
		knob.Parent = switchBtn
		addCorner(knob, 6)
		addStroke(knob, 2.5, BLACK, true)

		local knobGrad = addGradient(knob, GREEN_TOP, GREEN_BOTTOM, 90)

		local isOn = true

		local function setVisual(val: boolean, instant: boolean?)
			isOn = val
			statusLabel.Text = if isOn then "ON" else "OFF"
			statusLabel.TextColor3 = if isOn then Color3.fromRGB(114, 255, 132) else WHITE
			knobGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, if isOn then GREEN_TOP else RED_TOP),
				ColorSequenceKeypoint.new(1, if isOn then GREEN_BOTTOM else RED_BOTTOM),
			})
			local targetPos = if isOn then UDim2.new(1, -44, 0.5, 0) else UDim2.new(0, 4, 0.5, 0)
			if instant then
				knob.Position = targetPos
			else
				TweenService:Create(knob, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Position = targetPos,
				}):Play()
			end
		end

		switchBtn.MouseEnter:Connect(function()
			UISounds.PlayHover()
		end)

		switchBtn.Activated:Connect(function()
			UISounds.PlayClick()
			setVisual(not isOn, false)
			onToggled(isOn)
		end)

		setVisual(true, true)
		return function(val: boolean)
			setVisual(val, true)
		end
	end

	-- =========================================================================
	-- ROW 1: MUSIC SLIDER
	-- =========================================================================
	local setMusicSliderVisual = createSliderRow(
		"MusicTile",
		"Music",
		"Background Music!",
		1,
		function(val: number)
			state.Music = val
			BackgroundMusic.SetVolume(val)
		end,
		function(val: number)
			state.Music = val
			BackgroundMusic.SetVolume(val)
			pushSettingsToServer()
		end
	)

	-- =========================================================================
	-- ROW 2: SFX SLIDER
	-- =========================================================================
	local setSfxSliderVisual = createSliderRow(
		"SfxTile",
		"SFX",
		"Sound Effects!",
		2,
		function(val: number)
			state.SFX = val
			UISounds.SetVolumeScale(val)
		end,
		function(val: number)
			state.SFX = val
			UISounds.SetVolumeScale(val)
			if val > 0.01 then
				UISounds.PlayClick()
			end
			pushSettingsToServer()
		end
	)

	-- =========================================================================
	-- ROW 3: VIEW OTHER'S GOBBLERS
	-- =========================================================================
	local setViewOthersVisual = createToggleRow(
		"ViewOthersTile",
		"View Other's Gobblers",
		3,
		function(val: boolean)
			state.ViewOthers = val
			BaseGoobersVisuals.SetVisibility(state.ViewOthers, state.ViewYours)
			pushSettingsToServer()
		end
	)

	-- =========================================================================
	-- ROW 4: VIEW YOUR GOBBLERS
	-- =========================================================================
	local setViewYoursVisual = createToggleRow(
		"ViewYoursTile",
		"View Your Gobblers",
		4,
		function(val: boolean)
			state.ViewYours = val
			BaseGoobersVisuals.SetVisibility(state.ViewOthers, state.ViewYours)
			pushSettingsToServer()
		end
	)

	-- =========================================================================
	-- ROW 5: REDEEM CODES
	-- =========================================================================
	local codesTile = createTile(scroll, "RedeemCodesTile", 132, 5)

	local codesTitle = Instance.new("TextLabel")
	codesTitle.Name = "Title"
	codesTitle.Position = UDim2.fromOffset(16, 8)
	codesTitle.Size = UDim2.fromOffset(260, 28)
	codesTitle.BackgroundTransparency = 1
	codesTitle.Font = Enum.Font.FredokaOne
	codesTitle.Text = "Redeem Codes"
	codesTitle.TextSize = 23
	codesTitle.TextColor3 = WHITE
	codesTitle.TextXAlignment = Enum.TextXAlignment.Left
	codesTitle.ZIndex = 4
	codesTitle.Parent = codesTile
	addTextStroke(codesTitle, 2.5)

	local inputBox = Instance.new("TextBox")
	inputBox.Name = "CodeInput"
	inputBox.Position = UDim2.fromOffset(16, 42)
	inputBox.Size = UDim2.new(1, -162, 0, 40)
	inputBox.BackgroundColor3 = TRACK_BG
	inputBox.BorderSizePixel = 0
	inputBox.ClearTextOnFocus = false
	inputBox.Font = Enum.Font.FredokaOne
	inputBox.PlaceholderText = "Enter Code..."
	inputBox.PlaceholderColor3 = Color3.fromRGB(145, 158, 182)
	inputBox.Text = ""
	inputBox.TextSize = 20
	inputBox.TextColor3 = WHITE
	inputBox.TextXAlignment = Enum.TextXAlignment.Left
	inputBox.ZIndex = 4
	inputBox.Parent = codesTile
	addCorner(inputBox, 8)
	addStroke(inputBox, 3, BLACK, true)

	local inputPad = Instance.new("UIPadding")
	inputPad.PaddingLeft = UDim.new(0, 12)
	inputPad.PaddingRight = UDim.new(0, 10)
	inputPad.Parent = inputBox

	local redeemBtn = Instance.new("TextButton")
	redeemBtn.Name = "RedeemButton"
	redeemBtn.AnchorPoint = Vector2.new(1, 0)
	redeemBtn.Position = UDim2.new(1, -16, 0, 42)
	redeemBtn.Size = UDim2.fromOffset(122, 40)
	redeemBtn.BackgroundColor3 = WHITE
	redeemBtn.BorderSizePixel = 0
	redeemBtn.AutoButtonColor = false
	redeemBtn.Font = Enum.Font.FredokaOne
	redeemBtn.Text = "Redeem"
	redeemBtn.TextSize = 22
	redeemBtn.TextColor3 = WHITE
	redeemBtn.ZIndex = 4
	redeemBtn.Parent = codesTile
	addCorner(redeemBtn, 8)
	addGradient(redeemBtn, GREEN_TOP, GREEN_BOTTOM, 90)
	addStroke(redeemBtn, 3, BLACK, true)
	addTextStroke(redeemBtn, 2.4)

	local redeemScale = Instance.new("UIScale")
	redeemScale.Parent = redeemBtn
	redeemBtn.MouseEnter:Connect(function()
		UISounds.PlayHover()
		TweenService:Create(redeemScale, TweenInfo.new(0.1), { Scale = 1.05 }):Play()
	end)
	redeemBtn.MouseLeave:Connect(function()
		TweenService:Create(redeemScale, TweenInfo.new(0.1), { Scale = 1.0 }):Play()
	end)

	local feedbackLabel = Instance.new("TextLabel")
	feedbackLabel.Name = "FeedbackLabel"
	feedbackLabel.Position = UDim2.fromOffset(16, 88)
	feedbackLabel.Size = UDim2.new(1, -32, 0, 34)
	feedbackLabel.BackgroundTransparency = 1
	feedbackLabel.Font = Enum.Font.FredokaOne
	feedbackLabel.Text = ""
	feedbackLabel.TextSize = 20
	feedbackLabel.TextWrapped = true
	feedbackLabel.TextColor3 = Color3.fromRGB(96, 255, 118)
	feedbackLabel.TextXAlignment = Enum.TextXAlignment.Left
	feedbackLabel.ZIndex = 6
	feedbackLabel.Parent = codesTile
	addTextStroke(feedbackLabel, 2.8)

	local CODE_NOTIFY_DURATION = 3.8
	local feedbackToken = 0
	local function showFeedback(text: string, color: Color3)
		feedbackToken += 1
		local token = feedbackToken
		feedbackLabel.Text = text
		feedbackLabel.TextColor3 = color
		feedbackLabel.TextTransparency = 0
		task.delay(CODE_NOTIFY_DURATION, function()
			if feedbackToken == token and feedbackLabel.Parent then
				feedbackLabel.Text = ""
			end
		end)
	end

	local function submitCode()
		local raw = inputBox.Text
		local trimmed = string.match(raw, "^%s*(.-)%s*$") or ""
		if trimmed == "" then
			UISounds.PlayError()
			showFeedback("Code Invalid or Expired!", Color3.fromRGB(255, 78, 78))
			CandyNotify.Show('❌ <font color="#FF5454">Code Invalid or Expired!</font>', CODE_NOTIFY_DURATION)
			return
		end
		UISounds.PlayClick()
		redeemCodeRequestRemote:FireServer(trimmed)
	end

	redeemBtn.Activated:Connect(submitCode)
	inputBox.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			submitCode()
		end
	end)

	redeemCodeResultRemote.OnClientEvent:Connect(function(result: any)
		if type(result) ~= "table" then
			return
		end
		local status = result.Status
		if status == "Success" then
			inputBox.Text = ""
			UISounds.PlayUpgradeCelebration()
			local rewardParts: { string } = {}
			if type(result.Cash) == "number" and result.Cash > 0 then
				table.insert(rewardParts, "+$" .. tostring(math.floor(result.Cash)))
			end
			if type(result.Strength) == "number" and result.Strength > 0 then
				table.insert(rewardParts, "+" .. tostring(math.floor(result.Strength)) .. " Strength")
			end
			local rewardSuffix = if #rewardParts > 0 then " (" .. table.concat(rewardParts, ", ") .. ")" else ""
			showFeedback("Code Redeemed!" .. rewardSuffix, Color3.fromRGB(92, 255, 112))
			CandyNotify.Show(
				'🎉 <font color="#52FF7A">Code Redeemed!</font>' .. rewardSuffix,
				CODE_NOTIFY_DURATION
			)
		elseif status == "AlreadyRedeemed" then
			UISounds.PlayError()
			showFeedback("Code Already Redeemed!", Color3.fromRGB(255, 146, 54))
			CandyNotify.Show('⚠️ <font color="#FFAE42">Code Already Redeemed!</font>', CODE_NOTIFY_DURATION)
		else
			UISounds.PlayError()
			showFeedback("Code Invalid or Expired!", Color3.fromRGB(255, 74, 74))
			CandyNotify.Show('❌ <font color="#FF5454">Code Invalid or Expired!</font>', CODE_NOTIFY_DURATION)
		end
	end)

	-- =========================================================================
	-- OPEN / CLOSE WINDOW LOGIC + GAMEPAD NAVIGATION
	-- =========================================================================
	local isOpen = false
	local modalHandle: { OnOpened: () -> (), OnClosed: () -> () }

	local function setWindowOpen(open: boolean)
		if isOpen == open then
			return
		end
		isOpen = open
		if open then
			UISounds.PlayOpen()
			local targetScale = updateResponsiveScale()
			backdrop.Visible = true
			window.Visible = true
			windowScale.Scale = targetScale * 0.86
			TweenService:Create(
				windowScale,
				TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = targetScale }
			):Play()
			modalHandle.OnOpened()
		else
			UISounds.PlayClose()
			modalHandle.OnClosed()
			backdrop.Visible = false
			window.Visible = false
		end
	end

	modalHandle = PlatformUI.RegisterModal({
		Name = "Settings",
		Frame = window,
		IsOpen = function()
			return isOpen
		end,
		Close = function()
			setWindowOpen(false)
		end,
	})

	hudButton.Activated:Connect(function()
		baseGearRotation = (baseGearRotation + 90) % 360
		local targetRot = if isHoveringHud then baseGearRotation + 45 else baseGearRotation
		TweenService:Create(gearIcon, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Rotation = targetRot,
		}):Play()
		setWindowOpen(not isOpen)
	end)

	closeBtn.Activated:Connect(function()
		setWindowOpen(false)
	end)

	backdrop.Activated:Connect(function()
		setWindowOpen(false)
	end)

	-- Keep responsive scale fresh if viewport resizes while open
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			if isOpen then
				windowScale.Scale = updateResponsiveScale()
			end
		end)
	end

	-- =========================================================================
	-- SYNC SAVED SETTINGS FROM SERVER
	-- =========================================================================
	local function applyAllSettings(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if type(payload.Music) == "number" then
			state.Music = math.clamp(payload.Music, 0, 1)
		end
		if type(payload.SFX) == "number" then
			state.SFX = math.clamp(payload.SFX, 0, 1)
		end
		if type(payload.ViewOthers) == "boolean" then
			state.ViewOthers = payload.ViewOthers
		end
		if type(payload.ViewYours) == "boolean" then
			state.ViewYours = payload.ViewYours
		end

		setMusicSliderVisual(state.Music)
		setSfxSliderVisual(state.SFX)
		setViewOthersVisual(state.ViewOthers)
		setViewYoursVisual(state.ViewYours)

		BackgroundMusic.SetVolume(state.Music)
		UISounds.SetVolumeScale(state.SFX)
		BaseGoobersVisuals.SetVisibility(state.ViewOthers, state.ViewYours)
	end

	settingsSyncRemote.OnClientEvent:Connect(applyAllSettings)

	-- Request current saved settings from server now that client is ready
	settingsSyncRemote:FireServer()
end

return Settings
