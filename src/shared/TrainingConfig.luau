--!strict
-- 5-level Training Rock configuration and procedural candy-style 3D model builder.
-- SmoothPlastic sculpted rock layers + Neon veins/crystals, zero external asset IDs.
-- Preserves exact Level/BaseGain/Price/RobuxPrice balance and TreadmillModel/Belt/Console contract.

export type TreadmillLevel = {
	Level: number,
	Name: string,
	BaseGain: number,
	Price: number,
	RobuxPrice: number,
	AccentColor: Color3,
	SparkColor: Color3,
	DebrisColor: Color3,
	SecondaryColor: Color3,
	LabelColor: Color3,
}

local M = Enum.Material

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local LEVELS: { TreadmillLevel } = {
	{
		Level = 1,
		Name = "Stone Training Rock",
		BaseGain = 1,
		Price = 0,
		RobuxPrice = 0,
		AccentColor = rgb(164, 172, 186),
		SparkColor = rgb(255, 240, 158),
		DebrisColor = rgb(146, 152, 166),
		SecondaryColor = rgb(214, 222, 236),
		LabelColor = rgb(255, 255, 255),
	},
	{
		Level = 2,
		Name = "Golden Vein Rock",
		BaseGain = 2,
		Price = 1000,
		RobuxPrice = 49,
		AccentColor = rgb(255, 204, 54),
		SparkColor = rgb(255, 232, 102),
		DebrisColor = rgb(246, 192, 44),
		SecondaryColor = rgb(104, 110, 126),
		LabelColor = rgb(255, 238, 146),
	},
	{
		Level = 3,
		Name = "Emerald Crystal Rock",
		BaseGain = 4,
		Price = 12000,
		RobuxPrice = 149,
		AccentColor = rgb(58, 242, 128),
		SparkColor = rgb(92, 255, 156),
		DebrisColor = rgb(44, 214, 108),
		SecondaryColor = rgb(176, 255, 208),
		LabelColor = rgb(146, 255, 168),
	},
	{
		Level = 4,
		Name = "Lava Core Rock",
		BaseGain = 8,
		Price = 90000,
		RobuxPrice = 299,
		AccentColor = rgb(255, 108, 36),
		SparkColor = rgb(255, 174, 58),
		DebrisColor = rgb(255, 82, 34),
		SecondaryColor = rgb(64, 54, 62),
		LabelColor = rgb(255, 166, 86),
	},
	{
		Level = 5,
		Name = "Cosmic Crystal Rock",
		BaseGain = 16,
		Price = 500000,
		RobuxPrice = 499,
		AccentColor = rgb(192, 78, 255),
		SparkColor = rgb(72, 242, 255),
		DebrisColor = rgb(196, 86, 255),
		SecondaryColor = rgb(56, 238, 255),
		LabelColor = rgb(216, 158, 255),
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

local function makeCrystalSpire(
	parent: Instance,
	name: string,
	width: number,
	height: number,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local spire = makeDecor(parent, name, Vector3.new(width, height, width), cf, color, material or M.Neon)
	local tip = makeDecor(
		parent,
		name .. "_Tip",
		Vector3.new(width * 0.62, width * 0.62, width * 0.62),
		cf * CFrame.new(0, height * 0.5 + width * 0.12, 0) * CFrame.Angles(math.rad(45), math.rad(45), 0),
		color,
		material or M.Neon
	)
	tip.CastShadow = false
	return spire
end

local function buildStandingPad(model: Model, originCf: CFrame, padColor: Color3, rimColor: Color3): BasePart
	-- Flat stone standing pad right in front of the rock so the player stands at crisp pickaxe-striking range
	local belt = makePart(
		model,
		"Belt",
		Vector3.new(3.2, 0.16, 2.7),
		originCf * CFrame.new(0, 0.08, 2.65),
		padColor,
		M.SmoothPlastic,
		true
	)
	makeDecor(
		model,
		"PadRim",
		Vector3.new(3.55, 0.10, 3.05),
		originCf * CFrame.new(0, 0.05, 2.65),
		rimColor,
		M.SmoothPlastic
	)
	return belt
end

local function buildRockCoreAnchor(model: Model, originCf: CFrame, rockCenterZ: number, rockCenterY: number, frontOffsetZ: number): BasePart
	local console = makePart(
		model,
		"Console",
		Vector3.new(1.0, 1.0, 1.0),
		originCf * CFrame.new(0, rockCenterY, rockCenterZ),
		rgb(255, 255, 255),
		M.SmoothPlastic,
		false
	)
	console.Transparency = 1
	console.CanQuery = false
	console.CanTouch = false

	local impact = Instance.new("Attachment")
	impact.Name = "ImpactPoint"
	impact.Position = Vector3.new(0, 0.25, frontOffsetZ)
	impact.Parent = console

	return console
end

local function addImpactParticles(console: BasePart, cfg: TreadmillLevel)
	local impact = console:FindFirstChild("ImpactPoint")
	local host: Instance = if impact then impact else console

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "TrainingSparks"
	sparks.Enabled = false
	sparks.Rate = 28
	sparks.Lifetime = NumberRange.new(0.28, 0.56)
	sparks.Speed = NumberRange.new(10, 19)
	sparks.SpreadAngle = Vector2.new(82, 82)
	sparks.Drag = 2.4
	sparks.Acceleration = Vector3.new(0, -22, 0)
	sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(255, 255, 255)),
		ColorSequenceKeypoint.new(0.35, cfg.SparkColor),
		ColorSequenceKeypoint.new(1, cfg.SecondaryColor),
	})
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.44),
		NumberSequenceKeypoint.new(0.55, 0.24),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.LightEmission = 0.88
	sparks.Parent = host

	local debris = Instance.new("ParticleEmitter")
	debris.Name = "TrainingDebris"
	debris.Enabled = false
	debris.Rate = 18
	debris.Lifetime = NumberRange.new(0.35, 0.68)
	debris.Speed = NumberRange.new(8, 16)
	debris.SpreadAngle = Vector2.new(85, 85)
	debris.Drag = 1.6
	debris.Acceleration = Vector3.new(0, -32, 0)
	debris.RotSpeed = NumberRange.new(-260, 260)
	debris.Rotation = NumberRange.new(0, 360)
	debris.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, cfg.DebrisColor),
		ColorSequenceKeypoint.new(0.6, cfg.AccentColor),
		ColorSequenceKeypoint.new(1, cfg.SecondaryColor),
	})
	debris.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.38),
		NumberSequenceKeypoint.new(0.7, 0.28),
		NumberSequenceKeypoint.new(1, 0),
	})
	debris.LightEmission = 0.15
	debris.Parent = host
