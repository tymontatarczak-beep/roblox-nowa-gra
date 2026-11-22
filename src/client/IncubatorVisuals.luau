--!strict
-- Client-side visuals for all base Incubator Pads (Plot_1..Plot_6/IncubatorPads/Pad_1..Pad_6):
-- 1) Enforces owner-only ProximityPrompt visibility for both IncubatePrompt ("Empty") and HatchPrompt ("Ready").
-- 2) Spawns and smoothly animates the growing 3D Core (0.7x -> 1.8x..3.4x based on hidden SizeLevel),
--    floating + rotating above the pad with rarity-colored energy sparks.
-- 3) Tracks server RemainingTime + GameState/Phase for x30 Meteor Shower boost visuals:
--    pulsing gold-purple "⚡ x30 SHOWER BOOST!" above timer, faster spin/growth, and boosted colorful sparks.
-- 4) Switches to gold-green "✨ READY!" with stronger aura at 00:00.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))

local START_SCALE = 0.7
local SHOWER_SPEED_MULT = 30
local READY_TEXT_COLOR = Color3.fromRGB(195, 255, 92)
local READY_STROKE_COLOR = Color3.fromRGB(16, 24, 12)
local BOOST_GOLD = Color3.fromRGB(255, 224, 65)
local BOOST_PURPLE = Color3.fromRGB(214, 108, 255)

type PadTimerRig = {
	Anchor: Part,
	Billboard: BillboardGui,
	BoostLabel: TextLabel,
	StatusLabel: TextLabel,
	StatusStroke: UIStroke,
	BarBg: Frame,
	BarFill: Frame,
}

type PadVisual = {
	Pad: Model,
	Deck: BasePart,
	CoreModel: Model,
	TimerRig: PadTimerRig,
	BaseHalfHeight: number,
	StartScale: number,
	EndScale: number,
	Token: number,
	Duration: number,
	LastServerRemaining: number,
	LastServerSyncClock: number,
	RarityColor: Color3,
	State: string,
	PhaseOffset: number,
	Angle: number,
	SparksAttachment: Attachment,
	Sparks: ParticleEmitter,
	Light: PointLight,
	LastScale: number,
	LastRemainingSec: number,
	AppliedReadyLook: boolean,
	AppliedBoostLook: boolean,
}

local IncubatorVisuals = {}

local watchedPads: { [Model]: boolean } = {}
local padTimerRigs: { [Model]: PadTimerRig } = {}
local activeVisuals: { [Model]: PadVisual } = {}
local currentPhase = "Active"

local function formatTime(seconds: number): string
	local clamped = math.max(0, math.ceil(seconds))
	local mins = clamped // 60
	local secs = clamped % 60
	return string.format("%02d:%02d", mins, secs)
end

local function computeEndScale(sizeLevel: number): number
	local tSize = math.clamp((sizeLevel - 1) / 999, 0, 1)
	return 1.8 + 1.6 * (tSize ^ 0.75) -- ~1.8x for small up to ~3.4x for 800-1000 giants
end

local function addStroke(parent: Instance, thickness: number, color: Color3, applyMode: Enum.ApplyStrokeMode?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	if applyMode then
		stroke.ApplyStrokeMode = applyMode
	end
	stroke.Parent = parent
	return stroke
end

local function applyNormalSparks(vis: PadVisual)
	vis.Sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.4, vis.RarityColor),
		ColorSequenceKeypoint.new(1, vis.RarityColor:Lerp(Color3.new(1, 1, 1), 0.3)),
	})
	vis.Sparks.Rate = 12
	vis.Sparks.Speed = NumberRange.new(2.2, 4.2)
	vis.Sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.24),
		NumberSequenceKeypoint.new(0.6, 0.16),
		NumberSequenceKeypoint.new(1, 0),
	})
	vis.Light.Color = vis.RarityColor
	vis.Light.Brightness = 1.2
	vis.Light.Range = 10
end

