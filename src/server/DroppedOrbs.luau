--!strict
-- Server-authoritative Dropped Orbs on the ground:
-- 1) Spawns physical-hopped Orbs when a meteor breaks or when slapped out of another player's hands.
-- 2) Every ground Orb has a ProximityPrompt with HoldDuration = 1 (full 1-second Hold E to pick up),
--    allowing rivals to run in and slap the player before they finish picking it up!
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))
local CoreInventory = require(script.Parent.CoreInventory)
local MeteorVisuals = require(script.Parent.MeteorVisuals)
local Remotes = require(script.Parent.Remotes)
local RockCarry = require(script.Parent.RockCarry)

local PROMPT_NAME = "PickupOrbPrompt"
local HOLD_DURATION = 1.0 -- Full 1 second Hold E to pick up
local MAX_ACTIVATION_DIST = 12
local DESPAWN_SECONDS = 90
local HOP_DURATION = 0.45
local GROUND_ORB_SCALE = 0.85

type GroundOrbEntry = {
	Model: Model,
	Zone: number,
	MeteorId: number,
	Size: number,
	SizeLevel: number,
	Claimed: boolean,
}

local DroppedOrbs = {}

local rng = Random.new()
local container: Folder? = nil
local entriesByModel: { [Model]: GroundOrbEntry } = {}
local lastNoticeByPlayer: { [Player]: number } = {}
local initialized = false

local noticeRemote: RemoteEvent? = nil

local function getContainer(): Folder
	if container and container.Parent then
		return container
	end
	local existing = workspace:FindFirstChild("DroppedOrbs")
	if existing and existing:IsA("Folder") then
		container = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "DroppedOrbs"
	folder.Parent = workspace
	container = folder
	return folder
end