end

local function addStrengthBillboard(model: Model, originCf: CFrame, heightY: number, cfg: TreadmillLevel)
	local anchor = makeDecor(
		model,
		"LabelAnchor",
		Vector3.new(0.4, 0.4, 0.4),
		originCf * CFrame.new(0, heightY, -0.85),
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

local function addTrainPrompt(target: BasePart, cfg: TreadmillLevel)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TrainPrompt"
	prompt.ActionText = "Train"
	prompt.ObjectText = cfg.Name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = target
end

-- Level 1: Classic sculpted grey stone boulder with subtle moss tufts & base pebbles
local function buildLevel1(model: Model, rockBody: Model, o: CFrame): (BasePart, BasePart, number)
	local stoneMain = rgb(142, 148, 162)
	local stoneLight = rgb(168, 174, 188)
	local stoneDark = rgb(104, 110, 124)
	local mossGreen = rgb(108, 206, 94)

	local belt = buildStandingPad(model, o, rgb(134, 140, 152), rgb(96, 102, 116))
	local rc = o * CFrame.new(0, 0, -0.85)

	-- Grounded multi-faceted stone boulder
	makePart(rockBody, "BaseSlab", Vector3.new(4.3, 0.75, 3.8), rc * CFrame.new(0, 0.375, 0) * CFrame.Angles(0, math.rad(6), 0), stoneDark)
	makePart(rockBody, "CoreBlock", Vector3.new(3.7, 2.75, 3.2), rc * CFrame.new(0, 1.85, 0) * CFrame.Angles(math.rad(-4), math.rad(8), math.rad(3)), stoneMain)
	makePart(rockBody, "FrontFacet", Vector3.new(2.85, 2.15, 1.6), rc * CFrame.new(0.15, 1.55, 1.25) * CFrame.Angles(math.rad(10), math.rad(-6), math.rad(-4)), stoneLight)
	makePart(rockBody, "LeftShoulder", Vector3.new(1.85, 2.1, 2.3), rc * CFrame.new(-1.55, 1.4, -0.1) * CFrame.Angles(math.rad(5), math.rad(-14), math.rad(14)), stoneDark)
	makePart(rockBody, "RightShoulder", Vector3.new(1.75, 1.85, 2.15), rc * CFrame.new(1.55, 1.25, 0.2) * CFrame.Angles(math.rad(-6), math.rad(16), math.rad(-12)), stoneMain)
	makePart(rockBody, "TopCrown", Vector3.new(2.55, 1.15, 2.2), rc * CFrame.new(-0.1, 3.35, -0.15) * CFrame.Angles(math.rad(6), math.rad(-12), math.rad(-5)), stoneLight)

	-- Cute pebbles & moss accents
	makeDecor(rockBody, "PebbleL", Vector3.new(0.95, 0.65, 0.85), rc * CFrame.new(-2.15, 0.32, 1.1) * CFrame.Angles(0, math.rad(25), 0), stoneLight)
	makeDecor(rockBody, "PebbleR", Vector3.new(0.85, 0.55, 0.9), rc * CFrame.new(2.1, 0.27, 0.95) * CFrame.Angles(0, math.rad(-20), 0), stoneDark)
	makeDecor(rockBody, "MossTop", Vector3.new(1.15, 0.22, 0.85), rc * CFrame.new(-0.55, 3.92, -0.25) * CFrame.Angles(math.rad(6), math.rad(-10), math.rad(-5)), mossGreen)
	makeDecor(rockBody, "MossSide", Vector3.new(0.8, 0.2, 0.7), rc * CFrame.new(1.5, 2.18, 0.35) * CFrame.Angles(math.rad(-6), math.rad(16), math.rad(-12)), mossGreen)

	local console = buildRockCoreAnchor(model, o, -0.85, 1.9, 1.85)
	return belt, console, 5.1
end

-- Level 2: Rich dark-granite boulder laced with gleaming golden veins & nuggets
local function buildLevel2(model: Model, rockBody: Model, o: CFrame): (BasePart, BasePart, number)
	local graniteMain = rgb(88, 94, 110)
	local graniteLight = rgb(114, 120, 138)
	local graniteDark = rgb(62, 68, 82)
	local goldMain = rgb(248, 194, 42)
	local goldNeon = rgb(255, 224, 92)

	local belt = buildStandingPad(model, o, rgb(92, 98, 114), rgb(228, 174, 38))
	local rc = o * CFrame.new(0, 0, -0.85)

	-- Larger sculpted granite boulder
	makePart(rockBody, "BaseSlab", Vector3.new(4.7, 0.8, 4.1), rc * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, math.rad(-7), 0), graniteDark)
	makePart(rockBody, "CoreBlock", Vector3.new(4.0, 3.1, 3.45), rc * CFrame.new(0, 2.05, 0) * CFrame.Angles(math.rad(-3), math.rad(10), math.rad(4)), graniteMain)
	makePart(rockBody, "FrontFacet", Vector3.new(3.1, 2.35, 1.65), rc * CFrame.new(-0.1, 1.7, 1.32) * CFrame.Angles(math.rad(11), math.rad(7), math.rad(-5)), graniteLight)
	makePart(rockBody, "LeftShoulder", Vector3.new(2.05, 2.4, 2.5), rc * CFrame.new(-1.7, 1.55, -0.15) * CFrame.Angles(math.rad(6), math.rad(-16), math.rad(15)), graniteDark)
	makePart(rockBody, "RightShoulder", Vector3.new(1.95, 2.2, 2.35), rc * CFrame.new(1.7, 1.45, 0.15) * CFrame.Angles(math.rad(-5), math.rad(18), math.rad(-13)), graniteMain)
	makePart(rockBody, "TopCrown", Vector3.new(2.75, 1.35, 2.4), rc * CFrame.new(0.1, 3.75, -0.1) * CFrame.Angles(math.rad(7), math.rad(-14), math.rad(-6)), graniteLight)

	-- Golden ore veins & chunky gold nuggets
	makeDecor(rockBody, "GoldVeinFrontA", Vector3.new(2.2, 0.24, 0.28), rc * CFrame.new(-0.15, 2.05, 2.08) * CFrame.Angles(math.rad(10), math.rad(8), math.rad(28)), goldNeon, M.Neon)
	makeDecor(rockBody, "GoldVeinFrontB", Vector3.new(1.5, 0.2, 0.26), rc * CFrame.new(0.55, 1.35, 2.05) * CFrame.Angles(math.rad(10), math.rad(6), math.rad(-34)), goldNeon, M.Neon)
	makeDecor(rockBody, "GoldVeinLeft", Vector3.new(0.26, 1.65, 0.34), rc * CFrame.new(-2.45, 1.75, 0.55) * CFrame.Angles(math.rad(14), math.rad(-14), math.rad(18)), goldNeon, M.Neon)
	makeDecor(rockBody, "GoldVeinRight", Vector3.new(0.26, 1.55, 0.34), rc * CFrame.new(2.45, 1.65, 0.65) * CFrame.Angles(math.rad(-12), math.rad(16), math.rad(-22)), goldNeon, M.Neon)
	makeDecor(rockBody, "GoldVeinTop", Vector3.new(1.8, 0.22, 0.32), rc * CFrame.new(0.05, 4.38, 0.15) * CFrame.Angles(math.rad(8), math.rad(-16), math.rad(12)), goldNeon, M.Neon)

	makeDecor(rockBody, "GoldNuggetA", Vector3.new(0.72, 0.62, 0.65), rc * CFrame.new(-0.95, 2.65, 1.75) * CFrame.Angles(math.rad(18), math.rad(24), math.rad(14)), goldMain)
	makeDecor(rockBody, "GoldNuggetB", Vector3.new(0.68, 0.58, 0.62), rc * CFrame.new(1.15, 1.9, 1.65) * CFrame.Angles(math.rad(-15), math.rad(-28), math.rad(22)), goldMain)
	makeDecor(rockBody, "GoldNuggetC", Vector3.new(0.85, 0.7, 0.72), rc * CFrame.new(0.45, 4.3, -0.3) * CFrame.Angles(math.rad(12), math.rad(35), math.rad(-18)), goldMain)
	makeDecor(rockBody, "GoldPebble", Vector3.new(0.7, 0.45, 0.68), rc * CFrame.new(-2.25, 0.28, 1.25) * CFrame.Angles(0, math.rad(32), 0), goldMain)

	local console = buildRockCoreAnchor(model, o, -0.85, 2.05, 1.95)
	return belt, console, 5.55