local function applyShowerBoostSparks(vis: PadVisual)
	vis.Sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.3, BOOST_GOLD),
		ColorSequenceKeypoint.new(0.65, BOOST_PURPLE),
		ColorSequenceKeypoint.new(1, vis.RarityColor),
	})
	vis.Sparks.Rate = 48
	vis.Sparks.Speed = NumberRange.new(3.8, 7.2)
	vis.Sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.38),
		NumberSequenceKeypoint.new(0.55, 0.24),
		NumberSequenceKeypoint.new(1, 0),
	})
	vis.Light.Color = BOOST_GOLD:Lerp(BOOST_PURPLE, 0.35)
	vis.Light.Brightness = 2.2
	vis.Light.Range = 14
end

local function getPadTopY(deck: BasePart): number
	-- PadDeck is a cylinder rotated 90 deg around Z, so top Y = deck.Position.Y + deck.Size.X * 0.5
	return deck.Position.Y + deck.Size.X * 0.5
end

local function ensureTimerRig(pad: Model, deck: BasePart): PadTimerRig
	local existing = padTimerRigs[pad]
	if existing and existing.Anchor.Parent and existing.Billboard.Parent then
		return existing
	end

	-- Remove any legacy BillboardGui attached directly to the rotated cylinder deck or old TimerAnchor
	local legacyDeckGui = deck:FindFirstChild("IncubatorStatusGui")
	if legacyDeckGui then
		legacyDeckGui:Destroy()
	end
	local oldAnchor = pad:FindFirstChild("TimerAnchor")
	if oldAnchor then
		oldAnchor:Destroy()
	end

	local padCenter = deck.Position
	local padTopY = getPadTopY(deck)

	-- Dedicated unrotated invisible anchor part so BillboardGui always sits straight above the orb
	local anchor = Instance.new("Part")
	anchor.Name = "TimerAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.CFrame = CFrame.new(padCenter.X, padTopY + 5, padCenter.Z)
	anchor.Parent = pad

	local bb = Instance.new("BillboardGui")
	bb.Name = "IncubatorStatusGui"
	bb.Adornee = anchor
	bb.Size = UDim2.fromOffset(230, 88)
	bb.StudsOffset = Vector3.zero
	bb.StudsOffsetWorldSpace = Vector3.zero
	bb.ExtentsOffset = Vector3.zero
	bb.ExtentsOffsetWorldSpace = Vector3.zero
	bb.AlwaysOnTop = true
	bb.MaxDistance = 60
	bb.ResetOnSpawn = false
	bb.Enabled = false
	bb.Parent = anchor

	local boostLabel = Instance.new("TextLabel")
	boostLabel.Name = "ShowerBoostText"
	boostLabel.AnchorPoint = Vector2.new(0.5, 0)
	boostLabel.Position = UDim2.new(0.5, 0, 0, 0)
	boostLabel.Size = UDim2.new(1, 0, 0, 26)
	boostLabel.BackgroundTransparency = 1
	boostLabel.Font = Enum.Font.FredokaOne
	boostLabel.Text = "⚡ x30 SHOWER BOOST!"
	boostLabel.TextScaled = true
	boostLabel.TextXAlignment = Enum.TextXAlignment.Center
	boostLabel.TextColor3 = BOOST_GOLD
	boostLabel.Visible = false
	boostLabel.ZIndex = 3
	boostLabel.Parent = bb
	addStroke(boostLabel, 3.6, Color3.fromRGB(14, 10, 24))

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "StatusText"
	statusLabel.AnchorPoint = Vector2.new(0.5, 0)
	statusLabel.Position = UDim2.new(0.5, 0, 0, 28)
	statusLabel.Size = UDim2.new(0.86, 0, 0, 34)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Font = Enum.Font.FredokaOne
	statusLabel.Text = "00:00"
	statusLabel.TextScaled = true
	statusLabel.TextXAlignment = Enum.TextXAlignment.Center
	statusLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	statusLabel.ZIndex = 2
	statusLabel.Parent = bb
	local statusStroke = addStroke(statusLabel, 4.5, Color3.fromRGB(10, 12, 18))

	local barBg = Instance.new("Frame")
	barBg.Name = "ProgressBarBg"
	barBg.AnchorPoint = Vector2.new(0.5, 0)
	barBg.Position = UDim2.new(0.5, 0, 0, 66)
	barBg.Size = UDim2.new(0.74, 0, 0, 14)
	barBg.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
	barBg.BackgroundTransparency = 0.25
	barBg.BorderSizePixel = 0
	barBg.ClipsDescendants = true
	barBg.ZIndex = 1
	barBg.Parent = bb

	local barBgCorner = Instance.new("UICorner")
	barBgCorner.CornerRadius = UDim.new(1, 0)
	barBgCorner.Parent = barBg
	addStroke(barBg, 2.5, Color3.fromRGB(12, 15, 22), Enum.ApplyStrokeMode.Border)

	local barFill = Instance.new("Frame")
	barFill.Name = "Fill"
	barFill.Position = UDim2.fromScale(0, 0)
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = Color3.fromRGB(120, 220, 255)
	barFill.BorderSizePixel = 0
	barFill.ZIndex = 2
	barFill.Parent = barBg

	local barFillCorner = Instance.new("UICorner")
	barFillCorner.CornerRadius = UDim.new(1, 0)
	barFillCorner.Parent = barFill

	local rig: PadTimerRig = {
		Anchor = anchor,
		Billboard = bb,
		BoostLabel = boostLabel,
		StatusLabel = statusLabel,
		StatusStroke = statusStroke,
		BarBg = barBg,
		BarFill = barFill,
	}
	padTimerRigs[pad] = rig
	return rig
