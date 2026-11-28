--!strict
-- Candy-styled Gobbler Index UI (Pet Simulator 99 vibe):
-- 1) Left-edge HUD "Index" button aligned to the exact same Y level as the right-side Orb icon.
-- 2) Rectangular centered modal with smooth scale pop-in/out animation:
--    - Top candy blue bar: "Gobbler Index" + active Cash bonus pill (+0.5% Zone 1, +1% Zone 2) + red "X" button.
--    - Left side: ScrollingFrame for Zones 1 & 2 (Meadow, Desert) with scenic left banners,
--      4x2 Gobbler cards (silhouette + "???" if locked, full 3D model + name if unlocked),
--      per-zone progress bar ("X/8") + clickable Pickaxe Aura reward icon, and bottom overall
--      "Unlocked: X/16" progress bar with book icon.
--    - Right side: Large slowly rotating 3D ViewportFrame preview + "Rewards:" panel (Cash + Strength)
--      + big candy "CLAIM!" / "CLAIMED!" / "LOCKED" button with confetti & floating text popups.
-- ZERO external rbxassetid:// assets — pure UI primitives & 3D ViewportFrames.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GobblerIndexConfig = require(Shared:WaitForChild("GobblerIndexConfig"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local PickaxeModel = require(Shared:WaitForChild("PickaxeModel"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))
local UISounds = require(script.Parent.UISounds)

local GobblerIndex = {}

-- Exact vertical alignment with the top Orb button in ActiveGobblersHud (DOCK_Y_SCALE = 0.46, height 128, top button center at -34px)
local HUD_BTN_Y_SCALE = 0.46
local HUD_BTN_Y_OFFSET = -34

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
	gloss.BackgroundTransparency = transparency or 0.72
	gloss.BorderSizePixel = 0
	gloss.Active = false
	gloss.ZIndex = (if parent:IsA("GuiObject") then parent.ZIndex else 1) + 1
	gloss.Parent = parent
	addCorner(gloss, cornerPx)
	return gloss
end

local function getRarityCardColors(rarity: MeteorConfig.Rarity): (Color3, Color3)
	if rarity == "Common" then
		return rgb(168, 174, 186), rgb(118, 124, 136)
	elseif rarity == "Uncommon" then
		return rgb(92, 248, 96), rgb(34, 186, 52)
	elseif rarity == "Rare" then
		return rgb(68, 178, 255), rgb(24, 96, 232)
	elseif rarity == "Epic" then
		return rgb(242, 82, 214), rgb(172, 32, 168)
	elseif rarity == "Legendary" then
		return rgb(255, 232, 68), rgb(242, 158, 18)
	elseif rarity == "Mythic" then
		return rgb(255, 76, 98), rgb(188, 20, 44)
	elseif rarity == "Cosmic" then
		return rgb(150, 45, 255), rgb(65, 10, 155)
	elseif rarity == "Secret" then
		return rgb(255, 255, 255), rgb(224, 232, 246)
	elseif rarity == "Eternal" then
		return rgb(72, 255, 222), rgb(118, 26, 206)
	end
	return rgb(168, 174, 186), rgb(118, 124, 136)
end

-- Pure-UI crisp white/blue book icon matching the reference screenshot (no external assets)
local function buildBookIcon(parent: Instance, isBlueBook: boolean?)
	local coverColor = if isBlueBook then rgb(66, 198, 255) else rgb(255, 255, 255)
	local spineColor = if isBlueBook then rgb(28, 134, 214) else rgb(218, 226, 238)
	local lineColor = if isBlueBook then rgb(220, 248, 255) else rgb(34, 38, 48)

	local holder = Instance.new("Frame")
	holder.Name = "BookIcon"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(0.84, 0.84)
	holder.Rotation = -10
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.ZIndex = (if parent:IsA("GuiObject") then parent.ZIndex else 5) + 1
	holder.Parent = parent

	-- Back pages / bottom thickness
	local pages = Instance.new("Frame")
	pages.Name = "Pages"
	pages.AnchorPoint = Vector2.new(0.5, 0.5)
	pages.Position = UDim2.fromScale(0.53, 0.56)
	pages.Size = UDim2.fromScale(0.76, 0.84)
	pages.BackgroundColor3 = spineColor
	pages.BorderSizePixel = 0
	pages.Active = false
	pages.ZIndex = holder.ZIndex
	pages.Parent = holder
	addCorner(pages, 6)
	addStroke(pages, 2.8, rgb(16, 16, 24), true)

	-- Front cover
	local cover = Instance.new("Frame")
	cover.Name = "Cover"
	cover.AnchorPoint = Vector2.new(0.5, 0.5)
	cover.Position = UDim2.fromScale(0.47, 0.46)
	cover.Size = UDim2.fromScale(0.76, 0.82)
	cover.BackgroundColor3 = coverColor
	cover.BorderSizePixel = 0
	cover.Active = false
	cover.ZIndex = holder.ZIndex + 1
	cover.Parent = holder
	addCorner(cover, 6)
	addStroke(cover, 2.8, rgb(16, 16, 24), true)

	-- Two crisp horizontal cover lines
	local line1 = Instance.new("Frame")
	line1.Name = "Line1"
	line1.AnchorPoint = Vector2.new(0.5, 0.5)
	line1.Position = UDim2.fromScale(0.52, 0.34)
	line1.Size = UDim2.fromScale(0.56, 0.11)
	line1.BackgroundColor3 = lineColor
	line1.BorderSizePixel = 0
	line1.Active = false
	line1.ZIndex = holder.ZIndex + 2
	line1.Parent = cover
	addCorner(line1, 3)

	local line2 = Instance.new("Frame")
	line2.Name = "Line2"
	line2.AnchorPoint = Vector2.new(0.5, 0.5)
	line2.Position = UDim2.fromScale(0.46, 0.54)
	line2.Size = UDim2.fromScale(0.44, 0.11)
	line2.BackgroundColor3 = lineColor
	line2.BorderSizePixel = 0
	line2.Active = false
	line2.ZIndex = holder.ZIndex + 2
	line2.Parent = cover
	addCorner(line2, 3)
end

