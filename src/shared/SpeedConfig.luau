--!strict
-- 10-level Walk Speed upgrade configuration for the Upgrade Shop.
-- Base WalkSpeed = 24 (100%, +50% over Roblox default 16). Each level adds +10% of base speed (+2.4 WalkSpeed),
-- reaching 48 WalkSpeed (200%) at Level 10.

local BASE_WALK_SPEED = 24
local MAX_LEVEL = 10
local PERCENT_PER_LEVEL = 10
local POTION_SPEED_MULTIPLIER = 2
local CARRY_SPEED_MULTIPLIER = 0.8 -- -20% WalkSpeed while carrying an Orb outside base

local PRICES: { number } = {
	500, -- Level 1 (110%)
	1500, -- Level 2 (120%)
	5000, -- Level 3 (130%)
	15000, -- Level 4 (140%)
	45000, -- Level 5 (150%)
	120000, -- Level 6 (160%)
	350000, -- Level 7 (170%)
	900000, -- Level 8 (180%)
	2500000, -- Level 9 (190%)
	6000000, -- Level 10 (200%)
}

local SpeedConfig = {
	BASE_WALK_SPEED = BASE_WALK_SPEED,
	MAX_LEVEL = MAX_LEVEL,
	PERCENT_PER_LEVEL = PERCENT_PER_LEVEL,
	POTION_SPEED_MULTIPLIER = POTION_SPEED_MULTIPLIER,
	CARRY_SPEED_MULTIPLIER = CARRY_SPEED_MULTIPLIER,
	Prices = PRICES,
}

function SpeedConfig.ClampLevel(level: any): number
	if type(level) ~= "number" then
		return 0
	end
	return math.clamp(math.floor(level), 0, MAX_LEVEL)
end

function SpeedConfig.GetPercent(level: any): number
	return 100 + SpeedConfig.ClampLevel(level) * PERCENT_PER_LEVEL
end

function SpeedConfig.GetWalkSpeed(level: any): number
	local clamped = SpeedConfig.ClampLevel(level)
	return BASE_WALK_SPEED + clamped * (BASE_WALK_SPEED * PERCENT_PER_LEVEL / 100)
end

-- Returns the player's effective WalkSpeed:
-- BaseSpeed * SpeedPotionMultiplier (2x when active) * CarryMultiplier (0.8x while carrying an Orb).
function SpeedConfig.GetEffectiveWalkSpeed(player: Player): number
	local base = SpeedConfig.GetWalkSpeed(player:GetAttribute("SpeedLevel"))
	local potionMult = if player:GetAttribute("PotionSpeedActive") == true then POTION_SPEED_MULTIPLIER else 1
	local carryMult = if player:GetAttribute("CarriedRockZone") ~= nil then CARRY_SPEED_MULTIPLIER else 1
	return base * potionMult * carryMult
end

function SpeedConfig.GetNextPrice(currentLevel: any): number?
	local clamped = SpeedConfig.ClampLevel(currentLevel)
	if clamped >= MAX_LEVEL then
		return nil
	end
	return PRICES[clamped + 1]
end

local SUFFIXES = { "", "K", "M", "B", "T", "Qa" }

function SpeedConfig.FormatCash(amount: number): string
	local absN = math.abs(amount)
	if absN < 1000 then
		return "$" .. tostring(math.floor(amount + 0.5))
	end
	local tier = math.min(math.floor(math.log10(absN) / 3), #SUFFIXES - 1)
	local scaled = amount / (10 ^ (tier * 3))
	local text = string.format("%.1f", scaled):gsub("%.0$", "")
	return "$" .. text .. SUFFIXES[tier + 1]
end

return SpeedConfig
