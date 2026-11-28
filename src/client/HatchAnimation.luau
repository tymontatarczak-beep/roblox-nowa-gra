--!strict
-- Client-side 3-phase candy Goober hatching animation (non-blocking):
--   Phase 1 (~0.85s): Core shakes faster & harder with squash-and-stretch, intensifying glow & rarity sparks.
--   Phase 2 (~0.95s): Flash + shattering shards + ground neon shockwave ring + particle burst;
--                     3D Goober leaps upward with 360° spin & elastic pop (0.1 -> 1.15 -> 1.0) + candy 3D name & "+$X/s".
--   Phase 3 (~0.55s): Goober arcs parabolically into the owner's HumanoidRootPart with glowing Trail & sparks,
--                     shrinking smoothly into a arrival burst + hotbar slot bounce for the local player.
-- ZERO external rbxassetid:// assets.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))
local PickaxeBar = require(script.Parent.PickaxeBar)
local CandyNotify = require(script.Parent.CandyNotify)
local PlatformUI = require(script.Parent.PlatformUI)
local UISounds = require(script.Parent.UISounds)

local HatchAnimation = {}

local PHASE1_DURATION = 0.85
local PHASE2_DURATION = 0.95
local PHASE3_DURATION = 0.55
local GRAVITY = Vector3.new(0, -34, 0)

local rng = Random.new()
local fxFolder: Folder

local function computeEndScale(sizeLevel: number): number
	return ZoneConfig.GetOrbVisualScale(sizeLevel)
end

local function recenterModel(model: Model): number
	local bbCFrame, bbSize = model:GetBoundingBox()
	local pivotOffset = model:GetPivot():ToObjectSpace(bbCFrame).Position
	if pivotOffset.Magnitude > 0.001 then
		for _, desc in model:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.CFrame = desc.CFrame - pivotOffset
			end
		end
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end
	return math.max(0.55, bbSize.Y * 0.5)
end

local function addStroke(parent: Instance, thickness: number, color: Color3): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = parent
	return stroke
end

