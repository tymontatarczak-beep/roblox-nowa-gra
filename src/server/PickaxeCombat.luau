--!strict
-- Server-authoritative PvP Hammer Slap / Knockback & Orb-Drop system:
-- 1) Pickaxes CANNOT hit or knock back players (Pickaxes are strictly for mining meteors & training).
-- 2) Only an equipped Hammer Tool (`IsHammer` / `HammerTier`) can hit and knock back nearby players.
-- 3) Knockback scales with the attacker's equipped Hammer tier (`EquippedHammerTier`, 0..5):
--      Tier 0 (Starter Hammer):  26 (base, 1.00x)
--      Tier 1 (Meadow Hammer):   33 (+25%)
--      Tier 2 (Desert Hammer):   39 (+50%)
--      Tier 3 (Frost Hammer):    47 (+80%)
--      Tier 4 (Volcano Hammer):  56 (+115%)
--      Tier 5 (Cosmic Hammer):   66 (+155%) — huge Cosmic knockback + candy particle burst!
-- 4) Whenever a player is hit/knocked back by a Hammer, they ALWAYS lose the Orb they are currently
--    holding in their hand (whether carried overhead via RockCarry or held in hand from the hotbar via HeldItem),
--    dropping it onto the ground with a physical hop & 1s Hold E ProximityPrompt.
-- 5) All hit validation (equipped Hammer check, distance check, server cooldown, knockback & Orb drop)
--    runs authoritatively on the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GobblerIndexConfig = require(Shared:WaitForChild("GobblerIndexConfig"))
local CoreInventory = require(script.Parent.CoreInventory)
local DroppedOrbs = require(script.Parent.DroppedOrbs)
local HeldItem = require(script.Parent.HeldItem)
local Remotes = require(script.Parent.Remotes)
local RockCarry = require(script.Parent.RockCarry)

local SLAP_COOLDOWN = 1.0
local MAX_SLAP_RANGE = 12.0
local PLOT_SAFE_MARGIN = 2.0

local PickaxeCombat = {}

local lastSlapAt: { [Player]: number } = {}
local initialized = false

local slapHitRemote: RemoteEvent? = nil
local noticeRemote: RemoteEvent? = nil

-- Player bases/plots (Plot_1..Plot_6) remain protected so players incubating/hatching inside their base fence cannot be griefed,
-- while anywhere outside player bases (including the courtyard and all mining zones) allows Hammer PvP & testing!
local function isPositionInsidePlayerPlot(pos: Vector3): boolean
	local plotsFolder = workspace:FindFirstChild("PlotSpawns")
	if plotsFolder then
		for _, plot in plotsFolder:GetChildren() do
			if plot:IsA("Model") then
				local base = plot.PrimaryPart or plot:FindFirstChild("Base")
				if base and base:IsA("BasePart") then
					local halfX = base.Size.X * 0.5
					local halfZ = base.Size.Z * 0.5
					local cf = base.CFrame
					local c1 = cf:PointToWorldSpace(Vector3.new(-halfX, 0, -halfZ))
					local c2 = cf:PointToWorldSpace(Vector3.new(halfX, 0, -halfZ))
					local c3 = cf:PointToWorldSpace(Vector3.new(-halfX, 0, halfZ))
					local c4 = cf:PointToWorldSpace(Vector3.new(halfX, 0, halfZ))
					local minX = math.min(c1.X, c2.X, c3.X, c4.X) - PLOT_SAFE_MARGIN
					local maxX = math.max(c1.X, c2.X, c3.X, c4.X) + PLOT_SAFE_MARGIN
					local minZ = math.min(c1.Z, c2.Z, c3.Z, c4.Z) - PLOT_SAFE_MARGIN
					local maxZ = math.max(c1.Z, c2.Z, c3.Z, c4.Z) + PLOT_SAFE_MARGIN
					if pos.X >= minX and pos.X <= maxX and pos.Z >= minZ and pos.Z <= maxZ then
						return true
					end
				end
			end
		end
	end
	return false
end

-- Returns true ONLY if the player currently has a Hammer Tool equipped in their Character (never a Pickaxe!).
local function getEquippedHammerTool(player: Player): Tool?
	local character = player.Character
	if not character then
		return nil
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and (child:GetAttribute("HammerTier") ~= nil or child:GetAttribute("IsHammer") == true) then
			return child
		end
	end
	return nil