end

-- Level 3: Deep slate-jade boulder bursting with glowing emerald crystal clusters
local function buildLevel3(model: Model, rockBody: Model, o: CFrame): (BasePart, BasePart, number)
	local slateMain = rgb(52, 68, 76)
	local slateLight = rgb(72, 92, 102)
	local slateDark = rgb(36, 48, 56)
	local emeraldNeon = rgb(56, 248, 132)
	local emeraldBody = rgb(30, 198, 102)

	local belt = buildStandingPad(model, o, rgb(54, 70, 78), rgb(48, 224, 122))
	local rc = o * CFrame.new(0, 0, -0.85)

	-- Sturdy jade-slate boulder
	makePart(rockBody, "BaseSlab", Vector3.new(5.0, 0.85, 4.3), rc * CFrame.new(0, 0.425, 0) * CFrame.Angles(0, math.rad(9), 0), slateDark)
	makePart(rockBody, "CoreBlock", Vector3.new(4.2, 3.3, 3.6), rc * CFrame.new(0, 2.2, 0) * CFrame.Angles(math.rad(-4), math.rad(-8), math.rad(-3)), slateMain)
	makePart(rockBody, "FrontFacet", Vector3.new(3.25, 2.5, 1.75), rc * CFrame.new(0.1, 1.8, 1.38) * CFrame.Angles(math.rad(12), math.rad(-6), math.rad(4)), slateLight)
	makePart(rockBody, "LeftShoulder", Vector3.new(2.15, 2.55, 2.6), rc * CFrame.new(-1.8, 1.65, -0.1) * CFrame.Angles(math.rad(7), math.rad(-18), math.rad(16)), slateDark)
	makePart(rockBody, "RightShoulder", Vector3.new(2.05, 2.4, 2.5), rc * CFrame.new(1.8, 1.6, 0.1) * CFrame.Angles(math.rad(-6), math.rad(16), math.rad(-14)), slateMain)
	makePart(rockBody, "TopCrown", Vector3.new(2.85, 1.4, 2.5), rc * CFrame.new(-0.05, 3.95, -0.15) * CFrame.Angles(math.rad(5), math.rad(12), math.rad(-5)), slateLight)

	-- Faceted emerald crystal clusters sprouting from top, front & sides
	local mainSpire = makeCrystalSpire(rockBody, "EmeraldTopMain", 0.72, 2.05, rc * CFrame.new(-0.15, 5.05, -0.2) * CFrame.Angles(math.rad(-6), math.rad(22), math.rad(8)), emeraldNeon, M.Neon)
	makeCrystalSpire(rockBody, "EmeraldTopSideA", 0.52, 1.45, rc * CFrame.new(0.65, 4.75, 0.15) * CFrame.Angles(math.rad(14), math.rad(-18), math.rad(-22)), emeraldBody, M.SmoothPlastic)
	makeCrystalSpire(rockBody, "EmeraldTopSideB", 0.46, 1.3, rc * CFrame.new(-0.85, 4.6, 0.25) * CFrame.Angles(math.rad(10), math.rad(30), math.rad(26)), emeraldNeon, M.Neon)
	makeCrystalSpire(rockBody, "EmeraldLeftA", 0.56, 1.55, rc * CFrame.new(-2.35, 2.55, 0.55) * CFrame.Angles(math.rad(12), math.rad(-14), math.rad(44)), emeraldNeon, M.Neon)
	makeCrystalSpire(rockBody, "EmeraldLeftB", 0.42, 1.05, rc * CFrame.new(-2.15, 1.5, 1.15) * CFrame.Angles(math.rad(24), math.rad(10), math.rad(38)), emeraldBody, M.SmoothPlastic)
	makeCrystalSpire(rockBody, "EmeraldRightA", 0.58, 1.6, rc * CFrame.new(2.35, 2.45, 0.5) * CFrame.Angles(math.rad(10), math.rad(18), math.rad(-42)), emeraldNeon, M.Neon)
	makeCrystalSpire(rockBody, "EmeraldFrontA", 0.46, 1.15, rc * CFrame.new(-0.95, 2.15, 2.0) * CFrame.Angles(math.rad(46), math.rad(-15), math.rad(18)), emeraldNeon, M.Neon)
	makeCrystalSpire(rockBody, "EmeraldFrontB", 0.44, 1.05, rc * CFrame.new(1.05, 1.55, 2.0) * CFrame.Angles(math.rad(42), math.rad(18), math.rad(-20)), emeraldBody, M.SmoothPlastic)

	local glow = Instance.new("PointLight")
	glow.Name = "RockGlow"
	glow.Color = emeraldNeon
	glow.Brightness = 0.75
	glow.Range = 11
	glow.Parent = mainSpire

	local console = buildRockCoreAnchor(model, o, -0.85, 2.15, 2.0)
	return belt, console, 6.45
