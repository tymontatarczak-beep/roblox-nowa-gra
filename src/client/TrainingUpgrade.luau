--!strict
-- Client-side Training Treadmill Upgrade UI & 2.0s candy build animation:
-- 1) Owner-only clickable SurfaceGui in PlayerGui adorneed to UpgradeSign/BoardFace.
-- 2) Live Cash affordability coloring (green / red + shake), Robux Skip toast, MAX LEVEL state.
-- 3) 2.0s upgrade animation: 0.0-1.4s fluffy SmoothPlastic smoke + sparks + old treadmill shake/shrink,
--    1.4-2.0s new treadmill springs from 0.15x to 1.0x via ScaleTo + level-colored spark burst + toast.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ShopConfig = require(Shared:WaitForChild("ShopConfig"))
local TrainingConfig = require(Shared:WaitForChild("TrainingConfig"))
local CandyNotify = require(script.Parent.CandyNotify)
local UISounds = require(script.Parent.UISounds)

local TrainingUpgrade = {}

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
local COLOR_ROBUX_TOP = Color3.fromRGB(192, 75, 255) -- #C04BFF
local COLOR_ROBUX_BOT = Color3.fromRGB(138, 31, 224) -- #8A1FE0
local COLOR_ROBUX_BEVEL = Color3.fromRGB(82, 16, 146)
local COLOR_STROKE = Color3.fromRGB(8, 10, 18)

local GRADIENT_CASH_AFFORD = ColorSequence.new(COLOR_CASH_AFFORD_TOP, COLOR_CASH_AFFORD_BOT)
local GRADIENT_CASH_CANT = ColorSequence.new(COLOR_CASH_CANT_TOP, COLOR_CASH_CANT_BOT)
local GRADIENT_ROBUX = ColorSequence.new(COLOR_ROBUX_TOP, COLOR_ROBUX_BOT)

-- Visual Build Animation -------------------------------------------------------