end

local function getHammerTier(player: Player, hammerTool: Tool?): number
	if hammerTool then
		local toolTier = hammerTool:GetAttribute("HammerTier")
		if type(toolTier) == "number" then
			return math.clamp(math.floor(toolTier), 0, 5)
		end
	end
	local raw = player:GetAttribute("EquippedHammerTier")
	if type(raw) == "number" then
		return math.clamp(math.floor(raw), 0, 5)
	end
	local legacy = player:GetAttribute("IndexPickaxeAuraZone")
	if type(legacy) == "number" then
		return math.clamp(math.floor(legacy), 0, 5)
	end
	return 0
end

function PickaxeCombat.GetKnockbackForce(hammerTier: number): number
	local spec = GobblerIndexConfig.GetHammerOrDefault(hammerTier)
	return spec.KnockbackForce
end

-- Always knocks loose any Orb the victim is currently holding in their hands (overhead CarriedRock or hotbar HeldItem Core).
local function dropVictimHeldOrb(victim: Player, victimPos: Vector3, knockDir: Vector3): boolean
	-- Case 1: Overhead carried meteor Orb (RockCarry)
	if RockCarry.IsCarrying(victim) then
		local zone = victim:GetAttribute("CarriedRockZone")
		local meteorId = victim:GetAttribute("CarriedRockId")
		local size = victim:GetAttribute("CarriedRockSize")
		local sizeLevel = victim:GetAttribute("CarriedRockSizeLevel")
		RockCarry.Clear(victim)
		if type(zone) == "number" and type(meteorId) == "number" then
			local effSize = if type(size) == "number" then size else 1
			local effLevel = if type(sizeLevel) == "number" then sizeLevel else 1
			DroppedOrbs.Spawn(
				victimPos + Vector3.new(0, 2.5, 0),
				zone,
				meteorId,
				effSize,
				effLevel,
				victimPos.Y - 3,
				knockDir
			)
			return true
		end
		return false
	end

	-- Case 2: Holding an Orb ("Core") in hands from hotbar / backpack (HeldItem)
	local heldId = HeldItem.GetHeldItemId(victim)
	if type(heldId) ~= "string" or heldId == "" then
		local attrHeld = victim:GetAttribute("HeldHotbarItemId")
		if type(attrHeld) == "string" and attrHeld ~= "" then
			heldId = attrHeld
		end
	end

	if heldId then
		local item = CoreInventory.GetById(victim, heldId)
		if item and item.ItemKind == "Core" then
			local removed = CoreInventory.RemoveBatchByIds(victim, { heldId }, "Core")
			if #removed > 0 then
				HeldItem.Clear(victim)
				local dropped = removed[1]
				DroppedOrbs.Spawn(
					victimPos + Vector3.new(0, 1.8, 0),
					dropped.ZoneIndex,
					dropped.MeteorId,
					1,
					dropped.SizeLevel,
					victimPos.Y - 3,
					knockDir
				)
				return true
			end
		end
	end

	return false
end

local function findNearestValidVictim(attacker: Player, attackerHrp: BasePart, requestedTarget: any): (Player?, BasePart?)
	local candidates: { Player } = {}
	if typeof(requestedTarget) == "Instance" and requestedTarget:IsA("Player") and requestedTarget ~= attacker then
		table.insert(candidates, requestedTarget)
	end
	for _, p in Players:GetPlayers() do
		if p ~= attacker and p ~= requestedTarget then
			table.insert(candidates, p)
		end
	end

	local bestPlayer: Player? = nil
	local bestHrp: BasePart? = nil
	local bestDist = MAX_SLAP_RANGE

	for _, target in candidates do
		local char = target.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hrp:IsA("BasePart") and hum and hum.Health > 0 then
			if target:GetAttribute("IsTraining") == true or target:GetAttribute("TutorialFrozen") == true then
				continue
			end
			local dist = (hrp.Position - attackerHrp.Position).Magnitude
			if dist <= bestDist then
				bestDist = dist
				bestPlayer = target
				bestHrp = hrp
			end
		end
	end

	return bestPlayer, bestHrp
