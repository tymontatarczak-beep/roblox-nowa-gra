--!strict
-- Client-side Interactive Candy Tutorial:
-- 1) Top-center candy objective bar with live progress ("Step 1: Train 10 Strength (3/10)").
-- 2) Animated glowing Beam + moving 3D Neon chevrons from player's feet to the active target.
-- 3) 5-Strength Purple Boost prompt: dark dim backdrop, pulsing "Click here!" arrow, guaranteed clickable
--    purple boost button (Modal=true, zero soft-lock).
-- 4) Personal client-only Tutorial Meteor in Step 2 (invisible & unstealable by other players) with
--    healthbar, ProximityPrompt, pickaxe swing, hit shake/flash/sparks, and break explosion.
-- 5) Step 3 base/orb guidance + "Tutorial Complete! 🎉" candy celebration banner with UI & 3D confetti.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CoreVisuals = require(Shared:WaitForChild("CoreVisuals"))
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local TutorialConfig = require(Shared:WaitForChild("TutorialConfig"))

local RigPoseController = require(script.Parent.RigPoseController)
local UISounds = require(script.Parent.UISounds)

local Tutorial = {}

local localPlayer = Players.LocalPlayer
local rng = Random.new()

local CHEVRON_COUNT = 10
local CHEVRON_SPACING = 6.5
local CHEVRON_SPEED = 14.0

local CONFETTI_COLORS = {
	Color3.fromRGB(255, 88, 198),
	Color3.fromRGB(255, 224, 68),
	Color3.fromRGB(68, 240, 255),
	Color3.fromRGB(92, 255, 134),
	Color3.fromRGB(196, 102, 255),
	Color3.fromRGB(255, 138, 62),
}

local function addStroke(parent: Instance, thickness: number, color: Color3?, borderMode: boolean?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.fromRGB(14, 16, 26)
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	if borderMode then
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	stroke.Parent = parent
	return stroke
end

local function addCorner(parent: Instance, radius: UDim): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
	return c
end

local function getOrCreateFxFolder(): Folder
	local existing = workspace:FindFirstChild("ClientTutorialFX")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "ClientTutorialFX"
	folder.Parent = workspace
	return folder
end

local function findOwnedStation(): Model?
	local folder = workspace:FindFirstChild("TrainingStations")
	if not folder then
		return nil
	end
	for _, child in folder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == localPlayer.UserId then
			return child
		end
	end
	return nil
end

local function findOwnedPlot(): (Model?, BasePart?)
	local plotsFolder = workspace:FindFirstChild("PlotSpawns")
	if not plotsFolder then
		return nil, nil
	end
	local idx = localPlayer:GetAttribute("AssignedPlotIndex")
	if type(idx) == "number" then
		local plot = plotsFolder:FindFirstChild("Plot_" .. tostring(idx))
		if plot and plot:IsA("Model") then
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

local function findActivePlotOrb(plot: Model?): (Model?, BasePart?, string?)
	if not plot then
		return nil, nil, nil
	end
	local orbsFolder = plot:FindFirstChild("IncubatingOrbs")
	if not orbsFolder then
		return nil, nil, nil
	end
	for _, orb in orbsFolder:GetChildren() do
		if orb:IsA("Model") and orb:GetAttribute("OwnerUserId") == localPlayer.UserId then
			local anchor = orb.PrimaryPart or orb:FindFirstChild("OrbAnchor")
			if anchor and anchor:IsA("BasePart") then
				local state = orb:GetAttribute("State")
				return orb, anchor, if type(state) == "string" then state else "Incubating"
			end
		end
	end
	return nil, nil, nil
end

-- ============================================================================
-- GROUND PATH RIG (Glowing Beam + Moving 3D Neon Chevrons + Pulsing Ring)
-- ============================================================================

type PathRig = {
	Folder: Folder,
	StartPart: Part,
	EndPart: Part,
	StartAtt: Attachment,
	EndAtt: Attachment,
	Beam: Beam,
	Chevrons: { { Left: Part, Right: Part } },
	TargetRing: Part,
	Visible: boolean,
}

local function createPathRig(parentFolder: Folder): PathRig
	local rigFolder = Instance.new("Folder")
	rigFolder.Name = "TutorialPath"
	rigFolder.Parent = parentFolder

	local function makeAnchor(name: string): (Part, Attachment)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = Vector3.new(0.2, 0.2, 0.2)
		p.Transparency = 1
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = rigFolder

		local att = Instance.new("Attachment")
		att.Parent = p
		return p, att
	end

	local startPart, startAtt = makeAnchor("FeetAnchor")
	local endPart, endAtt = makeAnchor("TargetAnchor")

	local beam = Instance.new("Beam")
	beam.Name = "TutorialGuideBeam"
	beam.Attachment0 = startAtt
	beam.Attachment1 = endAtt
	beam.FaceCamera = true
	beam.Width0 = 1.45
	beam.Width1 = 1.45
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = 3.8
	beam.TextureSpeed = 3.4
	beam.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 68)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(92, 245, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(110, 255, 138)),
	})
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.15, 0.08),
		NumberSequenceKeypoint.new(0.85, 0.08),
		NumberSequenceKeypoint.new(1, 0.35),
	})
	beam.Enabled = false
	beam.Parent = rigFolder

	-- Moving 3D glowing chevron arrows gliding from feet to target
	local chevrons: { { Left: Part, Right: Part } } = {}
	for i = 1, CHEVRON_COUNT do
		local function makeWing(side: string): Part
			local wing = Instance.new("Part")
			wing.Name = "Chevron_" .. tostring(i) .. "_" .. side
			wing.Shape = Enum.PartType.Block
			wing.Size = Vector3.new(0.32, 0.14, 1.35)
			wing.Material = Enum.Material.Neon
			wing.Color = Color3.fromRGB(255, 228, 72)
			wing.Transparency = 1
			wing.Anchored = true
			wing.CanCollide = false
			wing.CanQuery = false
			wing.CanTouch = false
			wing.CastShadow = false
			wing.Parent = rigFolder
			return wing
		end
		table.insert(chevrons, {
			Left = makeWing("L"),
			Right = makeWing("R"),
		})
	end

	-- Pulsing neon ring around the target on the ground
	local ring = Instance.new("Part")
	ring.Name = "TargetRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.18, 6.2, 6.2)
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(92, 245, 255)
	ring.Transparency = 1
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Parent = rigFolder

	return {
		Folder = rigFolder,
		StartPart = startPart,
		EndPart = endPart,
		StartAtt = startAtt,
		EndAtt = endAtt,
		Beam = beam,
		Chevrons = chevrons,
		TargetRing = ring,
		Visible = false,
	}
end

