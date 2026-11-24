--!strict
-- Unified procedural rig pose controller for all players (R15 & R6).
-- Strict priority order: Carry > Training > Mining > Hold > Idle.
-- Runs on RunService.Stepped (after Animator updates Motor6D.Transform, before physics/render)
-- so default animations never fight our poses, while untouched joints (e.g. legs) animate normally.
-- Also drives smooth 60 FPS "Steal an Egg" front-carry animation (idle bob + running lean/bounce/sway) on HeldItemMotor.
-- On transition to Idle (or between states), original Motor6D.C0 values are immediately restored.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))

local RigPoseController = {}

export type PoseState = "Carry" | "Training" | "Mining" | "ClickSwing" | "Hold" | "Idle"

type HoldAnimState = {
	Elapsed: number,
	CurrentOffset: CFrame,
	Motor: Motor6D?,
}

type PlayerRigState = {
	Phase: number,
	OneShotRemaining: number,
	OneShotSpeed: number,
	ClickSwingElapsed: number,
	LastClickSwingAt: number,
	SavedC0: { [Motor6D]: CFrame },
	ActiveCharacter: Model?,
	LastPose: PoseState,
}

type SwingPose = {
	TorsoPitch: number,
	TorsoYaw: number,
	HeadPitch: number,
	RightShoulderPitch: number,
	RightShoulderRoll: number,
	RightElbowPitch: number,
	RightWristPitch: number,
	LeftShoulderPitch: number,
	LeftShoulderRoll: number,
	LeftElbowPitch: number,
}

local states: { [Player]: PlayerRigState } = {}
local holdAnimStates: { [Player]: HoldAnimState } = {}
local initialized = false

local MINING_SWING_SPEED = 1 / MeteorConfig.MineTick
local CLICK_SWING_DURATION = 0.34
local CLICK_SWING_COOLDOWN = 0.20

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function easeOutQuad(t: number): number
	return 1 - (1 - t) * (1 - t)
end

local function easeOutBack(t: number): number
	local c1 = 1.70158
	local c3 = c1 + 1
	local u = t - 1
	return 1 + c3 * (u * u * u) + c1 * (u * u)
end

local function setPickaxeTrailEnabled(character: Model?, enabled: boolean)
	if not character then
		return
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("PickaxeId") ~= nil then
			local handle = child:FindFirstChild("Handle")
			local trail = handle and handle:FindFirstChild("SwingTrail")
			if trail and trail:IsA("Trail") then
				trail.Enabled = enabled
			end
		end
	end
end

local function isCarrying(player: Player): boolean
	return player:GetAttribute("CarriedRockZone") ~= nil or player:GetAttribute("CarriedRockId") ~= nil
end

local function isHoldingHotbarItem(player: Player): boolean
	local id = player:GetAttribute("HeldHotbarItemId")
	return type(id) == "string" and id ~= ""
end

local function getOrCreateState(player: Player): PlayerRigState
	local state = states[player]
	if not state then
		state = {
			Phase = 0.25,
			OneShotRemaining = 0,
			OneShotSpeed = MINING_SWING_SPEED,
			ClickSwingElapsed = -1,
			LastClickSwingAt = 0,
			SavedC0 = {},
			ActiveCharacter = nil,
			LastPose = "Idle",
		}
		states[player] = state
	end
	return state
end

local function restoreAllJoints(state: PlayerRigState)
	setPickaxeTrailEnabled(state.ActiveCharacter, false)
	for motor, origC0 in state.SavedC0 do
		if motor.Parent then
			motor.C0 = origC0
		end
	end
	table.clear(state.SavedC0)
	state.ActiveCharacter = nil
	state.LastPose = "Idle"
end

local function applyJointOffset(
	state: PlayerRigState,
	usedThisFrame: { [Motor6D]: boolean },
	motor: Instance?,
	offset: CFrame
)
	if not (motor and motor:IsA("Motor6D")) then
		return
	end
	local orig = state.SavedC0[motor]
	if orig == nil then
		orig = motor.C0
		state.SavedC0[motor] = orig
	end
	motor.C0 = orig * offset
	motor.Transform = CFrame.identity
	usedThisFrame[motor] = true
end

