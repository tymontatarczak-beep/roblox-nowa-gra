--!strict
-- 5-level Training Treadmill configuration and procedural candy-style 3D model builder.
-- Designed as the clean, grounded starter tiers (1..5 of 15 planned levels):
-- SmoothPlastic bodies, subtle Neon only on small screens/stripes, zero external asset IDs.

export type TreadmillLevel = {
	Level: number,
	Name: string,
	BaseGain: number,
	Price: number,
	RobuxPrice: number,
	AccentColor: Color3,
	SparkColor: Color3,
	LabelColor: Color3,
}

local M = Enum.Material

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local LEVELS: { TreadmillLevel } = {
	{
		Level = 1,
		Name = "Wooden Treadmill",
		BaseGain = 1,
		Price = 0,
		RobuxPrice = 0,
		AccentColor = rgb(196, 138, 82),
		SparkColor = rgb(242, 200, 128),
		LabelColor = rgb(255, 255, 255),
	},
	{
		Level = 2,
		Name = "Steel Treadmill",
		BaseGain = 2,
		Price = 1000,
		RobuxPrice = 29,
		AccentColor = rgb(164, 182, 204),
		SparkColor = rgb(188, 220, 255),
		LabelColor = rgb(232, 244, 255),
	},
	{
		Level = 3,
		Name = "Bronze Treadmill",
		BaseGain = 4,
		Price = 12000,
		RobuxPrice = 79,
		AccentColor = rgb(208, 136, 76),
		SparkColor = rgb(104, 242, 136),
		LabelColor = rgb(146, 255, 168),
	},
	{
		Level = 4,
		Name = "Sport Treadmill",
		BaseGain = 8,
		Price = 90000,
		RobuxPrice = 199,
		AccentColor = rgb(62, 174, 255),
		SparkColor = rgb(92, 218, 255),
		LabelColor = rgb(118, 224, 255),
	},
	{
		Level = 5,
		Name = "Golden Treadmill",
		BaseGain = 16,
		Price = 500000,
		RobuxPrice = 399,
		AccentColor = rgb(255, 206, 56),
		SparkColor = rgb(255, 224, 88),
		LabelColor = rgb(255, 226, 84),
	},
}

local MAX_LEVEL = #LEVELS

local SUFFIXES = { "", "K", "M", "B", "T", "Qa" }

local TrainingConfig = {}
TrainingConfig.MAX_LEVEL = MAX_LEVEL
TrainingConfig.Levels = LEVELS

-- Allow direct numeric indexing TrainingConfig[1] .. TrainingConfig[5]
for i, cfg in LEVELS do
	(TrainingConfig :: any)[i] = cfg
end

function TrainingConfig.Get(level: number?): TreadmillLevel
	local idx = if type(level) == "number" then math.clamp(math.floor(level), 1, MAX_LEVEL) else 1
	return LEVELS[idx]
end

function TrainingConfig.GetNext(level: number?): TreadmillLevel?
	local idx = if type(level) == "number" then math.floor(level) else 1
	if idx < 1 then
		idx = 1
	end
	if idx >= MAX_LEVEL then
		return nil
	end
	return LEVELS[idx + 1]
end

function TrainingConfig.FormatCash(amount: number): string
	local absN = math.abs(amount)
	if absN < 1000 then
		return "$" .. tostring(math.floor(amount + 0.5))
	end
	local tier = math.min(math.floor(math.log10(absN) / 3), #SUFFIXES - 1)
	local scaled = amount / (10 ^ (tier * 3))
	local text = string.format("%.1f", scaled):gsub("%.0$", "")
	return "$" .. text .. SUFFIXES[tier + 1]
end

-- 3D Builder Helpers -----------------------------------------------------------

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.Anchored = true
	p.CanCollide = if canCollide == nil then true else canCollide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeDecor(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = makePart(parent, name, size, cf, color, material, false)
	p.CanQuery = false
	p.CanTouch = false
	return p
end

local function addTreadSlats(
	parent: Instance,
	originCf: CFrame,
	beltWidth: number,
	beltLength: number,
	beltTopY: number,
	beltCenterZ: number,
	slatColor: Color3,
	count: number
)
	local usableLen = beltLength - 0.8
	for i = 0, count - 1 do
		local t = if count > 1 then (i / (count - 1)) - 0.5 else 0
		local z = beltCenterZ + t * usableLen
		makeDecor(
			parent,
			"BeltSlat_" .. tostring(i + 1),
			Vector3.new(beltWidth - 0.25, 0.04, 0.16),
			originCf * CFrame.new(0, beltTopY + 0.02, z),
			slatColor,
			M.SmoothPlastic
		)
	end
end

local function addImpactSparks(target: BasePart, sparkColor: Color3)
	local impact = Instance.new("Attachment")
	impact.Name = "ImpactPoint"
	impact.Position = Vector3.new(0, 0.4, 0.2)
	impact.Parent = target

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "TrainingSparks"
	sparks.Enabled = false
	sparks.Rate = 28
	sparks.Lifetime = NumberRange.new(0.28, 0.55)
	sparks.Speed = NumberRange.new(8, 16)
	sparks.SpreadAngle = Vector2.new(75, 75)
	sparks.Drag = 2.5
	sparks.Acceleration = Vector3.new(0, -20, 0)
	sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, sparkColor),
		ColorSequenceKeypoint.new(0.6, rgb(255, 255, 255)),
		ColorSequenceKeypoint.new(1, sparkColor),
	})
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42),
		NumberSequenceKeypoint.new(0.6, 0.22),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.LightEmission = 0.8
	sparks.Parent = impact
