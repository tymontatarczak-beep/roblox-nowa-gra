--!strict
-- Carry Mode HUD: top "TAKE IT TO BASE!" pulsing prompt + wide 3D red "Drop" button with vector trash icon + short toast notices.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CarryHud = {}

local DROP_FILL_COLOR = Color3.fromRGB(255, 25, 25)
local DROP_STROKE_COLOR = Color3.fromRGB(120, 0, 0)
local DROP_SHADOW_FILL = Color3.fromRGB(130, 0, 0)
local DROP_SHADOW_STROKE = Color3.fromRGB(90, 0, 0)
local BANNER_TEXT_COLOR = Color3.fromRGB(255, 40, 40)
local VIGNETTE_COLOR = Color3.fromRGB(235, 22, 28)
local VIGNETTE_TRANSPARENCY_MIN = 0.42
local VIGNETTE_TRANSPARENCY_MAX = 0.80
local VIGNETTE_HALF_CYCLE_SEC = 0.55 -- ~1.1s full smooth pulse wave

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function addStroke(
	parent: Instance,
	thickness: number,
	color: Color3,
	applyMode: Enum.ApplyStrokeMode?,
	transparency: number?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	if applyMode then
		stroke.ApplyStrokeMode = applyMode
	end
	if transparency then
		stroke.Transparency = transparency
	end
	stroke.Parent = parent
	return stroke
end

local function buildTrashIcon(parent: Instance): Frame
	local icon = Instance.new("Frame")
	icon.Name = "TrashIcon"
	icon.LayoutOrder = 1
	icon.Size = UDim2.fromOffset(31, 34)
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.Parent = parent

	-- Lid handle
	local handle = Instance.new("Frame")
	handle.Name = "Handle"
	handle.AnchorPoint = Vector2.new(0.5, 0)
	handle.Position = UDim2.new(0.5, 0, 0, 0)
	handle.Size = UDim2.fromOffset(11, 4)
	handle.BackgroundColor3 = Color3.new(1, 1, 1)
	handle.BorderSizePixel = 0
	handle.Parent = icon
	corner(handle, 2)

	-- Lid bar
	local lid = Instance.new("Frame")
	lid.Name = "Lid"
	lid.AnchorPoint = Vector2.new(0.5, 0)
	lid.Position = UDim2.new(0.5, 0, 0, 3)
	lid.Size = UDim2.fromOffset(31, 5)
	lid.BackgroundColor3 = Color3.new(1, 1, 1)
	lid.BorderSizePixel = 0
	lid.Parent = icon
	corner(lid, 2)

	-- Can body (25px wide for symmetric 3-slit layout: 4 + 3 + 4 + 3 + 4 + 3 + 4 = 25)
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.AnchorPoint = Vector2.new(0.5, 0)
	body.Position = UDim2.new(0.5, 0, 0, 10)
	body.Size = UDim2.fromOffset(25, 24)
	body.BackgroundColor3 = Color3.new(1, 1, 1)
	body.BorderSizePixel = 0
	body.Parent = icon
	corner(body, 4)

	-- 3 thin red vertical cutouts inside the white body
	for i, xOffset in { 4, 11, 18 } do
		local slit = Instance.new("Frame")
		slit.Name = "Slit" .. tostring(i)
		slit.Position = UDim2.fromOffset(xOffset, 4)
		slit.Size = UDim2.fromOffset(3, 16)
		slit.BackgroundColor3 = DROP_FILL_COLOR
		slit.BorderSizePixel = 0
		slit.Parent = body
		corner(slit, 2)
	end

	return icon
end

function CarryHud.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local dropRemote = remotes:WaitForChild("DropRock") :: RemoteEvent
	local noticeRemote = remotes:WaitForChild("Notice") :: RemoteEvent
	local coreSecuredRemote = remotes:WaitForChild("CoreSecured") :: RemoteEvent

	-- Full-screen pulsing red edge vignette (IgnoreGuiInset = true, low DisplayOrder/ZIndex so it never blocks Drop)
	local vignetteGui = Instance.new("ScreenGui")
	vignetteGui.Name = "CarryVignetteGui"
	vignetteGui.ResetOnSpawn = false
	vignetteGui.IgnoreGuiInset = true
	vignetteGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	vignetteGui.DisplayOrder = 2
	vignetteGui.Enabled = false
	vignetteGui.Parent = playerGui

	local vignetteFade = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.0),
		NumberSequenceKeypoint.new(0.45, 0.55),
		NumberSequenceKeypoint.new(1, 1.0),
	})

	local vignetteEdges: { Frame } = {}
	local edgeSpecs = {
		{ name = "TopEdge", anchor = Vector2.new(0, 0), pos = UDim2.fromScale(0, 0), size = UDim2.fromScale(1, 0.22), rot = 90 },
		{ name = "BottomEdge", anchor = Vector2.new(0, 1), pos = UDim2.fromScale(0, 1), size = UDim2.fromScale(1, 0.22), rot = 270 },
		{ name = "LeftEdge", anchor = Vector2.new(0, 0), pos = UDim2.fromScale(0, 0), size = UDim2.fromScale(0.16, 1), rot = 0 },
		{ name = "RightEdge", anchor = Vector2.new(1, 0), pos = UDim2.fromScale(1, 0), size = UDim2.fromScale(0.16, 1), rot = 180 },
	}
	for _, spec in edgeSpecs do
		local edge = Instance.new("Frame")
		edge.Name = spec.name
		edge.AnchorPoint = spec.anchor
		edge.Position = spec.pos
		edge.Size = spec.size
		edge.BackgroundColor3 = VIGNETTE_COLOR
		edge.BackgroundTransparency = 1
		edge.BorderSizePixel = 0
		edge.Active = false
		edge.Selectable = false
		edge.ZIndex = 1
		edge.Parent = vignetteGui

		local grad = Instance.new("UIGradient")
		grad.Rotation = spec.rot
		grad.Transparency = vignetteFade
		grad.Parent = edge

		table.insert(vignetteEdges, edge)
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "CarryHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5
	gui.Parent = playerGui

	-- Top-center Carry Mode prompt ("TAKE IT TO BASE!")
	local bannerHolder = Instance.new("Frame")
	bannerHolder.Name = "TakeToBaseBanner"
	bannerHolder.AnchorPoint = Vector2.new(0.5, 0)
	bannerHolder.Position = UDim2.new(0.5, 0, 0, 26)
	bannerHolder.Size = UDim2.fromOffset(560, 64)
	bannerHolder.BackgroundTransparency = 1
	bannerHolder.BorderSizePixel = 0
	bannerHolder.Visible = false
	bannerHolder.Parent = gui

	local bannerScale = Instance.new("UIScale")
	bannerScale.Scale = 1
	bannerScale.Parent = bannerHolder

	local bannerShadow = Instance.new("TextLabel")
	bannerShadow.Name = "Shadow"
	bannerShadow.Position = UDim2.fromOffset(3, 5)
	bannerShadow.Size = UDim2.fromScale(1, 1)
	bannerShadow.BackgroundTransparency = 1
	bannerShadow.Font = Enum.Font.FredokaOne
	bannerShadow.Text = "TAKE IT TO BASE!"
	bannerShadow.TextSize = 52
	bannerShadow.TextColor3 = Color3.fromRGB(12, 0, 0)
	bannerShadow.TextTransparency = 0.1
	bannerShadow.ZIndex = 1
	bannerShadow.Parent = bannerHolder
	addStroke(bannerShadow, 7, Color3.new(0, 0, 0), nil, 0.1)

	local bannerLabel = Instance.new("TextLabel")
	bannerLabel.Name = "Title"
	bannerLabel.Position = UDim2.fromOffset(0, 0)
	bannerLabel.Size = UDim2.fromScale(1, 1)
	bannerLabel.BackgroundTransparency = 1
	bannerLabel.Font = Enum.Font.FredokaOne
	bannerLabel.Text = "TAKE IT TO BASE!"
	bannerLabel.TextSize = 52
	bannerLabel.TextColor3 = BANNER_TEXT_COLOR
	bannerLabel.ZIndex = 2
	bannerLabel.Parent = bannerHolder
	addStroke(bannerLabel, 6.5, Color3.new(0, 0, 0))

	-- Wide 3D candy red "Drop" button (bottom-center, raised above bottom edge)
	local dropWrapper = Instance.new("Frame")
	dropWrapper.Name = "DropButtonWrapper"
	dropWrapper.AnchorPoint = Vector2.new(0.5, 1)
	dropWrapper.Position = UDim2.new(0.5, 0, 1, -78)
	dropWrapper.Size = UDim2.fromOffset(220, 66)
	dropWrapper.BackgroundTransparency = 1
	dropWrapper.BorderSizePixel = 0
	dropWrapper.Visible = false
	dropWrapper.Parent = gui

	-- Raised 3D maroon base/shadow under the button
	local shadowBase = Instance.new("Frame")
	shadowBase.Name = "ShadowBase"
	shadowBase.Position = UDim2.fromOffset(0, 8)
	shadowBase.Size = UDim2.fromOffset(220, 58)
	shadowBase.BackgroundColor3 = DROP_SHADOW_FILL
	shadowBase.BorderSizePixel = 0
	shadowBase.ZIndex = 1
	shadowBase.Parent = dropWrapper
	corner(shadowBase, 14)
	addStroke(shadowBase, 4, DROP_SHADOW_STROKE, Enum.ApplyStrokeMode.Border)

	local button = Instance.new("TextButton")
	button.Name = "DropButton"
	button.Position = UDim2.fromOffset(0, 0)
	button.Size = UDim2.fromOffset(220, 58)
	button.BackgroundColor3 = DROP_FILL_COLOR
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = ""
	button.ZIndex = 2
	button.Parent = dropWrapper
	corner(button, 14)
	addStroke(button, 4, DROP_STROKE_COLOR, Enum.ApplyStrokeMode.Border)

	-- Subtle top candy gloss highlight
	local gloss = Instance.new("Frame")
	gloss.Name = "TopGloss"
	gloss.AnchorPoint = Vector2.new(0.5, 0)
	gloss.Position = UDim2.new(0.5, 0, 0, 4)
	gloss.Size = UDim2.new(1, -18, 0, 14)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = 0.82
	gloss.BorderSizePixel = 0
	gloss.ZIndex = 3
	gloss.Parent = button
	corner(gloss, 8)

	local contentRow = Instance.new("Frame")
	contentRow.Name = "ContentRow"
	contentRow.Size = UDim2.fromScale(1, 1)
	contentRow.BackgroundTransparency = 1
	contentRow.BorderSizePixel = 0
	contentRow.ZIndex = 4
	contentRow.Parent = button

	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Padding = UDim.new(0, 12)
	rowLayout.Parent = contentRow

	buildTrashIcon(contentRow)

	local dropLabel = Instance.new("TextLabel")
	dropLabel.Name = "DropText"
	dropLabel.LayoutOrder = 2
	dropLabel.AutomaticSize = Enum.AutomaticSize.X
	dropLabel.Size = UDim2.fromOffset(0, 44)
	dropLabel.BackgroundTransparency = 1
	dropLabel.Font = Enum.Font.FredokaOne
	dropLabel.Text = "Drop"
	dropLabel.TextSize = 36
	dropLabel.TextColor3 = Color3.new(1, 1, 1)
	dropLabel.TextYAlignment = Enum.TextYAlignment.Center
	dropLabel.Parent = contentRow
	addStroke(dropLabel, 3.5, Color3.new(0, 0, 0))

	button.MouseButton1Down:Connect(function()
		button.Position = UDim2.fromOffset(0, 4)
	end)
	button.MouseButton1Up:Connect(function()
		button.Position = UDim2.fromOffset(0, 0)
	end)
	button.MouseLeave:Connect(function()
		button.Position = UDim2.fromOffset(0, 0)
	end)
	button.Activated:Connect(function()
		dropRemote:FireServer()
	end)

	local pulseTween: Tween? = nil
	local vignetteTweens: { Tween } = {}
	local function setPulseActive(active: boolean)
		if pulseTween then
			pulseTween:Cancel()
			pulseTween = nil
		end
		for _, vt in vignetteTweens do
			vt:Cancel()
		end
		table.clear(vignetteTweens)

		bannerScale.Scale = 1
		if active then
			local tween = TweenService:Create(
				bannerScale,
				TweenInfo.new(0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Scale = 1.07 }
			)
			pulseTween = tween
			tween:Play()

			vignetteGui.Enabled = true
			local vInfo = TweenInfo.new(VIGNETTE_HALF_CYCLE_SEC, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			for _, edge in vignetteEdges do
				edge.BackgroundTransparency = VIGNETTE_TRANSPARENCY_MAX
				local vt = TweenService:Create(edge, vInfo, { BackgroundTransparency = VIGNETTE_TRANSPARENCY_MIN })
				table.insert(vignetteTweens, vt)
				vt:Play()
			end
		else
			vignetteGui.Enabled = false
			for _, edge in vignetteEdges do
				edge.BackgroundTransparency = 1
			end
		end
	end

	local function refresh()
		local carrying = player:GetAttribute("CarriedRockId") ~= nil or player:GetAttribute("CarriedRockZone") ~= nil
		dropWrapper.Visible = carrying
		bannerHolder.Visible = carrying
		if not carrying then
			button.Position = UDim2.fromOffset(0, 0)
		end
		setPulseActive(carrying)
	end
	refresh()
	player:GetAttributeChangedSignal("CarriedRockId"):Connect(refresh)
	player:GetAttributeChangedSignal("CarriedRockZone"):Connect(refresh)

	-- Short toast notices ("Hands full!", "No cores in inventory!...") positioned cleanly below the top banner
	local toast = Instance.new("TextLabel")
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 102)
	toast.AutomaticSize = Enum.AutomaticSize.X
	toast.Size = UDim2.fromOffset(0, 44)
	toast.BackgroundColor3 = Color3.fromRGB(25, 28, 40)
	toast.BackgroundTransparency = 1
	toast.TextTransparency = 1
	toast.Font = Enum.Font.GothamBold
	toast.TextSize = 22
	toast.TextColor3 = Color3.fromRGB(255, 200, 80)
	toast.Parent = gui
	corner(toast, 10)

	local toastPadding = Instance.new("UIPadding")
	toastPadding.PaddingLeft = UDim.new(0, 18)
	toastPadding.PaddingRight = UDim.new(0, 18)
	toastPadding.Parent = toast

	local token = 0
	noticeRemote.OnClientEvent:Connect(function(message: string)
		token += 1
		local mine = token
		toast.Text = message
		toast.BackgroundTransparency = 0.15
		toast.TextTransparency = 0
		task.delay(1.8, function()
			if token == mine then
				TweenService:Create(toast, TweenInfo.new(0.4), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			end
		end)
	end)

	-- Bright green candy banner when a carried core is auto-secured in Safe Zone (no dark box, thick black outline)
	local securedHolder = Instance.new("Frame")
	securedHolder.Name = "CoreSecuredBanner"
	securedHolder.AnchorPoint = Vector2.new(0.5, 0)
	securedHolder.Position = UDim2.new(0.5, 0, 0, 126)
	securedHolder.Size = UDim2.fromOffset(680, 56)
	securedHolder.BackgroundTransparency = 1
	securedHolder.BorderSizePixel = 0
	securedHolder.Visible = false
	securedHolder.ZIndex = 6
	securedHolder.Parent = gui

	local securedScale = Instance.new("UIScale")
	securedScale.Scale = 1
	securedScale.Parent = securedHolder

	local securedShadow = Instance.new("TextLabel")
	securedShadow.Name = "Shadow"
	securedShadow.Position = UDim2.fromOffset(2, 4)
	securedShadow.Size = UDim2.fromScale(1, 1)
	securedShadow.BackgroundTransparency = 1
	securedShadow.Font = Enum.Font.FredokaOne
	securedShadow.Text = "✅ Core Secured! Saved to Inventory"
	securedShadow.TextSize = 36
	securedShadow.TextColor3 = Color3.fromRGB(8, 16, 10)
	securedShadow.TextTransparency = 1
	securedShadow.ZIndex = 1
	securedShadow.Parent = securedHolder
	local securedShadowStroke = addStroke(securedShadow, 5.5, Color3.new(0, 0, 0), nil, 1)

	local securedLabel = Instance.new("TextLabel")
	securedLabel.Name = "Title"
	securedLabel.Position = UDim2.fromOffset(0, 0)
	securedLabel.Size = UDim2.fromScale(1, 1)
	securedLabel.BackgroundTransparency = 1
	securedLabel.Font = Enum.Font.FredokaOne
	securedLabel.Text = "✅ Core Secured! Saved to Inventory"
	securedLabel.TextSize = 36
	securedLabel.TextColor3 = Color3.fromRGB(92, 255, 112)
	securedLabel.TextTransparency = 1
	securedLabel.ZIndex = 2
	securedLabel.Parent = securedHolder
	local securedStroke = addStroke(securedLabel, 5.5, Color3.fromRGB(10, 14, 18), nil, 1)

	local securedToken = 0
	coreSecuredRemote.OnClientEvent:Connect(function()
		securedToken += 1
		local mine = securedToken

		securedHolder.Visible = true
		securedScale.Scale = 0.72
		securedLabel.TextTransparency = 0
		securedStroke.Transparency = 0
		securedShadow.TextTransparency = 0.45
		securedShadowStroke.Transparency = 0.5

		TweenService:Create(securedScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()

		task.delay(2.0, function()
			if securedToken ~= mine then
				return
			end
			local fadeInfo = TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(securedLabel, fadeInfo, { TextTransparency = 1 }):Play()
			TweenService:Create(securedStroke, fadeInfo, { Transparency = 1 }):Play()
			TweenService:Create(securedShadow, fadeInfo, { TextTransparency = 1 }):Play()
			TweenService:Create(securedShadowStroke, fadeInfo, { Transparency = 1 }):Play()
			TweenService:Create(securedScale, fadeInfo, { Scale = 0.92 }):Play()
			task.delay(0.34, function()
				if securedToken == mine then
					securedHolder.Visible = false
				end
			end)
		end)
	end)
end

return CarryHud
