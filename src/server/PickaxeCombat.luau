--!strict
-- Server-authoritative Pickaxe Slap / PvP Knockback system:
-- 1) Players outside Safe Zones (SpawnZone & all Plot_1..Plot_6 bases) can slap nearby players with their Pickaxe.
-- 2) Knockback scales with the attacker's equipped Gobbler Index Pickaxe Aura (`IndexPickaxeAuraZone`):
--      No aura (0):  25 (base, 1.0x)
--      Zone 1 Aura: +10% (27.5)
--      Zone 2 Aura: +20% (30.0)
--      Zone 3 Aura: +35% (33.75)
--      Zone 4 Aura: +50% (37.5)
--      Zone 5 Aura: +65% (41.25) — controlled Cosmic knockback + aura-colored particle burst!
-- 3) If the slapped victim is carrying a regular Orb (excludes Robux Magic Orbs & Tutorial Orbs),
--    the Orb drops onto the ground with a physical hop & 1s Hold E ProximityPrompt.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GobblerIndexConfig = require(Shared:WaitForChild("GobblerIndexConfig"))
local CoreInventory = require(script.Parent.CoreInventory)
local DroppedOrbs = require(script.Parent.DroppedOrbs)
local HeldItem = require(script.Parent.HeldItem)
local Remotes = require(script.Parent.Remotes)
local RockCarry = require(script.Parent.RockCarry)

local SLAP_COOLDOWN = 1.5
local MAX_SLAP_RANGE = 11.5
local BASE_KNOCKBACK = 25
local PLOT_SAFE_MARGIN = 2.0

local AURA_KNOCKBACK_MULT: { [number]: number } = {
	[0] = 1.00, -- Base (25)
	[1] = 1.10, -- Zone 1 Aura (+10% -> 27.5)
	[2] = 1.20, -- Zone 2 Aura (+20% -> 30.0)
	[3] = 1.35, -- Zone 3 Aura (+35% -> 33.75)
	[4] = 1.50, -- Zone 4 Aura (+50% -> 37.5)
	[5] = 1.65, -- Zone 5 Cosmic Aura (+65% -> 41.25)
}

local PickaxeCombat = {}

local lastSlapAt: { [Player]: number } = {}
local initialized = false

local slapHitRemote: RemoteEvent? = nil
local noticeRemote: RemoteEvent? = nil

local function isPositionInSafeZone(pos: Vector3): boolean
	-- 1) SpawnZone bounds (covers spawn courtyard & bases)
	local spawnFolder = workspace:FindFirstChild("SpawnZone")
	if spawnFolder then
		local minX = spawnFolder:GetAttribute("MinX")
		local maxX = spawnFolder:GetAttribute("MaxX")
		local minZ = spawnFolder:GetAttribute("MinZ")
		local maxZ = spawnFolder:GetAttribute("MaxZ")
		if type(minX) == "number" and type(maxX) == "number" and type(minZ) == "number" and type(maxZ) == "number" then
			if pos.X >= minX and pos.X <= maxX and pos.Z >= minZ and pos.Z <= maxZ then
				return true
			end
		end
	end

	-- 2) Every player Plot_1..Plot_6 bounding box (safe zone even if lengthened via Base Upgrades)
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

local function hasPickaxeEquipped(player: Player): boolean
	local character = player.Character
	if not character then
		return false
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("PickaxeId") ~= nil then
			return true
		end
	end
	return false
end

local function getAuraZone(player: Player): number
	local raw = player:GetAttribute("IndexPickaxeAuraZone")
	if type(raw) == "number" and raw >= 1 then
		return math.clamp(math.floor(raw), 1, 5)
	end
	return 0
end

function PickaxeCombat.GetKnockbackForce(auraZone: number): number
	local mult = AURA_KNOCKBACK_MULT[auraZone] or 1.0
	return BASE_KNOCKBACK * mult
end