-- Procedural candy scenic background for each Zone's left vertical banner
local function buildZoneBannerArt(parent: Instance, bannerStyle: string)
	local baseZ = if parent:IsA("GuiObject") then parent.ZIndex else 5

	if bannerStyle == "Cosmic" or bannerStyle == "Void" then
		-- Candy starry Cosmic banner (deep galactic sky, nebula glow, ringed planet, moon & twinkling stars)
		addGradient(parent, rgb(22, 16, 68), rgb(104, 34, 178), 90)

		-- Soft nebula glow patches
		local neb1 = Instance.new("Frame")
		neb1.AnchorPoint = Vector2.new(0.5, 0.5)
		neb1.Position = UDim2.fromScale(0.32, 0.28)
		neb1.Size = UDim2.fromOffset(66, 66)
		neb1.BackgroundColor3 = rgb(72, 242, 236)
		neb1.BackgroundTransparency = 0.72
		neb1.BorderSizePixel = 0
		neb1.ZIndex = baseZ + 1
		neb1.Parent = parent
		addCorner(neb1, 99)

		local neb2 = Instance.new("Frame")
		neb2.AnchorPoint = Vector2.new(0.5, 0.5)
		neb2.Position = UDim2.fromScale(0.72, 0.68)
		neb2.Size = UDim2.fromOffset(72, 72)
		neb2.BackgroundColor3 = rgb(224, 72, 245)
		neb2.BackgroundTransparency = 0.68
		neb2.BorderSizePixel = 0
		neb2.ZIndex = baseZ + 1
		neb2.Parent = parent
		addCorner(neb2, 99)

		-- Twinkling stars scattered across the cosmic sky
		local starSpecs = {
			{ 0.16, 0.14, 5, rgb(255, 255, 255) },
			{ 0.78, 0.12, 4, rgb(148, 255, 246) },
			{ 0.44, 0.22, 3, rgb(255, 242, 152) },
			{ 0.84, 0.34, 5, rgb(255, 255, 255) },
			{ 0.20, 0.48, 4, rgb(255, 186, 255) },
			{ 0.76, 0.58, 3, rgb(148, 255, 246) },
			{ 0.24, 0.76, 5, rgb(255, 255, 255) },
			{ 0.66, 0.84, 4, rgb(255, 242, 152) },
			{ 0.86, 0.78, 3, rgb(255, 255, 255) },
		}
		for _, st in starSpecs do
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Position = UDim2.fromScale(st[1] :: number, st[2] :: number)
			dot.Size = UDim2.fromOffset(st[3] :: number, st[3] :: number)
			dot.BackgroundColor3 = st[4] :: Color3
			dot.BorderSizePixel = 0
			dot.ZIndex = baseZ + 2
			dot.Parent = parent
			addCorner(dot, 99)
		end

		-- Secondary small glowing candy moon (upper-right)
		local miniPlanet = Instance.new("Frame")
		miniPlanet.AnchorPoint = Vector2.new(0.5, 0.5)
		miniPlanet.Position = UDim2.fromScale(0.74, 0.25)
		miniPlanet.Size = UDim2.fromOffset(22, 22)
		miniPlanet.BackgroundColor3 = rgb(255, 124, 228)
		miniPlanet.BorderSizePixel = 0
		miniPlanet.ZIndex = baseZ + 3
		miniPlanet.Parent = parent
		addCorner(miniPlanet, 99)
		addGradient(miniPlanet, rgb(255, 214, 252), rgb(178, 52, 224), 45)
		addStroke(miniPlanet, 2.0, rgb(26, 12, 54), true)

		-- Main ringed turquoise-violet candy planet (center-lower)
		local planet = Instance.new("Frame")
		planet.AnchorPoint = Vector2.new(0.5, 0.5)
		planet.Position = UDim2.fromScale(0.46, 0.66)
		planet.Size = UDim2.fromOffset(48, 48)
		planet.BackgroundColor3 = rgb(88, 242, 248)
		planet.BorderSizePixel = 0
		planet.ZIndex = baseZ + 3
		planet.Parent = parent
		addCorner(planet, 99)
		addGradient(planet, rgb(124, 255, 242), rgb(118, 48, 224), 135)
		addStroke(planet, 2.5, rgb(24, 14, 52), true)

		-- Tilted glowing planetary ring
		local ring = Instance.new("Frame")
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.46, 0.66)
		ring.Size = UDim2.fromOffset(78, 16)
		ring.Rotation = -18
		ring.BackgroundTransparency = 1
		ring.BorderSizePixel = 0
		ring.ZIndex = baseZ + 4
		ring.Parent = parent
		addCorner(ring, 99)
		addStroke(ring, 3.2, rgb(224, 255, 252), true)

		-- Subtle starry cosmic hill/horizon at bottom
		local horizon = Instance.new("Frame")
		horizon.AnchorPoint = Vector2.new(0.5, 1)
		horizon.Position = UDim2.fromScale(0.5, 1.12)
		horizon.Size = UDim2.fromScale(1.45, 0.28)
		horizon.Rotation = -4
		horizon.BackgroundColor3 = rgb(44, 18, 92)
		horizon.BorderSizePixel = 0
		horizon.ZIndex = baseZ + 5
		horizon.Parent = parent
		addCorner(horizon, 34)
		addStroke(horizon, 2.2, rgb(140, 248, 255), true)
	elseif bannerStyle == "Volcano" then
		-- Candy fiery Volcano banner (fiery sunset sky, dark smoking volcano cone, glowing lava river & embers)
		addGradient(parent, rgb(255, 124, 46), rgb(96, 22, 34), 90)

		-- Glowing volcanic sun/moon haze
		local glow = Instance.new("Frame")
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.fromScale(0.5, 0.34)
		glow.Size = UDim2.fromOffset(44, 44)
		glow.BackgroundColor3 = rgb(255, 224, 96)
		glow.BackgroundTransparency = 0.3
		glow.BorderSizePixel = 0
		glow.ZIndex = baseZ + 1
		glow.Parent = parent
		addCorner(glow, 99)

		-- Rising smoke puffs above the crater
		local smokeSpecs = {
			{ 0.44, 0.24, 24, 0.45 },
			{ 0.58, 0.18, 30, 0.52 },
			{ 0.36, 0.15, 22, 0.58 },
		}
		for _, sm in smokeSpecs do
			local puff = Instance.new("Frame")
			puff.AnchorPoint = Vector2.new(0.5, 0.5)
			puff.Position = UDim2.fromScale(sm[1], sm[2])
			puff.Size = UDim2.fromOffset(sm[3], sm[3])
			puff.BackgroundColor3 = rgb(62, 50, 68)
			puff.BackgroundTransparency = sm[4]
			puff.BorderSizePixel = 0
			puff.ZIndex = baseZ + 1
			puff.Parent = parent
			addCorner(puff, 99)
		end

		-- Stylized dark obsidian volcano mountain (rotated square)
		local volcano = Instance.new("Frame")
		volcano.AnchorPoint = Vector2.new(0.5, 0.5)
		volcano.Position = UDim2.fromScale(0.5, 0.74)
		volcano.Size = UDim2.fromOffset(92, 92)
		volcano.Rotation = 45
		volcano.BackgroundColor3 = rgb(52, 36, 54)
		volcano.BorderSizePixel = 0
		volcano.ZIndex = baseZ + 2
		volcano.Parent = parent
		addStroke(volcano, 2.5, rgb(24, 14, 28), true)

		-- Glowing lava crater lip + pouring lava stream
		local crater = Instance.new("Frame")
		crater.AnchorPoint = Vector2.new(0.5, 0.5)
		crater.Position = UDim2.fromScale(0.5, 0.44)
		crater.Size = UDim2.fromOffset(26, 12)
		crater.BackgroundColor3 = rgb(255, 214, 62)
		crater.BorderSizePixel = 0
		crater.ZIndex = baseZ + 3
		crater.Parent = parent
		addCorner(crater, 99)

		local lavaFlow = Instance.new("Frame")
		lavaFlow.AnchorPoint = Vector2.new(0.5, 0)
		lavaFlow.Position = UDim2.fromScale(0.52, 0.46)
		lavaFlow.Size = UDim2.fromOffset(12, 74)
		lavaFlow.Rotation = -8
		lavaFlow.BackgroundColor3 = rgb(255, 96, 28)
		lavaFlow.BorderSizePixel = 0
		lavaFlow.ZIndex = baseZ + 3
		lavaFlow.Parent = parent
		addCorner(lavaFlow, 6)
		addGradient(lavaFlow, rgb(255, 224, 68), rgb(255, 58, 26), 90)

		-- Floating ember sparks
		local emberCoords = {
			{ 0.22, 0.36, 6 },
			{ 0.78, 0.30, 5 },
			{ 0.28, 0.54, 5 },
			{ 0.74, 0.52, 6 },
			{ 0.62, 0.38, 4 },
		}
		for _, ec in emberCoords do
			local spark = Instance.new("Frame")
			spark.AnchorPoint = Vector2.new(0.5, 0.5)
			spark.Position = UDim2.fromScale(ec[1], ec[2])
			spark.Size = UDim2.fromOffset(ec[3], ec[3])
			spark.BackgroundColor3 = rgb(255, 226, 86)
			spark.BorderSizePixel = 0
			spark.ZIndex = baseZ + 4
			spark.Parent = parent
			addCorner(spark, 99)
		end

		-- Bubbling lava pool at the bottom of the banner
		local pool1 = Instance.new("Frame")
		pool1.AnchorPoint = Vector2.new(0.5, 1)
		pool1.Position = UDim2.fromScale(0.35, 1.08)
		pool1.Size = UDim2.fromScale(1.4, 0.34)
		pool1.Rotation = -6
		pool1.BackgroundColor3 = rgb(238, 62, 24)
		pool1.BorderSizePixel = 0
		pool1.ZIndex = baseZ + 4
		pool1.Parent = parent
		addCorner(pool1, 36)

		local pool2 = Instance.new("Frame")
		pool2.AnchorPoint = Vector2.new(0.5, 1)
		pool2.Position = UDim2.fromScale(0.68, 1.12)
		pool2.Size = UDim2.fromScale(1.35, 0.28)
		pool2.Rotation = 6
		pool2.BackgroundColor3 = rgb(255, 152, 34)
		pool2.BorderSizePixel = 0
		pool2.ZIndex = baseZ + 5
		pool2.Parent = parent
		addCorner(pool2, 32)
	elseif bannerStyle == "Frost" then
		-- Candy snowy Frost banner (icy sky, snowy mountains, snowflakes, snowdrifts)
		addGradient(parent, rgb(138, 228, 255), rgb(66, 148, 238), 90)

		-- Crisp frost moon / winter sun
		local moon = Instance.new("Frame")
		moon.AnchorPoint = Vector2.new(0.5, 0.5)
		moon.Position = UDim2.fromScale(0.74, 0.23)
		moon.Size = UDim2.fromOffset(28, 28)
		moon.BackgroundColor3 = rgb(236, 252, 255)
		moon.BorderSizePixel = 0
		moon.ZIndex = baseZ + 1
		moon.Parent = parent
		addCorner(moon, 99)

		-- Snowy mountain peaks (rotated squares)
		local peak1 = Instance.new("Frame")
		peak1.AnchorPoint = Vector2.new(0.5, 0.5)
		peak1.Position = UDim2.fromScale(0.28, 0.68)
		peak1.Size = UDim2.fromOffset(56, 56)
		peak1.Rotation = 45
		peak1.BackgroundColor3 = rgb(168, 222, 255)
		peak1.BorderSizePixel = 0
		peak1.ZIndex = baseZ + 2
		peak1.Parent = parent
		addStroke(peak1, 2, rgb(76, 142, 212), true)

		local peak2 = Instance.new("Frame")
		peak2.AnchorPoint = Vector2.new(0.5, 0.5)
		peak2.Position = UDim2.fromScale(0.72, 0.64)
		peak2.Size = UDim2.fromOffset(62, 62)
		peak2.Rotation = 45
		peak2.BackgroundColor3 = rgb(214, 242, 255)
		peak2.BorderSizePixel = 0
		peak2.ZIndex = baseZ + 2
		peak2.Parent = parent
		addStroke(peak2, 2, rgb(92, 162, 228), true)

		-- Subtle floating snowflake dots
		local snowCoords = {
			{ 0.2, 0.34, 6 },
			{ 0.48, 0.28, 5 },
			{ 0.82, 0.42, 6 },
			{ 0.35, 0.48, 4 },
			{ 0.62, 0.38, 5 },
		}
		for _, sc in snowCoords do
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Position = UDim2.fromScale(sc[1], sc[2])
			dot.Size = UDim2.fromOffset(sc[3], sc[3])
			dot.BackgroundColor3 = Color3.new(1, 1, 1)
			dot.BackgroundTransparency = 0.2
			dot.BorderSizePixel = 0
			dot.ZIndex = baseZ + 3
			dot.Parent = parent
			addCorner(dot, 99)
		end

		-- Rolling white snowdrifts at bottom
		local drift1 = Instance.new("Frame")
		drift1.AnchorPoint = Vector2.new(0.5, 1)
		drift1.Position = UDim2.fromScale(0.32, 1.08)
		drift1.Size = UDim2.fromScale(1.4, 0.36)
		drift1.Rotation = -8
		drift1.BackgroundColor3 = rgb(224, 246, 255)
		drift1.BorderSizePixel = 0
		drift1.ZIndex = baseZ + 4
		drift1.Parent = parent
		addCorner(drift1, 36)

		local drift2 = Instance.new("Frame")
		drift2.AnchorPoint = Vector2.new(0.5, 1)
		drift2.Position = UDim2.fromScale(0.7, 1.12)
		drift2.Size = UDim2.fromScale(1.35, 0.3)
		drift2.Rotation = 7
		drift2.BackgroundColor3 = rgb(248, 252, 255)
		drift2.BorderSizePixel = 0
		drift2.ZIndex = baseZ + 5
		drift2.Parent = parent
		addCorner(drift2, 32)
	elseif bannerStyle == "Desert" then
		addGradient(parent, rgb(255, 214, 96), rgb(235, 132, 46), 90)

		-- Bright desert sun
		local sun = Instance.new("Frame")
		sun.AnchorPoint = Vector2.new(0.5, 0.5)
		sun.Position = UDim2.fromScale(0.72, 0.24)
		sun.Size = UDim2.fromOffset(32, 32)
		sun.BackgroundColor3 = rgb(255, 246, 152)
		sun.BorderSizePixel = 0
		sun.ZIndex = baseZ + 1
		sun.Parent = parent
		addCorner(sun, 99)

		-- Back dune
		local dune1 = Instance.new("Frame")
		dune1.AnchorPoint = Vector2.new(0.5, 1)
		dune1.Position = UDim2.fromScale(0.3, 1.06)
		dune1.Size = UDim2.fromScale(1.3, 0.42)
		dune1.Rotation = -10
		dune1.BackgroundColor3 = rgb(246, 178, 72)
		dune1.BorderSizePixel = 0
		dune1.ZIndex = baseZ + 2
		dune1.Parent = parent
		addCorner(dune1, 36)

		-- Stylized pyramid (rotated square)
		local pyramid = Instance.new("Frame")
		pyramid.AnchorPoint = Vector2.new(0.5, 0.5)
		pyramid.Position = UDim2.fromScale(0.52, 0.68)
		pyramid.Size = UDim2.fromOffset(52, 52)
		pyramid.Rotation = 45
		pyramid.BackgroundColor3 = rgb(218, 138, 44)
		pyramid.BorderSizePixel = 0
		pyramid.ZIndex = baseZ + 2
		pyramid.Parent = parent
		addStroke(pyramid, 2, rgb(146, 82, 22), true)

		-- Front sand hill
		local dune2 = Instance.new("Frame")
		dune2.AnchorPoint = Vector2.new(0.5, 1)
		dune2.Position = UDim2.fromScale(0.65, 1.1)
		dune2.Size = UDim2.fromScale(1.4, 0.36)
		dune2.Rotation = 8
		dune2.BackgroundColor3 = rgb(255, 206, 98)
		dune2.BorderSizePixel = 0
		dune2.ZIndex = baseZ + 3
		dune2.Parent = parent
		addCorner(dune2, 32)
	else
		-- Meadow / Forest scenic banner
		addGradient(parent, rgb(104, 212, 255), rgb(164, 244, 156), 90)

		-- Sun
		local sun = Instance.new("Frame")
		sun.AnchorPoint = Vector2.new(0.5, 0.5)
		sun.Position = UDim2.fromScale(0.75, 0.22)
		sun.Size = UDim2.fromOffset(26, 26)
		sun.BackgroundColor3 = rgb(255, 244, 128)
		sun.BorderSizePixel = 0
		sun.ZIndex = baseZ + 1
		sun.Parent = parent
		addCorner(sun, 99)

		-- Tree trunk
		local trunk = Instance.new("Frame")
		trunk.AnchorPoint = Vector2.new(0.5, 1)
		trunk.Position = UDim2.fromScale(0.32, 0.82)
		trunk.Size = UDim2.fromScale(0.2, 0.36)
		trunk.BackgroundColor3 = rgb(134, 82, 42)
		trunk.BorderSizePixel = 0
		trunk.ZIndex = baseZ + 2
		trunk.Parent = parent
		addCorner(trunk, 4)

		-- Lush foliage puffs
		local puffSpecs = {
			{ UDim2.fromScale(0.32, 0.42), UDim2.fromOffset(48, 44), rgb(54, 184, 58) },
			{ UDim2.fromScale(0.18, 0.50), UDim2.fromOffset(36, 34), rgb(76, 214, 72) },
			{ UDim2.fromScale(0.50, 0.48), UDim2.fromOffset(38, 36), rgb(88, 228, 76) },
			{ UDim2.fromScale(0.76, 0.62), UDim2.fromOffset(34, 32), rgb(64, 196, 62) },
		}
		for _, spec in puffSpecs do
			local puff = Instance.new("Frame")
			puff.AnchorPoint = Vector2.new(0.5, 0.5)
			puff.Position = spec[1]
			puff.Size = spec[2]
			puff.BackgroundColor3 = spec[3]
			puff.BorderSizePixel = 0
			puff.ZIndex = baseZ + 3
			puff.Parent = parent
			addCorner(puff, 99)
		end

		-- Rolling green hills
		local hill1 = Instance.new("Frame")
		hill1.AnchorPoint = Vector2.new(0.5, 1)
		hill1.Position = UDim2.fromScale(0.35, 1.08)
		hill1.Size = UDim2.fromScale(1.4, 0.34)
		hill1.BackgroundColor3 = rgb(78, 206, 66)
		hill1.BorderSizePixel = 0
		hill1.ZIndex = baseZ + 4
		hill1.Parent = parent
		addCorner(hill1, 36)

		local hill2 = Instance.new("Frame")
		hill2.AnchorPoint = Vector2.new(0.5, 1)
		hill2.Position = UDim2.fromScale(0.72, 1.12)
		hill2.Size = UDim2.fromScale(1.3, 0.28)
		hill2.BackgroundColor3 = rgb(104, 232, 74)
		hill2.BorderSizePixel = 0
		hill2.ZIndex = baseZ + 5
		hill2.Parent = parent
		addCorner(hill2, 32)
	end
