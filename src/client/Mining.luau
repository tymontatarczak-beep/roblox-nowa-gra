--!strict
-- Client-side meteor presentation & mining feedback (smooth 60 FPS):
-- 1. Local ProximityPrompt hiding while mining a meteor or while in Carry Mode.
-- 2. Distance-culled Idle animations (Rare/Epic/Legendary pulsing lights & crystals, SolarRelic counter-rotating rings & orbiting shards, progressive Core glow as HP drops).
-- 3. Punchy damped-spring hit shake (zero drift), crisp white hit flash, and rarity-colored chip/spark bursts.
-- 4. Smooth 60 FPS parabolic flying/spinning/shrinking ShellChunk debris with dust/sparks, plus 0-HP rarity shockwave ring & spark explosion.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local RigPoseController = require(script.Parent.RigPoseController)
local CandyNotify = require(script.Parent.CandyNotify)
local PlatformUI = require(script.Parent.PlatformUI)

local Mining = {}

local localPlayer = Players.LocalPlayer
local rng = Random.new()

local IDLE_CULL_DIST = 145
local LEGENDARY_CULL_DIST = 215
local COSMIC_CULL_DIST = 265
local HP_FADE_FAR = 40
local HP_FADE_NEAR = 18
local GRAVITY = Vector3.new(0, -34, 0)
local CHUNK_BREAK_THRESHOLDS = { 0.80, 0.60, 0.40, 0.20 }
local MINE_ZONE_RING_SEGMENTS = 36

type LightEntry = {
	light: PointLight,
	baseBrightness: number,
	baseRange: number,
	isCore: boolean,
}

type CrystalEntry = {
	part: BasePart,
	baseColor: Color3,
	baseTransparency: number,
}

type RingEntry = {
	model: Model,
	speed: number,
	tiltCf: CFrame,
}

type ShardEntry = {
	part: BasePart,
	radius: number,
	speed: number,
	baseAngle: number,
	baseHeight: number,
	bobAmp: number,
}

type ChunkPartTransparency = {
	part: BasePart,
	baseTransparency: number,
}

type MeteorRecord = {
	model: Model,
	body: BasePart,
	rarity: MeteorConfig.Rarity,
	rarityColor: Color3,
	phaseOffset: number,
	lights: { LightEntry },
	pulseCrystals: { CrystalEntry },
	pulseCorePart: BasePart?,
	pulseCoreBaseSize: Vector3?,
	coreGlowLight: PointLight?,
	coreGlowBaseBrightness: number,
	coreGlowBaseRange: number,
	orbitRings: { RingEntry },
	orbitShards: { ShardEntry },
	hpGui: BillboardGui?,
	hpBar: Frame?,
	hpFill: Frame?,
	hpStroke: UIStroke?,
	hpRarityLabel: TextLabel?,
	hpRarityStroke: UIStroke?,
	hpWeightLabel: TextLabel?,
	hpWeightStroke: UIStroke?,
	localHpRatio: number,
	localBrokenChunks: { [Model]: { ChunkPartTransparency } },
	connections: { RBXScriptConnection },
}

type ShakeState = {
	origin: CFrame,
	elapsed: number,
	duration: number,
	dirX: number,
	dirZ: number,
}

type DebrisPartEntry = {
	part: BasePart,
	baseSize: Vector3,
	relPos: Vector3,
	relRot: CFrame,
}

type FlyingDebris = {
	container: Instance,
	parts: { DebrisPartEntry },
	pos: Vector3,
	vel: Vector3,
	rot: CFrame,
	angVel: Vector3,
	elapsed: number,
	duration: number,
}

type MineZoneCircle = {
	model: Model,
	meteor: Model,
	centerX: number,
	centerZ: number,
	groundY: number,
	radius: number,
	segments: { BasePart },
	disc: BasePart,
}

local activeMeteors: { [Model]: MeteorRecord } = {}
local activeShakes: { [Model]: ShakeState } = {}
local flyingDebris: { FlyingDebris } = {}
local handledBrokenChunks: { [Instance]: boolean } = {}

local currentlyMinedMeteor: Model? = nil
local activeMineCircle: MineZoneCircle? = nil
local isCarrying: boolean = false
local debrisFolder: Folder

-- ============================================================================
-- LOCAL RED MINING RANGE CIRCLE & PER-PLAYER CHUNK / HP RESTORE
-- ============================================================================

local function destroyMineZoneCircle()
	local existing = activeMineCircle
	activeMineCircle = nil
	if existing and existing.model.Parent then
		existing.model:Destroy()
	end
end

local function createMineZoneCircle(meteor: Model)
	destroyMineZoneCircle()
	if not meteor.Parent then
		return
	end
	local body = meteor.PrimaryPart
	local centerPos = if body then body.Position else meteor:GetPivot().Position
	local rawGroundY = meteor:GetAttribute("GroundY")
	local groundY = if type(rawGroundY) == "number" then rawGroundY else 0
	local radius = MeteorConfig.GetMineZoneRadius(meteor)

	local ringModel = Instance.new("Model")
	ringModel.Name = "LocalMiningRangeCircle"

	-- Subtle red interior zone disc on the ground (Y = groundY + 0.05)
	local disc = Instance.new("Part")
	disc.Name = "ZoneFillDisc"
	disc.Shape = Enum.PartType.Cylinder
	disc.Material = Enum.Material.Neon
	disc.Color = Color3.fromRGB(255, 42, 56)
	disc.Transparency = 0.88
	disc.Size = Vector3.new(0.06, radius * 2, radius * 2)
	disc.CFrame = CFrame.new(centerPos.X, groundY + 0.05, centerPos.Z) * CFrame.Angles(0, 0, math.pi * 0.5)
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Parent = ringModel

	-- Crisp red perimeter ring built from 36 smooth neon segments on the ground (Y = groundY + 0.14)
	local segments: { BasePart } = {}
	local segLen = (2 * math.pi * radius / MINE_ZONE_RING_SEGMENTS) * 1.06
	local segThickness = 0.48
	local segHeight = 0.18
	for i = 0, MINE_ZONE_RING_SEGMENTS - 1 do
		local ang = (i / MINE_ZONE_RING_SEGMENTS) * math.pi * 2
		local sx = centerPos.X + math.cos(ang) * radius
		local sz = centerPos.Z + math.sin(ang) * radius
		local seg = Instance.new("Part")
		seg.Name = "RingSeg_" .. tostring(i + 1)
		seg.Shape = Enum.PartType.Block
		seg.Material = Enum.Material.Neon
		seg.Color = Color3.fromRGB(255, 38, 52)
		seg.Transparency = 0.08
		seg.Size = Vector3.new(segThickness, segHeight, segLen)
		seg.CFrame = CFrame.new(sx, groundY + 0.14, sz) * CFrame.Angles(0, -ang, 0)
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.CastShadow = false
		seg.Parent = ringModel
		table.insert(segments, seg)
	end

	ringModel.Parent = debrisFolder
	activeMineCircle = {
		model = ringModel,
		meteor = meteor,
		centerX = centerPos.X,
		centerZ = centerPos.Z,
		groundY = groundY,
		radius = radius,
		segments = segments,
		disc = disc,
	}
end

