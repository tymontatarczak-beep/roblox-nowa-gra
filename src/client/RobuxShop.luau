--!strict
-- Candy-styled Robux Shop UI (Pet Simulator 99 / Simulator vibe):
-- 1) Juicy green left-side HUD "Shop" button directly above the "Index" button.
-- 2) Centered rectangular candy modal with pop-in/out animation:
--    - Green glossy top bar ("Shop" + red "X" close button).
--    - 3 right-edge quick-scroll tabs (Featured, Strength, Cash) with smooth CanvasPosition tweening.
--    - ScrollingFrame with 3 sections:
--      * -- FEATURED -- : Magic Orb banner with 3D Magic Orb, 6 3D Gobbler chance cards, 1/3/10 Orb buttons.
--      * -- STRENGTH -- : DOUBLE Your STRENGTH! banner (live x1 > x2), UPGRADE ROCK! banner (3D current > next rock),
--                         and 3 Strength Pack cards.
--      * -- CASH --     : 3 Cash Pack cards.
-- ZERO external rbxassetid:// assets — pure UI primitives & 3D ViewportFrames.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local ShopConfig = require(Shared:WaitForChild("ShopConfig"))
local TrainingConfig = require(Shared:WaitForChild("TrainingConfig"))
local PlatformUI = require(script.Parent.PlatformUI)
local UISounds = require(script.Parent.UISounds)

local RobuxShop = {}

-- Positioned directly above the Index button (Index is at Y_SCALE = 0.46, Y_OFFSET = -34, height = 56)
local HUD_BTN_Y_SCALE = 0.46
local HUD_BTN_Y_OFFSET = -100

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
	gloss.Size = UDim2.new(0.95, 0, 0.34, 0)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = transparency or 0.74
	gloss.BorderSizePixel = 0
	gloss.Active = false
	gloss.ZIndex = (if parent:IsA("GuiObject") then parent.ZIndex else 1) + 1
	gloss.Parent = parent
	addCorner(gloss, cornerPx)
	return gloss
end

local function getRarityColors(rarity: string): (Color3, Color3)
	if rarity == "Uncommon" then
		return rgb(92, 248, 96), rgb(34, 186, 52)
	elseif rarity == "Rare" then
		return rgb(74, 186, 255), rgb(26, 98, 228)
	elseif rarity == "Epic" then
		return rgb(224, 92, 255), rgb(138, 36, 206)
	elseif rarity == "Legendary" then
		return rgb(255, 228, 72), rgb(238, 146, 18)
	elseif rarity == "Mythic" then
		return rgb(255, 78, 108), rgb(186, 18, 52)
	end
	return rgb(168, 176, 192), rgb(112, 120, 136)
end

-- Pure-UI crisp white shopping cart icon with thick black outline (matches screenshot 1)
local function buildShoppingCartIcon(parent: Instance)
	local baseZ = (if parent:IsA("GuiObject") then parent.ZIndex else 8) + 1
	local dark = rgb(12, 16, 18)
	local white = Color3.new(1, 1, 1)

	local holder = Instance.new("Frame")
	holder.Name = "CartIcon"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(0.92, 0.92)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.ZIndex = baseZ
	holder.Parent = parent

	-- Handle bar (top-left)
	local handle = Instance.new("Frame")
	handle.Position = UDim2.fromScale(0.06, 0.16)
	handle.Size = UDim2.fromScale(0.24, 0.11)
	handle.BackgroundColor3 = white
	handle.BorderSizePixel = 0
	handle.ZIndex = baseZ + 2
	handle.Parent = holder
	addCorner(handle, 4)
	addStroke(handle, 2.4, dark, true)

	-- Slanted stem
	local stem = Instance.new("Frame")
	stem.Position = UDim2.fromScale(0.21, 0.18)
	stem.Size = UDim2.fromScale(0.11, 0.44)
	stem.Rotation = -14
	stem.BackgroundColor3 = white
	stem.BorderSizePixel = 0
	stem.ZIndex = baseZ + 1
	stem.Parent = holder
	addCorner(stem, 4)
	addStroke(stem, 2.4, dark, true)

	-- Main cart basket
	local basket = Instance.new("Frame")
	basket.Position = UDim2.fromScale(0.26, 0.28)
	basket.Size = UDim2.fromScale(0.64, 0.36)
	basket.Rotation = -4
	basket.BackgroundColor3 = white
	basket.BorderSizePixel = 0
	basket.ZIndex = baseZ + 2
	basket.Parent = holder
	addCorner(basket, 6)
	addStroke(basket, 2.6, dark, true)

	-- Inner basket detail line
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromScale(0.5, 0.5)
	bar.Size = UDim2.fromScale(0.72, 0.18)
	bar.BackgroundColor3 = rgb(206, 224, 212)
	bar.BorderSizePixel = 0
	bar.ZIndex = baseZ + 3
	bar.Parent = basket
	addCorner(bar, 3)

	-- Two wheels
	for _, xPos in { 0.38, 0.74 } do
		local wheel = Instance.new("Frame")
		wheel.AnchorPoint = Vector2.new(0.5, 0.5)
		wheel.Position = UDim2.fromScale(xPos, 0.80)
		wheel.Size = UDim2.fromScale(0.20, 0.20)
		wheel.BackgroundColor3 = white
		wheel.BorderSizePixel = 0
		wheel.ZIndex = baseZ + 3
		wheel.Parent = holder
		addCorner(wheel, 99)
		addStroke(wheel, 2.4, dark, true)
	end
end

-- Pure-UI Robux octagon emblem (white with thick black outline)
local function buildRobuxEmblem(parent: Instance, sizePx: number, zIndex: number): Frame
	local outer = Instance.new("Frame")
	outer.Name = "RobuxIcon"
	outer.Size = UDim2.fromOffset(sizePx, sizePx)
	outer.BackgroundColor3 = Color3.new(1, 1, 1)
	outer.BorderSizePixel = 0
	outer.Active = false
	outer.ZIndex = zIndex
	outer.Parent = parent
	addCorner(outer, math.floor(sizePx * 0.28))
	addStroke(outer, 2.4, rgb(14, 18, 22), true)

	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(0.68, 0.68)
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel = 0
	ring.ZIndex = zIndex + 1
	ring.Parent = outer
	addCorner(ring, 4)
	addStroke(ring, 2.0, rgb(18, 24, 28), true)

	local center = Instance.new("Frame")
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.Position = UDim2.fromScale(0.5, 0.5)
	center.Size = UDim2.fromScale(0.32, 0.32)
	center.BackgroundColor3 = rgb(18, 24, 28)
	center.BorderSizePixel = 0
	center.ZIndex = zIndex + 2
	center.Parent = outer
	addCorner(center, 2)

	return outer
end

-- Pure-UI Candy Potion Bottle icon (cork, neck, glossy round flask with colored liquid)
local function buildPotionBottleIcon(parent: Instance, liquidColor: Color3, baseZ: number, isBundle: boolean?)
	local dark = rgb(16, 16, 24)
	local holder = Instance.new("Frame")
	holder.Name = "PotionIcon"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.ZIndex = baseZ
	holder.Parent = parent

	local function makeFlask(xScale: number, yScale: number, scaleMult: number, col: Color3, rot: number, zOff: number)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(xScale, yScale)
		f.Size = UDim2.fromScale(0.58 * scaleMult, 0.78 * scaleMult)
		f.Rotation = rot
		f.BackgroundTransparency = 1
		f.ZIndex = baseZ + zOff
		f.Parent = holder

		-- Cork
		local cork = Instance.new("Frame")
		cork.AnchorPoint = Vector2.new(0.5, 0)
		cork.Position = UDim2.fromScale(0.5, 0.02)
		cork.Size = UDim2.fromScale(0.32, 0.16)
		cork.BackgroundColor3 = rgb(212, 146, 82)
		cork.BorderSizePixel = 0
		cork.ZIndex = baseZ + zOff + 1
		cork.Parent = f
		addCorner(cork, 4)
		addStroke(cork, 2.0, dark, true)

		-- Glass neck
		local neck = Instance.new("Frame")
		neck.AnchorPoint = Vector2.new(0.5, 0)
		neck.Position = UDim2.fromScale(0.5, 0.16)
		neck.Size = UDim2.fromScale(0.42, 0.16)
		neck.BackgroundColor3 = rgb(228, 244, 255)
		neck.BorderSizePixel = 0
		neck.ZIndex = baseZ + zOff + 2
		neck.Parent = f
		addCorner(neck, 4)
		addStroke(neck, 2.2, dark, true)

		-- Round glass bulb
		local bulb = Instance.new("Frame")
		bulb.AnchorPoint = Vector2.new(0.5, 1)
		bulb.Position = UDim2.fromScale(0.5, 0.98)
		bulb.Size = UDim2.fromScale(0.92, 0.70)
		bulb.BackgroundColor3 = col
		bulb.BorderSizePixel = 0
		bulb.ClipsDescendants = true
		bulb.ZIndex = baseZ + zOff + 1
		bulb.Parent = f
		addCorner(bulb, 99)
		addStroke(bulb, 2.6, dark, true)
		addGradient(bulb, col:Lerp(Color3.new(1, 1, 1), 0.28), col:Lerp(rgb(18, 16, 32), 0.25), 90)

		-- Shine dot
		local shine = Instance.new("Frame")
		shine.Position = UDim2.fromScale(0.18, 0.18)
		shine.Size = UDim2.fromScale(0.24, 0.34)
		shine.Rotation = 18
		shine.BackgroundColor3 = Color3.new(1, 1, 1)
		shine.BackgroundTransparency = 0.35
		shine.BorderSizePixel = 0
		shine.ZIndex = baseZ + zOff + 3
		shine.Parent = bulb
		addCorner(shine, 99)
	end

	if isBundle then
		makeFlask(0.26, 0.56, 0.78, rgb(58, 224, 255), -14, 0)
		makeFlask(0.74, 0.56, 0.78, rgb(72, 248, 96), 14, 0)
		makeFlask(0.50, 0.50, 0.92, rgb(246, 78, 220), 0, 4)
	else
		makeFlask(0.50, 0.52, 1.0, liquidColor, -8, 0)
	end
end