local function playCosmicUiFlash(flashTier: string?)
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer and localPlayer:FindFirstChild("PlayerGui")
	if not playerGui then
		return
	end

	local isEternal = flashTier == "Eternal"
	local isSecret = flashTier == "Secret"

	local flashGui = Instance.new("ScreenGui")
	flashGui.Name = if isEternal then "EternalHatchFlashGui" elseif isSecret then "SecretHatchFlashGui" else "CosmicHatchFlashGui"
	flashGui.ResetOnSpawn = false
	flashGui.IgnoreGuiInset = true
	flashGui.DisplayOrder = 50
	flashGui.Parent = playerGui

	local overlay = Instance.new("Frame")
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.new(1, 1, 1)
	overlay.BackgroundTransparency = if isEternal then 0.08 elseif isSecret then 0.16 else 0.28
	overlay.BorderSizePixel = 0
	overlay.Parent = flashGui

	local grad = Instance.new("UIGradient")
	grad.Rotation = 45
	grad.Color = if isEternal
		then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(78, 255, 232)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(178, 64, 255)),
		})
		elseif isSecret then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 238, 152)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(192, 246, 255)),
		})
		else ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(85, 20, 195)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(168, 65, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 218, 72)),
		})
	grad.Parent = overlay

	local tw = TweenService:Create(
		overlay,
		TweenInfo.new(if isEternal then 0.95 elseif isSecret then 0.8 else 0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	)
	tw:Play()
	tw.Completed:Once(function()
		if flashGui.Parent then
			flashGui:Destroy()
		end
	end)
end

local function spawnShatterEffects(
	centerPos: Vector3,
	deckTopY: number,
	rarityColor: Color3,
	baseScale: number,
	rarity: MeteorConfig.Rarity?
)
	local isEternal = rarity == "Eternal"
	local isSecret = rarity == "Secret"
	local isCosmic = rarity == "Cosmic"
	local isMythic = rarity == "Mythic"
	local isHighTier = isEternal or isSecret or isCosmic or isMythic or rarity == "Legendary"
	local brightColor = if isEternal
		then Color3.fromRGB(142, 255, 244)
		elseif isSecret then Color3.fromRGB(255, 255, 255)
		elseif isCosmic then Color3.fromRGB(178, 96, 255)
		elseif isMythic then Color3.fromRGB(255, 68, 86)
		else rarityColor:Lerp(Color3.new(1, 1, 1), 0.55)
	local flashMult = if isEternal then 2.45 elseif isSecret then 2.15 elseif isCosmic then 1.85 elseif isMythic then 1.55 elseif isHighTier then 1.3 else 1.0

	-- 1. Bright flash sphere
	local flash = Instance.new("Part")
	flash.Name = "HatchFlashSphere"
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.new(1, 1, 1)
	flash.Transparency = 0.05
	flash.Size = Vector3.one * (1.2 * baseScale)
	flash.CFrame = CFrame.new(centerPos)
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.Parent = fxFolder

	TweenService:Create(flash, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * (4.6 * baseScale * flashMult),
		Transparency = 1,
		Color = brightColor,
	}):Play()
	task.delay(0.36, function()
		if flash.Parent then
			flash:Destroy()
		end
	end)

	-- 2. Expanding neon shockwave rings on the pad ground
	local ring = Instance.new("Part")
	ring.Name = "HatchShockwaveRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = rarityColor
	ring.Transparency = 0.08
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Size = Vector3.new(0.22, 2.2, 2.2)
	ring.CFrame = CFrame.new(centerPos.X, deckTopY + 0.14, centerPos.Z) * CFrame.Angles(0, 0, math.pi * 0.5)
	ring.Parent = fxFolder

	TweenService:Create(ring, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.06, 13.5 * flashMult, 13.5 * flashMult),
		Transparency = 1,
	}):Play()

	local innerRing = Instance.new("Part")
	innerRing.Name = "HatchShockwaveInner"
	innerRing.Shape = Enum.PartType.Cylinder
	innerRing.Material = Enum.Material.Neon
	innerRing.Color = brightColor
	innerRing.Transparency = 0.12
	innerRing.Anchored = true
	innerRing.CanCollide = false
	innerRing.CanQuery = false
	innerRing.CanTouch = false
	innerRing.CastShadow = false
	innerRing.Size = Vector3.new(0.14, 1.6, 1.6)
	innerRing.CFrame = CFrame.new(centerPos.X, deckTopY + 0.2, centerPos.Z) * CFrame.Angles(0, 0, math.pi * 0.5)
	innerRing.Parent = fxFolder

	TweenService:Create(innerRing, TweenInfo.new(0.34, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.05, 9.2 * flashMult, 9.2 * flashMult),
		Transparency = 1,
	}):Play()

	task.delay(0.56, function()
		if ring.Parent then
			ring:Destroy()
		end
		if innerRing.Parent then
			innerRing:Destroy()
		end
	end)

	-- 3. Star/spark particle explosion + flash PointLight
	local burstAnchor = Instance.new("Part")
	burstAnchor.Name = "HatchBurstAnchor"
	burstAnchor.Size = Vector3.one * 0.5
	burstAnchor.CFrame = CFrame.new(centerPos)
	burstAnchor.Transparency = 1
	burstAnchor.Anchored = true
	burstAnchor.CanCollide = false
	burstAnchor.CanQuery = false
	burstAnchor.CanTouch = false
	burstAnchor.Parent = fxFolder

	local burst = Instance.new("ParticleEmitter")
	burst.Color = if isEternal
		then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(78, 255, 232)),
			ColorSequenceKeypoint.new(0.35, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.7, Color3.fromRGB(224, 82, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(138, 42, 240)),
		})
		elseif isSecret then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.32, Color3.fromRGB(255, 236, 132)),
			ColorSequenceKeypoint.new(0.68, Color3.fromRGB(186, 246, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 142, 68)),
		})
		elseif isCosmic then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.28, Color3.fromRGB(255, 224, 88)),
			ColorSequenceKeypoint.new(0.65, Color3.fromRGB(160, 62, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(65, 10, 155)),
		})
		elseif isMythic then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 138, 120)),
			ColorSequenceKeypoint.new(0.7, Color3.fromRGB(255, 68, 86)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(235, 35, 55)),
		})
		else ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.35, brightColor),
			ColorSequenceKeypoint.new(1, rarityColor),
		})
	burst.LightEmission = 1
	burst.Rate = 0
	burst.Lifetime = NumberRange.new(0.45, 0.92)
	burst.Speed = NumberRange.new(13, 28)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Acceleration = Vector3.new(0, -14, 0)
	burst.RotSpeed = NumberRange.new(-180, 180)
	burst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.68 * flashMult),
		NumberSequenceKeypoint.new(0.5, 0.38 * flashMult),
		NumberSequenceKeypoint.new(1, 0),
	})
	burst.Parent = burstAnchor
	burst:Emit(PlatformUI.ScaleEmitCount(if isEternal then 128 elseif isSecret then 104 elseif isCosmic then 84 elseif isMythic then 68 elseif isHighTier then 54 else 44))

	local flashLight = Instance.new("PointLight")
	flashLight.Color = brightColor
	flashLight.Range = 20 * flashMult
	flashLight.Brightness = 4.5 * flashMult
	flashLight.Parent = burstAnchor
	TweenService:Create(flashLight, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Brightness = 0,
		Range = 4,
	}):Play()

	task.delay(1.0, function()
		if burstAnchor.Parent then
			burstAnchor:Destroy()
		end
	end)

	-- 4. Colorful spinning shatter shards + wave of 3D neon stars for Legendary & Mythic!
	type Shard = {
		part: Part,
		baseSize: Vector3,
		pos: Vector3,
		vel: Vector3,
		rot: CFrame,
		angVel: Vector3,
	}
	local shards: { Shard } = {}
	local shardCount = if isEternal then 32 elseif isSecret then 26 elseif isCosmic then 22 elseif isMythic then 18 elseif isHighTier then 14 else 10
	local eternalStarPalette = {
		Color3.fromRGB(78, 255, 232),
		Color3.new(1, 1, 1),
		Color3.fromRGB(168, 64, 255),
		Color3.fromRGB(224, 82, 255),
		Color3.fromRGB(168, 255, 250),
	}
	local secretStarPalette = {
		Color3.new(1, 1, 1),
		Color3.fromRGB(255, 236, 132),
		Color3.fromRGB(186, 246, 255),
		Color3.fromRGB(255, 198, 255),
		Color3.fromRGB(255, 128, 42),
	}
	local cosmicStarPalette = {
		Color3.fromRGB(150, 45, 255),
		Color3.fromRGB(255, 218, 72),
		Color3.fromRGB(96, 244, 255),
		Color3.new(1, 1, 1),
		Color3.fromRGB(65, 10, 155),
	}
	local mythicStarPalette = {
		Color3.fromRGB(255, 68, 86),
		Color3.fromRGB(235, 35, 55),
		Color3.fromRGB(255, 140, 120),
		Color3.new(1, 1, 1),
		Color3.fromRGB(168, 16, 34),
	}
	local legStarPalette = {
		Color3.fromRGB(255, 238, 96),
		Color3.fromRGB(255, 165, 38),
		Color3.new(1, 1, 1),
		rarityColor,
	}
	for i = 1, shardCount do
		local ang = (i - 1) * (math.pi * 2 / shardCount) + rng:NextNumber(-0.2, 0.2)
		local outDir = Vector3.new(math.cos(ang), rng:NextNumber(0.35, 0.9), math.sin(ang)).Unit
		local p = Instance.new("Part")
		p.Name = "HatchShard"
		p.Shape = Enum.PartType.Block
		local sz = if isHighTier
			then Vector3.one * rng:NextNumber(0.42, 0.72)
			else Vector3.new(rng:NextNumber(0.38, 0.68), rng:NextNumber(0.32, 0.62), rng:NextNumber(0.38, 0.68))
		p.Size = sz
		if isEternal then
			p.Color = eternalStarPalette[((i - 1) % #eternalStarPalette) + 1]
			p.Material = Enum.Material.Neon
		elseif isSecret then
			p.Color = secretStarPalette[((i - 1) % #secretStarPalette) + 1]
			p.Material = Enum.Material.Neon
		elseif isCosmic then
			p.Color = cosmicStarPalette[((i - 1) % #cosmicStarPalette) + 1]
			p.Material = Enum.Material.Neon
		elseif isMythic then
			p.Color = mythicStarPalette[((i - 1) % #mythicStarPalette) + 1]
			p.Material = Enum.Material.Neon
		elseif isHighTier then
			p.Color = legStarPalette[((i - 1) % #legStarPalette) + 1]
			p.Material = Enum.Material.Neon
		else
			p.Color = if i % 3 == 0 then Color3.new(1, 1, 1) elseif i % 2 == 0 then brightColor else rarityColor
			p.Material = if i % 2 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		local startPos = centerPos + outDir * 0.6
		p.CFrame = CFrame.new(startPos)
		p.Parent = fxFolder

		table.insert(shards, {
			part = p,
			baseSize = sz,
			pos = startPos,
			vel = outDir * rng:NextNumber(12, 20) + Vector3.new(0, rng:NextNumber(8, 14), 0),
			rot = CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), rng:NextNumber(0, 3)),
			angVel = Vector3.new(rng:NextNumber(-11, 11), rng:NextNumber(-11, 11), rng:NextNumber(-11, 11)),
		})
	end

	task.spawn(function()
		local elapsed = 0
		local duration = 0.62
		while elapsed < duration do
			local dt = RunService.RenderStepped:Wait()
			elapsed += math.min(dt, 0.05)
			local alpha = math.clamp(elapsed / duration, 0, 1)
			local scale = math.max(0.02, 1 - (alpha ^ 1.7))
			for _, s in shards do
				if s.part.Parent then
					s.vel += GRAVITY * math.min(dt, 0.05)
					s.pos += s.vel * math.min(dt, 0.05)
					s.rot *= CFrame.Angles(s.angVel.X * dt, s.angVel.Y * dt, s.angVel.Z * dt)
					s.part.Size = s.baseSize * scale
					s.part.CFrame = CFrame.new(s.pos) * s.rot
				end
			end
		end
		for _, s in shards do
			if s.part.Parent then
				s.part:Destroy()
			end
		end
	end)
end

local function spawnArrivalBurst(targetPlayer: Player, fallbackPos: Vector3, rarityColor: Color3)
	local char = targetPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hostParent: Instance = fxFolder
	local burstPart: Part? = nil
	local attachHost: Instance

	if hrp and hrp:IsA("BasePart") then
		attachHost = hrp
	else
		local anchor = Instance.new("Part")
		anchor.Name = "GooberArrivalAnchor"
		anchor.Size = Vector3.one * 0.5
		anchor.CFrame = CFrame.new(fallbackPos)
		anchor.Transparency = 1
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Parent = hostParent
		burstPart = anchor
		attachHost = anchor
	end

	local burst = Instance.new("ParticleEmitter")
	burst.Name = "GooberCatchBurst"
	burst.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.45, rarityColor:Lerp(Color3.new(1, 1, 1), 0.35)),
		ColorSequenceKeypoint.new(1, rarityColor),
	})
	burst.LightEmission = 1
	burst.Rate = 0
	burst.Lifetime = NumberRange.new(0.3, 0.65)
	burst.Speed = NumberRange.new(6, 14)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(0.6, 0.25),
		NumberSequenceKeypoint.new(1, 0),
	})
	burst.Parent = attachHost
	burst:Emit(PlatformUI.ScaleEmitCount(26))

	-- Brief celebratory rarity flash on the catching player's character
	if char and char.Parent then
		local existingFlash = char:FindFirstChild("GooberCatchFlash")
		if existingFlash then
			existingFlash:Destroy()
		end
		local hl = Instance.new("Highlight")
		hl.Name = "GooberCatchFlash"
		hl.FillColor = rarityColor:Lerp(Color3.new(1, 1, 1), 0.45)
		hl.FillTransparency = 0.25
		hl.OutlineColor = rarityColor
		hl.OutlineTransparency = 0.1
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = char

		local flashTween = TweenService:Create(
			hl,
			TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ FillTransparency = 1, OutlineTransparency = 1 }
		)
		flashTween:Play()
		flashTween.Completed:Once(function()
			if hl.Parent then
				hl:Destroy()
			end
		end)
	end

	task.delay(0.85, function()
		if burst.Parent then
			burst:Destroy()
		end
		if burstPart and burstPart.Parent then
			burstPart:Destroy()
		end
	end)
end

local function playHatchSequence(
	targetPlayer: Player,
	padPos: Vector3,
	deckTopY: number,
	zoneIndex: number,
	meteorId: number,
	meteorType: string,
	rarity: MeteorConfig.Rarity,
	gooberName: string,
	cashPerSec: number,
	sizeLevel: number,
	itemId: string,
	orbVisualType: string?
)
	local rarityColor = MeteorConfig.GetRarityColor(rarity)
	local endScale = computeEndScale(sizeLevel)

	-- =========================================================================
	-- PHASE 1: JUICY RIGHT-LEFT SHAKE & SWELL (~1.2–1.5s via TweenService)
	-- =========================================================================
	local coreModel = CoreVisuals.BuildCore(zoneIndex, meteorId, 1.0, true, orbVisualType)
	local coreBaseHalfH = 0.7
	if coreModel then
		coreModel.Name = "HatchingCoreFX"
		coreBaseHalfH = recenterModel(coreModel)
		coreModel:ScaleTo(endScale)
		coreModel.Parent = fxFolder
	end

	local coreCenter = Vector3.new(padPos.X, deckTopY + 0.24 + coreBaseHalfH * endScale, padPos.Z)

	-- Face the shaking Orb toward the owner player so the right-left rock reads clearly
	local faceYaw = 0
	local ownerCharPre = targetPlayer.Character
	local ownerHrpPre = ownerCharPre and ownerCharPre:FindFirstChild("HumanoidRootPart")
	if ownerHrpPre and ownerHrpPre:IsA("BasePart") then
		local toPlayerPre = Vector3.new(ownerHrpPre.Position.X - coreCenter.X, 0, ownerHrpPre.Position.Z - coreCenter.Z)
		if toPlayerPre.Magnitude > 0.1 then
			local _, yawPre, _ = CFrame.lookAt(Vector3.zero, toPlayerPre):ToEulerAnglesYXZ()
			faceYaw = yawPre
		end
	end

	local highlight: Highlight? = nil
	local coreLight: PointLight? = nil
	local crackSparks: ParticleEmitter? = nil

	if coreModel and coreModel.PrimaryPart then
		local hl = Instance.new("Highlight")
		hl.FillColor = Color3.new(1, 1, 1)
		hl.FillTransparency = 0.9
		hl.OutlineColor = rarityColor
		hl.OutlineTransparency = 0.2
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = coreModel
		highlight = hl

		local light = Instance.new("PointLight")
		light.Color = rarityColor
		light.Range = 12
		light.Brightness = 1.5
		light.Parent = coreModel.PrimaryPart
		coreLight = light

		local sparks = Instance.new("ParticleEmitter")
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.4, rarityColor),
			ColorSequenceKeypoint.new(1, rarityColor:Lerp(Color3.new(1, 1, 1), 0.3)),
		})
		sparks.LightEmission = 1
		sparks.Rate = 22
		sparks.Lifetime = NumberRange.new(0.28, 0.55)
		sparks.Speed = NumberRange.new(6, 14)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.34),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = coreModel.PrimaryPart
		crackSparks = sparks
	end

	local isLocalOwner = targetPlayer == Players.LocalPlayer
	local isEternalHatch = rarity == "Eternal"
	local isSecretHatch = rarity == "Secret"
	local isCosmicHatch = rarity == "Cosmic"
	local isHighRarity = isEternalHatch or isSecretHatch or isCosmicHatch or rarity == "Mythic" or rarity == "Legendary" or orbVisualType == "MagicOrb"

	-- TweenService-driven rotation (right-left rock) & scale (swell) drivers
	local tiltDriver = Instance.new("NumberValue")
	tiltDriver.Value = 0
	local scaleDriver = Instance.new("NumberValue")
	scaleDriver.Value = 1.0
	local hopDriver = Instance.new("NumberValue")
	hopDriver.Value = 0

	local baseSteps: { { dur: number, deg: number, swell: number, pitch: number, hop: number } } = {
		{ dur = 0.21, deg = 16, swell = 1.06, pitch = 0.90, hop = 0.14 },
		{ dur = 0.19, deg = -20, swell = 1.11, pitch = 1.02, hop = 0.18 },
		{ dur = 0.16, deg = 24, swell = 1.16, pitch = 1.14, hop = 0.22 },
		{ dur = 0.14, deg = -28, swell = 1.22, pitch = 1.28, hop = 0.28 },
		{ dur = 0.12, deg = 32, swell = 1.28, pitch = 1.42, hop = 0.34 },
		{ dur = 0.105, deg = -35, swell = 1.34, pitch = 1.56, hop = 0.40 },
		{ dur = 0.09, deg = 38, swell = 1.40, pitch = 1.72, hop = 0.46 },
	}
	if isHighRarity then
		table.insert(baseSteps, { dur = 0.08, deg = -40, swell = 1.45, pitch = 1.88, hop = 0.54 })
		table.insert(baseSteps, { dur = 0.075, deg = 42, swell = 1.50, pitch = 2.04, hop = 0.62 })
	end

	local shakeActive = true
	local shakeProgress = 0
	local updateConn = RunService.RenderStepped:Connect(function()
		if not shakeActive or not (coreModel and coreModel.Parent) then
			return
		end
		local curScale = math.max(0.1, endScale * scaleDriver.Value)
		local tiltRad = math.rad(tiltDriver.Value)
		local sideShift = math.sin(tiltRad) * 0.28
		local curPos = coreCenter + Vector3.new(sideShift, hopDriver.Value, 0)
		coreModel:ScaleTo(curScale)
		coreModel:PivotTo(CFrame.new(curPos) * CFrame.Angles(0, faceYaw, 0) * CFrame.Angles(0, 0, tiltRad))

		if highlight then
			highlight.FillTransparency = math.clamp(0.92 - (shakeProgress ^ 1.3) * 0.84, 0.06, 0.95)
		end
		if coreLight then
			coreLight.Brightness = 1.5 + (shakeProgress ^ 1.4) * 4.5
			coreLight.Range = 12 + shakeProgress * 11
		end
		if crackSparks then
			crackSparks.Rate = 22 + shakeProgress * 85
		end
	end)

	local totalSteps = #baseSteps
	for idx, step in baseSteps do
		shakeProgress = idx / (totalSteps + 1)
		if isLocalOwner then
			UISounds.PlayHatchShake(step.pitch)
		end
		if crackSparks and crackSparks.Parent then
			crackSparks:Emit(PlatformUI.ScaleEmitCount(5 + idx * 2))
		end

		local twInfo = TweenInfo.new(step.dur, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		local twTilt = TweenService:Create(tiltDriver, twInfo, { Value = step.deg })
		local twScale = TweenService:Create(scaleDriver, TweenInfo.new(step.dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = step.swell })
		local twHop = TweenService:Create(hopDriver, TweenInfo.new(step.dur * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), { Value = step.hop })
		twTilt:Play()
		twScale:Play()
		twHop:Play()
		twTilt.Completed:Wait()
	end

	-- Final quick anticipation swell to center right before popping!
	shakeProgress = 1
	if isLocalOwner then
		UISounds.PlayHatchCrack(1.85)
	end
	local finalDur = 0.13
	local finalTilt = TweenService:Create(tiltDriver, TweenInfo.new(finalDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = 0 })
	local finalScale = TweenService:Create(scaleDriver, TweenInfo.new(finalDur, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Value = if isHighRarity then 1.62 else 1.52 })
	finalTilt:Play()
	finalScale:Play()
	finalScale.Completed:Wait()

	shakeActive = false
	updateConn:Disconnect()
	tiltDriver:Destroy()
	scaleDriver:Destroy()
	hopDriver:Destroy()

	if coreModel and coreModel.Parent then
		coreModel:Destroy()
	end

	-- =========================================================================
	-- PHASE 2: HATCH & REVEAL (~0.95s)
	-- =========================================================================
	if isLocalOwner then
		UISounds.PlayHatchPop()
		UISounds.PlayHatchReveal(rarity)
		if isEternalHatch then
			playCosmicUiFlash("Eternal")
		elseif isSecretHatch then
			playCosmicUiFlash("Secret")
		elseif isCosmicHatch then
			playCosmicUiFlash("Cosmic")
		end
	end
	spawnShatterEffects(coreCenter, deckTopY, rarityColor, math.min(endScale * 0.65, 1.8), rarity)

	local hatchGooberScale = math.clamp(ZoneConfig.GetGooberVisualScale(sizeLevel, zoneIndex), 0.48, 2.6) * 1.25
	local gooberModel = GooberConfig.BuildGoober(zoneIndex, meteorId, hatchGooberScale, true, meteorType)
	gooberModel.Name = "HatchedGooberFX"
	local gooberHalfH = recenterModel(gooberModel)
	gooberModel:ScaleTo(0.1)
	gooberModel.Parent = fxFolder

	-- Face toward the owner player at the end of the 360° reveal spin
	local targetYaw = 0
	local ownerChar = targetPlayer.Character
	local ownerHrp = ownerChar and ownerChar:FindFirstChild("HumanoidRootPart")
	if ownerHrp and ownerHrp:IsA("BasePart") then
		local toPlayer = Vector3.new(ownerHrp.Position.X - coreCenter.X, 0, ownerHrp.Position.Z - coreCenter.Z)
		if toPlayer.Magnitude > 0.1 then
			-- Goober front is -Z, so CFrame.lookAt(0, toPlayer) gives exact facing yaw
			local _, yaw, _ = CFrame.lookAt(Vector3.zero, toPlayer):ToEulerAnglesYXZ()
			targetYaw = yaw
		end
	end

	-- Candy 3D BillboardGui above the newly hatched Goober (name + "+$X/s")
	local bbAnchor = Instance.new("Part")
	bbAnchor.Name = "HatchLabelAnchor"
	bbAnchor.Size = Vector3.one * 0.2
	bbAnchor.Transparency = 1
	bbAnchor.Anchored = true
	bbAnchor.CanCollide = false
	bbAnchor.CanQuery = false
	bbAnchor.CanTouch = false
	bbAnchor.CFrame = CFrame.new(coreCenter + Vector3.new(0, gooberHalfH + 2.2, 0))
	bbAnchor.Parent = fxFolder

	local bb = Instance.new("BillboardGui")
	bb.Name = "HatchedGooberBanner"
	bb.Adornee = bbAnchor
	bb.Size = UDim2.fromOffset(250, 74)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 120
	bb.ResetOnSpawn = false
	bb.Parent = bbAnchor

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "GooberName"
	nameLabel.Position = UDim2.fromOffset(0, 0)
	nameLabel.Size = UDim2.new(1, 0, 0, 38)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.FredokaOne
	nameLabel.Text = gooberName
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = rarityColor:Lerp(Color3.new(1, 1, 1), 0.22)
	nameLabel.Parent = bb
	local nameStroke = addStroke(nameLabel, 4.2, Color3.fromRGB(12, 14, 22))

	local cashLabel = Instance.new("TextLabel")
	cashLabel.Name = "CashPerSec"
	cashLabel.Position = UDim2.fromOffset(0, 38)
	cashLabel.Size = UDim2.new(1, 0, 0, 34)
	cashLabel.BackgroundTransparency = 1
	cashLabel.Font = Enum.Font.FredokaOne
	cashLabel.Text = "+$" .. GooberConfig.FormatNumber(cashPerSec) .. "/s"
	cashLabel.TextScaled = true
	cashLabel.TextColor3 = Color3.fromRGB(92, 255, 112)
	cashLabel.Parent = bb
	local cashStroke = addStroke(cashLabel, 4.0, Color3.fromRGB(10, 18, 12))

	local hoverPos = coreCenter + Vector3.new(0, 1.75, 0)
	local elapsed = 0
	while elapsed < PHASE2_DURATION do
		local dt = RunService.RenderStepped:Wait()
		elapsed += math.min(dt, 0.05)
		local alpha = math.clamp(elapsed / PHASE2_DURATION, 0, 1)

		-- Elastic scale pop: 0.1 -> 1.15 (at ~0.35) -> 1.0 (settled)
		local scale: number
		if alpha < 0.35 then
			local t = alpha / 0.35
			local eased = 1 - ((1 - t) ^ 3)
			scale = 0.1 + 1.08 * eased
		elseif alpha < 0.62 then
			local t = (alpha - 0.35) / 0.27
			scale = 1.18 - 0.18 * (1 - ((1 - t) ^ 2))
		else
			scale = 1.0 + 0.04 * math.sin((alpha - 0.62) * 16)
		end

		-- Smooth jump arc upward from pad center to hoverPos, with playful bounce
		local jumpEase = 1 - ((1 - math.min(alpha / 0.45, 1)) ^ 3)
		local extraArc = math.sin(math.min(alpha / 0.55, 1) * math.pi) * 1.1
		local curPos = coreCenter:Lerp(hoverPos, jumpEase) + Vector3.new(0, extraArc, 0)

		-- Crisp 360° reveal spin settling right onto targetYaw
		local spinEase = 1 - ((1 - math.min(alpha / 0.65, 1)) ^ 3)
		local curYaw = targetYaw + (1 - spinEase) * (math.pi * 2)

		if gooberModel.Parent then
			gooberModel:ScaleTo(math.max(0.05, scale))
			gooberModel:PivotTo(CFrame.new(curPos) * CFrame.Angles(0, curYaw, 0))
		end
		if bbAnchor.Parent then
			bbAnchor.CFrame = CFrame.new(curPos + Vector3.new(0, gooberHalfH * scale + 1.55, 0))
		end
	end

	-- Fade out the 3D banner smoothly as Phase 3 begins
	local fadeInfo = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(nameLabel, fadeInfo, { TextTransparency = 1 }):Play()
	TweenService:Create(nameStroke, fadeInfo, { Transparency = 1 }):Play()
	TweenService:Create(cashLabel, fadeInfo, { TextTransparency = 1 }):Play()
	TweenService:Create(cashStroke, fadeInfo, { Transparency = 1 }):Play()
	task.delay(0.28, function()
		if bbAnchor.Parent then
			bbAnchor:Destroy()
		end
	end)

	-- =========================================================================
	-- PHASE 3: LEAP INTO PLAYER (~0.55s)
	-- =========================================================================
	local startPos = if gooberModel.PrimaryPart then gooberModel:GetPivot().Position else hoverPos
	local lastTargetPos = startPos + Vector3.new(0, 1.5, 0)

	local trailA0: Attachment? = nil
	local trailA1: Attachment? = nil
	local trail: Trail? = nil
	local flightSparks: ParticleEmitter? = nil

	if gooberModel.PrimaryPart then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.5, 0)
		a0.Parent = gooberModel.PrimaryPart
		trailA0 = a0

		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.5, 0)
		a1.Parent = gooberModel.PrimaryPart
		trailA1 = a1

		local tr = Instance.new("Trail")
		tr.Attachment0 = a0
		tr.Attachment1 = a1
		tr.Lifetime = 0.32
		tr.MinLength = 0.08
		tr.LightEmission = 1
		tr.FaceCamera = true
		tr.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.4, rarityColor:Lerp(Color3.new(1, 1, 1), 0.3)),
			ColorSequenceKeypoint.new(1, rarityColor),
		})
		tr.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		tr.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.0),
			NumberSequenceKeypoint.new(1, 0),
		})
		tr.Parent = gooberModel.PrimaryPart
		trail = tr

		local sp = Instance.new("ParticleEmitter")
		sp.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, rarityColor),
		})
		sp.LightEmission = 1
		sp.Rate = PlatformUI.ScaleParticleRate(36)
		sp.Lifetime = NumberRange.new(0.2, 0.42)
		sp.Speed = NumberRange.new(1.5, 4.5)
		sp.SpreadAngle = Vector2.new(180, 180)
		sp.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.28),
			NumberSequenceKeypoint.new(1, 0),
		})
		sp.Parent = gooberModel.PrimaryPart
		flightSparks = sp
	end

	elapsed = 0
	while elapsed < PHASE3_DURATION do
		local dt = RunService.RenderStepped:Wait()
		elapsed += math.min(dt, 0.05)
		local alpha = math.clamp(elapsed / PHASE3_DURATION, 0, 1)

		local curChar = targetPlayer.Character
		local curHrp = curChar and curChar:FindFirstChild("HumanoidRootPart")
		if curHrp and curHrp:IsA("BasePart") then
			lastTargetPos = curHrp.Position + Vector3.new(0, 1.0, 0)
		end

		-- Smooth accelerating ease + parabolic air arc
		local moveT = alpha * alpha * (3 - 2 * alpha)
		local arcHeight = math.sin(alpha * math.pi) * 3.8
		local pos = startPos:Lerp(lastTargetPos, moveT) + Vector3.new(0, arcHeight, 0)

		-- Gently shrink right as it reaches the player
		local shrinkStart = 0.55
		local scale = 1.0
		if alpha > shrinkStart then
			local st = (alpha - shrinkStart) / (1 - shrinkStart)
			scale = math.max(0.16, 1.0 - 0.84 * (st ^ 1.5))
		end

		local spinYaw = targetYaw + alpha * math.pi * 3.0
		local pitch = math.sin(alpha * math.pi) * 0.35

		if gooberModel.Parent then
			gooberModel:ScaleTo(scale)
			gooberModel:PivotTo(CFrame.new(pos) * CFrame.Angles(pitch, spinYaw, 0))
		end
	end

	-- Arrival celebration on player + reveal newly hatched Goober in hotbar & candy notification
	spawnArrivalBurst(targetPlayer, lastTargetPos, rarityColor)
	if targetPlayer == Players.LocalPlayer then
		PickaxeBar.RevealItem(itemId)
		local rarityHex = if rarity == "Eternal"
			then "#96FFF4"
			elseif rarity == "Secret" then "#FFFFFF"
			elseif rarity == "Cosmic" then "#B86BFF"
			elseif rarity == "Mythic" then "#FF4456"
			else ("#" .. rarityColor:ToHex())
		local cashText = GooberConfig.FormatNumber(cashPerSec)
		local prefix = if rarity == "Eternal"
			then "🌌✨ ETERNAL HATCH! "
			elseif rarity == "Secret" then "🌋✨ SECRET HATCH! "
			elseif rarity == "Cosmic" then "🌌 COSMIC HATCH! "
			elseif rarity == "Mythic" then "🔥 MYTHIC HATCH! "
			else "🎉 Hatched "
		CandyNotify.Show(
			string.format(
				'%s<font color="%s">%s</font>! <font color="#52FF7A">+$%s/s</font> 💵',
				prefix,
				rarityHex,
				gooberName,
				cashText
			)
		)
	end

	if trail then
		trail.Enabled = false
	end
	if flightSparks then
		flightSparks.Enabled = false
	end
	if gooberModel.Parent then
		gooberModel:Destroy()
	end
	if trailA0 and trailA0.Parent then
		trailA0:Destroy()
	end
	if trailA1 and trailA1.Parent then
		trailA1:Destroy()
	end
