--!strict
-- Bottom-right candy Meteor Shower timer + 5-4-3-2-1 / "GO! ⛏️" bounce countdown + safe built-in SFX.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local DayHud = {}

local WARNING_SECONDS = 30

local NORMAL_COLOR = Color3.fromRGB(255, 255, 255)
local WARNING_COLOR = Color3.fromRGB(255, 85, 45)
local COUNTDOWN_COLOR = Color3.fromRGB(255, 215, 70)
local GO_COLOR = Color3.fromRGB(120, 255, 105)

-- Built-in local Roblox client sounds (never fail with HTTP/ContentId permission errors)
local SOUND_TICK = "rbxasset://sounds/electronicpingshort.wav"
local SOUND_IMPACT = "rbxasset://sounds/action_jump_land.mp3"
local SOUND_FALL = "rbxasset://sounds/action_falling.mp3"

local function addStroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.fromRGB(12, 12, 18)
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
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
	gui.DisplayOrder = 10
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Bottom-right floating Meteor Shower timer (AnchorPoint 1, 1; 20px margin, no dark box)
	local timerRow = Instance.new("Frame")
	timerRow.Name = "ShowerTimerRow"
	timerRow.AnchorPoint = Vector2.new(1, 1)
	timerRow.Position = UDim2.new(1, -20, 1, -20)
	timerRow.Size = UDim2.fromOffset(420, 48)
	timerRow.BackgroundTransparency = 1
	timerRow.Parent = gui

	local timerLayout = Instance.new("UIListLayout")
	timerLayout.FillDirection = Enum.FillDirection.Horizontal
	timerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	timerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	timerLayout.Padding = UDim.new(0, 8)
	timerLayout.Parent = timerRow

	local meteorIcon = Instance.new("TextLabel")
	meteorIcon.Name = "MeteorIcon"
	meteorIcon.LayoutOrder = 1
	meteorIcon.Size = UDim2.fromOffset(42, 42)
	meteorIcon.BackgroundTransparency = 1
	meteorIcon.Font = Enum.Font.FredokaOne
	meteorIcon.Text = "☄️"
	meteorIcon.TextSize = 34
	meteorIcon.TextColor3 = Color3.new(1, 1, 1)
	meteorIcon.Parent = timerRow
	addStroke(meteorIcon, 3)

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Name = "TimerLabel"
	timerLabel.LayoutOrder = 2
	timerLabel.AutomaticSize = Enum.AutomaticSize.X
	timerLabel.Size = UDim2.fromOffset(0, 44)
	timerLabel.BackgroundTransparency = 1
	timerLabel.Font = Enum.Font.FredokaOne
	timerLabel.TextSize = 30
	timerLabel.TextColor3 = NORMAL_COLOR
	timerLabel.TextXAlignment = Enum.TextXAlignment.Right
	timerLabel.TextYAlignment = Enum.TextYAlignment.Center
	timerLabel.Text = ""
	timerLabel.Parent = timerRow
	addStroke(timerLabel, 4)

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
			timerLabel.Text = string.format("Meteor Shower: %ds", t)
			timerLabel.TextColor3 = WARNING_COLOR

			if t >= 1 and t <= 5 and t ~= lastShownSecond then
				lastShownSecond = t
				local msg = if t >= 4 then ("NEW DAY IN " .. tostring(t)) else tostring(t)
				local color = if t <= 3 then WARNING_COLOR else COUNTDOWN_COLOR
				popCountdown(msg, color, 0.72)
				playSafeSound(SOUND_TICK, 0.38, 1.0 + (5 - t) * 0.06, 0.6)
			end
		else
			timerLabel.Text = string.format("Meteor Shower in %02d:%02d", t // 60, t % 60)
			timerLabel.TextColor3 = if t <= WARNING_SECONDS then WARNING_COLOR else NORMAL_COLOR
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