local function updateMineZoneCircle(now: number)
	local circle = activeMineCircle
	if not circle then
		return
	end
	if not circle.meteor.Parent or currentlyMinedMeteor ~= circle.meteor then
		destroyMineZoneCircle()
		return
	end
	-- Gentle breathing pulse so the red boundary is always crisp and readable
	local pulse = 0.5 + 0.5 * math.sin(now * 4.5)
	local segCol = Color3.fromRGB(255, 36, 48):Lerp(Color3.fromRGB(255, 110, 118), pulse * 0.35)
	local segTr = 0.05 + pulse * 0.12
	for _, seg in circle.segments do
		if seg.Parent then
			seg.Color = segCol
			seg.Transparency = segTr
		end
	end
	if circle.disc.Parent then
		circle.disc.Transparency = 0.86 + pulse * 0.05
	end
end

local function restoreLocalShellChunks(rec: MeteorRecord)
	for chunk, partEntries in rec.localBrokenChunks do
		handledBrokenChunks[chunk] = nil
		if chunk.Parent then
			for _, entry in partEntries do
				if entry.part.Parent then
					entry.part.Transparency = entry.baseTransparency
				end
			end
		end
	end
	table.clear(rec.localBrokenChunks)
end

-- Dynamically resolves (or re-resolves) the Healthbar BillboardGui and its Bar / Fill children
-- even if descendants replicated after the Model tag or PrimaryPart.
local function ensureHealthbarReferences(rec: MeteorRecord): Frame?
	local model = rec.model
	local body = rec.body
	if not (body and body.Parent) then
		local newBody = model.PrimaryPart or model:FindFirstChild("Body")
		if newBody and newBody:IsA("BasePart") then
			body = newBody
			rec.body = newBody
		end
	end

	local gui = rec.hpGui
	if not (gui and gui.Parent) then
		local foundGui = (if body then body:FindFirstChild("Healthbar") else nil) or model:FindFirstChild("Healthbar", true)
		if foundGui and foundGui:IsA("BillboardGui") then
			gui = foundGui
			gui.MaxDistance = math.max(46, gui.MaxDistance)
			rec.hpGui = gui
		end
	end

	if gui and gui.Parent then
		if not (rec.hpBar and rec.hpBar.Parent) then
			local bar = gui:FindFirstChild("Bar")
			rec.hpBar = if bar and bar:IsA("Frame") then bar else nil
			rec.hpStroke = if rec.hpBar then rec.hpBar:FindFirstChildOfClass("UIStroke") else nil
		end
		if not (rec.hpFill and rec.hpFill.Parent) then
			local fill = (if rec.hpBar then rec.hpBar:FindFirstChild("Fill") else nil) or gui:FindFirstChild("Fill", true)
			rec.hpFill = if fill and fill:IsA("Frame") then fill else nil
		end
		if not (rec.hpRarityLabel and rec.hpRarityLabel.Parent) then
			local rarityLabel = gui:FindFirstChild("RarityLabel")
			rec.hpRarityLabel = if rarityLabel and rarityLabel:IsA("TextLabel") then rarityLabel else nil
			rec.hpRarityStroke = if rec.hpRarityLabel then rec.hpRarityLabel:FindFirstChildOfClass("UIStroke") else nil
		end
		if not (rec.hpWeightLabel and rec.hpWeightLabel.Parent) then
			local weightLabel = gui:FindFirstChild("WeightLabel")
			rec.hpWeightLabel = if weightLabel and weightLabel:IsA("TextLabel") then weightLabel else nil
			rec.hpWeightStroke = if rec.hpWeightLabel then rec.hpWeightLabel:FindFirstChildOfClass("UIStroke") else nil
		end
	end

	return rec.hpFill
end

local activeFillTweens: { [Frame]: Tween } = {}

local function applyLocalMeteorHpRatio(rec: MeteorRecord, ratio: number, isReset: boolean)
	local clamped = math.clamp(ratio, 0, 1)
	rec.localHpRatio = clamped

	local fill = ensureHealthbarReferences(rec)
	if not fill then
		local directFill = rec.model:FindFirstChild("Fill", true)
		if directFill and directFill:IsA("Frame") then
			fill = directFill
			rec.hpFill = directFill
		end
	end

	if fill then
		local prevTween = activeFillTweens[fill]
		if prevTween then
			prevTween:Cancel()
			activeFillTweens[fill] = nil
		end
		local targetSize = UDim2.new(clamped, 0, 1, 0)
		if isReset or clamped >= 0.999 then
			fill.Size = UDim2.new(1, 0, 1, 0)
		else
			local tw = TweenService:Create(
				fill,
				TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = targetSize }
			)
			activeFillTweens[fill] = tw
			tw:Play()
		end
	end

	if isReset or clamped >= 0.999 then
		restoreLocalShellChunks(rec)
	end
end

-- ============================================================================
-- LOCAL PROXIMITY PROMPT VISIBILITY (Mining + Carry Mode)
-- ============================================================================

local function isMeteorAlive(meteor: Model): boolean
	if not meteor.Parent or not CollectionService:HasTag(meteor, MeteorConfig.Tag) then
		return false
	end
	local hp = meteor:GetAttribute("HP")
	return type(hp) == "number" and hp > 0
end

local function updateMeteorPrompt(meteor: Model)
	local body = meteor.PrimaryPart
	if not body then
		return
	end
	local prompt = body:FindFirstChild("MinePrompt")
	if not (prompt and prompt:IsA("ProximityPrompt")) then
		return
	end
	if not isMeteorAlive(meteor) then
		prompt.Enabled = false
		return
	end
	prompt.Enabled = (not isCarrying) and (currentlyMinedMeteor ~= meteor)
end

local function refreshAllMeteorPrompts()
	for meteor in activeMeteors do
		updateMeteorPrompt(meteor)
	end
end

local function setCurrentlyMined(target: Model?)
	local prev = currentlyMinedMeteor
	currentlyMinedMeteor = target
	if prev and prev ~= target then
		local prevRec = activeMeteors[prev]
		if prevRec and isMeteorAlive(prev) then
			applyLocalMeteorHpRatio(prevRec, 1, true)
		end
		if prev.Parent then
			updateMeteorPrompt(prev)
		end
	end
	if target and target.Parent and isMeteorAlive(target) then
		updateMeteorPrompt(target)
		createMineZoneCircle(target)
	else
		destroyMineZoneCircle()
	end
end

-- ============================================================================
-- LOCAL FLYING DEBRIS (60 FPS arc + spin + shrink + dust/sparks)
-- ============================================================================

local function hideOriginalChunk(chunk: Model)
	for _, desc in chunk:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Transparency = 1
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end
end