local function tryDropVictimOrb(victim: Player, victimPos: Vector3, knockDir: Vector3): boolean
	-- Case 1: Overhead carried meteor Orb (always a regular world meteor Orb)
	if RockCarry.IsCarrying(victim) then
		local zone = victim:GetAttribute("CarriedRockZone")
		local meteorId = victim:GetAttribute("CarriedRockId")
		local size = victim:GetAttribute("CarriedRockSize")
		local sizeLevel = victim:GetAttribute("CarriedRockSizeLevel")
		RockCarry.Clear(victim)
		if type(zone) == "number" and type(meteorId) == "number" then
			local effSize = if type(size) == "number" then size else 1
			local effLevel = if type(sizeLevel) == "number" then sizeLevel else 1
			DroppedOrbs.Spawn(victimPos + Vector3.new(0, 2.5, 0), zone, meteorId, effSize, effLevel, victimPos.Y - 3, knockDir)
			return true
		end
		return false
	end

	-- Case 2: Holding a regular Orb in hands from hotbar (never drop Robux Magic Orbs or Tutorial Orbs!)
	local heldId = HeldItem.GetHeldItemId(victim)
	if heldId and victim:GetAttribute("TutorialActive") ~= true then
		local item = CoreInventory.GetById(victim, heldId)
		if item and item.ItemKind == "Core" and item.MeteorType ~= "MagicOrb" then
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
	else
		for _, p in Players:GetPlayers() do
			if p ~= attacker then
				table.insert(candidates, p)
			end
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

local function handleSlapRequest(attacker: Player, requestedTarget: any)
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
	if not hasPickaxeEquipped(attacker) then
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

	-- Safe Zone check for attacker
	if isPositionInSafeZone(attackerHrp.Position) then
		return
	end

	local victim, victimHrp = findNearestValidVictim(attacker, attackerHrp, requestedTarget)
	if not (victim and victimHrp) then
		return
	end

	-- Safe Zone check for victim (bases/plots are 100% Safe Zones!)
	if isPositionInSafeZone(victimHrp.Position) then
		return
	end

	lastSlapAt[attacker] = now

	-- Compute knockback vector scaled by attacker's Gobbler Index Pickaxe Aura
	local auraZone = getAuraZone(attacker)
	local force = PickaxeCombat.GetKnockbackForce(auraZone)
	local flatDelta = Vector3.new(victimHrp.Position.X - attackerHrp.Position.X, 0, victimHrp.Position.Z - attackerHrp.Position.Z)
	local dir = if flatDelta.Magnitude > 0.05 then flatDelta.Unit else attackerHrp.CFrame.LookVector
	local upBoost = math.clamp(force * 0.35, 11, 18)
	local knockbackVel = Vector3.new(dir.X * force, upBoost, dir.Z * force)

	-- Drop carried regular Orb if victim was holding one
	local droppedOrb = tryDropVictimOrb(victim, victimHrp.Position, dir)

	-- Resolve aura colors for hit particle burst
	local auraSpec = if auraZone > 0 then GobblerIndexConfig.GetPickaxeAura(auraZone) else nil
	local primaryColor = if auraSpec then auraSpec.PrimaryColor else Color3.fromRGB(255, 224, 120)
	local secondaryColor = if auraSpec then auraSpec.SecondaryColor else Color3.fromRGB(255, 255, 255)

	if slapHitRemote then
		slapHitRemote:FireAllClients(attacker, victim, knockbackVel, auraZone, primaryColor, secondaryColor, droppedOrb)
	end

	if droppedOrb and noticeRemote then
		noticeRemote:FireClient(
			victim,
			string.format('💥 <font color="#FF6B6B">%s</font> knocked your <font color="#FFD43B">Orb</font> to the ground!', attacker.DisplayName)
		)
		noticeRemote:FireClient(
			attacker,
			string.format('⛏️ Knocked <font color="#FFD43B">%s\'s Orb</font> loose! Hold <font color="#52FF7A">E</font> to grab it!', victim.DisplayName)
		)
	end
end

function PickaxeCombat.Init()
	if initialized then
		return
	end
	initialized = true

	local slapReqRemote = Remotes.Get("PickaxeSlapRequest")
	slapHitRemote = Remotes.Get("PickaxeSlapHit")
	noticeRemote = Remotes.Get("Notice")

	slapReqRemote.OnServerEvent:Connect(handleSlapRequest)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastSlapAt[player] = nil
	end)
end

return PickaxeCombat
