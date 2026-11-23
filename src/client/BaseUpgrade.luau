--!strict
-- Client-side Base / Pen Upgrade ("Upgrade Pen") UI, bouncing red "!" indicator, owner-only sign visibility, and ~1.5s building FX:
-- 1) Owner-only clickable minimalist SurfaceGui in PlayerGui adorneed to Plot_X/UpgradePenSign/BoardFace.
-- 2) Owner-only small bouncing red "!" BillboardGui above the sign — visible ONLY when Cash >= next level price (and not MAX).
-- 3) Hides physical 3D UpgradePenSign models (and any SurfaceGui/BillboardGui on them) on all plots not owned by LocalPlayer.
-- 4) ~1.5s candy building FX (fluffy SmoothPlastic smoke puffs + smoke & gold spark emitters) along fences & new back section.
-- ZERO external rbxassetid:// assets.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BaseUpgradeConfig = require(Shared:WaitForChild("BaseUpgradeConfig"))
local CandyNotify = require(script.Parent.CandyNotify)

local BaseUpgradeClient = {}

local rng = Random.new()

local COLOR_BG_TOP = Color3.fromRGB(30, 38, 61) -- #1E263D
local COLOR_BG_BOTTOM = Color3.fromRGB(17, 22, 36) -- #111624
local COLOR_BORDER = Color3.fromRGB(76, 98, 148)
local COLOR_PILL_BG = Color3.fromRGB(14, 19, 32)
local COLOR_PILL_BORDER = Color3.fromRGB(48, 62, 96)
local COLOR_TITLE = Color3.fromRGB(255, 255, 255)
local COLOR_LEVEL_GREEN = Color3.fromRGB(77, 255, 94) -- #4DFF5E
local COLOR_GOLD = Color3.fromRGB(255, 212, 59) -- #FFD43B
local COLOR_CASH_AFFORD_TOP = Color3.fromRGB(61, 255, 91) -- #3DFF5B
local COLOR_CASH_AFFORD_BOT = Color3.fromRGB(30, 199, 57) -- #1EC739
local COLOR_CASH_AFFORD_BEVEL = Color3.fromRGB(14, 122, 34)
local COLOR_CASH_CANT_TOP = Color3.fromRGB(255, 71, 87) -- #FF4757
local COLOR_CASH_CANT_BOT = Color3.fromRGB(217, 30, 42) -- #D91E2A
local COLOR_CASH_CANT_BEVEL = Color3.fromRGB(138, 16, 26)
local COLOR_EXCLAMATION_RED = Color3.fromRGB(255, 56, 68)
local COLOR_STROKE = Color3.fromRGB(8, 10, 18)

local GRADIENT_CASH_AFFORD = ColorSequence.new(COLOR_CASH_AFFORD_TOP, COLOR_CASH_AFFORD_BOT)
local GRADIENT_CASH_CANT = ColorSequence.new(COLOR_CASH_CANT_TOP, COLOR_CASH_CANT_BOT)

-- Building Smoke & Sparkles FX (~1.5s) -----------------------------------------