local function spawnChunkDebris(chunk: Model, meteor: Model, rarityColor: Color3, isFinalBreak: boolean)
	if handledBrokenChunks[chunk] then
		return
	end
	handledBrokenChunks[chunk] = true
	task.delay(1.2, function()
		handledBrokenChunks[chunk] = nil
	end)

	local body = meteor.PrimaryPart
	local meteorCf = if body then body.CFrame else meteor:GetPivot()

	-- Clone before hiding original so all original colors, shapes, and transparencies are preserved
	local clone = chunk:Clone()
	hideOriginalChunk(chunk)

	local parts: { DebrisPartEntry } = {}
	local sumPos = Vector3.zero
	local baseParts: { BasePart } = {}

	for _, desc in clone:GetDescendants() do
		if desc:IsA("BasePart") and desc.Transparency < 0.99 then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
			desc.CastShadow = false
			table.insert(baseParts, desc)
			sumPos += desc.Position
		elseif desc:IsA("BasePart") then
			desc:Destroy()
		end
	end

	if #baseParts == 0 then
		clone:Destroy()
		return
	end

	local centerPos = sumPos / #baseParts
	for _, p in baseParts do
		table.insert(parts, {
			part = p,
			baseSize = p.Size,
			relPos = p.Position - centerPos,
			relRot = p.CFrame.Rotation,
		})
	end

	clone.Name = "DebrisChunk"
	clone.Parent = debrisFolder

	-- Trail dust & rarity sparks while flying
	local emitterHost = baseParts[1]
	local dust = Instance.new("ParticleEmitter")
	dust.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1):Lerp(rarityColor, 0.55)),
		ColorSequenceKeypoint.new(1, rarityColor),
	})
	dust.LightEmission = 0.75
	dust.Rate = PlatformUI.ScaleParticleRate(28)
	dust.Lifetime = NumberRange.new(0.18, 0.34)
	dust.Speed = NumberRange.new(1.5, 4.5)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.24),
		NumberSequenceKeypoint.new(1, 0),
	})
	dust.Parent = emitterHost
	dust:Emit(PlatformUI.ScaleEmitCount(6))

	local rawDir = chunk:GetAttribute("OutDir")
	local outDir: Vector3
	if typeof(rawDir) == "Vector3" and rawDir.Magnitude > 0.01 then
		outDir = meteorCf:VectorToWorldSpace(rawDir).Unit
	else
		local diff = centerPos - meteorCf.Position
		outDir = if diff.Magnitude > 0.01 then diff.Unit else Vector3.new(0, 1, 0)
	end

	local horizSpeed = if isFinalBreak then rng:NextNumber(13, 19) else rng:NextNumber(8, 12.5)
	local upSpeed = if isFinalBreak then rng:NextNumber(10, 15.5) else rng:NextNumber(8, 12)
	local vel = outDir * horizSpeed + Vector3.new(rng:NextNumber(-2.2, 2.2), upSpeed, rng:NextNumber(-2.2, 2.2))

	table.insert(flyingDebris, {
		container = clone,
		parts = parts,
		pos = centerPos,
		vel = vel,
		rot = CFrame.new(),
		angVel = Vector3.new(rng:NextNumber(-9.5, 9.5), rng:NextNumber(-9.5, 9.5), rng:NextNumber(-9.5, 9.5)),
		elapsed = 0,
		duration = if isFinalBreak then 0.6 else 0.55,
	})
end

local function spawnFallbackBreakDebris(meteorPos: Vector3, rarityColor: Color3, accentColor: Color3, size: number)
	local count = 6
	for i = 1, count do
		local angle = (i - 1) * (math.pi * 2 / count) + rng:NextNumber(-0.25, 0.25)
		local outDir = Vector3.new(math.cos(angle), rng:NextNumber(0.35, 0.85), math.sin(angle)).Unit
		local p = Instance.new("Part")
		p.Name = "DebrisShard"
		p.Shape = Enum.PartType.Block
		local shardSize = Vector3.new(rng:NextNumber(0.45, 0.78), rng:NextNumber(0.4, 0.7), rng:NextNumber(0.45, 0.78)) * size
		p.Size = shardSize
		p.Color = if i % 2 == 0 then accentColor else rarityColor
		p.Material = if i % 2 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.CFrame = CFrame.new(meteorPos + outDir * (0.7 * size))
		p.Parent = debrisFolder

		table.insert(flyingDebris, {
			container = p,
			parts = {
				{
					part = p,
					baseSize = shardSize,
					relPos = Vector3.zero,
					relRot = CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), rng:NextNumber(0, 3)),
				},
			},
			pos = p.Position,
			vel = outDir * rng:NextNumber(11, 17) + Vector3.new(0, rng:NextNumber(8, 13), 0),
			rot = CFrame.new(),
			angVel = Vector3.new(rng:NextNumber(-10, 10), rng:NextNumber(-10, 10), rng:NextNumber(-10, 10)),
			elapsed = 0,
			duration = 0.55,
		})
	end
end

local function updateFlyingDebris(dt: number)
	for i = #flyingDebris, 1, -1 do
		local d = flyingDebris[i]
		d.elapsed += dt
		local alpha = d.elapsed / d.duration
		if alpha >= 1 or not d.container.Parent then
			if d.container.Parent then
				d.container:Destroy()
			end
			table.remove(flyingDebris, i)
			continue
		end

		d.vel += GRAVITY * dt
		d.pos += d.vel * dt
		d.rot *= CFrame.Angles(d.angVel.X * dt, d.angVel.Y * dt, d.angVel.Z * dt)

		-- Stays chunky briefly, then shrinks smoothly down to 0
		local scale = math.max(0.015, 1 - (alpha ^ 1.75))
		local centerCf = CFrame.new(d.pos) * d.rot
		for _, entry in d.parts do
			entry.part.Size = entry.baseSize * scale
			entry.part.CFrame = centerCf * CFrame.new(entry.relPos * scale) * entry.relRot
		end
	end
end

-- ============================================================================
-- HIT EFFECTS (Punchy Spring Shake, White Flash, Rarity Chips & Sparks)
-- ============================================================================

local function triggerShake(meteor: Model)
	local existing = activeShakes[meteor]
	local angle = rng:NextNumber(0, math.pi * 2)
	if existing then
		-- Reuse original unshaken pivot so rapid hits never cause position drift
		existing.elapsed = 0
		existing.dirX = math.cos(angle)
		existing.dirZ = math.sin(angle)
		return
	end
	activeShakes[meteor] = {
		origin = meteor:GetPivot(),
		elapsed = 0,
		duration = 0.22,
		dirX = math.cos(angle),
		dirZ = math.sin(angle),
	}
end

local function updateShakes(dt: number)
	for meteor, st in activeShakes do
		if not meteor.Parent then
			activeShakes[meteor] = nil
			continue
		end
		st.elapsed += dt
		if st.elapsed >= st.duration then
			meteor:PivotTo(st.origin)
			activeShakes[meteor] = nil
			continue
		end
		local progress = st.elapsed / st.duration
		local decay = math.exp(-st.elapsed * 13.5) * (1 - progress)
		local wave = math.sin(st.elapsed * 64)
		local offset = Vector3.new(st.dirX * wave * 0.36 * decay, math.abs(wave) * 0.1 * decay, st.dirZ * wave * 0.36 * decay)
		local tilt = CFrame.Angles(st.dirZ * wave * 0.065 * decay, 0, -st.dirX * wave * 0.065 * decay)
		meteor:PivotTo(st.origin * CFrame.new(offset) * tilt)
	end
end

local function triggerHitFlash(meteor: Model)
	local old = meteor:FindFirstChild("HitFlash")
	if old then
		old:Destroy()
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "HitFlash"
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 0.2
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = meteor

	local tween = TweenService:Create(highlight, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FillTransparency = 1,
	})
	tween:Play()
	tween.Completed:Once(function()
		if highlight.Parent then
			highlight:Destroy()
		end
	end)
end

