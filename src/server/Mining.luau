--!strict
-- Server-side mining: validates MineMeteor requests, deals damage, hands out the rock.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local PickaxeConfig = require(Shared:WaitForChild("PickaxeConfig"))
local Remotes = require(script.Parent.Remotes)
local MeteorSpawner = require(script.Parent.MeteorSpawner)
local RockCarry = require(script.Parent.RockCarry)

local COOLDOWN_TOLERANCE = 0.05 -- network jitter

local Mining = {}

local lastMine: { [Player]: number } = {}
local lastNotice: { [Player]: number } = {}

function Mining.Init()
	local mineRemote = Remotes.Get("MineMeteor")
	local hitRemote = Remotes.Get("MeteorHit")
	local noticeRemote = Remotes.Get("Notice")

	Players.PlayerRemoving:Connect(function(player)
		lastMine[player] = nil
		lastNotice[player] = nil
	end)

	mineRemote.OnServerEvent:Connect(function(player: Player, meteor: unknown)
		-- argument + cooldown
		if typeof(meteor) ~= "Instance" or not meteor:IsA("Model") or not CollectionService:HasTag(meteor, MeteorConfig.Tag) then
			return
		end
		local now = os.clock()
		if now - (lastMine[player] or 0) < MeteorConfig.MineCooldown - COOLDOWN_TOLERANCE then
			return
		end
		lastMine[player] = now

		-- character alive
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local hrp = character and character:FindFirstChild("HumanoidRootPart")
		if not (character and humanoid and hrp and hrp:IsA("BasePart")) or humanoid.Health <= 0 then
			return
		end

		-- owned pickaxe (equipped in hand)
		local pickaxeName = player:GetAttribute("EquippedPickaxe")
		local pickaxe = if type(pickaxeName) == "string" then PickaxeConfig.ByName[pickaxeName] else nil
		local tool = character:FindFirstChildOfClass("Tool")
		if not pickaxe or not tool or tool.Name ~= pickaxe.Name then
			return
		end

		-- meteor state + distance
		local tier = meteor:GetAttribute("Tier")
		if type(tier) ~= "number" or meteor:GetAttribute("Landed") ~= true then
			return
		end
		if MeteorConfig.DistanceTo(meteor, hrp.Position) > MeteorConfig.ServerMineRange then
			return
		end

		-- one rock at a time
		if RockCarry.IsCarrying(player) then
			if now - (lastNotice[player] or 0) > 1.5 then
				lastNotice[player] = now
				noticeRemote:FireClient(player, MeteorConfig.HandsFullMessage)
			end
			return
		end

		local leaderstats = player:FindFirstChild("leaderstats")
		local strengthValue = leaderstats and leaderstats:FindFirstChild("Strength")
		local strength = if strengthValue and strengthValue:IsA("NumberValue") then strengthValue.Value else 0
		local damage = (1 + strength) * pickaxe.DamageMult

		local destroyed = MeteorSpawner.Damage(meteor, damage)
		hitRemote:FireAllClients(meteor, damage, player.UserId)
		if destroyed then
			RockCarry.Give(player, tier)
		end
	end)
end

return Mining