local function spawnSmokePuffs(originCf: CFrame)
	local folder = Instance.new("Folder")
	folder.Name = "TreadmillBuildFX"
	folder.Parent = workspace

	-- Particle emitter host (white smoke + yellow building sparks)
	local host = Instance.new("Part")
	host.Name = "SmokeEmitterHost"
	host.Size = Vector3.new(4.5, 2.0, 6.0)
	host.CFrame = originCf * CFrame.new(0, 1.8, 0)
	host.Anchored = true
	host.CanCollide = false
	host.CanQuery = false
	host.CanTouch = false
	host.Transparency = 1
	host.Parent = folder

	local smokeEmitter = Instance.new("ParticleEmitter")
	smokeEmitter.Name = "BuildSmoke"
	smokeEmitter.Rate = 48
	smokeEmitter.Lifetime = NumberRange.new(0.75, 1.35)
	smokeEmitter.Speed = NumberRange.new(2.5, 6.5)
	smokeEmitter.SpreadAngle = Vector2.new(180, 180)
	smokeEmitter.Drag = 2.4
	smokeEmitter.Acceleration = Vector3.new(0, 4.5, 0)
	smokeEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(250, 252, 255)),
		ColorSequenceKeypoint.new(0.6, Color3.fromRGB(224, 230, 240)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 208, 222)),
	})
	smokeEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.35, 2.4),
		NumberSequenceKeypoint.new(1, 3.2),
	})
	smokeEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.6, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	smokeEmitter.Parent = host

	local buildSparks = Instance.new("ParticleEmitter")
	buildSparks.Name = "BuildSparks"
	buildSparks.Rate = 40
	buildSparks.Lifetime = NumberRange.new(0.35, 0.7)
	buildSparks.Speed = NumberRange.new(9, 18)
	buildSparks.SpreadAngle = Vector2.new(120, 120)
	buildSparks.Drag = 2.0
	buildSparks.Acceleration = Vector3.new(0, -24, 0)
	buildSparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 244, 132)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 202, 56)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 148, 36)),
	})
	buildSparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.46),
		NumberSequenceKeypoint.new(0.6, 0.24),
		NumberSequenceKeypoint.new(1, 0),
	})
	buildSparks.LightEmission = 0.85
	buildSparks.Parent = host

	-- Fluffy candy SmoothPlastic smoke balls popping, expanding, drifting & vanishing
	local puffColors = {
		Color3.fromRGB(248, 250, 255),
		Color3.fromRGB(234, 238, 246),
		Color3.fromRGB(218, 224, 236),
	}

	local function spawnOnePuff(delaySec: number)
		task.delay(delaySec, function()
			if not folder.Parent then
				return
			end
			local puff = Instance.new("Part")
			puff.Name = "SmokePuff"
			puff.Shape = Enum.PartType.Ball
			puff.Material = Enum.Material.SmoothPlastic
			puff.Color = puffColors[rng:NextInteger(1, #puffColors)]
			puff.Anchored = true
			puff.CanCollide = false
			puff.CanQuery = false
			puff.CanTouch = false
			puff.CastShadow = false

			local startSize = rng:NextNumber(0.5, 0.9)
			local peakSize = rng:NextNumber(2.2, 3.8)
			local ox = rng:NextNumber(-2.9, 2.9)
			local oy = rng:NextNumber(0.7, 3.2)
			local oz = rng:NextNumber(-3.4, 3.4)
			local startPos = (originCf * CFrame.new(ox, oy, oz)).Position
			local driftPos = startPos + Vector3.new(rng:NextNumber(-1.0, 1.0), rng:NextNumber(1.6, 3.2), rng:NextNumber(-1.0, 1.0))

			puff.Size = Vector3.new(startSize, startSize, startSize)
			puff.Position = startPos
			puff.Transparency = 0.05
			puff.Parent = folder

			local growTime = rng:NextNumber(0.28, 0.45)
			local growTween = TweenService:Create(
				puff,
				TweenInfo.new(growTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{
					Size = Vector3.new(peakSize, peakSize, peakSize),
					Position = startPos:Lerp(driftPos, 0.4),
				}
			)
			growTween:Play()

			local fadeStart = math.max(0.45, 1.35 - delaySec + rng:NextNumber(-0.1, 0.25))
			task.delay(fadeStart, function()
				if not puff.Parent then
					return
				end
				local outTween = TweenService:Create(
					puff,
					TweenInfo.new(0.48, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
					{
						Size = Vector3.new(0.2, 0.2, 0.2),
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

	-- Initial dense burst (0.0s - 0.15s) + sustained cloud (0.2s - 1.1s)
	for i = 1, 10 do
		spawnOnePuff((i - 1) * 0.015)
	end
	for i = 1, 12 do
		spawnOnePuff(0.2 + (i - 1) * 0.08)
	end

	-- Stop continuous emission as the new treadmill emerges (1.38s)
	task.delay(1.38, function()
		if smokeEmitter.Parent then
			smokeEmitter.Enabled = false
		end
		if buildSparks.Parent then
			buildSparks.Enabled = false
		end
	end)

	-- Clean up FX folder after all particles & puffs fade
	task.delay(3.2, function()
		if folder.Parent then
			folder:Destroy()
		end
	end)
end

local function emitFinishSparks(originCf: CFrame, sparkColor: Color3, isOwner: boolean)
	local fxFolder = Instance.new("Folder")
	fxFolder.Name = "UpgradeCelebrationFX"
	fxFolder.Parent = workspace

	local centerCf = originCf * CFrame.new(0, 2.4, -0.85)

	-- Brief candy starburst flash sphere expanding & vanishing
	local flashOrb = Instance.new("Part")
	flashOrb.Name = "UpgradeFlashOrb"
	flashOrb.Shape = Enum.PartType.Ball
	flashOrb.Material = Enum.Material.Neon
	flashOrb.Color = sparkColor:Lerp(Color3.new(1, 1, 1), 0.45)
	flashOrb.Size = Vector3.new(1.4, 1.4, 1.4)
	flashOrb.CFrame = centerCf
	flashOrb.Anchored = true
	flashOrb.CanCollide = false
	flashOrb.CanQuery = false
	flashOrb.CanTouch = false
	flashOrb.CastShadow = false
	flashOrb.Transparency = 0.25
	flashOrb.Parent = fxFolder

	TweenService:Create(
		flashOrb,
		TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(10.5, 10.5, 10.5), Transparency = 1 }
	):Play()

	local host = Instance.new("Part")
	host.Name = "UpgradeFinishSparks"
	host.Size = Vector3.new(4.2, 2.2, 4.2)
	host.CFrame = centerCf
	host.Anchored = true
	host.CanCollide = false
	host.CanQuery = false
	host.CanTouch = false
	host.Transparency = 1
	host.Parent = fxFolder

	-- Bright level-colored starburst sparkles
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Lifetime = NumberRange.new(0.45, 0.9)
	emitter.Speed = NumberRange.new(13, 25)
	emitter.SpreadAngle = Vector2.new(165, 165)
	emitter.Drag = 2.2
	emitter.Acceleration = Vector3.new(0, -20, 0)
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.35, sparkColor),
		ColorSequenceKeypoint.new(1, sparkColor:Lerp(Color3.fromRGB(255, 255, 255), 0.25)),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.62),
		NumberSequenceKeypoint.new(0.55, 0.34),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.LightEmission = 0.9
	emitter.Parent = host
	emitter:Emit(48)

	-- Colorful candy confetti burst
	local confettiColors = {
		Color3.fromRGB(255, 88, 198),
		Color3.fromRGB(255, 224, 68),
		Color3.fromRGB(68, 240, 255),
		Color3.fromRGB(92, 255, 134),
		Color3.fromRGB(196, 102, 255),
	}
	for _, c in confettiColors do
		local confetti = Instance.new("ParticleEmitter")
		confetti.Enabled = false
		confetti.Lifetime = NumberRange.new(0.7, 1.3)
		confetti.Speed = NumberRange.new(11, 22)
		confetti.SpreadAngle = Vector2.new(85, 85)
		confetti.EmissionDirection = Enum.NormalId.Top
		confetti.Drag = 2.6
		confetti.Acceleration = Vector3.new(0, -18, 0)
		confetti.RotSpeed = NumberRange.new(-320, 320)
		confetti.Rotation = NumberRange.new(0, 360)
		confetti.Color = ColorSequence.new(c)
		confetti.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.36),
			NumberSequenceKeypoint.new(0.75, 0.32),
			NumberSequenceKeypoint.new(1, 0),
		})
		confetti.LightEmission = 0.25
		confetti.Parent = host
		confetti:Emit(10)
	end

	if isOwner then
		UISounds.PlayUpgradeCelebration()
	end

	task.delay(1.6, function()
		if fxFolder.Parent then
			fxFolder:Destroy()
		end
	end)
end

local function playBuildAnimation(station: Model, newLevel: number, isOwner: boolean)
	local anchor = station:FindFirstChild("OriginAnchor")
	local originCf = if anchor and anchor:IsA("BasePart")
		then anchor.CFrame
		elseif station.PrimaryPart then station.PrimaryPart.CFrame
		else nil
	if not originCf then
		return
	end

	-- 0.0s - 1.4s: Dense smoke cloud + old treadmill shakes and shrinks to zero
	spawnSmokePuffs(originCf)

	local oldModel = station:FindFirstChild("TreadmillModel")
	if oldModel and oldModel:IsA("Model") then
		local shrinkElapsed = 0
		local shrinkDuration = 1.32
		local basePivot = oldModel:GetPivot()

		local shrinkConn: RBXScriptConnection? = nil
		shrinkConn = RunService.RenderStepped:Connect(function(dt: number)
			shrinkElapsed += dt
			if not oldModel.Parent or shrinkElapsed >= shrinkDuration then
				if shrinkConn then
					shrinkConn:Disconnect()
					shrinkConn = nil
				end
				return
			end

			local alpha = math.clamp(shrinkElapsed / shrinkDuration, 0, 1)
			local eased = alpha * alpha
			local scale = math.max(0.05, 1.0 - eased * 0.95)
			local shakeAmp = 0.18 * (1 - alpha * 0.5)
			local jitter = Vector3.new(
				rng:NextNumber(-shakeAmp, shakeAmp),
				rng:NextNumber(0, shakeAmp * 0.4),
				rng:NextNumber(-shakeAmp, shakeAmp)
			)

			pcall(function()
				oldModel:ScaleTo(scale)
				oldModel:PivotTo(basePivot * CFrame.new(jitter))
			end)
		end)
	end

	-- 1.4s - 2.0s: New treadmill emerges from 0.15x -> 1.0x with springy Back/Elastic grow
	task.delay(1.38, function()
		if not station.Parent then
			return
		end

		-- Wait briefly for the newly built server TreadmillModel to replicate
		local newModel: Model? = nil
		local waitStart = os.clock()
		while os.clock() - waitStart < 0.8 do
			local candidate = station:FindFirstChild("TreadmillModel")
			if candidate and candidate:IsA("Model") and candidate:GetAttribute("TrainingLevel") == newLevel then
				newModel = candidate
				break
			end
			task.wait(0.03)
		end

		local cfg = TrainingConfig.Get(newLevel)

		if newModel and newModel.Parent then
			pcall(function()
				newModel:ScaleTo(0.15)
			end)

			local growElapsed = 0
			local growDuration = 0.62
			local growConn: RBXScriptConnection? = nil
			growConn = RunService.RenderStepped:Connect(function(dt: number)
				growElapsed += dt
				if not newModel or not newModel.Parent then
					if growConn then
						growConn:Disconnect()
						growConn = nil
					end
					return
				end

				local alpha = math.clamp(growElapsed / growDuration, 0, 1)
				-- Springy Back-Out curve for juicy emergence from small to full size
				local eased = TweenService:GetValue(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				local scale = math.max(0.08, 0.15 + (1.0 - 0.15) * eased)

				pcall(function()
					newModel:ScaleTo(scale)
				end)

				if alpha >= 1 then
					if growConn then
						growConn:Disconnect()
						growConn = nil
					end
					pcall(function()
						newModel:ScaleTo(1.0)
					end)
					emitFinishSparks(originCf, cfg.SparkColor, isOwner)
					if isOwner then
						CandyNotify.Show(
							string.format(
								'⛏️ Upgraded to <font color="#FFD43B">Level %d</font>! (<font color="#52FF7A">+%d Base Strength</font>) 🔥',
								cfg.Level,
								cfg.BaseGain
							)
						)
					end
				end
			end)
		else
			-- Fallback if replication took too long
			emitFinishSparks(originCf, cfg.SparkColor, isOwner)
			if isOwner then
				CandyNotify.Show(
					string.format(
						'⛏️ Upgraded to <font color="#FFD43B">Level %d</font>! (<font color="#52FF7A">+%d Base Strength</font>) 🔥',
						cfg.Level,
						cfg.BaseGain
					)
				)
			end
		end
	end)
end

-- SurfaceGui Sign UI -----------------------------------------------------------

type SignUI = {
	Gui: SurfaceGui,
	LevelBar: Frame,
	LevelLabel: TextLabel,
	ButtonsRow: Frame,
	CashBtn: TextButton,
	CashGrad: UIGradient,
	CashLabel: TextLabel,
	RobuxBtn: TextButton,
	RobuxLabel: TextLabel,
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

local function buildSignSurfaceGui(playerGui: PlayerGui): SignUI
	local gui = Instance.new("SurfaceGui")
	gui.Name = "TrainingUpgradeSignGui"
	gui.Face = Enum.NormalId.Front
	gui.Active = true
	gui.Enabled = false
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.MaxDistance = 85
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

	-- Bold white title at top: "Upgrade"
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 6)
	title.Size = UDim2.new(0.96, 0, 0, 70)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.Text = "Upgrade"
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

	-- Bottom buttons container
	local buttonsRow = Instance.new("Frame")
	buttonsRow.Name = "ButtonsRow"
	buttonsRow.AnchorPoint = Vector2.new(0.5, 1)
	buttonsRow.Position = UDim2.new(0.5, 0, 1, -12)
	buttonsRow.Size = UDim2.new(0.93, 0, 0, 122)
	buttonsRow.BackgroundTransparency = 1
	buttonsRow.BorderSizePixel = 0
	buttonsRow.Parent = root

	-- Left (~65% width): Chunky 3D beveled Cash button
	local cashBtn = Instance.new("TextButton")
	cashBtn.Name = "CashButton"
	cashBtn.AnchorPoint = Vector2.new(0, 0.5)
	cashBtn.Position = UDim2.fromScale(0, 0.5)
	cashBtn.Size = UDim2.fromScale(0.65, 1)
	cashBtn.BackgroundColor3 = COLOR_CASH_CANT_BEVEL
	cashBtn.BorderSizePixel = 0
	cashBtn.AutoButtonColor = false
	cashBtn.Text = ""
	cashBtn.Parent = buttonsRow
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
	cashShine.Size = UDim2.new(0.92, 0, 0, 14)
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
	cashLabel.Text = "$1K"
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

	-- Right (~31% width): Chunky 3D beveled purple Robux button
	local robuxBtn = Instance.new("TextButton")
	robuxBtn.Name = "RobuxButton"
	robuxBtn.AnchorPoint = Vector2.new(1, 0.5)
	robuxBtn.Position = UDim2.fromScale(1, 0.5)
	robuxBtn.Size = UDim2.fromScale(0.31, 1)
	robuxBtn.BackgroundColor3 = COLOR_ROBUX_BEVEL
	robuxBtn.BorderSizePixel = 0
	robuxBtn.AutoButtonColor = false
	robuxBtn.Text = ""
	robuxBtn.Parent = buttonsRow
	addCorner(robuxBtn, UDim.new(0, 16))
	addStroke(robuxBtn, 5, COLOR_STROKE, true)

	local robuxFace = Instance.new("Frame")
	robuxFace.Name = "Face"
	robuxFace.Position = UDim2.fromOffset(0, 0)
	robuxFace.Size = UDim2.new(1, 0, 1, -12)
	robuxFace.BackgroundColor3 = Color3.new(1, 1, 1)
	robuxFace.BorderSizePixel = 0
	robuxFace.Active = false
	robuxFace.Parent = robuxBtn
	addCorner(robuxFace, UDim.new(0, 14))
	addGradient(robuxFace, GRADIENT_ROBUX, 90)

	local robuxShine = Instance.new("Frame")
	robuxShine.Name = "Gloss"
	robuxShine.AnchorPoint = Vector2.new(0.5, 0)
	robuxShine.Position = UDim2.new(0.5, 0, 0, 5)
	robuxShine.Size = UDim2.new(0.88, 0, 0, 14)
	robuxShine.BackgroundColor3 = Color3.new(1, 1, 1)
	robuxShine.BackgroundTransparency = 0.76
	robuxShine.BorderSizePixel = 0
	robuxShine.Active = false
	robuxShine.Parent = robuxFace
	addCorner(robuxShine, UDim.new(0, 7))

	local robuxLabel = Instance.new("TextLabel")
	robuxLabel.Name = "RobuxText"
	robuxLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	robuxLabel.Position = UDim2.fromScale(0.5, 0.5)
	robuxLabel.Size = UDim2.new(0.92, 0, 0.78, 0)
	robuxLabel.BackgroundTransparency = 1
	robuxLabel.Font = Enum.Font.FredokaOne
	robuxLabel.Text = "R$ 29"
	robuxLabel.TextColor3 = Color3.new(1, 1, 1)
	robuxLabel.TextScaled = true
	robuxLabel.ZIndex = 2
	robuxLabel.Parent = robuxFace
	addStroke(robuxLabel, 5, COLOR_STROKE, false)

	robuxBtn.MouseButton1Down:Connect(function()
		robuxFace.Position = UDim2.fromOffset(0, 6)
	end)
	robuxBtn.MouseButton1Up:Connect(function()
		robuxFace.Position = UDim2.fromOffset(0, 0)
	end)
	robuxBtn.MouseLeave:Connect(function()
		robuxFace.Position = UDim2.fromOffset(0, 0)
	end)

	return {
		Gui = gui,
		LevelBar = levelBar,
		LevelLabel = levelLabel,
		ButtonsRow = buttonsRow,
		CashBtn = cashBtn,
		CashGrad = cashGrad,
		CashLabel = cashLabel,
		RobuxBtn = robuxBtn,
		RobuxLabel = robuxLabel,
		Shaking = false,
	}
end

local function shakeButton(ui: SignUI)
	if ui.Shaking then
		return
	end
	ui.Shaking = true
	local btn = ui.CashBtn
	local basePos = UDim2.fromScale(0, 0.5)
	local offsets = { -10, 10, -7, 7, -4, 0 }
	task.spawn(function()
		for _, dx in offsets do
			if not btn.Parent then
				break
			end
			btn.Position = UDim2.new(basePos.X.Scale, dx, basePos.Y.Scale, 0)
			task.wait(0.035)
		end
		if btn.Parent then
			btn.Position = basePos
		end
		ui.Shaking = false
	end)
end

function TrainingUpgrade.Init()
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local upgradeRemote = remotes:WaitForChild("UpgradeTraining") :: RemoteEvent
	local upgradedRemote = remotes:WaitForChild("TrainingUpgraded") :: RemoteEvent
	local requestShopPurchaseRemote = remotes:WaitForChild("RequestShopPurchase") :: RemoteEvent

	local ui = buildSignSurfaceGui(playerGui)
	local ownedStation: Model? = nil
	local cashValue: NumberValue? = nil

	local function getCurrentCash(): number
		return if cashValue then cashValue.Value else 0
	end

	local function getCurrentLevel(): number
		local raw = localPlayer:GetAttribute("TrainingLevel")
		if type(raw) == "number" then
			return math.clamp(math.floor(raw), 1, TrainingConfig.MAX_LEVEL)
		end
		if ownedStation then
			local sRaw = ownedStation:GetAttribute("TrainingLevel")
			if type(sRaw) == "number" then
				return math.clamp(math.floor(sRaw), 1, TrainingConfig.MAX_LEVEL)
			end
		end
		return 1
	end

	local function refreshSign()
		if not ownedStation or not ownedStation.Parent then
			ui.Gui.Adornee = nil
			ui.Gui.Enabled = false
			return
		end

		local sign = ownedStation:FindFirstChild("UpgradeSign")
		local boardFace = sign and sign:FindFirstChild("BoardFace")
		if not (boardFace and boardFace:IsA("BasePart")) then
			ui.Gui.Adornee = nil
			ui.Gui.Enabled = false
			return
		end

		ui.Gui.Adornee = boardFace
		ui.Gui.Enabled = true

		local level = getCurrentLevel()
		local nextCfg = TrainingConfig.GetNext(level)

		if not nextCfg then
			ui.LevelLabel.Text = "MAX LEVEL"
			ui.LevelLabel.TextColor3 = COLOR_GOLD
			ui.LevelBar.Position = UDim2.new(0.5, 0, 0, 128)
			ui.LevelBar.Size = UDim2.new(0.93, 0, 0, 96)
			ui.ButtonsRow.Visible = false
			return
		end

		ui.LevelLabel.Text = string.format("Level %d > Level %d", level, nextCfg.Level)
		ui.LevelLabel.TextColor3 = COLOR_LEVEL_GREEN
		ui.LevelBar.Position = UDim2.new(0.5, 0, 0, 80)
		ui.LevelBar.Size = UDim2.new(0.93, 0, 0, 76)
		ui.ButtonsRow.Visible = true

		ui.CashLabel.Text = TrainingConfig.FormatCash(nextCfg.Price)
		local nextTier = ShopConfig.GetNextUpgradeRockTier(level)
		ui.RobuxLabel.Text = string.format("R$ %d", if nextTier then nextTier.RobuxPrice else nextCfg.RobuxPrice)

		local canAfford = getCurrentCash() >= nextCfg.Price
		ui.CashGrad.Color = if canAfford then GRADIENT_CASH_AFFORD else GRADIENT_CASH_CANT
		ui.CashBtn.BackgroundColor3 = if canAfford then COLOR_CASH_AFFORD_BEVEL else COLOR_CASH_CANT_BEVEL
	end

	-- Click handlers on SurfaceGui buttons
	ui.CashBtn.Activated:Connect(function()
		if not ownedStation or ownedStation:GetAttribute("IsUpgrading") == true then
			return
		end
		local level = getCurrentLevel()
		local nextCfg = TrainingConfig.GetNext(level)
		if not nextCfg then
			return
		end
		local cash = getCurrentCash()
		if cash < nextCfg.Price then
			local missing = math.max(1, math.ceil(nextCfg.Price - cash))
			shakeButton(ui)
			CandyNotify.Show(
				string.format('💸 Need <font color="#FF5A68">%s</font> more Cash!', TrainingConfig.FormatCash(missing))
			)
			return
		end
		upgradeRemote:FireServer()
	end)

	ui.RobuxBtn.Activated:Connect(function()
		if not ownedStation or ownedStation:GetAttribute("IsUpgrading") == true then
			return
		end
		local level = getCurrentLevel()
		local nextTier = ShopConfig.GetNextUpgradeRockTier(level)
		if not nextTier then
			return
		end
		requestShopPurchaseRemote:FireServer(nextTier.Key)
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

	localPlayer:GetAttributeChangedSignal("TrainingLevel"):Connect(refreshSign)

	-- Track owned TrainingStation
	local function bindStation(station: Instance)
		if not station:IsA("Model") then
			return
		end
		local function checkOwner()
			if station:GetAttribute("OwnerUserId") == localPlayer.UserId then
				ownedStation = station
				refreshSign()
			elseif ownedStation == station then
				ownedStation = nil
				refreshSign()
			end
		end
		station:GetAttributeChangedSignal("OwnerUserId"):Connect(checkOwner)
		station:GetAttributeChangedSignal("TrainingLevel"):Connect(refreshSign)
		station:GetAttributeChangedSignal("IsUpgrading"):Connect(refreshSign)
		station.ChildAdded:Connect(function(child)
			if child.Name == "UpgradeSign" then
				checkOwner()
			end
		end)
		checkOwner()
	end

	task.spawn(function()
		local stationsFolder = workspace:WaitForChild("TrainingStations")
		stationsFolder.ChildAdded:Connect(bindStation)
		for _, child in stationsFolder:GetChildren() do
			bindStation(child)
		end
	end)

	-- Play 2.0s smoke + build + grow animation for all clients
	upgradedRemote.OnClientEvent:Connect(function(upgradedPlayer: any, station: any, _oldLevel: any, newLevel: any)
		if typeof(station) ~= "Instance" or not station:IsA("Model") then
			return
		end
		if type(newLevel) ~= "number" then
			return
		end
		local isOwner = upgradedPlayer == localPlayer
		if isOwner then
			refreshSign()
		end
		playBuildAnimation(station, newLevel, isOwner)
	end)
end

return TrainingUpgrade
