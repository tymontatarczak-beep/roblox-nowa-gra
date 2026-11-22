--!strict
-- Unified procedural rig pose controller for all players (R15 & R6).
-- Strict priority order: Carry > Training > Mining > Idle.
-- Runs on RunService.Stepped (after Animator updates Motor6D.Transform, before physics/render)
-- so default animations never fight our poses, while untouched joints (e.g. legs) animate normally.
-- On transition to Idle (or between states), original Motor6D.C0 values are immediately restored.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))

local RigPoseController = {}

export type PoseState = "Carry" | "Training" | "Mining" | "Idle"

type PlayerRigState = {
	Phase: number,
	OneShotRemaining: number,
	OneShotSpeed: number,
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
local initialized = false

local MINING_SWING_SPEED = 1 / MeteorConfig.MineTick

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function isCarrying(player: Player): boolean
	return player:GetAttribute("CarriedRockZone") ~= nil or player:GetAttribute("CarriedRockId") ~= nil
end

local function getOrCreateState(player: Player): PlayerRigState
	local state = states[player]
	if not state then
		state = {
			Phase = 0.25,
			OneShotRemaining = 0,
			OneShotSpeed = MINING_SWING_SPEED,
			SavedC0 = {},
			ActiveCharacter = nil,
			LastPose = "Idle",
		}
		states[player] = state
	end
	return state
end

local function restoreAllJoints(state: PlayerRigState)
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
		restoreAllJoints(state)
	end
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
		player.CharacterRemoving:Connect(function()
			RigPoseController.RestorePlayer(player)
			states[player] = nil
		end)
	end

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local state = states[player]
		if state then
			restoreAllJoints(state)
			states[player] = nil
		end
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
				applyCarryPose(activeState, character, usedThisFrame)
			elseif desired == "Training" then
				local speed = if player:GetAttribute("TrainingBoosted") == true then 2.0 else 1.0
				activeState.Phase = (activeState.Phase + dt * speed) % 1
				local pose = computeSwingPose(activeState.Phase)
				applySwingPose(activeState, character, pose, usedThisFrame, true)
			elseif desired == "Mining" then
				if player:GetAttribute("IsMining") == true then
					activeState.Phase = (activeState.Phase + dt * MINING_SWING_SPEED) % 1
				else
					activeState.OneShotRemaining -= dt
					activeState.Phase = (activeState.Phase + dt * activeState.OneShotSpeed) % 1
				end
				local pose = computeSwingPose(activeState.Phase)
				applySwingPose(activeState, character, pose, usedThisFrame, false)

				if player:GetAttribute("IsMining") ~= true and activeState.OneShotRemaining <= 0 then
					restoreAllJoints(activeState)
					states[player] = nil
					continue
				end
			end

			restoreUnusedJoints(activeState, usedThisFrame)
		end
	end)
end

return RigPoseController
