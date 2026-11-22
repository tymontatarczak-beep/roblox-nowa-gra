--!strict
-- Server-side auto-mining: pressing "Mine" starts a 0.5s tick loop that damages the meteor.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local Remotes = require(script.Parent.Remotes)
local MeteorSpawner = require(script.Parent.MeteorSpawner)
local RockCarry = require(script.Parent.RockCarry)

local Mining = {}

local sessions: { [Player]: Model } = {} -- meteor currently mined by each player
local lastNotice: { [Player]: number } = {}

function Mining.Stop(player: Player)
	sessions[player] = nil
end

function Mining.StopAll()
	table.clear(sessions)
end

local function getDamage(player: Player): number
	local pickaxeName = player:GetAttribute("EquippedPickaxe")
	local pickaxe = if type(pickaxeName) == "string" then PickaxeConfig.ByName[pickaxeName] else nil
	local mult = if pickaxe then pickaxe.DamageMult else 1
	local leaderstats = player:FindFirstChild("leaderstats")
	local strengthValue = leaderstats and leaderstats:FindFirstChild("Strength")
	local strength = if strengthValue and strengthValue:IsA("NumberValue") then strengthValue.Value else 0
	return (1 + strength) * mult
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return nil
end

local function isAlive(meteor: Model): boolean
	local hp = meteor:GetAttribute("HP")
	return meteor.Parent ~= nil and type(hp) == "number" and hp > 0 and CollectionService:HasTag(meteor, MeteorConfig.Tag)
end

local function startMining(player: Player, meteor: Model, hitRemote: RemoteEvent)
	sessions[player] = meteor
	task.spawn(function()
		while sessions[player] == meteor do
			local hrp = getRoot(player)
			if not hrp or not isAlive(meteor) or RockCarry.IsCarrying(player) then
				break
			end
			if MeteorConfig.DistanceTo(meteor, hrp.Position) > MeteorConfig.StopMineRange then
				break
			end

			local destroyed = MeteorSpawner.Damage(meteor, getDamage(player))
			hitRemote:FireAllClients(meteor)
			if destroyed then
				local zone, id, size = meteor:GetAttribute("Zone"), meteor:GetAttribute("MeteorId"), meteor:GetAttribute("SizeMultiplier")
				if type(zone) == "number" and type(id) == "number" and type(size) == "number" then
					RockCarry.Give(player, zone, id, size)
				end
				break
			end
			task.wait(MeteorConfig.MineTick)
		end
		if sessions[player] == meteor then
			sessions[player] = nil
		end
	end)
end

function Mining.Init()
	local hitRemote = Remotes.Get("MeteorHit")
	local noticeRemote = Remotes.Get("Notice")

	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
		lastNotice[player] = nil
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		local meteor = prompt.Parent and prompt.Parent.Parent
		if not (meteor and meteor:IsA("Model") and prompt.Name == "MinePrompt" and isAlive(meteor)) then
			return
		end
		local hrp = getRoot(player)
		if not hrp or MeteorConfig.DistanceTo(meteor, hrp.Position) > MeteorConfig.StopMineRange then
			return
		end
		if RockCarry.IsCarrying(player) then
			local now = os.clock()
			if now - (lastNotice[player] or 0) > 1.5 then
				lastNotice[player] = now
				noticeRemote:FireClient(player, MeteorConfig.HandsFullMessage)
			end
			return
		end
		if sessions[player] == meteor then
			return -- already mining this one
		end
		startMining(player, meteor, hitRemote)
	end)
end

return Mining