local function hidePathRig(rig: PathRig)
	if not rig.Visible then
		return
	end
	rig.Visible = false
	rig.Beam.Enabled = false
	rig.TargetRing.Transparency = 1
	for _, ch in rig.Chevrons do
		ch.Left.Transparency = 1
		ch.Right.Transparency = 1
	end
end

local function updatePathRig(rig: PathRig, startPos: Vector3, targetPos: Vector3, now: number, targetAttachment: Attachment?)
	local flatDelta = Vector3.new(targetPos.X - startPos.X, 0, targetPos.Z - startPos.Z)
	local dist = flatDelta.Magnitude
	if dist < 2.8 then
		hidePathRig(rig)
		return
	end

	rig.Visible = true
	local dir = flatDelta.Unit
	local groundY = math.max(0.25, math.min(startPos.Y, targetPos.Y))

	local p0 = Vector3.new(startPos.X, startPos.Y, startPos.Z)
	local p1 = Vector3.new(targetPos.X, targetPos.Y, targetPos.Z)
	rig.StartPart.CFrame = CFrame.new(p0)
	if targetAttachment and targetAttachment.Parent then
		if rig.Beam.Attachment1 ~= targetAttachment then
			rig.Beam.Attachment1 = targetAttachment
		end
	else
		rig.EndPart.CFrame = CFrame.new(p1)
		if rig.Beam.Attachment1 ~= rig.EndAtt then
			rig.Beam.Attachment1 = rig.EndAtt
		end
	end
	rig.Beam.Enabled = true

	-- Pulsing ring on target ground
	local pulse = 0.5 + 0.5 * math.sin(now * 5.0)
	local ringDiam = 5.4 + pulse * 1.4
	rig.TargetRing.Size = Vector3.new(0.16, ringDiam, ringDiam)
	rig.TargetRing.CFrame = CFrame.new(targetPos.X, math.max(0.22, targetPos.Y - 0.1), targetPos.Z)
		* CFrame.Angles(0, 0, math.pi * 0.5)
	rig.TargetRing.Transparency = 0.25 + (1 - pulse) * 0.35

	-- Animated chevrons gliding along the path
	local baseLook = CFrame.lookAt(Vector3.zero, dir)
	local scroll = (now * CHEVRON_SPEED) % CHEVRON_SPACING
	local wingAngle = math.rad(38)
	local wingOffset = 0.44

	for i, ch in rig.Chevrons do
		local d = scroll + (i - 1) * CHEVRON_SPACING
		if d > 1.5 and d < dist - 1.5 then
			local alpha = d / dist
			local y = startPos.Y + (targetPos.Y - startPos.Y) * alpha + 0.12
			local pos = Vector3.new(startPos.X + dir.X * d, math.max(groundY, y), startPos.Z + dir.Z * d)
			local centerCf = CFrame.new(pos) * baseLook

			ch.Left.CFrame = centerCf * CFrame.new(-wingOffset, 0, 0.35) * CFrame.Angles(0, wingAngle, 0)
			ch.Right.CFrame = centerCf * CFrame.new(wingOffset, 0, 0.35) * CFrame.Angles(0, -wingAngle, 0)

			local edgeFade = math.clamp(math.min(d - 1.5, (dist - 1.5) - d) / 3.0, 0, 1)
			local trans = 1 - (0.9 * edgeFade)
			ch.Left.Transparency = trans
			ch.Right.Transparency = trans
		else
			ch.Left.Transparency = 1
			ch.Right.Transparency = 1
		end
	end
end

-- ============================================================================
-- PERSONAL CLIENT-ONLY TUTORIAL METEOR (Visible ONLY to this player!)
-- ============================================================================

type TutorialMeteorRig = {
	Model: Model,
	Body: Part,
	BeamTargetAtt: Attachment,
	Prompt: ProximityPrompt,
	FillBar: Frame,
	HitsLabel: TextLabel,
	BasePivot: CFrame,
	Pos: Vector3,
	MaxHits: number,
	HitsLeft: number,
	IsMining: boolean,
	RangeCircleModel: Model,
	DropUntil: number,
	ShakeUntil: number,
	ShakeDir: Vector3,
}

