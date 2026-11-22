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
}

local states: { [Player]: SwingState } = {}
local initialized = false

local MINING_SWING_SPEED = 1 / MeteorConfig.MineTick

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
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

-- Called when a server hit event (TrainingHit or MeteorHit) fires for a player.
function PickaxeSwing.NotifyHit(player: Player)
	local state = states[player]
	if not state then
		state = {
			Phase = 0,
			OneShotRemaining = 0,
			OneShotSpeed = MINING_SWING_SPEED,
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

	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
	end)

	RunService.Stepped:Connect(function(_time: number, dt: number)
		for _, player in Players:GetPlayers() do
			local isTraining = player:GetAttribute("IsTraining") == true
			local isMining = player:GetAttribute("IsMining") == true
			local state = states[player]

			if isTraining or isMining then
				if not state then
					-- Start mid-windup so the first chop lands right on the first server tick
					state = {
						Phase = 0.25,
						OneShotRemaining = 0,
						OneShotSpeed = MINING_SWING_SPEED,
					}
					states[player] = state
				end

				local speed: number
				if isTraining then
					speed = if player:GetAttribute("TrainingBoosted") == true then 2.0 else 1.0
				else
					speed = MINING_SWING_SPEED
				end

				state.Phase = (state.Phase + dt * speed) % 1
				local character = player.Character
				if character then
					local shoulderDeg, elbowDeg, wristDeg = computeSwingPose(state.Phase)
					applyPose(character, shoulderDeg, elbowDeg, wristDeg)
				end
			elseif state and state.OneShotRemaining > 0 then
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
				states[player] = nil
			end
		end
	end)
end

return PickaxeSwing
