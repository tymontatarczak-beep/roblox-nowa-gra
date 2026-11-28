--!strict
-- Client-side Base Goobers visuals, controls, and 60 FPS animations:
-- 1) Candy green "🐾 Place in Base" button above the hotbar when holding a Goober inside own base,
--    plus direct click/tap on base grass to place (with outside-base & base-full notices).
-- 2) Gobblers are unequipped exclusively via the Active Gobblers GUI (no world Pick Up prompt).
-- 3) Smooth 60 FPS walking hop, gentle idle breathing, and joyful hatch celebration jumps + sparks + 3D emojis.
-- 4) Staggered floating "+$X" 3D candy popups above the owner's active Goobers every 2.5-3.5s.
-- ZERO external rbxassetid:// assets.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local PickaxeBar = require(script.Parent.PickaxeBar)
local PlatformUI = require(script.Parent.PlatformUI)

local BaseGoobersVisuals = {}

local ANIM_CULL_DIST = 175
local CASH_POP_CULL_DIST = 115
local CASH_POP_MIN_INTERVAL = 2.5
local CASH_POP_MAX_INTERVAL = 3.5
local CASH_POP_DURATION = 0.8
local CELEBRATE_EMOJIS = { "🎉", "❤️", "✨", "⭐", "🥳" }
local PLOT_CHECK_GRACE = 1.5

type PlanetRingAnim = {
	Model: Model,
	BaseLocalPos: Vector3,
	TiltCf: CFrame,
	Speed: number,
}

type CosmicMoonAnim = {
	Part: BasePart,
	Radius: number,
	Speed: number,
	BaseAngle: number,
	BaseHeight: number,
	BobAmp: number,
}

type LocalPartAnim = {
	Model: Model,
	BaseLocalCf: CFrame,
	Side: number,
	Index: number,
}

type GooberVisual = {
	Model: Model,
	Primary: BasePart,
	OwnerUserId: number,
	CashPerSec: number,
	TopOffset: number,
	Phase: number,
	AnimStyle: string,
	VisualPos: Vector3,
	VisualYaw: number,
	LastState: string,
	LastCelebrateId: number,
	CelebrateStartClock: number,
	NextCashPopTime: number,
	SparkEmitter: ParticleEmitter?,
	SolarHalo: Model?,
	SolarHaloLocalPos: Vector3,
	SolarHaloSpeed: number,
	ScorpionTail: Model?,
	ScorpionTailLocalPos: Vector3,
	PlanetRings: { PlanetRingAnim },
	CosmicMoons: { CosmicMoonAnim },
	BunnyEars: { LocalPartAnim },
	FoxTail: LocalPartAnim?,
	Flippers: { LocalPartAnim },
	WyrmTongue: LocalPartAnim?,
	Claws: { LocalPartAnim },
	SpiderLegs: { LocalPartAnim },
	SpiderAbdomen: LocalPartAnim?,
	Wings: { LocalPartAnim },
	GolemArms: { LocalPartAnim },
	BeetleHorn: LocalPartAnim?,
	VolcanoTail: LocalPartAnim?,
	MagmaPulseParts: { { Part: BasePart, BaseColor: Color3 } },
	IsHidden: boolean,
	SavedPartShadows: { [BasePart]: boolean },
	SavedDecalTransp: { [Decal]: number },
	SavedEnabled: { [Instance]: boolean },
	Connections: { RBXScriptConnection },
}

local localPlayer = Players.LocalPlayer
local rng = Random.new()
local visuals: { [Model]: GooberVisual } = {}
local watchedPlots: { [Model]: boolean } = {}
local fxFolder: Folder
local initialized = false
local viewOthersGobblers = true
local viewOwnGobblers = true

local function setGooberLocalVisibility(vis: GooberVisual, visible: boolean)
	local shouldHide = not visible
	if vis.IsHidden == shouldHide then
		return
	end
	vis.IsHidden = shouldHide

	if shouldHide then
		table.clear(vis.SavedPartShadows)
		table.clear(vis.SavedDecalTransp)
		table.clear(vis.SavedEnabled)

		for _, desc in vis.Model:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.LocalTransparencyModifier = 1
				vis.SavedPartShadows[desc] = desc.CastShadow
				desc.CastShadow = false
			elseif desc:IsA("Decal") or desc:IsA("Texture") then
				vis.SavedDecalTransp[desc :: Decal] = desc.Transparency
				desc.Transparency = 1
			elseif
				desc:IsA("BillboardGui")
				or desc:IsA("SurfaceGui")
				or desc:IsA("ParticleEmitter")
				or desc:IsA("Beam")
				or desc:IsA("Trail")
				or desc:IsA("Light")
				or desc:IsA("Highlight")
			then
				local anyDesc = desc :: any
				vis.SavedEnabled[desc] = anyDesc.Enabled
				anyDesc.Enabled = false
			end
		end
	else
		for _, desc in vis.Model:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.LocalTransparencyModifier = 0
				local savedShadow = vis.SavedPartShadows[desc]
				if savedShadow ~= nil then
					desc.CastShadow = savedShadow
				end
			elseif desc:IsA("Decal") or desc:IsA("Texture") then
				local savedT = vis.SavedDecalTransp[desc :: Decal]
				if savedT ~= nil then
					desc.Transparency = savedT
				end
			elseif
				desc:IsA("BillboardGui")
				or desc:IsA("SurfaceGui")
				or desc:IsA("ParticleEmitter")
				or desc:IsA("Beam")
				or desc:IsA("Trail")
				or desc:IsA("Light")
				or desc:IsA("Highlight")
			then
				local savedE = vis.SavedEnabled[desc]
				if savedE ~= nil then
					(desc :: any).Enabled = savedE
				end
			end
		end
		table.clear(vis.SavedPartShadows)
		table.clear(vis.SavedDecalTransp)
		table.clear(vis.SavedEnabled)
	end
end

local function refreshGooberVisibility(vis: GooberVisual)
	local isMine = vis.OwnerUserId == localPlayer.UserId
	local shouldShow = if isMine then viewOwnGobblers else viewOthersGobblers
	setGooberLocalVisibility(vis, shouldShow)
end

function BaseGoobersVisuals.SetVisibility(viewOthers: boolean, viewYours: boolean)
	viewOthersGobblers = viewOthers
	viewOwnGobblers = viewYours
	for _, vis in visuals do
		if vis.Model.Parent then
			refreshGooberVisibility(vis)
		end
	end
end

local function yawToward(dx: number, dz: number, fallback: number): number
	if dx * dx + dz * dz < 1e-6 then
		return fallback
	end
	return math.atan2(-dx, -dz)
end

local function lerpAngle(a: number, b: number, alpha: number): number
	local diff = ((b - a + math.pi) % (math.pi * 2)) - math.pi
	return a + diff * alpha
end

