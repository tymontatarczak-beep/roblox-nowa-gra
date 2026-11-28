--!strict
-- Client-side visuals for the Offline Cash system:
-- 1) Stationary top-center ScreenGui ("You earn $X/Day offline! 😈") with thick white FredokaOne text,
--    strong black UIStroke, and neon green $X.
--    Visible ONLY while the local player is standing inside their own base/plot (smooth fade-in/out)
--    and updates live whenever Gobblers are placed/unequipped or multipliers change.
-- 2) Juicy claim celebration FX on OfflineCashClaimed:
--    - Banknote rain ParticleEmitter + 3D spinning dollar bills
--    - Multiple floating neon-green "+$X" BillboardGui popups
--    - Cash collection sound (UISounds.PlayCashCollect) + CandyNotify toast for the owner.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CandyNotify = require(script.Parent.CandyNotify)
local PlatformUI = require(script.Parent.PlatformUI)
local UISounds = require(script.Parent.UISounds)

local OfflineCashVisuals = {}

local BLACK = Color3.fromRGB(12, 16, 22)
local NEON_GREEN_HEX = "#39FF5A"
local NEON_GREEN = Color3.fromRGB(72, 255, 102)
local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp" }

local PLOT_BOUNDS_MARGIN = 0.5
local BASE_POLL_INTERVAL = 0.1
local FADE_IN_DURATION = 0.25
local FADE_OUT_DURATION = 0.22
local TOP_OFFSET_NORMAL = 6
local TOP_OFFSET_TUTORIAL = 76

local rng = Random.new()
local initialized = false