local function findFloorY(x: number, startY: number, z: number, fallbackY: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excludeList: { Instance } = {}
	local c = getContainer()
	table.insert(excludeList, c)
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(excludeList, p.Character)
		end
	end
	params.FilterDescendantsInstances = excludeList

	local result = workspace:Raycast(Vector3.new(x, startY + 6, z), Vector3.new(0, -60, 0), params)
	if result then
		return result.Position.Y
	end
	return fallbackY
end

local function sendNoticeThrottled(player: Player, msg: string)
	if not noticeRemote or not player.Parent then
		return
	end
	local now = os.clock()
	if (now - (lastNoticeByPlayer[player] or 0)) < 1.2 then
		return
	end
	lastNoticeByPlayer[player] = now
	noticeRemote:FireClient(player, msg)
end

-- Spawns a dropped Orb on the ground with a short parabolic hop and a 1-second Hold E ProximityPrompt.
function DroppedOrbs.Spawn(
	originPos: Vector3,
	zone: number,
	meteorId: number,
	size: number,
	sizeLevel: number,
	fallbackGroundY: number?,
	hopDir: Vector3?
): Model?
	local effectiveSizeLevel = ZoneConfig.ClampSize(sizeLevel)
	local carryScale = ZoneConfig.GetCarryVisualScale(effectiveSizeLevel)
	local model = MeteorVisuals.BuildCore(zone, meteorId, GROUND_ORB_SCALE * carryScale, true)
	if not model or not model.PrimaryPart then
		return nil
	end

	model.Name = "DroppedOrb"
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = (desc == model.PrimaryPart)
		end
	end

	local primary = model.PrimaryPart
	local _, bbSize = model:GetBoundingBox()
	local halfH = math.max(0.7, bbSize.Y * 0.5)

	-- Pick a short random hop landing spot so the Orb visibly pops onto the ground
	local dir = if hopDir and hopDir.Magnitude > 0.05
		then Vector3.new(hopDir.X, 0, hopDir.Z).Unit
		else Vector3.new(math.cos(rng:NextNumber(0, math.pi * 2)), 0, math.sin(rng:NextNumber(0, math.pi * 2)))
	local hopDist = rng:NextNumber(2.8, 5.2)
	local landX = originPos.X + dir.X * hopDist
	local landZ = originPos.Z + dir.Z * hopDist
	local floorY = findFloorY(landX, originPos.Y, landZ, fallbackGroundY or (originPos.Y - 2.5))
	local landPos = Vector3.new(landX, floorY + halfH + 0.15, landZ)
	local startPos = Vector3.new(originPos.X, math.max(originPos.Y, floorY + halfH + 0.5), originPos.Z)

	-- Crisp rarity highlight so dropped Orbs pop visually on the ground
	local cfg = MeteorConfig.Get(zone, meteorId)
	local rarityColor = if cfg then MeteorConfig.GetRarityColor(cfg.Rarity) else Color3.fromRGB(255, 224, 72)
	local hl = Instance.new("Highlight")
	hl.Name = "GroundOrbHighlight"
	hl.Adornee = model
	hl.FillColor = rarityColor
	hl.FillTransparency = 0.78
	hl.OutlineColor = Color3.new(1, 1, 1)
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = model

	-- 1-second Hold ProximityPrompt (PC: E, Gamepad: ButtonX, Mobile: ClickablePrompt touch-hold)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "Pick Up"
	prompt.ObjectText = "Orb"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.ClickablePrompt = true
	prompt.HoldDuration = HOLD_DURATION
	prompt.MaxActivationDistance = MAX_ACTIVATION_DIST
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false -- Enabled right as the hop lands
	prompt.Parent = primary

	model:SetAttribute("Zone", zone)
	model:SetAttribute("MeteorId", meteorId)
	model:SetAttribute("SizeLevel", effectiveSizeLevel)
	model:PivotTo(CFrame.new(startPos))
	model.Parent = getContainer()

	local entry: GroundOrbEntry = {
		Model = model,
		Zone = zone,
		MeteorId = meteorId,
		Size = size,
		SizeLevel = effectiveSizeLevel,
		Claimed = false,
	}
	entriesByModel[model] = entry

	-- Parabolic hop animation into the landing spot
	local hopHeight = rng:NextNumber(3.4, 5.2)
	local spinSpeed = rng:NextNumber(3.5, 6.0)
	local startTime = os.clock()
	local hopConn: RBXScriptConnection? = nil
	hopConn = RunService.Heartbeat:Connect(function()
		if not model.Parent or entry.Claimed then
			if hopConn then
				hopConn:Disconnect()
				hopConn = nil
			end
			return
		end
		local alpha = math.clamp((os.clock() - startTime) / HOP_DURATION, 0, 1)
		local pos = startPos:Lerp(landPos, alpha) + Vector3.new(0, 4 * hopHeight * alpha * (1 - alpha), 0)
		local yaw = alpha * spinSpeed
		model:PivotTo(CFrame.new(pos) * CFrame.Angles(0, yaw, 0))
		if alpha >= 1 then
			if hopConn then
				hopConn:Disconnect()
				hopConn = nil
			end
			model:PivotTo(CFrame.new(landPos))
			if prompt.Parent then
				prompt.Enabled = true
			end
		end
	end)

	-- Auto-despawn after DESPAWN_SECONDS if nobody picks it up
	task.delay(DESPAWN_SECONDS, function()
		if entriesByModel[model] == entry and not entry.Claimed then
			entriesByModel[model] = nil
			if model.Parent then
				model:Destroy()
			end
		end
	end)

	return model
end

function DroppedOrbs.ClearAll()
	for model in entriesByModel do
		if model.Parent then
			model:Destroy()
		end
	end
	table.clear(entriesByModel)
end

local function handlePromptTriggered(prompt: ProximityPrompt, player: Player)
	if prompt.Name ~= PROMPT_NAME then
		return
	end
	local model = prompt.Parent and prompt.Parent.Parent
	if not (model and model:IsA("Model")) then
		return
	end
	local entry = entriesByModel[model]
	if not entry or entry.Claimed or not model.Parent then
		return
	end

	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (hrp and hrp:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return
	end

	local orbPos = if model.PrimaryPart then model.PrimaryPart.Position else model:GetPivot().Position
	if (hrp.Position - orbPos).Magnitude > (MAX_ACTIVATION_DIST + 5) then
		return
	end

	if RockCarry.IsCarrying(player) then
		sendNoticeThrottled(player, '🙌 Hands full! <font color="#FFD43B">Take this Orb to base</font> first! 🏠')
		return
	end

	if CoreInventory.IsFull(player, "Core") then
		sendNoticeThrottled(player, CoreInventory.GetFullMessage("Core"))
		return
	end

	entry.Claimed = true
	entriesByModel[model] = nil
	prompt.Enabled = false

	local given = RockCarry.Give(player, entry.Zone, entry.MeteorId, entry.Size, entry.SizeLevel)
	if given then
		model:Destroy()
	else
		-- Restore if Give unexpectedly failed
		entry.Claimed = false
		entriesByModel[model] = entry
		prompt.Enabled = true
	end
end

function DroppedOrbs.Init()
	if initialized then
		return
	end
	initialized = true

	noticeRemote = Remotes.Get("Notice")
	getContainer()

	ProximityPromptService.PromptTriggered:Connect(handlePromptTriggered)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastNoticeByPlayer[player] = nil
	end)
end

return DroppedOrbs