end

-- Level 4: Volcanic dark obsidian boulder split with glowing molten lava cracks
local function buildLevel4(model: Model, rockBody: Model, o: CFrame): (BasePart, BasePart, number)
	local basaltMain = rgb(36, 32, 42)
	local basaltLight = rgb(54, 46, 60)
	local basaltDark = rgb(24, 22, 30)
	local lavaHot = rgb(255, 138, 34)
	local lavaDeep = rgb(255, 58, 28)

	local belt = buildStandingPad(model, o, rgb(38, 34, 44), rgb(255, 96, 32))
	local rc = o * CFrame.new(0, 0, -0.85)

	-- Glowing molten core peeking through separated volcanic crust plates
	local magmaCore = makePart(rockBody, "MagmaCore", Vector3.new(3.55, 3.1, 3.0), rc * CFrame.new(0, 2.25, 0), lavaHot, M.Neon, false)
	magmaCore.CanQuery = false
	magmaCore.CanTouch = false

	-- Dark volcanic crust chunks framing the glowing lava fissures
	makePart(rockBody, "BaseSlab", Vector3.new(5.25, 0.85, 4.5), rc * CFrame.new(0, 0.425, 0) * CFrame.Angles(0, math.rad(-6), 0), basaltDark)
	makePart(rockBody, "CoreLeft", Vector3.new(2.25, 3.35, 3.65), rc * CFrame.new(-1.18, 2.3, 0.05) * CFrame.Angles(math.rad(-4), math.rad(8), math.rad(9)), basaltMain)
	makePart(rockBody, "CoreRight", Vector3.new(2.2, 3.25, 3.55), rc * CFrame.new(1.22, 2.25, -0.05) * CFrame.Angles(math.rad(5), math.rad(-10), math.rad(-10)), basaltMain)
	makePart(rockBody, "FrontPlateL", Vector3.new(1.65, 2.45, 1.55), rc * CFrame.new(-0.92, 1.75, 1.4) * CFrame.Angles(math.rad(12), math.rad(12), math.rad(6)), basaltLight)
	makePart(rockBody, "FrontPlateR", Vector3.new(1.65, 2.35, 1.55), rc * CFrame.new(0.95, 1.7, 1.42) * CFrame.Angles(math.rad(10), math.rad(-14), math.rad(-8)), basaltLight)
	makePart(rockBody, "TopCapL", Vector3.new(1.75, 1.35, 2.45), rc * CFrame.new(-0.85, 4.1, -0.1) * CFrame.Angles(math.rad(8), math.rad(-12), math.rad(14)), basaltLight)
	makePart(rockBody, "TopCapR", Vector3.new(1.7, 1.45, 2.4), rc * CFrame.new(0.9, 4.15, -0.15) * CFrame.Angles(math.rad(-6), math.rad(14), math.rad(-16)), basaltMain)

	-- Crisp glowing lava crack bands on front, sides & base vents
	makeDecor(rockBody, "LavaCrackCenter", Vector3.new(0.32, 3.1, 0.34), rc * CFrame.new(0.02, 2.35, 2.08) * CFrame.Angles(math.rad(10), 0, math.rad(-8)), lavaHot, M.Neon)
	makeDecor(rockBody, "LavaCrackBranchA", Vector3.new(1.55, 0.24, 0.3), rc * CFrame.new(-0.78, 2.55, 2.04) * CFrame.Angles(math.rad(12), math.rad(12), math.rad(28)), lavaDeep, M.Neon)
	makeDecor(rockBody, "LavaCrackBranchB", Vector3.new(1.45, 0.24, 0.3), rc * CFrame.new(0.82, 1.85, 2.06) * CFrame.Angles(math.rad(10), math.rad(-12), math.rad(-26)), lavaDeep, M.Neon)
	makeDecor(rockBody, "LavaCrackLeft", Vector3.new(0.3, 2.15, 0.36), rc * CFrame.new(-2.35, 2.2, 0.35) * CFrame.Angles(math.rad(14), math.rad(-8), math.rad(16)), lavaHot, M.Neon)
	makeDecor(rockBody, "LavaCrackRight", Vector3.new(0.3, 2.1, 0.36), rc * CFrame.new(2.38, 2.15, 0.4) * CFrame.Angles(math.rad(-12), math.rad(10), math.rad(-18)), lavaHot, M.Neon)
	makeDecor(rockBody, "LavaVentTop", Vector3.new(0.85, 0.45, 0.85), rc * CFrame.new(0, 4.65, -0.12) * CFrame.Angles(0, math.rad(25), 0), lavaHot, M.Neon)
	makeDecor(rockBody, "LavaPoolFront", Vector3.new(1.6, 0.14, 0.9), rc * CFrame.new(0, 0.86, 1.95) * CFrame.Angles(0, math.rad(6), 0), lavaDeep, M.Neon)

	local glow = Instance.new("PointLight")
	glow.Name = "RockGlow"
	glow.Color = lavaHot
	glow.Brightness = 0.95
	glow.Range = 13
	glow.Parent = magmaCore

	local console = buildRockCoreAnchor(model, o, -0.85, 2.25, 2.08)
	return belt, console, 6.25
