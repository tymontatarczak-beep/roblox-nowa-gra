--!strict
-- Client-side training visuals, procedural R15/R6 pickaxe swing animation,
-- 3D floating "💪 +X" popups, Space/JumpRequest exit with subtle hint, and random "👆" boost button.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrainingConfig = require(Shared:WaitForChild("TrainingConfig"))
local RigPoseController = require(script.Parent.RigPoseController)
local PlatformUI = require(script.Parent.PlatformUI)
local UISounds = require(script.Parent.UISounds)

local HUD_STRENGTH_COLOR = Color3.fromRGB(255, 55, 220)

local Training = {}

local BOOST_MIN_DELAY = 7.0
local BOOST_MAX_DELAY = 13.0
local BOOST_BUTTON_LIFETIME = 2.5

local NORMAL_SPARK_COLORS = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 140)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 225, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
})

local BOOST_SPARK_COLORS = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 155, 255)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(185, 75, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 235, 255)),
})

local NORMAL_DEBRIS_COLORS = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(146, 154, 172)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(104, 112, 130)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(76, 84, 102)),
})

local BOOST_DEBRIS_COLORS = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(220, 135, 255)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(145, 92, 196)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(92, 78, 120)),
})

local BOULDER_PART_NAMES = {
	"Boulder",
	"BoulderChunkA",
	"BoulderChunkB",
	"BoulderChunkC",
	"BoulderCrackA",
	"BoulderCrackB",
	"BoulderCrackC",
}

local CRACK_PART_NAMES = {
	"BoulderCrackA",
	"BoulderCrackB",
	"BoulderCrackC",
}

local CAMERA_SHAKE_BIND = "TrainingCameraMicroShake"

type BoulderCache = {
	BaseCFrames: { [BasePart]: CFrame },
	CrackBaseColors: { [BasePart]: Color3 },
	Pivot: Vector3,
	Token: number,
	ShakeConn: RBXScriptConnection?,
	CrackTweens: { Tween },
}

local boulderCaches: { [Model]: BoulderCache } = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp" }

local rng = Random.new()

