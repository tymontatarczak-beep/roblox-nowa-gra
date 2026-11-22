--!strict
-- Carried rock: a rock matching the mined meteor sits on the player's back, slows the player down.
-- Attributes on the player: CarriedRockZone, CarriedRockId, CarriedRockSize. No name is ever shown.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))

local Remotes = require(script.Parent.Remotes)
local MeteorVisuals = require(script.Parent.MeteorVisuals)

local CARRY_SCALE = 0.45 -- carried rock radius relative to the meteor (times its SizeMultiplier)

local RockCarry = {}

function RockCarry.IsCarrying(player: Player): boolean
	return player:GetAttribute("CarriedRockZone") ~= nil
end

local function clearAttributes(player: Player)
	player:SetAttribute("CarriedRockZone", nil)
	player:SetAttribute("CarriedRockId", nil)
	player:SetAttribute("CarriedRockSize", nil)
end

-- Removes the rock and restores normal speed.
function RockCarry.Clear(player: Player)
	local character = player.Character
	local rock = character and character:FindFirstChild("CarriedRock")
	if rock then
		rock:Destroy()
	end
	clearAttributes(player)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = MeteorConfig.NormalWalkSpeed
	end
end

-- Puts a rock matching the meteor on the player's back. Returns false if hands are full / no character.
function RockCarry.Give(player: Player, zone: number, id: number, size: number): boolean
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and hrp and hrp:IsA("BasePart") and humanoid) or RockCarry.IsCarrying(player) then
		return false
	end

	local model = MeteorVisuals.Build(zone, id, CARRY_SCALE * size, false)
	if not model or not model.PrimaryPart then
		return false
	end
	model.Name = "CarriedRock"
	local _, bbSize = model:GetBoundingBox()
	model:PivotTo(hrp.CFrame * CFrame.new(0, 0.25, 0.65 + bbSize.Z / 2) * CFrame.Angles(0.15, 0.5, 0.1))

	model.Parent = character
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hrp
			weld.Part1 = d
			weld.Parent = d
			d.Anchored = false
		end
	end

	player:SetAttribute("CarriedRockZone", zone)
	player:SetAttribute("CarriedRockId", id)
	player:SetAttribute("CarriedRockSize", size)
	humanoid.WalkSpeed = MeteorConfig.CarryWalkSpeed
	return true
end

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function()
		-- fresh character: nothing carried (old rock disappeared with the old character)
		clearAttributes(player)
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
