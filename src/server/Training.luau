--!strict
-- Server-side interactive training system:
-- ProximityPrompt activation (owner-only), locked facing-courtyard stance, 1.0s strike cadence,
-- Space/JumpRequest exit, and validated 2x speed purple boost (1.0s duration, >= 5s cooldown).
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local SpeedConfig = require(Shared:WaitForChild("SpeedConfig"))
local TrainingConfig = require(Shared:WaitForChild("TrainingConfig"))
local PickaxeTool = require(script.Parent.PickaxeTool)
local Remotes = require(script.Parent.Remotes)

local BASE_INTERVAL = 1.0
local BOOST_INTERVAL = 0.5
local BOOST_DURATION = 1.0
local BOOST_COOLDOWN = 5.0

local DEFAULT_WALK_SPEED = SpeedConfig.BASE_WALK_SPEED
local DEFAULT_JUMP_POWER = 50
local DEFAULT_JUMP_HEIGHT = 7.2
local MAX_PROMPT_DIST = 18

type Session = {
	Station: Model,
	Character: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	ExitCFrame: CFrame,
	NextHitAt: number,
	BoostEndsAt: number,
	LastBoostAt: number,
	Highlight: Highlight?,
	DiedConn: RBXScriptConnection?,
	JumpConn: RBXScriptConnection?,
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

local function getPadTopY(pad: BasePart): number
	if pad:IsA("Part") and pad.Shape == Enum.PartType.Cylinder then
		return pad.Position.Y + pad.Size.X / 2
	end
	return pad.Position.Y + pad.Size.Y / 2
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

function Training.Stop(player: Player, force: boolean?)
	if not force and player:GetAttribute("TutorialFrozen") == true then
		return
	end
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil

	if session.DiedConn then
		session.DiedConn:Disconnect()
		session.DiedConn = nil
	end
	if session.JumpConn then
		session.JumpConn:Disconnect()
		session.JumpConn = nil
	end

	clearBoostHighlight(session)

	if session.Root.Parent then
		if session.Character.Parent and session.Humanoid.Parent and session.Humanoid.Health > 0 then
			session.Character:PivotTo(session.ExitCFrame)
		end
		session.Root.AssemblyLinearVelocity = Vector3.zero
		session.Root.AssemblyAngularVelocity = Vector3.zero
		session.Root.Anchored = false
	end

	if session.Humanoid.Parent then
		session.Humanoid.WalkSpeed = SpeedConfig.GetEffectiveWalkSpeed(player)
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
	if station:GetAttribute("IsInUse") == true or station:GetAttribute("IsUpgrading") == true then
		return
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and humanoid and humanoid.Health > 0 and hrp and hrp:IsA("BasePart")) then
		return
	end

	local treadmill = station:FindFirstChild("TreadmillModel")
	local belt = (treadmill and treadmill:FindFirstChild("Belt")) or station:FindFirstChild("TrainingPad")
	local console = (treadmill and treadmill:FindFirstChild("Console")) or station:FindFirstChild("Boulder")
	if not (belt and belt:IsA("BasePart") and console and console:IsA("BasePart")) then
		return
	end

	if (hrp.Position - belt.Position).Magnitude > MAX_PROMPT_DIST then
		return
	end

	PickaxeTool.EnsureEquipped(player)

	local standOffset = if humanoid.RigType == Enum.HumanoidRigType.R15
		then humanoid.HipHeight + hrp.Size.Y / 2
		else 3.0
	local beltTopY = getPadTopY(belt)
	local standPos = Vector3.new(belt.Position.X, beltTopY + standOffset, belt.Position.Z)
	local lookTarget = Vector3.new(console.Position.X, standPos.Y, console.Position.Z)
	if (lookTarget - standPos).Magnitude < 0.05 then
		lookTarget = standPos + belt.CFrame.LookVector * 4
	end

	-- Compute a safe step-off CFrame right beside/behind the treadmill for clean exit on Mobile & PC
	local forwardDir = (lookTarget - standPos).Unit
	local flatFromBelt = Vector3.new(hrp.Position.X - belt.Position.X, 0, hrp.Position.Z - belt.Position.Z)
	local exitDir = if flatFromBelt.Magnitude >= 2.2 then flatFromBelt.Unit else -forwardDir
	local exitDist = math.max(belt.Size.X, belt.Size.Z) * 0.5 + 3.2
	local floorStandY = (belt.Position.Y - belt.Size.Y * 0.5) + standOffset + 0.15
	local exitPos = Vector3.new(
		belt.Position.X + exitDir.X * exitDist,
		floorStandY,
		belt.Position.Z + exitDir.Z * exitDist
	)
	local exitCFrame = CFrame.lookAt(exitPos, exitPos + exitDir)

	character:PivotTo(CFrame.lookAt(standPos, lookTarget))
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.Anchored = true

	-- Keep JumpPower & JumpHeight intact so Roblox's mobile TouchJump button stays visible and active!
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = DEFAULT_JUMP_POWER
	humanoid.JumpHeight = DEFAULT_JUMP_HEIGHT
	humanoid.AutoRotate = false
	humanoid.Jump = false

	station:SetAttribute("IsInUse", true)
	player:SetAttribute("IsTraining", true)
	player:SetAttribute("TrainingBoosted", false)

	local now = os.clock()
	local session: Session = {
		Station = station,
		Character = character,
		Humanoid = humanoid,
		Root = hrp,
		ExitCFrame = exitCFrame,
		NextHitAt = now + 0.75,
		BoostEndsAt = 0,
		LastBoostAt = 0,
		Highlight = nil,
		DiedConn = nil,
		JumpConn = nil,
	}
	sessions[player] = session

	session.DiedConn = humanoid.Died:Connect(function()
		Training.Stop(player, true)
	end)

	-- Server-side fallback: if Humanoid.Jump flips true (e.g. mobile TouchJump), immediately exit treadmill
	session.JumpConn = humanoid:GetPropertyChangedSignal("Jump"):Connect(function()
		if humanoid.Jump and sessions[player] == session then
			Training.Stop(player, false)
		end
	end)

	task.spawn(function()
		while sessions[player] == session do
			task.wait(0.05)
			if sessions[player] ~= session then
				break
			end
			if not character.Parent or not hrp.Parent or humanoid.Health <= 0 or not station.Parent then
				Training.Stop(player, true)
				break
			end

			local t = os.clock()

			-- Pause training auto-hits while the tutorial freeze prompt is waiting for the player's click
			if player:GetAttribute("TutorialFrozen") == true then
				session.NextHitAt = t + 0.35
				continue
			end

			if session.BoostEndsAt > 0 and t >= session.BoostEndsAt then
				session.BoostEndsAt = 0
				clearBoostHighlight(session)
				player:SetAttribute("TrainingBoosted", false)
			end

			if t >= session.NextHitAt then
				local isBoosted = session.BoostEndsAt > t
				PickaxeTool.EnsureEquipped(player)

				local leaderstats = player:FindFirstChild("leaderstats")
				local strength = leaderstats and leaderstats:FindFirstChild("Strength")
				local rawMult = player:GetAttribute("PickaxeStrengthMult")
				local mult = if type(rawMult) == "number" and rawMult > 0
					then rawMult
					else PickaxeConfig.GetOrDefault(player:GetAttribute("EquippedPickaxeId") :: any).StrengthMult
				local rawLevel = player:GetAttribute("TrainingLevel")
				local level = if type(rawLevel) == "number" then rawLevel else 1
				local baseGain = TrainingConfig.Get(level).BaseGain
				local rawShopMult = player:GetAttribute("ShopStrengthMult")
				local shopMult = if type(rawShopMult) == "number" and rawShopMult >= 1 then rawShopMult else 1
				local potionStrengthMult = if player:GetAttribute("PotionStrengthActive") == true then 2 else 1
				local gain = math.floor(baseGain * mult * shopMult * potionStrengthMult + 0.5)

				if strength and strength:IsA("NumberValue") and gain > 0 then
					strength.Value += gain
					hitRemote:FireAllClients(player, gain, isBoosted, station)
				end

				session.NextHitAt = t + (if isBoosted then BOOST_INTERVAL else BASE_INTERVAL)
			end
		end
	end)
end

-- Allows the Tutorial to grant the exact same 2x purple boost without cooldown restriction
function Training.TriggerTutorialBoost(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	local now = os.clock()
	session.LastBoostAt = now
	session.BoostEndsAt = now + BOOST_DURATION * 2.0
	session.NextHitAt = math.min(session.NextHitAt, now + 0.15)
	player:SetAttribute("TrainingBoosted", true)
	applyBoostHighlight(session)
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
		Training.Stop(player, true)
	end)

	local function hookCharacterRemoving(player: Player)
		player.CharacterRemoving:Connect(function()
			Training.Stop(player, true)
		end)
	end

	Players.PlayerAdded:Connect(hookCharacterRemoving)
	for _, player in Players:GetPlayers() do
		hookCharacterRemoving(player)
	end
end

return Training