local function restoreUnusedJoints(state: PlayerRigState, usedThisFrame: { [Motor6D]: boolean })
	for motor, origC0 in state.SavedC0 do
		if not usedThisFrame[motor] then
			if motor.Parent then
				motor.C0 = origC0
			end
			state.SavedC0[motor] = nil
		end
	end
end

-- Two-handed overhead carry pose: both arms raised high holding the meteor core above the head.
-- Legs and torso remain free so walking/running looks natural.
local function applyCarryPose(state: PlayerRigState, character: Model, usedThisFrame: { [Motor6D]: boolean })
	local upperTorso = character:FindFirstChild("UpperTorso")
	if upperTorso then
		-- R15 rig
		local rightUpperArm = character:FindFirstChild("RightUpperArm")
		local rightLowerArm = character:FindFirstChild("RightLowerArm")
		local rightHand = character:FindFirstChild("RightHand")
		local leftUpperArm = character:FindFirstChild("LeftUpperArm")
		local leftLowerArm = character:FindFirstChild("LeftLowerArm")
		local leftHand = character:FindFirstChild("LeftHand")

		applyJointOffset(
			state,
			usedThisFrame,
			rightUpperArm and rightUpperArm:FindFirstChild("RightShoulder"),
			CFrame.Angles(math.rad(164), 0, math.rad(14))
		)
		applyJointOffset(
			state,
			usedThisFrame,
			rightLowerArm and rightLowerArm:FindFirstChild("RightElbow"),
			CFrame.Angles(math.rad(16), 0, 0)
		)
		applyJointOffset(
			state,
			usedThisFrame,
			rightHand and rightHand:FindFirstChild("RightWrist"),
			CFrame.Angles(math.rad(8), 0, 0)
		)

		applyJointOffset(
			state,
			usedThisFrame,
			leftUpperArm and leftUpperArm:FindFirstChild("LeftShoulder"),
			CFrame.Angles(math.rad(164), 0, math.rad(-14))
		)
		applyJointOffset(
			state,
			usedThisFrame,
			leftLowerArm and leftLowerArm:FindFirstChild("LeftElbow"),
			CFrame.Angles(math.rad(16), 0, 0)
		)
		applyJointOffset(
			state,
			usedThisFrame,
			leftHand and leftHand:FindFirstChild("LeftWrist"),
			CFrame.Angles(math.rad(8), 0, 0)
		)
		return
	end

	-- R6 rig
	local torso = character:FindFirstChild("Torso")
	if torso then
		applyJointOffset(
			state,
			usedThisFrame,
			torso:FindFirstChild("Right Shoulder"),
			CFrame.Angles(math.rad(-14), 0, math.rad(164))
		)
		applyJointOffset(
			state,
			usedThisFrame,
			torso:FindFirstChild("Left Shoulder"),
			CFrame.Angles(math.rad(14), 0, math.rad(-164))
		)
	end
end

-- Front-carry pose ("Steal an Egg" style): both arms gently outstretched forward as if holding/guiding the Orb or Gobbler in front of the chest.
-- Legs and torso remain completely free for natural running.
local function applyHoldPose(state: PlayerRigState, character: Model, usedThisFrame: { [Motor6D]: boolean })
	local upperTorso = character:FindFirstChild("UpperTorso")
	if upperTorso then
		-- R15 rig
		local rightUpperArm = character:FindFirstChild("RightUpperArm")
		local rightLowerArm = character:FindFirstChild("RightLowerArm")
		local rightHand = character:FindFirstChild("RightHand")
		local leftUpperArm = character:FindFirstChild("LeftUpperArm")
		local leftLowerArm = character:FindFirstChild("LeftLowerArm")
		local leftHand = character:FindFirstChild("LeftHand")

		applyJointOffset(
			state,
			usedThisFrame,
			rightUpperArm and rightUpperArm:FindFirstChild("RightShoulder"),
			CFrame.Angles(math.rad(68), 0, math.rad(-10))
		)
		applyJointOffset(
			state,
			usedThisFrame,
			rightLowerArm and rightLowerArm:FindFirstChild("RightElbow"),
			CFrame.Angles(math.rad(22), 0, 0)
		)
		applyJointOffset(
			state,
			usedThisFrame,
			rightHand and rightHand:FindFirstChild("RightWrist"),
			CFrame.Angles(math.rad(8), 0, 0)
		)

		applyJointOffset(
			state,
			usedThisFrame,
			leftUpperArm and leftUpperArm:FindFirstChild("LeftShoulder"),
			CFrame.Angles(math.rad(68), 0, math.rad(10))
		)
		applyJointOffset(
			state,
			usedThisFrame,
			leftLowerArm and leftLowerArm:FindFirstChild("LeftElbow"),
			CFrame.Angles(math.rad(22), 0, 0)
		)
		applyJointOffset(
			state,
			usedThisFrame,
			leftHand and leftHand:FindFirstChild("LeftWrist"),
			CFrame.Angles(math.rad(8), 0, 0)
		)
		return
	end

	-- R6 rig
	local torso = character:FindFirstChild("Torso")
	if torso then
		applyJointOffset(
			state,
			usedThisFrame,
			torso:FindFirstChild("Right Shoulder"),
			CFrame.Angles(math.rad(-10), 0, math.rad(72))
		)
		applyJointOffset(
			state,
			usedThisFrame,
			torso:FindFirstChild("Left Shoulder"),
			CFrame.Angles(math.rad(10), 0, math.rad(-72))
		)
	end
