--!strict
-- Client-side Pickaxe Combat & Cross-Platform Pickaxe Controls:
--   * PC: Left click (Tool.Activated)
--   * Mobile (TouchEnabled): Tap in world (ignoring gameProcessed UI touches) + dedicated on-screen
--     Action button positioned above the Jump button (visible only on Mobile).
--   * Console / Gamepad (Xbox / PlayStation): ButtonR2 (right trigger) swings pickaxe to mine meteors,
--     start training on rock, or slap nearby players.
--   * Mobile FPS optimization: hit burst particle count scaled 0.5x on touch-only mobile devices.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local PlatformUI = require(script.Parent.PlatformUI)
local RigPoseController = require(script.Parent.RigPoseController)
local UISounds = require(script.Parent.UISounds)

local SLAP_COOLDOWN = 1.5
local MELEE_SEARCH_RANGE = 10.5
local ACTION_DEBOUNCE = 0.14

local PickaxeCombatClient = {}

local initialized = false

local function spawnHitParticles(worldPos: Vector3, auraZone: number, primaryColor: Color3, secondaryColor: Color3)
	local anchor = Instance.new("Part")
	anchor.Name = "PickaxeSlapFX"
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
	local scaleBoost = 1 + auraZone * 0.22
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55 * scaleBoost),
		NumberSequenceKeypoint.new(0.45, 0.9 * scaleBoost),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.32, 0.65)
	emitter.Speed = NumberRange.new(10 * scaleBoost, 22 * scaleBoost)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 3.5
	emitter.LightEmission = 0.85
	emitter.Rate = 0
	emitter.Parent = anchor

	local count = PlatformUI.ScaleEmitCount(16 + auraZone * 8)
	emitter:Emit(count)

	if auraZone >= 5 then
		-- Extra radiant flash light for Cosmic Zone 5 Aura!
		local light = Instance.new("PointLight")
		light.Color = primaryColor
		light.Brightness = 3.2
		light.Range = 16
		light.Parent = anchor
		task.delay(0.16, function()
			if light.Parent then
				light:Destroy()
			end
		end)
	end

	task.delay(0.85, function()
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
		if child:IsA("Tool") and child:GetAttribute("PickaxeId") ~= nil then
			return child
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
	-- Don't override if player is intentionally holding a Core/Goober from the hotbar
	if localPlayer:GetAttribute("HeldHotbarItemId") ~= nil then
		return nil
	end
	local backpack = localPlayer:FindFirstChildOfClass("Backpack")
	if not backpack then
		return nil
	end
	for _, child in backpack:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("PickaxeId") ~= nil then
			humanoid:EquipTool(child)
			return child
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

-- Builds the dedicated Mobile Pickaxe Action button (bottom-right, cleanly above the Jump button)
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

	local function refreshVisibility()
		local carrying = localPlayer:GetAttribute("CarriedRockZone") ~= nil
			or localPlayer:GetAttribute("CarriedRockId") ~= nil
		btn.Visible = not carrying
	end
	refreshVisibility()
	localPlayer:GetAttributeChangedSignal("CarriedRockZone"):Connect(refreshVisibility)
	localPlayer:GetAttributeChangedSignal("CarriedRockId"):Connect(refreshVisibility)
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

	local lastClientSlapAt = 0
	local lastActionAt = 0
	local boundTools: { [Tool]: boolean } = {}

	local function trySlapAndSwing(autoEquip: boolean, allowPromptInteract: boolean)
		if localPlayer:GetAttribute("CarriedRockZone") ~= nil or localPlayer:GetAttribute("CarriedRockId") ~= nil then
			return
		end

		local now = os.clock()
		if (now - lastActionAt) < ACTION_DEBOUNCE then
			return
		end
		lastActionAt = now

		-- 1) If near a Meteor or own Training Rock and not already mining/training, trigger it smoothly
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

		-- 2) Ensure pickaxe is equipped when triggered via Gamepad R2 or Mobile Action button
		local pickaxe = getEquippedPickaxe(localPlayer.Character)
		if not pickaxe and autoEquip then
			pickaxe = equipPickaxeIfAvailable(localPlayer)
		end
		if not pickaxe then
			return
		end

		RigPoseController.TriggerClickSwing(localPlayer)

		-- 3) Slap nearby player if in range & off cooldown
		if (now - lastClientSlapAt) >= SLAP_COOLDOWN then
			local target = findNearestTarget(localPlayer)
			if target then
				lastClientSlapAt = now
				slapReqRemote:FireServer(target)
			end
		end
	end

	local function bindPickaxeTool(inst: Instance)
		if not (inst:IsA("Tool") and inst:GetAttribute("PickaxeId") ~= nil) then
			return
		end
		if boundTools[inst] then
			return
		end
		boundTools[inst] = true
		inst.Activated:Connect(function()
			trySlapAndSwing(false, true)
		end)
		inst.Destroying:Connect(function()
			boundTools[inst] = nil
		end)
	end

	local function watchCharacter(character: Model)
		for _, child in character:GetChildren() do
			bindPickaxeTool(child)
		end
		character.ChildAdded:Connect(bindPickaxeTool)
	end

	localPlayer.CharacterAdded:Connect(watchCharacter)
	if localPlayer.Character then
		watchCharacter(localPlayer.Character)
	end

	-- Mobile Touch-in-World tap + Console/Gamepad ButtonR2 (right trigger) pickaxe swing
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonR2 then
			trySlapAndSwing(true, true)
		elseif UserInputService.TouchEnabled and input.UserInputType == Enum.UserInputType.Touch then
			-- Screen tap (ignoring UI touches via gameProcessed): mine meteor/rock or swing equipped pickaxe
			trySlapAndSwing(false, true)
		end
	end)

	-- Optional Mobile Action Button above Jump button (visible only on TouchEnabled devices)
	buildMobileActionButton(localPlayer, function()
		trySlapAndSwing(true, true)
	end)

	slapHitRemote.OnClientEvent:Connect(
		function(
			attacker: any,
			victim: any,
			knockbackVel: any,
			auraZone: any,
			primaryColor: any,
			secondaryColor: any,
			_droppedOrb: any
		)
			local zoneNum = if type(auraZone) == "number" then auraZone else 0
			local c1 = if typeof(primaryColor) == "Color3" then primaryColor else Color3.fromRGB(255, 224, 120)
			local c2 = if typeof(secondaryColor) == "Color3" then secondaryColor else Color3.new(1, 1, 1)

			if typeof(attacker) == "Instance" and attacker:IsA("Player") then
				RigPoseController.TriggerClickSwing(attacker)
			end

			if typeof(victim) == "Instance" and victim:IsA("Player") then
				local vChar = victim.Character
				local vHrp = vChar and vChar:FindFirstChild("HumanoidRootPart")
				local vHum = vChar and vChar:FindFirstChildOfClass("Humanoid")

				if vHrp and vHrp:IsA("BasePart") then
					spawnHitParticles(vHrp.Position + Vector3.new(0, 0.5, 0), zoneNum, c1, c2)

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
					UISounds.PlaySlapHit(zoneNum)
				end
			end
		end
	)
end

return PickaxeCombatClient
