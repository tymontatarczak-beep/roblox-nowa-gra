--!strict
-- Server-side auto-mining:
-- 1) Free movement while mining (never freezes/locks player movement or overrides HumanoidRootPart.CFrame).
-- 2) Strict limit of 1 active meteor per player at a time (switching targets immediately cancels & resets the old meteor).
-- 3) Leaving the red mining circle immediately cancels mining and resets that player's HP on the meteor back to 100%.
-- 4) Independent per-player HP pool per meteor; when a player depletes their own HP bar to 0, they break the meteor and earn the Orb reward.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local PickaxeTool = require(script.Parent.PickaxeTool)
local Remotes = require(script.Parent.Remotes)
local MeteorSpawner = require(script.Parent.MeteorSpawner)
local DroppedOrbs = require(script.Parent.DroppedOrbs)
local RockCarry = require(script.Parent.RockCarry)
local CoreInventory = require(script.Parent.CoreInventory)

local Mining = {}

local sessions: { [Player]: Model } = {} -- meteor currently mined by each player (at most 1)
local sessionTokens: { [Player]: number } = {}
local lastNotice: { [Player]: number } = {}
local miningStateRemote: RemoteEvent? = nil

local function isAlive(meteor: Model): boolean
	local hp = meteor:GetAttribute("HP")
	return meteor.Parent ~= nil and type(hp) == "number" and hp > 0 and CollectionService:HasTag(meteor, MeteorConfig.Tag)
end

-- Assigns a new mining target (or nil to stop) and automatically resets the player's progress on any previous unfinished meteor.
local function setMiningTarget(player: Player, meteor: Model?, resetPrevious: boolean)
	local prev = sessions[player]
	sessionTokens[player] = (sessionTokens[player] or 0) + 1
	sessions[player] = meteor

	if resetPrevious and prev and prev ~= meteor and isAlive(prev) then
		MeteorSpawner.ResetPlayerProgress(player, prev)
	end

	if player.Parent then
		player:SetAttribute("IsMining", meteor ~= nil)
		if miningStateRemote then
			miningStateRemote:FireClient(player, meteor)
		end
	end
end

function Mining.Stop(player: Player)
	setMiningTarget(player, nil, true)
end

function Mining.StopAll()
	for player, prev in sessions do
		sessionTokens[player] = (sessionTokens[player] or 0) + 1
		if prev and isAlive(prev) then
			MeteorSpawner.ResetPlayerProgress(player, prev)
		end
		if player.Parent then
			player:SetAttribute("IsMining", false)
			if miningStateRemote then
				miningStateRemote:FireClient(player, nil)
			end
		end
	end
	table.clear(sessions)
end

local function getStrength(player: Player): number
	local leaderstats = player:FindFirstChild("leaderstats")
	local strengthValue = leaderstats and leaderstats:FindFirstChild("Strength")
	return if strengthValue and strengthValue:IsA("NumberValue") then strengthValue.Value else 0
end

-- Exact DPS = math.floor(Strength * PickaxeStrengthMult + 0.5) per 1.0s; each tick applies DPS * MeteorConfig.MineTick.
local function getDamage(player: Player): number
	local strength = getStrength(player)
	if strength <= 0 then
		return 0
	end
	local rawMult = player:GetAttribute("PickaxeStrengthMult")
	local mult = if type(rawMult) == "number" and rawMult > 0
		then rawMult
		else PickaxeConfig.GetOrDefault(player:GetAttribute("EquippedPickaxeId") :: any).StrengthMult
	local dps = math.floor(strength * mult + 0.5)
	return dps * MeteorConfig.MineTick
end