end

-- Full-body pickaxe swing curve:
--   0.00..0.11: impact crunch & brief weighty hold on target
--   0.11..0.72: Phase 1 wind-up (torso leans back & twists, head tilts up, arms lift high overhead)
--   0.72..1.00: Phase 2 powerful smash (explosive forward torso slam + rapid downward chop)
local function computeSwingPose(phase: number): SwingPose
	if phase < 0.05 then
		local u = phase / 0.05
		return {
			TorsoPitch = lerp(-24, -27, u),
			TorsoYaw = lerp(12, 14, u),
			HeadPitch = lerp(8, 10, u),
			RightShoulderPitch = lerp(26, 20, u),
			RightShoulderRoll = lerp(-10, -12, u),
			RightElbowPitch = lerp(8, 4, u),
			RightWristPitch = lerp(-18, -22, u),
			LeftShoulderPitch = lerp(-14, -18, u),
			LeftShoulderRoll = lerp(12, 14, u),
			LeftElbowPitch = lerp(14, 12, u),
		}
	elseif phase < 0.11 then
		return {
			TorsoPitch = -27,
			TorsoYaw = 14,
			HeadPitch = 10,
			RightShoulderPitch = 20,
			RightShoulderRoll = -12,
			RightElbowPitch = 4,
			RightWristPitch = -22,
			LeftShoulderPitch = -18,
			LeftShoulderRoll = 14,
			LeftElbowPitch = 12,
		}
	elseif phase < 0.72 then
		local u = (phase - 0.11) / 0.61
		local eased = 1 - (1 - u) * (1 - u)
		return {
			TorsoPitch = lerp(-27, 22, eased),
			TorsoYaw = lerp(14, -16, eased),
			HeadPitch = lerp(10, 15, eased),
			RightShoulderPitch = lerp(20, 174, eased),
			RightShoulderRoll = lerp(-12, -6, eased),
			RightElbowPitch = lerp(4, 28, eased),
			RightWristPitch = lerp(-22, 18, eased),
			LeftShoulderPitch = lerp(-18, 136, eased),
			LeftShoulderRoll = lerp(14, -14, eased),
			LeftElbowPitch = lerp(12, 36, eased),
		}
	else
		local u = (phase - 0.72) / 0.28
		local eased = u * u * math.sqrt(u)
		return {
			TorsoPitch = lerp(22, -24, eased),
			TorsoYaw = lerp(-16, 12, eased),
			HeadPitch = lerp(15, 8, eased),
			RightShoulderPitch = lerp(174, 26, eased),
			RightShoulderRoll = lerp(-6, -10, eased),
			RightElbowPitch = lerp(28, 8, eased),
			RightWristPitch = lerp(18, -18, eased),
			LeftShoulderPitch = lerp(136, -14, eased),
			LeftShoulderRoll = lerp(-14, 12, eased),
			LeftElbowPitch = lerp(36, 14, eased),
		}
	end
end