local function ensureFxFolder(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	local existing = workspace:FindFirstChild("BaseGooberFX")
	if existing and existing:IsA("Folder") then
		fxFolder = existing
		return fxFolder
	end
	local folder = Instance.new("Folder")
	folder.Name = "BaseGooberFX"
	folder.Parent = workspace
	fxFolder = folder
	return folder
end

local function spawnFloating3DText(
	worldPos: Vector3,
	text: string,
	textColor: Color3,
	textSize: number,
	riseStuds: number,
	duration: number
)
	local anchor = Instance.new("Part")
	anchor.Name = "GooberFloatAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(worldPos)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Parent = ensureFxFolder()

	local bb = Instance.new("BillboardGui")
	bb.Name = "FloatText"
	bb.Adornee = anchor
	bb.Size = UDim2.fromOffset(140, 44)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 0, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 120
	bb.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextSize = textSize
	label.TextColor3 = textColor
	label.TextTransparency = 0
	label.Parent = bb

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(10, 14, 20)
	stroke.Thickness = 3.2
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Transparency = 0
	stroke.Parent = label

	local tweenInfo = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(anchor, tweenInfo, {
		CFrame = CFrame.new(worldPos + Vector3.new(0, riseStuds, 0)),
	}):Play()

	-- Keep text crisp for the first 35% of flight, then smoothly fade out
	local fadeDelay = duration * 0.35
	local fadeTime = duration * 0.65
	task.delay(fadeDelay, function()
		if label.Parent then
			local fadeInfo = TweenInfo.new(fadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(label, fadeInfo, { TextTransparency = 1 }):Play()
			TweenService:Create(stroke, fadeInfo, { Transparency = 1 }):Play()
		end
	end)

	task.delay(duration + 0.08, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

local function createCelebrateSparks(primary: BasePart): ParticleEmitter
	local existingAtt = primary:FindFirstChild("CelebrateSparkAttachment")
	if existingAtt and existingAtt:IsA("Attachment") then
		local existingEmitter = existingAtt:FindFirstChildOfClass("ParticleEmitter")
		if existingEmitter then
			return existingEmitter
		end
	end

	local att = Instance.new("Attachment")
	att.Name = "CelebrateSparkAttachment"
	att.Position = Vector3.new(0, 0.5, 0)
	att.Parent = primary

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "CelebrateSparks"
	emitter.Enabled = false
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 110)),
		ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 118, 210)),
		ColorSequenceKeypoint.new(0.7, Color3.fromRGB(92, 245, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(110, 255, 128)),
	})
	emitter.LightEmission = 1
	emitter.Lifetime = NumberRange.new(0.55, 1.0)
	emitter.Speed = NumberRange.new(6, 13)
	emitter.SpreadAngle = Vector2.new(120, 120)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Acceleration = Vector3.new(0, -14, 0)
	emitter.Drag = 2.5
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42),
		NumberSequenceKeypoint.new(0.6, 0.24),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Parent = att
	return emitter
end

