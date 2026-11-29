--!strict
-- Client-side PvP Hammer Combat & Cross-Platform Pickaxe / Hammer Controls:
--   * Pickaxes are strictly for mining meteors & training on the Training Rock (NO PvP knockback on Pickaxes).
--   * Only Hammers (Starter Hammer + Zone 1..5 Index Hammers) hit and knock back other players!
--   * Strict 1.0s cooldown between Hammer swings & hits on both client and server (no animation spam).
--   * PC: Left click (Tool.Activated) swings equipped Hammer (for PvP) or Pickaxe (for mining/training).
--   * Mobile (TouchEnabled): Tap in world + dedicated on-screen Action button above the Jump button.
--   * Console / Gamepad (Xbox / PlayStation): ButtonR2 (right trigger).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GobblerIndexConfig = require(Shared:WaitForChild("GobblerIndexConfig"))
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local PlatformUI = require(script.Parent.PlatformUI)
local RigPoseController = require(script.Parent.RigPoseController)
local UISounds = require(script.Parent.UISounds)

local SLAP_COOLDOWN = 1.0
local MELEE_SEARCH_RANGE = 11.5
local ACTION_DEBOUNCE = 0.14

local PickaxeCombatClient = {}

local initialized = false

local function isPickaxeTool(inst: Instance): boolean
	return inst:IsA("Tool") and inst:GetAttribute("PickaxeId") ~= nil
end

local function isHammerTool(inst: Instance): boolean
	return inst:IsA("Tool") and (inst:GetAttribute("HammerTier") ~= nil or inst:GetAttribute("IsHammer") == true)
end

-- Spawns a short, readable 3D swoosh arc in front of the player during a Hammer swing (no aggressive lighting)
local function spawnSwingSwoosh(character: Model, hammerTool: Tool)
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return
	end

	local rawTier = hammerTool:GetAttribute("HammerTier")
	local tier = if type(rawTier) == "number" then math.clamp(math.floor(rawTier), 0, 5) else 0
	local spec = GobblerIndexConfig.GetHammerOrDefault(tier)
	local swooshColor = spec.PrimaryColor:Lerp(spec.AccentColor, 0.35)

	task.delay(0.09, function()
		if not hrp.Parent then
			return
		end
		local baseCF = hrp.CFrame
		local slash = Instance.new("Part")
		slash.Name = "HammerSwingSwoosh"
		slash.Size = Vector3.new(0.85, 0.12, 2.2)
		slash.Color = swooshColor
		slash.Material = Enum.Material.SmoothPlastic
		slash.Transparency = 0.25
		slash.Anchored = true
		slash.CanCollide = false
		slash.CanQuery = false
		slash.CanTouch = false
		slash.CastShadow = false

		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Scale = Vector3.new(1, 0.35, 1)
		mesh.Parent = slash

		local startCF = baseCF * CFrame.new(0.75, 1.85, -2.1) * CFrame.Angles(math.rad(-32), math.rad(16), math.rad(-18))
		local endCF = baseCF * CFrame.new(0.25, -0.35, -3.4) * CFrame.Angles(math.rad(-76), math.rad(-10), math.rad(12))
		slash.CFrame = startCF
		slash.Parent = workspace

		local tw = TweenService:Create(
			slash,
			TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				CFrame = endCF,
				Size = Vector3.new(1.35, 0.08, 3.3),
				Transparency = 1,
			}
		)
		tw:Play()
		tw.Completed:Once(function()
			if slash.Parent then
				slash:Destroy()
			end
		end)
	end)
end