local function buildPersonalMeteor(
	parentFolder: Folder,
	pos: Vector3,
	zone: number,
	meteorId: number,
	maxHits: number,
	onPromptTriggered: () -> ()
): TutorialMeteorRig
	local model = Instance.new("Model")
	model.Name = "PersonalTutorialMeteor"

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(4.8, 4.8, 4.8)
	body.CFrame = CFrame.new(pos.X, pos.Y + 2.2, pos.Z)
	body.Color = Color3.fromRGB(132, 138, 156)
	body.Material = Enum.Material.SmoothPlastic
	body.Transparency = 1
	body.Anchored = true
	body.CanCollide = true
	body.Parent = model

	model.PrimaryPart = body

	local beamTargetAtt = Instance.new("Attachment")
	beamTargetAtt.Name = "TutorialBeamTarget"
	beamTargetAtt.Position = Vector3.new(0, -1.6, 0)
	beamTargetAtt.Parent = body

	-- Glowing candy Core inside the shell (reusing shared CoreVisuals.BuildCore!)
	local core = CoreVisuals.BuildCore(zone, meteorId, 1.0, true)
	if core then
		core.Name = "InnerCore"
		core:PivotTo(body.CFrame)
		for _, d in core:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
			end
		end
		core.Parent = model
	end

	-- Chunky candy rock shell wrapping the core with golden-green tutorial glow
	local shellOffsets = {
		{ offset = Vector3.new(1.35, 0.35, 0.2), size = Vector3.new(2.2, 2.3, 2.4), rot = Vector3.new(0.2, 0.4, -0.2), color = Color3.fromRGB(132, 142, 162) },
		{ offset = Vector3.new(-1.35, 0.25, -0.15), size = Vector3.new(2.3, 2.2, 2.3), rot = Vector3.new(-0.15, -0.3, 0.25), color = Color3.fromRGB(118, 128, 148) },
		{ offset = Vector3.new(0.15, 0.4, 1.35), size = Vector3.new(2.3, 2.2, 2.1), rot = Vector3.new(0.25, 0.1, 0.15), color = Color3.fromRGB(142, 152, 172) },
		{ offset = Vector3.new(-0.2, 0.3, -1.35), size = Vector3.new(2.2, 2.1, 2.2), rot = Vector3.new(-0.2, 0.2, -0.15), color = Color3.fromRGB(124, 134, 154) },
		{ offset = Vector3.new(0, 1.5, 0), size = Vector3.new(2.7, 1.8, 2.7), rot = Vector3.new(0.1, 0.5, 0.1), color = Color3.fromRGB(102, 224, 96) },
		{ offset = Vector3.new(0, -1.0, 0), size = Vector3.new(3.4, 1.6, 3.4), rot = Vector3.new(0, 0.2, 0), color = Color3.fromRGB(108, 118, 138) },
	}
	for i, s in shellOffsets do
		local chunk = Instance.new("Part")
		chunk.Name = "ShellChunk_" .. tostring(i)
		chunk.Shape = Enum.PartType.Ball
		chunk.Size = s.size
		chunk.Color = s.color
		chunk.Material = Enum.Material.SmoothPlastic
		chunk.Anchored = true
		chunk.CanCollide = false
		chunk.CFrame = body.CFrame * CFrame.new(s.offset) * CFrame.Angles(s.rot.X, s.rot.Y, s.rot.Z)
		chunk.Parent = model
	end

	-- Glowing golden candy crystal spikes sticking out so it's unmistakable
	local spikeAngles = { 0, 2.1, 4.2 }
	for i, ang in spikeAngles do
		local spike = Instance.new("Part")
		spike.Name = "TutorialCrystal_" .. tostring(i)
		spike.Shape = Enum.PartType.Block
		spike.Size = Vector3.new(0.65, 1.55, 0.65)
		spike.Color = Color3.fromRGB(255, 224, 68)
		spike.Material = Enum.Material.Neon
		spike.Anchored = true
		spike.CanCollide = false
		spike.CFrame = body.CFrame
			* CFrame.Angles(0, ang, 0)
			* CFrame.new(0, 1.65, 1.15)
			* CFrame.Angles(math.rad(34), 0, math.rad(12))
		spike.Parent = model
	end

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 228, 88)
	light.Range = 16
	light.Brightness = 2.4
	light.Parent = body

	local aura = Instance.new("ParticleEmitter")
	aura.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 128)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(92, 255, 138)),
	})
	aura.LightEmission = 1
	aura.Rate = 12
	aura.Lifetime = NumberRange.new(0.9, 1.5)
	aura.Speed = NumberRange.new(0.8, 2.2)
	aura.SpreadAngle = Vector2.new(180, 180)
	aura.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 0),
	})
	aura.Parent = body

	-- Billboard with "☄️ TUTORIAL METEOR" + candy 5/5 Hits Bar
	local bb = Instance.new("BillboardGui")
	bb.Name = "TutorialMeteorGui"
	bb.Adornee = body
	bb.Size = UDim2.fromOffset(220, 62)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 4.0, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 260
	bb.Parent = body

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 0)
	title.Size = UDim2.new(1, 0, 0, 26)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.Text = "☄️ TUTORIAL METEOR"
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 232, 88)
	title.Parent = bb
	addStroke(title, 3, Color3.fromRGB(12, 14, 22))

	local barBg = Instance.new("Frame")
	barBg.Name = "BarBg"
	barBg.AnchorPoint = Vector2.new(0.5, 1)
	barBg.Position = UDim2.new(0.5, 0, 1, -4)
	barBg.Size = UDim2.fromOffset(156, 22)
	barBg.BackgroundColor3 = Color3.fromRGB(24, 28, 42)
	barBg.BorderSizePixel = 0
	barBg.Parent = bb
	addCorner(barBg, UDim.new(1, 0))
	addStroke(barBg, 2.5, Color3.fromRGB(10, 12, 20), true)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(82, 255, 124)
	fill.BorderSizePixel = 0
	fill.ZIndex = 1
	fill.Parent = barBg
	addCorner(fill, UDim.new(1, 0))

	local hitsLabel = Instance.new("TextLabel")
	hitsLabel.Name = "HitsLabel"
	hitsLabel.Size = UDim2.fromScale(1, 1)
	hitsLabel.BackgroundTransparency = 1
	hitsLabel.Font = Enum.Font.FredokaOne
	hitsLabel.Text = string.format("%d/%d", maxHits, maxHits)
	hitsLabel.TextSize = 16
	hitsLabel.TextColor3 = Color3.new(1, 1, 1)
	hitsLabel.ZIndex = 2
	hitsLabel.Parent = barBg
	addStroke(hitsLabel, 2.5, Color3.fromRGB(10, 12, 20))

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TutorialMinePrompt"
	prompt.ActionText = "Mine"
	prompt.ObjectText = "Tutorial Meteor"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.ClickablePrompt = true
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	prompt.Triggered:Connect(onPromptTriggered)

	-- Red mining range circle on the ground (shown while mining the tutorial meteor)
	local rangeRadius = MeteorConfig.StopMineRange + 3
	local rangeCircleModel = Instance.new("Model")
	rangeCircleModel.Name = "TutorialMineRangeCircle"
	local segCount = 36
	local segLen = (2 * math.pi * rangeRadius / segCount) * 1.06
	for i = 0, segCount - 1 do
		local ang = (i / segCount) * math.pi * 2
		local seg = Instance.new("Part")
		seg.Name = "RingSeg_" .. tostring(i + 1)
		seg.Shape = Enum.PartType.Block
		seg.Material = Enum.Material.Neon
		seg.Color = Color3.fromRGB(255, 38, 52)
		seg.Transparency = 1
		seg.Size = Vector3.new(0.48, 0.18, segLen)
		seg.CFrame = CFrame.new(pos.X + math.cos(ang) * rangeRadius, pos.Y + 0.14, pos.Z + math.sin(ang) * rangeRadius) * CFrame.Angles(0, -ang, 0)
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.CastShadow = false
		seg.Parent = rangeCircleModel
	end
	rangeCircleModel.Parent = model

	model.Parent = parentFolder

	-- Pop-in landing bounce
	local finalCf = body.CFrame
	model:PivotTo(finalCf * CFrame.new(0, 16, 0))
	local startTime = os.clock()
	local dropConn: RBXScriptConnection? = nil
	dropConn = RunService.RenderStepped:Connect(function()
		if not model.Parent then
			if dropConn then
				dropConn:Disconnect()
				dropConn = nil
			end
			return
		end
		local alpha = math.clamp((os.clock() - startTime) / 0.42, 0, 1)
		local eased = TweenService:GetValue(alpha, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out)
		model:PivotTo(finalCf * CFrame.new(0, (1 - eased) * 16, 0))
		if alpha >= 1 and dropConn then
			dropConn:Disconnect()
			dropConn = nil
		end
	end)

	return {
		Model = model,
		Body = body,
		BeamTargetAtt = beamTargetAtt,
		Prompt = prompt,
		FillBar = fill,
		HitsLabel = hitsLabel,
		BasePivot = finalCf,
		Pos = pos,
		MaxHits = maxHits,
		HitsLeft = maxHits,
		IsMining = false,
		RangeCircleModel = rangeCircleModel,
		DropUntil = startTime + 0.44,
		ShakeUntil = 0,
		ShakeDir = Vector3.new(1, 0, 0),
	}