local function formatCashCompact(amount: number): string
	local absN = math.abs(amount)
	if absN < 1000 then
		return "$" .. tostring(math.floor(amount + 0.5))
	end
	local tier = math.min(math.floor(math.log10(absN) / 3), #SUFFIXES - 1)
	local scaled = amount / (10 ^ (tier * 3))
	local text = string.format("%.1f", scaled):gsub("%.0$", "")
	return "$" .. text .. SUFFIXES[tier + 1]
end

local function findOwnedPlot(localPlayer: Player): Model?
	local plotsFolder = workspace:FindFirstChild("PlotSpawns")
	if not plotsFolder then
		return nil
	end

	local plotIndex = localPlayer:GetAttribute("AssignedPlotIndex")
	if type(plotIndex) == "number" then
		local plot = plotsFolder:FindFirstChild("Plot_" .. tostring(plotIndex))
		if plot and plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == localPlayer.UserId then
			return plot
		end
	end

	for _, child in plotsFolder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == localPlayer.UserId then
			return child
		end
	end

	return nil
end

local function isPlayerInsidePlot(localPlayer: Player, plot: Model?): boolean
	if not plot or not plot.Parent then
		return false
	end

	local character = localPlayer.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return false
	end

	local base = plot.PrimaryPart or plot:FindFirstChild("Base")
	if not (base and base:IsA("BasePart")) then
		return false
	end

	local halfX = base.Size.X * 0.5
	local halfZ = base.Size.Z * 0.5
	local cf = base.CFrame
	local c1 = cf:PointToWorldSpace(Vector3.new(-halfX, 0, -halfZ))
	local c2 = cf:PointToWorldSpace(Vector3.new(halfX, 0, -halfZ))
	local c3 = cf:PointToWorldSpace(Vector3.new(-halfX, 0, halfZ))
	local c4 = cf:PointToWorldSpace(Vector3.new(halfX, 0, halfZ))

	local minX = math.min(c1.X, c2.X, c3.X, c4.X) - PLOT_BOUNDS_MARGIN
	local maxX = math.max(c1.X, c2.X, c3.X, c4.X) + PLOT_BOUNDS_MARGIN
	local minZ = math.min(c1.Z, c2.Z, c3.Z, c4.Z) - PLOT_BOUNDS_MARGIN
	local maxZ = math.max(c1.Z, c2.Z, c3.Z, c4.Z) + PLOT_BOUNDS_MARGIN

	local pos = hrp.Position
	return pos.X >= minX
		and pos.X <= maxX
		and pos.Z >= minZ
		and pos.Z <= maxZ
		and pos.Y >= (base.Position.Y - 4)
		and pos.Y <= (base.Position.Y + 45)
end

local function initOfflineEarningsHud()
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local old = playerGui:FindFirstChild("OfflineEarningsHud")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "OfflineEarningsHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 12
	gui.Parent = playerGui

	local holder = Instance.new("Frame")
	holder.Name = "BannerHolder"
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, TOP_OFFSET_NORMAL)
	holder.Size = UDim2.new(0.68, 0, 0, 44)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.Visible = false
	holder.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(200, 26)
	sizeConstraint.MaxSize = Vector2.new(640, 46)
	sizeConstraint.Parent = holder

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0.94
	uiScale.Parent = holder

	local function getBannerTargetScale(): number
		local vp = PlatformUI.GetViewportSize()
		if vp.X < 720 then
			return 0.76
		elseif vp.X < 900 then
			return 0.85
		end
		return 1.0
	end

	PlatformUI.BindViewportChanged(function(vp: Vector2)
		if vp.X < 900 then
			holder.Size = UDim2.new(0.56, 0, 0.095, 0)
		else
			holder.Size = UDim2.new(0.68, 0, 0, 44)
		end
	end)

	-- Soft drop shadow behind main text for extra depth
	local shadow = Instance.new("TextLabel")
	shadow.Name = "ShadowLabel"
	shadow.Position = UDim2.fromOffset(2, 4)
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.BackgroundTransparency = 1
	shadow.Font = Enum.Font.FredokaOne
	shadow.RichText = false
	shadow.Text = "You earn $0/Day offline! 😈"
	shadow.TextScaled = true
	shadow.TextColor3 = Color3.fromRGB(8, 10, 14)
	shadow.TextTransparency = 1
	shadow.Active = false
	shadow.ZIndex = 1
	shadow.Parent = holder

	local shadowStroke = Instance.new("UIStroke")
	shadowStroke.Color = Color3.fromRGB(0, 0, 0)
	shadowStroke.Thickness = 4.5
	shadowStroke.LineJoinMode = Enum.LineJoinMode.Round
	shadowStroke.Transparency = 1
	shadowStroke.Parent = shadow

	-- Main candy RichText label
	local main = Instance.new("TextLabel")
	main.Name = "MainLabel"
	main.Position = UDim2.fromOffset(0, 0)
	main.Size = UDim2.fromScale(1, 1)
	main.BackgroundTransparency = 1
	main.Font = Enum.Font.FredokaOne
	main.RichText = true
	main.Text = string.format('You earn <font color="%s">$0</font>/Day offline! 😈', NEON_GREEN_HEX)
	main.TextScaled = true
	main.TextColor3 = Color3.new(1, 1, 1)
	main.TextTransparency = 1
	main.Active = false
	main.ZIndex = 2
	main.Parent = holder

	local mainStroke = Instance.new("UIStroke")
	mainStroke.Color = BLACK
	mainStroke.Thickness = 4.5
	mainStroke.LineJoinMode = Enum.LineJoinMode.Round
	mainStroke.Transparency = 1
	mainStroke.Parent = main

	PlatformUI.EnsureTextScaled(shadow, 34, 12)
	PlatformUI.EnsureTextScaled(main, 34, 12)

	local activeTweens: { Tween } = {}
	local isShown = false
	local animToken = 0

	local function cancelTweens()
		for _, tw in activeTweens do
			tw:Cancel()
		end
		table.clear(activeTweens)
	end

	local function getTargetYOffset(): number
		return if localPlayer:GetAttribute("TutorialActive") == true then TOP_OFFSET_TUTORIAL else TOP_OFFSET_NORMAL
	end

	local function refreshPosition()
		local yOff = getTargetYOffset()
		TweenService:Create(
			holder,
			TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = UDim2.new(0.5, 0, 0, yOff) }
		):Play()
	end

	local function refreshText()
		local rawPerDay = localPlayer:GetAttribute("OfflineCashPerDay")
		if type(rawPerDay) ~= "number" then
			local plot = findOwnedPlot(localPlayer)
			if plot then
				rawPerDay = plot:GetAttribute("OfflineCashPerDay")
			end
		end
		local perDay = if type(rawPerDay) == "number" and rawPerDay > 0 then rawPerDay else 0
		local formatted = formatCashCompact(perDay)

		main.Text = string.format('You earn <font color="%s">%s</font>/Day offline! 😈', NEON_GREEN_HEX, formatted)
		shadow.Text = string.format("You earn %s/Day offline! 😈", formatted)
	end

	local function setBannerVisible(show: boolean)
		if show == isShown then
			return
		end
		isShown = show
		animToken += 1
		local myToken = animToken
		cancelTweens()

		if show then
			refreshText()
			holder.Position = UDim2.new(0.5, 0, 0, getTargetYOffset())
			holder.Visible = true

			local info = TweenInfo.new(FADE_IN_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			local tMain = TweenService:Create(main, info, { TextTransparency = 0 })
			local tMainStroke = TweenService:Create(mainStroke, info, { Transparency = 0 })
			local tShadow = TweenService:Create(shadow, info, { TextTransparency = 0.35 })
			local tShadowStroke = TweenService:Create(shadowStroke, info, { Transparency = 0.45 })
			local targetScale = getBannerTargetScale()
			local tScale = TweenService:Create(
				uiScale,
				TweenInfo.new(FADE_IN_DURATION, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = targetScale }
			)
			activeTweens = { tMain, tMainStroke, tShadow, tShadowStroke, tScale }
			for _, tw in activeTweens do
				tw:Play()
			end
		else
			local info = TweenInfo.new(FADE_OUT_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			local tMain = TweenService:Create(main, info, { TextTransparency = 1 })
			local tMainStroke = TweenService:Create(mainStroke, info, { Transparency = 1 })
			local tShadow = TweenService:Create(shadow, info, { TextTransparency = 1 })
			local tShadowStroke = TweenService:Create(shadowStroke, info, { Transparency = 1 })
			local tScale = TweenService:Create(uiScale, info, { Scale = 0.94 })
			activeTweens = { tMain, tMainStroke, tShadow, tShadowStroke, tScale }
			for _, tw in activeTweens do
				tw:Play()
			end
			tMain.Completed:Once(function()
				if animToken == myToken and not isShown then
					holder.Visible = false
				end
			end)
		end
	end

	localPlayer:GetAttributeChangedSignal("OfflineCashPerDay"):Connect(refreshText)
	localPlayer:GetAttributeChangedSignal("AssignedPlotIndex"):Connect(refreshText)
	localPlayer:GetAttributeChangedSignal("TutorialActive"):Connect(refreshPosition)
	refreshText()

	-- Lightweight poll to show/hide smoothly when entering or leaving own base/plot
	task.spawn(function()
		while gui.Parent do
			local plot = findOwnedPlot(localPlayer)
			local inside = isPlayerInsidePlot(localPlayer, plot)
			setBannerVisible(inside)
			task.wait(BASE_POLL_INTERVAL)
		end
	end)
end

-- =============================================================================
-- CLAIM EXPLOSION FX (banknote rain + 3D flying bills + floating +$X popups)
-- =============================================================================
local function spawnFloatingCashPopup(worldPos: Vector3, text: string, isMain: boolean, delaySec: number)
	task.delay(delaySec, function()
		local anchor = Instance.new("Part")
		anchor.Name = "OfflineCashPopupAnchor"
		anchor.Size = Vector3.new(0.2, 0.2, 0.2)
		anchor.CFrame = CFrame.new(worldPos)
		anchor.Transparency = 1
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Parent = workspace

		local bb = Instance.new("BillboardGui")
		bb.Adornee = anchor
		bb.Size = if isMain then UDim2.fromOffset(260, 74) else UDim2.fromOffset(170, 50)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 200
		bb.Parent = anchor

		local lbl = Instance.new("TextLabel")
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.Position = UDim2.fromScale(0.5, 0.5)
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = text
		lbl.TextSize = if isMain then 44 else 28
		lbl.TextColor3 = NEON_GREEN
		lbl.Rotation = if isMain then 0 else rng:NextNumber(-10, 10)
		lbl.Parent = bb

		local stroke = Instance.new("UIStroke")
		stroke.Color = BLACK
		stroke.Thickness = if isMain then 4.5 else 3.2
		stroke.LineJoinMode = Enum.LineJoinMode.Round
		stroke.Parent = lbl

		local uiScale = Instance.new("UIScale")
		uiScale.Scale = 0.25
		uiScale.Parent = lbl

		TweenService:Create(
			uiScale,
			TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = if isMain then 1.12 else 1.0 }
		):Play()

		local riseHeight = if isMain then 7.5 else rng:NextNumber(5.0, 7.2)
		local driftX = if isMain then 0 else rng:NextNumber(-2.4, 2.4)
		local driftZ = if isMain then 0 else rng:NextNumber(-2.4, 2.4)
		local duration = if isMain then 1.45 else 1.15

		TweenService:Create(
			anchor,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = CFrame.new(worldPos + Vector3.new(driftX, riseHeight, driftZ)) }
		):Play()

		task.delay(duration * 0.55, function()
			if lbl.Parent then
				local fadeInfo = TweenInfo.new(duration * 0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				TweenService:Create(lbl, fadeInfo, { TextTransparency = 1 }):Play()
				TweenService:Create(stroke, fadeInfo, { Transparency = 1 }):Play()
			end
		end)

		task.delay(duration + 0.1, function()
			if anchor.Parent then
				anchor:Destroy()
			end
		end)
	end)
end

local function spawnFlying3DBills(originPos: Vector3, scale: number)
	local billCount = 12
	for i = 1, billCount do
		local bill = Instance.new("Part")
		bill.Name = "FlyingBanknote_" .. tostring(i)
		bill.Size = Vector3.new(1.55, 0.12, 0.78) * math.clamp(scale, 0.8, 1.25)
		bill.Color = if i % 2 == 0 then Color3.fromRGB(62, 224, 90) else Color3.fromRGB(92, 245, 114)
		bill.Material = Enum.Material.SmoothPlastic
		bill.Anchored = true
		bill.CanCollide = false
		bill.CanQuery = false
		bill.CanTouch = false
		bill.CastShadow = false
		bill.CFrame = CFrame.new(originPos) * CFrame.Angles(
			rng:NextNumber(0, math.pi * 2),
			rng:NextNumber(0, math.pi * 2),
			rng:NextNumber(0, math.pi * 2)
		)

		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Top
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 40
		sg.Parent = bill

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = "$"
		lbl.TextScaled = true
		lbl.TextColor3 = Color3.fromRGB(16, 108, 36)
		lbl.Parent = sg

		bill.Parent = workspace

		local angle = (i / billCount) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local radius = rng:NextNumber(4.5, 9.5) * math.clamp(scale, 0.85, 1.3)
		local peakY = rng:NextNumber(5.5, 10.5) * math.clamp(scale, 0.85, 1.3)
		local midPos = originPos + Vector3.new(math.cos(angle) * radius * 0.55, peakY, math.sin(angle) * radius * 0.55)
		local endPos = originPos + Vector3.new(math.cos(angle) * radius, 0.5, math.sin(angle) * radius)

		local tUp = rng:NextNumber(0.32, 0.46)
		local tDown = rng:NextNumber(0.42, 0.62)

		local upTween = TweenService:Create(
			bill,
			TweenInfo.new(tUp, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				CFrame = CFrame.new(midPos) * CFrame.Angles(
					rng:NextNumber(-3, 3),
					rng:NextNumber(-3, 3),
					rng:NextNumber(-3, 3)
				),
			}
		)
		upTween:Play()

		upTween.Completed:Once(function()
			if not bill.Parent then
				return
			end
			TweenService:Create(
				bill,
				TweenInfo.new(tDown, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{
					CFrame = CFrame.new(endPos) * CFrame.Angles(
						rng:NextNumber(-5, 5),
						rng:NextNumber(-5, 5),
						rng:NextNumber(-5, 5)
					),
					Transparency = 1,
				}
			):Play()
			TweenService:Create(
				lbl,
				TweenInfo.new(tDown, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ TextTransparency = 1 }
			):Play()
			task.delay(tDown + 0.08, function()
				if bill.Parent then
					bill:Destroy()
				end
			end)
		end)
	end
end

local function playClaimExplosion(claimingPlayer: Player?, burstPos: Vector3, amount: number, scale: number)
	-- 1) Banknote rain ParticleEmitter burst
	local emitterPart = Instance.new("Part")
	emitterPart.Name = "OfflineCashBurstFX"
	emitterPart.Size = Vector3.new(3.5 * scale, 1.5, 3.5 * scale)
	emitterPart.CFrame = CFrame.new(burstPos)
	emitterPart.Transparency = 1
	emitterPart.Anchored = true
	emitterPart.CanCollide = false
	emitterPart.CanQuery = false
	emitterPart.CanTouch = false
	emitterPart.Parent = workspace

	local billsEmitter = Instance.new("ParticleEmitter")
	billsEmitter.Name = "BanknoteRain"
	billsEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(110, 255, 130)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(54, 218, 84)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(32, 174, 58)),
	})
	billsEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9 * scale),
		NumberSequenceKeypoint.new(0.7, 1.15 * scale),
		NumberSequenceKeypoint.new(1, 0.25),
	})
	billsEmitter.Squash = NumberSequence.new(0.45) -- Rectangular banknote silhouette
	billsEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.75, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	billsEmitter.Lifetime = NumberRange.new(1.0, 1.75)
	billsEmitter.Speed = NumberRange.new(18, 34)
	billsEmitter.SpreadAngle = Vector2.new(58, 58)
	billsEmitter.Acceleration = Vector3.new(0, -44, 0)
	billsEmitter.Drag = 1.6
	billsEmitter.RotSpeed = NumberRange.new(-320, 320)
	billsEmitter.Rotation = NumberRange.new(0, 360)
	billsEmitter.EmissionDirection = Enum.NormalId.Top
	billsEmitter.LightEmission = 0.25
	billsEmitter.Rate = 0
	billsEmitter.Parent = emitterPart

	local sparkleEmitter = Instance.new("ParticleEmitter")
	sparkleEmitter.Name = "GoldCashSparkles"
	sparkleEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 248, 145)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(98, 255, 132)),
	})
	sparkleEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65 * scale),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkleEmitter.Lifetime = NumberRange.new(0.6, 1.15)
	sparkleEmitter.Speed = NumberRange.new(14, 26)
	sparkleEmitter.SpreadAngle = Vector2.new(80, 80)
	sparkleEmitter.LightEmission = 0.8
	sparkleEmitter.Rate = 0
	sparkleEmitter.Parent = emitterPart

	billsEmitter:Emit(PlatformUI.ScaleEmitCount(52))
	sparkleEmitter:Emit(PlatformUI.ScaleEmitCount(24))

	task.delay(2.2, function()
		if emitterPart.Parent then
			emitterPart:Destroy()
		end
	end)

	-- 2) 3D fluttering dollar bills
	spawnFlying3DBills(burstPos, scale)

	-- 3) Floating green "+$X" popups (main + scattered mini bursts)
	local formatted = "+" .. formatCashCompact(amount)
	spawnFloatingCashPopup(burstPos + Vector3.new(0, 1.2, 0), formatted, true, 0)
	for i = 1, 4 do
		local offset = Vector3.new(rng:NextNumber(-2.8, 2.8), rng:NextNumber(0.2, 2.0), rng:NextNumber(-2.8, 2.8))
		spawnFloatingCashPopup(burstPos + offset, formatted, false, i * 0.09)
	end

	-- 4) Sound & toast for the claiming owner
	local localPlayer = Players.LocalPlayer
	if claimingPlayer == localPlayer then
		UISounds.PlayCashCollect()
		CandyNotify.Show(
			string.format('💰 Claimed <font color="#52FF7A">%s</font> Offline Cash! 😈', formatted),
			3.5
		)
	end
end

function OfflineCashVisuals.Init()
	if initialized then
		return
	end
	initialized = true

	-- Stationary top-center ScreenGui visible ONLY inside the player's own base/plot
	task.spawn(initOfflineEarningsHud)

	-- Listen for server claim explosion broadcasts
	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("Remotes")
		local claimedRemote = remotes:WaitForChild("OfflineCashClaimed") :: RemoteEvent
		claimedRemote.OnClientEvent:Connect(function(claimingPlayer: any, burstPos: any, amount: any, scale: any)
			if typeof(burstPos) ~= "Vector3" or type(amount) ~= "number" or amount <= 0 then
				return
			end
			local pileScale = if type(scale) == "number" then scale else 1
			local owner = if typeof(claimingPlayer) == "Instance" and claimingPlayer:IsA("Player")
				then claimingPlayer
				else nil
			playClaimExplosion(owner, burstPos, amount, pileScale)
		end)
	end)
end

return OfflineCashVisuals
