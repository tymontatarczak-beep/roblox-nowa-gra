--!strict
-- Carried rock: spawns a rock on the player's back, tracks CarriedRockTier, slows the player down.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))

local Remotes = require(script.Parent.Remotes)

local RockCarry = {}

function RockCarry.IsCarrying(player: Player): boolean
	return player:GetAttribute("CarriedRockTier") ~= nil
end

local function removeRock(character: Model?)
	local rock = character and character:FindFirstChild("CarriedRock")
	if rock then
		rock:Destroy()
	end
end

-- Removes the rock and restores normal speed.
function RockCarry.Clear(player: Player)
	removeRock(player.Character)
	player:SetAttribute("CarriedRockTier", nil)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = MeteorConfig.NormalWalkSpeed
	end
end

-- Puts a rock of the given tier on the player's back. Returns false if hands are full / no character.
function RockCarry.Give(player: Player, tier: number): boolean
	local cfg = MeteorConfig.ByTier[tier]
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (cfg and character and hrp and hrp:IsA("BasePart") and humanoid) or RockCarry.IsCarrying(player) then
		return false
	end

	local size = Vector3.new(2.2, 1.9, 2) * (0.85 + 0.1 * tier)
	local rock = Instance.new("Part")
	rock.Name = "CarriedRock"
	rock.Size = size
	rock.Color = cfg.Color
	rock.Material = cfg.Material
	rock.CanCollide = false
	rock.CanQuery = false
	rock.CanTouch = false
	rock.Massless = true
	rock.Anchored = false
	rock.CFrame = hrp.CFrame * CFrame.new(0, 0, 0.5 + size.Z / 2) * CFrame.Angles(0.2, 0.6, 0.15)

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hrp
	weld.Part1 = rock
	weld.Parent = rock
	rock.Parent = character

	player:SetAttribute("CarriedRockTier", tier)
	humanoid.WalkSpeed = MeteorConfig.CarryWalkSpeed
	return true
end

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function()
		-- fresh character: nothing carried, default walk speed
		player:SetAttribute("CarriedRockTier", nil)
	end)
end

function RockCarry.Init()
	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
	Remotes.Get("DropRock").OnServerEvent:Connect(function(player)
		if RockCarry.IsCarrying(player) then
			RockCarry.Clear(player)
		end
	end)
end

return RockCarry