local function playPenBuildFX(plot: Model, oldLevel: number, newLevel: number, isOwner: boolean)
	local originAnchor = plot:FindFirstChild("OriginAnchor")
	if not (originAnchor and originAnchor:IsA("BasePart")) then
		return
	end

	local o = originAnchor.CFrame
	local oldCfg = BaseUpgradeConfig.Get(oldLevel)
	local newCfg = BaseUpgradeConfig.Get(newLevel)
	local half = BaseUpgradeConfig.BASE_WIDTH * 0.5
	local floorTop = BaseUpgradeConfig.PLOT_FLOOR_TOP
	local oldBackZ = half + oldCfg.ExtraLength
	local newBackZ = half + newCfg.ExtraLength
	local midNewZ = (oldBackZ + newBackZ) * 0.5
	local addedDepth = math.max(6, newBackZ - oldBackZ)

	local fxFolder = Instance.new("Folder")
	fxFolder.Name = "PenUpgradeBuildFX"
	fxFolder.Parent = workspace

	-- Emitter hosts positioned along the back extension and both side fences
	local hostSpecs = {
		{ cf = o * CFrame.new(0, floorTop + 1.8, midNewZ), size = Vector3.new(BaseUpgradeConfig.BASE_WIDTH - 2, 2.2, addedDepth + 2) },
		{ cf = o * CFrame.new(-half, floorTop + 2.0, newCfg.ExtraLength * 0.5), size = Vector3.new(2.2, 2.4, BaseUpgradeConfig.BASE_LENGTH + newCfg.ExtraLength) },
		{ cf = o * CFrame.new(half, floorTop + 2.0, newCfg.ExtraLength * 0.5), size = Vector3.new(2.2, 2.4, BaseUpgradeConfig.BASE_LENGTH + newCfg.ExtraLength) },
	}

	local emitters: { ParticleEmitter } = {}

	for idx, spec in hostSpecs do
		local host = Instance.new("Part")
		host.Name = "BuildFXHost_" .. tostring(idx)
		host.Size = spec.size
		host.CFrame = spec.cf
		host.Anchored = true
		host.CanCollide = false
		host.CanQuery = false
		host.CanTouch = false
		host.CastShadow = false
		host.Transparency = 1
		host.Parent = fxFolder

		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "BuildSmoke"
		smoke.Rate = if idx == 1 then 42 else 24
		smoke.Lifetime = NumberRange.new(0.7, 1.3)
		smoke.Speed = NumberRange.new(2.2, 5.8)
		smoke.SpreadAngle = Vector2.new(180, 180)
		smoke.Drag = 2.4
		smoke.Acceleration = Vector3.new(0, 4.2, 0)
		smoke.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(252, 253, 255)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(228, 234, 245)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(205, 214, 228)),
		})
		smoke.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(0.35, 2.6),
			NumberSequenceKeypoint.new(1, 3.6),
		})
		smoke.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.28),
			NumberSequenceKeypoint.new(0.65, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		smoke.Parent = host
		table.insert(emitters, smoke)

		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "BuildGoldSparks"
		sparks.Rate = if idx == 1 then 34 else 18
		sparks.Lifetime = NumberRange.new(0.4, 0.8)
		sparks.Speed = NumberRange.new(8, 17)
		sparks.SpreadAngle = Vector2.new(140, 140)
		sparks.Drag = 2.0
		sparks.Acceleration = Vector3.new(0, -22, 0)
		sparks.LightEmission = 0.95
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 250, 165)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 212, 59)),
			ColorSequenceKeypoint.new(1, newCfg.AccentColor),
		})
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.48),
			NumberSequenceKeypoint.new(0.6, 0.25),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = host
		table.insert(emitters, sparks)
	end

	-- Fluffy candy SmoothPlastic smoke balls popping along the perimeter and extended back section
	local puffColors = {
		Color3.fromRGB(252, 253, 255),
		Color3.fromRGB(238, 242, 250),
		Color3.fromRGB(224, 230, 242),
	}

	local function spawnPuffAtLocal(localX: number, localY: number, localZ: number, delaySec: number)
		task.delay(delaySec, function()
			if not fxFolder.Parent then
				return
			end
			local puff = Instance.new("Part")
			puff.Name = "PenSmokePuff"
			puff.Shape = Enum.PartType.Ball
			puff.Material = Enum.Material.SmoothPlastic
			puff.Color = puffColors[rng:NextInteger(1, #puffColors)]
			puff.Anchored = true
			puff.CanCollide = false
			puff.CanQuery = false
			puff.CanTouch = false
			puff.CastShadow = false

			local startSize = rng:NextNumber(0.65, 1.1)
			local peakSize = rng:NextNumber(2.8, 4.8)
			local startPos = (o * CFrame.new(localX, floorTop + localY, localZ)).Position
			local driftPos = startPos + Vector3.new(rng:NextNumber(-1.4, 1.4), rng:NextNumber(2.2, 4.2), rng:NextNumber(-1.4, 1.4))

			puff.Size = Vector3.new(startSize, startSize, startSize)
			puff.Position = startPos
			puff.Transparency = 0.04
			puff.Parent = fxFolder

			local growTime = rng:NextNumber(0.24, 0.42)
			TweenService:Create(
				puff,
				TweenInfo.new(growTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{
					Size = Vector3.new(peakSize, peakSize, peakSize),
					Position = startPos:Lerp(driftPos, 0.4),
				}
			):Play()

			local fadeDelay = math.max(0.4, 1.25 - delaySec + rng:NextNumber(-0.1, 0.25))
			task.delay(fadeDelay, function()
				if not puff.Parent then
					return
				end
				local outTween = TweenService:Create(
					puff,
					TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
					{
						Size = Vector3.new(0.25, 0.25, 0.25),
						Position = driftPos,
						Transparency = 1,
					}
				)
				outTween:Play()
				outTween.Completed:Once(function()
					if puff.Parent then
						puff:Destroy()
					end
				end)
			end)
		end)
	end

	-- Back extension zone puffs (dense fluffy cloud)
	for i = 1, 16 do
		local lx = rng:NextNumber(-half, half)
		local lz = rng:NextNumber(oldBackZ - 2, newBackZ + 1.5)
		local ly = rng:NextNumber(0.8, 3.6)
		spawnPuffAtLocal(lx, ly, lz, (i - 1) * 0.045)
	end
	-- Side fence puffs along left & right edges
	for i = 1, 12 do
		local side = if i % 2 == 0 then -half else half
		local lz = rng:NextNumber(-half + 2, newBackZ)
		local ly = rng:NextNumber(0.8, 3.2)
		spawnPuffAtLocal(side + rng:NextNumber(-1.2, 1.2), ly, lz, 0.06 + (i - 1) * 0.055)
	end

	-- Stop continuous emission at ~1.35s and fire final celebratory sparkle burst
	task.delay(1.35, function()
		for _, em in emitters do
			if em.Parent then
				em.Enabled = false
				if em.Name == "BuildGoldSparks" then
					em:Emit(28)
				end
			end
		end

		if isOwner then
			CandyNotify.Show(
				string.format(
					'🏡 Pen Upgraded to <font color="#FFD43B">Level %d</font>! (<font color="#52FF7A">Max %d Gobblers</font>) 🎉',
					newCfg.Level,
					newCfg.MaxGobblers
				)
			)
		end
	end)

	-- Clean up FX folder after all particles & puffs fade cleanly
	task.delay(3.0, function()
		if fxFolder.Parent then
			fxFolder:Destroy()
		end
	end)
end

-- SurfaceGui Sign UI & Floating Red "!" ----------------------------------------

type SignUI = {
	Gui: SurfaceGui,
	LevelBar: Frame,
	LevelLabel: TextLabel,
	CashBtn: TextButton,
	CashGrad: UIGradient,
	CashLabel: TextLabel,
	ExclamationGui: BillboardGui,
	Shaking: boolean,
}

local function addStroke(parent: Instance, thickness: number, color: Color3?, borderMode: boolean?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or COLOR_STROKE
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	if borderMode then
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	stroke.Parent = parent
	return stroke
end

local function addCorner(parent: Instance, radius: UDim): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
	return c
end

local function addGradient(parent: Instance, colorSeq: ColorSequence, rotation: number?): UIGradient
	local grad = Instance.new("UIGradient")
	grad.Color = colorSeq
	grad.Rotation = rotation or 90
	grad.Parent = parent
	return grad
end

local function buildSignUI(playerGui: PlayerGui): SignUI
	local gui = Instance.new("SurfaceGui")
	gui.Name = "BaseUpgradeSignGui"
	gui.Face = Enum.NormalId.Front
	gui.Active = true
	gui.Enabled = false
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.MaxDistance = 90
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 100
	gui.ResetOnSpawn = false
	gui.ClipsDescendants = true
	gui.Parent = playerGui

	local root = Instance.new("Frame")
	root.Name = "Card"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.new(1, -8, 1, -8)
	root.BackgroundColor3 = Color3.new(1, 1, 1)
	root.BorderSizePixel = 0
	root.Parent = gui
	addCorner(root, UDim.new(0, 14))
	addGradient(root, ColorSequence.new(COLOR_BG_TOP, COLOR_BG_BOTTOM), 90)
	addStroke(root, 5, COLOR_BORDER, true)

	-- Bold white title at top: "Upgrade Pen"
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 6)
	title.Size = UDim2.new(0.96, 0, 0, 70)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.Text = "Upgrade Pen"
	title.TextColor3 = COLOR_TITLE
	title.TextScaled = true
	title.Parent = root
	addStroke(title, 6, COLOR_STROKE, false)

	-- Vivid level bar: "Level 1 > Level 2" or "MAX LEVEL"
	local levelBar = Instance.new("Frame")
	levelBar.Name = "LevelBar"
	levelBar.AnchorPoint = Vector2.new(0.5, 0)
	levelBar.Position = UDim2.new(0.5, 0, 0, 80)
	levelBar.Size = UDim2.new(0.93, 0, 0, 76)
	levelBar.BackgroundColor3 = COLOR_PILL_BG
	levelBar.BorderSizePixel = 0
	levelBar.Parent = root
	addCorner(levelBar, UDim.new(0, 14))
	addStroke(levelBar, 4, COLOR_PILL_BORDER, true)

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	levelLabel.Position = UDim2.fromScale(0.5, 0.5)
	levelLabel.Size = UDim2.new(0.95, 0, 0.88, 0)
	levelLabel.BackgroundTransparency = 1
	levelLabel.Font = Enum.Font.FredokaOne
	levelLabel.Text = "Level 1 > Level 2"
	levelLabel.TextColor3 = COLOR_LEVEL_GREEN
	levelLabel.TextScaled = true
	levelLabel.Parent = levelBar
	addStroke(levelLabel, 6, COLOR_STROKE, false)

	-- Chunky 3D beveled bottom Cash button (dark bottom lip + raised gradient face + glossy top highlight)
	local cashBtn = Instance.new("TextButton")
	cashBtn.Name = "CashButton"
	cashBtn.AnchorPoint = Vector2.new(0.5, 1)
	cashBtn.Position = UDim2.new(0.5, 0, 1, -12)
	cashBtn.Size = UDim2.new(0.93, 0, 0, 122)
	cashBtn.BackgroundColor3 = COLOR_CASH_CANT_BEVEL
	cashBtn.BorderSizePixel = 0
	cashBtn.AutoButtonColor = false
	cashBtn.Text = ""
	cashBtn.Parent = root
	addCorner(cashBtn, UDim.new(0, 16))
	addStroke(cashBtn, 5, COLOR_STROKE, true)

	local cashFace = Instance.new("Frame")
	cashFace.Name = "Face"
	cashFace.Position = UDim2.fromOffset(0, 0)
	cashFace.Size = UDim2.new(1, 0, 1, -12)
	cashFace.BackgroundColor3 = Color3.new(1, 1, 1)
	cashFace.BorderSizePixel = 0
	cashFace.Active = false
	cashFace.Parent = cashBtn
	addCorner(cashFace, UDim.new(0, 14))
	local cashGrad = addGradient(cashFace, GRADIENT_CASH_CANT, 90)

	local cashShine = Instance.new("Frame")
	cashShine.Name = "Gloss"
	cashShine.AnchorPoint = Vector2.new(0.5, 0)
	cashShine.Position = UDim2.new(0.5, 0, 0, 5)
	cashShine.Size = UDim2.new(0.94, 0, 0, 14)
	cashShine.BackgroundColor3 = Color3.new(1, 1, 1)
	cashShine.BackgroundTransparency = 0.76
	cashShine.BorderSizePixel = 0
	cashShine.Active = false
	cashShine.Parent = cashFace
	addCorner(cashShine, UDim.new(0, 7))

	local cashLabel = Instance.new("TextLabel")
	cashLabel.Name = "PriceText"
	cashLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	cashLabel.Position = UDim2.fromScale(0.5, 0.5)
	cashLabel.Size = UDim2.new(0.94, 0, 0.86, 0)
	cashLabel.BackgroundTransparency = 1
	cashLabel.Font = Enum.Font.FredokaOne
	cashLabel.Text = "$3.5K"
	cashLabel.TextColor3 = Color3.new(1, 1, 1)
	cashLabel.TextScaled = true
	cashLabel.ZIndex = 2
	cashLabel.Parent = cashFace
	addStroke(cashLabel, 6, COLOR_STROKE, false)

	cashBtn.MouseButton1Down:Connect(function()
		cashFace.Position = UDim2.fromOffset(0, 6)
	end)
	cashBtn.MouseButton1Up:Connect(function()
		cashFace.Position = UDim2.fromOffset(0, 0)
	end)
	cashBtn.MouseLeave:Connect(function()
		cashFace.Position = UDim2.fromOffset(0, 0)
	end)

	-- Owner-only small, clean bouncing red "!" BillboardGui above the sign
	local exclGui = Instance.new("BillboardGui")
	exclGui.Name = "UpgradePenExclamation"
	exclGui.Size = UDim2.fromOffset(38, 46)
	exclGui.StudsOffsetWorldSpace = Vector3.new(0, 2.55, 0)
	exclGui.AlwaysOnTop = false
	exclGui.MaxDistance = 140
	exclGui.ResetOnSpawn = false
	exclGui.Enabled = false
	exclGui.Parent = playerGui

	local exclLabel = Instance.new("TextLabel")
	exclLabel.Name = "ExclamationMark"
	exclLabel.Size = UDim2.fromScale(1, 1)
	exclLabel.BackgroundTransparency = 1
	exclLabel.Font = Enum.Font.FredokaOne
	exclLabel.Text = "!"
	exclLabel.TextColor3 = COLOR_EXCLAMATION_RED
	exclLabel.TextScaled = true
	exclLabel.Parent = exclGui
	addStroke(exclLabel, 5, COLOR_STROKE, false)

	return {
		Gui = gui,
		LevelBar = levelBar,
		LevelLabel = levelLabel,
		CashBtn = cashBtn,
		CashGrad = cashGrad,
		CashLabel = cashLabel,
		ExclamationGui = exclGui,
		Shaking = false,
	}
end

local function shakeButton(ui: SignUI)
	if ui.Shaking then
		return
	end
	ui.Shaking = true
	local btn = ui.CashBtn
	local basePos = UDim2.new(0.5, 0, 1, -12)
	local offsets = { -10, 10, -7, 7, -4, 0 }
	task.spawn(function()
		for _, dx in offsets do
			if not btn.Parent then
				break
			end
			btn.Position = UDim2.new(basePos.X.Scale, dx, basePos.Y.Scale, basePos.Y.Offset)
			task.wait(0.035)
		end
		if btn.Parent then
			btn.Position = basePos
		end
		ui.Shaking = false
	end)
end

function BaseUpgradeClient.Init()
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local upgradeRemote = remotes:WaitForChild("UpgradeBase") :: RemoteEvent
	local upgradedRemote = remotes:WaitForChild("BaseUpgraded") :: RemoteEvent

	local ui = buildSignUI(playerGui)
	local ownedPlot: Model? = nil
	local cashValue: NumberValue? = nil

	local function getCurrentCash(): number
		return if cashValue then cashValue.Value else 0
	end

	local function getCurrentLevel(): number
		local raw = localPlayer:GetAttribute("BaseLevel")
		if type(raw) == "number" then
			return math.clamp(math.floor(raw), 1, BaseUpgradeConfig.MAX_LEVEL)
		end
		if ownedPlot then
			local pRaw = ownedPlot:GetAttribute("BaseLevel")
			if type(pRaw) == "number" then
				return math.clamp(math.floor(pRaw), 1, BaseUpgradeConfig.MAX_LEVEL)
			end
		end
		return 1
	end

	local watchedSigns: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

	local function updateSignVisibility(plot: Model)
		local sign = plot:FindFirstChild("UpgradePenSign")
		if not sign then
			return
		end
		local isOwn = plot:GetAttribute("OwnerUserId") == localPlayer.UserId

		local function applyToDescendant(desc: Instance)
			if desc:IsA("BasePart") then
				if isOwn then
					desc.Transparency = 0
					desc.CanCollide = true
					desc.CanQuery = true
					desc.CanTouch = true
				else
					desc.Transparency = 1
					desc.CanCollide = false
					desc.CanQuery = false
					desc.CanTouch = false
				end
			elseif desc:IsA("SurfaceGui") or desc:IsA("BillboardGui") then
				desc.Enabled = isOwn
			end
		end

		for _, desc in sign:GetDescendants() do
			applyToDescendant(desc)
		end

		if not watchedSigns[sign] then
			watchedSigns[sign] = true
			sign.DescendantAdded:Connect(function()
				updateSignVisibility(plot)
			end)
		end
	end

	local function refreshSign()
		if not ownedPlot or not ownedPlot.Parent then
			ui.Gui.Adornee = nil
			ui.Gui.Enabled = false
			ui.ExclamationGui.Adornee = nil
			ui.ExclamationGui.Enabled = false
			return
		end

		updateSignVisibility(ownedPlot)

		local sign = ownedPlot:FindFirstChild("UpgradePenSign")
		local boardFace = sign and sign:FindFirstChild("BoardFace")
		if not (boardFace and boardFace:IsA("BasePart")) then
			ui.Gui.Adornee = nil
			ui.Gui.Enabled = false
			ui.ExclamationGui.Adornee = nil
			ui.ExclamationGui.Enabled = false
			return
		end

		ui.Gui.Adornee = boardFace
		ui.Gui.Enabled = true
		ui.ExclamationGui.Adornee = boardFace

		local level = getCurrentLevel()
		local nextCfg = BaseUpgradeConfig.GetNext(level)
		local isUpgrading = ownedPlot:GetAttribute("IsUpgrading") == true

		if not nextCfg then
			ui.LevelLabel.Text = "MAX LEVEL"
			ui.LevelLabel.TextColor3 = COLOR_GOLD
			ui.LevelBar.Position = UDim2.new(0.5, 0, 0, 128)
			ui.LevelBar.Size = UDim2.new(0.93, 0, 0, 96)
			ui.CashBtn.Visible = false
			ui.ExclamationGui.Enabled = false
			return
		end

		ui.LevelLabel.Text = string.format("Level %d > Level %d", level, nextCfg.Level)
		ui.LevelLabel.TextColor3 = COLOR_LEVEL_GREEN
		ui.LevelBar.Position = UDim2.new(0.5, 0, 0, 80)
		ui.LevelBar.Size = UDim2.new(0.93, 0, 0, 76)
		ui.CashBtn.Visible = true
		ui.CashLabel.Text = BaseUpgradeConfig.FormatCash(nextCfg.Price)

		local canAfford = getCurrentCash() >= nextCfg.Price
		ui.CashGrad.Color = if canAfford then GRADIENT_CASH_AFFORD else GRADIENT_CASH_CANT
		ui.CashBtn.BackgroundColor3 = if canAfford then COLOR_CASH_AFFORD_BEVEL else COLOR_CASH_CANT_BEVEL

		-- Red "!" visible ONLY to owner AND ONLY when affordable & not upgrading
		ui.ExclamationGui.Enabled = canAfford and (not isUpgrading)
	end

	-- Gentle vertical bounce for the red "!" when visible
	RunService.RenderStepped:Connect(function()
		if ui.ExclamationGui.Enabled then
			local bobY = 2.55 + math.sin(os.clock() * 4.5) * 0.22
			ui.ExclamationGui.StudsOffsetWorldSpace = Vector3.new(0, bobY, 0)
		end
	end)

	-- Click handler on SurfaceGui Cash button
	ui.CashBtn.Activated:Connect(function()
		if not ownedPlot or ownedPlot:GetAttribute("IsUpgrading") == true then
			return
		end
		local level = getCurrentLevel()
		local nextCfg = BaseUpgradeConfig.GetNext(level)
		if not nextCfg then
			return
		end
		local cash = getCurrentCash()
		if cash < nextCfg.Price then
			local missing = math.max(1, math.ceil(nextCfg.Price - cash))
			shakeButton(ui)
			CandyNotify.Show(
				string.format('💸 Need <font color="#FF5A68">%s</font> more Cash!', BaseUpgradeConfig.FormatCash(missing))
			)
			return
		end
		upgradeRemote:FireServer()
	end)

	-- Track Cash changes
	task.spawn(function()
		local leaderstats = localPlayer:WaitForChild("leaderstats", 30)
		if not leaderstats then
			return
		end
		local cash = leaderstats:WaitForChild("Cash", 30)
		if cash and cash:IsA("NumberValue") then
			cashValue = cash
			cash.Changed:Connect(refreshSign)
			refreshSign()
		end
	end)

	localPlayer:GetAttributeChangedSignal("BaseLevel"):Connect(refreshSign)

	-- Track all plots for owner-only sign visibility & ownedPlot binding
	local function bindPlot(plot: Instance)
		if not plot:IsA("Model") then
			return
		end
		local function onPlotUpdated()
			updateSignVisibility(plot)
			if plot:GetAttribute("OwnerUserId") == localPlayer.UserId then
				ownedPlot = plot
				refreshSign()
			elseif ownedPlot == plot then
				ownedPlot = nil
				refreshSign()
			end
		end

		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(onPlotUpdated)
		plot:GetAttributeChangedSignal("BaseLevel"):Connect(onPlotUpdated)
		plot:GetAttributeChangedSignal("IsUpgrading"):Connect(onPlotUpdated)
		plot.ChildAdded:Connect(function(child)
			if child.Name == "UpgradePenSign" then
				onPlotUpdated()
			end
		end)
		onPlotUpdated()
	end

	task.spawn(function()
		local plotsFolder = workspace:WaitForChild("PlotSpawns")
		plotsFolder.ChildAdded:Connect(bindPlot)
		for _, child in plotsFolder:GetChildren() do
			bindPlot(child)
		end
	end)

	-- Play ~1.5s smoke & sparkle build FX for all clients
	upgradedRemote.OnClientEvent:Connect(function(upgradedPlayer: any, plot: any, oldLevel: any, newLevel: any)
		if typeof(plot) ~= "Instance" or not plot:IsA("Model") then
			return
		end
		if type(oldLevel) ~= "number" or type(newLevel) ~= "number" then
			return
		end
		local isOwner = upgradedPlayer == localPlayer
		if isOwner then
			refreshSign()
		end
		playPenBuildFX(plot, oldLevel, newLevel, isOwner)
	end)
end

return BaseUpgradeClient