end

local function destroyTimerRig(pad: Model)
	local rig = padTimerRigs[pad]
	if not rig then
		return
	end
	padTimerRigs[pad] = nil
	if rig.Anchor.Parent then
		rig.Anchor:Destroy()
	end
end

local function hideTimerRig(pad: Model)
	local rig = padTimerRigs[pad]
	if not rig then
		return
	end
	rig.Billboard.Enabled = false
	rig.BoostLabel.Visible = false
	local deck = pad.PrimaryPart or pad:FindFirstChild("PadDeck")
	if deck and deck:IsA("BasePart") and rig.Anchor.Parent then
		local padCenter = deck.Position
		rig.Anchor.CFrame = CFrame.new(padCenter.X, getPadTopY(deck) + 5, padCenter.Z)
	end
end

local function destroyPadVisual(pad: Model)
	local vis = activeVisuals[pad]
	if vis then
		activeVisuals[pad] = nil
		if vis.CoreModel.Parent then
			vis.CoreModel:Destroy()
		end
		if vis.SparksAttachment.Parent then
			vis.SparksAttachment:Destroy()
		end
	end
	hideTimerRig(pad)
end

local function buildPadVisual(pad: Model, deck: BasePart): PadVisual?
	local rawZone = pad:GetAttribute("CoreZone")
	local rawMeteorId = pad:GetAttribute("CoreMeteorId")
	local rawRarity = pad:GetAttribute("CoreRarity")
	local rawSizeLevel = pad:GetAttribute("CoreSizeLevel")
	local rawDuration = pad:GetAttribute("Duration")
	local rawRemaining = pad:GetAttribute("RemainingTime")
	local rawToken = pad:GetAttribute("IncubationToken")
	local rawState = pad:GetAttribute("State")

	if type(rawZone) ~= "number" or type(rawMeteorId) ~= "number" or type(rawDuration) ~= "number" then
		return nil
	end

	local rarity: MeteorConfig.Rarity = if type(rawRarity) == "string" then (rawRarity :: any) else "Common"
	local rarityColor = MeteorConfig.GetRarityColor(rarity)
	local sizeLevel = if type(rawSizeLevel) == "number" then rawSizeLevel else 1
	local state = if type(rawState) == "string" then rawState else "Incubating"
	local duration = math.max(1, rawDuration)
	local remaining = if type(rawRemaining) == "number" then math.clamp(rawRemaining, 0, duration) else duration
	local token = if type(rawToken) == "number" then rawToken else 0

	local coreModel = CoreVisuals.BuildCore(rawZone, rawMeteorId, 1.0, true)
	if not coreModel then
		return nil
	end
	coreModel.Name = "IncubatingCoreClient"

	for _, desc in coreModel:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end

	local bbCFrame, bbSize = coreModel:GetBoundingBox()
	-- Recenter pivot cleanly to bounding-box center so ScaleTo & rotation stay centered
	local pivotOffset = coreModel:GetPivot():ToObjectSpace(bbCFrame).Position
	if pivotOffset.Magnitude > 0.001 then
		for _, desc in coreModel:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.CFrame = desc.CFrame - pivotOffset
			end
		end
	end

	local baseHalfHeight = math.max(0.55, bbSize.Y * 0.5)
	coreModel.Parent = pad

	-- Energy sparks rising from the pad deck + soft rarity PointLight
	local att = Instance.new("Attachment")
	att.Name = "IncubatorSparksAttachment"
	-- Deck is a cylinder rotated 90 deg around Z, so +X in local space is +Y in world space
	att.Position = Vector3.new(deck.Size.X * 0.5 + 0.05, 0, 0)
	att.Parent = deck

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "IncubatorEnergySparks"
	sparks.LightEmission = 0.9
	sparks.Lifetime = NumberRange.new(0.85, 1.45)
	sparks.EmissionDirection = Enum.NormalId.Right -- local +X == world +Y on rotated Cylinder
	sparks.SpreadAngle = Vector2.new(38, 38)
	sparks.Drag = 1.2
	sparks.Parent = att

	local light = Instance.new("PointLight")
	light.Name = "IncubatorLight"
	light.Parent = att

	-- Reuse the dedicated unrotated TimerAnchor + BillboardGui for this pad
	local timerRig = ensureTimerRig(pad, deck)
	local initialScale = if state == "Ready" then computeEndScale(sizeLevel) else START_SCALE
	local deckPos = deck.Position
	local deckTopY = getPadTopY(deck)
	local initialCoreY = deckTopY + 0.72 + baseHalfHeight * initialScale
	local initialTopY = initialCoreY + baseHalfHeight * initialScale

	timerRig.Anchor.CFrame = CFrame.new(deckPos.X, initialTopY + 2.4, deckPos.Z)
	timerRig.BoostLabel.Visible = false
	timerRig.StatusLabel.Text = formatTime(remaining)
	timerRig.StatusLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	timerRig.StatusStroke.Color = Color3.fromRGB(10, 12, 18)
	timerRig.BarBg.Visible = state ~= "Ready"
	timerRig.BarFill.BackgroundColor3 = rarityColor
	timerRig.BarFill.Size = UDim2.fromScale(math.clamp(1 - (remaining / duration), 0, 1), 1)
	timerRig.Billboard.Enabled = true

	local padIndex = pad:GetAttribute("PadIndex")
	local phase = (if type(padIndex) == "number" then padIndex else 1) * 1.13

	local vis: PadVisual = {
		Pad = pad,
		Deck = deck,
		CoreModel = coreModel,
		TimerRig = timerRig,
		BaseHalfHeight = baseHalfHeight,
		StartScale = START_SCALE,
		EndScale = computeEndScale(sizeLevel),
		Token = token,
		Duration = duration,
		LastServerRemaining = remaining,
		LastServerSyncClock = os.clock(),
		RarityColor = rarityColor,
		State = state,
		PhaseOffset = phase,
		Angle = phase,
		SparksAttachment = att,
		Sparks = sparks,
		Light = light,
		LastScale = -1,
		LastRemainingSec = -1,
		AppliedReadyLook = false,
		AppliedBoostLook = false,
	}

	applyNormalSparks(vis)
	return vis