end

local function addStrengthBillboard(model: Model, originCf: CFrame, heightY: number, cfg: TreadmillLevel)
	local anchor = makeDecor(
		model,
		"LabelAnchor",
		Vector3.new(0.4, 0.4, 0.4),
		originCf * CFrame.new(0, heightY, -0.4),
		rgb(255, 255, 255),
		M.SmoothPlastic
	)
	anchor.Transparency = 1

	local board = Instance.new("BillboardGui")
	board.Name = "TrainingLabel"
	board.Adornee = anchor
	board.Size = UDim2.fromScale(7.2, 2.0)
	board.StudsOffsetWorldSpace = Vector3.new(0, 0.8, 0)
	board.AlwaysOnTop = false
	board.LightInfluence = 0
	board.MaxDistance = 130
	board.ResetOnSpawn = false
	board.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Name = "StrengthText"
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = string.format("+%d Strength", cfg.BaseGain)
	lbl.TextScaled = true
	lbl.TextColor3 = cfg.LabelColor
	lbl.Parent = board

	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(12, 14, 22)
	stroke.Thickness = 4.5
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = lbl
end

local function addTrainPrompt(belt: BasePart, cfg: TreadmillLevel)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TrainPrompt"
	prompt.ActionText = "Train"
	prompt.ObjectText = cfg.Name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = belt
end

-- Level 1: Simple small wooden treadmill with dark-grey belt and low wooden handrails
local function buildLevel1(model: Model, o: CFrame): (BasePart, BasePart, number)
	local woodMain = rgb(176, 118, 68)
	local woodDark = rgb(134, 84, 46)
	local beltColor = rgb(52, 56, 64)
	local slatColor = rgb(72, 76, 86)

	-- Feet & wooden deck frame
	makePart(model, "FootRearL", Vector3.new(0.7, 0.35, 0.9), o * CFrame.new(-1.85, 0.175, 2.6), woodDark)
	makePart(model, "FootRearR", Vector3.new(0.7, 0.35, 0.9), o * CFrame.new(1.85, 0.175, 2.6), woodDark)
	makePart(model, "FootFrontL", Vector3.new(0.7, 0.35, 0.9), o * CFrame.new(-1.85, 0.175, -2.5), woodDark)
	makePart(model, "FootFrontR", Vector3.new(0.7, 0.35, 0.9), o * CFrame.new(1.85, 0.175, -2.5), woodDark)

	makePart(model, "DeckFrame", Vector3.new(4.4, 0.55, 6.8), o * CFrame.new(0, 0.48, 0.1), woodMain)
	makePart(model, "SideTrimL", Vector3.new(0.45, 0.65, 6.9), o * CFrame.new(-2.1, 0.54, 0.1), woodDark)
	makePart(model, "SideTrimR", Vector3.new(0.45, 0.65, 6.9), o * CFrame.new(2.1, 0.54, 0.1), woodDark)

	-- Running belt
	local belt = makePart(model, "Belt", Vector3.new(3.5, 0.16, 6.1), o * CFrame.new(0, 0.80, 0.25), beltColor)
	addTreadSlats(model, o, 3.5, 6.1, 0.88, 0.25, slatColor, 7)

	-- Low wooden front posts & simple crossbar
	makePart(model, "FrontPostL", Vector3.new(0.45, 2.4, 0.45), o * CFrame.new(-1.95, 1.85, -2.85), woodMain)
	makePart(model, "FrontPostR", Vector3.new(0.45, 2.4, 0.45), o * CFrame.new(1.95, 1.85, -2.85), woodMain)
	local console = makePart(model, "Console", Vector3.new(4.35, 0.55, 0.55), o * CFrame.new(0, 3.05, -2.85), woodDark)

	-- Low wooden side handrails
	for _, sx in { -1, 1 } do
		makePart(model, "RailRearPost", Vector3.new(0.36, 1.7, 0.36), o * CFrame.new(sx * 1.95, 1.55, 0.5), woodDark)
		makePart(model, "Handrail", Vector3.new(0.36, 0.32, 3.6), o * CFrame.new(sx * 1.95, 2.48, -1.15) * CFrame.Angles(math.rad(-10), 0, 0), woodMain)
	end

	return belt, console, 4.9