end

-- Level 5: Cosmic starlight monolith with dramatic purple & turquoise crystal spires
local function buildLevel5(model: Model, rockBody: Model, o: CFrame): (BasePart, BasePart, number)
	local cosmicDark = rgb(24, 18, 46)
	local cosmicMain = rgb(40, 30, 72)
	local cosmicLight = rgb(62, 48, 108)
	local purpleNeon = rgb(196, 74, 255)
	local cyanNeon = rgb(52, 242, 255)

	local belt = buildStandingPad(model, o, rgb(34, 26, 62), rgb(172, 68, 255))
	makeDecor(model, "PadNeonTrim", Vector3.new(3.38, 0.05, 2.88), o * CFrame.new(0, 0.16, 2.65), cyanNeon, M.Neon)
	local rc = o * CFrame.new(0, 0, -0.85)

	-- Dramatic stepped cosmic boulder monolith
	makePart(rockBody, "BaseSlab", Vector3.new(5.5, 0.9, 4.7), rc * CFrame.new(0, 0.45, 0) * CFrame.Angles(0, math.rad(8), 0), cosmicDark)
	makePart(rockBody, "CoreBlock", Vector3.new(4.45, 3.65, 3.85), rc * CFrame.new(0, 2.45, 0) * CFrame.Angles(math.rad(-3), math.rad(-10), math.rad(3)), cosmicMain)
	makePart(rockBody, "FrontFacet", Vector3.new(3.45, 2.7, 1.8), rc * CFrame.new(0, 1.95, 1.45) * CFrame.Angles(math.rad(11), math.rad(5), math.rad(-4)), cosmicLight)
	makePart(rockBody, "LeftShoulder", Vector3.new(2.3, 2.85, 2.75), rc * CFrame.new(-1.95, 1.85, -0.1) * CFrame.Angles(math.rad(6), math.rad(-16), math.rad(14)), cosmicDark)
	makePart(rockBody, "RightShoulder", Vector3.new(2.25, 2.75, 2.65), rc * CFrame.new(1.95, 1.8, 0.1) * CFrame.Angles(math.rad(-6), math.rad(18), math.rad(-14)), cosmicMain)
	makePart(rockBody, "TopCrown", Vector3.new(3.05, 1.55, 2.65), rc * CFrame.new(0, 4.35, -0.15) * CFrame.Angles(math.rad(5), math.rad(14), math.rad(-4)), cosmicLight)

	-- Glowing cosmic energy veins across the boulder face
	makeDecor(rockBody, "CosmicVeinA", Vector3.new(2.5, 0.22, 0.26), rc * CFrame.new(0, 2.35, 2.22) * CFrame.Angles(math.rad(10), math.rad(4), math.rad(22)), cyanNeon, M.Neon)
	makeDecor(rockBody, "CosmicVeinB", Vector3.new(2.1, 0.22, 0.26), rc * CFrame.new(0.1, 1.55, 2.22) * CFrame.Angles(math.rad(10), math.rad(-4), math.rad(-24)), purpleNeon, M.Neon)

	-- Epic purple & turquoise crystal crown and side spires
	local crownSpire = makeCrystalSpire(rockBody, "CosmicSpireCenter", 0.82, 2.55, rc * CFrame.new(0, 5.75, -0.2) * CFrame.Angles(math.rad(-4), math.rad(20), math.rad(4)), purpleNeon, M.Neon)
	makeCrystalSpire(rockBody, "CosmicSpireTopL", 0.58, 1.85, rc * CFrame.new(-0.95, 5.3, 0.05) * CFrame.Angles(math.rad(8), math.rad(-15), math.rad(24)), cyanNeon, M.Neon)
	makeCrystalSpire(rockBody, "CosmicSpireTopR", 0.62, 1.95, rc * CFrame.new(0.95, 5.35, 0.0) * CFrame.Angles(math.rad(6), math.rad(25), math.rad(-26)), cyanNeon, M.Neon)

	makeCrystalSpire(rockBody, "CosmicSpireLeftA", 0.66, 1.95, rc * CFrame.new(-2.65, 2.85, 0.45) * CFrame.Angles(math.rad(10), math.rad(-12), math.rad(46)), purpleNeon, M.Neon)
	makeCrystalSpire(rockBody, "CosmicSpireLeftB", 0.46, 1.3, rc * CFrame.new(-2.4, 1.65, 1.2) * CFrame.Angles(math.rad(22), math.rad(10), math.rad(36)), cyanNeon, M.Neon)
	makeCrystalSpire(rockBody, "CosmicSpireRightA", 0.66, 1.95, rc * CFrame.new(2.65, 2.8, 0.45) * CFrame.Angles(math.rad(8), math.rad(16), math.rad(-46)), purpleNeon, M.Neon)
	makeCrystalSpire(rockBody, "CosmicSpireRightB", 0.46, 1.3, rc * CFrame.new(2.4, 1.6, 1.2) * CFrame.Angles(math.rad(22), math.rad(-10), math.rad(-36)), cyanNeon, M.Neon)

	-- Floating cosmic crystal shards near the top
	makeDecor(rockBody, "FloatShardL", Vector3.new(0.45, 0.85, 0.45), rc * CFrame.new(-2.2, 5.65, 0.25) * CFrame.Angles(math.rad(18), math.rad(30), math.rad(22)), cyanNeon, M.Neon)
	makeDecor(rockBody, "FloatShardR", Vector3.new(0.45, 0.85, 0.45), rc * CFrame.new(2.2, 5.75, 0.15) * CFrame.Angles(math.rad(-16), math.rad(-28), math.rad(-20)), purpleNeon, M.Neon)

	local glow = Instance.new("PointLight")
	glow.Name = "RockGlow"
	glow.Color = purpleNeon
	glow.Brightness = 1.05
	glow.Range = 14
	glow.Parent = crownSpire

	local console = buildRockCoreAnchor(model, o, -0.85, 2.35, 2.2)
	return belt, console, 7.6
end

local BUILDERS: { [number]: (Model, Model, CFrame) -> (BasePart, BasePart, number) } = {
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

	local rockBody = Instance.new("Model")
	rockBody.Name = "RockBody"
	rockBody.Parent = model

	local builder = BUILDERS[cfg.Level] or buildLevel1
	local _belt, console, labelY = builder(model, rockBody, originCf)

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

	addImpactParticles(console, cfg)
	addStrengthBillboard(model, originCf, labelY, cfg)
	addTrainPrompt(console, cfg)

	return model
end

return TrainingConfig