local function getRootAndHumanoid(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and hrp and hrp:IsA("BasePart") then
		return hrp, humanoid
	end
	return nil, nil
end

local function startMining(player: Player, meteor: Model, hitRemote: RemoteEvent, noticeRemote: RemoteEvent)
	-- Orb inventory capacity: block mining (and thus picking up a new Orb) while full
	if CoreInventory.IsFull(player, "Core") then
		local now = os.clock()
		if now - (lastNotice[player] or 0) > 1.5 then
			lastNotice[player] = now
			noticeRemote:FireClient(player, CoreInventory.GetFullMessage("Core"))
		end
		return
	end

	-- Limit 1 meteor at a time: switching to a new meteor immediately interrupts & resets the old one
	setMiningTarget(player, meteor, true)
	local myToken = sessionTokens[player]

	-- Reset this meteor's HP to 100% for this player at the start of a fresh mining session
	MeteorSpawner.ResetPlayerProgress(player, meteor)

	-- Auto-equip pickaxe without locking or rotating HumanoidRootPart so player can walk freely
	PickaxeTool.EnsureEquipped(player)

	task.spawn(function()
		while sessions[player] == meteor and sessionTokens[player] == myToken do
			local hrp, humanoid = getRootAndHumanoid(player)
			if not hrp or not humanoid or not isAlive(meteor) or RockCarry.IsCarrying(player) or getStrength(player) <= 0 then
				break
			end
			if not MeteorConfig.IsInsideMineZone(meteor, hrp.Position) then
				break
			end

			PickaxeTool.EnsureEquipped(player)

			local destroyed = MeteorSpawner.Damage(player, meteor, getDamage(player))
			hitRemote:FireAllClients(meteor, player)
			if destroyed then
				-- Clear target without resetting since the meteor was broken to 0 HP
				if sessions[player] == meteor and sessionTokens[player] == myToken then
					setMiningTarget(player, nil, false)
				end

				-- Stop any other players who were simultaneously mining this same meteor
				for otherPlayer, otherMeteor in sessions do
					if otherPlayer ~= player and otherMeteor == meteor then
						setMiningTarget(otherPlayer, nil, false)
					end
				end

				local zone = meteor:GetAttribute("Zone")
				local id = meteor:GetAttribute("MeteorId")
				local size = meteor:GetAttribute("SizeMultiplier")
				local rawSizeLevel = meteor:GetAttribute("SizeLevel")
				local rarity = meteor:GetAttribute("Rarity")
				local rawGroundY = meteor:GetAttribute("GroundY")
				local meteorPos = meteor:GetPivot().Position
				local sizeLevel = if type(rawSizeLevel) == "number" then rawSizeLevel else 1
				if type(zone) == "number" and type(id) == "number" and type(size) == "number" then
					local groundY = if type(rawGroundY) == "number" then rawGroundY else (meteorPos.Y - 1.5)
					DroppedOrbs.Spawn(meteorPos, zone, id, size, sizeLevel, groundY, nil)
				end
				if rarity == "Eternal" and player.Parent then
					noticeRemote:FireClient(
						player,
						'🌌✨ ETERNAL DROP! You discovered an <font color="#96FFF4">Eternal Orb</font>! 💫🌠'
					)
				elseif rarity == "Secret" and player.Parent then
					noticeRemote:FireClient(
						player,
						'🌋✨ SECRET DROP! You discovered a <font color="#FFFFFF">Secret Orb</font>! 🔥'
					)
				elseif rarity == "Cosmic" and player.Parent then
					noticeRemote:FireClient(
						player,
						'🌌 COSMIC DROP! You discovered a <font color="#B86BFF">Cosmic Orb</font>! ✨'
					)
				elseif rarity == "Mythic" and player.Parent then
					local orbLabel = if zone == 5
						then "Cosmic Mythic Orb"
						elseif zone == 4 then "Volcano Mythic Orb"
						elseif zone == 3 then "Frost Mythic Orb"
						else "Nebula Orb"
					noticeRemote:FireClient(
						player,
						string.format('🔥 MYTHIC DROP! You found a <font color="#FF4456">%s</font>! ✨', orbLabel)
					)
				end
				return
			end
			task.wait(MeteorConfig.MineTick)
		end
		if sessions[player] == meteor and sessionTokens[player] == myToken then
			setMiningTarget(player, nil, true)
		end
	end)
end

function Mining.Init()
	local hitRemote = Remotes.Get("MeteorHit")
	local noticeRemote = Remotes.Get("Notice")
	local miningBlockedRemote = Remotes.Get("MiningBlocked")
	miningStateRemote = Remotes.Get("MiningState")

	-- Per-frame range check so walking outside the red circle cancels mining & resets HP immediately (without waiting for the next 0.5s tick)
	RunService.Heartbeat:Connect(function()
		for player, meteor in sessions do
			if not isAlive(meteor) then
				setMiningTarget(player, nil, false)
				continue
			end
			local hrp, humanoid = getRootAndHumanoid(player)
			if not hrp or not humanoid or RockCarry.IsCarrying(player) or not MeteorConfig.IsInsideMineZone(meteor, hrp.Position) then
				setMiningTarget(player, nil, true)
			end
		end
	end)

	local function hookPlayer(player: Player)
		player.CharacterRemoving:Connect(function()
			Mining.Stop(player)
		end)
	end

	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
		sessionTokens[player] = nil
		lastNotice[player] = nil
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		local meteor = prompt.Parent and prompt.Parent.Parent
		if not (meteor and meteor:IsA("Model") and prompt.Name == "MinePrompt" and isAlive(meteor)) then
			return
		end
		local hrp = getRootAndHumanoid(player)
		if not hrp or not MeteorConfig.IsInsideMineZone(meteor, hrp.Position) then
			return
		end
		if RockCarry.IsCarrying(player) then
			local now = os.clock()
			if now - (lastNotice[player] or 0) > 1.5 then
				lastNotice[player] = now
				noticeRemote:FireClient(player, '🙌 Hands full! <font color="#FFD43B">Take this Orb to base</font> first! 🏠')
			end
			return
		end
		if getStrength(player) <= 0 then
			miningBlockedRemote:FireClient(player, "NoStrength")
			return
		end
		if sessions[player] == meteor then
			return -- already mining this one
		end
		startMining(player, meteor, hitRemote, noticeRemote)
	end)
end

return Mining
