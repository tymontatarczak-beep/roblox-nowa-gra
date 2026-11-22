--!strict
-- Bottom-right candy Meteor Shower timer + 5-4-3-2-1 / "GO! ⛏️" bounce countdown + safe built-in SFX.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local DayHud = {}

local CUSTOM_ICON_IDS = {
	Meteor = "",
}

local WARNING_SECONDS = 30

local NORMAL_COLOR = Color3.fromRGB(255, 255, 255)
local TIMER_VALUE_COLOR = Color3.fromRGB(255, 102, 36)
local WARNING_COLOR = Color3.fromRGB(255, 64, 24)
local COUNTDOWN_COLOR = Color3.fromRGB(255, 215, 70)
local GO_COLOR = Color3.fromRGB(120, 255, 105)

-- Built-in local Roblox client sounds (never fail with HTTP/ContentId permission errors)
local SOUND_TICK = "rbxasset://sounds/electronicpingshort.wav"
local SOUND_IMPACT = "rbxasset://sounds/action_jump_land.mp3"
local SOUND_FALL = "rbxasset://sounds/action_falling.mp3"

local function addStroke(parent: Instance, thickness: number, color: Color3?, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.fromRGB(0, 0, 0)
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	if transparency then
		stroke.Transparency = transparency
	end
	stroke.Parent = parent
	return stroke
end

local function playSafeSound(soundId: string, volume: number, speed: number, maxDuration: number?)
	pcall(function()
		local sound = Instance.new("Sound")
		sound.SoundId = soundId
		sound.Volume = volume
		sound.PlaybackSpeed = speed
		sound.Parent = SoundService
		sound:Play()
		local cleaned = false
		local function cleanup()
			if cleaned then
				return
			end
			cleaned = true
			if sound.IsPlaying then
				sound:Stop()
			end
			if sound.Parent then
				sound:Destroy()
			end
		end
		sound.Ended:Once(cleanup)
		task.delay(maxDuration or 2.5, cleanup)
	end)
end

function DayHud.Init()
	local player = Players.LocalPlayer
	local state = ReplicatedStorage:WaitForChild("GameState")
	local phase = state:WaitForChild("Phase") :: StringValue
	local timeLeft = state:WaitForChild("TimeLeft") :: IntValue

	local gui = Instance.new("ScreenGui")
	gui.Name = "DayHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Bottom-right compact 2-line Meteor Shower timer (AnchorPoint 1, 1; 22px margin, no dark box)
	local timerRow = Instance.new("Frame")
	timerRow.Name = "ShowerTimerRow"
	timerRow.AnchorPoint = Vector2.new(1, 1)
	timerRow.Position = UDim2.new(1, -22, 1, -22)
	timerRow.AutomaticSize = Enum.AutomaticSize.X
	timerRow.Size = UDim2.fromOffset(0, 82)
	timerRow.BackgroundTransparency = 1
	timerRow.BorderSizePixel = 0
	timerRow.Parent = gui

	local timerLayout = Instance.new("UIListLayout")
	timerLayout.FillDirection = Enum.FillDirection.Horizontal
	timerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	timerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	timerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	timerLayout.Padding = UDim.new(0, 10)
	timerLayout.Parent = timerRow

	local meteorHolder = Instance.new("Frame")
	meteorHolder.Name = "MeteorIconHolder"
	meteorHolder.LayoutOrder = 1
	meteorHolder.Size = UDim2.fromOffset(74, 74)
	meteorHolder.BackgroundTransparency = 1
	meteorHolder.BorderSizePixel = 0
	meteorHolder.Parent = timerRow

	if CUSTOM_ICON_IDS.Meteor ~= "" then
		local iconShadow = Instance.new("ImageLabel")
		iconShadow.Name = "MeteorShadow"
		iconShadow.Position = UDim2.fromOffset(3, 3)
		iconShadow.Size = UDim2.fromScale(1, 1)
		iconShadow.BackgroundTransparency = 1
		iconShadow.BorderSizePixel = 0
		iconShadow.ScaleType = Enum.ScaleType.Fit
		iconShadow.Image = CUSTOM_ICON_IDS.Meteor
		iconShadow.ImageColor3 = Color3.new(0, 0, 0)
		iconShadow.ImageTransparency = 0.2
		iconShadow.ZIndex = 1
		iconShadow.Parent = meteorHolder

		local iconImg = Instance.new("ImageLabel")
		iconImg.Name = "MeteorIcon"
		iconImg.Position = UDim2.fromOffset(0, 0)
		iconImg.Size = UDim2.fromScale(1, 1)
		iconImg.BackgroundTransparency = 1
		iconImg.BorderSizePixel = 0
		iconImg.ScaleType = Enum.ScaleType.Fit
		iconImg.Image = CUSTOM_ICON_IDS.Meteor
		iconImg.ZIndex = 2
		iconImg.Parent = meteorHolder
	else
		local meteorShadow = Instance.new("TextLabel")
		meteorShadow.Name = "MeteorShadow"
		meteorShadow.Position = UDim2.fromOffset(3, 3)
		meteorShadow.Size = UDim2.fromScale(1, 1)
		meteorShadow.BackgroundTransparency = 1
		meteorShadow.BorderSizePixel = 0
		meteorShadow.Font = Enum.Font.FredokaOne
		meteorShadow.Text = "☄️"
		meteorShadow.TextSize = 60
		meteorShadow.TextColor3 = Color3.new(0, 0, 0)
		meteorShadow.TextTransparency = 0.15
		meteorShadow.ZIndex = 1
		meteorShadow.Parent = meteorHolder
		addStroke(meteorShadow, 5, Color3.new(0, 0, 0), 0.15)

		local meteorIcon = Instance.new("TextLabel")
		meteorIcon.Name = "MeteorIcon"
		meteorIcon.Position = UDim2.fromOffset(0, 0)
		meteorIcon.Size = UDim2.fromScale(1, 1)
		meteorIcon.BackgroundTransparency = 1
		meteorIcon.BorderSizePixel = 0
		meteorIcon.Font = Enum.Font.FredokaOne
		meteorIcon.Text = "☄️"
		meteorIcon.TextSize = 60
		meteorIcon.TextColor3 = Color3.new(1, 1, 1)
		meteorIcon.ZIndex = 2
		meteorIcon.Parent = meteorHolder
		addStroke(meteorIcon, 5, Color3.new(0, 0, 0))
	end

	local timerTextHolder = Instance.new("Frame")
	timerTextHolder.Name = "TimerTextHolder"
	timerTextHolder.LayoutOrder = 2
	timerTextHolder.AutomaticSize = Enum.AutomaticSize.X
	timerTextHolder.Size = UDim2.fromOffset(0, 82)
	timerTextHolder.BackgroundTransparency = 1
	timerTextHolder.BorderSizePixel = 0
	timerTextHolder.Parent = timerRow

	-- Top line: smaller white "Meteor Shower" with thick black outline
	local titleShadow = Instance.new("TextLabel")
	titleShadow.Name = "TitleShadow"
	titleShadow.Position = UDim2.fromOffset(2, 6)
	titleShadow.AutomaticSize = Enum.AutomaticSize.X
	titleShadow.Size = UDim2.fromOffset(0, 26)
	titleShadow.BackgroundTransparency = 1
	titleShadow.BorderSizePixel = 0
	titleShadow.Font = Enum.Font.FredokaOne
	titleShadow.TextSize = 24
	titleShadow.TextColor3 = Color3.new(0, 0, 0)
	titleShadow.TextTransparency = 0.15
	titleShadow.TextXAlignment = Enum.TextXAlignment.Left
	titleShadow.TextYAlignment = Enum.TextYAlignment.Center
	titleShadow.Text = "Meteor Shower"
	titleShadow.ZIndex = 1
	titleShadow.Parent = timerTextHolder
	addStroke(titleShadow, 4, Color3.new(0, 0, 0), 0.15)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.Position = UDim2.fromOffset(0, 4)
	titleLabel.AutomaticSize = Enum.AutomaticSize.X
	titleLabel.Size = UDim2.fromOffset(0, 26)
	titleLabel.BackgroundTransparency = 1
	titleLabel.BorderSizePixel = 0
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.TextSize = 24
	titleLabel.TextColor3 = NORMAL_COLOR
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextYAlignment = Enum.TextYAlignment.Center
	titleLabel.Text = "Meteor Shower"
	titleLabel.ZIndex = 2
	titleLabel.Parent = timerTextHolder
	addStroke(titleLabel, 4, Color3.new(0, 0, 0))

	-- Bottom line: larger vivid orange-red countdown ("in 01:54" / "10s") with thick black outline & shadow
	local timerShadow = Instance.new("TextLabel")
	timerShadow.Name = "TimerShadow"
	timerShadow.Position = UDim2.fromOffset(3, 33)
	timerShadow.AutomaticSize = Enum.AutomaticSize.X
	timerShadow.Size = UDim2.fromOffset(0, 48)
	timerShadow.BackgroundTransparency = 1
	timerShadow.BorderSizePixel = 0
	timerShadow.Font = Enum.Font.FredokaOne
	timerShadow.TextSize = 46
	timerShadow.TextColor3 = Color3.new(0, 0, 0)
	timerShadow.TextTransparency = 0.12
	timerShadow.TextXAlignment = Enum.TextXAlignment.Left
	timerShadow.TextYAlignment = Enum.TextYAlignment.Center
	timerShadow.Text = ""
	timerShadow.ZIndex = 1
	timerShadow.Parent = timerTextHolder
	addStroke(timerShadow, 5.5, Color3.new(0, 0, 0), 0.12)

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Name = "TimerLabel"
	timerLabel.Position = UDim2.fromOffset(0, 30)
	timerLabel.AutomaticSize = Enum.AutomaticSize.X
	timerLabel.Size = UDim2.fromOffset(0, 48)
	timerLabel.BackgroundTransparency = 1
	timerLabel.BorderSizePixel = 0
	timerLabel.Font = Enum.Font.FredokaOne
	timerLabel.TextSize = 46
	timerLabel.TextColor3 = TIMER_VALUE_COLOR
	timerLabel.TextXAlignment = Enum.TextXAlignment.Left
	timerLabel.TextYAlignment = Enum.TextYAlignment.Center
	timerLabel.Text = ""
	timerLabel.ZIndex = 2
	timerLabel.Parent = timerTextHolder
	addStroke(timerLabel, 5.5, Color3.new(0, 0, 0))

	local function setTimerDisplay(valueText: string, color: Color3)
		timerShadow.Text = valueText
		timerLabel.Text = valueText
		timerLabel.TextColor3 = color
	end

	-- Carry Mode focus: hide the bottom-right timer while carrying a meteor core,
	-- while keeping the 5-second "NEW DAY IN 5..1" / "GO!" countdown visible if triggered.
	local function refreshCarryVisibility()
		local carrying = player:GetAttribute("CarriedRockId") ~= nil or player:GetAttribute("CarriedRockZone") ~= nil
		timerRow.Visible = not carrying
	end
	refreshCarryVisibility()
	player:GetAttributeChangedSignal("CarriedRockId"):Connect(refreshCarryVisibility)
	player:GetAttributeChangedSignal("CarriedRockZone"):Connect(refreshCarryVisibility)

	-- Center-top candy countdown ("NEW DAY IN 5" .. "1", "GO! ⛏️")
	local countdownHolder = Instance.new("Frame")
	countdownHolder.Name = "CountdownHolder"
	countdownHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	countdownHolder.Position = UDim2.new(0.5, 0, 0.24, 0)
	countdownHolder.Size = UDim2.fromOffset(620, 96)
	countdownHolder.BackgroundTransparency = 1
	countdownHolder.Visible = false
	countdownHolder.Parent = gui

	local countdownScale = Instance.new("UIScale")
	countdownScale.Scale = 1
	countdownScale.Parent = countdownHolder

	local countdownLabel = Instance.new("TextLabel")
	countdownLabel.Name = "CountdownText"
	countdownLabel.Size = UDim2.fromScale(1, 1)
	countdownLabel.BackgroundTransparency = 1
	countdownLabel.Font = Enum.Font.FredokaOne
	countdownLabel.TextSize = 68
	countdownLabel.TextColor3 = COUNTDOWN_COLOR
	countdownLabel.Text = ""
	countdownLabel.Parent = countdownHolder

	local countdownStroke = addStroke(countdownLabel, 6)

	local animToken = 0
	local activeTweens: { Tween } = {}

	local function cancelCountdownTweens()
		for _, t in activeTweens do
			t:Cancel()
		end
		table.clear(activeTweens)
	end

	local function popCountdown(text: string, color: Color3, holdSeconds: number)
		animToken += 1
		local mine = animToken
		cancelCountdownTweens()

		countdownLabel.Text = text
		countdownLabel.TextColor3 = color
		countdownLabel.TextTransparency = 0
		countdownStroke.Transparency = 0
		countdownScale.Scale = 0.45
		countdownHolder.Visible = true

		local popTween = TweenService:Create(
			countdownScale,
			TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1.05 }
		)
		table.insert(activeTweens, popTween)
		popTween:Play()

		task.delay(0.28, function()
			if mine ~= animToken then
				return
			end
			local settle = TweenService:Create(
				countdownScale,
				TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			table.insert(activeTweens, settle)
			settle:Play()
		end)

		task.delay(holdSeconds, function()
			if mine ~= animToken then
				return
			end
			local fadeInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			local t1 = TweenService:Create(countdownLabel, fadeInfo, { TextTransparency = 1 })
			local t2 = TweenService:Create(countdownStroke, fadeInfo, { Transparency = 1 })
			table.insert(activeTweens, t1)
			table.insert(activeTweens, t2)
			t1:Play()
			t2:Play()
			task.delay(0.26, function()
				if mine == animToken then
					countdownHolder.Visible = false
				end
			end)
		end)
	end

	local prevPhase = phase.Value
	local lastShownSecond = -1

	local function refreshTimer()
		local currentPhase = phase.Value
		local t = math.max(timeLeft.Value, 0)

		if currentPhase == "Shower" then
			setTimerDisplay(string.format("%ds", t), WARNING_COLOR)

			if t >= 1 and t <= 5 and t ~= lastShownSecond then
				lastShownSecond = t
				local msg = if t >= 4 then ("NEW DAY IN " .. tostring(t)) else tostring(t)
				local color = if t <= 3 then WARNING_COLOR else COUNTDOWN_COLOR
				popCountdown(msg, color, 0.72)
				playSafeSound(SOUND_TICK, 0.38, 1.0 + (5 - t) * 0.06, 0.6)
			end
		else
			local color = if t <= WARNING_SECONDS then WARNING_COLOR else TIMER_VALUE_COLOR
			setTimerDisplay(string.format("in %02d:%02d", t // 60, t % 60), color)
		end

		if prevPhase == "Active" and currentPhase == "Shower" then
			lastShownSecond = -1
			-- Play brief whoosh sound as meteors begin falling
			playSafeSound(SOUND_FALL, 0.22, 1.15, 1.8)
		elseif prevPhase == "Shower" and currentPhase == "Active" then
			lastShownSecond = -1
			popCountdown("GO! ⛏️", GO_COLOR, 1.05)
			playSafeSound(SOUND_TICK, 0.45, 1.55, 0.8)
		end

		prevPhase = currentPhase
	end

	refreshTimer()
	phase.Changed:Connect(refreshTimer)
	timeLeft.Changed:Connect(refreshTimer)

	-- Throttled meteor impact SFX during Meteor Shower
	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("Remotes")
		local impactRemote = remotes:WaitForChild("MeteorImpact") :: RemoteEvent
		local lastImpactSound = 0
		impactRemote.OnClientEvent:Connect(function()
			local now = os.clock()
			if now - lastImpactSound < 0.18 then
				return
			end
			lastImpactSound = now
			local pitch = 0.42 + math.random() * 0.14
			playSafeSound(SOUND_IMPACT, 0.36, pitch, 1.2)
		end)
	end)
end

return DayHud
