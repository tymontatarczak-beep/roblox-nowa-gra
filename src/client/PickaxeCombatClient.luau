--!strict
-- Client-side Pickaxe Slap input, knockback application, aura-colored hit burst FX, and candy slap sound.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RigPoseController = require(script.Parent.RigPoseController)
local UISounds = require(script.Parent.UISounds)

local SLAP_COOLDOWN = 1.5
local MELEE_SEARCH_RANGE = 10.5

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

	local count = 16 + auraZone * 8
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
	local boundTools: { [Tool]: boolean } = {}

	local function bindPickaxeTool(inst: Instance)
		if not (inst:IsA("Tool") and inst:GetAttribute("PickaxeId") ~= nil) then
			return
		end
		if boundTools[inst] then
			return
		end
		boundTools[inst] = true
		inst.Activated:Connect(function()
			if
				localPlayer:GetAttribute("IsTraining") == true
				or localPlayer:GetAttribute("IsMining") == true
				or localPlayer:GetAttribute("CarriedRockZone") ~= nil
			then
				return
			end
			local now = os.clock()
			if (now - lastClientSlapAt) < SLAP_COOLDOWN then
				return
			end
			local target = findNearestTarget(localPlayer)
			if target then
				lastClientSlapAt = now
				slapReqRemote:FireServer(target)
			end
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