local function applySwingPose(
	state: PlayerRigState,
	character: Model,
	pose: SwingPose,
	usedThisFrame: { [Motor6D]: boolean },
	fullBody: boolean
)
	local torsoScale = if fullBody then 1.0 else 0.55

	-- R15 rig (Waist only tilts upper body so legs still walk freely during Mining)
	local upperTorso = character:FindFirstChild("UpperTorso")
	if upperTorso then
		applyJointOffset(
			state,
			usedThisFrame,
			upperTorso:FindFirstChild("Waist"),
			CFrame.Angles(math.rad(pose.TorsoPitch * torsoScale), math.rad(pose.TorsoYaw * torsoScale), 0)
		)

		local head = character:FindFirstChild("Head")
		applyJointOffset(
			state,
			usedThisFrame,
			head and head:FindFirstChild("Neck"),
			CFrame.Angles(math.rad(pose.HeadPitch * torsoScale), math.rad(-pose.TorsoYaw * 0.35 * torsoScale), 0)
		)

		local rightUpperArm = character:FindFirstChild("RightUpperArm")
		applyJointOffset(
			state,
			usedThisFrame,
			rightUpperArm and rightUpperArm:FindFirstChild("RightShoulder"),
			CFrame.Angles(math.rad(pose.RightShoulderPitch), 0, math.rad(pose.RightShoulderRoll))
		)

		local rightLowerArm = character:FindFirstChild("RightLowerArm")
		applyJointOffset(
			state,
			usedThisFrame,
			rightLowerArm and rightLowerArm:FindFirstChild("RightElbow"),
			CFrame.Angles(math.rad(pose.RightElbowPitch), 0, 0)
		)

		local rightHand = character:FindFirstChild("RightHand")
		applyJointOffset(
			state,
			usedThisFrame,
			rightHand and rightHand:FindFirstChild("RightWrist"),
			CFrame.Angles(math.rad(pose.RightWristPitch), 0, 0)
		)

		local leftUpperArm = character:FindFirstChild("LeftUpperArm")
		applyJointOffset(
			state,
			usedThisFrame,
			leftUpperArm and leftUpperArm:FindFirstChild("LeftShoulder"),
			CFrame.Angles(math.rad(pose.LeftShoulderPitch), 0, math.rad(pose.LeftShoulderRoll))
		)

		local leftLowerArm = character:FindFirstChild("LeftLowerArm")
		applyJointOffset(
			state,
			usedThisFrame,
			leftLowerArm and leftLowerArm:FindFirstChild("LeftElbow"),
			CFrame.Angles(math.rad(pose.LeftElbowPitch), 0, 0)
		)
		return
	end

	-- R6 rig (only tilt RootJoint during stationary Training so walking while Mining stays natural)
	if fullBody then
		local hrp = character:FindFirstChild("HumanoidRootPart")
		applyJointOffset(
			state,
			usedThisFrame,
			hrp and hrp:FindFirstChild("RootJoint"),
			CFrame.Angles(math.rad(-pose.TorsoPitch), 0, math.rad(pose.TorsoYaw))
		)
	end

	local torso = character:FindFirstChild("Torso")
	if torso then
		applyJointOffset(
			state,
			usedThisFrame,
			torso:FindFirstChild("Neck"),
			CFrame.Angles(math.rad(-pose.HeadPitch * torsoScale), 0, math.rad(-pose.TorsoYaw * 0.35 * torsoScale))
		)
		applyJointOffset(
			state,
			usedThisFrame,
			torso:FindFirstChild("Right Shoulder"),
			CFrame.Angles(math.rad(pose.RightShoulderRoll), 0, math.rad(pose.RightShoulderPitch))
		)
		applyJointOffset(
			state,
			usedThisFrame,
			torso:FindFirstChild("Left Shoulder"),
			CFrame.Angles(math.rad(-pose.LeftShoulderRoll), 0, math.rad(-pose.LeftShoulderPitch))
		)
	end
end