end

local function emitMeteorHitFX(rig: TutorialMeteorRig)
	if not rig.Model.Parent then
		return
	end
	rig.ShakeUntil = os.clock() + 0.22
	local ang = rng:NextNumber(0, math.pi * 2)
	rig.ShakeDir = Vector3.new(math.cos(ang), 0, math.sin(ang))

	local hl = Instance.new("Highlight")
	hl.FillColor = Color3.new(1, 1, 1)
	hl.FillTransparency = 0.2
	hl.OutlineTransparency = 1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = rig.Model
	local tw = TweenService:Create(hl, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FillTransparency = 1,
	})
	tw:Play()
	tw.Completed:Once(function()
		if hl.Parent then
			hl:Destroy()
		end
	end)

	local sparks = rig.Body:FindFirstChild("TutorialHitSparks") :: ParticleEmitter?
	if not sparks then
		sparks = Instance.new("ParticleEmitter")
		sparks.Name = "TutorialHitSparks"
		sparks.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 224, 68)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(92, 255, 134)),
		})
		sparks.LightEmission = 1
		sparks.Rate = 0
		sparks.Lifetime = NumberRange.new(0.22, 0.45)
		sparks.Speed = NumberRange.new(12, 24)
		sparks.SpreadAngle = Vector2.new(160, 160)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.38),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Parent = rig.Body
	end
	sparks:Emit(18)
end

local function playMeteorBreakExplosion(parentFolder: Folder, pos: Vector3)
	local burst = Instance.new("Part")
	burst.Name = "TutorialBreakBurst"
	burst.Shape = Enum.PartType.Ball
	burst.Material = Enum.Material.Neon
	burst.Color = Color3.fromRGB(255, 234, 96)
	burst.Size = Vector3.new(2, 2, 2)
	burst.CFrame = CFrame.new(pos + Vector3.new(0, 2.2, 0))
	burst.Anchored = true
	burst.CanCollide = false
	burst.CanQuery = false
	burst.CanTouch = false
	burst.CastShadow = false
	burst.Parent = parentFolder

	TweenService:Create(burst, TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(12, 12, 12),
		Transparency = 1,
	}):Play()

	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 224, 68)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(92, 255, 134)),
	})
	sparks.LightEmission = 1
	sparks.Rate = 0
	sparks.Lifetime = NumberRange.new(0.45, 0.85)
	sparks.Speed = NumberRange.new(15, 28)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, -20, 0)
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Parent = burst
	sparks:Emit(48)

	task.delay(1.0, function()
		if burst.Parent then
			burst:Destroy()
		end
	end)
end

-- ============================================================================
-- MAIN CLIENT INIT
-- ============================================================================