local function spawnHitParticles(worldPos: Vector3, hammerTier: number, primaryColor: Color3, secondaryColor: Color3)
	local anchor = Instance.new("Part")
	anchor.Name = "HammerSlapFX"
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.CFrame = CFrame.new(worldPos)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Parent = workspace

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, primaryColor),
		ColorSequenceKeypoint.new(0.55, secondaryColor),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
	local scaleBoost = 1 + hammerTier * 0.16
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45 * scaleBoost),
		NumberSequenceKeypoint.new(0.45, 0.72 * scaleBoost),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.7, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.28, 0.52)
	emitter.Speed = NumberRange.new(8 * scaleBoost, 17 * scaleBoost)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 4.0
	emitter.LightEmission = 0.25
	emitter.LightInfluence = 0.75
	emitter.Rate = 0
	emitter.Parent = anchor

	local count = PlatformUI.ScaleEmitCount(12 + hammerTier * 4)
	emitter:Emit(count)

	task.delay(0.75, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

local function findNearestTarget(localPlayer: Player): Player?
	local char = localPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return nil
	end

	local bestTarget: Player? = nil
	local bestScore = math.huge
	local look = hrp.CFrame.LookVector

	for _, other in Players:GetPlayers() do
		if other == localPlayer then
			continue
		end
		local oChar = other.Character
		local oHrp = oChar and oChar:FindFirstChild("HumanoidRootPart")
		local oHum = oChar and oChar:FindFirstChildOfClass("Humanoid")
		if oHrp and oHrp:IsA("BasePart") and oHum and oHum.Health > 0 then
			local delta = oHrp.Position - hrp.Position
			local dist = delta.Magnitude
			if dist <= MELEE_SEARCH_RANGE then
				local dot = if dist > 0.05 then look:Dot(delta.Unit) else 1
				-- Prefer players in front of the attacker, while still allowing close-range hits
				local score = dist - dot * 2.5
				if score < bestScore then
					bestScore = score
					bestTarget = other
				end
			end
		end
	end

	return bestTarget
end

local function getEquippedPickaxe(character: Model?): Tool?
	if not character then
		return nil
	end
	for _, child in character:GetChildren() do
		if isPickaxeTool(child) then
			return child :: Tool
		end
	end
	return nil
end

local function getEquippedHammer(character: Model?): Tool?
	if not character then
		return nil
	end
	for _, child in character:GetChildren() do
		if isHammerTool(child) then
			return child :: Tool
		end
	end
	return nil
end

local function equipPickaxeIfAvailable(localPlayer: Player): Tool?
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid and humanoid.Health > 0) then
		return nil
	end
	local equipped = getEquippedPickaxe(character)
	if equipped then
		return equipped
	end
	if localPlayer:GetAttribute("HeldHotbarItemId") ~= nil then
		return nil
	end
	local backpack = localPlayer:FindFirstChildOfClass("Backpack")
	if not backpack then
		return nil
	end
	for _, child in backpack:GetChildren() do
		if isPickaxeTool(child) then
			humanoid:EquipTool(child :: Tool)
			return child :: Tool
		end
	end
	return nil
end

-- Finds the closest enabled MinePrompt (Meteor) or own TrainPrompt (Training Rock) in range
local function findNearbyPickaxePrompt(localPlayer: Player): ProximityPrompt?
	local char = localPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return nil
	end
	local pos = hrp.Position

	local bestPrompt: ProximityPrompt? = nil
	local bestDist = math.huge

	-- 1) Nearby meteors (MinePrompt)
	for _, inst in CollectionService:GetTagged(MeteorConfig.Tag) do
		if inst:IsA("Model") and inst.PrimaryPart then
			local prompt = inst.PrimaryPart:FindFirstChild("MinePrompt")
			if prompt and prompt:IsA("ProximityPrompt") and prompt.Enabled then
				local d = (inst.PrimaryPart.Position - pos).Magnitude
				if d <= prompt.MaxActivationDistance and d < bestDist then
					bestDist = d
					bestPrompt = prompt
				end
			end
		end
	end

	-- 2) Own Training Rock station (TrainPrompt)
	local plotsFolder = workspace:FindFirstChild("PlotSpawns")
	if plotsFolder then
		for _, plot in plotsFolder:GetChildren() do
			if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == localPlayer.UserId then
				for _, desc in plot:GetDescendants() do
					if desc:IsA("ProximityPrompt") and desc.Name == "TrainPrompt" and desc.Enabled then
						local parentPart = desc.Parent
						if parentPart and parentPart:IsA("BasePart") then
							local d = (parentPart.Position - pos).Magnitude
							if d <= desc.MaxActivationDistance and d < bestDist then
								bestDist = d
								bestPrompt = desc
							end
						end
					end
				end
				break
			end
		end
	end

	return bestPrompt