local function emitHitParticles(meteor: Model)
	local body = meteor.PrimaryPart
	if not body then
		return
	end
	local rawRarity = meteor:GetAttribute("Rarity")
	local rarityColor = MeteorConfig.GetRarityColor(if type(rawRarity) == "string" then rawRarity :: MeteorConfig.Rarity else nil)
	local brightColor = rarityColor:Lerp(Color3.new(1, 1, 1), 0.55)

	local rawZone = meteor:GetAttribute("Zone")
	local rawId = meteor:GetAttribute("MeteorId")
	local cfg = if type(rawZone) == "number" and type(rawId) == "number" then MeteorConfig.Get(rawZone, rawId) else nil
	local chipMainColor = if cfg then cfg.Color else rarityColor
	local chipAccentColor = if cfg then cfg.AccentColor else brightColor

	local chips = body:FindFirstChild("ClientHitChips") :: ParticleEmitter?
	if not chips then
		chips = Instance.new("ParticleEmitter")
		chips.Name = "ClientHitChips"
		chips.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, chipAccentColor:Lerp(Color3.new(1, 1, 1), 0.25)),
			ColorSequenceKeypoint.new(0.5, chipAccentColor),
			ColorSequenceKeypoint.new(1, chipMainColor),
		})
		chips.LightEmission = 0.45
		chips.Rate = 0
		chips.Lifetime = NumberRange.new(0.26, 0.52)
		chips.Speed = NumberRange.new(10, 20)
		chips.SpreadAngle = Vector2.new(140, 140)
		chips.Acceleration = Vector3.new(0, -38, 0)
		chips.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.30),
			NumberSequenceKeypoint.new(0.65, 0.20),
			NumberSequenceKeypoint.new(1, 0),
		})
		chips.Parent = body
	end

	local sparks = body:FindFirstChild("ClientHitSparks") :: ParticleEmitter?
	if not sparks then
		sparks = Instance.new("ParticleEmitter")
		sparks.Name = "ClientHitSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.45, chipAccentColor:Lerp(brightColor, 0.5)),
			ColorSequenceKeypoint.new(1, rarityColor),
		})
		sparks.LightEmission = 1
		sparks.Rate = 0
		sparks.Lifetime = NumberRange.new(0.18, 0.36)
		sparks.Speed = NumberRange.new(13, 25)
		sparks.SpreadAngle = Vector2.new(165, 165)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = body
	end

	chips:Emit(PlatformUI.ScaleEmitCount(11))
	sparks:Emit(PlatformUI.ScaleEmitCount(15))
end

-- ============================================================================
-- FINAL BREAK VFX (0 HP: Rarity Shockwave Ring on Ground + Spark Explosion + Star Wave for Legendary/Cosmic)
-- ============================================================================