local function abbreviateNumber(n: number): string
	local absN = math.abs(n)
	if absN < 1000 then
		return tostring(math.floor(n + 0.5))
	end
	local tier = math.min(math.floor(math.log10(absN) / 3), #SUFFIXES - 1)
	local scaled = n / (10 ^ (tier * 3))
	local text = string.format("%.1f", scaled):gsub("%.0$", "")
	return text .. SUFFIXES[tier + 1]
end

local function getBoulderCache(station: Model, boulder: BasePart): BoulderCache
	local cache = boulderCaches[station]
	if cache then
		return cache
	end

	local baseCFrames: { [BasePart]: CFrame } = {}
	for _, partName in BOULDER_PART_NAMES do
		local p = station:FindFirstChild(partName)
		if p and p:IsA("BasePart") then
			baseCFrames[p] = p.CFrame
		end
	end

	local crackBaseColors: { [BasePart]: Color3 } = {}
	for _, crackName in CRACK_PART_NAMES do
		local p = station:FindFirstChild(crackName)
		if p and p:IsA("BasePart") then
			crackBaseColors[p] = p.Color
		end
	end

	cache = {
		BaseCFrames = baseCFrames,
		CrackBaseColors = crackBaseColors,
		Pivot = boulder.Position,
		Token = 0,
		ShakeConn = nil,
		CrackTweens = {},
	}
	boulderCaches[station] = cache

	station.AncestryChanged:Connect(function(_, parent)
		if not parent then
			if cache.ShakeConn then
				cache.ShakeConn:Disconnect()
				cache.ShakeConn = nil
			end
			boulderCaches[station] = nil
		end
	end)

	return cache
end

local function triggerCameraMicroShake(isBoosted: boolean)
	RunService:UnbindFromRenderStep(CAMERA_SHAKE_BIND)

	local duration = if isBoosted then 0.065 else 0.11
	local amplitude = if isBoosted then 0.12 else 0.085
	local dirX = if rng:NextInteger(0, 1) == 0 then -1 else 1
	local elapsed = 0

	RunService:BindToRenderStep(CAMERA_SHAKE_BIND, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		elapsed += dt
		if elapsed >= duration then
			RunService:UnbindFromRenderStep(CAMERA_SHAKE_BIND)
			return
		end

		local camera = workspace.CurrentCamera
		if not camera then
			return
		end

		local alpha = elapsed / duration
		local decay = (1 - alpha) * (1 - alpha)
		local wave = math.cos(alpha * math.pi * 2.5)
		local ox = dirX * wave * amplitude * 0.65 * decay
		local oy = -math.abs(wave) * amplitude * decay
		camera.CFrame = camera.CFrame * CFrame.new(ox, oy, 0)
	end)
end

type RockBodyCache = {
	BaseCFrames: { [BasePart]: CFrame },
	BaseSizes: { [BasePart]: Vector3 },
	NeonBaseColors: { [BasePart]: Color3 },
	BasePivot: Vector3,
	AnimConn: RBXScriptConnection?,
	NeonTweens: { Tween },
}

local rockBodyCaches: { [Model]: RockBodyCache } = {}

local function getRockBodyCache(rockBody: Model, groundY: number, centerPos: Vector3): RockBodyCache
	local cache = rockBodyCaches[rockBody]
	if cache then
		return cache
	end

	local baseCFrames: { [BasePart]: CFrame } = {}
	local baseSizes: { [BasePart]: Vector3 } = {}
	local neonBaseColors: { [BasePart]: Color3 } = {}

	for _, desc in rockBody:GetDescendants() do
		if desc:IsA("BasePart") then
			baseCFrames[desc] = desc.CFrame
			baseSizes[desc] = desc.Size
			if desc.Material == Enum.Material.Neon then
				neonBaseColors[desc] = desc.Color
			end
		end
	end

	cache = {
		BaseCFrames = baseCFrames,
		BaseSizes = baseSizes,
		NeonBaseColors = neonBaseColors,
		BasePivot = Vector3.new(centerPos.X, groundY, centerPos.Z),
		AnimConn = nil,
		NeonTweens = {},
	}
	rockBodyCaches[rockBody] = cache

	rockBody.AncestryChanged:Connect(function(_, parent)
		if not parent then
			if cache.AnimConn then
				cache.AnimConn:Disconnect()
				cache.AnimConn = nil
			end
			for _, t in cache.NeonTweens do
				t:Cancel()
			end
			rockBodyCaches[rockBody] = nil
		end
	end)

	return cache
end

local function flashBoulder(station: Model, isBoosted: boolean)
	local speedMul = if isBoosted then 2.0 else 1.0

	-- Training Rock station feedback: squash & stretch + brief flash + level-matched sparks & rock chips
	local treadmill = station:FindFirstChild("TreadmillModel")
	if treadmill and treadmill:IsA("Model") then
		local levelAttr = treadmill:GetAttribute("TrainingLevel") or station:GetAttribute("TrainingLevel")
		local cfg = TrainingConfig.Get(if type(levelAttr) == "number" then levelAttr else 1)

		local console = treadmill:FindFirstChild("Console")
		local target: BasePart? = if console and console:IsA("BasePart")
			then console
			else (treadmill:FindFirstChild("Belt") :: BasePart?)

		local rockBody = treadmill:FindFirstChild("RockBody")
		if rockBody and rockBody:IsA("Model") and target then
			local pivotPart = treadmill:FindFirstChild("GroundPivot")
			local groundY = if pivotPart and pivotPart:IsA("BasePart") then pivotPart.Position.Y else (target.Position.Y - 2.0)
			local cache = getRockBodyCache(rockBody, groundY, target.Position)

			-- Cancel previous hit animation and restore exact base transform/size before starting new impulse
			if cache.AnimConn then
				cache.AnimConn:Disconnect()
				cache.AnimConn = nil
			end
			for part, origCf in cache.BaseCFrames do
				if part.Parent then
					part.CFrame = origCf
					part.Size = cache.BaseSizes[part]
				end
			end

			-- Juicy candy squash & stretch + slight jiggle around the rock's ground base
			local duration = 0.24 / speedMul
			local squashY = if isBoosted then 0.84 else 0.87
			local bulgeXZ = if isBoosted then 1.11 else 1.08
			local jitterAmp = if isBoosted then 0.14 else 0.09
			local jitterDir = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
			if jitterDir.Magnitude > 0.01 then
				jitterDir = jitterDir.Unit
			else
				jitterDir = Vector3.new(1, 0, 0)
			end
			local elapsed = 0
			local basePivot = cache.BasePivot

			cache.AnimConn = RunService.RenderStepped:Connect(function(dt: number)
				elapsed += dt
				if elapsed >= duration or not rockBody.Parent then
					if cache.AnimConn then
						cache.AnimConn:Disconnect()
						cache.AnimConn = nil
					end
					for part, origCf in cache.BaseCFrames do
						if part.Parent then
							part.CFrame = origCf
							part.Size = cache.BaseSizes[part]
						end
					end
					return
				end

				local alpha = elapsed / duration
				local scaleY: number
				local scaleXZ: number
				if alpha < 0.25 then
					-- Quick impact squash
					local u = alpha / 0.25
					local eased = 1 - (1 - u) * (1 - u)
					scaleY = 1 + (squashY - 1) * eased
					scaleXZ = 1 + (bulgeXZ - 1) * eased
				elseif alpha < 0.65 then
					-- Elastic rebound stretch overshoot
					local u = (alpha - 0.25) / 0.40
					local eased = 1 - (1 - u) * (1 - u)
					scaleY = squashY + (1.055 - squashY) * eased
					scaleXZ = bulgeXZ + (0.965 - bulgeXZ) * eased
				else
					-- Smooth settle back to 1.0
					local u = (alpha - 0.65) / 0.35
					local eased = u * u * (3 - 2 * u)
					scaleY = 1.055 + (1.0 - 1.055) * eased
					scaleXZ = 0.965 + (1.0 - 0.965) * eased
				end

				local decay = (1 - alpha) * (1 - alpha)
				local jiggle = jitterDir * (math.sin(alpha * math.pi * 4) * jitterAmp * decay)

				for part, origCf in cache.BaseCFrames do
					if part.Parent then
						local origSize = cache.BaseSizes[part]
						local rel = origCf.Position - basePivot
						local newPos = basePivot
							+ Vector3.new(rel.X * scaleXZ, rel.Y * scaleY, rel.Z * scaleXZ)
							+ jiggle
						part.Size = Vector3.new(origSize.X * scaleXZ, origSize.Y * scaleY, origSize.Z * scaleXZ)
						part.CFrame = CFrame.new(newPos) * origCf.Rotation
					end
				end
			end)

			-- Brief bright surge on Neon veins/crystals
			for _, t in cache.NeonTweens do
				t:Cancel()
			end
			table.clear(cache.NeonTweens)
			local neonFlash = if isBoosted then Color3.fromRGB(255, 195, 255) else Color3.new(1, 1, 1)
			local neonFadeInfo = TweenInfo.new(0.18 / speedMul, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			for neonPart, origColor in cache.NeonBaseColors do
				if neonPart.Parent then
					neonPart.Color = neonFlash
					local nt = TweenService:Create(neonPart, neonFadeInfo, { Color = origColor })
					table.insert(cache.NeonTweens, nt)
					nt:Play()
				end
			end

			-- Brief surface impact highlight flash across the entire rock
			local hl = Instance.new("Highlight")
			hl.FillColor = if isBoosted then Color3.fromRGB(225, 110, 255) else Color3.new(1, 1, 1)
			hl.FillTransparency = 0.32
			hl.OutlineColor = cfg.SparkColor
			hl.OutlineTransparency = 0.25
			hl.DepthMode = Enum.HighlightDepthMode.Occluded
			hl.Parent = rockBody

			local tween = TweenService:Create(
				hl,
				TweenInfo.new(0.18 / speedMul, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ FillTransparency = 1, OutlineTransparency = 1 }
			)
			tween:Play()
			tween.Completed:Once(function()
				if hl.Parent then
					hl:Destroy()
				end
			end)
		end

		if target and target:IsA("BasePart") then
			local emitterHost: Instance = target:FindFirstChild("ImpactPoint") or target

			local sparks = emitterHost:FindFirstChild("TrainingSparks") or target:FindFirstChild("TrainingSparks")
			if sparks and sparks:IsA("ParticleEmitter") then
				sparks.Color = if isBoosted
					then BOOST_SPARK_COLORS
					else ColorSequence.new({
						ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
						ColorSequenceKeypoint.new(0.35, cfg.SparkColor),
						ColorSequenceKeypoint.new(1, cfg.SecondaryColor),
					})
				sparks.Speed = if isBoosted then NumberRange.new(15, 26) else NumberRange.new(10, 19)
				sparks.Lifetime = if isBoosted then NumberRange.new(0.2, 0.4) else NumberRange.new(0.28, 0.56)
				sparks:Emit(PlatformUI.ScaleEmitCount(if isBoosted then 36 else 20))
			end

			local debris = emitterHost:FindFirstChild("TrainingDebris") or target:FindFirstChild("TrainingDebris")
			if debris and debris:IsA("ParticleEmitter") then
				debris.Color = if isBoosted
					then BOOST_DEBRIS_COLORS
					else ColorSequence.new({
						ColorSequenceKeypoint.new(0, cfg.DebrisColor),
						ColorSequenceKeypoint.new(0.6, cfg.AccentColor),
						ColorSequenceKeypoint.new(1, cfg.SecondaryColor),
					})
				debris.Speed = if isBoosted then NumberRange.new(12, 22) else NumberRange.new(8, 16)
				debris.Lifetime = if isBoosted then NumberRange.new(0.26, 0.48) else NumberRange.new(0.35, 0.68)
				debris:Emit(PlatformUI.ScaleEmitCount(if isBoosted then 18 else 12))
			end
		end
		return
	end

	local boulder = station:FindFirstChild("Boulder")
	if not (boulder and boulder:IsA("BasePart")) then
		return
	end

	local cache = getBoulderCache(station, boulder)
	cache.Token += 1

	-- Cancel any previous boulder shake & restore exact base CFrames before starting new impulse
	if cache.ShakeConn then
		cache.ShakeConn:Disconnect()
		cache.ShakeConn = nil
	end
	for part, origCf in cache.BaseCFrames do
		if part.Parent then
			part.CFrame = origCf
		end
	end

	-- Crisp damped boulder recoil & vibration (always returns to exact original CFrames)
	local shakeDuration = 0.18 / speedMul
	local posAmp = if isBoosted then 0.22 else 0.16
	local rotAmp = math.rad(if isBoosted then 3.6 else 2.5)
	local impulseDir = Vector3.new(rng:NextNumber(-1, 1), -0.45, rng:NextNumber(-1, 1)).Unit
	local elapsed = 0
	local pivotCf = CFrame.new(cache.Pivot)
	local pivotInv = pivotCf:Inverse()

	cache.ShakeConn = RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= shakeDuration or not station.Parent then
			if cache.ShakeConn then
				cache.ShakeConn:Disconnect()
				cache.ShakeConn = nil
			end
			for part, origCf in cache.BaseCFrames do
				if part.Parent then
					part.CFrame = origCf
				end
			end
			return
		end

		local alpha = elapsed / shakeDuration
		local decay = (1 - alpha) * (1 - alpha)
		local osc = math.sin(alpha * math.pi * 3.5)
		local offset = impulseDir * (posAmp * decay * (0.55 + 0.45 * osc))
			+ Vector3.new(rng:NextNumber(-0.04, 0.04), rng:NextNumber(-0.03, 0.03), rng:NextNumber(-0.04, 0.04)) * decay
		local rot = CFrame.Angles(rotAmp * decay * osc, 0, -rotAmp * decay * osc * 0.8)
		local delta = CFrame.new(offset) * pivotCf * rot * pivotInv

		for part, origCf in cache.BaseCFrames do
			if part.Parent then
				part.CFrame = delta * origCf
			end
		end
	end)

	-- Neon cracks flash (instant bright surge -> smooth return to original glow color)
	for _, t in cache.CrackTweens do
		t:Cancel()
	end
	table.clear(cache.CrackTweens)

	local flashColor = if isBoosted then Color3.fromRGB(248, 165, 255) else Color3.fromRGB(235, 255, 255)
	local crackFadeInfo = TweenInfo.new(0.18 / speedMul, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for crackPart, origColor in cache.CrackBaseColors do
		if crackPart.Parent then
			crackPart.Color = flashColor
			local ct = TweenService:Create(crackPart, crackFadeInfo, { Color = origColor })
			table.insert(cache.CrackTweens, ct)
			ct:Play()
		end
	end

	-- Stronger burst of sparks & rock debris from the impact point
	local emitterHost: Instance = boulder:FindFirstChild("ImpactPoint") or boulder
	local sparks = emitterHost:FindFirstChild("TrainingSparks") or boulder:FindFirstChild("TrainingSparks")
	if sparks and sparks:IsA("ParticleEmitter") then
		sparks.Color = if isBoosted then BOOST_SPARK_COLORS else NORMAL_SPARK_COLORS
		sparks.Speed = if isBoosted then NumberRange.new(16, 28) else NumberRange.new(10, 20)
		sparks.Lifetime = if isBoosted then NumberRange.new(0.2, 0.4) else NumberRange.new(0.32, 0.65)
		sparks:Emit(PlatformUI.ScaleEmitCount(if isBoosted then 44 else 26))
	end

	local debris = emitterHost:FindFirstChild("TrainingDebris") or boulder:FindFirstChild("TrainingDebris")
	if debris and debris:IsA("ParticleEmitter") then
		debris.Color = if isBoosted then BOOST_DEBRIS_COLORS else NORMAL_DEBRIS_COLORS
		debris.Speed = if isBoosted then NumberRange.new(12, 24) else NumberRange.new(8, 16)
		debris.Lifetime = if isBoosted then NumberRange.new(0.24, 0.46) else NumberRange.new(0.38, 0.72)
		debris:Emit(PlatformUI.ScaleEmitCount(if isBoosted then 20 else 12))
	end

	-- Brief surface impact highlight flash
	local hl = Instance.new("Highlight")
	hl.FillColor = if isBoosted then Color3.fromRGB(215, 95, 255) else Color3.new(1, 1, 1)
	hl.FillTransparency = 0.25
	hl.OutlineTransparency = 1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = boulder

	local tween = TweenService:Create(hl, TweenInfo.new(0.18 / speedMul, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FillTransparency = 1,
	})
	tween:Play()
	tween.Completed:Once(function()
		hl:Destroy()
	end)
end

local function spawnFloatingGain3D(trainingPlayer: Player, gain: number, isBoosted: boolean, station: Model?)
	local originPos: Vector3? = nil

	-- Prefer spawning above the Training Rock itself
	if station and station.Parent then
		local treadmill = station:FindFirstChild("TreadmillModel")
		local labelAnchor = treadmill and treadmill:FindFirstChild("LabelAnchor")
		local console = treadmill and treadmill:FindFirstChild("Console")
		if labelAnchor and labelAnchor:IsA("BasePart") then
			originPos = labelAnchor.Position + Vector3.new(0, -0.35, 0)
		elseif console and console:IsA("BasePart") then
			originPos = console.Position + Vector3.new(0, 2.6, 0)
		end
	end

	if not originPos then
		local character = trainingPlayer.Character
		local anchorPart = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
		if anchorPart and anchorPart:IsA("BasePart") then
			originPos = anchorPart.Position + Vector3.new(0, 1.4, 0)
		end
	end

	if not originPos then
		return
	end

	local startPos = originPos + Vector3.new(rng:NextNumber(-1.1, 1.1), rng:NextNumber(-0.15, 0.35), rng:NextNumber(-0.8, 0.8))
	local endPos = startPos + Vector3.new(rng:NextNumber(-0.6, 0.6), 3.1, rng:NextNumber(-0.6, 0.6))

	local holder = Instance.new("Part")
	holder.Name = "StrengthPopup3D"
	holder.Size = Vector3.new(0.1, 0.1, 0.1)
	holder.Position = startPos
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Parent = workspace

	local board = Instance.new("BillboardGui")
	board.Adornee = holder
	board.Size = UDim2.fromScale(0.4, 0.15)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.MaxDistance = 140
	board.Parent = holder

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = "+" .. abbreviateNumber(gain)
	label.TextColor3 = if isBoosted then Color3.fromRGB(255, 110, 245) else HUD_STRENGTH_COLOR
	label.Parent = board

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 0, 0)
	stroke.Thickness = 4.5
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label

	-- Snappy candy pop-in scale
	TweenService:Create(board, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(3.6, 1.35),
	}):Play()

	local moveInfo = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local fadeInfo = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	TweenService:Create(holder, moveInfo, { Position = endPos }):Play()
	task.delay(0.35, function()
		if label.Parent then
			TweenService:Create(label, fadeInfo, { TextTransparency = 1 }):Play()
			TweenService:Create(stroke, fadeInfo, { Transparency = 1 }):Play()
		end
	end)

	task.delay(0.95, function()
		if holder.Parent then
			holder:Destroy()
		end
	end)