end

function HatchAnimation.Init()
	local existing = workspace:FindFirstChild("ClientHatchFX")
	if existing then
		existing:Destroy()
	end
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "ClientHatchFX"
	fxFolder.Parent = workspace

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local hatchAnimRemote = remotes:WaitForChild("PlayHatchAnimation") :: RemoteEvent

	hatchAnimRemote.OnClientEvent:Connect(function(
		targetPlayer: Instance,
		padPos: Vector3,
		deckTopY: number,
		zoneIndex: number,
		meteorId: number,
		meteorType: string,
		rarityStr: string,
		gooberName: string,
		cashPerSec: number,
		sizeLevel: number,
		itemId: string,
		orbVisualType: any
	)
		if not (typeof(targetPlayer) == "Instance" and targetPlayer:IsA("Player")) then
			return
		end
		if typeof(padPos) ~= "Vector3" or type(deckTopY) ~= "number" then
			return
		end

		local safeZone = if type(zoneIndex) == "number" then zoneIndex else 1
		local safeMeteorId = if type(meteorId) == "number" then meteorId else 1
		local safeType = if type(meteorType) == "string" then meteorType else "MossStone"
		local safeRarity: MeteorConfig.Rarity = if type(rarityStr) == "string" then (rarityStr :: any) else "Common"
		local safeName = if type(gooberName) == "string" then gooberName else GooberConfig.GetDisplayName(safeZone, safeMeteorId, safeType)
		local safeCash = if type(cashPerSec) == "number" then cashPerSec else 1
		local safeSize = if type(sizeLevel) == "number" then sizeLevel else 1
		local safeItemId = if type(itemId) == "string" then itemId else ""
		local safeOrbVisualType: string? = if type(orbVisualType) == "string" and orbVisualType ~= "" then orbVisualType else nil

		if targetPlayer == Players.LocalPlayer and safeItemId ~= "" then
			PickaxeBar.HidePendingItem(safeItemId)
		end

		task.spawn(function()
			playHatchSequence(
				targetPlayer,
				padPos,
				deckTopY,
				safeZone,
				safeMeteorId,
				safeType,
				safeRarity,
				safeName,
				safeCash,
				safeSize,
				safeItemId,
				safeOrbVisualType
			)
		end)
	end)
end

return HatchAnimation