end

local function updatePadPrompts(plot: Model, pad: Model, localUserId: number)
	local deck = pad.PrimaryPart or pad:FindFirstChild("PadDeck")
	if not (deck and deck:IsA("BasePart")) then
		return
	end
	local ownerId = plot:GetAttribute("OwnerUserId")
	local isOwn = ownerId == localUserId
	local state = pad:GetAttribute("State")

	local incPrompt = deck:FindFirstChild("IncubatePrompt")
	if incPrompt and incPrompt:IsA("ProximityPrompt") then
		incPrompt.Enabled = isOwn and state == "Empty"
	end

	local hatchPrompt = deck:FindFirstChild("HatchPrompt")
	if hatchPrompt and hatchPrompt:IsA("ProximityPrompt") then
		hatchPrompt.Enabled = isOwn and state == "Ready"
	end
end

local function syncPadState(plot: Model, pad: Model, localUserId: number)
	updatePadPrompts(plot, pad, localUserId)

	local state = pad:GetAttribute("State")
	if state == "Incubating" or state == "Ready" then
		local existing = activeVisuals[pad]
		local rawToken = pad:GetAttribute("IncubationToken")
		local token = if type(rawToken) == "number" then rawToken else 0
		if existing and existing.Token == token then
			existing.State = state
			local rawRem = pad:GetAttribute("RemainingTime")
			if type(rawRem) == "number" then
				existing.LastServerRemaining = math.clamp(rawRem, 0, existing.Duration)
				existing.LastServerSyncClock = os.clock()
			end
			return
		end

		destroyPadVisual(pad)
		local deck = pad.PrimaryPart or pad:FindFirstChild("PadDeck")
		if deck and deck:IsA("BasePart") then
			local vis = buildPadVisual(pad, deck)
			if vis then
				activeVisuals[pad] = vis
			end
		end
	else
		destroyPadVisual(pad)
	end