local function spawnBreakStarWave(centerPos: Vector3, rarityStr: string, rarityColor: Color3, accentColor: Color3, size: number)
	local isEternal = rarityStr == "Eternal"
	local isSecret = rarityStr == "Secret"
	local isCosmic = rarityStr == "Cosmic"
	local starCount = PlatformUI.ScaleEmitCount(if isEternal then 28 elseif isSecret then 22 elseif isCosmic then 18 elseif rarityStr == "Mythic" then 14 else 10)
	local starColors = if isEternal
		then {
			Color3.fromRGB(78, 255, 232),
			Color3.fromRGB(255, 255, 255),
			Color3.fromRGB(168, 64, 255),
			Color3.fromRGB(224, 82, 255),
			Color3.fromRGB(150, 255, 250),
		}
		elseif isSecret then {
			Color3.fromRGB(255, 255, 255),
			Color3.fromRGB(255, 236, 132),
			Color3.fromRGB(186, 246, 255),
			Color3.fromRGB(255, 198, 255),
			Color3.fromRGB(255, 128, 42),
		}
		elseif isCosmic then {
			Color3.fromRGB(150, 45, 255),
			Color3.fromRGB(255, 218, 72),
			Color3.fromRGB(96, 244, 255),
			Color3.new(1, 1, 1),
			Color3.fromRGB(65, 10, 155),
		}
		elseif rarityStr == "Mythic" then {
			Color3.fromRGB(255, 68, 86),
			Color3.fromRGB(235, 35, 55),
			Color3.fromRGB(255, 138, 120),
			Color3.new(1, 1, 1),
			Color3.fromRGB(168, 16, 34),
		}
		else {
			Color3.fromRGB(255, 238, 96),
			Color3.fromRGB(255, 168, 38),
			Color3.new(1, 1, 1),
			accentColor,
		}

	-- Radiant expanding flash sphere
	local flash = Instance.new("Part")
	flash.Name = "BreakFlashSphere"
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.new(1, 1, 1)
	flash.Transparency = 0.05
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.Size = Vector3.one * (1.8 * size)
	flash.CFrame = CFrame.new(centerPos)
	flash.Parent = debrisFolder

	local flashEndScale = (if rarityStr == "Eternal" then 14.2 elseif rarityStr == "Secret" then 12.0 elseif rarityStr == "Cosmic" then 10.2 elseif rarityStr == "Mythic" then 8.5 else 6.6) * size
	TweenService:Create(flash, TweenInfo.new(0.34, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * flashEndScale,
		Transparency = 1,
		Color = rarityColor,
	}):Play()
	task.delay(0.38, function()
		if flash.Parent then
			flash:Destroy()
		end
	end)

	-- Wave of 3D neon star diamonds flying outward
	for i = 1, starCount do
		local angle = (i - 1) * (math.pi * 2 / starCount) + rng:NextNumber(-0.18, 0.18)
		local outDir = Vector3.new(math.cos(angle), rng:NextNumber(0.25, 0.75), math.sin(angle)).Unit
		local star = Instance.new("Part")
		star.Name = "BreakStar"
		star.Shape = Enum.PartType.Block
		local starSize = Vector3.one * (rng:NextNumber(0.38, 0.66) * size)
		star.Size = starSize
		star.Color = starColors[((i - 1) % #starColors) + 1]
		star.Material = Enum.Material.Neon
		star.Anchored = true
		star.CanCollide = false
		star.CanQuery = false
		star.CanTouch = false
		star.CastShadow = false
		star.CFrame = CFrame.new(centerPos + outDir * (0.65 * size))
		star.Parent = debrisFolder

		table.insert(flyingDebris, {
			container = star,
			parts = {
				{
					part = star,
					baseSize = starSize,
					relPos = Vector3.zero,
					relRot = CFrame.Angles(0.78, 0.78, 0.4 * i),
				},
			},
			pos = star.Position,
			vel = outDir * rng:NextNumber(14, 22) + Vector3.new(0, rng:NextNumber(9, 15), 0),
			rot = CFrame.new(),
			angVel = Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(-12, 12), rng:NextNumber(-12, 12)),
			elapsed = 0,
			duration = if rarityStr == "Eternal" then 1.05 elseif rarityStr == "Secret" then 0.92 elseif rarityStr == "Cosmic" then 0.82 elseif rarityStr == "Mythic" then 0.72 else 0.62,
		})
	end
end

local function playFinalBreakEffect(
	meteorPos: Vector3,
	groundY: number,
	rarityStr: string,
	accentColor: Color3,
	size: number,
	hasShellChunks: boolean
)
	local rarityColor = if rarityStr == "Eternal"
		then MeteorConfig.GetRarityNeonColor("Eternal")
		elseif rarityStr == "Secret" then MeteorConfig.GetRarityNeonColor("Secret")
		elseif rarityStr == "Cosmic" then MeteorConfig.GetRarityNeonColor("Cosmic")
		elseif rarityStr == "Mythic" then MeteorConfig.GetRarityNeonColor("Mythic")
		else MeteorConfig.GetRarityColor(rarityStr :: MeteorConfig.Rarity)
	local scaleMult = if rarityStr == "Eternal"
		then 2.45
		elseif rarityStr == "Secret" then 2.15
		elseif rarityStr == "Cosmic" then 1.9
		elseif rarityStr == "Mythic" then 1.65
		elseif rarityStr == "Legendary" then 1.35
		elseif rarityStr == "Epic" then 1.2
		else 1.0

	-- 1. Fast-expanding & fading neon shockwave ring on the ground in exact rarity color
	local ring = Instance.new("Part")
	ring.Name = "BreakShockwaveRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = rarityColor
	ring.Transparency = 0.08
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	local startDiam = math.max(2.0, 2.2 * size)
	local endDiam = math.max(10.5, 12.8 * size * scaleMult)
	ring.Size = Vector3.new(0.28, startDiam, startDiam)
	ring.CFrame = CFrame.new(meteorPos.X, groundY + 0.18, meteorPos.Z) * CFrame.Angles(0, 0, math.pi * 0.5)
	ring.Parent = debrisFolder

	TweenService:Create(ring, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.08, endDiam, endDiam),
		Transparency = 1,
	}):Play()

	-- Inner bright flash ring for crisp impact punch
	local innerRing = Instance.new("Part")
	innerRing.Name = "BreakShockwaveInner"
	innerRing.Shape = Enum.PartType.Cylinder
	innerRing.Material = Enum.Material.Neon
	innerRing.Color = rarityColor:Lerp(Color3.new(1, 1, 1), 0.65)
	innerRing.Transparency = 0.15
	innerRing.Anchored = true
	innerRing.CanCollide = false
	innerRing.CanQuery = false
	innerRing.CanTouch = false
	innerRing.CastShadow = false
	innerRing.Size = Vector3.new(0.18, startDiam * 0.75, startDiam * 0.75)
	innerRing.CFrame = CFrame.new(meteorPos.X, groundY + 0.24, meteorPos.Z) * CFrame.Angles(0, 0, math.pi * 0.5)
	innerRing.Parent = debrisFolder

	TweenService:Create(innerRing, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.06, endDiam * 0.72, endDiam * 0.72),
		Transparency = 1,
	}):Play()

	-- For Legendary, Mythic, Cosmic, Secret, and Eternal: dramatic light flash sphere + wave of colorful 3D stars
	if rarityStr == "Legendary" or rarityStr == "Mythic" or rarityStr == "Cosmic" or rarityStr == "Secret" or rarityStr == "Eternal" then
		spawnBreakStarWave(meteorPos, rarityStr, rarityColor, accentColor, size)
	end

	-- 2. Bright spark explosion at center revealing the Core
	local anchor = Instance.new("Part")
	anchor.Name = "BreakSparkBurst"
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.new(meteorPos)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Parent = debrisFolder

	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = if rarityStr == "Eternal"
		then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(78, 255, 232)),
			ColorSequenceKeypoint.new(0.35, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.7, Color3.fromRGB(224, 82, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(138, 42, 240)),
		})
		elseif rarityStr == "Secret" then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 236, 132)),
			ColorSequenceKeypoint.new(0.7, Color3.fromRGB(186, 246, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 142, 68)),
		})
		elseif rarityStr == "Cosmic" then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.3, Color3.fromRGB(255, 224, 88)),
			ColorSequenceKeypoint.new(0.65, Color3.fromRGB(160, 62, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(65, 10, 155)),
		})
		elseif rarityStr == "Mythic" then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 138, 120)),
			ColorSequenceKeypoint.new(0.7, Color3.fromRGB(255, 68, 86)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(235, 35, 55)),
		})
		else ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.35, rarityColor:Lerp(Color3.new(1, 1, 1), 0.35)),
			ColorSequenceKeypoint.new(1, rarityColor),
		})
	sparks.LightEmission = 1
	sparks.Rate = 0
	sparks.Lifetime = NumberRange.new(0.35, 0.78)
	sparks.Speed = NumberRange.new(14, 30)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, -18, 0)
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.82 * size),
		NumberSequenceKeypoint.new(0.5, 0.44 * size),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Parent = anchor
	sparks:Emit(PlatformUI.ScaleEmitCount(if rarityStr == "Eternal" then 118 elseif rarityStr == "Secret" then 96 elseif rarityStr == "Cosmic" then 78 elseif rarityStr == "Mythic" then 64 elseif rarityStr == "Legendary" then 46 elseif rarityStr == "Epic" then 34 else 28))

	local flashLight = Instance.new("PointLight")
	flashLight.Color = rarityColor
	flashLight.Range = 16 * size * scaleMult
	flashLight.Brightness = 3.2 * scaleMult
	flashLight.Parent = anchor
	TweenService:Create(flashLight, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Brightness = 0,
		Range = 4,
	}):Play()

	-- Fallback rock debris burst for Zone 2..5 meteors that don't use ShellChunks
	if not hasShellChunks then
		spawnFallbackBreakDebris(meteorPos, rarityColor, accentColor, size)
	end

	task.delay(0.48, function()
		if ring.Parent then
			ring:Destroy()
		end
		if innerRing.Parent then
			innerRing:Destroy()
		end
	end)
	task.delay(0.95, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

local function breakLocalShellChunksForRatio(rec: MeteorRecord, ratio: number)
	local shellFolder = rec.model:FindFirstChild("ShellChunks")
	if not shellFolder then
		return
	end

	local targetBroken = 0
	for _, threshold in CHUNK_BREAK_THRESHOLDS do
		if ratio <= threshold then
			targetBroken += 1
		end
	end

	local alreadyBroken = 0
	local intact: { Model } = {}
	for _, child in shellFolder:GetChildren() do
		if child:IsA("Model") then
			if rec.localBrokenChunks[child] ~= nil or child:GetAttribute("Broken") == true then
				alreadyBroken += 1
			else
				table.insert(intact, child)
			end
		end
	end

	if targetBroken <= alreadyBroken then
		return
	end

	local toBreak = math.min(targetBroken - alreadyBroken, #intact)
	for _ = 1, toBreak do
		if #intact == 0 then
			break
		end
		local pickIdx = rng:NextInteger(1, #intact)
		local chosen = table.remove(intact, pickIdx)
		if chosen then
			local savedTransparencies: { ChunkPartTransparency } = {}
			for _, desc in chosen:GetDescendants() do
				if desc:IsA("BasePart") then
					table.insert(savedTransparencies, {
						part = desc,
						baseTransparency = desc.Transparency,
					})
				end
			end
			rec.localBrokenChunks[chosen] = savedTransparencies
			spawnChunkDebris(chosen, rec.model, rec.rarityColor, false)
		end
	end
end

-- ============================================================================
-- METEOR TRACKING & 60 FPS IDLE ANIMATIONS (Distance-Culled)
-- ============================================================================

local function untrackMeteor(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	local rec = activeMeteors[inst]
	if rec then
		-- If the meteor was just destroyed (HP <= 0), ensure any remaining unbroken chunks still launch explosively
		local hp = inst:GetAttribute("HP")
		if type(hp) == "number" and hp <= 0 and inst.Parent then
			local shellFolder = inst:FindFirstChild("ShellChunks")
			if shellFolder then
				for _, chunk in shellFolder:GetChildren() do
					if chunk:IsA("Model") and not handledBrokenChunks[chunk] then
						spawnChunkDebris(chunk, inst, rec.rarityColor, true)
					end
				end
			end
		end

		if rec.hpFill then
			local prevTween = activeFillTweens[rec.hpFill]
			if prevTween then
				prevTween:Cancel()
			end
			activeFillTweens[rec.hpFill] = nil
		end
		for _, conn in rec.connections do
			conn:Disconnect()
		end
		activeMeteors[inst] = nil
	end
	activeShakes[inst] = nil
	if currentlyMinedMeteor == inst then
		currentlyMinedMeteor = nil
		destroyMineZoneCircle()
	end
end

local function trackMeteor(inst: Instance)
	if not inst:IsA("Model") or activeMeteors[inst] then
		return
	end
	local body = inst.PrimaryPart or inst:FindFirstChild("Body")
	if not (body and body:IsA("BasePart")) then
		-- PrimaryPart hasn't replicated yet; listen for PrimaryPart or Body arrival
		local waitConn: RBXScriptConnection? = nil
		waitConn = inst.DescendantAdded:Connect(function(desc)
			if desc.Name == "Body" and desc:IsA("BasePart") then
				if waitConn then
					waitConn:Disconnect()
					waitConn = nil
				end
				trackMeteor(inst)
			end
		end)
		inst:GetPropertyChangedSignal("PrimaryPart"):Once(function()
			if waitConn then
				waitConn:Disconnect()
				waitConn = nil
			end
			trackMeteor(inst)
		end)
		return
	end

	local rawRarity = inst:GetAttribute("Rarity")
	local rarity: MeteorConfig.Rarity = if type(rawRarity) == "string" then rawRarity :: MeteorConfig.Rarity else "Common"
	local rarityColor = MeteorConfig.GetRarityColor(rarity)

	local connections: { RBXScriptConnection } = {}
	local lights: { LightEntry } = {}
	local pulseCrystals: { CrystalEntry } = {}
	local orbitRings: { RingEntry } = {}
	local orbitShards: { ShardEntry } = {}

	local core = inst:FindFirstChild("Core")
	local pulseCorePart: BasePart? = nil
	local pulseCoreBaseSize: Vector3? = nil
	local coreGlowLight: PointLight? = nil
	local coreGlowBaseBrightness = 0
	local coreGlowBaseRange = 7

	-- Cache lights & pulse crystals once (no GetDescendants in RenderStepped!)
	for _, desc in inst:GetDescendants() do
		if desc:IsA("PointLight") then
			local baseB = desc:GetAttribute("BaseBrightness")
			local baseR = desc:GetAttribute("BaseRange")
			local bVal = if type(baseB) == "number" then baseB else desc.Brightness
			local rVal = if type(baseR) == "number" then baseR else desc.Range
			local isCoreLight = core ~= nil and desc:IsDescendantOf(core)
			table.insert(lights, {
				light = desc,
				baseBrightness = bVal,
				baseRange = rVal,
				isCore = isCoreLight,
			})
			if isCoreLight and not coreGlowLight then
				coreGlowLight = desc
				coreGlowBaseBrightness = bVal
				coreGlowBaseRange = rVal
			end
		elseif desc:IsA("BasePart") and desc:GetAttribute("PulseCrystal") == true then
			local baseCol = desc:GetAttribute("BaseColor")
			local baseTr = desc:GetAttribute("BaseTransparency")
			table.insert(pulseCrystals, {
				part = desc,
				baseColor = if typeof(baseCol) == "Color3" then baseCol else desc.Color,
				baseTransparency = if type(baseTr) == "number" then baseTr else desc.Transparency,
			})
		end
	end

	-- Ensure every Core has a PointLight so inner glow can smoothly intensify as HP drops
	if core and core:IsA("Model") then
		local pCore = core:FindFirstChild("PulseCorePart")
		if pCore and pCore:IsA("BasePart") then
			pulseCorePart = pCore
			local bSize = pCore:GetAttribute("BaseSize")
			pulseCoreBaseSize = if typeof(bSize) == "Vector3" then bSize else pCore.Size
		end
		if not coreGlowLight and core.PrimaryPart then
			local innerLight = Instance.new("PointLight")
			innerLight.Name = "ClientCoreGlow"
			innerLight.Color = rarityColor:Lerp(Color3.new(1, 1, 1), 0.35)
			innerLight.Brightness = 0
			innerLight.Range = 5
			innerLight.Parent = core.PrimaryPart
			coreGlowLight = innerLight
			coreGlowBaseBrightness = 0
			coreGlowBaseRange = 5
		end
	end

	-- Cache SolarRelic counter-rotating rings
	local ringsFolder = inst:FindFirstChild("OrbitRings")
	if ringsFolder then
		for _, ring in ringsFolder:GetChildren() do
			if ring:IsA("Model") and ring.PrimaryPart then
				local speed = ring:GetAttribute("RingSpeed")
				local tiltX = ring:GetAttribute("TiltX")
				local tiltZ = ring:GetAttribute("TiltZ")
				table.insert(orbitRings, {
					model = ring,
					speed = if type(speed) == "number" then speed else 1.0,
					tiltCf = CFrame.Angles(
						if type(tiltX) == "number" then tiltX else 0,
						0,
						if type(tiltZ) == "number" then tiltZ else 0
					),
				})
			end
		end
	end

	-- Cache SolarRelic orbiting shards
	local orbitFolder = inst:FindFirstChild("OrbitShards")
	if orbitFolder then
		for _, shard in orbitFolder:GetChildren() do
			if shard:IsA("BasePart") then
				local radius = shard:GetAttribute("OrbitRadius")
				local speed = shard:GetAttribute("OrbitSpeed")
				local baseAngle = shard:GetAttribute("OrbitAngle")
				local baseHeight = shard:GetAttribute("OrbitHeight")
				local bobAmp = shard:GetAttribute("OrbitBob")
				if type(radius) == "number" and type(speed) == "number" and type(baseAngle) == "number" then
					table.insert(orbitShards, {
						part = shard,
						radius = radius,
						speed = speed,
						baseAngle = baseAngle,
						baseHeight = if type(baseHeight) == "number" then baseHeight else 0.35,
						bobAmp = if type(bobAmp) == "number" then bobAmp else 0.22,
					})
				end
			end
		end
	end

	-- Hook ShellChunks for instant 60 FPS final break-off debris
	local shellFolder = inst:FindFirstChild("ShellChunks")
	if shellFolder then
		for _, chunk in shellFolder:GetChildren() do
			if chunk:IsA("Model") then
				if chunk:GetAttribute("Broken") == true then
					hideOriginalChunk(chunk)
				else
					table.insert(
						connections,
						chunk:GetAttributeChangedSignal("Broken"):Connect(function()
							if chunk:GetAttribute("Broken") == true then
								local isFinal = chunk:GetAttribute("FinalBreak") == true
								spawnChunkDebris(chunk, inst, rarityColor, isFinal)
							end
						end)
					)
				end
			end
		end
	end

	local function resolveHealthbar(rec: MeteorRecord)
		ensureHealthbarReferences(rec)
		if rec.hpFill then
			rec.hpFill.Size = UDim2.new(math.clamp(rec.localHpRatio, 0, 1), 0, 1, 0)
		end
	end

	local record: MeteorRecord = {
		model = inst,
		body = body,
		rarity = rarity,
		rarityColor = rarityColor,
		phaseOffset = rng:NextNumber(0, math.pi * 2),
		lights = lights,
		pulseCrystals = pulseCrystals,
		pulseCorePart = pulseCorePart,
		pulseCoreBaseSize = pulseCoreBaseSize,
		coreGlowLight = coreGlowLight,
		coreGlowBaseBrightness = coreGlowBaseBrightness,
		coreGlowBaseRange = coreGlowBaseRange,
		orbitRings = orbitRings,
		orbitShards = orbitShards,
		hpGui = nil,
		hpBar = nil,
		hpFill = nil,
		hpStroke = nil,
		hpRarityLabel = nil,
		hpRarityStroke = nil,
		hpWeightLabel = nil,
		hpWeightStroke = nil,
		localHpRatio = 1,
		localBrokenChunks = {},
		connections = connections,
	}

	resolveHealthbar(record)

	-- Guard if MinePrompt, Healthbar, Bar, or Fill replicates after the tag
	table.insert(
		connections,
		inst.DescendantAdded:Connect(function(desc)
			if desc.Name == "MinePrompt" then
				updateMeteorPrompt(inst)
			elseif desc.Name == "Healthbar" or desc.Name == "Bar" or desc.Name == "Fill" or desc.Name == "RarityLabel" or desc.Name == "WeightLabel" then
				resolveHealthbar(record)
			end
		end)
	)

	activeMeteors[inst] = record

	updateMeteorPrompt(inst)
end

local function updateHealthbarFades()
	local refPos: Vector3? = nil
	local char = localPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		refPos = hrp.Position
	else
		local cam = workspace.CurrentCamera
		if cam then
			refPos = cam.CFrame.Position
		end
	end
	if not refPos then
		return
	end

	local fadeSpan = HP_FADE_FAR - HP_FADE_NEAR
	for meteor, rec in activeMeteors do
		if not (rec.hpGui and rec.hpGui.Parent and rec.hpFill and rec.hpFill.Parent) then
			ensureHealthbarReferences(rec)
		end
		local gui = rec.hpGui
		if not (gui and gui.Parent and rec.body.Parent) then
			continue
		end

		local dist = (rec.body.Position - refPos).Magnitude
		if currentlyMinedMeteor == meteor or dist <= HP_FADE_NEAR then
			gui.Enabled = true
			if rec.hpBar then
				rec.hpBar.BackgroundTransparency = 0
			end
			if rec.hpFill then
				rec.hpFill.BackgroundTransparency = 0
			end
			if rec.hpStroke then
				rec.hpStroke.Transparency = 0
			end
			if rec.hpRarityLabel then
				rec.hpRarityLabel.TextTransparency = 0
			end
			if rec.hpRarityStroke then
				rec.hpRarityStroke.Transparency = 0
			end
			if rec.hpWeightLabel then
				rec.hpWeightLabel.TextTransparency = 0
			end
			if rec.hpWeightStroke then
				rec.hpWeightStroke.Transparency = 0
			end
		elseif dist > HP_FADE_FAR then
			gui.Enabled = false
		else
			gui.Enabled = true
			local alpha = math.clamp((HP_FADE_FAR - dist) / fadeSpan, 0, 1)
			local tr = 1 - alpha
			if rec.hpBar then
				rec.hpBar.BackgroundTransparency = tr
			end
			if rec.hpFill then
				rec.hpFill.BackgroundTransparency = tr
			end
			if rec.hpStroke then
				rec.hpStroke.Transparency = tr
			end
			if rec.hpRarityLabel then
				rec.hpRarityLabel.TextTransparency = tr
			end
			if rec.hpRarityStroke then
				rec.hpRarityStroke.Transparency = tr
			end
			if rec.hpWeightLabel then
				rec.hpWeightLabel.TextTransparency = tr
			end
			if rec.hpWeightStroke then
				rec.hpWeightStroke.Transparency = tr
			end
		end
	end
end

local function updateAmbientEffects(now: number)
	local cam = workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else nil

	for meteor, rec in activeMeteors do
		if not meteor.Parent or not rec.body.Parent then
			untrackMeteor(meteor)
			continue
		end

		local center = rec.body.Position
		if camPos then
			local maxDist = if rec.rarity == "Eternal" or rec.rarity == "Secret" or rec.rarity == "Cosmic" or rec.rarity == "Mythic"
				then COSMIC_CULL_DIST
				elseif rec.rarity == "Legendary" then LEGENDARY_CULL_DIST
				else IDLE_CULL_DIST
			if (center - camPos).Magnitude > maxDist then
				continue
			end
		end

		local phase = now + rec.phaseOffset
		local isHighTier = rec.rarity == "Rare" or rec.rarity == "Epic" or rec.rarity == "Legendary" or rec.rarity == "Mythic" or rec.rarity == "Cosmic" or rec.rarity == "Secret" or rec.rarity == "Eternal"

		-- Calculate local damage progress (0 = full HP, 1 = nearly broken) for progressive Core glow
		local damageRatio = math.clamp(1 - rec.localHpRatio, 0, 1)

		-- 1. Subtle PointLight pulsing on Rare/Epic/Legendary + intensifying Core glow as HP drops
		local pulseWave = math.sin(phase * 3.1)
		for _, entry in rec.lights do
			if not entry.light.Parent then
				continue
			end
			local mult = 1
			if isHighTier then
				mult += 0.18 * pulseWave
			end
			if entry.isCore and damageRatio > 0.01 then
				mult += damageRatio * 1.15 + (damageRatio * 0.28 * math.sin(phase * 7.5))
				entry.light.Range = entry.baseRange * (1 + damageRatio * 0.45)
			end
			entry.light.Brightness = entry.baseBrightness * mult
		end

		-- Client-only inner glow ramp for Common/Uncommon cores that had no native PointLight
		if rec.coreGlowLight and rec.coreGlowBaseBrightness == 0 and rec.coreGlowLight.Parent then
			if damageRatio > 0.02 then
				local glowPulse = 1 + 0.2 * math.sin(phase * 7.0)
				rec.coreGlowLight.Brightness = damageRatio * 1.35 * glowPulse
				rec.coreGlowLight.Range = 5 + damageRatio * 5.5
			else
				rec.coreGlowLight.Brightness = 0
			end
		end

		-- 2. Subtle neon crystal shimmer on Rare/Epic/Legendary (and HoneyRock glow)
		if isHighTier and #rec.pulseCrystals > 0 then
			local glowAlpha = 0.1 + 0.1 * math.sin(phase * 3.4)
			for _, cEntry in rec.pulseCrystals do
				if cEntry.part.Parent then
					cEntry.part.Color = cEntry.baseColor:Lerp(Color3.new(1, 1, 1), glowAlpha)
					if cEntry.part.Name == "AquaBaseRing" then
						cEntry.part.Transparency = cEntry.baseTransparency + 0.12 * math.sin(phase * 2.6)
					end
				end
			end
		end

		-- 3. SolarRelic (Legendary): TWO counter-rotating thin neon gold rings
		for _, ring in rec.orbitRings do
			if ring.model.Parent then
				ring.model:PivotTo(CFrame.new(center) * ring.tiltCf * CFrame.Angles(0, now * ring.speed, 0))
			end
		end

		-- 4. SolarRelic (Legendary): orbiting & gently bobbing golden shards
		for _, shard in rec.orbitShards do
			if shard.part.Parent then
				local angle = shard.baseAngle + now * shard.speed
				local yOff = shard.baseHeight + math.sin(now * 2.6 + shard.baseAngle) * shard.bobAmp
				local pos = center + Vector3.new(math.cos(angle) * shard.radius, yOff, math.sin(angle) * shard.radius)
				shard.part.CFrame = CFrame.new(pos) * CFrame.Angles(now * 1.4 + shard.baseAngle, angle + math.pi * 0.5, math.sin(now * 1.8 + shard.baseAngle) * 0.45)
			end
		end

		-- 5. AmethystGeode (Epic): pulsing core orb
		if rec.pulseCorePart and rec.pulseCoreBaseSize and rec.pulseCorePart.Parent then
			local scale = 1 + (0.08 + damageRatio * 0.06) * math.sin(phase * 4.4)
			rec.pulseCorePart.Size = rec.pulseCoreBaseSize * scale
		end
	end
end

-- ============================================================================
-- MINING BLOCKED ALERT ("NoStrength" via unified CandyNotify)
-- ============================================================================

local NO_STRENGTH_TEXT = '💪 Too weak! <font color="#FFD43B">Train at your base</font> first! 🔥'
local NO_STRENGTH_DEBOUNCE = 1.2

local function setupNoStrengthAlert(): () -> ()
	local lastShownAt = 0
	return function()
		local now = os.clock()
		if now - lastShownAt < NO_STRENGTH_DEBOUNCE then
			return
		end
		lastShownAt = now
		CandyNotify.Show(NO_STRENGTH_TEXT)
	end
end

-- ============================================================================
-- INIT
-- ============================================================================

function Mining.Init()
	RigPoseController.Init()

	local existingDebris = workspace:FindFirstChild("ClientMeteorDebris")
	if existingDebris then
		existingDebris:Destroy()
	end
	debrisFolder = Instance.new("Folder")
	debrisFolder.Name = "ClientMeteorDebris"
	debrisFolder.Parent = workspace

	isCarrying = localPlayer:GetAttribute("CarriedRockZone") ~= nil
	localPlayer:GetAttributeChangedSignal("CarriedRockZone"):Connect(function()
		isCarrying = localPlayer:GetAttribute("CarriedRockZone") ~= nil
		refreshAllMeteorPrompts()
	end)

	-- Backup guard: if server clears IsMining attribute, immediately restore prompt on previously mined meteor
	localPlayer:GetAttributeChangedSignal("IsMining"):Connect(function()
		if localPlayer:GetAttribute("IsMining") ~= true and currentlyMinedMeteor ~= nil then
			setCurrentlyMined(nil)
		end
	end)

	for _, inst in CollectionService:GetTagged(MeteorConfig.Tag) do
		trackMeteor(inst)
	end
	CollectionService:GetInstanceAddedSignal(MeteorConfig.Tag):Connect(trackMeteor)
	CollectionService:GetInstanceRemovedSignal(MeteorConfig.Tag):Connect(untrackMeteor)

	RunService.RenderStepped:Connect(function(dt: number)
		local clampedDt = math.min(dt, 0.05)
		local now = os.clock()
		updateShakes(clampedDt)
		updateFlyingDebris(clampedDt)
		updateAmbientEffects(now)
		updateMineZoneCircle(now)
		updateHealthbarFades()
	end)

	local showNoStrengthAlert = setupNoStrengthAlert()

	local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")

	local miningBlockedRemote = remotesFolder:WaitForChild("MiningBlocked") :: RemoteEvent
	miningBlockedRemote.OnClientEvent:Connect(function(reason: string?)
		if reason == "NoStrength" then
			showNoStrengthAlert()
		end
	end)

	local miningStateRemote = remotesFolder:WaitForChild("MiningState") :: RemoteEvent
	miningStateRemote.OnClientEvent:Connect(function(targetMeteor: Instance?)
		if typeof(targetMeteor) == "Instance" and targetMeteor:IsA("Model") then
			setCurrentlyMined(targetMeteor)
		else
			setCurrentlyMined(nil)
		end
	end)

	local playerHpRemote = remotesFolder:WaitForChild("MeteorPlayerHP") :: RemoteEvent
	playerHpRemote.OnClientEvent:Connect(function(meteor: Instance?, currentHp: any, maxHp: any, isReset: any)
		if not (typeof(meteor) == "Instance" and meteor:IsA("Model")) then
			return
		end
		local rec = activeMeteors[meteor]
		if not rec then
			trackMeteor(meteor)
			rec = activeMeteors[meteor]
		end
		local curVal = if type(currentHp) == "number" then currentHp else 1
		local maxVal = if type(maxHp) == "number" and maxHp > 0 then maxHp else 1
		local ratio = math.clamp(curVal / maxVal, 0, 1)
		if rec then
			applyLocalMeteorHpRatio(rec, ratio, isReset == true)
			if isReset ~= true and ratio > 0 then
				breakLocalShellChunksForRatio(rec, ratio)
			end
		else
			-- Direct fallback if record couldn't be created yet
			local fill = meteor:FindFirstChild("Fill", true)
			if fill and fill:IsA("Frame") then
				fill.Size = UDim2.new(if isReset == true then 1 else ratio, 0, 1, 0)
			end
		end
	end)

	local hitRemote = remotesFolder:WaitForChild("MeteorHit") :: RemoteEvent
	hitRemote.OnClientEvent:Connect(function(meteor: Instance, miningPlayer: Instance?)
		if typeof(miningPlayer) == "Instance" and miningPlayer:IsA("Player") then
			RigPoseController.NotifyHit(miningPlayer)
		end
		if not meteor:IsA("Model") or not meteor.Parent then
			return
		end
		triggerShake(meteor)
		triggerHitFlash(meteor)
		emitHitParticles(meteor)
	end)

	local breakRemote = remotesFolder:WaitForChild("MeteorBreak") :: RemoteEvent
	breakRemote.OnClientEvent:Connect(function(
		meteorPos: Vector3,
		groundY: number,
		rarityStr: string,
		accentColor: Color3,
		size: number,
		hasShellChunks: boolean
	)
		if typeof(meteorPos) ~= "Vector3" or type(groundY) ~= "number" or type(rarityStr) ~= "string" then
			return
		end
		local safeAccent = if typeof(accentColor) == "Color3" then accentColor else MeteorConfig.GetRarityColor(rarityStr :: MeteorConfig.Rarity)
		local safeSize = if type(size) == "number" then size else 1
		playFinalBreakEffect(meteorPos, groundY, rarityStr, safeAccent, safeSize, hasShellChunks == true)
	end)
end

return Mining