end

-- Level 2: Grey steel treadmill with metal handrails and a simple small front panel
local function buildLevel2(model: Model, o: CFrame): (BasePart, BasePart, number)
	local steelMain = rgb(146, 156, 170)
	local steelDark = rgb(78, 86, 98)
	local steelLight = rgb(184, 194, 208)
	local beltColor = rgb(44, 48, 56)
	local slatColor = rgb(64, 70, 82)
	local screenColor = rgb(148, 224, 245)

	-- Base frame & feet
	makePart(model, "BasePlinth", Vector3.new(4.9, 0.35, 7.2), o * CFrame.new(0, 0.175, 0.1), steelDark)
	makePart(model, "DeckFrame", Vector3.new(4.6, 0.55, 7.0), o * CFrame.new(0, 0.55, 0.1), steelMain)
	makePart(model, "SideRailL", Vector3.new(0.42, 0.72, 7.25), o * CFrame.new(-2.22, 0.58, 0.1), steelDark)
	makePart(model, "SideRailR", Vector3.new(0.42, 0.72, 7.25), o * CFrame.new(2.22, 0.58, 0.1), steelDark)
	makePart(model, "MotorHood", Vector3.new(4.4, 0.75, 1.25), o * CFrame.new(0, 0.92, -2.9), steelLight)

	-- Running belt
	local belt = makePart(model, "Belt", Vector3.new(3.7, 0.16, 5.9), o * CFrame.new(0, 0.88, 0.55), beltColor)
	addTreadSlats(model, o, 3.7, 5.9, 0.96, 0.55, slatColor, 7)

	-- Metal uprights & handrails
	for _, sx in { -1, 1 } do
		makePart(model, "Upright", Vector3.new(0.42, 3.1, 0.52), o * CFrame.new(sx * 2.05, 2.25, -2.85) * CFrame.Angles(math.rad(-8), 0, 0), steelMain)
		makePart(model, "RailMidPost", Vector3.new(0.32, 2.0, 0.32), o * CFrame.new(sx * 2.08, 1.8, 0.35), steelDark)
		makePart(model, "Handrail", Vector3.new(0.32, 0.32, 3.4), o * CFrame.new(sx * 2.08, 2.88, -1.25) * CFrame.Angles(math.rad(-6), 0, 0), steelLight)
		makeDecor(model, "Grip", Vector3.new(0.38, 0.36, 1.2), o * CFrame.new(sx * 2.08, 2.84, -0.55) * CFrame.Angles(math.rad(-6), 0, 0), steelDark)
	end

	-- Simple small front panel
	local console = makePart(model, "Console", Vector3.new(4.5, 1.15, 0.75), o * CFrame.new(0, 3.75, -2.95) * CFrame.Angles(math.rad(22), 0, 0), steelDark)
	makeDecor(model, "Screen", Vector3.new(1.8, 0.52, 0.1), o * CFrame.new(0, 3.82, -2.55) * CFrame.Angles(math.rad(22), 0, 0), screenColor, M.Neon)

	return belt, console, 5.6
end