end

local function watchPad(plot: Model, pad: Instance, localUserId: number)
	if not pad:IsA("Model") or watchedPads[pad] then
		return
	end
	watchedPads[pad] = true

	local function refresh()
		syncPadState(plot, pad, localUserId)
	end

	pad:GetAttributeChangedSignal("State"):Connect(refresh)
	pad:GetAttributeChangedSignal("IncubationToken"):Connect(refresh)
	pad:GetAttributeChangedSignal("CoreMeteorId"):Connect(refresh)
	pad:GetAttributeChangedSignal("RemainingTime"):Connect(function()
		local vis = activeVisuals[pad]
		local rawRem = pad:GetAttribute("RemainingTime")
		if vis and type(rawRem) == "number" then
			vis.LastServerRemaining = math.clamp(rawRem, 0, vis.Duration)
			vis.LastServerSyncClock = os.clock()
		end
	end)
	plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
		updatePadPrompts(plot, pad, localUserId)
	end)

	local deck = pad.PrimaryPart or pad:FindFirstChild("PadDeck")
	if deck and deck:IsA("BasePart") then
		ensureTimerRig(pad, deck)
		deck.ChildAdded:Connect(function(child)
			if child.Name == "IncubatePrompt" or child.Name == "HatchPrompt" then
				updatePadPrompts(plot, pad, localUserId)
			end
		end)
	end

	pad.AncestryChanged:Connect(function(_, parent)
		if not parent then
			destroyPadVisual(pad)
			destroyTimerRig(pad)
			watchedPads[pad] = nil
		end
	end)

	refresh()
end

local function watchPlot(plot: Instance, localUserId: number)
	if not plot:IsA("Model") then
		return
	end

	local function hookPadsFolder(padsFolder: Instance)
		padsFolder.ChildAdded:Connect(function(child)
			watchPad(plot, child, localUserId)
		end)
		for _, child in padsFolder:GetChildren() do
			watchPad(plot, child, localUserId)
		end
	end

	local existing = plot:FindFirstChild("IncubatorPads")
	if existing then
		hookPadsFolder(existing)
	else
		plot.ChildAdded:Connect(function(child)
			if child.Name == "IncubatorPads" then
				hookPadsFolder(child)
			end
		end)
	end
end

