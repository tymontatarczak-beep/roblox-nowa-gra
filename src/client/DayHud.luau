--!strict
-- Bottom-right candy Meteor Shower timer + 5-4-3-2-1 / "GO! ⛏️" bounce countdown + safe built-in SFX.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")

local UISounds = require(script.Parent.UISounds)
local PlatformUI = require(script.Parent.PlatformUI)

local DayHud = {}

local CUSTOM_ICON_IDS = {
	Meteor = "",
}

local WARNING_SECONDS = 30

local HUD_FONT_FACE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
local TITLE_COLOR = Color3.fromRGB(255, 252, 224)
local TIMER_GRADIENT_NORMAL = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 142, 154)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 68, 88)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(238, 32, 62)),
})
local TIMER_GRADIENT_WARNING = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 232, 92)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 86, 46)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(240, 26, 42)),
})
local WARNING_COLOR = Color3.fromRGB(255, 64, 36)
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
	local UISounds = require(script.Parent.UISounds)
local PlatformUI = require(script.Parent.PlatformUI)
	local scale = UISounds.GetVolumeScale()
	if scale <= 0.001 then
		return
	end
	pcall(function()
		local sound = Instance.new("Sound")
		sound.SoundId = soundId
		sound.Volume = volume * scale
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

	-- Bottom-right on Desktop/Console; top-right compact on Mobile (clear of Jump & Action buttons)
	local timerRow = Instance.new("Frame")
	timerRow.Name = "ShowerTimerRow"
	timerRow.AnchorPoint = Vector2.new(1, 1)
	timerRow.Position = UDim2.new(1, -20, 1, -20)
	timerRow.AutomaticSize = Enum.AutomaticSize.X
	timerRow.Size = UDim2.fromOffset(0, 76)
	timerRow.BackgroundTransparency = 1
	timerRow.BorderSizePixel = 0
	timerRow.Parent = gui

	local timerRowScale = Instance.new("UIScale")
	timerRowScale.Scale = 1
	timerRowScale.Parent = timerRow

	PlatformUI.BindViewportChanged(function(vp: Vector2)
		if PlatformUI.IsMobileLayout() then
			timerRow.AnchorPoint = Vector2.new(1, 0)
			timerRow.Position = UDim2.new(0.985, 0, 0.015, 0)
			timerRowScale.Scale = if vp.X < 720 then 0.62 elseif vp.X < 900 then 0.72 else 0.8
		else
			timerRow.AnchorPoint = Vector2.new(1, 1)
			timerRow.Position = UDim2.new(1, -20, 1, -20)
			timerRowScale.Scale = 1
		end
	end)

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
	meteorHolder.Size = UDim2.fromOffset(66, 66)
	meteorHolder.BackgroundTransparency = 1
	meteorHolder.BorderSizePixel = 0
	meteorHolder.Parent = timerRow

	if CUSTOM_ICON_IDS.Meteor ~= "" then
		local iconShadow = Instance.new("ImageLabel")
		iconShadow.Name = "MeteorShadow"
		iconShadow.Position = UDim2.fromOffset(2, 4)
		iconShadow.Size = UDim2.fromScale(1, 1)
		iconShadow.BackgroundTransparency = 1
		iconShadow.BorderSizePixel = 0
		iconShadow.ScaleType = Enum.ScaleType.Fit
		iconShadow.Image = CUSTOM_ICON_IDS.Meteor
		iconShadow.ImageColor3 = Color3.new(0, 0, 0)
		iconShadow.ImageTransparency = 0.25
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
		meteorShadow.Position = UDim2.fromOffset(2, 4)
		meteorShadow.Size = UDim2.fromScale(1, 1)
		meteorShadow.BackgroundTransparency = 1
		meteorShadow.BorderSizePixel = 0
		meteorShadow.Font = Enum.Font.FredokaOne
		meteorShadow.Text = "☄️"
		meteorShadow.TextSize = 56
		meteorShadow.TextColor3 = Color3.new(0, 0, 0)
		meteorShadow.TextTransparency = 0.25
		meteorShadow.ZIndex = 1
		meteorShadow.Parent = meteorHolder
		addStroke(meteorShadow, 3.8, Color3.new(0, 0, 0), 0.25)

		local meteorIcon = Instance.new("TextLabel")
		meteorIcon.Name = "MeteorIcon"
		meteorIcon.Position = UDim2.fromOffset(0, 0)
		meteorIcon.Size = UDim2.fromScale(1, 1)
		meteorIcon.BackgroundTransparency = 1
		meteorIcon.BorderSizePixel = 0
		meteorIcon.Font = Enum.Font.FredokaOne
		meteorIcon.Text = "☄️"
		meteorIcon.TextSize = 56
		meteorIcon.TextColor3 = Color3.new(1, 1, 1)
		meteorIcon.ZIndex = 2
		meteorIcon.Parent = meteorHolder
		addStroke(meteorIcon, 3.8, Color3.new(0, 0, 0))
	end

	local timerTextHolder = Instance.new("Frame")
	timerTextHolder.Name = "TimerTextHolder"
	timerTextHolder.LayoutOrder = 2
	timerTextHolder.AutomaticSize = Enum.AutomaticSize.X
	timerTextHolder.Size = UDim2.fromOffset(0, 76)
	timerTextHolder.BackgroundTransparency = 1
	timerTextHolder.BorderSizePixel = 0
	timerTextHolder.Parent = timerRow

	-- Top line: crisp warm-white italic "Meteor Shower" with thick black outline
	local titleShadow = Instance.new("TextLabel")
	titleShadow.Name = "TitleShadow"
	titleShadow.Position = UDim2.fromOffset(2, 5)
	titleShadow.AutomaticSize = Enum.AutomaticSize.X
	titleShadow.Size = UDim2.fromOffset(0, 26)
	titleShadow.BackgroundTransparency = 1
	titleShadow.BorderSizePixel = 0
	titleShadow.FontFace = HUD_FONT_FACE
	titleShadow.TextSize = 23
	titleShadow.TextColor3 = Color3.new(0, 0, 0)
	titleShadow.TextTransparency = 0.25
	titleShadow.TextXAlignment = Enum.TextXAlignment.Left
	titleShadow.TextYAlignment = Enum.TextYAlignment.Center
	titleShadow.Text = "Meteor Shower"
	titleShadow.ZIndex = 1
	titleShadow.Parent = timerTextHolder
	addStroke(titleShadow, 3.5, Color3.new(0, 0, 0), 0.25)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.Position = UDim2.fromOffset(0, 2)
	titleLabel.AutomaticSize = Enum.AutomaticSize.X
	titleLabel.Size = UDim2.fromOffset(0, 26)
	titleLabel.BackgroundTransparency = 1
	titleLabel.BorderSizePixel = 0
	titleLabel.FontFace = HUD_FONT_FACE
	titleLabel.TextSize = 23
	titleLabel.TextColor3 = TITLE_COLOR
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextYAlignment = Enum.TextYAlignment.Center
	titleLabel.Text = "Meteor Shower"
	titleLabel.ZIndex = 2
	titleLabel.Parent = timerTextHolder
	addStroke(titleLabel, 3.5, Color3.new(0, 0, 0))

	-- Bottom line: large vivid candy coral-red gradient countdown ("in 04:01" / "10s") with thick black outline
	local timerShadow = Instance.new("TextLabel")
	timerShadow.Name = "TimerShadow"
	timerShadow.Position = UDim2.fromOffset(2, 31)
	timerShadow.AutomaticSize = Enum.AutomaticSize.X
	timerShadow.Size = UDim2.fromOffset(0, 46)
	timerShadow.BackgroundTransparency = 1
	timerShadow.BorderSizePixel = 0
	timerShadow.FontFace = HUD_FONT_FACE
	timerShadow.TextSize = 44
	timerShadow.TextColor3 = Color3.new(0, 0, 0)
	timerShadow.TextTransparency = 0.22
	timerShadow.TextXAlignment = Enum.TextXAlignment.Left
	timerShadow.TextYAlignment = Enum.TextYAlignment.Center
	timerShadow.Text = ""
	timerShadow.ZIndex = 1
	timerShadow.Parent = timerTextHolder
	addStroke(timerShadow, 4.0, Color3.new(0, 0, 0), 0.22)

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Name = "TimerLabel"
	timerLabel.Position = UDim2.fromOffset(0, 27)
	timerLabel.AutomaticSize = Enum.AutomaticSize.X
	timerLabel.Size = UDim2.fromOffset(0, 46)
	timerLabel.BackgroundTransparency = 1
	timerLabel.BorderSizePixel = 0
	timerLabel.FontFace = HUD_FONT_FACE
	timerLabel.TextSize = 44
	timerLabel.TextColor3 = Color3.new(1, 1, 1)
	timerLabel.TextXAlignment = Enum.TextXAlignment.Left
	timerLabel.TextYAlignment = Enum.TextYAlignment.Center
	timerLabel.Text = ""
	timerLabel.ZIndex = 2
	timerLabel.Parent = timerTextHolder
	addStroke(timerLabel, 4.0, Color3.new(0, 0, 0))

	local timerGradient = Instance.new("UIGradient")
	timerGradient.Rotation = 90
	timerGradient.Color = TIMER_GRADIENT_NORMAL
	timerGradient.Parent = timerLabel

	local function setTimerDisplay(valueText: string, isWarning: boolean)
		timerShadow.Text = valueText
		timerLabel.Text = valueText
		timerGradient.Color = if isWarning then TIMER_GRADIENT_WARNING else TIMER_GRADIENT_NORMAL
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
			setTimerDisplay(string.format("%ds", t), true)

			if t >= 1 and t <= 5 and t ~= lastShownSecond then
				lastShownSecond = t
				local msg = if t >= 4 then ("NEW DAY IN " .. tostring(t)) else tostring(t)
				local color = if t <= 3 then WARNING_COLOR else COUNTDOWN_COLOR
				popCountdown(msg, color, 0.72)
				playSafeSound(SOUND_TICK, 0.38, 1.0 + (5 - t) * 0.06, 0.6)
			end
		else
			setTimerDisplay(string.format("in %02d:%02d", t // 60, t % 60), t <= WARNING_SECONDS)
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

	-- =========================================================================
	-- GLOBAL SECRET SPAWN BANNER (same top-center candy style as New Day) + CHAT
	-- =========================================================================
	local secretHolder = Instance.new("Frame")
	secretHolder.Name = "SecretSpawnBanner"
	secretHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	secretHolder.Position = UDim2.new(0.5, 0, 0.15, 0)
	secretHolder.Size = UDim2.new(0.9, 0, 0, 74)
	secretHolder.BackgroundTransparency = 1
	secretHolder.BorderSizePixel = 0
	secretHolder.Visible = false
	secretHolder.ZIndex = 12
	secretHolder.Parent = gui

	local secretScale = Instance.new("UIScale")
	secretScale.Scale = 1
	secretScale.Parent = secretHolder

	local secretShadow = Instance.new("TextLabel")
	secretShadow.Name = "SecretShadow"
	secretShadow.Position = UDim2.fromOffset(0, 5)
	secretShadow.Size = UDim2.fromScale(1, 1)
	secretShadow.BackgroundTransparency = 1
	secretShadow.BorderSizePixel = 0
	secretShadow.Font = Enum.Font.FredokaOne
	secretShadow.TextScaled = true
	secretShadow.Text = ""
	secretShadow.TextColor3 = Color3.fromRGB(10, 12, 18)
	secretShadow.TextTransparency = 0.35
	secretShadow.ZIndex = 12
	secretShadow.Parent = secretHolder
	local secretShadowStroke = addStroke(secretShadow, 5.5, Color3.fromRGB(0, 0, 0), 0.35)

	local shadowMax = Instance.new("UITextSizeConstraint")
	shadowMax.MaxTextSize = 44
	shadowMax.MinTextSize = 18
	shadowMax.Parent = secretShadow

	local secretLabel = Instance.new("TextLabel")
	secretLabel.Name = "SecretText"
	secretLabel.Position = UDim2.fromOffset(0, 0)
	secretLabel.Size = UDim2.fromScale(1, 1)
	secretLabel.BackgroundTransparency = 1
	secretLabel.BorderSizePixel = 0
	secretLabel.Font = Enum.Font.FredokaOne
	secretLabel.TextScaled = true
	secretLabel.Text = ""
	secretLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	secretLabel.ZIndex = 13
	secretLabel.Parent = secretHolder
	local secretStroke = addStroke(secretLabel, 5.5, Color3.fromRGB(12, 12, 18))

	local secretMax = Instance.new("UITextSizeConstraint")
	secretMax.MaxTextSize = 44
	secretMax.MinTextSize = 18
	secretMax.Parent = secretLabel

	local secretGrad = Instance.new("UIGradient")
	secretGrad.Rotation = 90
	secretGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 244, 188)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 198, 92)),
	})
	secretGrad.Parent = secretLabel

	local secretToken = 0
	local secretTweens: { Tween } = {}

	local function cancelSecretTweens()
		for _, t in secretTweens do
			t:Cancel()
		end
		table.clear(secretTweens)
	end

	local function postSecretChatMessage(gobblerName: string, zoneName: string)
		local richMsg = string.format(
			'<font color="#FFFFFF"><b>🌋🔥 [SECRET]</b></font> <font color="#FFD84D"><b>%s</b></font> <font color="#FF7838"><b>just spawned in %s! ✨🍬</b></font>',
			gobblerName,
			zoneName
		)
		local plainMsg = string.format("🌋🔥 [SECRET] %s just spawned in %s! ✨🍬", gobblerName, zoneName)

		local sentModern = false
		pcall(function()
			local channels = TextChatService:FindFirstChild("TextChannels")
			local sysChannel = channels and channels:FindFirstChild("RBXSystem")
			if sysChannel and sysChannel:IsA("TextChannel") then
				sysChannel:DisplaySystemMessage(richMsg)
				sentModern = true
			end
		end)

		if not sentModern then
			pcall(function()
				StarterGui:SetCore("ChatMakeSystemMessage", {
					Text = plainMsg,
					Color = Color3.fromRGB(255, 240, 170),
					Font = Enum.Font.FredokaOne,
					TextSize = 20,
				})
			end)
		end
	end

	local function showSecretSpawnBanner(gobblerName: string, zoneName: string)
		secretToken += 1
		local mine = secretToken
		cancelSecretTweens()

		local text = string.format("🌋✨ SECRET %s spawned in %s! 🔥✨", gobblerName, zoneName)
		secretLabel.Text = text
		secretShadow.Text = text
		secretLabel.TextTransparency = 0
		secretStroke.Transparency = 0
		secretShadow.TextTransparency = 0.35
		secretShadowStroke.Transparency = 0.35
		secretScale.Scale = 0.42
		secretHolder.Position = UDim2.new(0.5, 0, 0.12, 0)
		secretHolder.Visible = true

		UISounds.PlaySecretSpawnAlert()

		local popIn = TweenService:Create(
			secretScale,
			TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1.06 }
		)
		local dropIn = TweenService:Create(
			secretHolder,
			TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Position = UDim2.new(0.5, 0, 0.15, 0) }
		)
		table.insert(secretTweens, popIn)
		table.insert(secretTweens, dropIn)
		popIn:Play()
		dropIn:Play()

		task.delay(0.32, function()
			if mine ~= secretToken then
				return
			end
			local settle = TweenService:Create(
				secretScale,
				TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1.0 }
			)
			table.insert(secretTweens, settle)
			settle:Play()
		end)

		task.delay(4.6, function()
			if mine ~= secretToken then
				return
			end
			local fadeInfo = TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			local t1 = TweenService:Create(secretLabel, fadeInfo, { TextTransparency = 1 })
			local t2 = TweenService:Create(secretStroke, fadeInfo, { Transparency = 1 })
			local t3 = TweenService:Create(secretShadow, fadeInfo, { TextTransparency = 1 })
			local t4 = TweenService:Create(secretShadowStroke, fadeInfo, { Transparency = 1 })
			local t5 = TweenService:Create(secretHolder, fadeInfo, { Position = UDim2.new(0.5, 0, 0.12, 0) })
			for _, tw in { t1, t2, t3, t4, t5 } do
				table.insert(secretTweens, tw)
				tw:Play()
			end
			task.delay(0.4, function()
				if mine == secretToken then
					secretHolder.Visible = false
				end
			end)
		end)
	end

	-- =========================================================================
	-- GLOBAL ETERNAL SPAWN BANNER (snow-white luminous text + soft glow + thin outline) + CHAT
	-- =========================================================================
	local eternalHolder = Instance.new("Frame")
	eternalHolder.Name = "EternalSpawnBanner"
	eternalHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	eternalHolder.Position = UDim2.new(0.5, 0, 0.15, 0)
	eternalHolder.Size = UDim2.new(0.92, 0, 0, 76)
	eternalHolder.BackgroundTransparency = 1
	eternalHolder.BorderSizePixel = 0
	eternalHolder.Visible = false
	eternalHolder.ZIndex = 14
	eternalHolder.Parent = gui

	local eternalScale = Instance.new("UIScale")
	eternalScale.Scale = 1
	eternalScale.Parent = eternalHolder

	-- Soft bright luminous white/celestial outer glow behind the snow-white text
	local eternalGlow = Instance.new("TextLabel")
	eternalGlow.Name = "EternalGlow"
	eternalGlow.Position = UDim2.fromOffset(0, 0)
	eternalGlow.Size = UDim2.fromScale(1, 1)
	eternalGlow.BackgroundTransparency = 1
	eternalGlow.BorderSizePixel = 0
	eternalGlow.Font = Enum.Font.FredokaOne
	eternalGlow.TextScaled = true
	eternalGlow.Text = ""
	eternalGlow.TextColor3 = Color3.fromRGB(255, 255, 255)
	eternalGlow.TextTransparency = 0.52
	eternalGlow.ZIndex = 14
	eternalGlow.Parent = eternalHolder
	local eternalGlowStroke = addStroke(eternalGlow, 8.0, Color3.fromRGB(168, 255, 250), 0.58)

	local eternalGlowMax = Instance.new("UITextSizeConstraint")
	eternalGlowMax.MaxTextSize = 44
	eternalGlowMax.MinTextSize = 18
	eternalGlowMax.Parent = eternalGlow

	-- Main pure snow-white text with thin high-contrast dark cosmic outline
	local eternalLabel = Instance.new("TextLabel")
	eternalLabel.Name = "EternalText"
	eternalLabel.Position = UDim2.fromOffset(0, 0)
	eternalLabel.Size = UDim2.fromScale(1, 1)
	eternalLabel.BackgroundTransparency = 1
	eternalLabel.BorderSizePixel = 0
	eternalLabel.Font = Enum.Font.FredokaOne
	eternalLabel.TextScaled = true
	eternalLabel.Text = ""
	eternalLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	eternalLabel.ZIndex = 15
	eternalLabel.Parent = eternalHolder
	local eternalStroke = addStroke(eternalLabel, 3.2, Color3.fromRGB(24, 14, 52), 0.08)

	local eternalMax = Instance.new("UITextSizeConstraint")
	eternalMax.MaxTextSize = 44
	eternalMax.MinTextSize = 18
	eternalMax.Parent = eternalLabel

	local eternalToken = 0
	local eternalTweens: { Tween } = {}

	local function cancelEternalTweens()
		for _, t in eternalTweens do
			t:Cancel()
		end
		table.clear(eternalTweens)
	end

	local function postEternalChatMessage(gobblerName: string, zoneName: string)
		local richMsg = string.format(
			'<font color="#FFFFFF"><b>🌌💫 [ETERNAL] %s just spawned in %s! ✨🍬</b></font>',
			gobblerName,
			zoneName
		)
		local plainMsg = string.format("🌌💫 [ETERNAL] %s just spawned in %s! ✨🍬", gobblerName, zoneName)

		local sentModern = false
		pcall(function()
			local channels = TextChatService:FindFirstChild("TextChannels")
			local sysChannel = channels and channels:FindFirstChild("RBXSystem")
			if sysChannel and sysChannel:IsA("TextChannel") then
				sysChannel:DisplaySystemMessage(richMsg)
				sentModern = true
			end
		end)

		if not sentModern then
			pcall(function()
				StarterGui:SetCore("ChatMakeSystemMessage", {
					Text = plainMsg,
					Color = Color3.fromRGB(255, 255, 255),
					Font = Enum.Font.FredokaOne,
					TextSize = 20,
				})
			end)
		end
	end

	local function showEternalSpawnBanner(gobblerName: string, zoneName: string)
		eternalToken += 1
		local mine = eternalToken
		cancelEternalTweens()

		local text = string.format("🌌✨ ETERNAL %s spawned in %s! 💫🌠", gobblerName, zoneName)
		eternalLabel.Text = text
		eternalGlow.Text = text
		eternalLabel.TextTransparency = 0
		eternalStroke.Transparency = 0.08
		eternalGlow.TextTransparency = 0.52
		eternalGlowStroke.Transparency = 0.58
		eternalScale.Scale = 0.42
		eternalHolder.Position = UDim2.new(0.5, 0, 0.12, 0)
		eternalHolder.Visible = true

		UISounds.PlayEternalSpawnAlert()

		local popIn = TweenService:Create(
			eternalScale,
			TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1.07 }
		)
		local dropIn = TweenService:Create(
			eternalHolder,
			TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Position = UDim2.new(0.5, 0, 0.15, 0) }
		)
		table.insert(eternalTweens, popIn)
		table.insert(eternalTweens, dropIn)
		popIn:Play()
		dropIn:Play()

		task.delay(0.32, function()
			if mine ~= eternalToken then
				return
			end
			local settle = TweenService:Create(
				eternalScale,
				TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1.0 }
			)
			table.insert(eternalTweens, settle)
			settle:Play()
		end)

		task.delay(5.0, function()
			if mine ~= eternalToken then
				return
			end
			local fadeInfo = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			local t1 = TweenService:Create(eternalLabel, fadeInfo, { TextTransparency = 1 })
			local t2 = TweenService:Create(eternalStroke, fadeInfo, { Transparency = 1 })
			local t3 = TweenService:Create(eternalGlow, fadeInfo, { TextTransparency = 1 })
			local t4 = TweenService:Create(eternalGlowStroke, fadeInfo, { Transparency = 1 })
			local t5 = TweenService:Create(eternalHolder, fadeInfo, { Position = UDim2.new(0.5, 0, 0.12, 0) })
			for _, tw in { t1, t2, t3, t4, t5 } do
				table.insert(eternalTweens, tw)
				tw:Play()
			end
			task.delay(0.42, function()
				if mine == eternalToken then
					eternalHolder.Visible = false
				end
			end)
		end)
	end

	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("Remotes")
		local secretSpawnRemote = remotes:WaitForChild("SecretSpawned") :: RemoteEvent
		secretSpawnRemote.OnClientEvent:Connect(function(rawName: any, rawZone: any)
			local gobblerName = if type(rawName) == "string" and rawName ~= "" then rawName else "Volcano Dragon"
			local zoneName = if type(rawZone) == "string" and rawZone ~= "" then rawZone else "Volcano"
			showSecretSpawnBanner(gobblerName, zoneName)
			postSecretChatMessage(gobblerName, zoneName)
		end)

		local eternalSpawnRemote = remotes:WaitForChild("EternalSpawned") :: RemoteEvent
		eternalSpawnRemote.OnClientEvent:Connect(function(rawName: any, rawZone: any)
			local gobblerName = if type(rawName) == "string" and rawName ~= "" then rawName else "Celestial Dragon"
			local zoneName = if type(rawZone) == "string" and rawZone ~= "" then rawZone else "Cosmic"
			showEternalSpawnBanner(gobblerName, zoneName)
			postEternalChatMessage(gobblerName, zoneName)
		end)
	end)
end

return DayHud
