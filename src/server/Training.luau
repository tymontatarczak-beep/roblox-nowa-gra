--!strict
-- Server-side interactive training system:
-- ProximityPrompt activation (owner-only), locked facing-courtyard stance, 1.0s strike cadence,
-- Space/JumpRequest exit, and validated 2x speed purple boost (1.0s duration, >= 5s cooldown).
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PickaxeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickaxeConfig"))
local Remotes = require(script.Parent.Remotes)

local BASE_INTERVAL = 1.0
local BOOST_INTERVAL = 0.5
local BOOST_DURATION = 1.0
local BOOST_COOLDOWN = 5.0

local DEFAULT_WALK_SPEED = 16
local DEFAULT_JUMP_POWER = 50
local DEFAULT_JUMP_HEIGHT = 7.2
local MAX_PROMPT_DIST = 18

type Session = {
	Station: Model,
	Character: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	NextHitAt: number,
	BoostEndsAt: number,
	LastBoostAt: number,
	Highlight: Highlight?,
	DiedConn: RBXScriptConnection?,
}

local Training = {}

local sessions: { [Player]: Session } = {}

local function findStationFromPrompt(prompt: ProximityPrompt): Model?
	local stationsFolder = workspace:FindFirstChild("TrainingStations")
	if not stationsFolder then
		return nil
	end
	local current: Instance? = prompt.Parent
	while current and current ~= workspace do
		if current.Parent == stationsFolder and current:IsA("Model") then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function ensurePickaxeEquipped(player: Player, character: Model, humanoid: Humanoid)
	local equippedName = player:GetAttribute("EquippedPickaxe")
	local targetName = if type(equippedName) == "string" then equippedName else PickaxeConfig.Default

	-- Already holding the pickaxe
	local existing = character:FindFirstChild(targetName)
	if existing and existing:IsA("Tool") then
		return
	end
	if character:FindFirstChildOfClass("Tool") then
		return
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end
	local tool = backpack:FindFirstChild(targetName)
	if not (tool and tool:IsA("Tool")) then
		tool = backpack:FindFirstChildOfClass("Tool")
	end
	if tool and tool:IsA("Tool") then
		humanoid:EquipTool(tool)
	end
end

local function clearBoostHighlight(session: Session)
	if session.Highlight then
		if session.Highlight.Parent then
			session.Highlight:Destroy()
		end
		session.Highlight = nil
	end
end

local function applyBoostHighlight(session: Session)
	clearBoostHighlight(session)
	if not session.Character.Parent then
		return
	end
	local hl = Instance.new("Highlight")
	hl.Name = "TrainingBoostHighlight"
	hl.FillColor = Color3.fromRGB(185, 70, 255)
	hl.FillTransparency = 0.65
	hl.OutlineColor = Color3.fromRGB(235, 115, 255)
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = session.Character
	session.Highlight = hl
end