-- Level 3: Sturdy copper-bronze treadmill with side guards, crisp belt, and small green screen
local function buildLevel3(model: Model, o: CFrame): (BasePart, BasePart, number)
	local bronzeMain = rgb(192, 126, 70)
	local bronzeDark = rgb(126, 78, 42)
	local bronzeLight = rgb(222, 162, 102)
	local charcoal = rgb(44, 48, 56)
	local slatColor = rgb(74, 80, 92)
	local greenScreen = rgb(78, 238, 118)

	-- Solid base & bronze side guards
	makePart(model, "BasePlinth", Vector3.new(5.2, 0.4, 7.6), o * CFrame.new(0, 0.2, 0.1), bronzeDark)
	makePart(model, "DeckFrame", Vector3.new(4.8, 0.55, 7.3), o * CFrame.new(0, 0.6, 0.1), bronzeMain)
	makePart(model, "SideGuardL", Vector3.new(0.55, 0.95, 7.45), o * CFrame.new(-2.4, 0.72, 0.1), bronzeMain)
	makePart(model, "SideGuardR", Vector3.new(0.55, 0.95, 7.45), o * CFrame.new(2.4, 0.72, 0.1), bronzeMain)
	makeDecor(model, "GuardTrimL", Vector3.new(0.6, 0.2, 7.5), o * CFrame.new(-2.4, 1.22, 0.1), bronzeLight)
	makeDecor(model, "GuardTrimR", Vector3.new(0.6, 0.2, 7.5), o * CFrame.new(2.4, 1.22, 0.1), bronzeLight)
	makePart(model, "MotorHood", Vector3.new(4.6, 0.9, 1.4), o * CFrame.new(0, 1.05, -3.0), bronzeDark)

	-- Crisp running belt
	local belt = makePart(model, "Belt", Vector3.new(3.9, 0.16, 6.1), o * CFrame.new(0, 0.94, 0.65), charcoal)
	addTreadSlats(model, o, 3.9, 6.1, 1.02, 0.65, slatColor, 8)

	-- Uprights & sturdy handrails
	for _, sx in { -1, 1 } do
		makePart(model, "Upright", Vector3.new(0.52, 3.3, 0.62), o * CFrame.new(sx * 2.25, 2.4, -2.95) * CFrame.Angles(math.rad(-8), 0, 0), bronzeMain)
		makePart(model, "RailSupport", Vector3.new(0.38, 2.1, 0.38), o * CFrame.new(sx * 2.28, 1.9, 0.55), bronzeDark)
		makePart(model, "Handrail", Vector3.new(0.38, 0.36, 3.7), o * CFrame.new(sx * 2.28, 3.08, -1.2) * CFrame.Angles(math.rad(-6), 0, 0), bronzeLight)
	end

	-- Console with small green screen & buttons
	local console = makePart(model, "Console", Vector3.new(4.9, 1.35, 0.85), o * CFrame.new(0, 3.95, -3.1) * CFrame.Angles(math.rad(24), 0, 0), bronzeDark)
	makeDecor(model, "ConsoleFrame", Vector3.new(4.4, 1.0, 0.16), o * CFrame.new(0, 3.98, -2.66) * CFrame.Angles(math.rad(24), 0, 0), charcoal)
	makeDecor(model, "Screen", Vector3.new(2.1, 0.64, 0.12), o * CFrame.new(0, 4.05, -2.56) * CFrame.Angles(math.rad(24), 0, 0), greenScreen, M.Neon)
	makeDecor(model, "BtnL", Vector3.new(0.34, 0.34, 0.12), o * CFrame.new(-1.55, 3.95, -2.56) * CFrame.Angles(math.rad(24), 0, 0), bronzeLight)
	makeDecor(model, "BtnR", Vector3.new(0.34, 0.34, 0.12), o * CFrame.new(1.55, 3.95, -2.56) * CFrame.Angles(math.rad(24), 0, 0), bronzeLight)

	return belt, console, 6.0
end

