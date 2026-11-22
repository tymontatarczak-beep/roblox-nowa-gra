--!strict
-- Client-side training visuals, procedural R15/R6 pickaxe swing animation,
-- 3D floating "💪 +X" popups, Space/JumpRequest exit with subtle hint, and random "👆" boost button.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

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
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 140, 255)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(185, 75, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 235, 255)),
})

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

local function computeSwingAngles(phase: number): (number, number)
	if phase < 0.55 then
		-- Smooth wind-up raising the pickaxe overhead
		local u = phase / 0.55
		local eased = 1 - (1 - u) * (1 - u)
		return 45 + (155 - 45) * eased, 12 + (28 - 12) * eased
	elseif phase < 0.80 then
		-- Fast, weighty chop downward into the boulder
		local u = (phase - 0.55) / 0.25
		local eased = u * u * math.sqrt(u)
		return 155 + (35 - 155) * eased, 28 + (10 - 28) * eased
	else
		-- Crisp impact follow-through
		local u = (phase - 0.80) / 0.20
		return 35 + (45 - 35) * u, 10 + (12 - 10) * u
	end
end

local function applyProceduralSwing(character: Model, shoulderDeg: number, elbowDeg: number)
	-- R15 rig
	local rightUpperArm = character:FindFirstChild("RightUpperArm")
	if rightUpperArm then
		local shoulder = rightUpperArm:FindFirstChild("RightShoulder")
		if shoulder and shoulder:IsA("Motor6D") then
			shoulder.Transform = CFrame.Angles(math.rad(shoulderDeg), 0, math.rad(-10))
		end
		local rightLowerArm = character:FindFirstChild("RightLowerArm")
		local elbow = rightLowerArm and rightLowerArm:FindFirstChild("RightElbow")
		if elbow and elbow:IsA("Motor6D") then
			elbow.Transform = CFrame.Angles(math.rad(elbowDeg), 0, 0)
		end
		return
	end

	-- R6 rig
	local torso = character:FindFirstChild("Torso")
	if torso then
		local shoulder = torso:FindFirstChild("Right Shoulder")
		if shoulder and shoulder:IsA("Motor6D") then
			shoulder.Transform = CFrame.Angles(0, 0, math.rad(shoulderDeg))
		end
	end
end

local function flashBoulder(station: Model, isBoosted: boolean)
	local boulder = station:FindFirstChild("Boulder")
	if not (boulder and boulder:IsA("BasePart")) then
		return
	end

	local sparks = boulder:FindFirstChild("TrainingSparks")
	if sparks and sparks:IsA("ParticleEmitter") then
		sparks.Color = if isBoosted then BOOST_SPARK_COLORS else NORMAL_SPARK_COLORS
		sparks:Emit(if isBoosted then 28 else 14)
	end

	local hl = Instance.new("Highlight")
	hl.FillColor = if isBoosted then Color3.fromRGB(215, 95, 255) else Color3.new(1, 1, 1)
	hl.FillTransparency = 0.25
	hl.OutlineTransparency = 1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = boulder

	local tween = TweenService:Create(hl, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FillTransparency = 1,
	})
	tween:Play()
	tween.Completed:Once(function()
		hl:Destroy()
	end)
end

local function spawnFloatingGain3D(trainingPlayer: Player, gain: number, isBoosted: boolean)
	local character = trainingPlayer.Character
	if not character then
		return
	end
	local anchorPart = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
	if not (anchorPart and anchorPart:IsA("BasePart")) then
		return
	end

	local startPos = anchorPart.Position + Vector3.new(rng:NextNumber(-1.3, 1.3), 1.4, rng:NextNumber(-1.3, 1.3))
	local endPos = startPos + Vector3.new(rng:NextNumber(-0.9, 0.9), 3.6, rng:NextNumber(-0.9, 0.9))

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
	board.Size = UDim2.fromScale(4.6, 1.6)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.MaxDistance = 140
	board.Parent = holder

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = "💪 +" .. abbreviateNumber(gain)
	label.TextColor3 = if isBoosted then Color3.fromRGB(220, 120, 255) else Color3.fromRGB(255, 110, 248)
	label.Parent = board

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(14, 12, 22)
	stroke.Thickness = 4.5
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label

	local moveInfo = TweenInfo.new(0.95, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local fadeInfo = TweenInfo.new(0.95, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	TweenService:Create(holder, moveInfo, { Position = endPos }):Play()
	TweenService:Create(label, fadeInfo, { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, fadeInfo, { Transparency = 1 }):Play()

	task.delay(1.0, function()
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
	gui.Parent = localPlayer:WaitForChild("PlayerGui")

	-- Subtle bottom hint shown ONLY while training
	local hintLabel = Instance.new("TextLabel")
	hintLabel.Name = "StopHint"
	hintLabel.AnchorPoint = Vector2.new(0.5, 1)
	hintLabel.Position = UDim2.new(0.5, 0, 1, -24)
	hintLabel.Size = UDim2.fromOffset(320, 32)
	hintLabel.BackgroundTransparency = 1
	hintLabel.Font = Enum.Font.FredokaOne
	hintLabel.TextSize = 20
	hintLabel.Text = "Press SPACE to stop"
	hintLabel.TextColor3 = Color3.fromRGB(245, 245, 255)
	hintLabel.TextTransparency = 0.15
	hintLabel.Visible = false
	hintLabel.Parent = gui

	local hintStroke = Instance.new("UIStroke")
	hintStroke.Color = Color3.fromRGB(14, 14, 22)
	hintStroke.Thickness = 2.5
	hintStroke.Transparency = 0.25
	hintStroke.LineJoinMode = Enum.LineJoinMode.Round
	hintStroke.Parent = hintLabel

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
		hintLabel.Visible = nowTraining
		sessionToken += 1
		local myToken = sessionToken

		if not nowTraining then
			clearBoostButton()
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

	-- Exit training on SPACE (desktop) or JumpRequest (mobile/gamepad)
	local function requestStop()
		if not isLocalTraining then
			return
		end
		stopRemote:FireServer()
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

	-- Hit visual effects (rock flash + sparks + 3D floating "💪 +X" above character)
	hitRemote.OnClientEvent:Connect(function(trainingPlayer: Player, gain: number, isBoosted: boolean, station: Instance?)
		if typeof(trainingPlayer) ~= "Instance" or not trainingPlayer:IsA("Player") then
			return
		end
		if type(gain) ~= "number" then
			return
		end
		if station and station:IsA("Model") then
			flashBoulder(station, isBoosted == true)
		end
		spawnFloatingGain3D(trainingPlayer, gain, isBoosted == true)
	end)

	-- Procedural pickaxe swing animation on Stepped (runs after Animator, works for R15 & R6)
	local swingPhases: { [Player]: number } = {}

	Players.PlayerRemoving:Connect(function(p: Player)
		swingPhases[p] = nil
	end)

	RunService.Stepped:Connect(function(_time: number, dt: number)
		for _, p in Players:GetPlayers() do
			if p:GetAttribute("IsTraining") == true then
				local character = p.Character
				if character then
					local speed = if p:GetAttribute("TrainingBoosted") == true then 2.0 else 1.0
					local phase = ((swingPhases[p] or 0) + dt * speed) % 1
					swingPhases[p] = phase
					local shoulderDeg, elbowDeg = computeSwingAngles(phase)
					applyProceduralSwing(character, shoulderDeg, elbowDeg)
				end
			elseif swingPhases[p] ~= nil then
				swingPhases[p] = nil
			end
		end
	end)
end

return Training
