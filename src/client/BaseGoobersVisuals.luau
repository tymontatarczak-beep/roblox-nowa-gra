--!strict
-- Client-side Base Goobers visuals, controls, and 60 FPS animations:
-- 1) Candy green "🐾 Place in Base" button above the hotbar when holding a Goober inside own base,
--    plus direct click/tap on base grass to place (with outside-base & base-full notices).
-- 2) Owner-only ProximityPrompt ("Pick Up") visibility enforcement.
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

type GooberVisual = {
	Model: Model,
	Primary: BasePart,
	OwnerUserId: number,
	CashPerSec: number,
	TopOffset: number,
	Phase: number,
	VisualPos: Vector3,
	VisualYaw: number,
	LastState: string,
	LastCelebrateId: number,
	CelebrateStartClock: number,
	NextCashPopTime: number,
	SparkEmitter: ParticleEmitter?,
	Prompt: ProximityPrompt?,
	SolarHalo: Model?,
	SolarHaloLocalPos: Vector3,
	SolarHaloSpeed: number,
	ScorpionTail: Model?,
	ScorpionTailLocalPos: Vector3,
	PlanetRings: { PlanetRingAnim },
	CosmicMoons: { CosmicMoonAnim },
	Connections: { RBXScriptConnection },
}

local localPlayer = Players.LocalPlayer
local rng = Random.new()
local visuals: { [Model]: GooberVisual } = {}
local watchedPlots: { [Model]: boolean } = {}
local fxFolder: Folder
local initialized = false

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
	local function popOnce()
		if not vis.Model.Parent or not vis.Primary.Parent then
			return
		end
		if vis.SparkEmitter and vis.SparkEmitter.Parent then
			vis.SparkEmitter:Emit(18)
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

local function refreshPromptVisibility(vis: GooberVisual)
	local prompt = vis.Prompt
	if not (prompt and prompt.Parent) then
		local found = vis.Primary:FindFirstChild("PickUpGooberPrompt")
		if found and found:IsA("ProximityPrompt") then
			prompt = found
			vis.Prompt = found
		end
	end
	if prompt then
		local isOwner = vis.OwnerUserId == localPlayer.UserId
		local carrying = localPlayer:GetAttribute("CarriedRockZone") ~= nil or localPlayer:GetAttribute("CarriedRockId") ~= nil
		prompt.Enabled = isOwner and not carrying
	end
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

	local promptInst = primary:FindFirstChild("PickUpGooberPrompt")
	local prompt = if promptInst and promptInst:IsA("ProximityPrompt") then promptInst else nil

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

	local conns: { RBXScriptConnection } = {}
	local now = os.clock()

	local vis: GooberVisual = {
		Model = model,
		Primary = primary,
		OwnerUserId = ownerId,
		CashPerSec = cps,
		TopOffset = topOffset,
		Phase = rng:NextNumber(0, math.pi * 2),
		VisualPos = anchorPos,
		VisualYaw = initialYaw,
		LastState = initialState,
		LastCelebrateId = initialCelId,
		CelebrateStartClock = now,
		NextCashPopTime = now + rng:NextNumber(0.8, 3.2),
		SparkEmitter = createCelebrateSparks(primary),
		Prompt = prompt,
		SolarHalo = solarHalo,
		SolarHaloLocalPos = solarHaloLocalPos,
		SolarHaloSpeed = solarHaloSpeed,
		ScorpionTail = scorpionTail,
		ScorpionTailLocalPos = scorpionTailLocalPos,
		PlanetRings = planetRings,
		CosmicMoons = cosmicMoons,
		Connections = conns,
	}

	table.insert(
		conns,
		model:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			local v = model:GetAttribute("OwnerUserId")
			vis.OwnerUserId = if type(v) == "number" then v else 0
			refreshPromptVisibility(vis)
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
		primary.ChildAdded:Connect(function(child)
			if child.Name == "PickUpGooberPrompt" and child:IsA("ProximityPrompt") then
				vis.Prompt = child
				refreshPromptVisibility(vis)
			end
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

	visuals[model] = vis
	refreshPromptVisibility(vis)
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

	-- Keep PickUp prompts hidden during Carry Mode
	local function refreshAllPrompts()
		for _, vis in visuals do
			refreshPromptVisibility(vis)
		end
	end
	localPlayer:GetAttributeChangedSignal("CarriedRockId"):Connect(refreshAllPrompts)
	localPlayer:GetAttributeChangedSignal("CarriedRockZone"):Connect(refreshAllPrompts)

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

				local wave = math.sin(now * 9 + vis.Phase)
				offsetY = math.abs(wave) * 0.65
				rollZ = wave * math.rad(7)
				pitchX = math.abs(wave) * math.rad(-4)
			else
				-- Idle: gentle alive breathing & soft sway (always >= 0 so feet never dip below grass)
				vis.VisualYaw = lerpAngle(vis.VisualYaw, serverYaw, 1 - math.exp(-8 * clampedDt))
				offsetY = (math.sin(now * 2.6 + vis.Phase) * 0.5 + 0.5) * 0.12
				rollZ = math.sin(now * 1.9 + vis.Phase) * math.rad(2.5)
			end

			local finalCFrame = CFrame.new(vis.VisualPos.X, vis.VisualPos.Y + offsetY, vis.VisualPos.Z)
				* CFrame.Angles(0, vis.VisualYaw + extraYaw, 0)
				* CFrame.Angles(pitchX, 0, rollZ)
			model:PivotTo(finalCFrame)

			-- Species-specific 60 FPS secondary part animations (Zone 2: SolarSphinx halo, ScorpionGobbler tail, NebulaGobbler rings & moons)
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