function IncubatorVisuals.Init()
	local localUserId = Players.LocalPlayer.UserId

	-- Track ReplicatedStorage/GameState/Phase for x30 Meteor Shower visual feedback
	task.spawn(function()
		local gameState = ReplicatedStorage:WaitForChild("GameState")
		local phaseObj = gameState:WaitForChild("Phase")
		if phaseObj:IsA("StringValue") then
			currentPhase = phaseObj.Value
			phaseObj.Changed:Connect(function(newPhase: string)
				currentPhase = newPhase
			end)
		end
	end)

	task.spawn(function()
		while workspace:GetAttribute("MapReady") ~= true do
			task.wait(0.1)
		end
		local plotsFolder = workspace:WaitForChild("PlotSpawns")
		plotsFolder.ChildAdded:Connect(function(child)
			watchPlot(child, localUserId)
		end)
		for _, child in plotsFolder:GetChildren() do
			watchPlot(child, localUserId)
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		local animClock = os.clock()
		local clampedDt = math.min(dt, 0.05)
		local isShower = currentPhase == "Shower"
		local speed = if isShower then SHOWER_SPEED_MULT else 1

		for pad, vis in activeVisuals do
			if not pad.Parent or not vis.CoreModel.Parent or not vis.TimerRig.Anchor.Parent then
				destroyPadVisual(pad)
				continue
			end

			local rig = vis.TimerRig
			rig.Billboard.Enabled = true

			local sinceSync = math.max(0, animClock - vis.LastServerSyncClock)
			local remaining = math.clamp(vis.LastServerRemaining - sinceSync * speed, 0, vis.Duration)
			local progress = math.clamp(1 - (remaining / vis.Duration), 0, 1)
			local isReady = vis.State == "Ready" or remaining <= 0.001

			local currentScale: number
			local rotSpeed: number
			if isReady then
				local pulse = 1 + 0.055 * math.sin(animClock * 4.5 + vis.PhaseOffset)
				currentScale = vis.EndScale * pulse
				rotSpeed = 0.85

				if vis.AppliedBoostLook then
					vis.AppliedBoostLook = false
					rig.BoostLabel.Visible = false
				end

				if not vis.AppliedReadyLook then
					vis.AppliedReadyLook = true
					rig.BoostLabel.Visible = false
					rig.StatusLabel.Text = "✨ READY!"
					rig.StatusLabel.TextColor3 = READY_TEXT_COLOR
					rig.StatusStroke.Color = READY_STROKE_COLOR
					rig.BarBg.Visible = false
					vis.Sparks.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
						ColorSequenceKeypoint.new(0.4, vis.RarityColor),
						ColorSequenceKeypoint.new(1, READY_TEXT_COLOR),
					})
					vis.Sparks.Rate = 28
					vis.Sparks.Speed = NumberRange.new(3.4, 5.8)
					vis.Sparks.Size = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.34),
						NumberSequenceKeypoint.new(0.6, 0.22),
						NumberSequenceKeypoint.new(1, 0),
					})
					vis.Light.Color = vis.RarityColor
					vis.Light.Brightness = 2.0
					vis.Light.Range = 14
				end
			else
				currentScale = vis.StartScale + (vis.EndScale - vis.StartScale) * progress
				rotSpeed = if isShower then 3.2 else 0.55

				if isShower then
					if not vis.AppliedBoostLook then
						vis.AppliedBoostLook = true
						rig.BoostLabel.Visible = true
						applyShowerBoostSparks(vis)
					end
					local pulseAlpha = 0.5 + 0.5 * math.sin(animClock * 9.5 + vis.PhaseOffset)
					rig.BoostLabel.TextColor3 = BOOST_GOLD:Lerp(BOOST_PURPLE, pulseAlpha)
					local boostW = 0.96 + 0.08 * math.sin(animClock * 9.5 + vis.PhaseOffset)
					rig.BoostLabel.Size = UDim2.new(boostW, 0, 0, 26)
				elseif vis.AppliedBoostLook then
					vis.AppliedBoostLook = false
					rig.BoostLabel.Visible = false
					applyNormalSparks(vis)
				end

				local remainingSec = math.ceil(remaining)
				if remainingSec ~= vis.LastRemainingSec then
					vis.LastRemainingSec = remainingSec
					rig.StatusLabel.Text = formatTime(remaining)
				end
				rig.BarBg.Visible = true
				rig.BarFill.Size = UDim2.fromScale(progress, 1)
			end

			if math.abs(currentScale - vis.LastScale) > 0.002 then
				vis.LastScale = currentScale
				vis.CoreModel:ScaleTo(currentScale)
			end

			local deckPos = vis.Deck.Position
			local deckTopY = getPadTopY(vis.Deck)
			local bobSpeed = if isShower and not isReady then 5.5 else 2.2
			local bob = math.sin(animClock * bobSpeed + vis.PhaseOffset) * 0.22
			local coreY = deckTopY + 0.72 + vis.BaseHalfHeight * currentScale + bob
			vis.Angle += clampedDt * rotSpeed

			vis.CoreModel:PivotTo(CFrame.new(deckPos.X, coreY, deckPos.Z) * CFrame.Angles(0, vis.Angle, 0))

			-- Move unrotated TimerAnchor straight above the top of the growing core (+2.4 studs clearance)
			local topOfOrbY = coreY + vis.BaseHalfHeight * currentScale
			rig.Anchor.CFrame = CFrame.new(deckPos.X, topOfOrbY + 2.4, deckPos.Z)
		end
	end)
end

return IncubatorVisuals
