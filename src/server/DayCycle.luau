--!strict
-- 5-minute day cycle. State lives in ReplicatedStorage/GameState (IntValues CurrentDay, DayTimeLeft).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))
local MeteorSpawner = require(script.Parent.MeteorSpawner)
local Mining = require(script.Parent.Mining)
local PlotManager = require(script.Parent.PlotManager)

local DayCycle = {}

local rng = Random.new()

local function ensureInt(parent: Instance, name: string, value: number): IntValue
	local v = parent:FindFirstChild(name)
	if not (v and v:IsA("IntValue")) then
		if v then
			v:Destroy()
		end
		v = Instance.new("IntValue")
		v.Name = name
		v.Parent = parent
	end
	local int = v :: IntValue
	int.Value = value
	return int
end

-- Safely moves every player to their assigned base entrance (falling back to SpawnLocation).
local function teleportAll()
	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	for _, player in Players:GetPlayers() do
		if PlotManager.TeleportToBase(player) then
			continue
		end
		if not spawn then
			continue
		end
		local character = player.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and hrp and hrp:IsA("BasePart") and humanoid and humanoid.Health > 0 then
			local offset = Vector3.new(rng:NextNumber(-4, 4), spawn.Size.Y / 2 + 3.5, rng:NextNumber(-4, 4))
			character:PivotTo(spawn.CFrame * CFrame.new(offset))
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

function DayCycle.Init()
	local state = ReplicatedStorage:FindFirstChild("GameState")
	if not state then
		state = Instance.new("Folder")
		state.Name = "GameState"
		state.Parent = ReplicatedStorage
	end
	local currentDay = ensureInt(state, "CurrentDay", 1)
	local timeLeft = ensureInt(state, "DayTimeLeft", MeteorConfig.DAY_DURATION)

	task.spawn(function()
		MeteorSpawner.SpawnWave() -- day 1 wave (meteors spawn only at the start of a day)
		while true do
			task.wait(1)
			timeLeft.Value = math.max(timeLeft.Value - 1, 0)
			if timeLeft.Value <= 0 then
				Mining.StopAll()
				teleportAll()
				MeteorSpawner.ClearAll()
				currentDay.Value += 1
				timeLeft.Value = MeteorConfig.DAY_DURATION
				MeteorSpawner.SpawnWave()
			end
		end
	end)
end

return DayCycle