end

-- Populates a ViewportFrame with a 3D Gobbler model (either dark silhouette or full color).
-- Returns the model and its base framing offset so the preview panel can smoothly rotate it.
local function populateGobblerViewport(
	vp: ViewportFrame,
	entry: GobblerIndexConfig.IndexEntry,
	isUnlocked: boolean
): (Model, Vector3)
	for _, child in vp:GetChildren() do
		if not child:IsA("Camera") then
			child:Destroy()
		end
	end

	local cam = vp:FindFirstChildOfClass("Camera")
	if not cam then
		cam = Instance.new("Camera")
		cam.FieldOfView = 36
		cam.Parent = vp
		vp.CurrentCamera = cam
	end

	if isUnlocked then
		vp.Ambient = rgb(236, 240, 250)
		vp.LightColor = rgb(255, 252, 244)
		vp.LightDirection = Vector3.new(-0.8, -1.0, 0.9)
		vp.ImageColor3 = Color3.new(1, 1, 1)
	else
		-- Crisp dark silhouette just like Pet Simulator / reference screenshot
		vp.Ambient = rgb(16, 18, 24)
		vp.LightColor = rgb(16, 18, 24)
		vp.LightDirection = Vector3.new(0, -1, 0)
		vp.ImageColor3 = rgb(36, 40, 48)
	end

	local model = GooberConfig.BuildGoober(entry.ZoneIndex, entry.MeteorId, 1, false, entry.Key)
	if not isUnlocked then
		for _, desc in model:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Color = rgb(24, 26, 32)
				desc.Material = Enum.Material.SmoothPlastic
				desc.Reflectance = 0
				if desc.Transparency > 0.85 then
					desc.Transparency = 1
				end
			elseif desc:IsA("Light") or desc:IsA("ParticleEmitter") then
				desc:Destroy()
			end
		end
	end

	model.Parent = vp
	local bbCFrame, bbSize = model:GetBoundingBox()
	local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
	local radius = math.max(0.85, bbSize.Magnitude * 0.5)
	local camDist = (radius / math.sin(math.rad(18))) * 0.9

	model:PivotTo(CFrame.Angles(math.rad(-6), math.rad(20), 0) * CFrame.new(-centerOffset))
	cam.CFrame = CFrame.lookAt(Vector3.new(0, camDist * 0.16, -camDist), Vector3.new(0, 0, 0))

	return model, centerOffset
end

-- Builds a small 3D pickaxe icon inside a ViewportFrame for each Zone's completion reward badge
local function buildPickaxeBadgeViewport(parent: Instance, zoneIndex: number)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "PickaxeRewardVP"
	vp.Size = UDim2.fromScale(1, 1)
	vp.BackgroundTransparency = 1
	vp.BorderSizePixel = 0
	vp.Active = false
	vp.Ambient = rgb(238, 242, 255)
	vp.LightColor = rgb(255, 252, 244)
	vp.LightDirection = Vector3.new(-1, -1, -0.8)
	vp.ZIndex = (if parent:IsA("GuiObject") then parent.ZIndex else 8) + 1
	vp.Parent = parent

	local cam = Instance.new("Camera")
	cam.FieldOfView = 38
	cam.Parent = vp
	vp.CurrentCamera = cam

	local pickaxeId = if zoneIndex == 4 then "CandyPickaxe" elseif zoneIndex == 3 then "AquaPickaxe" elseif zoneIndex == 2 then "SolarPickaxe" else "MossyPickaxe"
	local model = PickaxeModel.CreatePreviewModel(pickaxeId, 1, false)
	model.Parent = vp

	local bbCFrame, bbSize = model:GetBoundingBox()
	local centerOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
	local radius = math.max(1.1, bbSize.Magnitude * 0.5)
	local camDist = (radius / math.sin(math.rad(19))) * 0.92

	model:PivotTo(CFrame.Angles(math.rad(6), math.rad(90), math.rad(-32)) * CFrame.new(-centerOffset))
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 0.1, camDist), Vector3.new(0, 0, 0))
end

type CardRef = {
	Entry: GobblerIndexConfig.IndexEntry,
	Button: TextButton,
	Stroke: UIStroke,
	NameLabel: TextLabel,
	Viewport: ViewportFrame,
	StatusBadge: TextLabel,
	LastUnlocked: boolean?,
}

type ZoneBarRef = {
	ZoneIndex: number,
	Total: number,
	Fill: Frame,
	CountLabel: TextLabel,
	AuraBtn: TextButton,
	AuraStroke: UIStroke,
	AuraStatusLabel: TextLabel,
	EquipFullBtn: TextButton,
	EquipFullGrad: UIGradient,
	EquipFullStroke: UIStroke,
}

