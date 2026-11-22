--!strict
-- Shared procedural R15/R6 pickaxe swing animation used by both Training and Meteor Mining.
-- Phase 0.0 is the exact impact moment so sparks, popups, and meteor hits stay synchronized.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))

local PickaxeSwing = {}

type SwingState = {
	Phase: number,
	OneShotRemaining: number,
	OneShotSpeed: number,
	SavedC0: { [Motor6D]: CFrame },
	TrainingCharacter: Model?,
}

type TrainingPose = {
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

local states: { [Player]: SwingState } = {}
local initialized = false

local MINING_SWING_SPEED = 1 / MeteorConfig.MineTick

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function restoreTrainingJoints(state: SwingState)
	for motor, origC0 in state.SavedC0 do
		if motor.Parent then
			motor.C0 = origC0
		end
	end
	table.clear(state.SavedC0)
	state.TrainingCharacter = nil
end

local function setJointC0(state: SwingState, motor: Motor6D, offset: CFrame)
	local orig = state.SavedC0[motor]
	if orig == nil then
		orig = motor.C0
		state.SavedC0[motor] = orig
	end
	motor.C0 = orig * offset
	motor.Transform = CFrame.identity
end

-- Full-body training animation curve:
--   0.00..0.11: impact crunch & brief weighty hold on the Practice Boulder
--   0.11..0.72: Phase 1 wind-up (torso leans back & twists, head tilts up, arms lift high overhead)
--   0.72..1.00: Phase 2 powerful smash (explosive forward torso slam + rapid downward chop)
local function computeTrainingPose(phase: number): TrainingPose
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
		-- Brief weighty hold at impact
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
		-- Phase 1: dramatic full-body wind-up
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
		-- Phase 2: explosive forward smash directly into the boulder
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

local function applyTrainingPose(state: SwingState, character: Model, pose: TrainingPose)
	if state.TrainingCharacter and state.TrainingCharacter ~= character then
		restoreTrainingJoints(state)
	end
	state.TrainingCharacter = character

	-- R15 rig (Waist, RightShoulder, LeftShoulder, Neck + elbows/wrist)
	local upperTorso = character:FindFirstChild("UpperTorso")
	if upperTorso then
		local waist = upperTorso:FindFirstChild("Waist")
		if waist and waist:IsA("Motor6D") then
			setJointC0(state, waist, CFrame.Angles(math.rad(pose.TorsoPitch), math.rad(pose.TorsoYaw), 0))
		end

		local head = character:FindFirstChild("Head")
		local neck = head and head:FindFirstChild("Neck")
		if neck and neck:IsA("Motor6D") then
			setJointC0(state, neck, CFrame.Angles(math.rad(pose.HeadPitch), math.rad(-pose.TorsoYaw * 0.35), 0))
		end

		local rightUpperArm = character:FindFirstChild("RightUpperArm")
		local rightShoulder = rightUpperArm and rightUpperArm:FindFirstChild("RightShoulder")
		if rightShoulder and rightShoulder:IsA("Motor6D") then
			setJointC0(
				state,
				rightShoulder,
				CFrame.Angles(math.rad(pose.RightShoulderPitch), 0, math.rad(pose.RightShoulderRoll))
			)
		end

		local rightLowerArm = character:FindFirstChild("RightLowerArm")
		local rightElbow = rightLowerArm and rightLowerArm:FindFirstChild("RightElbow")
		if rightElbow and rightElbow:IsA("Motor6D") then
			setJointC0(state, rightElbow, CFrame.Angles(math.rad(pose.RightElbowPitch), 0, 0))
		end

		local rightHand = character:FindFirstChild("RightHand")
		local rightWrist = rightHand and rightHand:FindFirstChild("RightWrist")
		if rightWrist and rightWrist:IsA("Motor6D") then
			setJointC0(state, rightWrist, CFrame.Angles(math.rad(pose.RightWristPitch), 0, 0))
		end

		local leftUpperArm = character:FindFirstChild("LeftUpperArm")
		local leftShoulder = leftUpperArm and leftUpperArm:FindFirstChild("LeftShoulder")
		if leftShoulder and leftShoulder:IsA("Motor6D") then
			setJointC0(
				state,
				leftShoulder,
				CFrame.Angles(math.rad(pose.LeftShoulderPitch), 0, math.rad(pose.LeftShoulderRoll))
			)
		end

		local leftLowerArm = character:FindFirstChild("LeftLowerArm")
		local leftElbow = leftLowerArm and leftLowerArm:FindFirstChild("LeftElbow")
		if leftElbow and leftElbow:IsA("Motor6D") then
			setJointC0(state, leftElbow, CFrame.Angles(math.rad(pose.LeftElbowPitch), 0, 0))
		end
		return
	end

	-- R6 rig (RootJoint, Right Shoulder, Left Shoulder, Neck)
	local hrp = character:FindFirstChild("HumanoidRootPart")
	local rootJoint = hrp and hrp:FindFirstChild("RootJoint")
	if rootJoint and rootJoint:IsA("Motor6D") then
		-- RootJoint C0 local +X is character left (-X) and local +Z is character up (+Y):
		-- -TorsoPitch around local X leans backward (+TorsoPitch) / forward (-TorsoPitch).
		setJointC0(state, rootJoint, CFrame.Angles(math.rad(-pose.TorsoPitch), 0, math.rad(pose.TorsoYaw)))
	end

	local torso = character:FindFirstChild("Torso")
	if torso then
		local neck = torso:FindFirstChild("Neck")
		if neck and neck:IsA("Motor6D") then
			setJointC0(state, neck, CFrame.Angles(math.rad(-pose.HeadPitch), 0, math.rad(-pose.TorsoYaw * 0.35)))
		end

		local rightShoulder = torso:FindFirstChild("Right Shoulder")
		if rightShoulder and rightShoulder:IsA("Motor6D") then
			setJointC0(
				state,
				rightShoulder,
				CFrame.Angles(math.rad(pose.RightShoulderRoll), 0, math.rad(pose.RightShoulderPitch))
			)
		end

		local leftShoulder = torso:FindFirstChild("Left Shoulder")
		if leftShoulder and leftShoulder:IsA("Motor6D") then
			setJointC0(
				state,
				leftShoulder,
				CFrame.Angles(math.rad(-pose.LeftShoulderRoll), 0, math.rad(-pose.LeftShoulderPitch))
			)
		end
	end
end

-- Phase 0.0 = exact impact on the rock/meteor, 0.14..0.72 = high overhead wind-up, 0.72..1.0 = fast chop down
local function computeSwingPose(phase: number): (number, number, number)
	if phase < 0.06 then
		-- Impact crunch
		local u = phase / 0.06
		return lerp(32, 24, u), 6, -16
	elseif phase < 0.14 then
		-- Crisp follow-through rebound
		local u = (phase - 0.06) / 0.08
		return lerp(24, 42, u), lerp(6, 10, u), lerp(-16, -6, u)
	elseif phase < 0.72 then
		-- Expressive overhead wind-up
		local u = (phase - 0.14) / 0.58
		local eased = 1 - (1 - u) * (1 - u)
		return lerp(42, 168, eased), lerp(10, 26, eased), lerp(-6, 12, eased)
	else
		-- Fast, weighty downward chop directly into the target
		local u = (phase - 0.72) / 0.28
		local eased = u * u * math.sqrt(u)
		return lerp(168, 32, eased), lerp(26, 6, eased), lerp(12, -16, eased)
	end
end

local function applyPose(character: Model, shoulderDeg: number, elbowDeg: number, wristDeg: number)
	-- R15 rig
	local rightUpperArm = character:FindFirstChild("RightUpperArm")
	if rightUpperArm then
		local shoulder = rightUpperArm:FindFirstChild("RightShoulder")
		if shoulder and shoulder:IsA("Motor6D") then
			shoulder.Transform = CFrame.Angles(math.rad(shoulderDeg), 0, math.rad(-8))
		end
		local rightLowerArm = character:FindFirstChild("RightLowerArm")
		local elbow = rightLowerArm and rightLowerArm:FindFirstChild("RightElbow")
		if elbow and elbow:IsA("Motor6D") then
			elbow.Transform = CFrame.Angles(math.rad(elbowDeg), 0, 0)
		end
		local rightHand = character:FindFirstChild("RightHand")
		local wrist = rightHand and rightHand:FindFirstChild("RightWrist")
		if wrist and wrist:IsA("Motor6D") then
			wrist.Transform = CFrame.Angles(math.rad(wristDeg), 0, 0)
		end
		return
	end

	-- R6 rig (Right Shoulder C0 local +Z is character +X, so +Z rotation swings forward & overhead)
	local torso = character:FindFirstChild("Torso")
	if torso then
		local shoulder = torso:FindFirstChild("Right Shoulder")
		if shoulder and shoulder:IsA("Motor6D") then
			shoulder.Transform = CFrame.Angles(0, 0, math.rad(shoulderDeg))
		end
	end
end

-- Restores any saved Motor6D C0 offsets for a player (called on SPACE / training exit / character change).
function PickaxeSwing.RestorePlayer(player: Player)
	local state = states[player]
	if state then
		restoreTrainingJoints(state)
	end
end

-- Called when a server hit event (TrainingHit or MeteorHit) fires for a player.
function PickaxeSwing.NotifyHit(player: Player)
	local state = states[player]
	if not state then
		state = {
			Phase = 0,
			OneShotRemaining = 0,
			OneShotSpeed = MINING_SWING_SPEED,
			SavedC0 = {},
			TrainingCharacter = nil,
		}
		states[player] = state
	end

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

function PickaxeSwing.Init()
	if initialized then
		return
	end
	initialized = true

	local function watchPlayer(player: Player)
		player:GetAttributeChangedSignal("IsTraining"):Connect(function()
			if player:GetAttribute("IsTraining") ~= true then
				PickaxeSwing.RestorePlayer(player)
			end
		end)
		player.CharacterRemoving:Connect(function()
			PickaxeSwing.RestorePlayer(player)
		end)
	end

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local state = states[player]
		if state then
			restoreTrainingJoints(state)
			states[player] = nil
		end
	end)

	RunService.Stepped:Connect(function(_time: number, dt: number)
		for _, player in Players:GetPlayers() do
			local isTraining = player:GetAttribute("IsTraining") == true
			local isMining = player:GetAttribute("IsMining") == true
			local state = states[player]

			if isTraining then
				if not state then
					-- Start mid-windup so the first chop lands right on the first server tick
					state = {
						Phase = 0.25,
						OneShotRemaining = 0,
						OneShotSpeed = MINING_SWING_SPEED,
						SavedC0 = {},
						TrainingCharacter = nil,
					}
					states[player] = state
				end

				local speed = if player:GetAttribute("TrainingBoosted") == true then 2.0 else 1.0
				state.Phase = (state.Phase + dt * speed) % 1
				local character = player.Character
				if character then
					local pose = computeTrainingPose(state.Phase)
					applyTrainingPose(state, character, pose)
				else
					restoreTrainingJoints(state)
				end
			elseif isMining then
				if state and next(state.SavedC0) ~= nil then
					restoreTrainingJoints(state)
				end
				if not state then
					state = {
						Phase = 0.25,
						OneShotRemaining = 0,
						OneShotSpeed = MINING_SWING_SPEED,
						SavedC0 = {},
						TrainingCharacter = nil,
					}
					states[player] = state
				end

				state.Phase = (state.Phase + dt * MINING_SWING_SPEED) % 1
				local character = player.Character
				if character then
					local shoulderDeg, elbowDeg, wristDeg = computeSwingPose(state.Phase)
					applyPose(character, shoulderDeg, elbowDeg, wristDeg)
				end
			elseif state and state.OneShotRemaining > 0 then
				if next(state.SavedC0) ~= nil then
					restoreTrainingJoints(state)
				end
				state.OneShotRemaining -= dt
				state.Phase = (state.Phase + dt * state.OneShotSpeed) % 1
				local character = player.Character
				if character then
					local shoulderDeg, elbowDeg, wristDeg = computeSwingPose(state.Phase)
					applyPose(character, shoulderDeg, elbowDeg, wristDeg)
				end
				if state.OneShotRemaining <= 0 then
					states[player] = nil
				end
			elseif state then
				restoreTrainingJoints(state)
				states[player] = nil
			end
		end
	end)
end

return PickaxeSwing
