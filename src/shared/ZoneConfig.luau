--!strict
-- Central Size (1..10,000), Weight (Kg), Zone multipliers, and 3D Visual Scale configuration.
-- Ready for future zones: add/tune entries in `Zones` (and `ByIndex`) to scale Weight & Incubation Time per Zone.

export type ZoneScaling = {
	Index: number,
	Id: string,
	Name: string,
	WeightMult: number, -- WeightKg = round(Size * WeightMult)
	IncubationTimeMult: number, -- Multiplies base rarity incubation duration
}

local MIN_SIZE = 1
local MAX_SIZE = 10000
local NORMAL_SIZE = 2500 -- Reference size that maps to 1.0x visual scale

local Zones: { [string]: ZoneScaling } = {
	Zone1 = {
		Index = 1,
		Id = "Zone1",
		Name = "Meadow",
		WeightMult = 1.0, -- 1 Size = 1 Kg (max 10,000 Kg)
		IncubationTimeMult = 1.0,
	},
	-- Future zones (prepared structure; easy to tune when new zones open):
	Zone2 = {
		Index = 2,
		Id = "Zone2",
		Name = "Desert",
		WeightMult = 1.2, -- max 12,000 Kg
		IncubationTimeMult = 1.25,
	},
	Zone3 = {
		Index = 3,
		Id = "Zone3",
		Name = "Frost",
		WeightMult = 1.5, -- max 15,000 Kg
		IncubationTimeMult = 1.6,
	},
	Zone4 = {
		Index = 4,
		Id = "Zone4",
		Name = "Volcano",
		WeightMult = 2.0, -- max 20,000 Kg
		IncubationTimeMult = 2.1,
	},
	Zone5 = {
		Index = 5,
		Id = "Zone5",
		Name = "Cosmic",
		WeightMult = 2.8, -- max 28,000 Kg
		IncubationTimeMult = 2.8,
	},
}

local ByIndex: { [number]: ZoneScaling } = {}
for _, zoneCfg in Zones do
	ByIndex[zoneCfg.Index] = zoneCfg
end

local ZoneConfig = {
	MIN_SIZE = MIN_SIZE,
	MAX_SIZE = MAX_SIZE,
	NORMAL_SIZE = NORMAL_SIZE,
	Zones = Zones,
	ByIndex = ByIndex,
}

function ZoneConfig.Get(zoneIndex: number?): ZoneScaling
	if type(zoneIndex) == "number" and ByIndex[zoneIndex] then
		return ByIndex[zoneIndex]
	end
	return Zones.Zone1
end

function ZoneConfig.ClampSize(size: number): number
	return math.clamp(math.floor(size + 0.5), MIN_SIZE, MAX_SIZE)
end

-- Rolls an integer Size in 1..10,000 using weighted uniform ranges (total 100.0%, 5,000+ = 2.5%):
--   *  6.0% ->     1..100    (Mikro)
--   * 50.0% ->   101..800    (Małe)
--   * 28.0% ->   801..2,000  (Średnie)
--   * 10.0% -> 2,001..3,500  (Spore)
--   *  3.5% -> 3,501..4,999  (Duże)
--   *  2.0% -> 5,000..7,999  (Ogromne)
--   *  0.4% -> 8,000..9,499  (Gigantyczne)
--   *  0.1% -> 9,500..10,000 (Jackpot)
function ZoneConfig.RollMeteorSize(): number
	local roll = math.random() * 100
	if roll < 6.0 then
		return math.random(1, 100)
	elseif roll < 56.0 then
		return math.random(101, 800)
	elseif roll < 84.0 then
		return math.random(801, 2000)
	elseif roll < 94.0 then
		return math.random(2001, 3500)
	elseif roll < 97.5 then
		return math.random(3501, 4999)
	elseif roll < 99.5 then
		return math.random(5000, 7999)
	elseif roll < 99.9 then
		return math.random(8000, 9499)
	else
		return math.random(9500, 10000)
	end
end

-- Backwards-compatible alias for RollMeteorSize()
function ZoneConfig.RollSize(): number
	return ZoneConfig.RollMeteorSize()
end

-- Hatched Gobbler WeightKg = max(1, floor(size * zoneConfig.WeightMult + 0.5)).
-- NOTE: Meteors on every map keep their base Size (1..10,000); ZoneWeightMult is applied ONLY when hatching into a Gobbler.
function ZoneConfig.CalculateWeightKg(size: number, zoneIndex: number?): number
	local clamped = ZoneConfig.ClampSize(size)
	local zoneCfg = ZoneConfig.Get(zoneIndex)
	return math.max(1, math.floor(clamped * zoneCfg.WeightMult + 0.5))