function GobblerIndex.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")

	local syncRemote = remotes:WaitForChild("GobblerIndexSync") :: RemoteEvent
	local requestRemote = remotes:WaitForChild("RequestGobblerIndex") :: RemoteEvent
	local claimRemote = remotes:WaitForChild("ClaimGobblerIndexReward") :: RemoteEvent
	local claimResultRemote = remotes:WaitForChild("GobblerIndexClaimResult") :: RemoteEvent
	local selectAuraRemote = remotes:WaitForChild("SelectIndexAuraZone") :: RemoteEvent

	local zones = GobblerIndexConfig.GetZones()
	local totalGobblers = GobblerIndexConfig.GetTotalCount()

	-- Client mirror of server state
	local unlockedSet: { [string]: boolean } = {}
	local claimedSet: { [string]: boolean } = {}
	local completedZoneSet: { [number]: boolean } = {}
	local activeAuraZone = 0
	local cashBonusPercent = 0

	local isOpen = false
	local selectedKey: string = if zones[1] and zones[1].Entries[1] then zones[1].Entries[1].Key else ""

	local previewModel: Model? = nil
	local previewCenterOffset = Vector3.zero
	local previewSpinAngle = math.rad(20)

	local cardRefsByKey: { [string]: CardRef } = {}
	local zoneBarRefs: { [number]: ZoneBarRef } = {}
	local cosmicShimmerGradients: { UIGradient } = {}

	-- =========================================================================
	-- ScreenGui
	-- =========================================================================
	local gui = Instance.new("ScreenGui")
	gui.Name = "GobblerIndexGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 15
	gui.Parent = playerGui

	-- =========================================================================
	-- 1) LEFT-SIDE HUD "Index" BUTTON (exact same Y level as right Orb icon)
	-- =========================================================================
	local hudBtnHolder = Instance.new("Frame")
	hudBtnHolder.Name = "IndexHudButtonHolder"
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

	local PlatformUI = require(script.Parent.PlatformUI)
	local hudBaseScale = 1
	PlatformUI.BindViewportChanged(function(vp: Vector2)
		if PlatformUI.IsMobileLayout() then
			hudBtnHolder.Position = UDim2.new(0.015, 0, 0.55, 0)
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
	hudBevel.BackgroundColor3 = rgb(0, 118, 198)
	hudBevel.BorderSizePixel = 0
	hudBevel.ZIndex = 5
	hudBevel.Parent = hudBtnHolder
	addCorner(hudBevel, 12)
	addStroke(hudBevel, 3.8, rgb(18, 10, 36), true)

	local hudBtn = Instance.new("TextButton")
	hudBtn.Name = "IndexButton"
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
	addStroke(hudBtn, 3.8, rgb(18, 10, 36), true)
	addGradient(hudBtn, rgb(32, 246, 255), rgb(0, 174, 255), 90)
	addGloss(hudBtn, 9, 0.72)

	-- Subtle candy square tiles inside the button (like the screenshot!)
	for i = 0, 3 do
		local sq = Instance.new("Frame")
		sq.Name = "Tile_" .. tostring(i)
		sq.Position = UDim2.fromOffset(12 + i * 34, 14 + (i % 2) * 14)
		sq.Size = UDim2.fromOffset(18, 18)
		sq.BackgroundColor3 = rgb(0, 152, 224)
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
	buildBookIcon(hudIconHost, false)

	local hudLabel = Instance.new("TextLabel")
	hudLabel.Name = "Title"
	hudLabel.AnchorPoint = Vector2.new(0, 0.5)
	hudLabel.Position = UDim2.new(0, 52, 0.5, -1)
	hudLabel.Size = UDim2.new(1, -58, 0.85, 0)
	hudLabel.BackgroundTransparency = 1
	hudLabel.Font = Enum.Font.FredokaOne
	hudLabel.Text = "Index"
	hudLabel.TextColor3 = Color3.new(1, 1, 1)
	hudLabel.TextScaled = true
	hudLabel.TextXAlignment = Enum.TextXAlignment.Left
	hudLabel.ZIndex = 9
	hudLabel.Parent = hudBtn
	addStroke(hudLabel, 3.8, rgb(12, 12, 18), false)

	local hudLabelConstraint = Instance.new("UITextSizeConstraint")
	hudLabelConstraint.MaxTextSize = 30
	hudLabelConstraint.MinTextSize = 14
	hudLabelConstraint.Parent = hudLabel

	-- Red/gold unclaimed rewards badge on top-right of the Index HUD button
	local unclaimedBadge = Instance.new("TextLabel")
	unclaimedBadge.Name = "UnclaimedBadge"
	unclaimedBadge.AnchorPoint = Vector2.new(0.5, 0.5)
	unclaimedBadge.Position = UDim2.new(1, -4, 0, 2)
	unclaimedBadge.Size = UDim2.fromOffset(24, 24)
	unclaimedBadge.BackgroundColor3 = rgb(255, 62, 74)
	unclaimedBadge.BorderSizePixel = 0
	unclaimedBadge.Font = Enum.Font.FredokaOne
	unclaimedBadge.Text = "1"
	unclaimedBadge.TextColor3 = Color3.new(1, 1, 1)
	unclaimedBadge.TextSize = 14
	unclaimedBadge.Visible = false
	unclaimedBadge.ZIndex = 12
	unclaimedBadge.Parent = hudBtnHolder
	addCorner(unclaimedBadge, 99)
	addStroke(unclaimedBadge, 2.5, rgb(18, 10, 22), true)

	-- Hover & press micro-animations for HUD button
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
	-- 2) RECTANGULAR CENTERED "Gobbler Index" MODAL WINDOW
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
	modal.Name = "GobblerIndexModal"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.fromScale(0.66, 0.68)
	modal.BackgroundColor3 = rgb(44, 48, 62)
	modal.BorderSizePixel = 0
	modal.Visible = false
	modal.ZIndex = 22
	modal.Parent = gui
	addCorner(modal, 16)
	addStroke(modal, 4.5, rgb(16, 18, 26), true)

	local modalAspect = Instance.new("UIAspectRatioConstraint")
	modalAspect.AspectRatio = 1.62
	modalAspect.DominantAxis = Enum.DominantAxis.Width
	modalAspect.Parent = modal

	local modalSizeConstraint = Instance.new("UISizeConstraint")
	modalSizeConstraint.MinSize = Vector2.new(380, 240)
	modalSizeConstraint.MaxSize = Vector2.new(980, 610)
	modalSizeConstraint.Parent = modal

	local modalScale = Instance.new("UIScale")
	modalScale.Scale = 0.85
	modalScale.Parent = modal

	-- Confetti / floating text FX overlay layer inside modal
	local fxLayer = Instance.new("Frame")
	fxLayer.Name = "FxLayer"
	fxLayer.Size = UDim2.fromScale(1, 1)
	fxLayer.BackgroundTransparency = 1
	fxLayer.BorderSizePixel = 0
	fxLayer.ZIndex = 60
	fxLayer.Parent = modal

	-- -------------------------------------------------------------------------
	-- Top Bar ("Gobbler Index" + Cash Bonus pill + Red "X")
	-- -------------------------------------------------------------------------
	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Size = UDim2.new(1, 0, 0, 56)
	topBar.BackgroundColor3 = Color3.new(1, 1, 1)
	topBar.BorderSizePixel = 0
	topBar.ClipsDescendants = true
	topBar.ZIndex = 24
	topBar.Parent = modal
	addCorner(topBar, 14)
	addStroke(topBar, 3.5, rgb(16, 18, 26), true)
	addGradient(topBar, rgb(76, 214, 255), rgb(26, 158, 245), 90)
	addGloss(topBar, 10, 0.72)

	-- Decorative diagonal shine stripe on top bar
	local stripe = Instance.new("Frame")
	stripe.Name = "ShineStripe"
	stripe.AnchorPoint = Vector2.new(0.5, 0.5)
	stripe.Position = UDim2.fromScale(0.58, 0.5)
	stripe.Size = UDim2.new(0, 74, 2.2, 0)
	stripe.Rotation = 22
	stripe.BackgroundColor3 = Color3.new(1, 1, 1)
	stripe.BackgroundTransparency = 0.76
	stripe.BorderSizePixel = 0
	stripe.ZIndex = 24
	stripe.Parent = topBar

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.AnchorPoint = Vector2.new(0, 0.5)
	titleLabel.Position = UDim2.new(0, 18, 0.5, 0)
	titleLabel.Size = UDim2.new(0.5, 0, 0.82, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.Text = "Gobbler Index"
	titleLabel.TextColor3 = Color3.new(1, 1, 1)
	titleLabel.TextScaled = true
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.ZIndex = 26
	titleLabel.Parent = topBar
	addStroke(titleLabel, 4, rgb(14, 14, 22), false)

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 32
	titleConstraint.MinTextSize = 18
	titleConstraint.Parent = titleLabel

	-- Cash bonus pill (shows "+0.5% Cash" / "+1.0% Cash" when at least 1 zone is completed)
	local bonusPill = Instance.new("TextLabel")
	bonusPill.Name = "CashBonusPill"
	bonusPill.AnchorPoint = Vector2.new(1, 0.5)
	bonusPill.Position = UDim2.new(1, -66, 0.5, 0)
	bonusPill.Size = UDim2.fromOffset(156, 32)
	bonusPill.BackgroundColor3 = rgb(26, 46, 36)
	bonusPill.BorderSizePixel = 0
	bonusPill.Font = Enum.Font.FredokaOne
	bonusPill.Text = "💰 +0.5% Cash"
	bonusPill.TextColor3 = rgb(104, 255, 118)
	bonusPill.TextSize = 16
	bonusPill.Visible = false
	bonusPill.ZIndex = 26
	bonusPill.Parent = topBar
	addCorner(bonusPill, 10)
	addStroke(bonusPill, 2.5, rgb(14, 24, 18), true)

	-- Red Close "X" button
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -10, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(42, 42)
	closeBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = false
	closeBtn.Font = Enum.Font.FredokaOne
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.TextSize = 26
	closeBtn.ZIndex = 27
	closeBtn.Parent = topBar
	addCorner(closeBtn, 10)
	addStroke(closeBtn, 3.2, rgb(22, 10, 14), true)
	addGradient(closeBtn, rgb(255, 84, 84), rgb(212, 24, 34), 90)
	addGloss(closeBtn, 7, 0.72)

	local closeTextStroke = Instance.new("UIStroke")
	closeTextStroke.Thickness = 2.6
	closeTextStroke.Color = rgb(20, 8, 12)
	closeTextStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	closeTextStroke.Parent = closeBtn

	local closeScale = Instance.new("UIScale")
	closeScale.Scale = 1
	closeScale.Parent = closeBtn

	closeBtn.MouseEnter:Connect(function()
		UISounds.PlayHover()
		TweenService:Create(closeScale, TweenInfo.new(0.1), { Scale = 1.09 }):Play()
	end)
	closeBtn.MouseLeave:Connect(function()
		TweenService:Create(closeScale, TweenInfo.new(0.1), { Scale = 1.0 }):Play()
	end)

	-- -------------------------------------------------------------------------
	-- Main Content Body (Left 65% + Right 33%)
	-- -------------------------------------------------------------------------
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.new(0, 12, 0, 66)
	body.Size = UDim2.new(1, -24, 1, -78)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.ZIndex = 23
	body.Parent = modal

	-- =========================================================================
	-- LEFT COLUMN: Scrollable Zones (Zone 1 & Zone 2) + Bottom Overall Bar
	-- =========================================================================
	local leftCol = Instance.new("Frame")
	leftCol.Name = "LeftColumn"
	leftCol.Position = UDim2.fromScale(0, 0)
	leftCol.Size = UDim2.new(0.655, -6, 1, 0)
	leftCol.BackgroundTransparency = 1
	leftCol.BorderSizePixel = 0
	leftCol.ZIndex = 24
	leftCol.Parent = body

	local zonesScroll = Instance.new("ScrollingFrame")
	zonesScroll.Name = "ZonesScroll"
	zonesScroll.Position = UDim2.fromScale(0, 0)
	zonesScroll.Size = UDim2.new(1, 0, 1, -54)
	zonesScroll.BackgroundColor3 = rgb(30, 34, 46)
	zonesScroll.BorderSizePixel = 0
	zonesScroll.ScrollBarThickness = 7
	zonesScroll.ScrollBarImageColor3 = rgb(72, 206, 255)
	zonesScroll.CanvasSize = UDim2.fromOffset(0, 0)
	zonesScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	zonesScroll.ZIndex = 25
	zonesScroll.Parent = leftCol
	addCorner(zonesScroll, 12)
	addStroke(zonesScroll, 3, rgb(16, 18, 26), true)

	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingTop = UDim.new(0, 10)
	scrollPad.PaddingBottom = UDim.new(0, 10)
	scrollPad.PaddingLeft = UDim.new(0, 10)
	scrollPad.PaddingRight = UDim.new(0, 14)
	scrollPad.Parent = zonesScroll

	local scrollList = Instance.new("UIListLayout")
	scrollList.FillDirection = Enum.FillDirection.Vertical
	scrollList.SortOrder = Enum.SortOrder.LayoutOrder
	scrollList.Padding = UDim.new(0, 12)
	scrollList.Parent = zonesScroll

	-- Forward declaration of selection handler
	local selectGobbler: (string) -> ()

	-- Build each Zone Section (Zone 1 Meadow, Zone 2 Desert)
	for zIdx, zoneData in zones do
		local section = Instance.new("Frame")
		section.Name = "ZoneSection_" .. tostring(zoneData.ZoneIndex)
		section.LayoutOrder = zIdx
		section.Size = UDim2.new(1, 0, 0, 276)
		section.BackgroundColor3 = rgb(36, 40, 54)
		section.BorderSizePixel = 0
		section.ZIndex = 26
		section.Parent = zonesScroll
		addCorner(section, 10)
		addStroke(section, 2.8, rgb(16, 18, 26), true)

		-- Left vertical Zone Banner
		local banner = Instance.new("Frame")
		banner.Name = "ZoneBanner"
		banner.Position = UDim2.fromOffset(8, 8)
		banner.Size = UDim2.new(0.21, -8, 1, -16)
		banner.BackgroundColor3 = Color3.new(1, 1, 1)
		banner.BorderSizePixel = 0
		banner.ClipsDescendants = true
		banner.ZIndex = 27
		banner.Parent = section
		addCorner(banner, 8)
		addStroke(banner, 2.5, rgb(16, 18, 26), true)
		buildZoneBannerArt(banner, zoneData.BannerStyle)

		local zoneNameLabel = Instance.new("TextLabel")
		zoneNameLabel.Name = "ZoneName"
		zoneNameLabel.AnchorPoint = Vector2.new(0.5, 0)
		zoneNameLabel.Position = UDim2.new(0.5, 0, 0, 10)
		zoneNameLabel.Size = UDim2.new(0.92, 0, 0, 30)
		zoneNameLabel.BackgroundTransparency = 1
		zoneNameLabel.Font = Enum.Font.FredokaOne
		zoneNameLabel.Text = zoneData.Name
		zoneNameLabel.TextColor3 = Color3.new(1, 1, 1)
		zoneNameLabel.TextScaled = true
		zoneNameLabel.ZIndex = 34
		zoneNameLabel.Parent = banner
		addStroke(zoneNameLabel, 3.2, rgb(14, 14, 22), false)

		local zNameMax = Instance.new("UITextSizeConstraint")
		zNameMax.MaxTextSize = 22
		zNameMax.MinTextSize = 12
		zNameMax.Parent = zoneNameLabel

		-- Right area inside section: 4x2 Gobbler Grid + Bottom Progress Bar
		local rightArea = Instance.new("Frame")
		rightArea.Name = "ZoneRightArea"
		rightArea.Position = UDim2.new(0.21, 6, 0, 8)
		rightArea.Size = UDim2.new(0.79, -14, 1, -16)
		rightArea.BackgroundTransparency = 1
		rightArea.BorderSizePixel = 0
		rightArea.ZIndex = 27
		rightArea.Parent = section

		local gridFrame = Instance.new("Frame")
		gridFrame.Name = "CardsGrid"
		gridFrame.Position = UDim2.fromOffset(0, 0)
		gridFrame.Size = UDim2.new(1, 0, 1, -50)
		gridFrame.BackgroundTransparency = 1
		gridFrame.BorderSizePixel = 0
		gridFrame.ZIndex = 28
		gridFrame.Parent = rightArea

		local gridLayout = Instance.new("UIGridLayout")
		gridLayout.CellSize = UDim2.new(0.25, -6, 0.5, -4)
		gridLayout.CellPadding = UDim2.fromOffset(8, 8)
		gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
		gridLayout.FillDirection = Enum.FillDirection.Horizontal
		gridLayout.Parent = gridFrame

		for eIdx, entry in zoneData.Entries do
			local topCol, botCol = getRarityCardColors(entry.Rarity)

			local card = Instance.new("TextButton")
			card.Name = "Card_" .. entry.Key
			card.LayoutOrder = eIdx
			card.BackgroundColor3 = Color3.new(1, 1, 1)
			card.BorderSizePixel = 0
			card.AutoButtonColor = false
			card.Text = ""
			card.ClipsDescendants = true
			card.ZIndex = 29
			card.Parent = gridFrame
			addCorner(card, 8)
			local isCosmicCard = entry.Rarity == "Cosmic"
			local isSecretCard = entry.Rarity == "Secret"
			local isEternalCard = entry.Rarity == "Eternal"
			local cardStroke = addStroke(
				card,
				if isEternalCard then 4.0 elseif isSecretCard then 3.8 elseif isCosmicCard then 3.4 else 2.8,
				if isEternalCard then Color3.new(1, 1, 1) elseif isSecretCard then rgb(10, 12, 18) elseif isCosmicCard then Color3.new(1, 1, 1) else rgb(14, 16, 24),
				true
			)
			local cardGrad = addGradient(card, topCol, botCol, if isEternalCard then 90 elseif isSecretCard then 45 else 90)

			-- Eternal rarity: multi-color gradient (turquoise-mint top -> luminous white center -> deep cosmic violet/magenta bottom),
			-- bright shiny white UIStroke border & subtle animated shimmer UIGradient!
			if isEternalCard then
				cardGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(72, 255, 222)),
					ColorSequenceKeypoint.new(0.32, rgb(198, 255, 248)),
					ColorSequenceKeypoint.new(0.50, rgb(255, 255, 255)),
					ColorSequenceKeypoint.new(0.76, rgb(198, 56, 232)),
					ColorSequenceKeypoint.new(1, rgb(108, 22, 198)),
				})
				table.insert(cosmicShimmerGradients, cardGrad)

				local borderShimmer = Instance.new("UIGradient")
				borderShimmer.Name = "EternalBorderShimmer"
				borderShimmer.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(255, 255, 255)),
					ColorSequenceKeypoint.new(0.35, rgb(152, 255, 246)),
					ColorSequenceKeypoint.new(0.65, rgb(255, 255, 255)),
					ColorSequenceKeypoint.new(1, rgb(236, 178, 255)),
				})
				borderShimmer.Parent = cardStroke
				table.insert(cosmicShimmerGradients, borderShimmer)

				local glowFrame = Instance.new("Frame")
				glowFrame.Name = "EternalInnerGlow"
				glowFrame.AnchorPoint = Vector2.new(0.5, 0.5)
				glowFrame.Position = UDim2.fromScale(0.5, 0.5)
				glowFrame.Size = UDim2.new(1, -6, 1, -6)
				glowFrame.BackgroundTransparency = 1
				glowFrame.BorderSizePixel = 0
				glowFrame.Active = false
				glowFrame.ZIndex = 30
				glowFrame.Parent = card
				addCorner(glowFrame, 6)

				local innerGlowStroke = addStroke(glowFrame, 2.6, Color3.new(1, 1, 1), true)
				local innerShimmer = Instance.new("UIGradient")
				innerShimmer.Name = "EternalInnerShimmer"
				innerShimmer.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(118, 255, 238)),
					ColorSequenceKeypoint.new(0.5, rgb(255, 255, 255)),
					ColorSequenceKeypoint.new(1, rgb(224, 112, 255)),
				})
				innerShimmer.Parent = innerGlowStroke
				table.insert(cosmicShimmerGradients, innerShimmer)

				local eternalSparkles = {
					{ 0.14, 0.22, "✦", 14, rgb(255, 255, 255) },
					{ 0.86, 0.26, "✦", 13, rgb(120, 255, 242) },
					{ 0.16, 0.78, "✦", 12, rgb(242, 168, 255) },
					{ 0.84, 0.78, "✦", 14, rgb(255, 255, 255) },
				}
				for sIdx, sp in eternalSparkles do
					local starLbl = Instance.new("TextLabel")
					starLbl.Name = "EternalSparkle_" .. tostring(sIdx)
					starLbl.AnchorPoint = Vector2.new(0.5, 0.5)
					starLbl.Position = UDim2.fromScale(sp[1] :: number, sp[2] :: number)
					starLbl.Size = UDim2.fromOffset(18, 18)
					starLbl.BackgroundTransparency = 1
					starLbl.Font = Enum.Font.FredokaOne
					starLbl.Text = sp[3] :: string
					starLbl.TextSize = sp[4] :: number
					starLbl.TextColor3 = sp[5] :: Color3
					starLbl.TextTransparency = 0.05
					starLbl.Active = false
					starLbl.ZIndex = 31
					starLbl.Parent = card
					addStroke(starLbl, 1.5, rgb(32, 14, 64), false)
				end
			end

			-- Secret rarity: pure luminous white with subtle silver-white sheen, thick black outline, and radiant white/prismatic glow!
			if isSecretCard then
				cardGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(255, 255, 255)),
					ColorSequenceKeypoint.new(0.45, rgb(238, 244, 255)),
					ColorSequenceKeypoint.new(0.72, rgb(255, 255, 255)),
					ColorSequenceKeypoint.new(1, rgb(222, 232, 248)),
				})
				table.insert(cosmicShimmerGradients, cardGrad)

				-- Intense inner white / prismatic rainbow luminous glow border
				local glowFrame = Instance.new("Frame")
				glowFrame.Name = "SecretPrismaticGlow"
				glowFrame.AnchorPoint = Vector2.new(0.5, 0.5)
				glowFrame.Position = UDim2.fromScale(0.5, 0.5)
				glowFrame.Size = UDim2.new(1, -6, 1, -6)
				glowFrame.BackgroundTransparency = 1
				glowFrame.BorderSizePixel = 0
				glowFrame.Active = false
				glowFrame.ZIndex = 30
				glowFrame.Parent = card
				addCorner(glowFrame, 6)

				local innerGlowStroke = addStroke(glowFrame, 3.0, Color3.new(1, 1, 1), true)
				local prismGrad = Instance.new("UIGradient")
				prismGrad.Name = "SecretPrismShimmer"
				prismGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(255, 255, 255)),
					ColorSequenceKeypoint.new(0.25, rgb(255, 234, 168)),
					ColorSequenceKeypoint.new(0.5, rgb(186, 246, 255)),
					ColorSequenceKeypoint.new(0.75, rgb(255, 198, 255)),
					ColorSequenceKeypoint.new(1, rgb(255, 255, 255)),
				})
				prismGrad.Parent = innerGlowStroke
				table.insert(cosmicShimmerGradients, prismGrad)

				local secretSparkles = {
					{ 0.14, 0.24, "✦", 14, rgb(255, 240, 148) },
					{ 0.86, 0.28, "✦", 12, rgb(168, 244, 255) },
					{ 0.18, 0.80, "✦", 11, rgb(255, 186, 242) },
					{ 0.84, 0.78, "✦", 13, rgb(255, 255, 255) },
				}
				for sIdx, sp in secretSparkles do
					local starLbl = Instance.new("TextLabel")
					starLbl.Name = "SecretSparkle_" .. tostring(sIdx)
					starLbl.AnchorPoint = Vector2.new(0.5, 0.5)
					starLbl.Position = UDim2.fromScale(sp[1] :: number, sp[2] :: number)
					starLbl.Size = UDim2.fromOffset(18, 18)
					starLbl.BackgroundTransparency = 1
					starLbl.Font = Enum.Font.FredokaOne
					starLbl.Text = sp[3] :: string
					starLbl.TextSize = sp[4] :: number
					starLbl.TextColor3 = sp[5] :: Color3
					starLbl.TextTransparency = 0.08
					starLbl.Active = false
					starLbl.ZIndex = 31
					starLbl.Parent = card
					addStroke(starLbl, 1.6, rgb(18, 20, 28), false)
				end
			end

			-- Cosmic rarity shimmer border + subtle white/cyan star sparkles
			if isCosmicCard then
				local shimmerGrad = Instance.new("UIGradient")
				shimmerGrad.Name = "CosmicBorderShimmer"
				shimmerGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(120, 246, 255)),
					ColorSequenceKeypoint.new(0.35, rgb(255, 255, 255)),
					ColorSequenceKeypoint.new(0.7, rgb(186, 108, 255)),
					ColorSequenceKeypoint.new(1, rgb(120, 246, 255)),
				})
				shimmerGrad.Parent = cardStroke
				table.insert(cosmicShimmerGradients, shimmerGrad)

				local sparkleSpecs = {
					{ 0.14, 0.24, "✦", 12, rgb(255, 255, 255) },
					{ 0.86, 0.30, "✦", 10, rgb(128, 248, 255) },
					{ 0.20, 0.80, "·", 16, rgb(168, 248, 255) },
					{ 0.82, 0.76, "✦", 11, rgb(255, 242, 168) },
				}
				for sIdx, sp in sparkleSpecs do
					local starLbl = Instance.new("TextLabel")
					starLbl.Name = "CosmicSparkle_" .. tostring(sIdx)
					starLbl.AnchorPoint = Vector2.new(0.5, 0.5)
					starLbl.Position = UDim2.fromScale(sp[1] :: number, sp[2] :: number)
					starLbl.Size = UDim2.fromOffset(16, 16)
					starLbl.BackgroundTransparency = 1
					starLbl.Font = Enum.Font.FredokaOne
					starLbl.Text = sp[3] :: string
					starLbl.TextSize = sp[4] :: number
					starLbl.TextColor3 = sp[5] :: Color3
					starLbl.TextTransparency = 0.2
					starLbl.Active = false
					starLbl.ZIndex = 31
					starLbl.Parent = card
				end
			end

			local cardScale = Instance.new("UIScale")
			cardScale.Scale = 1
			cardScale.Parent = card

			local vp = Instance.new("ViewportFrame")
			vp.Name = "GobblerVP"
			vp.AnchorPoint = Vector2.new(0.5, 0.5)
			vp.Position = UDim2.fromScale(0.5, 0.57)
			vp.Size = UDim2.fromScale(0.92, 0.8)
			vp.BackgroundTransparency = 1
			vp.BorderSizePixel = 0
			vp.Active = false
			vp.ZIndex = 30
			vp.Parent = card

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Name = "CardName"
			nameLbl.AnchorPoint = Vector2.new(0.5, 0)
			nameLbl.Position = UDim2.new(0.5, 0, 0, 3)
			nameLbl.Size = UDim2.new(0.94, 0, 0, 20)
			nameLbl.BackgroundTransparency = 1
			nameLbl.Font = Enum.Font.FredokaOne
			nameLbl.Text = "???"
			nameLbl.TextColor3 = Color3.new(1, 1, 1)
			nameLbl.TextScaled = true
			nameLbl.ZIndex = 32
			nameLbl.Parent = card
			addStroke(nameLbl, 2.6, rgb(12, 12, 18), false)

			local nameMax = Instance.new("UITextSizeConstraint")
			nameMax.MaxTextSize = 15
			nameMax.MinTextSize = 9
			nameMax.Parent = nameLbl

			-- Small status badge ("!" when claimable, "✓" when claimed)
			local badge = Instance.new("TextLabel")
			badge.Name = "StatusBadge"
			badge.AnchorPoint = Vector2.new(1, 1)
			badge.Position = UDim2.new(1, -3, 1, -3)
			badge.Size = UDim2.fromOffset(18, 18)
			badge.BackgroundColor3 = rgb(255, 204, 36)
			badge.BorderSizePixel = 0
			badge.Font = Enum.Font.FredokaOne
			badge.Text = "!"
			badge.TextColor3 = Color3.new(1, 1, 1)
			badge.TextSize = 12
			badge.Visible = false
			badge.ZIndex = 33
			badge.Parent = card
			addCorner(badge, 99)
			addStroke(badge, 1.8, rgb(14, 14, 20), true)

			card.MouseEnter:Connect(function()
				UISounds.PlayHover()
				TweenService:Create(cardScale, TweenInfo.new(0.08), { Scale = 1.04 }):Play()
			end)
			card.MouseLeave:Connect(function()
				TweenService:Create(cardScale, TweenInfo.new(0.08), { Scale = 1.0 }):Play()
			end)
			card.MouseButton1Click:Connect(function()
				UISounds.PlayClick()
				selectGobbler(entry.Key)
			end)

			cardRefsByKey[entry.Key] = {
				Entry = entry,
				Button = card,
				Stroke = cardStroke,
				NameLabel = nameLbl,
				Viewport = vp,
				StatusBadge = badge,
				LastUnlocked = nil,
			}
		end

		-- Zone Progress Bar ("0/8") + Pickaxe Aura Reward Icon on the right
		local barRow = Instance.new("Frame")
		barRow.Name = "ZoneProgressBar"
		barRow.AnchorPoint = Vector2.new(0, 1)
		barRow.Position = UDim2.fromScale(0, 1)
		barRow.Size = UDim2.new(1, 0, 0, 42)
		barRow.BackgroundColor3 = rgb(16, 18, 26)
		barRow.BorderSizePixel = 0
		barRow.ClipsDescendants = true
		barRow.ZIndex = 28
		barRow.Parent = rightArea
		addCorner(barRow, 8)
		addStroke(barRow, 2.8, rgb(12, 14, 20), true)

		local barFill = Instance.new("Frame")
		barFill.Name = "Fill"
		barFill.Position = UDim2.fromOffset(0, 0)
		barFill.Size = UDim2.fromScale(0, 1)
		barFill.BackgroundColor3 = Color3.new(1, 1, 1)
		barFill.BorderSizePixel = 0
		barFill.ZIndex = 29
		barFill.Parent = barRow
		addCorner(barFill, 7)
		addGradient(barFill, rgb(92, 246, 98), rgb(34, 188, 48), 90)
		addGloss(barFill, 5, 0.72)

		local countLbl = Instance.new("TextLabel")
		countLbl.Name = "CountLabel"
		countLbl.AnchorPoint = Vector2.new(0.5, 0.5)
		countLbl.Position = UDim2.fromScale(0.45, 0.5)
		countLbl.Size = UDim2.new(0.5, 0, 0.84, 0)
		countLbl.BackgroundTransparency = 1
		countLbl.Font = Enum.Font.FredokaOne
		countLbl.Text = "0/" .. tostring(#zoneData.Entries)
		countLbl.TextColor3 = Color3.new(1, 1, 1)
		countLbl.TextScaled = true
		countLbl.ZIndex = 31
		countLbl.Parent = barRow
		addStroke(countLbl, 3.2, rgb(10, 10, 16), false)

		local countMax = Instance.new("UITextSizeConstraint")
		countMax.MaxTextSize = 24
		countMax.MinTextSize = 14
		countMax.Parent = countLbl

		-- Right side of progress bar: Pickaxe Aura reward button (Zone 1: +0.5%, Zone 2: +1% Cash & Aura)
		local zoneBonusLabel = GobblerIndexConfig.FormatBonusPercent(zoneData.CashBonus * 100)
		local auraBtn = Instance.new("TextButton")
		auraBtn.Name = "PickaxeAuraReward"
		auraBtn.AnchorPoint = Vector2.new(1, 0.5)
		auraBtn.Position = UDim2.new(1, -4, 0.5, 0)
		auraBtn.Size = UDim2.fromOffset(88, 34)
		auraBtn.BackgroundColor3 = rgb(28, 32, 46)
		auraBtn.BorderSizePixel = 0
		auraBtn.AutoButtonColor = false
		auraBtn.Text = ""
		auraBtn.ZIndex = 32
		auraBtn.Parent = barRow
		addCorner(auraBtn, 7)
		local auraStroke = addStroke(auraBtn, 2.2, rgb(52, 58, 76), true)

		local pickIconHost = Instance.new("Frame")
		pickIconHost.Name = "PickaxeHost"
		pickIconHost.AnchorPoint = Vector2.new(0, 0.5)
		pickIconHost.Position = UDim2.new(0, 2, 0.5, 0)
		pickIconHost.Size = UDim2.fromOffset(32, 32)
		pickIconHost.BackgroundTransparency = 1
		pickIconHost.ZIndex = 33
		pickIconHost.Parent = auraBtn
		buildPickaxeBadgeViewport(pickIconHost, zoneData.ZoneIndex)

		local auraStatus = Instance.new("TextLabel")
		auraStatus.Name = "AuraStatus"
		auraStatus.AnchorPoint = Vector2.new(0, 0.5)
		auraStatus.Position = UDim2.new(0, 34, 0.5, 0)
		auraStatus.Size = UDim2.new(1, -38, 0.86, 0)
		auraStatus.BackgroundTransparency = 1
		auraStatus.Font = Enum.Font.FredokaOne
		auraStatus.Text = zoneBonusLabel
		auraStatus.TextColor3 = rgb(198, 206, 224)
		auraStatus.TextScaled = true
		auraStatus.TextXAlignment = Enum.TextXAlignment.Center
		auraStatus.ZIndex = 33
		auraStatus.Parent = auraBtn
		addStroke(auraStatus, 2, rgb(10, 12, 18), false)

		local auraMax = Instance.new("UITextSizeConstraint")
		auraMax.MaxTextSize = 13
		auraMax.MinTextSize = 9
		auraMax.Parent = auraStatus

		auraBtn.MouseButton1Click:Connect(function()
			if completedZoneSet[zoneData.ZoneIndex] then
				UISounds.PlayEquip()
				selectAuraRemote:FireServer(zoneData.ZoneIndex)
			else
				UISounds.PlayError()
			end
		end)

		-- Full-width green "Equip Aura!" button shown over the progress bar once 8/8 is completed
		local equipFullBtn = Instance.new("TextButton")
		equipFullBtn.Name = "EquipAuraButton"
		equipFullBtn.Size = UDim2.fromScale(1, 1)
		equipFullBtn.BackgroundColor3 = Color3.new(1, 1, 1)
		equipFullBtn.BorderSizePixel = 0
		equipFullBtn.AutoButtonColor = false
		equipFullBtn.Font = Enum.Font.FredokaOne
		equipFullBtn.Text = "Equip Aura!"
		equipFullBtn.TextColor3 = Color3.new(1, 1, 1)
		equipFullBtn.TextScaled = true
		equipFullBtn.Visible = false
		equipFullBtn.ZIndex = 34
		equipFullBtn.Parent = barRow
		addCorner(equipFullBtn, 7)
		local equipFullStroke = addStroke(equipFullBtn, 2.6, rgb(12, 62, 24), true)
		local equipFullGrad = addGradient(equipFullBtn, rgb(104, 255, 114), rgb(34, 198, 56), 90)
		addGloss(equipFullBtn, 6, 0.72)

		local equipTextStroke = Instance.new("UIStroke")
		equipTextStroke.Thickness = 3.0
		equipTextStroke.Color = rgb(10, 14, 18)
		equipTextStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		equipTextStroke.Parent = equipFullBtn

		local equipTextMax = Instance.new("UITextSizeConstraint")
		equipTextMax.MaxTextSize = 23
		equipTextMax.MinTextSize = 13
		equipTextMax.Parent = equipFullBtn

		local equipPickHost = Instance.new("Frame")
		equipPickHost.Name = "EquipPickaxeHost"
		equipPickHost.AnchorPoint = Vector2.new(1, 0.5)
		equipPickHost.Position = UDim2.new(1, -8, 0.5, 0)
		equipPickHost.Size = UDim2.fromOffset(34, 34)
		equipPickHost.BackgroundTransparency = 1
		equipPickHost.ZIndex = 35
		equipPickHost.Parent = equipFullBtn
		buildPickaxeBadgeViewport(equipPickHost, zoneData.ZoneIndex)

		equipFullBtn.MouseEnter:Connect(function()
			UISounds.PlayHover()
		end)
		equipFullBtn.MouseButton1Click:Connect(function()
			if completedZoneSet[zoneData.ZoneIndex] then
				UISounds.PlayEquip()
				selectAuraRemote:FireServer(zoneData.ZoneIndex)
			end
		end)

		zoneBarRefs[zoneData.ZoneIndex] = {
			ZoneIndex = zoneData.ZoneIndex,
			Total = #zoneData.Entries,
			Fill = barFill,
			CountLabel = countLbl,
			AuraBtn = auraBtn,
			AuraStroke = auraStroke,
			AuraStatusLabel = auraStatus,
			EquipFullBtn = equipFullBtn,
			EquipFullGrad = equipFullGrad,
			EquipFullStroke = equipFullStroke,
		}
	end

	-- -------------------------------------------------------------------------
	-- Bottom-Left Overall Progress Bar ("Unlocked: X/16" + Blue Book Icon)
	-- -------------------------------------------------------------------------
	local overallRow = Instance.new("Frame")
	overallRow.Name = "OverallProgressRow"
	overallRow.AnchorPoint = Vector2.new(0, 1)
	overallRow.Position = UDim2.fromScale(0, 1)
	overallRow.Size = UDim2.new(1, 0, 0, 44)
	overallRow.BackgroundTransparency = 1
	overallRow.BorderSizePixel = 0
	overallRow.ZIndex = 25
	overallRow.Parent = leftCol

	local overallTrack = Instance.new("Frame")
	overallTrack.Name = "Track"
	overallTrack.Position = UDim2.fromOffset(22, 4)
	overallTrack.Size = UDim2.new(1, -22, 1, -8)
	overallTrack.BackgroundColor3 = rgb(26, 30, 42)
	overallTrack.BorderSizePixel = 0
	overallTrack.ClipsDescendants = true
	overallTrack.ZIndex = 26
	overallTrack.Parent = overallRow
	addCorner(overallTrack, 10)
	addStroke(overallTrack, 3.2, rgb(14, 16, 24), true)

	local overallFill = Instance.new("Frame")
	overallFill.Name = "Fill"
	overallFill.Position = UDim2.fromOffset(0, 0)
	overallFill.Size = UDim2.fromScale(0, 1)
	overallFill.BackgroundColor3 = Color3.new(1, 1, 1)
	overallFill.BorderSizePixel = 0
	overallFill.ZIndex = 27
	overallFill.Parent = overallTrack
	addCorner(overallFill, 8)
	addGradient(overallFill, rgb(116, 224, 255), rgb(44, 154, 246), 90)
	addGloss(overallFill, 6, 0.7)

	local overallLabel = Instance.new("TextLabel")
	overallLabel.Name = "UnlockedLabel"
	overallLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	overallLabel.Position = UDim2.fromScale(0.5, 0.5)
	overallLabel.Size = UDim2.new(0.86, 0, 0.85, 0)
	overallLabel.BackgroundTransparency = 1
	overallLabel.Font = Enum.Font.FredokaOne
	overallLabel.Text = "Unlocked: 0/" .. tostring(totalGobblers)
	overallLabel.TextColor3 = Color3.new(1, 1, 1)
	overallLabel.TextScaled = true
	overallLabel.ZIndex = 29
	overallLabel.Parent = overallTrack
	addStroke(overallLabel, 3.6, rgb(12, 12, 20), false)

	local overallMax = Instance.new("UITextSizeConstraint")
	overallMax.MaxTextSize = 24
	overallMax.MinTextSize = 14
	overallMax.Parent = overallLabel

	local bottomBookHost = Instance.new("Frame")
	bottomBookHost.Name = "BottomBookIcon"
	bottomBookHost.AnchorPoint = Vector2.new(0, 0.5)
	bottomBookHost.Position = UDim2.new(0, -2, 0.5, 0)
	bottomBookHost.Size = UDim2.fromOffset(48, 48)
	bottomBookHost.BackgroundTransparency = 1
	bottomBookHost.ZIndex = 31
	bottomBookHost.Parent = overallRow
	buildBookIcon(bottomBookHost, true)

	-- =========================================================================
	-- RIGHT COLUMN: Large 3D Preview Panel + Rewards & "CLAIM!" Panel
	-- =========================================================================
	local rightCol = Instance.new("Frame")
	rightCol.Name = "RightColumn"
	rightCol.AnchorPoint = Vector2.new(1, 0)
	rightCol.Position = UDim2.fromScale(1, 0)
	rightCol.Size = UDim2.new(0.345, -6, 1, 0)
	rightCol.BackgroundTransparency = 1
	rightCol.BorderSizePixel = 0
	rightCol.ZIndex = 24
	rightCol.Parent = body

	-- Top: Preview Box
	local previewCard = Instance.new("Frame")
	previewCard.Name = "PreviewCard"
	previewCard.Position = UDim2.fromScale(0, 0)
	previewCard.Size = UDim2.new(1, 0, 0.55, -5)
	previewCard.BackgroundColor3 = Color3.new(1, 1, 1)
	previewCard.BorderSizePixel = 0
	previewCard.ClipsDescendants = true
	previewCard.ZIndex = 25
	previewCard.Parent = rightCol
	addCorner(previewCard, 12)
	addStroke(previewCard, 3.2, rgb(16, 18, 26), true)
	local previewGrad = addGradient(previewCard, rgb(134, 140, 152), rgb(82, 88, 102), 90)

	local previewVP = Instance.new("ViewportFrame")
	previewVP.Name = "PreviewViewport"
	previewVP.AnchorPoint = Vector2.new(0.5, 0)
	previewVP.Position = UDim2.fromScale(0.5, 0.03)
	previewVP.Size = UDim2.fromScale(0.92, 0.62)
	previewVP.BackgroundTransparency = 1
	previewVP.BorderSizePixel = 0
	previewVP.Active = false
	previewVP.ZIndex = 27
	previewVP.Parent = previewCard

	local previewName = Instance.new("TextLabel")
	previewName.Name = "PreviewName"
	previewName.AnchorPoint = Vector2.new(0.5, 0)
	previewName.Position = UDim2.fromScale(0.5, 0.64)
	previewName.Size = UDim2.new(0.92, 0, 0.13, 0)
	previewName.BackgroundTransparency = 1
	previewName.Font = Enum.Font.FredokaOne
	previewName.Text = "???"
	previewName.TextColor3 = Color3.new(1, 1, 1)
	previewName.TextScaled = true
	previewName.ZIndex = 28
	previewName.Parent = previewCard
	addStroke(previewName, 3.4, rgb(12, 12, 18), false)

	local previewRarity = Instance.new("TextLabel")
	previewRarity.Name = "PreviewRarity"
	previewRarity.AnchorPoint = Vector2.new(0.5, 0)
	previewRarity.Position = UDim2.fromScale(0.5, 0.77)
	previewRarity.Size = UDim2.new(0.88, 0, 0.11, 0)
	previewRarity.BackgroundTransparency = 1
	previewRarity.Font = Enum.Font.FredokaOne
	previewRarity.Text = "Common"
	previewRarity.TextColor3 = rgb(210, 216, 228)
	previewRarity.TextScaled = true
	previewRarity.ZIndex = 28
	previewRarity.Parent = previewCard
	addStroke(previewRarity, 3, rgb(12, 12, 18), false)

	local previewSub = Instance.new("TextLabel")
	previewSub.Name = "PreviewSub"
	previewSub.AnchorPoint = Vector2.new(0.5, 0)
	previewSub.Position = UDim2.fromScale(0.5, 0.88)
	previewSub.Size = UDim2.new(0.88, 0, 0.1, 0)
	previewSub.BackgroundTransparency = 1
	previewSub.Font = Enum.Font.FredokaOne
	previewSub.Text = "???"
	previewSub.TextColor3 = rgb(104, 255, 118)
	previewSub.TextScaled = true
	previewSub.ZIndex = 28
	previewSub.Parent = previewCard
	addStroke(previewSub, 2.6, rgb(12, 12, 18), false)

	-- Bottom: Rewards Box + CLAIM! Button
	local rewardsCard = Instance.new("Frame")
	rewardsCard.Name = "RewardsCard"
	rewardsCard.AnchorPoint = Vector2.new(0, 1)
	rewardsCard.Position = UDim2.fromScale(0, 1)
	rewardsCard.Size = UDim2.new(1, 0, 0.45, -5)
	rewardsCard.BackgroundColor3 = rgb(24, 34, 32)
	rewardsCard.BorderSizePixel = 0
	rewardsCard.ClipsDescendants = true
	rewardsCard.ZIndex = 25
	rewardsCard.Parent = rightCol
	addCorner(rewardsCard, 12)
	addStroke(rewardsCard, 3.2, rgb(42, 178, 74), true)

	local rewardsHeader = Instance.new("TextLabel")
	rewardsHeader.Name = "RewardsHeader"
	rewardsHeader.Position = UDim2.new(0, 10, 0, 6)
	rewardsHeader.Size = UDim2.new(1, -20, 0, 20)
	rewardsHeader.BackgroundTransparency = 1
	rewardsHeader.Font = Enum.Font.FredokaOne
	rewardsHeader.Text = "Rewards:"
	rewardsHeader.TextColor3 = Color3.new(1, 1, 1)
	rewardsHeader.TextSize = 18
	rewardsHeader.TextXAlignment = Enum.TextXAlignment.Left
	rewardsHeader.ZIndex = 27
	rewardsHeader.Parent = rewardsCard
	addStroke(rewardsHeader, 2.4, rgb(10, 12, 16), false)

	local rewardTilesRow = Instance.new("Frame")
	rewardTilesRow.Name = "RewardTiles"
	rewardTilesRow.Position = UDim2.new(0, 8, 0, 26)
	rewardTilesRow.Size = UDim2.new(1, -16, 1, -88)
	rewardTilesRow.BackgroundTransparency = 1
	rewardTilesRow.ClipsDescendants = true
	rewardTilesRow.ZIndex = 27
	rewardTilesRow.Parent = rewardsCard

	local function makeRewardTile(name: string, posXScale: number, emoji: string, valueColor: Color3): TextLabel
		local tile = Instance.new("Frame")
		tile.Name = name
		tile.Position = UDim2.new(posXScale, if posXScale > 0 then 4 else 0, 0, 0)
		tile.Size = UDim2.new(0.5, -4, 1, 0)
		tile.BackgroundColor3 = rgb(34, 40, 54)
		tile.BorderSizePixel = 0
		tile.ClipsDescendants = true
		tile.ZIndex = 28
		tile.Parent = rewardTilesRow
		addCorner(tile, 8)
		addStroke(tile, 2.4, rgb(14, 16, 24), true)

		local tilePad = Instance.new("UIPadding")
		tilePad.PaddingTop = UDim.new(0, 3)
		tilePad.PaddingBottom = UDim.new(0, 3)
		tilePad.PaddingLeft = UDim.new(0, 4)
		tilePad.PaddingRight = UDim.new(0, 4)
		tilePad.Parent = tile

		local icon = Instance.new("TextLabel")
		icon.Name = "Icon"
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.fromScale(0.5, 0.02)
		icon.Size = UDim2.fromScale(0.84, 0.40)
		icon.BackgroundTransparency = 1
		icon.Font = Enum.Font.FredokaOne
		icon.Text = emoji
		icon.TextScaled = true
		icon.ZIndex = 29
		icon.Parent = tile

		local valLbl = Instance.new("TextLabel")
		valLbl.Name = "Value"
		valLbl.AnchorPoint = Vector2.new(0.5, 1)
		valLbl.Position = UDim2.fromScale(0.5, 1.0)
		valLbl.Size = UDim2.fromScale(1, 0.58)
		valLbl.BackgroundTransparency = 1
		valLbl.Font = Enum.Font.FredokaOne
		valLbl.Text = "+$5"
		valLbl.TextColor3 = valueColor
		valLbl.TextScaled = true
		valLbl.TextWrapped = false
		valLbl.TextXAlignment = Enum.TextXAlignment.Center
		valLbl.TextYAlignment = Enum.TextYAlignment.Center
		valLbl.ClipsDescendants = true
		valLbl.ZIndex = 29
		valLbl.Parent = tile
		addStroke(valLbl, 3.0, rgb(10, 12, 18), false)

		local vMax = Instance.new("UITextSizeConstraint")
		vMax.MaxTextSize = 44
		vMax.MinTextSize = 12
		vMax.Parent = valLbl

		return valLbl
	end

	local cashRewardLabel = makeRewardTile("CashTile", 0, "💵", rgb(82, 255, 108))
	local strengthRewardLabel = makeRewardTile("StrengthTile", 0.5, "💪", rgb(255, 112, 244))

	-- Big Candy "CLAIM!" Button
	local claimBtnHolder = Instance.new("Frame")
	claimBtnHolder.Name = "ClaimButtonHolder"
	claimBtnHolder.AnchorPoint = Vector2.new(0.5, 1)
	claimBtnHolder.Position = UDim2.new(0.5, 0, 1, -8)
	claimBtnHolder.Size = UDim2.new(1, -20, 0, 44)
	claimBtnHolder.BackgroundTransparency = 1
	claimBtnHolder.ZIndex = 28
	claimBtnHolder.Parent = rewardsCard

	local claimScale = Instance.new("UIScale")
	claimScale.Scale = 1
	claimScale.Parent = claimBtnHolder

	local claimBevel = Instance.new("Frame")
	claimBevel.Name = "Bevel"
	claimBevel.Position = UDim2.fromOffset(0, 4)
	claimBevel.Size = UDim2.new(1, 0, 1, -4)
	claimBevel.BackgroundColor3 = rgb(58, 64, 78)
	claimBevel.BorderSizePixel = 0
	claimBevel.ZIndex = 28
	claimBevel.Parent = claimBtnHolder
	addCorner(claimBevel, 10)
	addStroke(claimBevel, 3, rgb(14, 16, 22), true)

	local claimBtn = Instance.new("TextButton")
	claimBtn.Name = "ClaimButton"
	claimBtn.Position = UDim2.fromOffset(0, 0)
	claimBtn.Size = UDim2.new(1, 0, 1, -4)
	claimBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	claimBtn.BorderSizePixel = 0
	claimBtn.AutoButtonColor = false
	claimBtn.Font = Enum.Font.FredokaOne
	claimBtn.Text = "LOCKED"
	claimBtn.TextColor3 = Color3.new(1, 1, 1)
	claimBtn.TextScaled = true
	claimBtn.ZIndex = 29
	claimBtn.Parent = claimBtnHolder
	addCorner(claimBtn, 10)
	addStroke(claimBtn, 3, rgb(14, 16, 22), true)
	local claimGrad = addGradient(claimBtn, rgb(124, 132, 148), rgb(84, 90, 104), 90)
	addGloss(claimBtn, 7, 0.74)

	local claimTextStroke = Instance.new("UIStroke")
	claimTextStroke.Thickness = 3.2
	claimTextStroke.Color = rgb(12, 12, 18)
	claimTextStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	claimTextStroke.Parent = claimBtn

	local claimTextMax = Instance.new("UITextSizeConstraint")
	claimTextMax.MaxTextSize = 28
	claimTextMax.MinTextSize = 14
	claimTextMax.Parent = claimBtn

	claimBtn.MouseEnter:Connect(function()
		if unlockedSet[selectedKey] and not claimedSet[selectedKey] then
			UISounds.PlayHover()
			TweenService:Create(claimScale, TweenInfo.new(0.1), { Scale = 1.04 }):Play()
		end
	end)
	claimBtn.MouseLeave:Connect(function()
		TweenService:Create(claimScale, TweenInfo.new(0.1), { Scale = 1.0 }):Play()
		claimBtn.Position = UDim2.fromOffset(0, 0)
	end)
	claimBtn.MouseButton1Down:Connect(function()
		if unlockedSet[selectedKey] and not claimedSet[selectedKey] then
			claimBtn.Position = UDim2.fromOffset(0, 3)
		end
	end)
	claimBtn.MouseButton1Up:Connect(function()
		claimBtn.Position = UDim2.fromOffset(0, 0)
	end)
	claimBtn.MouseButton1Click:Connect(function()
		if selectedKey == "" then
			return
		end
		if unlockedSet[selectedKey] and not claimedSet[selectedKey] then
			UISounds.PlayClick()
			claimRemote:FireServer(selectedKey)
		else
			UISounds.PlayError()
		end
	end)

	-- =========================================================================
	-- 3) CANDY CONFETTI BURST + FLOATING "+$X" / "+Y Strength" FX
	-- =========================================================================
	local CONFETTI_COLORS = {
		rgb(255, 92, 148),
		rgb(82, 255, 118),
		rgb(76, 214, 255),
		rgb(255, 224, 68),
		rgb(206, 98, 255),
		rgb(255, 152, 64),
	}

	local function playClaimCelebration(cashAmount: number, strengthAmount: number)
		UISounds.PlayBuy()

		-- Origin near the CLAIM! button inside modal coordinates
		local originX = 0.82
		local originY = 0.84

		-- Burst 20 colorful candy confetti & star particles
		for i = 1, 20 do
			local isStar = (i % 3 == 0)
			local piece: GuiObject
			if isStar then
				local star = Instance.new("TextLabel")
				star.BackgroundTransparency = 1
				star.Font = Enum.Font.FredokaOne
				star.Text = "★"
				star.TextColor3 = CONFETTI_COLORS[((i - 1) % #CONFETTI_COLORS) + 1]
				star.TextSize = math.random(14, 22)
				star.Size = UDim2.fromOffset(22, 22)
				piece = star
			else
				local chip = Instance.new("Frame")
				chip.BackgroundColor3 = CONFETTI_COLORS[((i - 1) % #CONFETTI_COLORS) + 1]
				chip.BorderSizePixel = 0
				chip.Size = UDim2.fromOffset(math.random(7, 12), math.random(7, 12))
				addCorner(chip, 3)
				piece = chip
			end

			piece.Name = "Confetti_" .. tostring(i)
			piece.AnchorPoint = Vector2.new(0.5, 0.5)
			piece.Position = UDim2.fromScale(originX, originY)
			piece.Rotation = math.random(0, 360)
			piece.ZIndex = 62
			piece.Parent = fxLayer

			local angle = math.rad(math.random(0, 359))
			local spreadX = math.cos(angle) * (0.06 + math.random() * 0.14)
			local spreadY = math.sin(angle) * (0.06 + math.random() * 0.12) - 0.1
			local targetPos = UDim2.fromScale(originX + spreadX, originY + spreadY + 0.08)
			local duration = 0.55 + math.random() * 0.35

			local goal: { [string]: any } = {
				Position = targetPos,
				Rotation = piece.Rotation + math.random(-220, 220),
			}
			if piece:IsA("TextLabel") then
				goal.TextTransparency = 1
			else
				goal.BackgroundTransparency = 1
			end

			local tw = TweenService:Create(piece, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
			tw:Play()
			tw.Completed:Once(function()
				if piece.Parent then
					piece:Destroy()
				end
			end)
		end

		-- Floating "+$X" & "+Y Strength" text popups
		local function spawnFloatingReward(text: string, color: Color3, xOffset: number, delaySec: number)
			task.delay(delaySec, function()
				local lbl = Instance.new("TextLabel")
				lbl.Name = "FloatingReward"
				lbl.AnchorPoint = Vector2.new(0.5, 0.5)
				lbl.Position = UDim2.fromScale(originX + xOffset, originY - 0.04)
				lbl.Size = UDim2.fromOffset(180, 34)
				lbl.BackgroundTransparency = 1
				lbl.Font = Enum.Font.FredokaOne
				lbl.Text = text
				lbl.TextColor3 = color
				lbl.TextSize = 24
				lbl.ZIndex = 65
				lbl.Parent = fxLayer
				local st = addStroke(lbl, 3, rgb(12, 12, 18), false)

				local tw = TweenService:Create(
					lbl,
					TweenInfo.new(1.0, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
					{
						Position = UDim2.fromScale(originX + xOffset, originY - 0.22),
						TextTransparency = 1,
					}
				)
				TweenService:Create(st, TweenInfo.new(1.0, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
					Transparency = 1,
				}):Play()
				tw:Play()
				tw.Completed:Once(function()
					if lbl.Parent then
						lbl:Destroy()
					end
				end)
			end)
		end

		spawnFloatingReward("+$" .. GooberConfig.FormatNumber(cashAmount), rgb(82, 255, 118), -0.04, 0)
		spawnFloatingReward("+" .. GooberConfig.FormatNumber(strengthAmount) .. " Strength", rgb(255, 112, 244), 0.04, 0.12)
	end

	-- =========================================================================
	-- 4) UI REFRESH LOGIC
	-- =========================================================================
	local function refreshPreviewPanel()
		local entry = GobblerIndexConfig.GetEntry(selectedKey)
		if not entry then
			return
		end

		local isUnlocked = unlockedSet[entry.Key] == true
		local isClaimed = claimedSet[entry.Key] == true
		local rarityColor = MeteorConfig.GetRarityColor(entry.Rarity)

		-- Subtle rarity tint on preview box
		if isUnlocked then
			local topCol, botCol = getRarityCardColors(entry.Rarity)
			if entry.Rarity == "Eternal" then
				previewGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(72, 255, 222)),
					ColorSequenceKeypoint.new(0.5, rgb(246, 252, 255)),
					ColorSequenceKeypoint.new(1, rgb(138, 36, 224)),
				})
			elseif entry.Rarity == "Secret" then
				previewGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(255, 255, 255)),
					ColorSequenceKeypoint.new(1, rgb(206, 218, 236)),
				})
			else
				previewGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, topCol:Lerp(rgb(56, 62, 80), 0.42)),
					ColorSequenceKeypoint.new(1, botCol:Lerp(rgb(28, 32, 46), 0.55)),
				})
			end
		else
			previewGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(134, 140, 152)),
				ColorSequenceKeypoint.new(1, rgb(82, 88, 102)),
			})
		end

		previewModel, previewCenterOffset = populateGobblerViewport(previewVP, entry, isUnlocked)
		previewSpinAngle = math.rad(20)

		previewName.Text = if isUnlocked then entry.DisplayName else "???"
		previewRarity.Text = entry.Rarity
		previewRarity.TextColor3 = rarityColor

		local zoneInfo = GobblerIndexConfig.GetZone(entry.ZoneIndex)
		if isUnlocked and zoneInfo then
			local typicalCps =
				GooberConfig.CalculateCashPerSec(entry.ZoneIndex, entry.Rarity, ZoneConfig.NORMAL_SIZE, entry.Key)
			previewSub.Text = zoneInfo.Name .. " • ~" .. GooberConfig.FormatCashPerSec(typicalCps)
		else
			previewSub.Text = "???"
		end
		previewSub.TextColor3 = if isUnlocked then rgb(118, 244, 156) else rgb(104, 255, 118)

		cashRewardLabel.Text = "+$" .. GooberConfig.FormatNumber(entry.Reward.Cash)
		strengthRewardLabel.Text = "+" .. GooberConfig.FormatNumber(entry.Reward.Strength)

		if not isUnlocked then
			claimBtn.Text = "LOCKED"
			claimBtn.TextColor3 = rgb(206, 212, 224)
			claimBevel.BackgroundColor3 = rgb(52, 56, 68)
			claimGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(118, 124, 140)),
				ColorSequenceKeypoint.new(1, rgb(78, 84, 98)),
			})
		elseif isClaimed then
			claimBtn.Text = "CLAIMED!"
			claimBtn.TextColor3 = rgb(214, 255, 224)
			claimBevel.BackgroundColor3 = rgb(24, 96, 48)
			claimGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(66, 178, 96)),
				ColorSequenceKeypoint.new(1, rgb(42, 132, 68)),
			})
		else
			claimBtn.Text = "CLAIM!"
			claimBtn.TextColor3 = Color3.new(1, 1, 1)
			claimBevel.BackgroundColor3 = rgb(22, 138, 44)
			claimGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(104, 255, 114)),
				ColorSequenceKeypoint.new(1, rgb(34, 204, 62)),
			})
		end
	end

	selectGobbler = function(key: string)
		if selectedKey == key and previewModel ~= nil then
			return
		end
		selectedKey = key
		for k, ref in cardRefsByKey do
			local isCosmic = ref.Entry.Rarity == "Cosmic"
			local isSecret = ref.Entry.Rarity == "Secret"
			local isEternal = ref.Entry.Rarity == "Eternal"
			if k == selectedKey then
				ref.Stroke.Color = if isEternal or isSecret then rgb(255, 224, 88) else Color3.new(1, 1, 1)
				ref.Stroke.Thickness = 4.4
			elseif isEternal then
				ref.Stroke.Color = Color3.new(1, 1, 1)
				ref.Stroke.Thickness = 4.0
			elseif isSecret then
				ref.Stroke.Color = rgb(10, 12, 18)
				ref.Stroke.Thickness = 3.8
			elseif isCosmic then
				ref.Stroke.Color = Color3.new(1, 1, 1)
				ref.Stroke.Thickness = 3.4
			else
				ref.Stroke.Color = rgb(14, 16, 24)
				ref.Stroke.Thickness = 2.8
			end
		end
		refreshPreviewPanel()
	end

	local function refreshAllCardsAndBars()
		local totalUnlocked = 0
		local unclaimedCount = 0

		for _, zoneData in zones do
			local zoneUnlocked = 0
			for _, entry in zoneData.Entries do
				local isUnlocked = unlockedSet[entry.Key] == true
				local isClaimed = claimedSet[entry.Key] == true

				if isUnlocked then
					totalUnlocked += 1
					zoneUnlocked += 1
					if not isClaimed then
						unclaimedCount += 1
					end
				end

				local ref = cardRefsByKey[entry.Key]
				if ref then
					ref.NameLabel.Text = if isUnlocked then entry.DisplayName else "???"

					if ref.LastUnlocked ~= isUnlocked then
						ref.LastUnlocked = isUnlocked
						populateGobblerViewport(ref.Viewport, entry, isUnlocked)
					end

					if isUnlocked and not isClaimed then
						ref.StatusBadge.Visible = true
						ref.StatusBadge.Text = "!"
						ref.StatusBadge.BackgroundColor3 = rgb(255, 196, 36)
					elseif isUnlocked and isClaimed then
						ref.StatusBadge.Visible = true
						ref.StatusBadge.Text = "✓"
						ref.StatusBadge.BackgroundColor3 = rgb(44, 212, 78)
					else
						ref.StatusBadge.Visible = false
					end
				end
			end

			-- Update per-zone progress bar & pickaxe aura button
			local barRef = zoneBarRefs[zoneData.ZoneIndex]
			if barRef then
				local ratio = if barRef.Total > 0 then math.clamp(zoneUnlocked / barRef.Total, 0, 1) else 0
				barRef.CountLabel.Text = string.format("%d/%d", zoneUnlocked, barRef.Total)
				TweenService:Create(
					barRef.Fill,
					TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Size = UDim2.fromScale(ratio, 1) }
				):Play()

				local isZoneDone = completedZoneSet[zoneData.ZoneIndex] == true
				local isEquippedAura = isZoneDone and (activeAuraZone == zoneData.ZoneIndex)

				barRef.EquipFullBtn.Visible = isZoneDone
				barRef.AuraBtn.Visible = not isZoneDone
				barRef.CountLabel.Visible = not isZoneDone

				if isEquippedAura then
					barRef.EquipFullBtn.Text = "Equipped Aura ✓"
					barRef.EquipFullStroke.Color = rgb(14, 72, 68)
					barRef.EquipFullGrad.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, rgb(66, 232, 164)),
						ColorSequenceKeypoint.new(1, rgb(24, 158, 108)),
					})
				elseif isZoneDone then
					barRef.EquipFullBtn.Text = "Equip Aura!"
					barRef.EquipFullStroke.Color = rgb(14, 78, 28)
					barRef.EquipFullGrad.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, rgb(104, 255, 114)),
						ColorSequenceKeypoint.new(1, rgb(34, 198, 56)),
					})
				else
					barRef.AuraBtn.BackgroundColor3 = rgb(28, 32, 46)
					barRef.AuraStroke.Color = rgb(52, 58, 76)
					barRef.AuraStatusLabel.Text = GobblerIndexConfig.FormatBonusPercent(zoneData.CashBonus * 100)
					barRef.AuraStatusLabel.TextColor3 = rgb(198, 206, 224)
				end
			end
		end

		-- Overall progress bar
		local overallRatio = if totalGobblers > 0 then math.clamp(totalUnlocked / totalGobblers, 0, 1) else 0
		overallLabel.Text = string.format("Unlocked: %d/%d", totalUnlocked, totalGobblers)
		TweenService:Create(
			overallFill,
			TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(overallRatio, 1) }
		):Play()

		-- Cash bonus pill in header
		if cashBonusPercent > 0 then
			bonusPill.Text = "💰 " .. GobblerIndexConfig.FormatBonusPercent(cashBonusPercent) .. " Cash"
			bonusPill.Visible = true
		else
			bonusPill.Visible = false
		end

		-- Unclaimed notification badge on left HUD button
		if unclaimedCount > 0 then
			unclaimedBadge.Text = tostring(unclaimedCount)
			unclaimedBadge.Visible = true
		else
			unclaimedBadge.Visible = false
		end

		refreshPreviewPanel()
	end

	-- =========================================================================
	-- 5) OPEN / CLOSE ANIMATIONS + MOBILE SCALE & GAMEPAD NAVIGATION
	-- =========================================================================
	local function getIndexTargetScale(): number
		return PlatformUI.GetModalScale(900, 560, 0.85)
	end

	local modalHandle: { OnOpened: () -> (), OnClosed: () -> () }

	local function setOpen(open: boolean)
		if isOpen == open then
			return
		end
		isOpen = open

		if open then
			UISounds.PlayOpen()
			local targetScale = getIndexTargetScale()
			backdrop.Visible = true
			backdrop.BackgroundTransparency = 1
			modal.Visible = true
			modalScale.Scale = targetScale * 0.82

			TweenService:Create(backdrop, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundTransparency = 0.42,
			}):Play()
			TweenService:Create(modalScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = targetScale,
			}):Play()

			if selectedKey ~= "" then
				selectGobbler(selectedKey)
			end
			modalHandle.OnOpened()
		else
			UISounds.PlayClose()
			modalHandle.OnClosed()
			local targetScale = getIndexTargetScale()
			TweenService:Create(backdrop, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				BackgroundTransparency = 1,
			}):Play()
			local closeTween = TweenService:Create(
				modalScale,
				TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Scale = targetScale * 0.84 }
			)
			closeTween:Play()
			closeTween.Completed:Once(function()
				if not isOpen then
					modal.Visible = false
					backdrop.Visible = false
				end
			end)
		end
	end

	modalHandle = PlatformUI.RegisterModal({
		Name = "GobblerIndex",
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
			modalScale.Scale = getIndexTargetScale()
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

	-- Smooth slow rotation of the selected Gobbler + Cosmic shimmer border rotation while modal is open
	local cosmicShimmerRot = 0
	RunService.RenderStepped:Connect(function(dt: number)
		if not isOpen then
			return
		end
		if #cosmicShimmerGradients > 0 then
			cosmicShimmerRot = (cosmicShimmerRot + dt * 110) % 360
			for _, grad in cosmicShimmerGradients do
				if grad.Parent then
					grad.Rotation = cosmicShimmerRot
				end
			end
		end
		if not previewModel or not previewModel.Parent then
			return
		end
		previewSpinAngle += dt * 0.85
		previewModel:PivotTo(CFrame.Angles(math.rad(-6), previewSpinAngle, 0) * CFrame.new(-previewCenterOffset))
	end)

	-- =========================================================================
	-- 6) SERVER SYNC & CLAIM RESULT LISTENERS
	-- =========================================================================
	syncRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end

		table.clear(unlockedSet)
		if type(payload.Unlocked) == "table" then
			for _, key in payload.Unlocked do
				if type(key) == "string" then
					unlockedSet[key] = true
				end
			end
		end

		table.clear(claimedSet)
		if type(payload.Claimed) == "table" then
			for _, key in payload.Claimed do
				if type(key) == "string" then
					claimedSet[key] = true
				end
			end
		end

		table.clear(completedZoneSet)
		if type(payload.CompletedZones) == "table" then
			for _, zIdx in payload.CompletedZones do
				if type(zIdx) == "number" then
					completedZoneSet[zIdx] = true
				end
			end
		end

		activeAuraZone = if type(payload.ActiveAuraZone) == "number" then payload.ActiveAuraZone else 0
		cashBonusPercent = if type(payload.CashBonusPercent) == "number" then payload.CashBonusPercent else 0

		refreshAllCardsAndBars()
	end)

	claimResultRemote.OnClientEvent:Connect(function(result: any)
		if type(result) ~= "table" then
			return
		end
		if result.Success == true then
			local cash = if type(result.Cash) == "number" then result.Cash else 0
			local strength = if type(result.Strength) == "number" then result.Strength else 0
			playClaimCelebration(cash, strength)
		else
			UISounds.PlayError()
		end
	end)

	-- Initial populate & request sync from server
	refreshAllCardsAndBars()
	if selectedKey ~= "" then
		selectGobbler(selectedKey)
	end
	requestRemote:FireServer()
end

return GobblerIndex
