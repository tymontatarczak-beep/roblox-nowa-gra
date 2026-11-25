--!strict
-- Shared configuration for the Gobbler Index system (Zones 1 & 2, symbolic per-Gobbler rewards,
-- +0.5% Cash bonus per completed zone, and per-zone Pickaxe Aura visual specs).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))

export type GobblerReward = {
	Cash: number,
	Strength: number,
}

export type IndexEntry = {
	Key: string, -- MeteorType / GooberName (e.g. "MossStone", "SolarSphinx")
	ZoneIndex: number,
	MeteorId: number,
	DisplayName: string,
	Rarity: MeteorConfig.Rarity,
	Reward: GobblerReward,
}

export type ZoneAuraSpec = {
	ZoneIndex: number,
	Name: string,
	PrimaryColor: Color3,
	SecondaryColor: Color3,
	AccentColor: Color3,
	LightColor: Color3,
	LightBrightness: number,
	LightRange: number,
	ParticleRate: number,
}

export type IndexedZone = {
	ZoneIndex: number,
	Name: string,
	BannerStyle: string,
	Entries: { IndexEntry },
	Aura: ZoneAuraSpec,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- ============================================================================
-- EASY TO TWEAK: Rewards & Cash Bonus
-- ============================================================================

-- Permanent Cash multiplier bonus per completed zone (+0.5% per zone: 1 zone = +0.5%, 2 zones = +1.0%)
local CASH_BONUS_PER_ZONE = 0.005

-- First 2 zones included in the Gobbler Index (Zone 1: Meadow, Zone 2: Desert)
local INDEXED_ZONE_INDICES: { number } = { 1, 2 }

-- Per-rarity base rewards for Zone 1 (higher zones scale by 2.5x per zone)
local BASE_REWARDS_BY_RARITY: { [MeteorConfig.Rarity]: GobblerReward } = {
	Common = { Cash = 100, Strength = 50 },
	Uncommon = { Cash = 250, Strength = 120 },
	Rare = { Cash = 600, Strength = 300 },
	Epic = { Cash = 1500, Strength = 750 },
	Legendary = { Cash = 4000, Strength = 1800 },
	Mythic = { Cash = 10000, Strength = 4000 },
}

local ZONE_REWARD_MULT: { [number]: number } = {
	[1] = 1,
	[2] = 2.5,
	[3] = 6.25,
	[4] = 15.625,
	[5] = 39.0625,
}

-- Per-zone Pickaxe Aura specs (applied around the pickaxe head when a zone's Index is 100% completed)
local ZONE_AURAS: { [number]: ZoneAuraSpec } = {
	[1] = {
		ZoneIndex = 1,
		Name = "Meadow Spark",
		PrimaryColor = rgb(110, 255, 96),
		SecondaryColor = rgb(255, 224, 72),
		AccentColor = rgb(224, 255, 198),
		LightColor = rgb(132, 255, 112),
		LightBrightness = 1.25,
		LightRange = 8,
		ParticleRate = 14,
	},
	[2] = {
		ZoneIndex = 2,
		Name = "Desert Sun",
		PrimaryColor = rgb(255, 224, 72),
		SecondaryColor = rgb(255, 134, 36),
		AccentColor = rgb(72, 238, 214),
		LightColor = rgb(255, 196, 56),
		LightBrightness = 1.5,
		LightRange = 9.5,
		ParticleRate = 18,
	},
}

-- ============================================================================
-- BUILD INDEX DATA FROM ZoneConfig + MeteorConfig + GooberConfig
-- ============================================================================

local indexedZones: { IndexedZone } = {}
local entriesByKey: { [string]: IndexEntry } = {}
local zonesByIndex: { [number]: IndexedZone } = {}
local totalGobblers = 0

local function normalizeGobblerDisplayName(rawName: string): string
	return (rawName:gsub("Goober", "Gobbler"))
end

for _, zoneIndex in INDEXED_ZONE_INDICES do
	local zoneMeta = ZoneConfig.Get(zoneIndex)
	local meteorZone = MeteorConfig.GetZone(zoneIndex)
	if meteorZone then
		local rewardMult = ZONE_REWARD_MULT[zoneIndex] or (2.5 ^ math.max(0, zoneIndex - 1))
		local entries: { IndexEntry } = {}

		for _, meteor in meteorZone.Meteors do
			local key = meteor.VisualKey or meteor.GooberName
			local rawName = GooberConfig.GetDisplayName(zoneIndex, meteor.Id, key)
			local displayName = normalizeGobblerDisplayName(rawName)
			local baseReward = BASE_REWARDS_BY_RARITY[meteor.Rarity] or BASE_REWARDS_BY_RARITY.Common
			local entry: IndexEntry = {
				Key = key,
				ZoneIndex = zoneIndex,
				MeteorId = meteor.Id,
				DisplayName = displayName,
				Rarity = meteor.Rarity,
				Reward = {
					Cash = math.max(1, math.round(baseReward.Cash * rewardMult)),
					Strength = math.max(1, math.round(baseReward.Strength * rewardMult)),
				},
			}
			table.insert(entries, entry)
			entriesByKey[key] = entry
			totalGobblers += 1
		end

		local auraSpec = ZONE_AURAS[zoneIndex] or ZONE_AURAS[1]
		local zoneData: IndexedZone = {
			ZoneIndex = zoneIndex,
			Name = zoneMeta.Name or meteorZone.Name,
			BannerStyle = meteorZone.DecorStyle or zoneMeta.Name,
			Entries = entries,
			Aura = auraSpec,
		}
		table.insert(indexedZones, zoneData)
		zonesByIndex[zoneIndex] = zoneData
	end
end

local GobblerIndexConfig = {
	CASH_BONUS_PER_ZONE = CASH_BONUS_PER_ZONE,
	INDEXED_ZONE_INDICES = INDEXED_ZONE_INDICES,
	BASE_REWARDS_BY_RARITY = BASE_REWARDS_BY_RARITY,
	ZONE_REWARD_MULT = ZONE_REWARD_MULT,
	ZONE_AURAS = ZONE_AURAS,
}

function GobblerIndexConfig.GetZones(): { IndexedZone }
	return indexedZones
end

function GobblerIndexConfig.GetZone(zoneIndex: number): IndexedZone?
	return zonesByIndex[zoneIndex]
end

function GobblerIndexConfig.GetEntry(key: string): IndexEntry?
	return entriesByKey[key]
end

function GobblerIndexConfig.GetTotalCount(): number
	return totalGobblers
end

function GobblerIndexConfig.GetCashMultiplier(completedZoneCount: number): number
	local count = math.max(0, math.floor(completedZoneCount))
	return 1 + count * CASH_BONUS_PER_ZONE
end

function GobblerIndexConfig.GetPickaxeAura(zoneIndex: number): ZoneAuraSpec?
	return ZONE_AURAS[zoneIndex]
end

return GobblerIndexConfig