end

local function handleHammerHitRequest(attacker: Player, requestedTarget: any)
	if not attacker.Parent then
		return
	end
	if
		attacker:GetAttribute("IsTraining") == true
		or attacker:GetAttribute("TutorialFrozen") == true
		or RockCarry.IsCarrying(attacker)
	then
		return
	end

	-- Strict weapon check: ONLY a Hammer Tool can hit players (Pickaxes are rejected!)
	local hammerTool = getEquippedHammerTool(attacker)
	if not hammerTool then
		return
	end

	local now = os.clock()
	if (now - (lastSlapAt[attacker] or 0)) < SLAP_COOLDOWN then
		return
	end

	local attackerChar = attacker.Character
	local attackerHrp = attackerChar and attackerChar:FindFirstChild("HumanoidRootPart")
	local attackerHum = attackerChar and attackerChar:FindFirstChildOfClass("Humanoid")
	if not (attackerHrp and attackerHrp:IsA("BasePart") and attackerHum and attackerHum.Health > 0) then
		return
	end

	-- Players inside an active plot fence cannot attack or be attacked
	if isPositionInsidePlayerPlot(attackerHrp.Position) then
		return
	end

	local victim, victimHrp = findNearestValidVictim(attacker, attackerHrp, requestedTarget)
	if not (victim and victimHrp) then
		return
	end

	if isPositionInsidePlayerPlot(victimHrp.Position) then
		return
	end

	lastSlapAt[attacker] = now

	-- Compute knockback vector scaled by attacker's equipped Hammer tier
	local hammerTier = getHammerTier(attacker, hammerTool)
	local hammerSpec = GobblerIndexConfig.GetHammerOrDefault(hammerTier)
	local force = hammerSpec.KnockbackForce
	local flatDelta = Vector3.new(victimHrp.Position.X - attackerHrp.Position.X, 0, victimHrp.Position.Z - attackerHrp.Position.Z)
	local dir = if flatDelta.Magnitude > 0.05 then flatDelta.Unit else attackerHrp.CFrame.LookVector
	local upBoost = math.clamp(force * 0.36, 12, 22)
	local knockbackVel = Vector3.new(dir.X * force, upBoost, dir.Z * force)

	-- Apply server-side impulse fallback as well as client impulse so knockback works even on idle/unfocused test clients
	local victimHum = victim.Character and victim.Character:FindFirstChildOfClass("Humanoid")
	if victimHum and victimHum.Health > 0 then
		victimHum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
	victimHrp.AssemblyLinearVelocity = knockbackVel

	-- ALWAYS drop the Orb the victim is currently holding in hand
	local droppedOrb = dropVictimHeldOrb(victim, victimHrp.Position, dir)

	local primaryColor = hammerSpec.PrimaryColor
	local secondaryColor = hammerSpec.SecondaryColor

	if slapHitRemote then
		slapHitRemote:FireAllClients(attacker, victim, knockbackVel, hammerTier, primaryColor, secondaryColor, droppedOrb)
	end

	if droppedOrb and noticeRemote then
		noticeRemote:FireClient(
			victim,
			string.format('🔨💥 <font color="#FF6B6B">%s</font> smashed your <font color="#FFD43B">Orb</font> out of your hands!', attacker.DisplayName)
		)
		noticeRemote:FireClient(
			attacker,
			string.format('🔨 Knocked <font color="#FFD43B">%s\'s Orb</font> loose! Hold <font color="#52FF7A">E</font> to grab it!', victim.DisplayName)
		)
	end
end

function PickaxeCombat.Init()
	if initialized then
		return
	end
	initialized = true

	local slapReqRemote = Remotes.Get("PickaxeSlapRequest")
	local hammerReqRemote = Remotes.Get("HammerSlapRequest")
	slapHitRemote = Remotes.Get("PickaxeSlapHit")
	noticeRemote = Remotes.Get("Notice")

	slapReqRemote.OnServerEvent:Connect(handleHammerHitRequest)
	hammerReqRemote.OnServerEvent:Connect(handleHammerHitRequest)

	Players.PlayerRemoving:Connect(function(player: Player)
		lastSlapAt[player] = nil
	end)
end

return PickaxeCombat