-- Level 4: Modern blue-and-white sport gym treadmill with subtle light-blue belt stripes & console
local function buildLevel4(model: Model, o: CFrame): (BasePart, BasePart, number)
	local whiteShell = rgb(242, 246, 252)
	local sportBlue = rgb(44, 136, 238)
	local darkSlate = rgb(36, 42, 54)
	local slatColor = rgb(60, 68, 84)
	local neonBlue = rgb(88, 212, 255)

	-- Sleek sport chassis
	makePart(model, "BasePlinth", Vector3.new(5.5, 0.42, 8.0), o * CFrame.new(0, 0.21, 0.1), darkSlate)
	makePart(model, "DeckFrame", Vector3.new(5.1, 0.56, 7.6), o * CFrame.new(0, 0.64, 0.1), whiteShell)
	makePart(model, "SidePodL", Vector3.new(0.58, 0.88, 7.8), o * CFrame.new(-2.52, 0.74, 0.1), sportBlue)
	makePart(model, "SidePodR", Vector3.new(0.58, 0.88, 7.8), o * CFrame.new(2.52, 0.74, 0.1), sportBlue)
	makePart(model, "MotorHood", Vector3.new(4.9, 1.0, 1.5), o * CFrame.new(0, 1.12, -3.15), whiteShell)
	makeDecor(model, "HoodAccent", Vector3.new(3.4, 0.24, 1.55), o * CFrame.new(0, 1.66, -3.15), sportBlue)

	-- Belt + delicate light-blue side stripes
	local belt = makePart(model, "Belt", Vector3.new(4.0, 0.16, 6.3), o * CFrame.new(0, 0.98, 0.72), darkSlate)
	addTreadSlats(model, o, 3.4, 6.3, 1.06, 0.72, slatColor, 8)
	makeDecor(model, "BeltStripeL", Vector3.new(0.14, 0.06, 6.1), o * CFrame.new(-1.82, 1.07, 0.72), neonBlue, M.Neon)
	makeDecor(model, "BeltStripeR", Vector3.new(0.14, 0.06, 6.1), o * CFrame.new(1.82, 1.07, 0.72), neonBlue, M.Neon)

	-- Modern swept gym uprights & handrails
	for _, sx in { -1, 1 } do
		makePart(model, "Upright", Vector3.new(0.54, 3.5, 0.68), o * CFrame.new(sx * 2.38, 2.55, -3.1) * CFrame.Angles(math.rad(-10), 0, 0), whiteShell)
		makeDecor(model, "UprightStripe", Vector3.new(0.58, 2.6, 0.18), o * CFrame.new(sx * 2.38, 2.55, -2.78) * CFrame.Angles(math.rad(-10), 0, 0), sportBlue)
		makePart(model, "RailSupport", Vector3.new(0.38, 2.25, 0.42), o * CFrame.new(sx * 2.42, 2.0, 0.65), darkSlate)
		makePart(model, "Handrail", Vector3.new(0.4, 0.36, 4.0), o * CFrame.new(sx * 2.42, 3.22, -1.25) * CFrame.Angles(math.rad(-5), 0, 0), sportBlue)
	end

	-- Sport console with clean blue screen
	local console = makePart(model, "Console", Vector3.new(5.2, 1.55, 0.9), o * CFrame.new(0, 4.18, -3.3) * CFrame.Angles(math.rad(22), 0, 0), whiteShell)
	makeDecor(model, "ConsoleBezel", Vector3.new(4.7, 1.2, 0.16), o * CFrame.new(0, 4.2, -2.84) * CFrame.Angles(math.rad(22), 0, 0), darkSlate)
	makeDecor(model, "Screen", Vector3.new(2.7, 0.84, 0.12), o * CFrame.new(0, 4.26, -2.74) * CFrame.Angles(math.rad(22), 0, 0), neonBlue, M.Neon)

	return belt, console, 6.4
end