function Training.Stop(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil

	if session.DiedConn then
		session.DiedConn:Disconnect()
		session.DiedConn = nil
	end

	clearBoostHighlight(session)

	if session.Root.Parent then
		session.Root.Anchored = false
		session.Root.AssemblyLinearVelocity = Vector3.zero
		session.Root.AssemblyAngularVelocity = Vector3.zero
	end

	if session.Humanoid.Parent then
		session.Humanoid.WalkSpeed = DEFAULT_WALK_SPEED
		session.Humanoid.JumpPower = DEFAULT_JUMP_POWER
		session.Humanoid.JumpHeight = DEFAULT_JUMP_HEIGHT
		session.Humanoid.AutoRotate = true
	end

	if session.Station.Parent then
		session.Station:SetAttribute("IsInUse", false)
	end

	player:SetAttribute("IsTraining", false)
	player:SetAttribute("TrainingBoosted", false)
end

function Training.StopAll()
	local activePlayers: { Player } = {}
	for player in sessions do
		table.insert(activePlayers, player)
	end
	for _, player in activePlayers do
		Training.Stop(player)
	end
end

local function startTraining(player: Player, station: Model, hitRemote: RemoteEvent)
	if sessions[player] then
		return
	end
	if station:GetAttribute("OwnerUserId") ~= player.UserId then
		return
	end
	if station:GetAttribute("IsInUse") == true then
		return
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and humanoid and humanoid.Health > 0 and hrp and hrp:IsA("BasePart")) then
		return
	end

	local pad = station:FindFirstChild("TrainingPad")
	local boulder = station:FindFirstChild("Boulder")
	if not (pad and pad:IsA("BasePart") and boulder and boulder:IsA("BasePart")) then
		return
	end

	if (hrp.Position - boulder.Position).Magnitude > MAX_PROMPT_DIST then
		return
	end

	ensurePickaxeEquipped(player, character, humanoid)

	local standOffset = if humanoid.RigType == Enum.HumanoidRigType.R15
		then humanoid.HipHeight + hrp.Size.Y / 2
		else 3.0
	local standPos = Vector3.new(pad.Position.X, pad.Position.Y + pad.Size.Y / 2 + standOffset, pad.Position.Z)
	local lookTarget = Vector3.new(boulder.Position.X, standPos.Y, boulder.Position.Z)
	character:PivotTo(CFrame.lookAt(standPos, lookTarget))
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.Anchored = true

	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid.AutoRotate = false

	station:SetAttribute("IsInUse", true)
	player:SetAttribute("IsTraining", true)
	player:SetAttribute("TrainingBoosted", false)

	local now = os.clock()
	local session: Session = {
		Station = station,
		Character = character,
		Humanoid = humanoid,
		Root = hrp,
		NextHitAt = now + 0.75,
		BoostEndsAt = 0,
		LastBoostAt = 0,
		Highlight = nil,
		DiedConn = nil,
	}
	sessions[player] = session

	session.DiedConn = humanoid.Died:Connect(function()
		Training.Stop(player)
	end)

	task.spawn(function()
		while sessions[player] == session do
			task.wait(0.05)
			if sessions[player] ~= session then
				break
			end
			if not character.Parent or not hrp.Parent or humanoid.Health <= 0 or not station.Parent then
				Training.Stop(player)
				break
			end

			local t = os.clock()

			if session.BoostEndsAt > 0 and t >= session.BoostEndsAt then
				session.BoostEndsAt = 0
				clearBoostHighlight(session)
				player:SetAttribute("TrainingBoosted", false)
			end

			if t >= session.NextHitAt then
				local isBoosted = session.BoostEndsAt > t
				ensurePickaxeEquipped(player, character, humanoid)

				local leaderstats = player:FindFirstChild("leaderstats")
				local strength = leaderstats and leaderstats:FindFirstChild("Strength")
				local pickName = player:GetAttribute("EquippedPickaxe")
				local config = if type(pickName) == "string" then PickaxeConfig.ByName[pickName] else nil

				if strength and strength:IsA("NumberValue") and config then
					strength.Value += config.StrengthGain
					hitRemote:FireAllClients(player, config.StrengthGain, isBoosted, station)
				end

				session.NextHitAt = t + (if isBoosted then BOOST_INTERVAL else BASE_INTERVAL)
			end
		end
	end)
end

function Training.Init()
	local hitRemote = Remotes.Get("TrainingHit")
	local stopRemote = Remotes.Get("StopTraining")
	local boostRemote = Remotes.Get("TrainingBoost")

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name ~= "TrainPrompt" then
			return
		end
		local station = findStationFromPrompt(prompt)
		if not station then
			return
		end
		startTraining(player, station, hitRemote)
	end)

	stopRemote.OnServerEvent:Connect(function(player: Player)
		Training.Stop(player)
	end)

	boostRemote.OnServerEvent:Connect(function(player: Player)
		local session = sessions[player]
		if not session then
			return
		end
		local now = os.clock()
		if now - session.LastBoostAt < BOOST_COOLDOWN then
			return
		end
		session.LastBoostAt = now
		session.BoostEndsAt = now + BOOST_DURATION
		session.NextHitAt = math.min(session.NextHitAt, now + 0.15)
		player:SetAttribute("TrainingBoosted", true)
		applyBoostHighlight(session)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		Training.Stop(player)
	end)

	local function hookCharacterRemoving(player: Player)
		player.CharacterRemoving:Connect(function()
			Training.Stop(player)
		end)
	end

	Players.PlayerAdded:Connect(hookCharacterRemoving)
	for _, player in Players:GetPlayers() do
		hookCharacterRemoving(player)
	end
end

return Training