-- Snappy Pet Sim 99 style click swing:
--   0.000..0.085s: Quick wind-up overhead (Quad Out)
--   0.085..0.195s: Energetic downward strike with crisp snap (Back Out) + Trail active
--   0.195..0.340s: Smooth eased recovery back to rest pose
local function computeClickSwingPose(elapsed: number): (SwingPose, boolean)
	if elapsed < 0.085 then
		local u = easeOutQuad(math.clamp(elapsed / 0.085, 0, 1))
		return {
			TorsoPitch = lerp(0, 12, u),
			TorsoYaw = lerp(0, -14, u),
			HeadPitch = lerp(0, 8, u),
			RightShoulderPitch = lerp(0, 156, u),
			RightShoulderRoll = lerp(0, -8, u),
			RightElbowPitch = lerp(0, 28, u),
			RightWristPitch = lerp(0, 20, u),
			LeftShoulderPitch = lerp(0, 32, u),
			LeftShoulderRoll = lerp(0, -6, u),
			LeftElbowPitch = lerp(0, 14, u),
		}, false
	elseif elapsed < 0.195 then
		local rawU = math.clamp((elapsed - 0.085) / 0.11, 0, 1)
		local u = easeOutBack(rawU)
		return {
			TorsoPitch = lerp(12, -16, u),
			TorsoYaw = lerp(-14, 12, u),
			HeadPitch = lerp(8, 4, u),
			RightShoulderPitch = lerp(156, 20, u),
			RightShoulderRoll = lerp(-8, -12, u),
			RightElbowPitch = lerp(28, 4, u),
			RightWristPitch = lerp(20, -26, u),
			LeftShoulderPitch = lerp(32, -14, u),
			LeftShoulderRoll = lerp(-6, 10, u),
			LeftElbowPitch = lerp(14, 8, u),
		}, true
	else
		local u = easeOutQuad(math.clamp((elapsed - 0.195) / (CLICK_SWING_DURATION - 0.195), 0, 1))
		local trailStillOn = elapsed < 0.22
		return {
			TorsoPitch = lerp(-16, 0, u),
			TorsoYaw = lerp(12, 0, u),
			HeadPitch = lerp(4, 0, u),
			RightShoulderPitch = lerp(20, 0, u),
			RightShoulderRoll = lerp(-12, 0, u),
			RightElbowPitch = lerp(4, 0, u),
			RightWristPitch = lerp(-26, 0, u),
			LeftShoulderPitch = lerp(-14, 0, u),
			LeftShoulderRoll = lerp(10, 0, u),
			LeftElbowPitch = lerp(8, 0, u),
		}, trailStillOn
	end
end

local function resolvePose(player: Player, state: PlayerRigState?): PoseState
	if isCarrying(player) then
		return "Carry"
	end
	if player:GetAttribute("IsTraining") == true then
		return "Training"
	end
	if player:GetAttribute("IsMining") == true or (state ~= nil and state.OneShotRemaining > 0) then
		return "Mining"
	end
	if state ~= nil and state.ClickSwingElapsed >= 0 then
		return "ClickSwing"
	end
	if isHoldingHotbarItem(player) then
		return "Hold"
	end
	return "Idle"
end

function RigPoseController.GetState(player: Player): PoseState
	return resolvePose(player, states[player])
end

-- Immediately restores all saved Motor6D C0 offsets for a player.
function RigPoseController.RestorePlayer(player: Player)
	local state = states[player]
	if state then
		state.OneShotRemaining = 0
		state.ClickSwingElapsed = -1
		restoreAllJoints(state)
	end
end

-- Triggers a responsive Pet Sim 99 style click swing with blade trail feedback.
function RigPoseController.TriggerClickSwing(player: Player)
	if isCarrying(player) or player:GetAttribute("IsTraining") == true or player:GetAttribute("IsMining") == true then
		return
	end
	local state = getOrCreateState(player)
	local now = os.clock()
	if (now - state.LastClickSwingAt) < CLICK_SWING_COOLDOWN then
		return
	end
	state.LastClickSwingAt = now
	state.ClickSwingElapsed = 0
end

-- Called when a server hit event (TrainingHit or MeteorHit) fires for a player.
function RigPoseController.NotifyHit(player: Player)
	if isCarrying(player) then
		return
	end
	local state = getOrCreateState(player)
	local isContinuous = player:GetAttribute("IsTraining") == true or player:GetAttribute("IsMining") == true
	if isContinuous then
		-- Snap cleanly to the impact frame so sparks/popups match the strike
		state.Phase = 0
		state.OneShotRemaining = 0
	else
		-- Brief one-shot chop (e.g. 1-hit meteor kill)
		state.Phase = 0.72
		state.OneShotSpeed = 2.4
		state.OneShotRemaining = 0.24
	end
