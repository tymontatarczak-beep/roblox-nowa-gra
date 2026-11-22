--!strict
-- 5-minute day cycle + 10-second Meteor Shower event with Safe Zone barrier and Studio-only /shower command.
-- State lives in ReplicatedStorage/GameState:
--   Phase (StringValue: "Active" | "Shower")
--   TimeLeft (IntValue)
--   CurrentDay (IntValue)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))
local MeteorSpawner = require(script.Parent.MeteorSpawner)
local Mining = require(script.Parent.Mining)
local PlotManager = require(script.Parent.PlotManager)
local Remotes = require(script.Parent.Remotes)
local Training = require(script.Parent.Training)

local DayCycle = {}

local rng = Random.new()

local BARRIER_HEIGHT = 48
local BARRIER_THICKNESS = 2
local SHOWER_SPREAD_SECONDS = 6.2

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

local function ensureString(parent: Instance, name: string, value: string): StringValue
	local v = parent:FindFirstChild(name)
	if not (v and v:IsA("StringValue")) then
		if v then
			v:Destroy()
		end
		v = Instance.new("StringValue")
		v.Name = name
		v.Parent = parent
	end
	local str = v :: StringValue
	str.Value = value
	return str
end

-- Safely moves every player to their assigned base entrance (falling back to SpawnLocation).
-- Carried rocks on the player's back are preserved.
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

type BarrierHandle = {
	Part: Part,
	CountdownLabel: TextLabel,
}

local function createShowerBarrier(initialSeconds: number): BarrierHandle
	local old = workspace:FindFirstChild("MeteorShowerBarrier")
	if old then
		old:Destroy()
	end

	local zonesFolder = workspace:FindFirstChild("MeteorZones")
	local rawZ = if zonesFolder then zonesFolder:GetAttribute("BarrierZ") else nil
	local rawW = if zonesFolder then zonesFolder:GetAttribute("BarrierWidth") else nil
	local barrierZ = if type(rawZ) == "number" then rawZ else -90
	local barrierW = (if type(rawW) == "number" then rawW else 156) + 8

	local wall = Instance.new("Part")
	wall.Name = "MeteorShowerBarrier"
	wall.Size = Vector3.new(barrierW, BARRIER_HEIGHT, BARRIER_THICKNESS)
	wall.CFrame = CFrame.new(0, BARRIER_HEIGHT / 2, barrierZ)
	wall.Color = Color3.fromRGB(10, 10, 15)
	wall.Material = Enum.Material.SmoothPlastic
	wall.Transparency = 0.45
	wall.Anchored = true
	wall.CanCollide = true
	wall.TopSurface = Enum.SurfaceType.Smooth
	wall.BottomSurface = Enum.SurfaceType.Smooth
	wall.Parent = workspace

	-- SurfaceGui on the +Z (Back) face, facing the Safe Zone courtyard
	local gui = Instance.new("SurfaceGui")
	gui.Name = "BarrierGui"
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(1600, 600)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.Parent = wall

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.48)
	title.Size = UDim2.fromScale(0.92, 0.28)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.Text = "☄️ METEOR SHOWER ☄️"
	title.TextColor3 = Color3.fromRGB(255, 245, 235)
	title.TextScaled = true
	title.Parent = gui

	local titleStroke = Instance.new("UIStroke")
	titleStroke.Color = Color3.fromRGB(12, 12, 18)
	titleStroke.Thickness = 12
	titleStroke.LineJoinMode = Enum.LineJoinMode.Round
	titleStroke.Parent = title

	local countdown = Instance.new("TextLabel")
	countdown.Name = "Countdown"
	countdown.AnchorPoint = Vector2.new(0.5, 0.5)
	countdown.Position = UDim2.fromScale(0.5, 0.76)
	countdown.Size = UDim2.fromScale(0.5, 0.26)
	countdown.BackgroundTransparency = 1
	countdown.Font = Enum.Font.FredokaOne
	countdown.Text = tostring(initialSeconds) .. "s"
	countdown.TextColor3 = Color3.fromRGB(255, 115, 55)
	countdown.TextScaled = true
	countdown.Parent = gui

	local countStroke = Instance.new("UIStroke")
	countStroke.Color = Color3.fromRGB(12, 12, 18)
	countStroke.Thickness = 12
	countStroke.LineJoinMode = Enum.LineJoinMode.Round
	countStroke.Parent = countdown

	return {
		Part = wall,
		CountdownLabel = countdown,
	}
end

local function setupStudioCommand(phase: StringValue, timeLeft: IntValue)
	if not RunService:IsStudio() then
		return
	end

	local function triggerShortcut()
		if phase.Value == "Active" and timeLeft.Value > 3 then
			timeLeft.Value = 3
		end
	end

	local function hookPlayer(player: Player)
		player.Chatted:Connect(function(msg: string)
			if string.lower(msg):match("^%s*/shower%s*$") then
				triggerShortcut()
			end
		end)
	end

	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end

	-- Also register a TextChatCommand so /shower works cleanly with modern TextChatService
	pcall(function()
		local commandsFolder = TextChatService:FindFirstChild("TextChatCommands") or TextChatService
		local old = commandsFolder:FindFirstChild("ShowerTestCommand")
		if old then
			old:Destroy()
		end
		local cmd = Instance.new("TextChatCommand")
		cmd.Name = "ShowerTestCommand"
		cmd.PrimaryAlias = "/shower"
		cmd.Parent = commandsFolder
		cmd.Triggered:Connect(function()
			triggerShortcut()
		end)
	end)
end

function DayCycle.Init()
	local state = ReplicatedStorage:FindFirstChild("GameState")
	if not state then
		state = Instance.new("Folder")
		state.Name = "GameState"
		state.Parent = ReplicatedStorage
	end

	-- Clean up legacy DayTimeLeft if present
	local legacy = state:FindFirstChild("DayTimeLeft")
	if legacy then
		legacy:Destroy()
	end

	local phase = ensureString(state, "Phase", "Active")
	local timeLeft = ensureInt(state, "TimeLeft", MeteorConfig.DAY_DURATION)
	local currentDay = ensureInt(state, "CurrentDay", 1)

	local impactRemote = Remotes.Get("MeteorImpact")

	setupStudioCommand(phase, timeLeft)

	task.spawn(function()
		MeteorSpawner.SpawnWave() -- Day 1 initial wave
		while true do
			task.wait(1)
			timeLeft.Value = math.max(timeLeft.Value - 1, 0)
			if timeLeft.Value <= 0 then
				-- Begin 10-second Meteor Shower event
				Mining.StopAll()
				Training.StopAll()
				teleportAll()

				local showerDuration = MeteorConfig.SHOWER_DURATION
				local barrier = createShowerBarrier(showerDuration)

				phase.Value = "Shower"
				timeLeft.Value = showerDuration

				MeteorSpawner.ClearAll()
				MeteorSpawner.SpawnShowerWave(SHOWER_SPREAD_SECONDS, function(pos: Vector3)
					impactRemote:FireAllClients(pos)
				end)

				while timeLeft.Value > 0 do
					barrier.CountdownLabel.Text = tostring(timeLeft.Value) .. "s"
					task.wait(1)
					timeLeft.Value = math.max(timeLeft.Value - 1, 0)
				end

				-- End Meteor Shower, open ravine, start next day
				if barrier.Part.Parent then
					barrier.Part:Destroy()
				end
				currentDay.Value += 1
				phase.Value = "Active"
				timeLeft.Value = MeteorConfig.DAY_DURATION
			end
		end
	end)
end

return DayCycle