end

function Training.Init()
	local localPlayer = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local hitRemote = remotes:WaitForChild("TrainingHit") :: RemoteEvent
	local stopRemote = remotes:WaitForChild("StopTraining") :: RemoteEvent
	local boostRemote = remotes:WaitForChild("TrainingBoost") :: RemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "TrainingGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = localPlayer:WaitForChild("PlayerGui")

	local isLocalTraining = false
	local sessionToken = 0
	local activeBoostButton: TextButton? = nil

	local function clearBoostButton()
		if activeBoostButton then
			if activeBoostButton.Parent then
				activeBoostButton:Destroy()
			end
			activeBoostButton = nil
		end
	end

	local function spawnBoostButton(token: number)
		if token ~= sessionToken or not isLocalTraining then
			return
		end
		-- Suppress random boost buttons during Tutorial Step 1 (tutorial spawns the highlighted one at 5 Strength)
		if localPlayer:GetAttribute("TutorialStep") == 1 then
			return
		end
		clearBoostButton()

		local btn = Instance.new("TextButton")
		btn.Name = "BoostTapButton"
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.Position = UDim2.fromScale(rng:NextNumber(0.18, 0.82), rng:NextNumber(0.18, 0.72))
		btn.Size = UDim2.fromOffset(0, 0)
		btn.BackgroundColor3 = Color3.new(1, 1, 1)
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Font = Enum.Font.FredokaOne
		btn.Text = "👆"
		btn.TextSize = 34
		btn.TextColor3 = Color3.new(1, 1, 1)
		btn.ZIndex = 20
		btn.Parent = gui
		activeBoostButton = btn

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = btn

		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 135
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(232, 110, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(132, 42, 238)),
		})
		gradient.Parent = btn

		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = Color3.fromRGB(28, 12, 48)
		stroke.Thickness = 4
		stroke.LineJoinMode = Enum.LineJoinMode.Round
		stroke.Parent = btn

		-- Pop-in animation
		TweenService:Create(btn, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(68, 68),
		}):Play()

		local dismissed = false
		local function dismiss(clicked: boolean)
			if dismissed then
				return
			end
			dismissed = true
			if activeBoostButton == btn then
				activeBoostButton = nil
			end
			if clicked then
				UISounds.PlayClick()
				boostRemote:FireServer()
			end
			local outTween = TweenService:Create(
				btn,
				TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.In),
				{ Size = UDim2.fromOffset(0, 0) }
			)
			outTween:Play()
			outTween.Completed:Once(function()
				if btn.Parent then
					btn:Destroy()
				end
			end)
		end

		btn.Activated:Connect(function()
			dismiss(true)
		end)

		task.delay(BOOST_BUTTON_LIFETIME, function()
			if not dismissed and btn.Parent then
				dismiss(false)
			end
		end)
	end

	local function updateLocalTrainingState()
		local nowTraining = localPlayer:GetAttribute("IsTraining") == true
		if nowTraining == isLocalTraining then
			return
		end
		isLocalTraining = nowTraining
		sessionToken += 1
		local myToken = sessionToken

		if not nowTraining then
			clearBoostButton()
			RigPoseController.RestorePlayer(localPlayer)
			return
		end

		task.spawn(function()
			while sessionToken == myToken and isLocalTraining do
				task.wait(rng:NextNumber(BOOST_MIN_DELAY, BOOST_MAX_DELAY))
				if sessionToken ~= myToken or not isLocalTraining then
					break
				end
				spawnBoostButton(myToken)
			end
		end)
	end

	localPlayer:GetAttributeChangedSignal("IsTraining"):Connect(updateLocalTrainingState)
	updateLocalTrainingState()

	-- Exit training on JumpRequest (mobile jump button / gamepad / PC), SPACE, or Humanoid.Jump state
	local function requestStop()
		if not isLocalTraining then
			return
		end
		if localPlayer:GetAttribute("TutorialFrozen") == true then
			return
		end
		RigPoseController.RestorePlayer(localPlayer)
		stopRemote:FireServer()
	end

	local jumpPropConn: RBXScriptConnection? = nil
	local function hookCharacterJump(character: Model)
		if jumpPropConn then
			jumpPropConn:Disconnect()
			jumpPropConn = nil
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
		if humanoid and humanoid:IsA("Humanoid") then
			jumpPropConn = humanoid:GetPropertyChangedSignal("Jump"):Connect(function()
				if humanoid.Jump and isLocalTraining then
					requestStop()
				end
			end)
		end
	end

	localPlayer.CharacterAdded:Connect(hookCharacterJump)
	if localPlayer.Character then
		task.spawn(hookCharacterJump, localPlayer.Character)
	end

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space then
			requestStop()
		end
	end)

	UserInputService.JumpRequest:Connect(function()
		requestStop()
	end)

	RigPoseController.Init()

	-- Hit visual effects (synchronized swing impact + boulder shake + crack flash + sparks/debris + micro camera shake + 3D "💪 +X")
	hitRemote.OnClientEvent:Connect(function(trainingPlayer: Player, gain: number, isBoosted: boolean, station: Instance?)
		if typeof(trainingPlayer) ~= "Instance" or not trainingPlayer:IsA("Player") then
			return
		end
		if type(gain) ~= "number" then
			return
		end
		local boosted = isBoosted == true
		RigPoseController.NotifyHit(trainingPlayer)
		local stationModel: Model? = if station and station:IsA("Model") then station else nil
		if stationModel then
			flashBoulder(stationModel, boosted)
		end
		if trainingPlayer == localPlayer then
			triggerCameraMicroShake(boosted)
			UISounds.PlayRockHit(boosted)
		end
		spawnFloatingGain3D(trainingPlayer, gain, boosted, stationModel)
	end)
end

return Training