-- Pure-UI Right-Edge Tab Icons (Featured price tag, Passes golden ticket, Potions flask, Strength dumbbell, Cash stack)
local function buildTabIcon(parent: Instance, kind: "Featured" | "Passes" | "Potions" | "Strength" | "Cash", baseZ: number)
	local dark = rgb(16, 16, 24)
	if kind == "Potions" then
		buildPotionBottleIcon(parent, rgb(224, 86, 255), baseZ, false)
		return
	end
	if kind == "Featured" then
		local tag = Instance.new("Frame")
		tag.AnchorPoint = Vector2.new(0.5, 0.5)
		tag.Position = UDim2.fromScale(0.5, 0.48)
		tag.Size = UDim2.fromOffset(34, 40)
		tag.Rotation = -18
		tag.BackgroundColor3 = rgb(255, 114, 34)
		tag.BorderSizePixel = 0
		tag.ZIndex = baseZ
		tag.Parent = parent
		addCorner(tag, 8)
		addStroke(tag, 2.8, dark, true)
		addGradient(tag, rgb(255, 162, 46), rgb(228, 52, 26), 90)

		local hole = Instance.new("Frame")
		hole.AnchorPoint = Vector2.new(0.5, 0.5)
		hole.Position = UDim2.fromScale(0.5, 0.18)
		hole.Size = UDim2.fromOffset(7, 7)
		hole.BackgroundColor3 = rgb(255, 236, 148)
		hole.BorderSizePixel = 0
		hole.ZIndex = baseZ + 1
		hole.Parent = tag
		addCorner(hole, 99)
		addStroke(hole, 1.6, dark, true)

		local pct = Instance.new("TextLabel")
		pct.AnchorPoint = Vector2.new(0.5, 0.5)
		pct.Position = UDim2.fromScale(0.5, 0.62)
		pct.Size = UDim2.fromScale(0.9, 0.6)
		pct.BackgroundTransparency = 1
		pct.Font = Enum.Font.FredokaOne
		pct.Text = "%"
		pct.TextScaled = true
		pct.TextColor3 = rgb(255, 244, 128)
		pct.ZIndex = baseZ + 2
		pct.Parent = tag
		addStroke(pct, 2.4, dark, false)
	elseif kind == "Passes" then
		-- Golden candy VIP Gamepass ticket with star emblem
		local ticket = Instance.new("Frame")
		ticket.AnchorPoint = Vector2.new(0.5, 0.5)
		ticket.Position = UDim2.fromScale(0.5, 0.5)
		ticket.Size = UDim2.fromOffset(40, 30)
		ticket.Rotation = -12
		ticket.BackgroundColor3 = rgb(255, 214, 52)
		ticket.BorderSizePixel = 0
		ticket.ZIndex = baseZ
		ticket.Parent = parent
		addCorner(ticket, 8)
		addStroke(ticket, 2.8, dark, true)
		addGradient(ticket, rgb(255, 238, 108), rgb(242, 148, 24), 90)

		local starLbl = Instance.new("TextLabel")
		starLbl.AnchorPoint = Vector2.new(0.5, 0.5)
		starLbl.Position = UDim2.fromScale(0.5, 0.5)
		starLbl.Size = UDim2.fromScale(0.85, 0.85)
		starLbl.BackgroundTransparency = 1
		starLbl.Font = Enum.Font.FredokaOne
		starLbl.Text = "★"
		starLbl.TextScaled = true
		starLbl.TextColor3 = Color3.new(1, 1, 1)
		starLbl.ZIndex = baseZ + 2
		starLbl.Parent = ticket
		addStroke(starLbl, 2.2, rgb(120, 56, 12), false)
	elseif kind == "Strength" then
		-- Candy blue-gold power dumbbell / muscle emblem
		local badge = Instance.new("Frame")
		badge.AnchorPoint = Vector2.new(0.5, 0.5)
		badge.Position = UDim2.fromScale(0.5, 0.48)
		badge.Size = UDim2.fromOffset(44, 44)
		badge.BackgroundColor3 = rgb(52, 186, 255)
		badge.BorderSizePixel = 0
		badge.ZIndex = baseZ
		badge.Parent = parent
		addCorner(badge, 12)
		addStroke(badge, 3.0, dark, true)
		addGradient(badge, rgb(92, 224, 255), rgb(26, 114, 238), 90)

		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5, 0.5)
		bar.Size = UDim2.fromOffset(30, 8)
		bar.Rotation = -26
		bar.BackgroundColor3 = rgb(232, 242, 255)
		bar.BorderSizePixel = 0
		bar.ZIndex = baseZ + 1
		bar.Parent = badge
		addCorner(bar, 4)
		addStroke(bar, 2.2, dark, true)

		for _, side in { -1, 1 } do
			local weight = Instance.new("Frame")
			weight.AnchorPoint = Vector2.new(0.5, 0.5)
			weight.Position = UDim2.new(0.5, side * 12, 0.5, -side * 6)
			weight.Size = UDim2.fromOffset(10, 22)
			weight.Rotation = -26
			weight.BackgroundColor3 = rgb(255, 212, 56)
			weight.BorderSizePixel = 0
			weight.ZIndex = baseZ + 2
			weight.Parent = badge
			addCorner(weight, 4)
			addStroke(weight, 2.2, dark, true)
		end
	else
		-- Crisp stacked cash bills icon (like screenshot 2/3)
		for i = 0, 1 do
			local bill = Instance.new("Frame")
			bill.AnchorPoint = Vector2.new(0.5, 0.5)
			bill.Position = UDim2.new(0.5, i * 3 - 2, 0.5, -i * 5 + 4)
			bill.Size = UDim2.fromOffset(44, 28)
			bill.Rotation = -12
			bill.BackgroundColor3 = if i == 1 then rgb(88, 238, 92) else rgb(48, 178, 62)
			bill.BorderSizePixel = 0
			bill.ZIndex = baseZ + i
			bill.Parent = parent
			addCorner(bill, 6)
			addStroke(bill, 2.8, dark, true)

			if i == 1 then
				local band = Instance.new("Frame")
				band.AnchorPoint = Vector2.new(0.5, 0.5)
				band.Position = UDim2.fromScale(0.5, 0.5)
				band.Size = UDim2.fromScale(0.32, 0.96)
				band.BackgroundColor3 = rgb(255, 224, 78)
				band.BorderSizePixel = 0
				band.ZIndex = baseZ + 2
				band.Parent = bill
				addStroke(band, 1.8, dark, true)

				local sym = Instance.new("TextLabel")
				sym.Size = UDim2.fromScale(1, 1)
				sym.BackgroundTransparency = 1
				sym.Font = Enum.Font.FredokaOne
				sym.Text = "$"
				sym.TextScaled = true
				sym.TextColor3 = rgb(22, 118, 34)
				sym.ZIndex = baseZ + 3
				sym.Parent = band
			end
		end
	end
end

-- Populates a ViewportFrame with a 3D model, auto-framed cleanly
local function mountModelInViewport(vp: ViewportFrame, model: Model, fov: number, yawDeg: number, pitchDeg: number): (Model, Vector3)
	for _, child in vp:GetChildren() do
		if not child:IsA("Camera") then
			child:Destroy()
		end
	end

	local cam = vp:FindFirstChildOfClass("Camera")
	if not cam then
		cam = Instance.new("Camera")
		cam.Parent = vp
		vp.CurrentCamera = cam
	end
	cam.FieldOfView = fov

	vp.Ambient = rgb(238, 242, 252)
	vp.LightColor = rgb(255, 252, 244)
	vp.LightDirection = Vector3.new(-0.8, -1.0, 0.9)

	model.Parent = vp
	local bbCFrame, bbSize = model:GetBoundingBox()
	local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
	local radius = math.max(0.85, bbSize.Magnitude * 0.5)
	local camDist = (radius / math.sin(math.rad(fov * 0.5))) * 0.92

	model:PivotTo(CFrame.Angles(math.rad(pitchDeg), math.rad(yawDeg), 0) * CFrame.new(-centerOffset))
	cam.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.14, -camDist), Vector3.new(0, 0, 0))
	return model, centerOffset
end

-- Populates a ViewportFrame with a Training Rock preview (strips BillboardGui & Prompt)
local function mountTrainingRockInViewport(vp: ViewportFrame, level: number)
	local model = TrainingConfig.BuildTreadmillModel(level, CFrame.new(0, 0, 0))
	for _, desc in model:GetDescendants() do
		if desc:IsA("BillboardGui") or desc:IsA("ProximityPrompt") or desc:IsA("ParticleEmitter") then
			desc:Destroy()
		elseif desc.Name == "Belt" or desc.Name == "PadRim" or desc.Name == "PadNeonTrim" then
			desc:Destroy()
		end
	end
	mountModelInViewport(vp, model, 34, 210, -10)
end

-- Creates a candy green Robux purchase button with hover/press micro-animation
local function makeRobuxBuyButton(
	parent: Instance,
	price: number,
	size: UDim2,
	pos: UDim2,
	anchor: Vector2,
	zIndex: number,
	onClick: () -> ()
): (TextButton, TextLabel, UIGradient, Frame)
	local holder = Instance.new("Frame")
	holder.Name = "BuyBtnHolder"
	holder.AnchorPoint = anchor
	holder.Position = pos
	holder.Size = size
	holder.BackgroundTransparency = 1
	holder.ZIndex = zIndex
	holder.Parent = parent

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = holder

	local bevel = Instance.new("Frame")
	bevel.Name = "Bevel"
	bevel.Position = UDim2.fromOffset(0, 4)
	bevel.Size = UDim2.new(1, 0, 1, -4)
	bevel.BackgroundColor3 = rgb(16, 128, 22)
	bevel.BorderSizePixel = 0
	bevel.ZIndex = zIndex
	bevel.Parent = holder
	addCorner(bevel, 10)
	addStroke(bevel, 3.0, rgb(12, 24, 14), true)

	local btn = Instance.new("TextButton")
	btn.Name = "BuyButton"
	btn.Position = UDim2.fromOffset(0, 0)
	btn.Size = UDim2.new(1, 0, 1, -4)
	btn.BackgroundColor3 = Color3.new(1, 1, 1)
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ClipsDescendants = true
	btn.ZIndex = zIndex + 1
	btn.Parent = holder
	addCorner(btn, 10)
	addStroke(btn, 3.0, rgb(12, 24, 14), true)
	local grad = addGradient(btn, rgb(114, 255, 62), rgb(34, 206, 28), 90)
	addGloss(btn, 8, 0.72)

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.Active = false
	content.ZIndex = zIndex + 3
	content.Parent = btn

	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 6)
	list.Parent = content

	local icon = buildRobuxEmblem(content, 20, zIndex + 4)
	icon.LayoutOrder = 1

	local priceLbl = Instance.new("TextLabel")
	priceLbl.Name = "PriceLabel"
	priceLbl.LayoutOrder = 2
	priceLbl.AutomaticSize = Enum.AutomaticSize.X
	priceLbl.Size = UDim2.new(0, 0, 0.86, 0)
	priceLbl.BackgroundTransparency = 1
	priceLbl.Font = Enum.Font.FredokaOne
	priceLbl.Text = tostring(price)
	priceLbl.TextColor3 = Color3.new(1, 1, 1)
	priceLbl.TextSize = 24
	priceLbl.ZIndex = zIndex + 4
	priceLbl.Parent = content
	addStroke(priceLbl, 3.0, rgb(12, 16, 18), false)

	btn.MouseEnter:Connect(function()
		if not btn.Active then
			return
		end
		UISounds.PlayHover()
		TweenService:Create(scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.05 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		btn.Position = UDim2.fromOffset(0, 0)
	end)
	btn.MouseButton1Down:Connect(function()
		if not btn.Active then
			return
		end
		btn.Position = UDim2.fromOffset(0, 3)
		TweenService:Create(scale, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 0.96 }):Play()
	end)
	btn.MouseButton1Up:Connect(function()
		if not btn.Active then
			return
		end
		btn.Position = UDim2.fromOffset(0, 0)
		TweenService:Create(scale, TweenInfo.new(0.1, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.04 }):Play()
	end)
	btn.Activated:Connect(function()
		if not btn.Active then
			return
		end
		UISounds.PlayClick()
		onClick()
	end)

	return btn, priceLbl, grad, icon
end

local function makeSectionHeader(parent: Instance, text: string, color: Color3, layoutOrder: number, zIndex: number): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = "Header_" .. text
	lbl.LayoutOrder = layoutOrder
	lbl.Size = UDim2.new(1, 0, 0, 34)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextSize = 28
	lbl.ZIndex = zIndex
	lbl.Parent = parent
	addStroke(lbl, 3.6, rgb(12, 14, 20), false)
	return lbl
end