function Tutorial.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local remotes = ReplicatedStorage:WaitForChild("Remotes")

	local stateSyncRemote = remotes:WaitForChild("TutorialStateSync") :: RemoteEvent
	local boostClickedRemote = remotes:WaitForChild("TutorialBoostClicked") :: RemoteEvent
	local mineStartRemote = remotes:WaitForChild("TutorialMineStart") :: RemoteEvent
	local mineStopRemote = remotes:WaitForChild("TutorialMineStop") :: RemoteEvent
	local meteorHitRemote = remotes:WaitForChild("TutorialMeteorHit") :: RemoteEvent
	local completedRemote = remotes:WaitForChild("TutorialCompleted") :: RemoteEvent
	local requestStateRemote = remotes:WaitForChild("RequestTutorialState") :: RemoteEvent

	local fxFolder = getOrCreateFxFolder()
	local pathRig = createPathRig(fxFolder)

	-- =========================================================================
	-- UI 1: TOP CANDY OBJECTIVE PILL
	-- =========================================================================
	local hudGui = Instance.new("ScreenGui")
	hudGui.Name = "TutorialHudGui"
	hudGui.ResetOnSpawn = false
	hudGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	hudGui.DisplayOrder = 16
	hudGui.Parent = playerGui

	local pill = Instance.new("Frame")
	pill.Name = "ObjectivePill"
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, 12)
	pill.Size = UDim2.fromOffset(470, 56)
	pill.BackgroundColor3 = Color3.new(1, 1, 1)
	pill.BorderSizePixel = 0
	pill.Visible = false
	pill.Parent = hudGui
	addCorner(pill, UDim.new(0, 18))
	addStroke(pill, 4, Color3.fromRGB(16, 18, 32), true)

	local pillGrad = Instance.new("UIGradient")
	pillGrad.Rotation = 90
	pillGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(48, 66, 122)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 34, 68)),
	})
	pillGrad.Parent = pill

	local pillScale = Instance.new("UIScale")
	pillScale.Scale = 1
	pillScale.Parent = pill

	-- Subtle top gloss strip
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.AnchorPoint = Vector2.new(0.5, 0)
	gloss.Position = UDim2.new(0.5, 0, 0, 4)
	gloss.Size = UDim2.new(0.94, 0, 0, 12)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = 0.84
	gloss.BorderSizePixel = 0
	gloss.Parent = pill
	addCorner(gloss, UDim.new(1, 0))

	local stepBadge = Instance.new("TextLabel")
	stepBadge.Name = "StepBadge"
	stepBadge.AnchorPoint = Vector2.new(0, 0.5)
	stepBadge.Position = UDim2.new(0, 10, 0.45, 0)
	stepBadge.Size = UDim2.fromOffset(82, 28)
	stepBadge.BackgroundColor3 = Color3.fromRGB(255, 206, 56)
	stepBadge.BorderSizePixel = 0
	stepBadge.Font = Enum.Font.FredokaOne
	stepBadge.Text = "STEP 1/3"
	stepBadge.TextSize = 16
	stepBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
	stepBadge.ZIndex = 3
	stepBadge.Parent = pill
	addCorner(stepBadge, UDim.new(1, 0))
	addStroke(stepBadge, 2.5, Color3.fromRGB(16, 18, 30))

	local badgeGrad = Instance.new("UIGradient")
	badgeGrad.Rotation = 90
	badgeGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 82)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(244, 148, 28)),
	})
	badgeGrad.Parent = stepBadge

	local taskLabel = Instance.new("TextLabel")
	taskLabel.Name = "TaskText"
	taskLabel.AnchorPoint = Vector2.new(0, 0.5)
	taskLabel.Position = UDim2.new(0, 102, 0.45, 0)
	taskLabel.Size = UDim2.new(1, -114, 0, 32)
	taskLabel.BackgroundTransparency = 1
	taskLabel.Font = Enum.Font.FredokaOne
	taskLabel.Text = "Step 1: Train 10 Strength (0/10)"
	taskLabel.TextScaled = true
	taskLabel.TextXAlignment = Enum.TextXAlignment.Left
	taskLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	taskLabel.ZIndex = 3
	taskLabel.Parent = pill
	addStroke(taskLabel, 3, Color3.fromRGB(12, 14, 24))

	local taskMax = Instance.new("UITextSizeConstraint")
	taskMax.MaxTextSize = 23
	taskMax.MinTextSize = 13
	taskMax.Parent = taskLabel

	-- Bottom progress bar inside the pill
	local progBg = Instance.new("Frame")
	progBg.Name = "ProgressBg"
	progBg.AnchorPoint = Vector2.new(0.5, 1)
	progBg.Position = UDim2.new(0.5, 0, 1, -5)
	progBg.Size = UDim2.new(0.92, 0, 0, 7)
	progBg.BackgroundColor3 = Color3.fromRGB(12, 16, 30)
	progBg.BorderSizePixel = 0
	progBg.ZIndex = 3
	progBg.Parent = pill
	addCorner(progBg, UDim.new(1, 0))

	local progFill = Instance.new("Frame")
	progFill.Name = "ProgressFill"
	progFill.Size = UDim2.fromScale(0, 1)
	progFill.BackgroundColor3 = Color3.fromRGB(82, 255, 132)
	progFill.BorderSizePixel = 0
	progFill.ZIndex = 4
	progFill.Parent = progBg
	addCorner(progFill, UDim.new(1, 0))

	local progGrad = Instance.new("UIGradient")
	progGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(82, 248, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(92, 255, 134)),
	})
	progGrad.Parent = progFill

	-- =========================================================================
	-- UI 2: 5-STRENGTH PURPLE BOOST HIGHLIGHT & FREEZE OVERLAY
	-- =========================================================================
	local boostGui = Instance.new("ScreenGui")
	boostGui.Name = "TutorialBoostOverlayGui"
	boostGui.ResetOnSpawn = false
	boostGui.IgnoreGuiInset = true
	boostGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	boostGui.DisplayOrder = 45
	boostGui.Enabled = false
	boostGui.Parent = playerGui

	local dimBackdrop = Instance.new("Frame")
	dimBackdrop.Name = "DimBackdrop"
	dimBackdrop.Size = UDim2.fromScale(1, 1)
	dimBackdrop.BackgroundColor3 = Color3.fromRGB(8, 10, 22)
	dimBackdrop.BackgroundTransparency = 0.45
	dimBackdrop.BorderSizePixel = 0
	dimBackdrop.Active = false
	dimBackdrop.ZIndex = 1
	dimBackdrop.Parent = boostGui

	local spotlightPos = UDim2.fromScale(0.62, 0.48)

	local pulseRing = Instance.new("Frame")
	pulseRing.Name = "PulseHalo"
	pulseRing.AnchorPoint = Vector2.new(0.5, 0.5)
	pulseRing.Position = spotlightPos
	pulseRing.Size = UDim2.fromOffset(104, 104)
	pulseRing.BackgroundColor3 = Color3.fromRGB(224, 118, 255)
	pulseRing.BackgroundTransparency = 0.35
	pulseRing.BorderSizePixel = 0
	pulseRing.ZIndex = 5
	pulseRing.Parent = boostGui
	addCorner(pulseRing, UDim.new(1, 0))

	local boostBtn = Instance.new("TextButton")
	boostBtn.Name = "TutorialBoostButton"
	boostBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	boostBtn.Position = spotlightPos
	boostBtn.Size = UDim2.fromOffset(88, 88)
	boostBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	boostBtn.BorderSizePixel = 0
	boostBtn.AutoButtonColor = false
	boostBtn.Modal = true -- Unlocks cursor if in ShiftLock / first person (prevents soft-lock!)
	boostBtn.Font = Enum.Font.FredokaOne
	boostBtn.Text = "👆"
	boostBtn.TextSize = 44
	boostBtn.TextColor3 = Color3.new(1, 1, 1)
	boostBtn.ZIndex = 10
	boostBtn.Parent = boostGui
	addCorner(boostBtn, UDim.new(1, 0))
	addStroke(boostBtn, 5, Color3.fromRGB(255, 240, 255), true)

	local boostGrad = Instance.new("UIGradient")
	boostGrad.Rotation = 135
	boostGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(238, 118, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(132, 42, 238)),
	})
	boostGrad.Parent = boostBtn

	local boostBtnScale = Instance.new("UIScale")
	boostBtnScale.Scale = 1
	boostBtnScale.Parent = boostBtn

	-- Pulsing arrow + "Click here!" badge right above the purple button
	local pointerHolder = Instance.new("Frame")
	pointerHolder.Name = "PointerHolder"
	pointerHolder.AnchorPoint = Vector2.new(0.5, 1)
	pointerHolder.Position = UDim2.new(spotlightPos.X.Scale, 0, spotlightPos.Y.Scale, -62)
	pointerHolder.Size = UDim2.fromOffset(220, 92)
	pointerHolder.BackgroundTransparency = 1
	pointerHolder.ZIndex = 12
	pointerHolder.Parent = boostGui

	local clickHerePill = Instance.new("TextLabel")
	clickHerePill.Name = "ClickHereLabel"
	clickHerePill.AnchorPoint = Vector2.new(0.5, 0)
	clickHerePill.Position = UDim2.new(0.5, 0, 0, 0)
	clickHerePill.Size = UDim2.fromOffset(196, 44)
	clickHerePill.BackgroundColor3 = Color3.fromRGB(255, 214, 52)
	clickHerePill.BorderSizePixel = 0
	clickHerePill.Font = Enum.Font.FredokaOne
	clickHerePill.Text = "Click here!"
	clickHerePill.TextSize = 28
	clickHerePill.TextColor3 = Color3.new(1, 1, 1)
	clickHerePill.ZIndex = 13
	clickHerePill.Parent = pointerHolder
	addCorner(clickHerePill, UDim.new(1, 0))
	addStroke(clickHerePill, 3.5, Color3.fromRGB(18, 14, 28))

	local arrowLbl = Instance.new("TextLabel")
	arrowLbl.Name = "DownArrow"
	arrowLbl.AnchorPoint = Vector2.new(0.5, 1)
	arrowLbl.Position = UDim2.new(0.5, 0, 1, 0)
	arrowLbl.Size = UDim2.fromOffset(60, 44)
	arrowLbl.BackgroundTransparency = 1
	arrowLbl.Font = Enum.Font.FredokaOne
	arrowLbl.Text = "▼"
	arrowLbl.TextSize = 40
	arrowLbl.TextColor3 = Color3.fromRGB(255, 224, 68)
	arrowLbl.ZIndex = 13
	arrowLbl.Parent = pointerHolder
	addStroke(arrowLbl, 4, Color3.fromRGB(16, 14, 28))

	-- =========================================================================
	-- UI 3: "Tutorial Complete! 🎉" CELEBRATION + CONFETTI
	-- =========================================================================
	local celebrateGui = Instance.new("ScreenGui")
	celebrateGui.Name = "TutorialCelebrateGui"
	celebrateGui.ResetOnSpawn = false
	celebrateGui.IgnoreGuiInset = true
	celebrateGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	celebrateGui.DisplayOrder = 40
	celebrateGui.Parent = playerGui

	local function playCompletionCelebration()
		UISounds.PlayHatchReveal("Legendary")

		-- Candy banner
		local banner = Instance.new("Frame")
		banner.Name = "CompleteBanner"
		banner.AnchorPoint = Vector2.new(0.5, 0.5)
		banner.Position = UDim2.new(0.5, 0, 0.28, 0)
		banner.Size = UDim2.fromOffset(520, 92)
		banner.BackgroundTransparency = 1
		banner.Parent = celebrateGui

		local bannerScale = Instance.new("UIScale")
		bannerScale.Scale = 0.35
		bannerScale.Parent = banner

		local textLbl = Instance.new("TextLabel")
		textLbl.Size = UDim2.fromScale(1, 1)
		textLbl.BackgroundTransparency = 1
		textLbl.Font = Enum.Font.FredokaOne
		textLbl.Text = "Tutorial Complete! 🎉"
		textLbl.TextScaled = true
		textLbl.TextColor3 = Color3.fromRGB(255, 232, 76)
		textLbl.Parent = banner
		local textStroke = addStroke(textLbl, 6, Color3.fromRGB(14, 16, 26))

		local subLbl = Instance.new("TextLabel")
		subLbl.AnchorPoint = Vector2.new(0.5, 0)
		subLbl.Position = UDim2.new(0.5, 0, 1, 2)
		subLbl.Size = UDim2.fromOffset(440, 34)
		subLbl.BackgroundTransparency = 1
		subLbl.Font = Enum.Font.FredokaOne
		subLbl.Text = "Have fun mining & hatching Gobblers!"
		subLbl.TextScaled = true
		subLbl.TextColor3 = Color3.fromRGB(116, 255, 152)
		subLbl.Parent = banner
		local subStroke = addStroke(subLbl, 3.5, Color3.fromRGB(14, 16, 26))

		TweenService:Create(bannerScale, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1.06,
		}):Play()
		task.delay(0.32, function()
			if bannerScale.Parent then
				TweenService:Create(bannerScale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Scale = 1.0,
				}):Play()
			end
		end)

		-- 2D UI Confetti shower
		for i = 1, 40 do
			local piece = Instance.new("Frame")
			piece.Name = "Confetti_" .. tostring(i)
			piece.AnchorPoint = Vector2.new(0.5, 0.5)
			local startX = rng:NextNumber(0.12, 0.88)
			local startY = rng:NextNumber(-0.08, 0.12)
			piece.Position = UDim2.fromScale(startX, startY)
			piece.Size = UDim2.fromOffset(rng:NextInteger(10, 18), rng:NextInteger(14, 24))
			piece.BackgroundColor3 = CONFETTI_COLORS[rng:NextInteger(1, #CONFETTI_COLORS)]
			piece.BorderSizePixel = 0
			piece.Rotation = rng:NextNumber(0, 360)
			piece.Parent = celebrateGui
			addCorner(piece, UDim.new(0, 3))

			local fallTime = rng:NextNumber(1.6, 2.8)
			local endX = startX + rng:NextNumber(-0.14, 0.14)
			local endRot = piece.Rotation + rng:NextNumber(-420, 420)
			TweenService:Create(piece, TweenInfo.new(fallTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.fromScale(endX, 1.12),
				Rotation = endRot,
				BackgroundTransparency = 0.25,
			}):Play()
			task.delay(fallTime + 0.05, function()
				if piece.Parent then
					piece:Destroy()
				end
			end)
		end

		-- 3D Confetti burst around the player's character
		local character = localPlayer.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			local host = Instance.new("Part")
			host.Name = "TutorialCompleteConfetti3D"
			host.Size = Vector3.one
			host.CFrame = hrp.CFrame * CFrame.new(0, 3.5, 0)
			host.Transparency = 1
			host.Anchored = true
			host.CanCollide = false
			host.CanQuery = false
			host.CanTouch = false
			host.Parent = fxFolder

			for _, c in CONFETTI_COLORS do
				local em = Instance.new("ParticleEmitter")
				em.Enabled = false
				em.Color = ColorSequence.new(c)
				em.Lifetime = NumberRange.new(1.0, 1.8)
				em.Speed = NumberRange.new(12, 24)
				em.SpreadAngle = Vector2.new(110, 110)
				em.EmissionDirection = Enum.NormalId.Top
				em.Acceleration = Vector3.new(0, -18, 0)
				em.Drag = 2.2
				em.RotSpeed = NumberRange.new(-320, 320)
				em.Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.42),
					NumberSequenceKeypoint.new(0.8, 0.35),
					NumberSequenceKeypoint.new(1, 0),
				})
				em.Parent = host
				em:Emit(14)
			end
			task.delay(2.2, function()
				if host.Parent then
					host:Destroy()
				end
			end)
		end

		-- Fade out banner
		task.delay(3.0, function()
			local fade = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(textLbl, fade, { TextTransparency = 1 }):Play()
			TweenService:Create(textStroke, fade, { Transparency = 1 }):Play()
			TweenService:Create(subLbl, fade, { TextTransparency = 1 }):Play()
			TweenService:Create(subStroke, fade, { Transparency = 1 }):Play()
			task.delay(0.5, function()
				if banner.Parent then
					banner:Destroy()
				end
			end)
		end)
	end

	-- =========================================================================
	-- STATE & HANDLERS
	-- =========================================================================
	local currentStep = TutorialConfig.STEP_NONE
	local isCompleted = false
	local boostPromptActive = false
	local boostClickSent = false
	local meteorRig: TutorialMeteorRig? = nil
	local strengthVal: NumberValue? = nil

	local function destroyPersonalMeteor()
		if pathRig.Beam.Attachment1 ~= pathRig.EndAtt then
			pathRig.Beam.Attachment1 = pathRig.EndAtt
		end
		if meteorRig then
			if meteorRig.Model.Parent then
				meteorRig.Model:Destroy()
			end
			meteorRig = nil
		end
	end

	local function popPillAnimation()
		pillScale.Scale = 0.85
		TweenService:Create(pillScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1.0,
		}):Play()
	end

	local function refreshObjectiveBar()
		if isCompleted or currentStep == TutorialConfig.STEP_NONE then
			pill.Visible = false
			return
		end
		pill.Visible = true

		if currentStep == TutorialConfig.STEP_TRAIN then
			stepBadge.Text = "STEP 1/3"
			local curStr = if strengthVal then math.floor(strengthVal.Value) else 0
			local clampedStr = math.min(curStr, TutorialConfig.TARGET_STRENGTH)
			if boostPromptActive then
				taskLabel.Text = "👆 Click the Purple Boost button!"
			else
				taskLabel.Text = string.format(
					"Train %d Strength (%d/%d)",
					TutorialConfig.TARGET_STRENGTH,
					clampedStr,
					TutorialConfig.TARGET_STRENGTH
				)
			end
			progFill.Size = UDim2.fromScale(math.clamp(clampedStr / TutorialConfig.TARGET_STRENGTH, 0, 1), 1)
		elseif currentStep == TutorialConfig.STEP_METEOR then
			stepBadge.Text = "STEP 2/3"
			local maxHits = if meteorRig and meteorRig.MaxHits > 0 then meteorRig.MaxHits else TutorialConfig.METEOR_MAX_HITS
			local hitsDone = if meteorRig then math.clamp(maxHits - meteorRig.HitsLeft, 0, maxHits) else 0
			taskLabel.Text = string.format("Step 2: Break the Meteor! (%d/%d)", hitsDone, maxHits)
			local ratio = math.clamp(hitsDone / math.max(1, maxHits), 0, 1)
			progFill.Size = UDim2.fromScale(ratio, 1)
		elseif currentStep == TutorialConfig.STEP_HATCH then
			stepBadge.Text = "STEP 3/3"
			local plot = findOwnedPlot()
			local _, _, orbState = findActivePlotOrb(plot)
			if orbState == "Ready" then
				taskLabel.Text = "✨ Tap Hatch on your Orb!"
				progFill.Size = UDim2.fromScale(0.92, 1)
			elseif orbState == "Incubating" then
				taskLabel.Text = "⏳ Wait for your Orb to hatch!"
				progFill.Size = UDim2.fromScale(0.65, 1)
			else
				taskLabel.Text = "Go to your Base & Hatch your Orb!"
				progFill.Size = UDim2.fromScale(0.35, 1)
			end
		end
	end

	local function setBoostOverlayVisible(visible: boolean)
		boostPromptActive = visible
		boostGui.Enabled = visible
		if visible then
			boostClickSent = false
			boostBtnScale.Scale = 0.4
			TweenService:Create(boostBtnScale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1.0,
			}):Play()
		end
		refreshObjectiveBar()
	end

	local function onBoostButtonClicked()
		if not boostPromptActive or boostClickSent then
			return
		end
		boostClickSent = true
		UISounds.PlayClick()
		UISounds.PlayUpgradeCelebration()
		setBoostOverlayVisible(false)
		boostClickedRemote:FireServer()
	end

	boostBtn.Activated:Connect(onBoostButtonClicked)

	-- Sync state from server
	stateSyncRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local prevStep = currentStep
		isCompleted = payload.Completed == true
		currentStep = if type(payload.Step) == "number" then payload.Step else TutorialConfig.STEP_NONE

		if prevStep ~= currentStep then
			print(string.format("[Tutorial] Client step changed: %d -> %d (Completed=%s)", prevStep, currentStep, tostring(isCompleted)))
		end

		local wantBoostPrompt = payload.BoostPromptActive == true and currentStep == TutorialConfig.STEP_TRAIN
		if wantBoostPrompt ~= boostPromptActive then
			setBoostOverlayVisible(wantBoostPrompt)
		end

		if currentStep == TutorialConfig.STEP_METEOR and typeof(payload.MeteorPos) == "Vector3" then
			local pos = payload.MeteorPos :: Vector3
			local maxHits = if type(payload.MeteorMaxHits) == "number" and payload.MeteorMaxHits > 0
				then payload.MeteorMaxHits
				else TutorialConfig.METEOR_MAX_HITS
			local hitsLeft = if type(payload.MeteorHitsLeft) == "number" then payload.MeteorHitsLeft else maxHits
			local zone = if type(payload.MeteorZone) == "number" then payload.MeteorZone else 1
			local meteorId = if type(payload.MeteorId) == "number" then payload.MeteorId else 1

			if not meteorRig then
				meteorRig = buildPersonalMeteor(fxFolder, pos, zone, meteorId, maxHits, function()
					if meteorRig and not meteorRig.IsMining then
						meteorRig.IsMining = true
						meteorRig.Prompt.Enabled = false
						for _, seg in meteorRig.RangeCircleModel:GetChildren() do
							if seg:IsA("BasePart") then
								seg.Transparency = 0.08
							end
						end
						mineStartRemote:FireServer()
					end
				end)
				if meteorRig then
					pathRig.Beam.Attachment1 = meteorRig.BeamTargetAtt
					print(string.format(
						"[Tutorial] Client spawned PersonalTutorialMeteor at (%.1f, %.1f, %.1f) [%d/%d hits] & bound Beam Attachment1 to PrimaryPart",
						pos.X,
						pos.Y,
						pos.Z,
						hitsLeft,
						maxHits
					))
				end
			end
			if meteorRig then
				meteorRig.HitsLeft = hitsLeft
				meteorRig.MaxHits = maxHits
				meteorRig.FillBar.Size = UDim2.fromScale(math.clamp(hitsLeft / math.max(1, maxHits), 0, 1), 1)
				meteorRig.HitsLabel.Text = string.format("%d/%d", hitsLeft, maxHits)
			end
		else
			destroyPersonalMeteor()
		end

		if isCompleted or currentStep == TutorialConfig.STEP_NONE then
			hidePathRig(pathRig)
			setBoostOverlayVisible(false)
			destroyPersonalMeteor()
		end

		refreshObjectiveBar()
		if prevStep ~= currentStep and currentStep > 0 then
			popPillAnimation()
		end
	end)

	-- Personal Tutorial Meteor hit feedback
	meteorHitRemote.OnClientEvent:Connect(function(newHitsLeft: any, maxHits: any, destroyed: any)
		if not meteorRig then
			return
		end
		if type(newHitsLeft) == "number" then
			meteorRig.HitsLeft = newHitsLeft
		end
		if type(maxHits) == "number" and maxHits > 0 then
			meteorRig.MaxHits = maxHits
		end

		local ratio = math.clamp(meteorRig.HitsLeft / math.max(1, meteorRig.MaxHits), 0, 1)
		meteorRig.FillBar.Size = UDim2.fromScale(ratio, 1)
		meteorRig.HitsLabel.Text = string.format("%d/%d", meteorRig.HitsLeft, meteorRig.MaxHits)

		RigPoseController.NotifyHit(localPlayer)
		UISounds.PlayRockHit(false)

		if destroyed == true then
			local breakPos = meteorRig.Pos
			destroyPersonalMeteor()
			playMeteorBreakExplosion(fxFolder, breakPos)
			UISounds.PlayHatchPop()
		else
			emitMeteorHitFX(meteorRig)
		end

		refreshObjectiveBar()
	end)

	-- Completion celebration
	completedRemote.OnClientEvent:Connect(function()
		isCompleted = true
		currentStep = TutorialConfig.STEP_NONE
		hidePathRig(pathRig)
		setBoostOverlayVisible(false)
		destroyPersonalMeteor()
		refreshObjectiveBar()
		playCompletionCelebration()
	end)

	-- Watch local Strength stat for live Step 1 counter
	task.spawn(function()
		local ls = localPlayer:WaitForChild("leaderstats", 15)
		local str = ls and ls:WaitForChild("Strength", 15)
		if str and str:IsA("NumberValue") then
			strengthVal = str
			str.Changed:Connect(refreshObjectiveBar)
			refreshObjectiveBar()
		end
	end)

	-- Request initial tutorial state from server
	task.defer(function()
		requestStateRemote:FireServer()
	end)

	-- =========================================================================
	-- 60 FPS RENDER LOOP: Ground Beam, Chevrons, Boost Pulse & Meteor Shake
	-- =========================================================================
	local lastStep3Refresh = 0

	RunService.RenderStepped:Connect(function()
		local now = os.clock()

		-- 1) Animate 5-Strength boost spotlight pulse & bouncing arrow
		if boostPromptActive and boostGui.Enabled then
			local pulse = 0.5 + 0.5 * math.sin(now * 6.5)
			local haloSize = 98 + pulse * 30
			pulseRing.Size = UDim2.fromOffset(haloSize, haloSize)
			pulseRing.BackgroundTransparency = 0.25 + pulse * 0.45

			local bounceY = math.sin(now * 7.5) * 9
			pointerHolder.Position = UDim2.new(spotlightPos.X.Scale, 0, spotlightPos.Y.Scale, -62 + bounceY)
		end

		-- 2) Animate personal Tutorial Meteor hit shake & range re-enable check
		if meteorRig and meteorRig.Model.Parent then
			if now >= meteorRig.DropUntil then
				if now < meteorRig.ShakeUntil then
					local rem = (meteorRig.ShakeUntil - now) / 0.22
					local wave = math.sin(now * 65) * 0.32 * rem
					local offset = meteorRig.ShakeDir * wave + Vector3.new(0, math.abs(wave) * 0.25, 0)
					meteorRig.Model:PivotTo(meteorRig.BasePivot * CFrame.new(offset))
				else
					meteorRig.Model:PivotTo(meteorRig.BasePivot)
				end
			end

			if meteorRig.IsMining then
				local character = localPlayer.Character
				local hrp = character and character:FindFirstChild("HumanoidRootPart")
				if hrp and hrp:IsA("BasePart") then
					local flatDist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(meteorRig.Pos.X, 0, meteorRig.Pos.Z)).Magnitude
					if flatDist > MeteorConfig.StopMineRange + 3 then
						meteorRig.IsMining = false
						meteorRig.Prompt.Enabled = true
						meteorRig.HitsLeft = meteorRig.MaxHits
						meteorRig.FillBar.Size = UDim2.fromScale(1, 1)
						meteorRig.HitsLabel.Text = string.format("%d/%d", meteorRig.MaxHits, meteorRig.MaxHits)
						for _, seg in meteorRig.RangeCircleModel:GetChildren() do
							if seg:IsA("BasePart") then
								seg.Transparency = 1
							end
						end
						mineStopRemote:FireServer()
					end
				end
			end
		end

		-- 3) Update ground Beam & chevrons from player's feet to current target
		if isCompleted or currentStep == TutorialConfig.STEP_NONE then
			hidePathRig(pathRig)
			return
		end

		local character = localPlayer.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not (hrp and hrp:IsA("BasePart") and humanoid and humanoid.Health > 0) then
			hidePathRig(pathRig)
			return
		end

		-- Hide beam while player is actively locked onto the Training Rock
		if currentStep == TutorialConfig.STEP_TRAIN and localPlayer:GetAttribute("IsTraining") == true then
			hidePathRig(pathRig)
			return
		end

		local feetOffset = if humanoid.RigType == Enum.HumanoidRigType.R15
			then humanoid.HipHeight + hrp.Size.Y * 0.5
			else 3.0
		local feetPos = Vector3.new(hrp.Position.X, math.max(0.35, hrp.Position.Y - feetOffset + 0.35), hrp.Position.Z)

		local targetPos: Vector3? = nil
		local targetAtt: Attachment? = nil
		if currentStep == TutorialConfig.STEP_TRAIN then
			local station = findOwnedStation()
			if station then
				local treadmill = station:FindFirstChild("TreadmillModel")
				local belt = (treadmill and treadmill:FindFirstChild("Belt")) or station:FindFirstChild("OriginAnchor") or station.PrimaryPart
				if belt and belt:IsA("BasePart") then
					targetPos = Vector3.new(belt.Position.X, 0.35, belt.Position.Z)
				end
			end
		elseif currentStep == TutorialConfig.STEP_METEOR then
			if meteorRig and meteorRig.Model.Parent then
				targetPos = Vector3.new(meteorRig.Pos.X, 0.35, meteorRig.Pos.Z)
				targetAtt = meteorRig.BeamTargetAtt
			end
		elseif currentStep == TutorialConfig.STEP_HATCH then
			if now - lastStep3Refresh > 0.35 then
				lastStep3Refresh = now
				refreshObjectiveBar()
			end
			local plot, base = findOwnedPlot()
			local _, orbAnchor = findActivePlotOrb(plot)
			if orbAnchor then
				targetPos = Vector3.new(orbAnchor.Position.X, orbAnchor.Position.Y + 0.35, orbAnchor.Position.Z)
			elseif base then
				targetPos = Vector3.new(base.Position.X, base.Position.Y + base.Size.Y * 0.5 + 0.35, base.Position.Z)
			end
		end

		if targetPos then
			updatePathRig(pathRig, feetPos, targetPos, now, targetAtt)
		else
			hidePathRig(pathRig)
		end
	end)
end

return Tutorial
