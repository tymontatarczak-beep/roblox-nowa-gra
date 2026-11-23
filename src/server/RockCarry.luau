--!strict
-- Carried meteor core: the exact dedicated Core of the mined meteor is held overhead with both hands,
-- slowing the player down while in Carry Mode.
-- Attributes on the player: CarriedRockZone, CarriedRockId, CarriedRockSize, CarriedRockSizeLevel. No name is ever shown.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local SpeedConfig = require(Shared:WaitForChild("SpeedConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))

local Remotes = require(script.Parent.Remotes)
local MeteorVisuals = require(script.Parent.MeteorVisuals)

local CARRY_CORE_SCALE = 0.72 -- neat hand-fitted scale for the overhead carried core

local RockCarry = {}

function RockCarry.IsCarrying(player: Player): boolean
	return player:GetAttribute("CarriedRockZone") ~= nil
end

local function clearAttributes(player: Player)
	player:SetAttribute("CarriedRockZone", nil)
	player:SetAttribute("CarriedRockId", nil)
	player:SetAttribute("CarriedRockSize", nil)
	player:SetAttribute("CarriedRockSizeLevel", nil)
end

-- Removes the carried core and restores normal speed.
function RockCarry.Clear(player: Player)
	local character = player.Character
	local rock = character and character:FindFirstChild("CarriedRock")
	if rock then
		rock:Destroy()
	end
	clearAttributes(player)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = SpeedConfig.GetWalkSpeed(player:GetAttribute("SpeedLevel"))
	end
end

-- Places the meteor's dedicated Core overhead between both raised hands. Returns false if hands are full / no character.
function RockCarry.Give(player: Player, zone: number, id: number, size: number, sizeLevel: number?): boolean
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and hrp and hrp:IsA("BasePart") and humanoid) or RockCarry.IsCarrying(player) then
		return false
	end

	-- Unequip pickaxe so both hands cleanly hold the core overhead
	humanoid:UnequipTools()

	local effectiveSizeLevel = if type(sizeLevel) == "number" then ZoneConfig.ClampSize(sizeLevel) else ZoneConfig.NORMAL_SIZE
	local carryScale = ZoneConfig.GetCarryVisualScale(effectiveSizeLevel)
	local model = MeteorVisuals.BuildCore(zone, id, CARRY_CORE_SCALE * carryScale, true)
	if not model or not model.PrimaryPart then
		return false
	end
	model.Name = "CarriedRock"

	local _, bbSize = model:GetBoundingBox()
	local head = character:FindFirstChild("Head")
	local headTopLocalY = 2.4
	if head and head:IsA("BasePart") then
		local headLocal = hrp.CFrame:PointToObjectSpace(head.Position)
		headTopLocalY = headLocal.Y + head.Size.Y * 0.5
	end

	local overheadY = headTopLocalY + bbSize.Y * 0.5 + 0.22
	local forwardZ = -0.1 - math.max(0, bbSize.Z - 2.0) * 0.15
	model:PivotTo(hrp.CFrame * CFrame.new(0, overheadY, forwardZ))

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
	player:SetAttribute("CarriedRockSizeLevel", if type(sizeLevel) == "number" then sizeLevel else 1)
	humanoid.WalkSpeed = MeteorConfig.CarryWalkSpeed
	return true
end

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function()
		-- fresh character: nothing carried (old core disappeared with the old character)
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