local function triggerCelebrateFX(vis: GooberVisual)
	if vis.IsHidden then
		return
	end
	local function popOnce()
		if vis.IsHidden or not vis.Model.Parent or not vis.Primary.Parent then
			return
		end
		if vis.SparkEmitter and vis.SparkEmitter.Parent then
			vis.SparkEmitter:Emit(PlatformUI.ScaleEmitCount(18))
		end
		local emoji = CELEBRATE_EMOJIS[rng:NextInteger(1, #CELEBRATE_EMOJIS)]
		local startPos = vis.VisualPos + Vector3.new(rng:NextNumber(-0.4, 0.4), vis.TopOffset + 0.9, rng:NextNumber(-0.4, 0.4))
		spawnFloating3DText(startPos, emoji, Color3.fromRGB(255, 255, 255), 34, 2.5, 1.1)
	end

	popOnce()
	local celId = vis.LastCelebrateId
	task.delay(0.85, function()
		if vis.Model.Parent and vis.LastState == "Celebrate" and vis.LastCelebrateId == celId then
			popOnce()
		end
	end)
	task.delay(1.7, function()
		if vis.Model.Parent and vis.LastState == "Celebrate" and vis.LastCelebrateId == celId then
			popOnce()
		end
	end)
end

local function unregisterGoober(model: Model)
	local vis = visuals[model]
	if not vis then
		return
	end
	for _, conn in vis.Connections do
		conn:Disconnect()
	end
	visuals[model] = nil
end

local function registerGoober(model: Instance)
	if not model:IsA("Model") or visuals[model] then
		return
	end

	local primary = model.PrimaryPart
	if not primary then
		-- Wait briefly for PrimaryPart replication
		task.spawn(function()
			for _ = 1, 20 do
				if not model.Parent then
					return
				end
				if model.PrimaryPart then
					registerGoober(model)
					return
				end
				task.wait(0.05)
			end
		end)
		return
	end

	local rawOwner = model:GetAttribute("OwnerUserId")
	local ownerId = if type(rawOwner) == "number" then rawOwner else 0
	local rawCps = model:GetAttribute("CashPerSec")
	local cps = if type(rawCps) == "number" then rawCps else 1
	local rawTop = model:GetAttribute("TopOffset")
	local topOffset = if type(rawTop) == "number" then rawTop else 1.2
	local rawAnchor = model:GetAttribute("AnchorPos")
	local anchorPos = if typeof(rawAnchor) == "Vector3" then rawAnchor else model:GetPivot().Position
	local rawYaw = model:GetAttribute("Yaw")
	local initialYaw = if type(rawYaw) == "number" then rawYaw else 0
	local rawState = model:GetAttribute("State")
	local initialState = if type(rawState) == "string" then rawState else "Idle"
	local rawCelId = model:GetAttribute("CelebrateId")
	local initialCelId = if type(rawCelId) == "number" then rawCelId else 0

	-- Cache optional Zone 2 animated sub-parts (SolarHalo, ScorpionTail, PlanetRing_1..2, CosmicMoon_1..3)
	-- Relative to primary.CFrame at spawn so PivotTo updates stay 100% drift-free at 60 FPS
	local primaryBaseCf = primary.CFrame

	local solarHalo: Model? = nil
	local solarHaloLocalPos = Vector3.new(0, 0.28, 0.78)
	local solarHaloSpeed = 1.35
	local haloChild = model:FindFirstChild("SolarHalo")
	if haloChild and haloChild:IsA("Model") and haloChild.PrimaryPart then
		solarHalo = haloChild
		solarHaloLocalPos = primaryBaseCf:PointToObjectSpace(haloChild.PrimaryPart.Position)
		local rawSpd = haloChild:GetAttribute("SpinSpeed")
		if type(rawSpd) == "number" then
			solarHaloSpeed = rawSpd
		end
	end

	local scorpionTail: Model? = nil
	local scorpionTailLocalPos = Vector3.new(0, 0.18, 0.62)
	local tailChild = model:FindFirstChild("ScorpionTail")
	if tailChild and tailChild:IsA("Model") and tailChild.PrimaryPart then
		scorpionTail = tailChild
		scorpionTailLocalPos = primaryBaseCf:PointToObjectSpace(tailChild.PrimaryPart.Position)
	end

	local planetRings: { PlanetRingAnim } = {}
	for _, ringName in { "PlanetRing_1", "PlanetRing_2" } do
		local rChild = model:FindFirstChild(ringName)
		if rChild and rChild:IsA("Model") and rChild.PrimaryPart then
			local tiltX = rChild:GetAttribute("TiltX")
			local tiltZ = rChild:GetAttribute("TiltZ")
			local rSpeed = rChild:GetAttribute("RingSpeed")
			table.insert(planetRings, {
				Model = rChild,
				BaseLocalPos = primaryBaseCf:PointToObjectSpace(rChild.PrimaryPart.Position),
				TiltCf = CFrame.Angles(
					if type(tiltX) == "number" then tiltX else 0,
					0,
					if type(tiltZ) == "number" then tiltZ else 0
				),
				Speed = if type(rSpeed) == "number" then rSpeed else 1.2,
			})
		end
	end

	local cosmicMoons: { CosmicMoonAnim } = {}
	for i = 1, 3 do
		local mChild = model:FindFirstChild("CosmicMoon_" .. tostring(i))
		if mChild and mChild:IsA("BasePart") then
			local rad = mChild:GetAttribute("OrbitRadius")
			local spd = mChild:GetAttribute("OrbitSpeed")
			local ang = mChild:GetAttribute("OrbitAngle")
			local h = mChild:GetAttribute("OrbitHeight")
			local bob = mChild:GetAttribute("OrbitBob")
			if type(rad) == "number" and type(spd) == "number" and type(ang) == "number" then
				table.insert(cosmicMoons, {
					Part = mChild,
					Radius = rad,
					Speed = spd,
					BaseAngle = ang,
					BaseHeight = if type(h) == "number" then h else 0.25,
					BobAmp = if type(bob) == "number" then bob else 0.16,
				})
			end
		end
	end

	local rawAnimStyle = model:GetAttribute("AnimStyle")
	local animStyle = if type(rawAnimStyle) == "string" then rawAnimStyle else ""

	local function captureLocalModel(childName: string, side: number, index: number): LocalPartAnim?
		local child = model:FindFirstChild(childName)
		if child and child:IsA("Model") and child.PrimaryPart then
			return {
				Model = child,
				BaseLocalCf = primaryBaseCf:ToObjectSpace(child:GetPivot()),
				Side = side,
				Index = index,
			}
		end
		return nil
	end

	local bunnyEars: { LocalPartAnim } = {}
	local earL = captureLocalModel("BunnyEar_L", -1, 1)
	if earL then table.insert(bunnyEars, earL) end
	local earR = captureLocalModel("BunnyEar_R", 1, 2)
	if earR then table.insert(bunnyEars, earR) end

	local foxTail = captureLocalModel("FoxTail", 1, 1)

	local flippers: { LocalPartAnim } = {}
	local flipL = captureLocalModel("Flipper_L", -1, 1)
	if flipL then table.insert(flippers, flipL) end
	local flipR = captureLocalModel("Flipper_R", 1, 2)
	if flipR then table.insert(flippers, flipR) end

	local wyrmTongue = captureLocalModel("WyrmTongue", 1, 1)

	local claws: { LocalPartAnim } = {}
	local clawL = captureLocalModel("Claw_L", -1, 1)
	if clawL then table.insert(claws, clawL) end
	local clawR = captureLocalModel("Claw_R", 1, 2)
	if clawR then table.insert(claws, clawR) end

	local spiderLegs: { LocalPartAnim } = {}
	for i = 1, 8 do
		local legChild = model:FindFirstChild("SpiderLeg_" .. tostring(i))
		if legChild and legChild:IsA("Model") and legChild.PrimaryPart then
			local lSide = legChild:GetAttribute("LegSide")
			local lIdx = legChild:GetAttribute("LegIndex")
			table.insert(spiderLegs, {
				Model = legChild,
				BaseLocalCf = primaryBaseCf:ToObjectSpace(legChild:GetPivot()),
				Side = if type(lSide) == "number" then lSide else 1,
				Index = if type(lIdx) == "number" then lIdx else i,
			})
		end
	end

	local spiderAbdomen = captureLocalModel("SpiderAbdomen", 1, 1)

	local wings: { LocalPartAnim } = {}
	local wingL = captureLocalModel("Wing_L", -1, 1)
	if wingL then table.insert(wings, wingL) end
	local wingR = captureLocalModel("Wing_R", 1, 2)
	if wingR then table.insert(wings, wingR) end

	local golemArms: { LocalPartAnim } = {}
	local armL = captureLocalModel("GolemArm_L", -1, 1)
	if armL then table.insert(golemArms, armL) end
	local armR = captureLocalModel("GolemArm_R", 1, 2)
	if armR then table.insert(golemArms, armR) end

	local beetleHorn = captureLocalModel("BeetleHorn", 1, 1)
	local volcanoTail = captureLocalModel("VolcanoTail", 1, 1)

	local magmaPulseParts: { { Part: BasePart, BaseColor: Color3 } } = {}
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") and desc:GetAttribute("MagmaPulse") == true then
			local rawBase = desc:GetAttribute("BaseColor")
			local baseCol = if typeof(rawBase) == "Color3" then rawBase else desc.Color
			table.insert(magmaPulseParts, { Part = desc, BaseColor = baseCol })
		end
	end

	local conns: { RBXScriptConnection } = {}
	local now = os.clock()

	local vis: GooberVisual = {
		Model = model,
		Primary = primary,
		OwnerUserId = ownerId,
		CashPerSec = cps,
		TopOffset = topOffset,
		Phase = rng:NextNumber(0, math.pi * 2),
		AnimStyle = animStyle,
		VisualPos = anchorPos,
		VisualYaw = initialYaw,
		LastState = initialState,
		LastCelebrateId = initialCelId,
		CelebrateStartClock = now,
		NextCashPopTime = now + rng:NextNumber(0.8, 3.2),
		SparkEmitter = createCelebrateSparks(primary),
		SolarHalo = solarHalo,
		SolarHaloLocalPos = solarHaloLocalPos,
		SolarHaloSpeed = solarHaloSpeed,
		ScorpionTail = scorpionTail,
		ScorpionTailLocalPos = scorpionTailLocalPos,
		PlanetRings = planetRings,
		CosmicMoons = cosmicMoons,
		BunnyEars = bunnyEars,
		FoxTail = foxTail,
		Flippers = flippers,
		WyrmTongue = wyrmTongue,
		Claws = claws,
		SpiderLegs = spiderLegs,
		SpiderAbdomen = spiderAbdomen,
		Wings = wings,
		GolemArms = golemArms,
		BeetleHorn = beetleHorn,
		VolcanoTail = volcanoTail,
		MagmaPulseParts = magmaPulseParts,
		IsHidden = false,
		SavedPartShadows = {},
		SavedDecalTransp = {},
		SavedEnabled = {},
		Connections = conns,
	}

	table.insert(
		conns,
		model:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			local v = model:GetAttribute("OwnerUserId")
			vis.OwnerUserId = if type(v) == "number" then v else 0
			refreshGooberVisibility(vis)
		end)
	)
	table.insert(
		conns,
		model:GetAttributeChangedSignal("CashPerSec"):Connect(function()
			local v = model:GetAttribute("CashPerSec")
			vis.CashPerSec = if type(v) == "number" then v else 1
		end)
	)
	table.insert(
		conns,
		model.AncestryChanged:Connect(function(_, parent)
			if not parent then
				unregisterGoober(model)
			end
		end)
	)
	table.insert(
		conns,
		model.DescendantAdded:Connect(function(desc: Instance)
			if not vis.IsHidden then
				return
			end
			if desc:IsA("BasePart") then
				desc.LocalTransparencyModifier = 1
				vis.SavedPartShadows[desc] = desc.CastShadow
				desc.CastShadow = false
			elseif desc:IsA("Decal") or desc:IsA("Texture") then
				vis.SavedDecalTransp[desc :: Decal] = desc.Transparency
				desc.Transparency = 1
			elseif
				desc:IsA("BillboardGui")
				or desc:IsA("SurfaceGui")
				or desc:IsA("ParticleEmitter")
				or desc:IsA("Beam")
				or desc:IsA("Trail")
				or desc:IsA("Light")
				or desc:IsA("Highlight")
			then
				local anyDesc = desc :: any
				vis.SavedEnabled[desc] = anyDesc.Enabled
				anyDesc.Enabled = false
			end
		end)
	)

	visuals[model] = vis
	refreshGooberVisibility(vis)
end

local function watchActiveFolder(folder: Instance)
	if not folder:IsA("Folder") then
		return
	end
	folder.ChildAdded:Connect(registerGoober)
	folder.ChildRemoved:Connect(function(child)
		if child:IsA("Model") then
			unregisterGoober(child)
		end
	end)
	for _, child in folder:GetChildren() do
		registerGoober(child)
	end
end

local function watchPlot(plot: Instance)
	if not plot:IsA("Model") or watchedPlots[plot] then
		return
	end
	watchedPlots[plot] = true

	local existing = plot:FindFirstChild("ActiveGoobers")
	if existing then
		watchActiveFolder(existing)
	end
	plot.ChildAdded:Connect(function(child)
		if child.Name == "ActiveGoobers" then
			watchActiveFolder(child)
		end
	end)
end

local function getOwnPlotAndBase(): (Model?, BasePart?)
	local plotsFolder = workspace:FindFirstChild("PlotSpawns")
	if not plotsFolder then
		return nil, nil
	end

	local plotIndex = localPlayer:GetAttribute("AssignedPlotIndex")
	if type(plotIndex) == "number" then
		local plot = plotsFolder:FindFirstChild("Plot_" .. tostring(plotIndex))
		if plot and plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == localPlayer.UserId then
			local base = plot.PrimaryPart or plot:FindFirstChild("Base")
			if base and base:IsA("BasePart") then
				return plot, base
			end
		end
	end

	for _, child in plotsFolder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == localPlayer.UserId then
			local base = child.PrimaryPart or child:FindFirstChild("Base")
			if base and base:IsA("BasePart") then
				return child, base
			end
		end
	end

	return nil, nil
end

local function isPlayerInsideOwnBase(): boolean
	local character = localPlayer.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (hrp and hrp:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return false
	end

	local _plot, base = getOwnPlotAndBase()
	if not base then
		return false
	end

	local localPos = base.CFrame:PointToObjectSpace(hrp.Position)
	local halfX = base.Size.X * 0.5 + PLOT_CHECK_GRACE
	local halfZ = base.Size.Z * 0.5 + PLOT_CHECK_GRACE
	return math.abs(localPos.X) <= halfX and math.abs(localPos.Z) <= halfZ
end

local function isHoldingGoober(): (boolean, string?)
	if localPlayer:GetAttribute("CarriedRockZone") ~= nil or localPlayer:GetAttribute("CarriedRockId") ~= nil then
		return false, nil
	end
	if localPlayer:GetAttribute("IsTraining") == true then
		return false, nil
	end
	local selected = PickaxeBar.GetSelectedItem()
	if selected and selected.ItemKind == "Goober" then
		return true, selected.Id
	end
	return false, nil
end

function BaseGoobersVisuals.Init()
	if initialized then
		return
	end
	initialized = true

	ensureFxFolder()

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local placeGooberRemote = remotes:WaitForChild("PlaceGoober") :: RemoteEvent
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	-- Clean candy green "🐾 Place in Base" button above the hotbar (no dark box behind it)
	local gui = Instance.new("ScreenGui")
	gui.Name = "BaseGooberPlaceGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10
	gui.Parent = playerGui

	local placeButton = Instance.new("TextButton")
	placeButton.Name = "PlaceInBaseButton"
	placeButton.AnchorPoint = Vector2.new(0.5, 1)
	placeButton.Position = UDim2.new(0.5, 0, 1, -106)
	placeButton.Size = UDim2.fromOffset(226, 44)
	placeButton.BackgroundColor3 = Color3.fromRGB(76, 232, 98)
	placeButton.BorderSizePixel = 0
	placeButton.AutoButtonColor = false
	placeButton.Font = Enum.Font.FredokaOne
	placeButton.Text = "🐾 Place in Base"
	placeButton.TextSize = 23
	placeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	placeButton.Visible = false
	placeButton.ZIndex = 6
	placeButton.Parent = gui

	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0, 18)
	btnCorner.Parent = placeButton

	local btnGradient = Instance.new("UIGradient")
	btnGradient.Rotation = 90
	btnGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(115, 255, 130)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(40, 194, 72)),
	})
	btnGradient.Parent = placeButton

	local btnBorderStroke = Instance.new("UIStroke")
	btnBorderStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	btnBorderStroke.LineJoinMode = Enum.LineJoinMode.Round
	btnBorderStroke.Color = Color3.fromRGB(18, 92, 36)
	btnBorderStroke.Thickness = 3.8
	btnBorderStroke.Parent = placeButton

	local btnTextStroke = Instance.new("UIStroke")
	btnTextStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	btnTextStroke.LineJoinMode = Enum.LineJoinMode.Round
	btnTextStroke.Color = Color3.fromRGB(14, 66, 26)
	btnTextStroke.Thickness = 2.8
	btnTextStroke.Parent = placeButton

	local btnScale = Instance.new("UIScale")
	btnScale.Scale = 1
	btnScale.Parent = placeButton

	local lastPlaceClick = 0

	placeButton.MouseEnter:Connect(function()
		TweenService:Create(btnScale, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.06 }):Play()
	end)
	placeButton.MouseLeave:Connect(function()
		TweenService:Create(btnScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
	end)
	placeButton.Activated:Connect(function()
		local now = os.clock()
		if now - lastPlaceClick < 0.25 then
			return
		end
		local holding, gooberId = isHoldingGoober()
		if not (holding and gooberId) then
			return
		end
		lastPlaceClick = now
		btnScale.Scale = 0.92
		TweenService:Create(btnScale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		placeGooberRemote:FireServer(gooberId, nil)
	end)

	-- Direct click / tap on the grass inside own base (or feedback when clicking outside base)
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end

		local holding, gooberId = isHoldingGoober()
		if not (holding and gooberId) then
			return
		end

		local now = os.clock()
		if now - lastPlaceClick < 0.35 then
			return
		end

		local camera = workspace.CurrentCamera
		if not camera then
			return
		end

		local ray = camera:ViewportPointToRay(input.Position.X, input.Position.Y)
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		local excludeList: { Instance } = { ensureFxFolder() }
		if localPlayer.Character then
			table.insert(excludeList, localPlayer.Character)
		end
		local plotsFolder = workspace:FindFirstChild("PlotSpawns")
		if plotsFolder then
			for _, plot in plotsFolder:GetChildren() do
				local active = plot:FindFirstChild("ActiveGoobers")
				if active then
					table.insert(excludeList, active)
				end
			end
		end
		rayParams.FilterDescendantsInstances = excludeList

		local result = workspace:Raycast(ray.Origin, ray.Direction * 140, rayParams)
		if not result then
			return
		end

		lastPlaceClick = now
		placeGooberRemote:FireServer(gooberId, result.Position)
	end)

	-- Watch PlotSpawns
	task.spawn(function()
		local plotsFolder = workspace:WaitForChild("PlotSpawns")
		plotsFolder.ChildAdded:Connect(watchPlot)
		for _, plot in plotsFolder:GetChildren() do
			watchPlot(plot)
		end
	end)

	-- Smooth 60 FPS animation loop + Place button visibility update
	local lastButtonVisible = false
	RunService.RenderStepped:Connect(function(dt: number)
		local clampedDt = math.min(dt, 0.1)
		local now = os.clock()
		local camera = workspace.CurrentCamera
		local camPos = if camera then camera.CFrame.Position else Vector3.zero

		-- Update "🐾 Place in Base" button visibility & lift GooberTooltip cleanly above it
		local holding = isHoldingGoober()
		local shouldShowBtn = holding and isPlayerInsideOwnBase()
		if shouldShowBtn ~= lastButtonVisible then
			lastButtonVisible = shouldShowBtn
			placeButton.Visible = shouldShowBtn
			PickaxeBar.SetTooltipLift(if shouldShowBtn then 56 else 0)
			if shouldShowBtn then
				btnScale.Scale = 0.72
				TweenService:Create(btnScale, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
			end
		end

		for model, vis in visuals do
			if not model.Parent or not vis.Primary.Parent then
				unregisterGoober(model)
				continue
			end

			if vis.IsHidden then
				continue
			end

			local rawAnchor = model:GetAttribute("AnchorPos")
			local serverAnchor = if typeof(rawAnchor) == "Vector3" then rawAnchor else vis.VisualPos
			local distToCam = (serverAnchor - camPos).Magnitude

			if distToCam > ANIM_CULL_DIST then
				vis.VisualPos = serverAnchor
				continue
			end

			local rawState = model:GetAttribute("State")
			local state = if type(rawState) == "string" then rawState else "Idle"
			local rawYaw = model:GetAttribute("Yaw")
			local serverYaw = if type(rawYaw) == "number" then rawYaw else vis.VisualYaw
			local rawSpeed = model:GetAttribute("WalkSpeed")
			local walkSpeed = if type(rawSpeed) == "number" then rawSpeed else 6.0
			local rawTarget = model:GetAttribute("TargetPos")
			local targetPos = if typeof(rawTarget) == "Vector3" then rawTarget else serverAnchor
			local rawCelId = model:GetAttribute("CelebrateId")
			local celId = if type(rawCelId) == "number" then rawCelId else 0

			-- Detect fresh celebration trigger (including back-to-back hatches)
			if state == "Celebrate" and (vis.LastState ~= "Celebrate" or celId ~= vis.LastCelebrateId) then
				vis.CelebrateStartClock = now
				vis.LastCelebrateId = celId
				triggerCelebrateFX(vis)
			end
			vis.LastState = state

			-- Smoothly advance & blend horizontal position toward server AnchorPos (zero jitter)
			if state == "Walk" then
				local toTarget = Vector3.new(targetPos.X - vis.VisualPos.X, 0, targetPos.Z - vis.VisualPos.Z)
				local remDist = toTarget.Magnitude
				if remDist > 0.05 then
					local step = math.min(remDist, walkSpeed * clampedDt)
					vis.VisualPos += (toTarget / remDist) * step
				end
				local blend = 1 - math.exp(-10 * clampedDt)
				vis.VisualPos = Vector3.new(
					vis.VisualPos.X + (serverAnchor.X - vis.VisualPos.X) * blend,
					serverAnchor.Y,
					vis.VisualPos.Z + (serverAnchor.Z - vis.VisualPos.Z) * blend
				)
			else
				local blend = 1 - math.exp(-12 * clampedDt)
				vis.VisualPos = Vector3.new(
					vis.VisualPos.X + (serverAnchor.X - vis.VisualPos.X) * blend,
					serverAnchor.Y,
					vis.VisualPos.Z + (serverAnchor.Z - vis.VisualPos.Z) * blend
				)
			end

			-- Compute target yaw & state-specific procedural bounce / wobble
			local offsetY = 0
			local pitchX = 0
			local rollZ = 0
			local extraYaw = 0

			if state == "Celebrate" then
				local rawCelTarget = model:GetAttribute("CelebrateTargetPos")
				local desiredYaw = serverYaw
				if typeof(rawCelTarget) == "Vector3" then
					desiredYaw = yawToward((rawCelTarget :: Vector3).X - vis.VisualPos.X, (rawCelTarget :: Vector3).Z - vis.VisualPos.Z, serverYaw)
				end
				vis.VisualYaw = lerpAngle(vis.VisualYaw, desiredYaw, 1 - math.exp(-18 * clampedDt))

				local elapsed = math.max(0, now - vis.CelebrateStartClock)
				local jumpCycle = elapsed * 2.6
				local jumpIndex = math.floor(jumpCycle)
				local u = jumpCycle - jumpIndex
				local parabola = 4 * u * (1 - u) -- crisp 0 -> 1 -> 0 jump arc
				local peakHeight = if (jumpIndex % 2 == 1) then 2.15 else 1.85
				offsetY = peakHeight * parabola

				if jumpIndex % 2 == 1 then
					extraYaw = u * math.pi * 2 -- joyful 360 spin every second jump
					rollZ = math.sin(u * math.pi) * math.rad(8)
				else
					rollZ = math.sin(u * math.pi * 2) * math.rad(14)
				end
			elseif state == "Walk" then
				local desiredYaw = yawToward(targetPos.X - vis.VisualPos.X, targetPos.Z - vis.VisualPos.Z, serverYaw)
				vis.VisualYaw = lerpAngle(vis.VisualYaw, desiredYaw, 1 - math.exp(-12 * clampedDt))

				local style = vis.AnimStyle
				if style == "Hop" then
					local wave = math.sin(now * 10.5 + vis.Phase)
					offsetY = math.abs(wave) * 1.05
					pitchX = -wave * math.rad(8)
					rollZ = math.cos(now * 5.25 + vis.Phase) * math.rad(4)
				elseif style == "Trot" then
					local wave = math.sin(now * 11.5 + vis.Phase)
					offsetY = math.abs(wave) * 0.72
					extraYaw = math.sin(now * 5.5 + vis.Phase) * math.rad(8)
					rollZ = wave * math.rad(6)
				elseif style == "Waddle" then
					local wave = math.sin(now * 8.0 + vis.Phase)
					offsetY = math.abs(wave) * 0.36
					rollZ = wave * math.rad(14)
					pitchX = math.sin(now * 4.0 + vis.Phase) * math.rad(4)
				elseif style == "BouncySway" then
					local wave = math.sin(now * 8.5 + vis.Phase)
					offsetY = math.abs(wave) * 0.85
					rollZ = wave * math.rad(16)
				elseif style == "Slither" then
					local wave = math.sin(now * 6.5 + vis.Phase)
					offsetY = 0.08 + math.abs(wave) * 0.14
					rollZ = wave * math.rad(11)
					extraYaw = math.cos(now * 6.5 + vis.Phase) * math.rad(12)
				elseif style == "Scuttle" then
					local wave = math.sin(now * 15.0 + vis.Phase)
					offsetY = math.abs(wave) * 0.16
					rollZ = wave * math.rad(4)
				elseif style == "Levitate" then
					offsetY = 0.55 + math.sin(now * 3.0 + vis.Phase) * 0.28
					pitchX = math.rad(-5)
					rollZ = math.sin(now * 2.2 + vis.Phase) * math.rad(4)
				elseif style == "LizardScuttle" then
					local wave = math.sin(now * 14.5 + vis.Phase)
					offsetY = math.abs(wave) * 0.26
					extraYaw = wave * math.rad(12)
					rollZ = wave * math.rad(7)
				elseif style == "CrabHop" then
					local wave = math.sin(now * 10.5 + vis.Phase)
					offsetY = math.abs(wave) * 0.52
					rollZ = wave * math.rad(14)
					extraYaw = math.cos(now * 5.25 + vis.Phase) * math.rad(10)
				elseif style == "GolemHeavy" then
					local wave = math.sin(now * 5.6 + vis.Phase)
					offsetY = math.abs(wave) * 0.28
					rollZ = wave * math.rad(8)
					pitchX = math.abs(wave) * math.rad(5)
				elseif style == "HoundBounce" then
					local wave = math.sin(now * 11.0 + vis.Phase)
					offsetY = math.abs(wave) * 0.92
					pitchX = -wave * math.rad(9)
					rollZ = math.cos(now * 5.5 + vis.Phase) * math.rad(5)
				elseif style == "PhoenixFly" then
					offsetY = 0.72 + math.sin(now * 4.4 + vis.Phase) * 0.34
					pitchX = math.rad(-8) + math.sin(now * 4.4 + vis.Phase) * math.rad(4)
					rollZ = math.sin(now * 2.6 + vis.Phase) * math.rad(7)
				elseif style == "BeetleCharge" then
					local wave = math.sin(now * 8.5 + vis.Phase)
					offsetY = math.abs(wave) * 0.22
					pitchX = math.sin(now * 4.2 + vis.Phase) * math.rad(7)
					rollZ = wave * math.rad(5)
				elseif style == "TigerProwl" then
					local wave = math.sin(now * 9.8 + vis.Phase)
					offsetY = math.abs(wave) * 0.64
					pitchX = math.rad(-6) - math.sin(now * 4.9 + vis.Phase) * math.rad(6)
					rollZ = wave * math.rad(5)
				elseif style == "DragonSoar" then
					offsetY = 0.92 + math.sin(now * 2.5 + vis.Phase) * 0.42
					pitchX = math.rad(-6) + math.sin(now * 2.5 + vis.Phase) * math.rad(4)
					rollZ = math.sin(now * 1.6 + vis.Phase) * math.rad(5)
				elseif style == "SlimeBounce" then
					local wave = math.sin(now * 8.2 + vis.Phase)
					offsetY = math.abs(wave) * 0.96
					pitchX = -wave * math.rad(10)
					rollZ = math.cos(now * 4.1 + vis.Phase) * math.rad(7)
				elseif style == "LionMajestic" then
					local wave = math.sin(now * 7.6 + vis.Phase)
					offsetY = math.abs(wave) * 0.56
					pitchX = math.rad(5) + math.sin(now * 3.8 + vis.Phase) * math.rad(5)
					rollZ = wave * math.rad(4)
				elseif style == "OwlHover" then
					offsetY = 0.66 + math.sin(now * 3.8 + vis.Phase) * 0.3
					pitchX = math.rad(-6) + math.sin(now * 3.8 + vis.Phase) * math.rad(4)
					rollZ = math.sin(now * 2.3 + vis.Phase) * math.rad(6)
				elseif style == "SharkSwim" then
					offsetY = 0.62 + math.sin(now * 3.2 + vis.Phase) * 0.22
					extraYaw = math.sin(now * 5.8 + vis.Phase) * math.rad(11)
					rollZ = math.sin(now * 5.8 + vis.Phase) * math.rad(8)
					pitchX = math.rad(-4)
				else
					local wave = math.sin(now * 9 + vis.Phase)
					offsetY = math.abs(wave) * 0.65
					rollZ = wave * math.rad(7)
					pitchX = math.abs(wave) * math.rad(-4)
				end
			else
				-- Idle: gentle alive breathing & soft sway (always >= 0 so feet never dip below grass)
				vis.VisualYaw = lerpAngle(vis.VisualYaw, serverYaw, 1 - math.exp(-8 * clampedDt))
				local style = vis.AnimStyle
				if style == "Hop" then
					local hopCycle = (now * 1.4 + vis.Phase) % 1
					local miniHop = if hopCycle < 0.35 then math.sin((hopCycle / 0.35) * math.pi) * 0.42 else 0
					offsetY = miniHop + (math.sin(now * 3.2 + vis.Phase) * 0.5 + 0.5) * 0.08
				elseif style == "Trot" then
					offsetY = (math.sin(now * 3.4 + vis.Phase) * 0.5 + 0.5) * 0.14
					extraYaw = math.sin(now * 1.8 + vis.Phase) * math.rad(14)
				elseif style == "Waddle" then
					offsetY = (math.sin(now * 2.4 + vis.Phase) * 0.5 + 0.5) * 0.09
					rollZ = math.sin(now * 2.4 + vis.Phase) * math.rad(7)
					pitchX = math.sin(now * 1.6 + vis.Phase) * math.rad(4)
				elseif style == "BouncySway" then
					local sway = math.sin(now * 3.4 + vis.Phase)
					offsetY = math.abs(sway) * 0.28
					rollZ = sway * math.rad(12)
				elseif style == "Slither" then
					offsetY = (math.sin(now * 2.2 + vis.Phase) * 0.5 + 0.5) * 0.08
					rollZ = math.sin(now * 2.8 + vis.Phase) * math.rad(9)
					extraYaw = math.cos(now * 2.8 + vis.Phase) * math.rad(10)
				elseif style == "Levitate" then
					offsetY = 0.48 + math.sin(now * 2.4 + vis.Phase) * 0.26
					rollZ = math.sin(now * 1.5 + vis.Phase) * math.rad(3)
				elseif style == "LizardScuttle" then
					local wave = math.sin(now * 9.0 + vis.Phase)
					offsetY = math.abs(wave) * 0.1
					extraYaw = math.sin(now * 4.5 + vis.Phase) * math.rad(8)
				elseif style == "CrabHop" then
					local hopCycle = (now * 1.65 + vis.Phase) % 1
					local sideHop = if hopCycle < 0.36 then math.sin((hopCycle / 0.36) * math.pi) * 0.36 else 0
					offsetY = sideHop + (math.sin(now * 3.2 + vis.Phase) * 0.5 + 0.5) * 0.06
					rollZ = math.sin(now * 5.2 + vis.Phase) * math.rad(9)
				elseif style == "GolemHeavy" then
					offsetY = (math.sin(now * 2.0 + vis.Phase) * 0.5 + 0.5) * 0.1
					rollZ = math.sin(now * 2.2 + vis.Phase) * math.rad(4)
				elseif style == "HoundBounce" then
					local hopCycle = (now * 1.9 + vis.Phase) % 1
					local bounce = if hopCycle < 0.4 then math.sin((hopCycle / 0.4) * math.pi) * 0.52 else 0
					offsetY = bounce + (math.sin(now * 4.2 + vis.Phase) * 0.5 + 0.5) * 0.08
					pitchX = if hopCycle < 0.4 then math.rad(-7) else 0
				elseif style == "PhoenixFly" then
					offsetY = 0.65 + math.sin(now * 3.4 + vis.Phase) * 0.3
					rollZ = math.sin(now * 2.0 + vis.Phase) * math.rad(5)
				elseif style == "BeetleCharge" then
					offsetY = (math.sin(now * 2.6 + vis.Phase) * 0.5 + 0.5) * 0.09
					pitchX = math.sin(now * 2.8 + vis.Phase) * math.rad(6)
				elseif style == "TigerProwl" then
					offsetY = (math.sin(now * 3.0 + vis.Phase) * 0.5 + 0.5) * 0.14
					pitchX = math.sin(now * 2.0 + vis.Phase) * math.rad(7)
				elseif style == "DragonSoar" then
					offsetY = 0.85 + math.sin(now * 2.1 + vis.Phase) * 0.38
					pitchX = math.sin(now * 2.1 + vis.Phase) * math.rad(4)
					rollZ = math.sin(now * 1.4 + vis.Phase) * math.rad(4)
				elseif style == "SlimeBounce" then
					local hopCycle = (now * 1.55 + vis.Phase) % 1
					local bounce = if hopCycle < 0.45 then math.sin((hopCycle / 0.45) * math.pi) * 0.62 else 0
					offsetY = bounce + (math.sin(now * 4.4 + vis.Phase) * 0.5 + 0.5) * 0.08
					pitchX = if hopCycle < 0.45 then math.rad(-8) else math.rad(4)
					rollZ = math.sin(now * 3.0 + vis.Phase) * math.rad(6)
				elseif style == "LionMajestic" then
					offsetY = (math.sin(now * 2.4 + vis.Phase) * 0.5 + 0.5) * 0.14
					pitchX = math.rad(4) + math.sin(now * 1.8 + vis.Phase) * math.rad(6)
					rollZ = math.sin(now * 1.5 + vis.Phase) * math.rad(3)
				elseif style == "OwlHover" then
					offsetY = 0.58 + math.sin(now * 3.0 + vis.Phase) * 0.26
					rollZ = math.sin(now * 1.9 + vis.Phase) * math.rad(5)
				elseif style == "SharkSwim" then
					offsetY = 0.56 + math.sin(now * 2.4 + vis.Phase) * 0.2
					extraYaw = math.sin(now * 3.8 + vis.Phase) * math.rad(9)
					rollZ = math.sin(now * 3.8 + vis.Phase) * math.rad(6)
				else
					offsetY = (math.sin(now * 2.6 + vis.Phase) * 0.5 + 0.5) * 0.12
					rollZ = math.sin(now * 1.9 + vis.Phase) * math.rad(2.5)
				end
			end

			local finalCFrame = CFrame.new(vis.VisualPos.X, vis.VisualPos.Y + offsetY, vis.VisualPos.Z)
				* CFrame.Angles(0, vis.VisualYaw + extraYaw, 0)
				* CFrame.Angles(pitchX, 0, rollZ)
			model:PivotTo(finalCFrame)

			-- Species-specific 60 FPS secondary part animations (Zone 2 & Zone 3)
			if #vis.BunnyEars > 0 then
				for _, ear in vis.BunnyEars do
					if ear.Model.Parent then
						local twitch = math.sin(now * 7.5 + vis.Phase + ear.Index * 1.3) * math.rad(7)
						local burst = if math.sin(now * 2.1 + vis.Phase) > 0.82 then math.sin(now * 24) * math.rad(9) else 0
						ear.Model:PivotTo(finalCFrame * ear.BaseLocalCf * CFrame.Angles(twitch * 0.5, 0, ear.Side * (twitch + burst)))
					end
				end
			end

			if vis.FoxTail and vis.FoxTail.Model.Parent then
				local wagFreq = if state == "Walk" then 11.0 elseif state == "Celebrate" then 14.0 else 5.2
				local wagYaw = math.sin(now * wagFreq + vis.Phase) * math.rad(22)
				local wagPitch = math.cos(now * wagFreq * 0.5 + vis.Phase) * math.rad(6)
				vis.FoxTail.Model:PivotTo(finalCFrame * vis.FoxTail.BaseLocalCf * CFrame.Angles(wagPitch, wagYaw, 0))
			end

			if #vis.Flippers > 0 then
				local flapFreq = if state == "Walk" then 8.0 elseif state == "Celebrate" then 13.0 else 3.2
				for _, fl in vis.Flippers do
					if fl.Model.Parent then
						local flap = math.sin(now * flapFreq + vis.Phase) * math.rad(18)
						fl.Model:PivotTo(finalCFrame * fl.BaseLocalCf * CFrame.Angles(0, 0, fl.Side * flap))
					end
				end
			end

			if vis.WyrmTongue and vis.WyrmTongue.Model.Parent then
				local cycle = (now * 0.55 + vis.Phase) % 1
				local flickZ = 0
				if cycle < 0.18 then
					flickZ = -math.sin((cycle / 0.18) * math.pi) * 0.42
				end
				vis.WyrmTongue.Model:PivotTo(finalCFrame * vis.WyrmTongue.BaseLocalCf * CFrame.new(0, 0, flickZ))
			end

			if #vis.Claws > 0 then
				local snapFreq = if state == "Walk" then 7.5 elseif state == "Celebrate" then 11.0 else 3.6
				for _, cl in vis.Claws do
					if cl.Model.Parent then
						local snap = math.sin(now * snapFreq + vis.Phase) * math.rad(16)
						cl.Model:PivotTo(finalCFrame * cl.BaseLocalCf * CFrame.Angles(snap * 0.4, cl.Side * snap, 0))
					end
				end
			end

			if #vis.SpiderLegs > 0 then
				local legFreq = if state == "Walk" then 15.0 elseif state == "Celebrate" then 18.0 else 4.2
				local legAmp = if state == "Walk" then math.rad(18) elseif state == "Celebrate" then math.rad(22) else math.rad(5)
				for _, leg in vis.SpiderLegs do
					if leg.Model.Parent then
						local altPhase = (leg.Index % 2) * math.pi + (if leg.Side > 0 then math.pi else 0)
						local lift = math.sin(now * legFreq + vis.Phase + altPhase)
						local zLift = math.max(0, lift) * legAmp
						local ySwing = math.cos(now * legFreq + vis.Phase + altPhase) * (legAmp * 0.55)
						leg.Model:PivotTo(finalCFrame * leg.BaseLocalCf * CFrame.Angles(0, leg.Side * ySwing, leg.Side * zLift))
					end
				end
			end

			if vis.SpiderAbdomen and vis.SpiderAbdomen.Model.Parent then
				local pulse = math.sin(now * 4.5 + vis.Phase) * 0.06
				vis.SpiderAbdomen.Model:PivotTo(finalCFrame * vis.SpiderAbdomen.BaseLocalCf * CFrame.new(0, pulse, 0) * CFrame.Angles(pulse * 1.4, 0, 0))
			end

			-- Zone 4 (Volcano) secondary part animations: wings, golem arms, beetle horn, lizard/dragon tail & pulsing magma glow
			if #vis.Wings > 0 then
				local isDragon = vis.AnimStyle == "DragonSoar"
				local flapFreq = if isDragon
					then (if state == "Walk" then 3.2 elseif state == "Celebrate" then 5.2 else 2.2)
					else (if state == "Walk" then 7.2 elseif state == "Celebrate" then 10.5 else 4.8)
				local flapAmp = if isDragon then math.rad(28) else math.rad(32)
				for _, wing in vis.Wings do
					if wing.Model.Parent then
						local flap = math.sin(now * flapFreq + vis.Phase) * flapAmp
						wing.Model:PivotTo(finalCFrame * wing.BaseLocalCf * CFrame.Angles(0, 0, wing.Side * flap))
					end
				end
			end

			if #vis.GolemArms > 0 then
				local swingFreq = if state == "Walk" then 5.6 elseif state == "Celebrate" then 9.5 else 2.4
				local swingAmp = if state == "Walk" then math.rad(26) elseif state == "Celebrate" then math.rad(42) else math.rad(14)
				for _, arm in vis.GolemArms do
					if arm.Model.Parent then
						local swing = math.sin(now * swingFreq + vis.Phase) * swingAmp * arm.Side
						arm.Model:PivotTo(finalCFrame * arm.BaseLocalCf * CFrame.Angles(swing, 0, 0))
					end
				end
			end

			if vis.BeetleHorn and vis.BeetleHorn.Model.Parent then
				local hornFreq = if state == "Walk" then 6.2 elseif state == "Celebrate" then 10.0 else 3.2
				local hornPitch = math.sin(now * hornFreq + vis.Phase) * math.rad(18)
				vis.BeetleHorn.Model:PivotTo(finalCFrame * vis.BeetleHorn.BaseLocalCf * CFrame.Angles(hornPitch, 0, 0))
			end

			if vis.VolcanoTail and vis.VolcanoTail.Model.Parent then
				local isDragon = vis.AnimStyle == "DragonSoar"
				local isShark = vis.AnimStyle == "SharkSwim"
				local tailFreq = if isDragon
					then 2.8
					elseif isShark then (if state == "Walk" then 6.4 else 4.2)
					else (if state == "Walk" then 13.5 else 7.2)
				local tailAmp = if isDragon then math.rad(16) elseif isShark then math.rad(24) else math.rad(28)
				local tailYaw = math.sin(now * tailFreq + vis.Phase) * tailAmp
				vis.VolcanoTail.Model:PivotTo(finalCFrame * vis.VolcanoTail.BaseLocalCf * CFrame.Angles(0, tailYaw, 0))
			end

			if #vis.MagmaPulseParts > 0 then
				local pulseAlpha = math.sin(now * 3.6 + vis.Phase) * 0.5 + 0.5
				for _, entry in vis.MagmaPulseParts do
					if entry.Part.Parent then
						entry.Part.Color = entry.BaseColor:Lerp(Color3.fromRGB(255, 232, 168), pulseAlpha * 0.45)
					end
				end
			end
			if vis.SolarHalo and vis.SolarHalo.Parent then
				local haloSpin = (now + vis.Phase) * vis.SolarHaloSpeed
				vis.SolarHalo:PivotTo(finalCFrame * CFrame.new(vis.SolarHaloLocalPos) * CFrame.Angles(0, 0, haloSpin))
			end

			if vis.ScorpionTail and vis.ScorpionTail.Parent then
				local tailFreq = if state == "Walk" then 7.5 elseif state == "Celebrate" then 11.0 else 3.2
				local tailYaw = math.sin(now * tailFreq + vis.Phase) * math.rad(14)
				local tailPitch = math.sin(now * (tailFreq * 0.75) + vis.Phase) * math.rad(8)
				local tailRoll = math.cos(now * tailFreq + vis.Phase) * math.rad(7)
				vis.ScorpionTail:PivotTo(
					finalCFrame
						* CFrame.new(vis.ScorpionTailLocalPos)
						* CFrame.Angles(tailPitch, tailYaw, tailRoll)
				)
			end

			if #vis.PlanetRings > 0 then
				for _, rAnim in vis.PlanetRings do
					if rAnim.Model.Parent then
						rAnim.Model:PivotTo(
							finalCFrame
								* CFrame.new(rAnim.BaseLocalPos)
								* rAnim.TiltCf
								* CFrame.Angles(0, (now + vis.Phase) * rAnim.Speed, 0)
						)
					end
				end
			end

			if #vis.CosmicMoons > 0 then
				for _, mAnim in vis.CosmicMoons do
					if mAnim.Part.Parent then
						local ang = mAnim.BaseAngle + (now + vis.Phase) * mAnim.Speed
						local yOff = mAnim.BaseHeight + math.sin(now * 2.8 + mAnim.BaseAngle + vis.Phase) * mAnim.BobAmp
						local localPos = Vector3.new(math.cos(ang) * mAnim.Radius, yOff, math.sin(ang) * mAnim.Radius)
						mAnim.Part.CFrame = finalCFrame
							* CFrame.new(localPos)
							* CFrame.Angles(now * 1.6 + mAnim.BaseAngle, ang, now * 1.2)
					end
				end
			end

			-- Staggered floating "+$X" above the owner's active Goobers every 2.5-3.5s
			if vis.OwnerUserId == localPlayer.UserId and vis.CashPerSec > 0 and now >= vis.NextCashPopTime then
				vis.NextCashPopTime = now + rng:NextNumber(CASH_POP_MIN_INTERVAL, CASH_POP_MAX_INTERVAL)
				if distToCam <= CASH_POP_CULL_DIST then
					local popPos = Vector3.new(
						vis.VisualPos.X + rng:NextNumber(-0.3, 0.3),
						vis.VisualPos.Y + vis.TopOffset + 0.95,
						vis.VisualPos.Z + rng:NextNumber(-0.3, 0.3)
					)
					spawnFloating3DText(
						popPos,
						"+$" .. GooberConfig.FormatNumber(vis.CashPerSec),
						Color3.fromRGB(92, 255, 112),
						24,
						2.1,
						CASH_POP_DURATION
					)
				end
			end
		end
	end)
end

return BaseGoobersVisuals