end

function RigPoseController.Init()
	if initialized then
		return
	end
	initialized = true

	local function checkImmediateRestore(player: Player)
		local state = states[player]
		if not state then
			return
		end
		if resolvePose(player, state) == "Idle" then
			restoreAllJoints(state)
			states[player] = nil
		end
	end

	local function watchPlayer(player: Player)
		player:GetAttributeChangedSignal("IsTraining"):Connect(function()
			checkImmediateRestore(player)
		end)
		player:GetAttributeChangedSignal("IsMining"):Connect(function()
			checkImmediateRestore(player)
		end)
		player:GetAttributeChangedSignal("CarriedRockZone"):Connect(function()
			checkImmediateRestore(player)
		end)
		player:GetAttributeChangedSignal("CarriedRockId"):Connect(function()
			checkImmediateRestore(player)
		end)
		player:GetAttributeChangedSignal("HeldHotbarItemId"):Connect(function()
			checkImmediateRestore(player)
		end)
		player.CharacterRemoving:Connect(function()
			RigPoseController.RestorePlayer(player)
			states[player] = nil
			holdAnimStates[player] = nil
		end)
	end

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	-- Hook local player's pickaxe Tool.Activated for responsive click swings
	local localPlayer = Players.LocalPlayer
	if localPlayer then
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
				RigPoseController.TriggerClickSwing(localPlayer)
			end)
			inst.Destroying:Connect(function()
				boundTools[inst] = nil
			end)
		end

		local function watchLocalCharacter(character: Model)
			for _, child in character:GetChildren() do
				bindPickaxeTool(child)
			end
			character.ChildAdded:Connect(bindPickaxeTool)
		end

		localPlayer.CharacterAdded:Connect(watchLocalCharacter)
		if localPlayer.Character then
			watchLocalCharacter(localPlayer.Character)
		end
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local state = states[player]
		if state then
			restoreAllJoints(state)
			states[player] = nil
		end
		holdAnimStates[player] = nil
	end)

	RunService.Stepped:Connect(function(_time: number, dt: number)
		for _, player in Players:GetPlayers() do
			local state = states[player]
			local desired = resolvePose(player, state)

			if desired == "Idle" then
				if state then
					restoreAllJoints(state)
					states[player] = nil
				end
				continue
			end

			local character = player.Character
			if not character then
				if state then
					restoreAllJoints(state)
				end
				continue
			end

			local activeState = state or getOrCreateState(player)
			if activeState.ActiveCharacter and activeState.ActiveCharacter ~= character then
				restoreAllJoints(activeState)
			end
			activeState.ActiveCharacter = character

			-- Reset swing phase cleanly when entering Training or Mining from another state
			if activeState.LastPose ~= desired and (desired == "Training" or desired == "Mining") then
				if activeState.OneShotRemaining <= 0 then
					activeState.Phase = 0.25
				end
			end
			activeState.LastPose = desired

			local usedThisFrame: { [Motor6D]: boolean } = {}

			if desired == "Carry" then
				activeState.OneShotRemaining = 0
				activeState.ClickSwingElapsed = -1
				setPickaxeTrailEnabled(character, false)
				applyCarryPose(activeState, character, usedThisFrame)
			elseif desired == "Training" then
				activeState.ClickSwingElapsed = -1
				local speed = if player:GetAttribute("TrainingBoosted") == true then 2.0 else 1.0
				activeState.Phase = (activeState.Phase + dt * speed) % 1
				local pose = computeSwingPose(activeState.Phase)
				setPickaxeTrailEnabled(character, activeState.Phase >= 0.72 or activeState.Phase < 0.08)
				applySwingPose(activeState, character, pose, usedThisFrame, true)
			elseif desired == "Mining" then
				activeState.ClickSwingElapsed = -1
				if player:GetAttribute("IsMining") == true then
					activeState.Phase = (activeState.Phase + dt * MINING_SWING_SPEED) % 1
				else
					activeState.OneShotRemaining -= dt
					activeState.Phase = (activeState.Phase + dt * activeState.OneShotSpeed) % 1
				end
				local pose = computeSwingPose(activeState.Phase)
				setPickaxeTrailEnabled(character, activeState.Phase >= 0.72 or activeState.Phase < 0.08)
				applySwingPose(activeState, character, pose, usedThisFrame, false)

				if player:GetAttribute("IsMining") ~= true and activeState.OneShotRemaining <= 0 then
					restoreAllJoints(activeState)
					states[player] = nil
					continue
				end
			elseif desired == "ClickSwing" then
				activeState.ClickSwingElapsed += dt
				if activeState.ClickSwingElapsed >= CLICK_SWING_DURATION then
					activeState.ClickSwingElapsed = -1
					restoreAllJoints(activeState)
					states[player] = nil
					continue
				end
				local pose, trailOn = computeClickSwingPose(activeState.ClickSwingElapsed)
				setPickaxeTrailEnabled(character, trailOn)
				applySwingPose(activeState, character, pose, usedThisFrame, false)
			elseif desired == "Hold" then
				setPickaxeTrailEnabled(character, false)
				applyHoldPose(activeState, character, usedThisFrame)
			end

			restoreUnusedJoints(activeState, usedThisFrame)
		end
	end)

	-- Smooth 60 FPS "Steal an Egg" animation for front-carried Orbs & Gobblers (idle bobbing + run forward lean, bounce & sway)
	RunService.RenderStepped:Connect(function(dt: number)
		local alpha = math.clamp(dt * 12, 0, 1)
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local heldModel = character and character:FindFirstChild("HeldHotbarItem")
			local gripRoot = heldModel and heldModel:FindFirstChild("GripRoot")
			local motor = gripRoot and gripRoot:FindFirstChild("HeldItemMotor")
			local hrp = character and character:FindFirstChild("HumanoidRootPart")

			if not (motor and motor:IsA("Motor6D") and hrp and hrp:IsA("BasePart")) then
				holdAnimStates[player] = nil
				continue
			end

			local anim = holdAnimStates[player]
			if not anim or anim.Motor ~= motor then
				anim = {
					Elapsed = 0,
					CurrentOffset = CFrame.identity,
					Motor = motor,
				}
				holdAnimStates[player] = anim
			end
			anim.Elapsed += dt

			local baseX = motor:GetAttribute("BaseX")
			local baseY = motor:GetAttribute("BaseY")
			local baseZ = motor:GetAttribute("BaseZ")
			local baseC0 = if type(baseX) == "number" and type(baseY) == "number" and type(baseZ) == "number"
				then CFrame.new(baseX, baseY, baseZ)
				else motor.C0

			local vel = hrp.AssemblyLinearVelocity
			local moveSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
			local t = anim.Elapsed

			local targetOffset: CFrame
			if moveSpeed < 1.0 then
				-- Calm idle floating bobbing
				local idleBobY = math.sin(t * 2.6) * 0.12
				targetOffset = CFrame.new(0, idleBobY, 0)
			else
				-- Dynamic running animation: forward lean (-10°..-16°), rhythmic bounce, side roll (±4°..6°), and subtle jitter
				local speedRatio = math.clamp((moveSpeed - 1.0) / 18.0, 0, 1)
				local pitchDeg = -(10 + 6 * speedRatio)
				local bounceAmp = 0.65 + 0.35 * speedRatio
				local bounceY = math.abs(math.sin(t * 11)) * 0.35 * bounceAmp
				local rollDeg = math.sin(t * 11) * (4.2 + 1.8 * speedRatio)
				local jitterX = math.sin(t * 23) * 0.05 * bounceAmp
				local jitterZ = math.cos(t * 19) * 0.035 * bounceAmp

				targetOffset = CFrame.new(jitterX, bounceY, jitterZ)
					* CFrame.Angles(math.rad(pitchDeg), 0, math.rad(rollDeg))
			end

			anim.CurrentOffset = anim.CurrentOffset:Lerp(targetOffset, alpha)
			motor.C0 = baseC0 * anim.CurrentOffset
		end
	end)
end

return RigPoseController