end

local function triggerPromptTap(prompt: ProximityPrompt)
	pcall(function()
		prompt:InputHoldBegin()
		task.defer(function()
			if prompt.Parent then
				prompt:InputHoldEnd()
			end
		end)
	end)
end

-- Builds the dedicated Mobile Pickaxe / Hammer Action button (bottom-right, cleanly above the Jump button)
local function buildMobileActionButton(localPlayer: Player, onAction: () -> ())
	if not UserInputService.TouchEnabled then
		return
	end

	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "MobilePickaxeActionGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 11
	gui.Parent = playerGui

	local btn = Instance.new("TextButton")
	btn.Name = "PickaxeActionButton"
	btn.AnchorPoint = Vector2.new(1, 1)
	btn.Position = UDim2.new(0.975, 0, 1, -138)
	btn.Size = UDim2.fromOffset(66, 66)
	btn.BackgroundColor3 = Color3.fromRGB(255, 196, 46)
	btn.BackgroundTransparency = 0.08
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ZIndex = 8
	btn.Parent = gui

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = btn

	local sizeC = Instance.new("UISizeConstraint")
	sizeC.MinSize = Vector2.new(54, 54)
	sizeC.MaxSize = Vector2.new(76, 76)
	sizeC.Parent = btn

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = btn

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 232, 92)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(238, 134, 22)),
	})
	grad.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromRGB(24, 16, 10)
	stroke.Thickness = 3.5
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = btn

	local icon = Instance.new("TextLabel")
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.40)
	icon.Size = UDim2.fromScale(0.68, 0.54)
	icon.BackgroundTransparency = 1
	icon.Font = Enum.Font.FredokaOne
	icon.Text = "⛏️"
	icon.TextScaled = true
	icon.TextColor3 = Color3.new(1, 1, 1)
	icon.Active = false
	icon.ZIndex = 9
	icon.Parent = btn
	PlatformUI.EnsureTextScaled(icon, 32, 16)

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.fromScale(0.5, 0.90)
	label.Size = UDim2.fromScale(0.84, 0.28)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.Text = "MINE"
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Active = false
	label.ZIndex = 9
	label.Parent = btn
	PlatformUI.EnsureTextScaled(label, 14, 9)

	local lblStroke = Instance.new("UIStroke")
	lblStroke.Color = Color3.fromRGB(20, 14, 10)
	lblStroke.Thickness = 2.4
	lblStroke.LineJoinMode = Enum.LineJoinMode.Round
	lblStroke.Parent = label

	local btnScale = Instance.new("UIScale")
	btnScale.Scale = 1
	btnScale.Parent = btn

	PlatformUI.BindViewportChanged(function(vp: Vector2)
		if vp.X < 720 then
			btn.Position = UDim2.new(0.975, 0, 1, -128)
			btn.Size = UDim2.fromOffset(58, 58)
		else
			btn.Position = UDim2.new(0.975, 0, 1, -148)
			btn.Size = UDim2.fromOffset(66, 66)
		end
	end)

	btn.MouseButton1Down:Connect(function()
		TweenService:Create(btnScale, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 0.90 }):Play()
	end)
	btn.MouseButton1Up:Connect(function()
		TweenService:Create(btnScale, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btnScale, TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
	end)
	btn.Activated:Connect(function()
		onAction()
	end)

	local function refreshActionVisuals()
		local carrying = localPlayer:GetAttribute("CarriedRockZone") ~= nil
			or localPlayer:GetAttribute("CarriedRockId") ~= nil
		btn.Visible = not carrying
		local holdingHammer = getEquippedHammer(localPlayer.Character) ~= nil
		icon.Text = if holdingHammer then "🔨" else "⛏️"
		label.Text = if holdingHammer then "HIT" else "MINE"
	end
	refreshActionVisuals()
	localPlayer:GetAttributeChangedSignal("CarriedRockZone"):Connect(refreshActionVisuals)
	localPlayer:GetAttributeChangedSignal("CarriedRockId"):Connect(refreshActionVisuals)

	local function hookChar(char: Model)
		char.ChildAdded:Connect(refreshActionVisuals)
		char.ChildRemoved:Connect(refreshActionVisuals)
		refreshActionVisuals()
	end
	localPlayer.CharacterAdded:Connect(hookChar)
	if localPlayer.Character then
		hookChar(localPlayer.Character)
	end
end

function PickaxeCombatClient.Init()
	if initialized then
		return
	end
	initialized = true

	local localPlayer = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local slapReqRemote = remotes:WaitForChild("PickaxeSlapRequest") :: RemoteEvent
	local slapHitRemote = remotes:WaitForChild("PickaxeSlapHit") :: RemoteEvent

	local lastClientHammerSwingAt = 0
	local lastActionAt = 0
	local boundTools: { [Tool]: boolean } = {}

	-- Pickaxe action: ONLY mines meteors / trains on rock + swings pickaxe visually (NEVER hits players!)
	local function tryPickaxeMineAndSwing(autoEquip: boolean, allowPromptInteract: boolean)
		if localPlayer:GetAttribute("CarriedRockZone") ~= nil or localPlayer:GetAttribute("CarriedRockId") ~= nil then
			return
		end

		local now = os.clock()
		if (now - lastActionAt) < ACTION_DEBOUNCE then
			return
		end
		lastActionAt = now

		if
			allowPromptInteract
			and localPlayer:GetAttribute("IsTraining") ~= true
			and localPlayer:GetAttribute("IsMining") ~= true
		then
			local nearbyPrompt = findNearbyPickaxePrompt(localPlayer)
			if nearbyPrompt then
				triggerPromptTap(nearbyPrompt)
				return
			end
		end

		if localPlayer:GetAttribute("IsTraining") == true or localPlayer:GetAttribute("IsMining") == true then
			return
		end

		local pickaxe = getEquippedPickaxe(localPlayer.Character)
		if not pickaxe and autoEquip then
			pickaxe = equipPickaxeIfAvailable(localPlayer)
		end
		if not pickaxe then
			return
		end

		RigPoseController.TriggerClickSwing(localPlayer)
	end

	-- Hammer action: enforces a hard 1.0s cooldown on both swing animation and server PvP hit request!
	local function tryHammerSlapAndSwing()
		if localPlayer:GetAttribute("CarriedRockZone") ~= nil or localPlayer:GetAttribute("CarriedRockId") ~= nil then
			return
		end
		if localPlayer:GetAttribute("IsTraining") == true or localPlayer:GetAttribute("IsMining") == true then
			return
		end

		local character = localPlayer.Character
		local hammer = getEquippedHammer(character)
		if not (character and hammer) then
			return
		end

		local now = os.clock()
		if (now - lastClientHammerSwingAt) < SLAP_COOLDOWN then
			return
		end
		lastClientHammerSwingAt = now
		lastActionAt = now

		RigPoseController.TriggerClickSwing(localPlayer)
		spawnSwingSwoosh(character, hammer)
		local rawTier = hammer:GetAttribute("HammerTier")
		UISounds.PlayHammerSwing(if type(rawTier) == "number" then rawTier else 0)

		local target = findNearestTarget(localPlayer)
		if target then
			slapReqRemote:FireServer(target)
		end
	end

	local function handleUnifiedInputAction(autoEquipPickaxe: boolean)
		if getEquippedHammer(localPlayer.Character) ~= nil then
			tryHammerSlapAndSwing()
		else
			tryPickaxeMineAndSwing(autoEquipPickaxe, true)
		end
	end

	local function bindTool(inst: Instance)
		if not (isPickaxeTool(inst) or isHammerTool(inst)) then
			return
		end
		local tool = inst :: Tool
		if boundTools[tool] then
			return
		end
		boundTools[tool] = true
		tool.Activated:Connect(function()
			if isHammerTool(tool) then
				tryHammerSlapAndSwing()
			else
				tryPickaxeMineAndSwing(false, true)
			end
		end)
		tool.Destroying:Connect(function()
			boundTools[tool] = nil
		end)
	end

	local function watchCharacter(character: Model)
		for _, child in character:GetChildren() do
			bindTool(child)
		end
		character.ChildAdded:Connect(bindTool)
	end

	localPlayer.CharacterAdded:Connect(watchCharacter)
	if localPlayer.Character then
		watchCharacter(localPlayer.Character)
	end

	-- Mobile Touch-in-World tap + Console/Gamepad ButtonR2 (right trigger)
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonR2 then
			handleUnifiedInputAction(true)
		elseif UserInputService.TouchEnabled and input.UserInputType == Enum.UserInputType.Touch then
			handleUnifiedInputAction(false)
		end
	end)

	-- Dedicated Mobile Action Button above Jump button (visible only on TouchEnabled devices)
	buildMobileActionButton(localPlayer, function()
		handleUnifiedInputAction(true)
	end)

	slapHitRemote.OnClientEvent:Connect(
		function(
			attacker: any,
			victim: any,
			knockbackVel: any,
			hammerTier: any,
			primaryColor: any,
			secondaryColor: any,
			_droppedOrb: any
		)
			local tierNum = if type(hammerTier) == "number" then hammerTier else 0
			local c1 = if typeof(primaryColor) == "Color3" then primaryColor else Color3.fromRGB(164, 170, 182)
			local c2 = if typeof(secondaryColor) == "Color3" then secondaryColor else Color3.new(1, 1, 1)

			if typeof(attacker) == "Instance" and attacker:IsA("Player") and attacker ~= localPlayer then
				RigPoseController.TriggerClickSwing(attacker)
				local aChar = attacker.Character
				local aHammer = getEquippedHammer(aChar)
				if aChar and aHammer then
					spawnSwingSwoosh(aChar, aHammer)
				end
			end

			if typeof(victim) == "Instance" and victim:IsA("Player") then
				local vChar = victim.Character
				local vHrp = vChar and vChar:FindFirstChild("HumanoidRootPart")
				local vHum = vChar and vChar:FindFirstChildOfClass("Humanoid")

				if vHrp and vHrp:IsA("BasePart") then
					spawnHitParticles(vHrp.Position + Vector3.new(0, 0.5, 0), tierNum, c1, c2)

					-- Apply crisp knockback on the victim's own client (network owner)
					if victim == localPlayer and typeof(knockbackVel) == "Vector3" then
						if vHum and vHum.Health > 0 then
							vHum:ChangeState(Enum.HumanoidStateType.Jumping)
						end
						vHrp.AssemblyLinearVelocity = knockbackVel
					end
				end

				-- Play candy bonk/slap sound for attacker, victim, or nearby observers
				local localHrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
				local isInvolved = (attacker == localPlayer) or (victim == localPlayer)
				local isNearby = false
				if not isInvolved and localHrp and localHrp:IsA("BasePart") and vHrp and vHrp:IsA("BasePart") then
					isNearby = (localHrp.Position - vHrp.Position).Magnitude <= 36
				end
				if isInvolved or isNearby then
					UISounds.PlaySlapHit(tierNum)
				end
			end
		end
	)
end

return PickaxeCombatClient