-- Level 5: Sleek gold-and-black treadmill with clean overhead arch bar and subtle warm glow
local function buildLevel5(model: Model, o: CFrame): (BasePart, BasePart, number)
	local obsidian = rgb(30, 34, 44)
	local obsidianTrim = rgb(48, 54, 68)
	local goldMain = rgb(246, 194, 48)
	local goldBright = rgb(255, 224, 108)
	local beltColor = rgb(26, 30, 38)
	local slatColor = rgb(58, 52, 42)
	local warmNeon = rgb(255, 214, 78)

	-- Sleek black & gold chassis
	makePart(model, "BasePlinth", Vector3.new(5.8, 0.45, 8.3), o * CFrame.new(0, 0.225, 0.1), obsidian)
	makePart(model, "DeckFrame", Vector3.new(5.3, 0.58, 7.9), o * CFrame.new(0, 0.68, 0.1), obsidianTrim)
	makePart(model, "SideWingL", Vector3.new(0.6, 0.94, 8.05), o * CFrame.new(-2.65, 0.78, 0.1), goldMain)
	makePart(model, "SideWingR", Vector3.new(0.6, 0.94, 8.05), o * CFrame.new(2.65, 0.78, 0.1), goldMain)
	makePart(model, "MotorHood", Vector3.new(5.1, 1.05, 1.55), o * CFrame.new(0, 1.18, -3.28), obsidian)
	makeDecor(model, "HoodGoldBar", Vector3.new(4.2, 0.22, 1.62), o * CFrame.new(0, 1.72, -3.28), goldMain)

	-- Belt + subtle warm gold edge trims
	local belt = makePart(model, "Belt", Vector3.new(4.15, 0.16, 6.5), o * CFrame.new(0, 1.02, 0.78), beltColor)
	addTreadSlats(model, o, 3.55, 6.5, 1.10, 0.78, slatColor, 9)
	makeDecor(model, "BeltGlowL", Vector3.new(0.14, 0.06, 6.3), o * CFrame.new(-1.92, 1.11, 0.78), warmNeon, M.Neon)
	makeDecor(model, "BeltGlowR", Vector3.new(0.14, 0.06, 6.3), o * CFrame.new(1.92, 1.11, 0.78), warmNeon, M.Neon)

	-- Uprights, handrails & clean simple top arch bar (pałąk)
	for _, sx in { -1, 1 } do
		makePart(model, "Upright", Vector3.new(0.58, 3.7, 0.72), o * CFrame.new(sx * 2.5, 2.68, -3.22) * CFrame.Angles(math.rad(-8), 0, 0), obsidian)
		makeDecor(model, "UprightGold", Vector3.new(0.62, 3.4, 0.2), o * CFrame.new(sx * 2.5, 2.68, -2.86) * CFrame.Angles(math.rad(-8), 0, 0), goldMain)
		makePart(model, "RailSupport", Vector3.new(0.4, 2.35, 0.44), o * CFrame.new(sx * 2.54, 2.05, 0.72), obsidian)
		makePart(model, "Handrail", Vector3.new(0.42, 0.38, 4.2), o * CFrame.new(sx * 2.54, 3.35, -1.25) * CFrame.Angles(math.rad(-5), 0, 0), goldMain)

		-- Clean upper arch pillars
		makePart(model, "ArchPost", Vector3.new(0.42, 2.25, 0.42), o * CFrame.new(sx * 2.5, 5.45, -3.45), goldMain)
	end
	makePart(model, "ArchTopBar", Vector3.new(5.45, 0.46, 0.48), o * CFrame.new(0, 6.62, -3.45), goldMain)
	local archAccent = makeDecor(model, "ArchTopGlow", Vector3.new(3.8, 0.16, 0.52), o * CFrame.new(0, 6.42, -3.45), warmNeon, M.Neon)

	-- Subtle warm PointLight (no fire, no smoke, no over-the-top effects)
	local glow = Instance.new("PointLight")
	glow.Name = "WarmGlow"
	glow.Color = goldBright
	glow.Brightness = 0.85
	glow.Range = 11
	glow.Parent = archAccent

	-- Sleek gold-trimmed console
	local console = makePart(model, "Console", Vector3.new(5.45, 1.6, 0.95), o * CFrame.new(0, 4.35, -3.4) * CFrame.Angles(math.rad(20), 0, 0), obsidian)
	makeDecor(model, "ConsoleTrim", Vector3.new(5.55, 0.24, 1.0), o * CFrame.new(0, 5.12, -3.55) * CFrame.Angles(math.rad(20), 0, 0), goldBright)
	makeDecor(model, "Screen", Vector3.new(2.9, 0.9, 0.12), o * CFrame.new(0, 4.42, -2.9) * CFrame.Angles(math.rad(20), 0, 0), warmNeon, M.Neon)

	return belt, console, 7.6
end

local BUILDERS: { [number]: (Model, CFrame) -> (BasePart, BasePart, number) } = {
	[1] = buildLevel1,
	[2] = buildLevel2,
	[3] = buildLevel3,
	[4] = buildLevel4,
	[5] = buildLevel5,
}

function TrainingConfig.BuildTreadmillModel(level: number, originCf: CFrame): Model
	local cfg = TrainingConfig.Get(level)
	local model = Instance.new("Model")
	model.Name = "TreadmillModel"
	model:SetAttribute("TrainingLevel", cfg.Level)

	local builder = BUILDERS[cfg.Level] or buildLevel1
	local belt, console, labelY = builder(model, originCf)

	-- Ground-centered pivot so Model:ScaleTo() grows cleanly upward from the floor
	local pivotPart = makeDecor(
		model,
		"GroundPivot",
		Vector3.new(0.2, 0.2, 0.2),
		originCf,
		rgb(255, 255, 255),
		M.SmoothPlastic
	)
	pivotPart.Transparency = 1
	model.PrimaryPart = pivotPart
	model.WorldPivot = originCf

	addImpactSparks(console, cfg.SparkColor)
	addStrengthBillboard(model, originCf, labelY, cfg)
	addTrainPrompt(belt, cfg)

	return model
end

return TrainingConfig