function RobuxShop.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")

	local requestPurchaseRemote = remotes:WaitForChild("RequestShopPurchase") :: RemoteEvent
	local requestStateRemote = remotes:WaitForChild("RequestShopState") :: RemoteEvent
	local stateSyncRemote = remotes:WaitForChild("ShopStateSync") :: RemoteEvent
	local purchaseResultRemote = remotes:WaitForChild("ShopPurchaseResult") :: RemoteEvent
	local trainingUpgradedRemote = remotes:WaitForChild("TrainingUpgraded") :: RemoteEvent

	local isOpen = false
	local strengthDoubles = 0
	local trainingLevel = 1
	local ownedGamepasses: { [string]: boolean } = {}
	local countdownRemaining = ShopConfig.MagicOrb.CountdownSeconds

	local function isGamepassOwnedOnClient(gp: ShopConfig.ShopGamepass): boolean
		local hasPassAttrName = "HasPass_" .. tostring(gp.GamepassId)
		return player:GetAttribute(hasPassAttrName) == true
	end

	local function requestBuy(productKey: string)
		local gp = ShopConfig.GetGamepassByKey(productKey)
		if gp then
			if isGamepassOwnedOnClient(gp) then
				return
			end
			if gp.GamepassId > 0 then
				pcall(function()
					MarketplaceService:PromptGamePassPurchase(player, gp.GamepassId)
				end)
				return
			end
		end
		requestPurchaseRemote:FireServer(productKey)
	end

	-- =========================================================================
	-- ScreenGui
	-- =========================================================================
	local gui = Instance.new("ScreenGui")
	gui.Name = "RobuxShopGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 16
	gui.Parent = playerGui

	-- =========================================================================
	-- 1) LEFT-SIDE HUD "Shop" BUTTON (directly above "Index")
	-- =========================================================================
	local hudBtnHolder = Instance.new("Frame")
	hudBtnHolder.Name = "ShopHudButtonHolder"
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
			hudBtnHolder.Position = UDim2.new(0.015, 0, 0.43, 0)
			hudBaseScale = if vp.X < 720 then 0.68 else 0.78
		else
			hudBtnHolder.Position = UDim2.new(0, 12, HUD_BTN_Y_SCALE, HUD_BTN_Y_OFFSET)
			hudBaseScale = 1
		end
		hudBtnScale.Scale = hudBaseScale
	end)

	local hudBevel = Instance.new("Frame")
	hudBevel.Name = "Bevel"
	hudBevel.Position = UDim2.fromOffset(0, 4)
	hudBevel.Size = UDim2.new(1, 0, 1, -4)
	hudBevel.BackgroundColor3 = rgb(16, 126, 12)
	hudBevel.BorderSizePixel = 0
	hudBevel.ZIndex = 5
	hudBevel.Parent = hudBtnHolder
	addCorner(hudBevel, 12)
	addStroke(hudBevel, 3.8, rgb(10, 42, 10), true)

	local hudBtn = Instance.new("TextButton")
	hudBtn.Name = "ShopButton"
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
	addStroke(hudBtn, 3.8, rgb(10, 42, 10), true)
	addGradient(hudBtn, rgb(138, 255, 24), rgb(44, 224, 18), 90)
	addGloss(hudBtn, 9, 0.72)

	-- Inner light-lime candy rim (like screenshot 1)
	local innerRim = Instance.new("Frame")
	innerRim.Size = UDim2.new(1, -6, 1, -6)
	innerRim.Position = UDim2.fromOffset(3, 3)
	innerRim.BackgroundTransparency = 1
	innerRim.Active = false
	innerRim.ZIndex = 7
	innerRim.Parent = hudBtn
	addCorner(innerRim, 9)
	addStroke(innerRim, 2.0, rgb(198, 255, 168), true)

	-- Subtle candy square tiles inside the Shop button (matches screenshot 1)
	for i = 0, 3 do
		local sq = Instance.new("Frame")
		sq.Name = "Tile_" .. tostring(i)
		sq.Position = UDim2.fromOffset(12 + i * 34, 12 + (i % 2) * 14)
		sq.Size = UDim2.fromOffset(18, 18)
		sq.BackgroundColor3 = rgb(24, 178, 14)
		sq.BackgroundTransparency = 0.72
		sq.BorderSizePixel = 0
		sq.Active = false
		sq.ZIndex = 6
		sq.Parent = hudBtn
		addCorner(sq, 4)
	end

	local hudIconHost = Instance.new("Frame")
	hudIconHost.Name = "IconHost"
	hudIconHost.AnchorPoint = Vector2.new(0, 0.5)
	hudIconHost.Position = UDim2.new(0, 10, 0.5, 0)
	hudIconHost.Size = UDim2.fromOffset(38, 38)
	hudIconHost.BackgroundTransparency = 1
	hudIconHost.ZIndex = 8
	hudIconHost.Parent = hudBtn
	buildShoppingCartIcon(hudIconHost)

	local hudLabel = Instance.new("TextLabel")
	hudLabel.Name = "Title"
	hudLabel.AnchorPoint = Vector2.new(0, 0.5)
	hudLabel.Position = UDim2.new(0, 54, 0.5, -1)
	hudLabel.Size = UDim2.new(1, -60, 0.85, 0)
	hudLabel.BackgroundTransparency = 1
	hudLabel.Font = Enum.Font.FredokaOne
	hudLabel.Text = "Shop"
	hudLabel.TextColor3 = Color3.new(1, 1, 1)
	hudLabel.TextScaled = true
	hudLabel.TextXAlignment = Enum.TextXAlignment.Left
	hudLabel.ZIndex = 9
	hudLabel.Parent = hudBtn
	addStroke(hudLabel, 3.8, rgb(10, 14, 14), false)

	local hudLabelConstraint = Instance.new("UITextSizeConstraint")
	hudLabelConstraint.MaxTextSize = 30
	hudLabelConstraint.MinTextSize = 14
	hudLabelConstraint.Parent = hudLabel

	-- Hover & press micro-animations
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

	-- =========================================================================
	-- 2) CENTERED "Shop" MODAL WINDOW + RIGHT-EDGE TABS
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

	-- Outer wrapper holds BOTH the main modal frame and the right-edge quick-scroll tabs
	local modalRoot = Instance.new("Frame")
	modalRoot.Name = "ShopModalRoot"
	modalRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	modalRoot.Position = UDim2.fromScale(0.45, 0.5)
	modalRoot.Size = UDim2.fromScale(0.62, 0.70)
	modalRoot.BackgroundTransparency = 1
	modalRoot.Visible = false
	modalRoot.ZIndex = 22
	modalRoot.Parent = gui

	local modalAspect = Instance.new("UIAspectRatioConstraint")
	modalAspect.AspectRatio = 1.66
	modalAspect.DominantAxis = Enum.DominantAxis.Width
	modalAspect.Parent = modalRoot

	local modalSizeConstraint = Instance.new("UISizeConstraint")
	modalSizeConstraint.MinSize = Vector2.new(360, 220)
	modalSizeConstraint.MaxSize = Vector2.new(860, 520)
	modalSizeConstraint.Parent = modalRoot

	local modalScale = Instance.new("UIScale")
	modalScale.Scale = 0.85
	modalScale.Parent = modalRoot

	local modal = Instance.new("Frame")
	modal.Name = "ShopWindow"
	modal.Size = UDim2.fromScale(1, 1)
	modal.BackgroundColor3 = rgb(44, 48, 62)
	modal.BorderSizePixel = 0
	modal.ClipsDescendants = true
	modal.ZIndex = 22
	modal.Parent = modalRoot
	addCorner(modal, 16)
	addStroke(modal, 4.5, rgb(14, 16, 22), true)

	-- Top Juicy Green Bar
	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Size = UDim2.new(1, 0, 0, 54)
	topBar.BackgroundColor3 = Color3.new(1, 1, 1)
	topBar.BorderSizePixel = 0
	topBar.ClipsDescendants = true
	topBar.ZIndex = 25
	topBar.Parent = modal
	addGradient(topBar, rgb(124, 255, 56), rgb(44, 212, 32), 90)
	addGloss(topBar, 10, 0.72)

	-- Diagonal gloss accents on top bar (matches screenshots 2 & 3)
	for i = 0, 2 do
		local stripe = Instance.new("Frame")
		stripe.Position = UDim2.new(0.42 + i * 0.14, 0, -0.3, 0)
		stripe.Size = UDim2.new(0, 32, 1.8, 0)
		stripe.Rotation = 24
		stripe.BackgroundColor3 = Color3.new(1, 1, 1)
		stripe.BackgroundTransparency = 0.82
		stripe.BorderSizePixel = 0
		stripe.ZIndex = 25
		stripe.Parent = topBar
	end

	local topDivider = Instance.new("Frame")
	topDivider.AnchorPoint = Vector2.new(0, 1)
	topDivider.Position = UDim2.fromScale(0, 1)
	topDivider.Size = UDim2.new(1, 0, 0, 4)
	topDivider.BackgroundColor3 = rgb(14, 16, 22)
	topDivider.BorderSizePixel = 0
	topDivider.ZIndex = 26
	topDivider.Parent = topBar

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Name = "ShopTitle"
	titleLbl.AnchorPoint = Vector2.new(0, 0.5)
	titleLbl.Position = UDim2.new(0, 18, 0.5, -2)
	titleLbl.Size = UDim2.new(0, 160, 0.84, 0)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.FredokaOne
	titleLbl.Text = "Shop"
	titleLbl.TextColor3 = Color3.new(1, 1, 1)
	titleLbl.TextScaled = true
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.ZIndex = 27
	titleLbl.Parent = topBar
	addStroke(titleLbl, 4.0, rgb(12, 16, 18), false)

	-- Red X Close Button
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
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

	local closeTextStroke = Instance.new("UIStroke")
	closeTextStroke.Color = rgb(16, 12, 18)
	closeTextStroke.Thickness = 2.6
	closeTextStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	closeTextStroke.Parent = closeBtn

	-- =========================================================================
	-- SCROLLING CONTENT BODY
	-- =========================================================================
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ShopScroll"
	scroll.Position = UDim2.fromOffset(0, 54)
	scroll.Size = UDim2.new(1, 0, 1, -54)
	scroll.BackgroundColor3 = rgb(44, 48, 62)
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 8
	scroll.ScrollBarImageColor3 = rgb(156, 168, 194)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ZIndex = 23
	scroll.Parent = modal

	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingTop = UDim.new(0, 10)
	scrollPad.PaddingBottom = UDim.new(0, 22)
	scrollPad.PaddingLeft = UDim.new(0, 16)
	scrollPad.PaddingRight = UDim.new(0, 18)
	scrollPad.Parent = scroll

	local scrollLayout = Instance.new("UIListLayout")
	scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
	scrollLayout.Padding = UDim.new(0, 12)
	scrollLayout.Parent = scroll

	-- =========================================================================
	-- SECTION 1: -- FEATURED -- (MAGIC ORB)
	-- =========================================================================
	local featuredHeader = makeSectionHeader(scroll, "-- FEATURED --", rgb(255, 228, 72), 1, 25)

	local orbBanner = Instance.new("Frame")
	orbBanner.Name = "MagicOrbBanner"
	orbBanner.LayoutOrder = 2
	orbBanner.Size = UDim2.new(1, 0, 0, 266)
	orbBanner.BackgroundColor3 = Color3.new(1, 1, 1)
	orbBanner.BorderSizePixel = 0
	orbBanner.ClipsDescendants = true
	orbBanner.ZIndex = 24
	orbBanner.Parent = scroll
	addCorner(orbBanner, 14)
	addStroke(orbBanner, 3.6, rgb(255, 206, 72), true)
	addGradient(orbBanner, rgb(146, 32, 224), rgb(52, 18, 124), 115)

	-- Decorative arcane crystal glow behind the Magic Orb
	local orbGlow = Instance.new("Frame")
	orbGlow.AnchorPoint = Vector2.new(0.5, 0.5)
	orbGlow.Position = UDim2.fromScale(0.13, 0.52)
	orbGlow.Size = UDim2.fromOffset(176, 176)
	orbGlow.BackgroundColor3 = rgb(118, 236, 255)
	orbGlow.BackgroundTransparency = 0.72
	orbGlow.BorderSizePixel = 0
	orbGlow.ZIndex = 24
	orbGlow.Parent = orbBanner
	addCorner(orbGlow, 99)

	-- "New!" rainbow badge
	local newBadge = Instance.new("TextLabel")
	newBadge.Name = "NewBadge"
	newBadge.Position = UDim2.fromOffset(12, 10)
	newBadge.Size = UDim2.fromOffset(72, 28)
	newBadge.BackgroundColor3 = Color3.new(1, 1, 1)
	newBadge.BorderSizePixel = 0
	newBadge.Font = Enum.Font.FredokaOne
	newBadge.Text = "New!"
	newBadge.TextColor3 = Color3.new(1, 1, 1)
	newBadge.TextSize = 20
	newBadge.ZIndex = 27
	newBadge.Parent = orbBanner
	addCorner(newBadge, 7)
	addStroke(newBadge, 2.6, rgb(14, 16, 24), true)
	addGradient(newBadge, rgb(56, 214, 255), rgb(72, 242, 118), 0)

	local newTextStroke = Instance.new("UIStroke")
	newTextStroke.Color = rgb(14, 16, 24)
	newTextStroke.Thickness = 2.4
	newTextStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	newTextStroke.Parent = newBadge

	local orbTitle = Instance.new("TextLabel")
	orbTitle.Name = "MagicOrbTitle"
	orbTitle.Position = UDim2.fromOffset(94, 6)
	orbTitle.Size = UDim2.fromOffset(230, 34)
	orbTitle.BackgroundTransparency = 1
	orbTitle.Font = Enum.Font.FredokaOne
	orbTitle.Text = ShopConfig.MagicOrb.Title
	orbTitle.TextColor3 = rgb(255, 228, 62)
	orbTitle.TextScaled = true
	orbTitle.TextXAlignment = Enum.TextXAlignment.Left
	orbTitle.ZIndex = 27
	orbTitle.Parent = orbBanner
	addStroke(orbTitle, 3.4, rgb(16, 12, 22), false)

	local orbSub = Instance.new("TextLabel")
	orbSub.Name = "LimitedLabel"
	orbSub.Position = UDim2.fromOffset(96, 38)
	orbSub.Size = UDim2.fromOffset(180, 20)
	orbSub.BackgroundTransparency = 1
	orbSub.Font = Enum.Font.FredokaOne
	orbSub.Text = ShopConfig.MagicOrb.Subtitle
	orbSub.TextColor3 = rgb(156, 255, 212)
	orbSub.TextSize = 16
	orbSub.TextXAlignment = Enum.TextXAlignment.Left
	orbSub.ZIndex = 27
	orbSub.Parent = orbBanner
	addStroke(orbSub, 2.2, rgb(16, 12, 22), false)

	-- Top-right countdown timer
	local timerLbl = Instance.new("TextLabel")
	timerLbl.Name = "CountdownLabel"
	timerLbl.AnchorPoint = Vector2.new(1, 0)
	timerLbl.Position = UDim2.new(1, -14, 0, 10)
	timerLbl.Size = UDim2.fromOffset(186, 26)
	timerLbl.BackgroundTransparency = 1
	timerLbl.Font = Enum.Font.FredokaOne
	timerLbl.Text = "6d 19h 20m 50s"
	timerLbl.TextColor3 = Color3.new(1, 1, 1)
	timerLbl.TextSize = 20
	timerLbl.TextXAlignment = Enum.TextXAlignment.Right
	timerLbl.ZIndex = 27
	timerLbl.Parent = orbBanner
	addStroke(timerLbl, 2.8, rgb(14, 14, 22), false)

	-- 3D Magic Orb Viewport on the left
	local orbVP = Instance.new("ViewportFrame")
	orbVP.Name = "MagicOrbVP"
	orbVP.Position = UDim2.new(0, 6, 0, 48)
	orbVP.Size = UDim2.fromOffset(148, 148)
	orbVP.BackgroundTransparency = 1
	orbVP.BorderSizePixel = 0
	orbVP.ZIndex = 26
	orbVP.Parent = orbBanner

	local orbModel, orbCenterOffset = mountModelInViewport(orbVP, CoreVisuals.BuildMagicOrb(1.0, false), 34, 18, -8)

	-- 6 Magic Gobbler 3D Chance Cards row (strictly ordered 40% -> 26% -> 18% -> 11% -> 4.5% -> 0.5%, growing right!)
	local cardsRow = Instance.new("Frame")
	cardsRow.Name = "MagicPetsRow"
	cardsRow.Position = UDim2.new(0, 152, 0, 56)
	cardsRow.Size = UDim2.new(1, -164, 0, 142)
	cardsRow.BackgroundTransparency = 1
	cardsRow.ZIndex = 26
	cardsRow.Parent = orbBanner

	local cardsLayout = Instance.new("UIListLayout")
	cardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardsLayout.FillDirection = Enum.FillDirection.Horizontal
	cardsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	cardsLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	cardsLayout.Padding = UDim.new(0, 7)
	cardsLayout.Parent = cardsRow

	local shimmerGradients: { UIGradient } = {}
	local topPetModel: Model? = nil
	local topPetOffset = Vector3.zero

	local pool = ShopConfig.MagicOrb.Pool
	local cardHeights = { 92, 98, 106, 114, 122, 132 }
	local cardWidths = { 0.142, 0.144, 0.152, 0.158, 0.168, 0.194 }

	for idx, pet in pool do
		local cTop, cBot = getRarityColors(pet.Rarity)
		local isTop = pet.IsTopPet == true

		local card = Instance.new("Frame")
		card.Name = "PetCard_" .. tostring(idx) .. "_" .. pet.Key
		card.LayoutOrder = idx
		card.Size = UDim2.new(cardWidths[idx] or 0.15, -4, 0, cardHeights[idx] or 106)
		card.BackgroundColor3 = Color3.new(1, 1, 1)
		card.BorderSizePixel = 0
		card.ZIndex = 27
		card.Parent = cardsRow
		addCorner(card, 10)
		addGradient(card, cTop:Lerp(Color3.new(1, 1, 1), 0.18), cBot:Lerp(rgb(20, 16, 36), 0.35), 90)

		if isTop then
			local divineStroke = addStroke(card, 3.4, Color3.new(1, 1, 1), true)
			local rainbowGrad = Instance.new("UIGradient")
			rainbowGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 224, 62)),
				ColorSequenceKeypoint.new(0.33, rgb(255, 86, 168)),
				ColorSequenceKeypoint.new(0.66, rgb(76, 236, 255)),
				ColorSequenceKeypoint.new(1, rgb(255, 224, 62)),
			})
			rainbowGrad.Parent = divineStroke
			table.insert(shimmerGradients, rainbowGrad)

			-- Positioned cleanly ABOVE the card border so it never overlaps the pet name
			local badge = Instance.new("TextLabel")
			badge.Name = "MagicBadge"
			badge.AnchorPoint = Vector2.new(0.5, 1)
			badge.Position = UDim2.new(0.5, 0, 0, -4)
			badge.Size = UDim2.new(0.92, 0, 0, 20)
			badge.BackgroundTransparency = 1
			badge.Font = Enum.Font.FredokaOne
			badge.Text = pet.Badge or "MAGIC"
			badge.TextColor3 = rgb(255, 234, 88)
			badge.TextScaled = true
			badge.ZIndex = 31
			badge.Parent = card
			addStroke(badge, 2.8, rgb(22, 12, 34), false)
		else
			addStroke(card, 2.6, rgb(18, 16, 28), true)
		end

		local vp = Instance.new("ViewportFrame")
		vp.Name = "PetVP"
		vp.Position = UDim2.fromScale(0.04, 0.15)
		vp.Size = UDim2.fromScale(0.92, 0.67)
		vp.BackgroundTransparency = 1
		vp.BorderSizePixel = 0
		vp.ZIndex = 28
		vp.Parent = card

		local m = GooberConfig.BuildGoober(pet.ZoneIndex, pet.MeteorId, 1, false, pet.Key)
		local mounted, offset = mountModelInViewport(vp, m, 36, 20, -6)
		if isTop then
			topPetModel = mounted
			topPetOffset = offset
		end

		-- Chance label bottom-right
		local chanceText = if pet.Chance == math.floor(pet.Chance)
			then string.format("%d%%", pet.Chance)
			else string.format("%.1f%%", pet.Chance)
		local chanceLbl = Instance.new("TextLabel")
		chanceLbl.Name = "ChanceLabel"
		chanceLbl.AnchorPoint = Vector2.new(1, 1)
		chanceLbl.Position = UDim2.new(1, -5, 1, -2)
		chanceLbl.Size = UDim2.new(1, -8, 0, 22)
		chanceLbl.BackgroundTransparency = 1
		chanceLbl.Font = Enum.Font.FredokaOne
		chanceLbl.Text = chanceText
		chanceLbl.TextColor3 = if isTop then rgb(255, 234, 88) else Color3.new(1, 1, 1)
		chanceLbl.TextSize = if isTop then 20 else 17
		chanceLbl.TextXAlignment = Enum.TextXAlignment.Right
		chanceLbl.ZIndex = 30
		chanceLbl.Parent = card
		addStroke(chanceLbl, 2.6, rgb(12, 12, 18), false)

		-- Name label neatly at top inside card (clear of top badge)
		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "PetName"
		nameLbl.AnchorPoint = Vector2.new(0.5, 0)
		nameLbl.Position = UDim2.new(0.5, 0, 0, 4)
		nameLbl.Size = UDim2.new(0.94, 0, 0, 15)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.FredokaOne
		nameLbl.Text = pet.DisplayName
		nameLbl.TextColor3 = Color3.new(1, 1, 1)
		nameLbl.TextScaled = true
		nameLbl.ZIndex = 30
		nameLbl.Parent = card
		addStroke(nameLbl, 2.0, rgb(12, 12, 18), false)
	end

	-- Bottom row of Magic Orb Banner: 1 Orb (79), 3 Orbs (199), 10 Orbs (599)
	local orbBuyRow = Instance.new("Frame")
	orbBuyRow.Name = "OrbBuyRow"
	orbBuyRow.AnchorPoint = Vector2.new(0.5, 1)
	orbBuyRow.Position = UDim2.new(0.5, 0, 1, -8)
	orbBuyRow.Size = UDim2.new(1, -24, 0, 56)
	orbBuyRow.BackgroundTransparency = 1
	orbBuyRow.ZIndex = 27
	orbBuyRow.Parent = orbBanner

	local orbBuyLayout = Instance.new("UIListLayout")
	orbBuyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	orbBuyLayout.FillDirection = Enum.FillDirection.Horizontal
	orbBuyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	orbBuyLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	orbBuyLayout.Padding = UDim.new(0, 14)
	orbBuyLayout.Parent = orbBuyRow

	for idx, buyOpt in ShopConfig.MagicOrb.BuyButtons do
		local slot = Instance.new("Frame")
		slot.Name = "OrbBuy_" .. tostring(idx) .. "_" .. buyOpt.Key
		slot.LayoutOrder = idx
		slot.Size = UDim2.new(0.31, 0, 1, 0)
		slot.BackgroundTransparency = 1
		slot.ZIndex = 28
		slot.Parent = orbBuyRow

		makeRobuxBuyButton(
			slot,
			buyOpt.RobuxPrice,
			UDim2.new(1, 0, 0, 40),
			UDim2.fromScale(0.5, 0),
			Vector2.new(0.5, 0),
			29,
			function()
				requestBuy(buyOpt.Key)
			end
		)

		local subLbl = Instance.new("TextLabel")
		subLbl.AnchorPoint = Vector2.new(0.5, 1)
		subLbl.Position = UDim2.new(0.5, 0, 1, 2)
		subLbl.Size = UDim2.new(1, 0, 0, 16)
		subLbl.BackgroundTransparency = 1
		subLbl.Font = Enum.Font.FredokaOne
		subLbl.Text = buyOpt.Label
		subLbl.TextColor3 = Color3.new(1, 1, 1)
		subLbl.TextSize = 15
		subLbl.ZIndex = 30
		subLbl.Parent = slot
		addStroke(subLbl, 2.2, rgb(14, 14, 20), false)
	end

	-- =========================================================================
	-- SECTION 2: -- GAMEPASSES -- (2x Faster Orbs & 2x Cash)
	-- =========================================================================
	local passesHeader = makeSectionHeader(scroll, "-- GAMEPASSES --", rgb(255, 214, 72), 3, 25)

	local passesRow = Instance.new("Frame")
	passesRow.Name = "GamepassesRow"
	passesRow.LayoutOrder = 4
	passesRow.Size = UDim2.new(1, 0, 0, 172)
	passesRow.BackgroundTransparency = 1
	passesRow.ZIndex = 24
	passesRow.Parent = scroll

	local passesLayout = Instance.new("UIListLayout")
	passesLayout.SortOrder = Enum.SortOrder.LayoutOrder
	passesLayout.FillDirection = Enum.FillDirection.Horizontal
	passesLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	passesLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	passesLayout.Padding = UDim.new(0, 14)
	passesLayout.Parent = passesRow

	type GamepassCardHandle = {
		Config: ShopConfig.ShopGamepass,
		BuyBtn: TextButton,
		PriceLbl: TextLabel,
		BuyGrad: UIGradient,
		RobuxIcon: Frame,
	}
	local gamepassHandles: { GamepassCardHandle } = {}

	for idx, gp in ShopConfig.Gamepasses do
		local card = Instance.new("Frame")
		card.Name = "Gamepass_" .. gp.Key
		card.LayoutOrder = idx
		card.Size = UDim2.new(0.5, -7, 1, 0)
		card.BackgroundColor3 = Color3.new(1, 1, 1)
		card.BorderSizePixel = 0
		card.ZIndex = 25
		card.Parent = passesRow
		addCorner(card, 14)
		addStroke(card, 3.4, rgb(16, 18, 28), true)
		addGradient(card, gp.TierColorTop, gp.TierColorBot, 105)
		addGloss(card, 10, 0.76)

		if gp.Badge then
			local badge = Instance.new("TextLabel")
			badge.AnchorPoint = Vector2.new(1, 0)
			badge.Position = UDim2.new(1, -10, 0, 8)
			badge.Size = UDim2.fromOffset(96, 22)
			badge.BackgroundColor3 = rgb(255, 222, 56)
			badge.BorderSizePixel = 0
			badge.Font = Enum.Font.FredokaOne
			badge.Text = gp.Badge
			badge.TextColor3 = rgb(26, 18, 8)
			badge.TextSize = 13
			badge.ZIndex = 29
			badge.Parent = card
			addCorner(badge, 7)
			addStroke(badge, 2.2, rgb(16, 14, 22), true)
		end

		-- Left icon badge inside card
		local emblem = Instance.new("Frame")
		emblem.Name = "Emblem"
		emblem.Position = UDim2.fromOffset(14, 18)
		emblem.Size = UDim2.fromOffset(66, 66)
		emblem.BackgroundColor3 = rgb(22, 26, 42)
		emblem.BackgroundTransparency = 0.25
		emblem.BorderSizePixel = 0
		emblem.ZIndex = 27
		emblem.Parent = card
		addCorner(emblem, 14)
		addStroke(emblem, 2.8, Color3.new(1, 1, 1), true)

		local emblemLbl = Instance.new("TextLabel")
		emblemLbl.Size = UDim2.fromScale(1, 1)
		emblemLbl.BackgroundTransparency = 1
		emblemLbl.Font = Enum.Font.FredokaOne
		emblemLbl.Text = if gp.Key == "FasterOrbs" then "⚡2x" else "💵2x"
		emblemLbl.TextColor3 = rgb(255, 242, 112)
		emblemLbl.TextScaled = true
		emblemLbl.ZIndex = 28
		emblemLbl.Parent = emblem
		addStroke(emblemLbl, 3.0, rgb(12, 14, 22), false)

		local title = Instance.new("TextLabel")
		title.Position = UDim2.new(0, 90, 0, 26)
		title.Size = UDim2.new(1, -102, 0, 28)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.FredokaOne
		title.Text = gp.DisplayName
		title.TextColor3 = Color3.new(1, 1, 1)
		title.TextScaled = true
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.ZIndex = 27
		title.Parent = card
		addStroke(title, 3.0, rgb(12, 14, 22), false)

		local desc = Instance.new("TextLabel")
		desc.Position = UDim2.new(0, 90, 0, 56)
		desc.Size = UDim2.new(1, -102, 0, 38)
		desc.BackgroundTransparency = 1
		desc.Font = Enum.Font.FredokaOne
		desc.Text = gp.Description
		desc.TextColor3 = rgb(242, 248, 255)
		desc.TextSize = 15
		desc.TextWrapped = true
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextYAlignment = Enum.TextYAlignment.Top
		desc.ZIndex = 27
		desc.Parent = card
		addStroke(desc, 2.0, rgb(12, 14, 22), false)

		local gpBtn, gpPriceLbl, gpGrad, gpRobuxIcon = makeRobuxBuyButton(
			card,
			gp.RobuxPrice,
			UDim2.new(1, -28, 0, 44),
			UDim2.new(0.5, 0, 1, -10),
			Vector2.new(0.5, 1),
			28,
			function()
				requestBuy(gp.Key)
			end
		)

		table.insert(gamepassHandles, {
			Config = gp,
			BuyBtn = gpBtn,
			PriceLbl = gpPriceLbl,
			BuyGrad = gpGrad,
			RobuxIcon = gpRobuxIcon,
		})
	end

	-- =========================================================================
	-- SECTION 3: -- STRENGTH --
	-- =========================================================================
	local strengthHeader = makeSectionHeader(scroll, "-- STRENGTH --", rgb(84, 218, 255), 5, 25)

	-- BANNER 1: DOUBLE Your STRENGTH! (matches screenshot 3)
	local doubleBanner = Instance.new("Frame")
	doubleBanner.Name = "DoubleStrengthBanner"
	doubleBanner.LayoutOrder = 6
	doubleBanner.Size = UDim2.new(1, 0, 0, 142)
	doubleBanner.BackgroundColor3 = Color3.new(1, 1, 1)
	doubleBanner.BorderSizePixel = 0
	doubleBanner.ClipsDescendants = true
	doubleBanner.ZIndex = 24
	doubleBanner.Parent = scroll
	addCorner(doubleBanner, 14)
	addStroke(doubleBanner, 3.4, rgb(18, 34, 58), true)
	addGradient(doubleBanner, rgb(32, 198, 255), rgb(44, 232, 162), 25)

	-- Center mint sunburst glow
	local dblGlow = Instance.new("Frame")
	dblGlow.AnchorPoint = Vector2.new(0.5, 0.5)
	dblGlow.Position = UDim2.fromScale(0.46, 0.52)
	dblGlow.Size = UDim2.fromOffset(220, 220)
	dblGlow.BackgroundColor3 = rgb(168, 255, 186)
	dblGlow.BackgroundTransparency = 0.62
	dblGlow.BorderSizePixel = 0
	dblGlow.ZIndex = 24
	dblGlow.Parent = doubleBanner
	addCorner(dblGlow, 99)

	-- Subtle candy background tiles
	for i = 0, 7 do
		local tile = Instance.new("Frame")
		tile.Position = UDim2.fromOffset(18 + i * 86, 16 + (i % 2) * 58)
		tile.Size = UDim2.fromOffset(24, 24)
		tile.BackgroundColor3 = Color3.new(1, 1, 1)
		tile.BackgroundTransparency = 0.86
		tile.BorderSizePixel = 0
		tile.ZIndex = 24
		tile.Parent = doubleBanner
		addCorner(tile, 6)
	end

	-- Left decorative Strength Emblem
	local dblIconHost = Instance.new("Frame")
	dblIconHost.AnchorPoint = Vector2.new(0, 0.5)
	dblIconHost.Position = UDim2.new(0, 18, 0.54, 0)
	dblIconHost.Size = UDim2.fromOffset(88, 88)
	dblIconHost.BackgroundColor3 = rgb(24, 134, 236)
	dblIconHost.BorderSizePixel = 0
	dblIconHost.ZIndex = 26
	dblIconHost.Parent = doubleBanner
	addCorner(dblIconHost, 18)
	addStroke(dblIconHost, 3.4, rgb(14, 22, 36), true)
	addGradient(dblIconHost, rgb(84, 224, 255), rgb(24, 108, 226), 90)
	buildTabIcon(dblIconHost, "Strength", 27)

	-- Title: "DOUBLE Your STRENGTH!" (RichText with bright green DOUBLE)
	local dblTitle = Instance.new("TextLabel")
	dblTitle.Name = "DoubleTitle"
	dblTitle.AnchorPoint = Vector2.new(0.5, 0)
	dblTitle.Position = UDim2.new(0.46, 0, 0, 10)
	dblTitle.Size = UDim2.new(0.68, 0, 0, 36)
	dblTitle.BackgroundTransparency = 1
	dblTitle.Font = Enum.Font.FredokaOne
	dblTitle.RichText = true
	dblTitle.Text = '<font color="#4DFF4D">DOUBLE</font> Your STRENGTH!'
	dblTitle.TextColor3 = Color3.new(1, 1, 1)
	dblTitle.TextScaled = true
	dblTitle.ZIndex = 27
	dblTitle.Parent = doubleBanner
	addStroke(dblTitle, 3.6, rgb(12, 16, 22), false)

	-- Multiplier progression display: "x1 ▶ x2"
	local multRow = Instance.new("Frame")
	multRow.Name = "MultRow"
	multRow.AnchorPoint = Vector2.new(0.5, 0.5)
	multRow.Position = UDim2.new(0.44, 0, 0.64, 0)
	multRow.Size = UDim2.new(0.52, 0, 0, 56)
	multRow.BackgroundTransparency = 1
	multRow.ZIndex = 27
	multRow.Parent = doubleBanner

	local multLayout = Instance.new("UIListLayout")
	multLayout.SortOrder = Enum.SortOrder.LayoutOrder
	multLayout.FillDirection = Enum.FillDirection.Horizontal
	multLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	multLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	multLayout.Padding = UDim.new(0, 10)
	multLayout.Parent = multRow

	local curMultLbl = Instance.new("TextLabel")
	curMultLbl.Name = "CurrentMult"
	curMultLbl.LayoutOrder = 1
	curMultLbl.AutomaticSize = Enum.AutomaticSize.X
	curMultLbl.Size = UDim2.new(0, 0, 1, 0)
	curMultLbl.BackgroundTransparency = 1
	curMultLbl.Font = Enum.Font.FredokaOne
	curMultLbl.Text = "x1"
	curMultLbl.TextColor3 = Color3.new(1, 1, 1)
	curMultLbl.TextSize = 50
	curMultLbl.ZIndex = 28
	curMultLbl.Parent = multRow
	addStroke(curMultLbl, 4.2, rgb(12, 14, 22), false)

	local multArrowLbl = Instance.new("TextLabel")
	multArrowLbl.Name = "Arrow"
	multArrowLbl.LayoutOrder = 2
	multArrowLbl.AutomaticSize = Enum.AutomaticSize.X
	multArrowLbl.Size = UDim2.new(0, 0, 0.8, 0)
	multArrowLbl.BackgroundTransparency = 1
	multArrowLbl.Font = Enum.Font.FredokaOne
	multArrowLbl.Text = "▶"
	multArrowLbl.TextColor3 = Color3.new(1, 1, 1)
	multArrowLbl.TextSize = 36
	multArrowLbl.ZIndex = 28
	multArrowLbl.Parent = multRow
	addStroke(multArrowLbl, 3.6, rgb(12, 14, 22), false)

	local nextMultLbl = Instance.new("TextLabel")
	nextMultLbl.Name = "NextMult"
	nextMultLbl.LayoutOrder = 3
	nextMultLbl.AutomaticSize = Enum.AutomaticSize.X
	nextMultLbl.Size = UDim2.new(0, 0, 1, 0)
	nextMultLbl.BackgroundTransparency = 1
	nextMultLbl.Font = Enum.Font.FredokaOne
	nextMultLbl.Text = "x2"
	nextMultLbl.TextColor3 = rgb(255, 214, 48)
	nextMultLbl.TextSize = 50
	nextMultLbl.ZIndex = 28
	nextMultLbl.Parent = multRow
	addStroke(nextMultLbl, 4.2, rgb(118, 64, 12), false)

	-- Right purchase button for DOUBLE Your STRENGTH (progressive 6-tier ladder: 3..199 Robux)
	local firstDoubleTier = ShopConfig.DoubleStrength.Tiers[1]
	local dblBuyBtn, dblPriceLbl, dblBuyGrad, dblRobuxIcon = makeRobuxBuyButton(
		doubleBanner,
		if firstDoubleTier then firstDoubleTier.RobuxPrice else 3,
		UDim2.fromOffset(146, 54),
		UDim2.new(1, -18, 0.64, 0),
		Vector2.new(1, 0.5),
		28,
		function()
			local nextTier = ShopConfig.GetNextDoubleStrengthTier(strengthDoubles)
			if nextTier then
				requestBuy(nextTier.Key)
			end
		end
	)

	-- BANNER 2: UPGRADE ROCK! (matches screenshot 3's UPGRADE TREADMILL!)
	local rockBanner = Instance.new("Frame")
	rockBanner.Name = "UpgradeRockBanner"
	rockBanner.LayoutOrder = 7
	rockBanner.Size = UDim2.new(1, 0, 0, 176)
	rockBanner.BackgroundColor3 = Color3.new(1, 1, 1)
	rockBanner.BorderSizePixel = 0
	rockBanner.ClipsDescendants = true
	rockBanner.ZIndex = 24
	rockBanner.Parent = scroll
	addCorner(rockBanner, 14)
	addStroke(rockBanner, 3.4, rgb(18, 34, 58), true)
	addGradient(rockBanner, rgb(104, 222, 255), rgb(186, 246, 255), 90)

	-- Title: rainbow "UPGRADE" + white "ROCK!"
	local rockTitleRow = Instance.new("Frame")
	rockTitleRow.AnchorPoint = Vector2.new(0.5, 0)
	rockTitleRow.Position = UDim2.new(0.5, 0, 0, 6)
	rockTitleRow.Size = UDim2.new(0.85, 0, 0, 32)
	rockTitleRow.BackgroundTransparency = 1
	rockTitleRow.ZIndex = 27
	rockTitleRow.Parent = rockBanner

	local rockTitleLayout = Instance.new("UIListLayout")
	rockTitleLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rockTitleLayout.FillDirection = Enum.FillDirection.Horizontal
	rockTitleLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rockTitleLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rockTitleLayout.Padding = UDim.new(0, 8)
	rockTitleLayout.Parent = rockTitleRow

	local upgRainbow = Instance.new("TextLabel")
	upgRainbow.LayoutOrder = 1
	upgRainbow.AutomaticSize = Enum.AutomaticSize.X
	upgRainbow.Size = UDim2.new(0, 0, 1, 0)
	upgRainbow.BackgroundTransparency = 1
	upgRainbow.Font = Enum.Font.FredokaOne
	upgRainbow.Text = "UPGRADE"
	upgRainbow.TextColor3 = Color3.new(1, 1, 1)
	upgRainbow.TextSize = 32
	upgRainbow.ZIndex = 28
	upgRainbow.Parent = rockTitleRow
	addStroke(upgRainbow, 3.6, rgb(14, 16, 22), false)

	local rainbowTextGrad = Instance.new("UIGradient")
	rainbowTextGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(255, 76, 212)),
		ColorSequenceKeypoint.new(0.35, rgb(64, 198, 255)),
		ColorSequenceKeypoint.new(0.7, rgb(92, 255, 96)),
		ColorSequenceKeypoint.new(1, rgb(255, 168, 42)),
	})
	rainbowTextGrad.Parent = upgRainbow

	local rockWord = Instance.new("TextLabel")
	rockWord.LayoutOrder = 2
	rockWord.AutomaticSize = Enum.AutomaticSize.X
	rockWord.Size = UDim2.new(0, 0, 1, 0)
	rockWord.BackgroundTransparency = 1
	rockWord.Font = Enum.Font.FredokaOne
	rockWord.Text = "ROCK!"
	rockWord.TextColor3 = Color3.new(1, 1, 1)
	rockWord.TextSize = 32
	rockWord.ZIndex = 28
	rockWord.Parent = rockTitleRow
	addStroke(rockWord, 3.6, rgb(14, 16, 22), false)

	-- Dynamic level & next rock name/bonus line (e.g. "Rock Lv. 1 ▶ Lv. 2  •  Golden Vein Rock (+2/hit)")
	local rockProgressLbl = Instance.new("TextLabel")
	rockProgressLbl.Name = "RockProgressLabel"
	rockProgressLbl.AnchorPoint = Vector2.new(0.5, 0)
	rockProgressLbl.Position = UDim2.new(0.5, 0, 0, 38)
	rockProgressLbl.Size = UDim2.new(0.94, 0, 0, 22)
	rockProgressLbl.BackgroundTransparency = 1
	rockProgressLbl.Font = Enum.Font.FredokaOne
	rockProgressLbl.Text = "Rock Lv. 1 ▶ Lv. 2  •  Golden Vein Rock (+2/hit)"
	rockProgressLbl.TextColor3 = rgb(255, 240, 118)
	rockProgressLbl.TextScaled = true
	rockProgressLbl.ZIndex = 28
	rockProgressLbl.Parent = rockBanner
	addStroke(rockProgressLbl, 2.6, rgb(12, 16, 28), false)

	-- Rock comparison preview area (Current Rock -> Next Rock)
	local rockCompare = Instance.new("Frame")
	rockCompare.Name = "RockCompare"
	rockCompare.Position = UDim2.new(0, 16, 0, 62)
	rockCompare.Size = UDim2.new(1, -196, 0, 106)
	rockCompare.BackgroundTransparency = 1
	rockCompare.ZIndex = 26
	rockCompare.Parent = rockBanner

	local curRockBox = Instance.new("Frame")
	curRockBox.Name = "CurrentRockBox"
	curRockBox.AnchorPoint = Vector2.new(0, 0.5)
	curRockBox.Position = UDim2.new(0.02, 0, 0.5, 0)
	curRockBox.Size = UDim2.new(0.42, 0, 0.96, 0)
	curRockBox.BackgroundColor3 = rgb(24, 52, 92)
	curRockBox.BackgroundTransparency = 0.55
	curRockBox.BorderSizePixel = 0
	curRockBox.ZIndex = 26
	curRockBox.Parent = rockCompare
	addCorner(curRockBox, 12)
	addStroke(curRockBox, 2.4, rgb(255, 255, 255), true)

	local curRockVP = Instance.new("ViewportFrame")
	curRockVP.Size = UDim2.new(1, 0, 0.76, 0)
	curRockVP.BackgroundTransparency = 1
	curRockVP.ZIndex = 27
	curRockVP.Parent = curRockBox

	local curRockLbl = Instance.new("TextLabel")
	curRockLbl.AnchorPoint = Vector2.new(0.5, 1)
	curRockLbl.Position = UDim2.new(0.5, 0, 1, -2)
	curRockLbl.Size = UDim2.new(0.95, 0, 0, 22)
	curRockLbl.BackgroundTransparency = 1
	curRockLbl.Font = Enum.Font.FredokaOne
	curRockLbl.Text = "Lv.1 (+1/hit)"
	curRockLbl.TextColor3 = Color3.new(1, 1, 1)
	curRockLbl.TextScaled = true
	curRockLbl.ZIndex = 28
	curRockLbl.Parent = curRockBox
	addStroke(curRockLbl, 2.4, rgb(12, 14, 20), false)

	local rockArrow = Instance.new("TextLabel")
	rockArrow.AnchorPoint = Vector2.new(0.5, 0.5)
	rockArrow.Position = UDim2.fromScale(0.5, 0.5)
	rockArrow.Size = UDim2.fromOffset(38, 38)
	rockArrow.BackgroundTransparency = 1
	rockArrow.Font = Enum.Font.FredokaOne
	rockArrow.Text = "▶"
	rockArrow.TextColor3 = rgb(255, 86, 86)
	rockArrow.TextScaled = true
	rockArrow.ZIndex = 28
	rockArrow.Parent = rockCompare
	addStroke(rockArrow, 3.0, rgb(16, 12, 18), false)

	local nextRockBox = Instance.new("Frame")
	nextRockBox.Name = "NextRockBox"
	nextRockBox.AnchorPoint = Vector2.new(1, 0.5)
	nextRockBox.Position = UDim2.new(0.98, 0, 0.5, 0)
	nextRockBox.Size = UDim2.new(0.42, 0, 0.96, 0)
	nextRockBox.BackgroundColor3 = rgb(24, 52, 92)
	nextRockBox.BackgroundTransparency = 0.48
	nextRockBox.BorderSizePixel = 0
	nextRockBox.ZIndex = 26
	nextRockBox.Parent = rockCompare
	addCorner(nextRockBox, 12)
	addStroke(nextRockBox, 2.8, rgb(255, 224, 72), true)

	local nextRockVP = Instance.new("ViewportFrame")
	nextRockVP.Size = UDim2.new(1, 0, 0.76, 0)
	nextRockVP.BackgroundTransparency = 1
	nextRockVP.ZIndex = 27
	nextRockVP.Parent = nextRockBox

	local nextRockLbl = Instance.new("TextLabel")
	nextRockLbl.AnchorPoint = Vector2.new(0.5, 1)
	nextRockLbl.Position = UDim2.new(0.5, 0, 1, -2)
	nextRockLbl.Size = UDim2.new(0.95, 0, 0, 22)
	nextRockLbl.BackgroundTransparency = 1
	nextRockLbl.Font = Enum.Font.FredokaOne
	nextRockLbl.Text = "Lv.2 (+2/hit)"
	nextRockLbl.TextColor3 = rgb(255, 232, 82)
	nextRockLbl.TextScaled = true
	nextRockLbl.ZIndex = 28
	nextRockLbl.Parent = nextRockBox
	addStroke(nextRockLbl, 2.4, rgb(12, 14, 20), false)

	-- Right purchase button for UPGRADE ROCK (progressive Robux price per tier)
	local initialRockTier = ShopConfig.GetNextUpgradeRockTier(trainingLevel)
	local rockBuyBtn, rockPriceLbl, rockBuyGrad, rockRobuxIcon = makeRobuxBuyButton(
		rockBanner,
		if initialRockTier then initialRockTier.RobuxPrice else 49,
		UDim2.fromOffset(146, 54),
		UDim2.new(1, -18, 0.65, 0),
		Vector2.new(1, 0.5),
		28,
		function()
			local nextTier = ShopConfig.GetNextUpgradeRockTier(trainingLevel)
			if not nextTier then
				return
			end
			requestBuy(nextTier.Key)
		end
	)
	local rockBuyBevel = if rockBuyBtn.Parent then rockBuyBtn.Parent:FindFirstChild("Bevel") else nil

	-- 3 SMALL STRENGTH PACKS (3 candy tiles side-by-side)
	local strPacksRow = Instance.new("Frame")
	strPacksRow.Name = "StrengthPacksRow"
	strPacksRow.LayoutOrder = 8
	strPacksRow.Size = UDim2.new(1, 0, 0, 152)
	strPacksRow.BackgroundTransparency = 1
	strPacksRow.ZIndex = 24
	strPacksRow.Parent = scroll

	local strPacksLayout = Instance.new("UIListLayout")
	strPacksLayout.SortOrder = Enum.SortOrder.LayoutOrder
	strPacksLayout.FillDirection = Enum.FillDirection.Horizontal
	strPacksLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	strPacksLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	strPacksLayout.Padding = UDim.new(0, 12)
	strPacksLayout.Parent = strPacksRow

	for idx, pack in ShopConfig.StrengthPacks do
		local tile = Instance.new("Frame")
		tile.Name = "Pack_" .. pack.Key
		tile.LayoutOrder = idx
		tile.Size = UDim2.new(0.333, -8, 1, 0)
		tile.BackgroundColor3 = Color3.new(1, 1, 1)
		tile.BorderSizePixel = 0
		tile.ZIndex = 25
		tile.Parent = strPacksRow
		addCorner(tile, 14)
		addStroke(tile, 3.2, rgb(16, 18, 28), true)
		addGradient(tile, pack.TierColorTop, pack.TierColorBot, 90)
		addGloss(tile, 10, 0.78)

		if pack.Badge then
			local badge = Instance.new("TextLabel")
			badge.AnchorPoint = Vector2.new(0.5, 0)
			badge.Position = UDim2.new(0.5, 0, 0, -10)
			badge.Size = UDim2.fromOffset(102, 22)
			badge.BackgroundColor3 = rgb(255, 214, 48)
			badge.BorderSizePixel = 0
			badge.Font = Enum.Font.FredokaOne
			badge.Text = pack.Badge
			badge.TextColor3 = rgb(26, 18, 8)
			badge.TextSize = 13
			badge.ZIndex = 29
			badge.Parent = tile
			addCorner(badge, 7)
			addStroke(badge, 2.2, rgb(16, 14, 22), true)
		end

		local title = Instance.new("TextLabel")
		title.Position = UDim2.new(0, 8, 0, 14)
		title.Size = UDim2.new(1, -16, 0, 24)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.FredokaOne
		title.Text = pack.DisplayName
		title.TextColor3 = Color3.new(1, 1, 1)
		title.TextScaled = true
		title.ZIndex = 27
		title.Parent = tile
		addStroke(title, 2.6, rgb(14, 14, 22), false)

		local amountLbl = Instance.new("TextLabel")
		amountLbl.Position = UDim2.new(0, 8, 0, 42)
		amountLbl.Size = UDim2.new(1, -16, 0, 42)
		amountLbl.BackgroundTransparency = 1
		amountLbl.Font = Enum.Font.FredokaOne
		amountLbl.Text = "+" .. GooberConfig.FormatNumber(pack.Amount) .. " 💪"
		amountLbl.TextColor3 = rgb(255, 244, 138)
		amountLbl.TextScaled = true
		amountLbl.ZIndex = 27
		amountLbl.Parent = tile
		addStroke(amountLbl, 3.2, rgb(14, 14, 22), false)

		makeRobuxBuyButton(
			tile,
			pack.RobuxPrice,
			UDim2.new(1, -24, 0, 44),
			UDim2.new(0.5, 0, 1, -10),
			Vector2.new(0.5, 1),
			28,
			function()
				requestBuy(pack.Key)
			end
		)
	end

	-- =========================================================================
	-- SECTION 4: -- CASH --
	-- =========================================================================
	local cashHeader = makeSectionHeader(scroll, "-- CASH --", rgb(86, 255, 114), 9, 25)

	local cashPacksRow = Instance.new("Frame")
	cashPacksRow.Name = "CashPacksRow"
	cashPacksRow.LayoutOrder = 10
	cashPacksRow.Size = UDim2.new(1, 0, 0, 152)
	cashPacksRow.BackgroundTransparency = 1
	cashPacksRow.ZIndex = 24
	cashPacksRow.Parent = scroll

	local cashPacksLayout = Instance.new("UIListLayout")
	cashPacksLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cashPacksLayout.FillDirection = Enum.FillDirection.Horizontal
	cashPacksLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cashPacksLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	cashPacksLayout.Padding = UDim.new(0, 12)
	cashPacksLayout.Parent = cashPacksRow

	for idx, pack in ShopConfig.CashPacks do
		local tile = Instance.new("Frame")
		tile.Name = "Pack_" .. pack.Key
		tile.LayoutOrder = idx
		tile.Size = UDim2.new(0.333, -8, 1, 0)
		tile.BackgroundColor3 = Color3.new(1, 1, 1)
		tile.BorderSizePixel = 0
		tile.ZIndex = 25
		tile.Parent = cashPacksRow
		addCorner(tile, 14)
		addStroke(tile, 3.2, rgb(16, 24, 18), true)
		addGradient(tile, pack.TierColorTop, pack.TierColorBot, 90)
		addGloss(tile, 10, 0.78)

		if pack.Badge then
			local badge = Instance.new("TextLabel")
			badge.AnchorPoint = Vector2.new(0.5, 0)
			badge.Position = UDim2.new(0.5, 0, 0, -10)
			badge.Size = UDim2.fromOffset(102, 22)
			badge.BackgroundColor3 = rgb(255, 214, 48)
			badge.BorderSizePixel = 0
			badge.Font = Enum.Font.FredokaOne
			badge.Text = pack.Badge
			badge.TextColor3 = rgb(26, 18, 8)
			badge.TextSize = 13
			badge.ZIndex = 29
			badge.Parent = tile
			addCorner(badge, 7)
			addStroke(badge, 2.2, rgb(16, 14, 22), true)
		end

		local title = Instance.new("TextLabel")
		title.Position = UDim2.new(0, 8, 0, 14)
		title.Size = UDim2.new(1, -16, 0, 24)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.FredokaOne
		title.Text = pack.DisplayName
		title.TextColor3 = Color3.new(1, 1, 1)
		title.TextScaled = true
		title.ZIndex = 27
		title.Parent = tile
		addStroke(title, 2.6, rgb(14, 18, 16), false)

		local amountLbl = Instance.new("TextLabel")
		amountLbl.Position = UDim2.new(0, 8, 0, 42)
		amountLbl.Size = UDim2.new(1, -16, 0, 42)
		amountLbl.BackgroundTransparency = 1
		amountLbl.Font = Enum.Font.FredokaOne
		amountLbl.Text = "+$" .. GooberConfig.FormatNumber(pack.Amount) .. " 💵"
		amountLbl.TextColor3 = rgb(236, 255, 168)
		amountLbl.TextScaled = true
		amountLbl.ZIndex = 27
		amountLbl.Parent = tile
		addStroke(amountLbl, 3.2, rgb(12, 24, 14), false)

		makeRobuxBuyButton(
			tile,
			pack.RobuxPrice,
			UDim2.new(1, -24, 0, 44),
			UDim2.new(0.5, 0, 1, -10),
			Vector2.new(0.5, 1),
			28,
			function()
				requestBuy(pack.Key)
			end
		)
	end

	-- =========================================================================
	-- SECTION 5: -- POTIONS -- (5-minute x2 Potions & Bundle)
	-- =========================================================================
	local potionsHeader = makeSectionHeader(scroll, "-- POTIONS --", rgb(236, 118, 255), 11, 25)

	local potionsRow = Instance.new("Frame")
	potionsRow.Name = "PotionsRow"
	potionsRow.LayoutOrder = 12
	potionsRow.Size = UDim2.new(1, 0, 0, 178)
	potionsRow.BackgroundTransparency = 1
	potionsRow.ZIndex = 24
	potionsRow.Parent = scroll

	local potionsLayout = Instance.new("UIListLayout")
	potionsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	potionsLayout.FillDirection = Enum.FillDirection.Horizontal
	potionsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	potionsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	potionsLayout.Padding = UDim.new(0, 10)
	potionsLayout.Parent = potionsRow

	for idx, pot in ShopConfig.Potions do
		local tile = Instance.new("Frame")
		tile.Name = "Potion_" .. pot.Key
		tile.LayoutOrder = idx
		tile.Size = UDim2.new(0.25, -8, 1, 0)
		tile.BackgroundColor3 = Color3.new(1, 1, 1)
		tile.BorderSizePixel = 0
		tile.ZIndex = 25
		tile.Parent = potionsRow
		addCorner(tile, 14)
		addStroke(tile, 3.2, rgb(16, 18, 28), true)
		addGradient(tile, pot.TierColorTop, pot.TierColorBot, 90)
		addGloss(tile, 10, 0.78)

		if pot.Badge then
			local badge = Instance.new("TextLabel")
			badge.AnchorPoint = Vector2.new(0.5, 0)
			badge.Position = UDim2.new(0.5, 0, 0, -10)
			badge.Size = UDim2.fromOffset(96, 22)
			badge.BackgroundColor3 = rgb(255, 214, 48)
			badge.BorderSizePixel = 0
			badge.Font = Enum.Font.FredokaOne
			badge.Text = pot.Badge
			badge.TextColor3 = rgb(26, 18, 8)
			badge.TextSize = 12
			badge.ZIndex = 29
			badge.Parent = tile
			addCorner(badge, 7)
			addStroke(badge, 2.2, rgb(16, 14, 22), true)
		end

		local iconHost = Instance.new("Frame")
		iconHost.Name = "IconHost"
		iconHost.AnchorPoint = Vector2.new(0.5, 0)
		iconHost.Position = UDim2.new(0.5, 0, 0, 10)
		iconHost.Size = UDim2.fromOffset(58, 58)
		iconHost.BackgroundTransparency = 1
		iconHost.ZIndex = 27
		iconHost.Parent = tile
		buildPotionBottleIcon(iconHost, pot.LiquidColor, 28, pot.PotionKey == "All")

		local title = Instance.new("TextLabel")
		title.Position = UDim2.new(0, 6, 0, 70)
		title.Size = UDim2.new(1, -12, 0, 24)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.FredokaOne
		title.Text = pot.DisplayName
		title.TextColor3 = Color3.new(1, 1, 1)
		title.TextScaled = true
		title.ZIndex = 27
		title.Parent = tile
		addStroke(title, 2.6, rgb(14, 14, 22), false)

		local durLbl = Instance.new("TextLabel")
		durLbl.Position = UDim2.new(0, 6, 0, 94)
		durLbl.Size = UDim2.new(1, -12, 0, 20)
		durLbl.BackgroundTransparency = 1
		durLbl.Font = Enum.Font.FredokaOne
		durLbl.Text = pot.DurationLabel
		durLbl.TextColor3 = rgb(255, 242, 132)
		durLbl.TextScaled = true
		durLbl.ZIndex = 27
		durLbl.Parent = tile
		addStroke(durLbl, 2.2, rgb(14, 14, 22), false)

		makeRobuxBuyButton(
			tile,
			pot.RobuxPrice,
			UDim2.new(1, -18, 0, 42),
			UDim2.new(0.5, 0, 1, -10),
			Vector2.new(0.5, 1),
			28,
			function()
				requestBuy(pot.Key)
			end
		)
	end

	-- =========================================================================
	-- RIGHT-EDGE QUICK-SCROLL TABS (Featured, Passes, Strength, Cash, Potions)
	-- =========================================================================
	local tabsHolder = Instance.new("Frame")
	tabsHolder.Name = "QuickScrollTabs"
	tabsHolder.Position = UDim2.new(1, 8, 0, 10)
	tabsHolder.Size = UDim2.fromOffset(80, 350)
	tabsHolder.BackgroundTransparency = 1
	tabsHolder.ZIndex = 26
	tabsHolder.Parent = modalRoot

	local tabsLayout = Instance.new("UIListLayout")
	tabsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabsLayout.Padding = UDim.new(0, 6)
	tabsLayout.Parent = tabsHolder

	local function scrollToTarget(targetObj: GuiObject)
		local targetY = math.max(0, targetObj.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y - 8)
		local maxCanvasY = math.max(0, scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteWindowSize.Y)
		local clampedY = math.clamp(targetY, 0, maxCanvasY)
		TweenService:Create(
			scroll,
			TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CanvasPosition = Vector2.new(0, clampedY) }
		):Play()
	end

	local tabSpecs: { { Key: "Featured" | "Passes" | "Strength" | "Cash" | "Potions", Label: string, Target: GuiObject } } = {
		{ Key = "Featured", Label = "Featured", Target = featuredHeader },
		{ Key = "Passes", Label = "Passes", Target = passesHeader },
		{ Key = "Strength", Label = "Strength", Target = strengthHeader },
		{ Key = "Cash", Label = "Cash", Target = cashHeader },
		{ Key = "Potions", Label = "Potions", Target = potionsHeader },
	}

	for idx, spec in tabSpecs do
		local tabBtn = Instance.new("TextButton")
		tabBtn.Name = "Tab_" .. spec.Key
		tabBtn.LayoutOrder = idx
		tabBtn.Size = UDim2.fromOffset(78, 64)
		tabBtn.BackgroundTransparency = 1
		tabBtn.AutoButtonColor = false
		tabBtn.Text = ""
		tabBtn.ZIndex = 27
		tabBtn.Parent = tabsHolder

		local tabScale = Instance.new("UIScale")
		tabScale.Scale = 1
		tabScale.Parent = tabBtn

		local iconArea = Instance.new("Frame")
		iconArea.AnchorPoint = Vector2.new(0.5, 0)
		iconArea.Position = UDim2.fromScale(0.5, 0)
		iconArea.Size = UDim2.fromOffset(44, 42)
		iconArea.BackgroundTransparency = 1
		iconArea.Active = false
		iconArea.ZIndex = 28
		iconArea.Parent = tabBtn
		buildTabIcon(iconArea, spec.Key, 29)

		local lbl = Instance.new("TextLabel")
		lbl.AnchorPoint = Vector2.new(0.5, 1)
		lbl.Position = UDim2.new(0.5, 0, 1, 0)
		lbl.Size = UDim2.new(1, 0, 0, 20)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = spec.Label
		lbl.TextColor3 = if spec.Key == "Featured" or spec.Key == "Passes" then rgb(255, 224, 112) else Color3.new(1, 1, 1)
		lbl.TextScaled = true
		lbl.ZIndex = 29
		lbl.Parent = tabBtn
		addStroke(lbl, 2.8, rgb(12, 14, 20), false)

		local lblConstraint = Instance.new("UITextSizeConstraint")
		lblConstraint.MaxTextSize = 18
		lblConstraint.MinTextSize = 11
		lblConstraint.Parent = lbl

		tabBtn.MouseEnter:Connect(function()
			UISounds.PlayHover()
			TweenService:Create(tabScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.12 }):Play()
		end)
		tabBtn.MouseLeave:Connect(function()
			TweenService:Create(tabScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		end)
		tabBtn.Activated:Connect(function()
			UISounds.PlayTab()
			TweenService:Create(tabScale, TweenInfo.new(0.08, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 0.94 }):Play()
			task.delay(0.08, function()
				TweenService:Create(tabScale, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.08 }):Play()
			end)
			scrollToTarget(spec.Target)
		end)
	end

	-- =========================================================================
	-- DYNAMIC UI REFRESH (DOUBLE STRENGTH & UPGRADE ROCK)
	-- =========================================================================
	local lastRenderedRockLevel = -1

	local function refreshDynamicBanners()
		-- 1) DOUBLE Your STRENGTH! (6-tier progressive ladder: x2 -> x4 -> x8 -> x16 -> x32 -> x64)
		local curMult = ShopConfig.GetStrengthMultiplier(strengthDoubles)
		local nextTier = ShopConfig.GetNextDoubleStrengthTier(strengthDoubles)
		if not nextTier then
			curMultLbl.Text = "x" .. GooberConfig.FormatNumber(curMult)
			multArrowLbl.Visible = false
			nextMultLbl.Text = "MAXED!"
			nextMultLbl.TextColor3 = rgb(255, 224, 72)
			dblRobuxIcon.Visible = false
			dblPriceLbl.Text = "MAXED!"
			dblBuyBtn.Active = false
			dblBuyGrad.Color = ColorSequence.new(rgb(156, 164, 178), rgb(104, 112, 126))
		else
			curMultLbl.Text = "x" .. GooberConfig.FormatNumber(curMult)
			multArrowLbl.Visible = true
			nextMultLbl.Text = "x" .. GooberConfig.FormatNumber(nextTier.Multiplier)
			nextMultLbl.TextColor3 = rgb(255, 214, 48)
			dblRobuxIcon.Visible = true
			dblPriceLbl.Text = tostring(nextTier.RobuxPrice)
			dblBuyBtn.Active = true
			dblBuyGrad.Color = ColorSequence.new(rgb(114, 255, 62), rgb(34, 206, 28))
		end

		-- 2) UPGRADE ROCK!
		local clampedLv = math.clamp(math.floor(trainingLevel), 1, TrainingConfig.MAX_LEVEL)
		local isMaxRock = clampedLv >= TrainingConfig.MAX_LEVEL
		if clampedLv ~= lastRenderedRockLevel then
			lastRenderedRockLevel = clampedLv
			local curCfg = TrainingConfig.Get(clampedLv)
			mountTrainingRockInViewport(curRockVP, clampedLv)
			curRockLbl.Text = string.format("Lv.%d (+%d/hit)", curCfg.Level, curCfg.BaseGain)

			if isMaxRock then
				rockProgressLbl.Text = string.format(
					"Rock Lv. %d  •  %s (+%d/hit)  •  MAXED!",
					curCfg.Level,
					curCfg.Name,
					curCfg.BaseGain
				)
				rockProgressLbl.TextColor3 = rgb(255, 224, 72)
				curRockBox.AnchorPoint = Vector2.new(0.5, 0.5)
				curRockBox.Position = UDim2.fromScale(0.5, 0.5)
				curRockBox.Size = UDim2.new(0.58, 0, 0.96, 0)
				rockArrow.Visible = false
				nextRockBox.Visible = false
				rockRobuxIcon.Visible = false
				rockPriceLbl.Text = "MAXED!"
				rockBuyBtn.Active = false
				rockBuyBtn.Interactable = false
				rockBuyGrad.Color = ColorSequence.new(rgb(156, 164, 178), rgb(104, 112, 126))
				if rockBuyBevel and rockBuyBevel:IsA("Frame") then
					rockBuyBevel.BackgroundColor3 = rgb(66, 72, 84)
				end
			else
				local nextCfg = TrainingConfig.Get(clampedLv + 1)
				rockProgressLbl.Text = string.format(
					"Rock Lv. %d ▶ Lv. %d  •  %s (+%d/hit)",
					curCfg.Level,
					nextCfg.Level,
					nextCfg.Name,
					nextCfg.BaseGain
				)
				rockProgressLbl.TextColor3 = nextCfg.LabelColor
				curRockBox.AnchorPoint = Vector2.new(0, 0.5)
				curRockBox.Position = UDim2.new(0.02, 0, 0.5, 0)
				curRockBox.Size = UDim2.new(0.42, 0, 0.96, 0)
				rockArrow.Visible = true
				nextRockBox.Visible = true
				mountTrainingRockInViewport(nextRockVP, clampedLv + 1)
				nextRockLbl.Text = string.format("Lv.%d (+%d/hit)", nextCfg.Level, nextCfg.BaseGain)
				local nextTier = ShopConfig.GetNextUpgradeRockTier(clampedLv)
				rockRobuxIcon.Visible = true
				rockPriceLbl.Text = tostring(if nextTier then nextTier.RobuxPrice else nextCfg.RobuxPrice)
				rockBuyBtn.Active = true
				rockBuyBtn.Interactable = true
				rockBuyGrad.Color = ColorSequence.new(rgb(114, 255, 62), rgb(34, 206, 28))
				if rockBuyBevel and rockBuyBevel:IsA("Frame") then
					rockBuyBevel.BackgroundColor3 = rgb(16, 128, 22)
				end
			end
		end

		-- 3) GAMEPASSES (OWNED! state synced strictly from server HasPass_<passId> attribute on LocalPlayer)
		for _, handle in gamepassHandles do
			local hasPassAttrName = "HasPass_" .. tostring(handle.Config.GamepassId)
			local isOwned = player:GetAttribute(hasPassAttrName) == true
			ownedGamepasses[handle.Config.Key] = isOwned
			if isOwned then
				handle.RobuxIcon.Visible = false
				handle.PriceLbl.Text = "OWNED!"
				handle.BuyBtn.Active = false
				handle.BuyBtn.Interactable = false
				handle.BuyGrad.Color = ColorSequence.new(rgb(255, 224, 72), rgb(232, 148, 22))
			else
				handle.RobuxIcon.Visible = true
				handle.PriceLbl.Text = tostring(handle.Config.RobuxPrice)
				handle.BuyBtn.Active = true
				handle.BuyBtn.Interactable = true
				handle.BuyGrad.Color = ColorSequence.new(rgb(114, 255, 62), rgb(34, 206, 28))
			end
		end
	end

	-- =========================================================================
	-- OPEN / CLOSE MODAL ANIMATION + MOBILE SCALE & GAMEPAD NAVIGATION
	-- =========================================================================
	local function getShopTargetScale(): number
		return PlatformUI.GetModalScale(920, 520, 0.85)
	end

	local modalHandle: { OnOpened: () -> (), OnClosed: () -> () }

	local function setOpen(open: boolean)
		if isOpen == open then
			return
		end
		isOpen = open
		if open then
			UISounds.PlayOpen()
			refreshDynamicBanners()
			requestStateRemote:FireServer()
			local targetScale = getShopTargetScale()
			backdrop.Visible = true
			modalRoot.Visible = true
			modalScale.Scale = targetScale * 0.84
			TweenService:Create(backdrop, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.45 }):Play()
			TweenService:Create(modalScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = targetScale }):Play()
			modalHandle.OnOpened()
		else
			UISounds.PlayClose()
			modalHandle.OnClosed()
			local targetScale = getShopTargetScale()
			TweenService:Create(backdrop, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 }):Play()
			local closeTween = TweenService:Create(modalScale, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = targetScale * 0.86 })
			closeTween.Completed:Once(function()
				if not isOpen then
					backdrop.Visible = false
					modalRoot.Visible = false
				end
			end)
			closeTween:Play()
		end
	end

	modalHandle = PlatformUI.RegisterModal({
		Name = "RobuxShop",
		Frame = modalRoot,
		IsOpen = function()
			return isOpen
		end,
		Close = function()
			setOpen(false)
		end,
	})

	PlatformUI.BindViewportChanged(function()
		if isOpen then
			modalScale.Scale = getShopTargetScale()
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
	-- REMOTE & ATTRIBUTE LISTENERS
	-- =========================================================================
	stateSyncRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if type(payload.StrengthDoubles) == "number" then
			strengthDoubles = payload.StrengthDoubles
		end
		if type(payload.TrainingLevel) == "number" then
			trainingLevel = payload.TrainingLevel
		end
		if type(payload.OwnedGamepasses) == "table" then
			for _, gp in ShopConfig.Gamepasses do
				local hasPassAttrName = "HasPass_" .. tostring(gp.GamepassId)
				ownedGamepasses[gp.Key] = (player:GetAttribute(hasPassAttrName) == true)
			end
		end
		refreshDynamicBanners()
	end)

	purchaseResultRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if payload.Success then
			if payload.Kind == "MagicOrb" or payload.Kind == "Gamepass" or payload.Kind == "Potion" or payload.Kind == "PotionBundle" then
				UISounds.PlayUpgradeCelebration()
			elseif payload.Kind == "UpgradeRock" or payload.Kind == "DoubleStrength" then
				UISounds.PlayUpgradeCelebration()
			else
				UISounds.PlayBuy()
			end
		else
			UISounds.PlayError()
		end
	end)

	for _, gp in ShopConfig.Gamepasses do
		local hasPassAttrName = "HasPass_" .. tostring(gp.GamepassId)
		player:GetAttributeChangedSignal(hasPassAttrName):Connect(function()
			ownedGamepasses[gp.Key] = (player:GetAttribute(hasPassAttrName) == true)
			refreshDynamicBanners()
		end)
		player:GetAttributeChangedSignal(gp.AttributeName):Connect(function()
			ownedGamepasses[gp.Key] = (player:GetAttribute(hasPassAttrName) == true)
			refreshDynamicBanners()
		end)
		ownedGamepasses[gp.Key] = (player:GetAttribute(hasPassAttrName) == true)
	end

	player:GetAttributeChangedSignal("TrainingLevel"):Connect(function()
		local lv = player:GetAttribute("TrainingLevel")
		if type(lv) == "number" then
			trainingLevel = lv
			refreshDynamicBanners()
		end
	end)

	trainingUpgradedRemote.OnClientEvent:Connect(function(upgradedPlayer: any, _station: any, _oldLevel: any, newLevel: any)
		if upgradedPlayer == player and type(newLevel) == "number" then
			trainingLevel = newLevel
			refreshDynamicBanners()
		end
	end)

	player:GetAttributeChangedSignal("ShopStrengthDoubles"):Connect(function()
		local d = player:GetAttribute("ShopStrengthDoubles")
		if type(d) == "number" then
			strengthDoubles = d
			refreshDynamicBanners()
		end
	end)

	-- Hide HUD button cleanly while carrying a meteor core (matches Hud/GobblerIndex behavior)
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
	-- LIGHTWEIGHT ANIMATION LOOP (3D Egg spin, Divine border shimmer, countdown)
	-- =========================================================================
	local spinAngle = 0
	local timerAccum = 0

	RunService.RenderStepped:Connect(function(dt: number)
		if not isOpen then
			return
		end

		spinAngle += dt * 0.9
		if orbModel and orbModel.Parent then
			local bobY = math.sin(spinAngle * 2.2) * 0.08
			orbModel:PivotTo(CFrame.new(0, bobY, 0) * CFrame.Angles(math.rad(-8), spinAngle, 0) * CFrame.new(-orbCenterOffset))
		end
		if topPetModel and topPetModel.Parent then
			topPetModel:PivotTo(CFrame.Angles(math.rad(-6), math.rad(20) + math.sin(spinAngle * 1.4) * 0.35, 0) * CFrame.new(-topPetOffset))
		end

		for _, grad in shimmerGradients do
			if grad.Parent then
				grad.Rotation = (grad.Rotation + dt * 95) % 360
			end
		end

		timerAccum += dt
		if timerAccum >= 1.0 then
			timerAccum -= 1.0
			countdownRemaining = math.max(0, countdownRemaining - 1)
			local d = math.floor(countdownRemaining / 86400)
			local h = math.floor((countdownRemaining % 86400) / 3600)
			local m = math.floor((countdownRemaining % 3600) / 60)
			local s = countdownRemaining % 60
			timerLbl.Text = string.format("%dd %02dh %02dm %02ds", d, h, m, s)
		end
	end)

	-- Initial sync & render
	local initLv = player:GetAttribute("TrainingLevel")
	if type(initLv) == "number" then
		trainingLevel = initLv
	end
	local initDoubles = player:GetAttribute("ShopStrengthDoubles")
	if type(initDoubles) == "number" then
		strengthDoubles = initDoubles
	end
	refreshDynamicBanners()
	requestStateRemote:FireServer()
end

return RobuxShop