end

-- Formats an integer with thousands commas (e.g. 8420 -> "8,420", 10000 -> "10,000").
function ZoneConfig.FormatCommaNumber(n: number): string
	local rounded = math.floor(math.abs(n) + 0.5)
	local str = tostring(rounded)
	local formatted = str:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	if n < 0 then
		return "-" .. formatted
	end
	return formatted
end

-- Formats weight for billboards & labels: e.g. "12 Kg", "8,420 Kg".
function ZoneConfig.FormatWeightKg(weightKg: number): string
	return ZoneConfig.FormatCommaNumber(math.max(1, math.floor(weightKg + 0.5))) .. " Kg"
end

-- Formats weight in compact parenthesized form for Sell Shop cards: e.g. "(12Kg)", "(9,840Kg)".
function ZoneConfig.FormatWeightCompact(weightKg: number): string
	return "(" .. ZoneConfig.FormatCommaNumber(math.max(1, math.floor(weightKg + 0.5))) .. "Kg)"
end

-- Piecewise smooth visual scale curve anchored at:
--   Size = 1     -> minScale
--   Size = 2,500 -> normalScale
--   Size = 10,000 -> maxScale
local function evalScaleCurve(size: number, minScale: number, normalScale: number, maxScale: number): number
	local clamped = math.clamp(size, MIN_SIZE, MAX_SIZE)
	if clamped <= NORMAL_SIZE then
		local t = (clamped - MIN_SIZE) / (NORMAL_SIZE - MIN_SIZE)
		return minScale + (normalScale - minScale) * (t ^ 0.75)
	end
	local t = (clamped - NORMAL_SIZE) / (MAX_SIZE - NORMAL_SIZE)
	return normalScale + (maxScale - normalScale) * (t ^ 0.85)
end

-- World Meteor 3D scale: 0.35x (micro) -> 1.0x (normal 2,500) -> 3.8x (giant 10,000)
function ZoneConfig.GetMeteorVisualScale(size: number): number
	return evalScaleCurve(size, 0.35, 1.0, 3.8)
end

-- Base Goober 3D scale multiplier based on hatched WeightKg (Size * ZoneWeightMult):
--   Zone 1 (WeightMult = 1.0): 0.35x (micro) -> 1.0x (normal 2,500 Kg) -> 3.2x (giant 10,000 Kg)
--   Higher zones (WeightMult > 1.0): proportionally larger as hatched WeightKg scales above 10,000 Kg.
function ZoneConfig.GetGooberVisualScale(size: number, zoneIndex: number?): number
	local weightKg = ZoneConfig.CalculateWeightKg(size, zoneIndex)
	if weightKg <= MAX_SIZE then
		return evalScaleCurve(weightKg, 0.35, 1.0, 3.2)
	end
	return 3.2 * ((weightKg / MAX_SIZE) ^ 0.45)
end

-- Incubating Orb 3D final scale on plot: 0.45x (micro) -> 1.1x (normal 2,500) -> 2.65x (giant 10,000)
function ZoneConfig.GetOrbVisualScale(size: number): number
	return evalScaleCurve(size, 0.45, 1.1, 2.65)
end

-- Proportional Carry Mode overhead scale so micro orbs are tiny and 5,000–10,000 Kg orbs are impressively huge.
function ZoneConfig.GetCarryVisualScale(size: number): number
	return evalScaleCurve(size, 0.38, 1.15, 3.4)
end

-- Proportional right-hand held item scale based on actual Size / WeightKg:
--   Micro (1–100 Kg)    -> tiny in hand (~0.35x–0.46x)
--   Normal (2,500 Kg)   -> solid (~1.25x)
--   Huge (5,000–10,000) -> colossal (~2.2x–3.8x)
--   Zone 2+ (>10,000)   -> scales smoothly above 3.8x (e.g. 12,000 Kg -> ~4.16x)
function ZoneConfig.GetHandVisualScale(size: number, zoneIndex: number?): number
	local weightKg = if type(zoneIndex) == "number"
		then ZoneConfig.CalculateWeightKg(size, zoneIndex)
		else ZoneConfig.ClampSize(size)
	if weightKg <= MAX_SIZE then
		return evalScaleCurve(weightKg, 0.35, 1.25, 3.8)
	end
	return 3.8 * ((weightKg / MAX_SIZE) ^ 0.5)
end

return ZoneConfig
