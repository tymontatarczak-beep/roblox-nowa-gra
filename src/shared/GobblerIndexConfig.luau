--!strict
-- Shared configuration for the Gobbler Index system (Zones 1..5, symbolic per-Gobbler rewards,
-- and per-zone PvP Hammer reward specs).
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

export type HammerSpec = {
	Tier: number, -- 0 = Starter Hammer, 1..5 = Zone 1..5 Index Hammers
	ZoneIndex: number,
	Id: string,
	Name: string,
	ShortName: string,
	KnockbackForce: number,
	KnockbackMult: number,
	PrimaryColor: Color3,
	SecondaryColor: Color3,
	AccentColor: Color3,
}

export type ZoneAuraSpec = HammerSpec

export type IndexedZone = {
	ZoneIndex: number,
	Name: string,
	BannerStyle: string,
	Entries: { IndexEntry },
	Hammer: HammerSpec,
	Aura: HammerSpec, -- alias for backwards compatibility
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- ============================================================================
-- EASY TO TWEAK: Per-Gobbler Rewards & PvP Hammer Tiers
-- ============================================================================

-- First 5 zones included in the Gobbler Index (Zone 1: Meadow, Zone 2: Desert, Zone 3: Frost, Zone 4: Volcano, Zone 5: Cosmic)
local INDEXED_ZONE_INDICES: { number } = { 1, 2, 3, 4, 5 }

-- Per-rarity base rewards for Zone 1 (higher zones scale by 2.5x per zone)
local BASE_REWARDS_BY_RARITY: { [MeteorConfig.Rarity]: GobblerReward } = {
	Common = { Cash = 100, Strength = 50 },
	Uncommon = { Cash = 250, Strength = 120 },
	Rare = { Cash = 600, Strength = 300 },
	Epic = { Cash = 1500, Strength = 750 },
	Legendary = { Cash = 4000, Strength = 1800 },
	Mythic = { Cash = 10000, Strength = 4000 },
	Cosmic = { Cash = 32000, Strength = 12000 },
	Secret = { Cash = 120000, Strength = 45000 },
	Eternal = { Cash = 420000, Strength = 160000 },
}

local ZONE_REWARD_MULT: { [number]: number } = {
	[1] = 1,
	[2] = 2.5,
	[3] = 6.25,
	[4] = 15.625,
	[5] = 39.0625,
}

local BASE_HAMMER_KNOCKBACK = 26

-- Starter Hammer (Tier 0, simple gray) + Per-zone Index Hammers (Tiers 1..5, unlocked when a zone's Index is completed)
local HAMMER_SPECS: { [number]: HammerSpec } = {
	[0] = {
		Tier = 0,
		ZoneIndex = 0,
		Id = "StarterHammer",
		Name = "Starter Hammer",
		ShortName = "Starter",
		KnockbackForce = BASE_HAMMER_KNOCKBACK, -- 26
		KnockbackMult = 1.00,
		PrimaryColor = rgb(164, 170, 182),
		SecondaryColor = rgb(118, 124, 136),
		AccentColor = rgb(212, 218, 228),
	},
	[1] = {
		Tier = 1,
		ZoneIndex = 1,
		Id = "MeadowHammer",
		Name = "Meadow Hammer",
		ShortName = "Meadow",
		KnockbackForce = math.round(BASE_HAMMER_KNOCKBACK * 1.25), -- 33
		KnockbackMult = 1.25,
		PrimaryColor = rgb(92, 218, 86),
		SecondaryColor = rgb(255, 220, 78),
		AccentColor = rgb(255, 148, 192),
	},
	[2] = {
		Tier = 2,
		ZoneIndex = 2,
		Id = "DesertHammer",
		Name = "Desert Hammer",
		ShortName = "Desert",
		KnockbackForce = math.round(BASE_HAMMER_KNOCKBACK * 1.50), -- 39
		KnockbackMult = 1.50,
		PrimaryColor = rgb(255, 204, 68),
		SecondaryColor = rgb(232, 134, 38),
		AccentColor = rgb(64, 228, 208),
	},
	[3] = {
		Tier = 3,
		ZoneIndex = 3,
		Id = "FrostHammer",
		Name = "Frost Hammer",
		ShortName = "Frost",
		KnockbackForce = math.round(BASE_HAMMER_KNOCKBACK * 1.80), -- 47
		KnockbackMult = 1.80,
		PrimaryColor = rgb(114, 218, 255),
		SecondaryColor = rgb(54, 148, 232),
		AccentColor = rgb(238, 250, 255),
	},
	[4] = {
		Tier = 4,
		ZoneIndex = 4,
		Id = "VolcanoHammer",
		Name = "Volcano Hammer",
		ShortName = "Volcano",
		KnockbackForce = math.round(BASE_HAMMER_KNOCKBACK * 2.15), -- 56
		KnockbackMult = 2.15,
		PrimaryColor = rgb(248, 96, 36),
		SecondaryColor = rgb(218, 42, 38),
		AccentColor = rgb(255, 214, 72),
	},
	[5] = {
		Tier = 5,
		ZoneIndex = 5,
		Id = "CosmicHammer",
		Name = "Cosmic Hammer",
		ShortName = "Cosmic",
		KnockbackForce = math.round(BASE_HAMMER_KNOCKBACK * 2.55), -- 66
		KnockbackMult = 2.55,
		PrimaryColor = rgb(146, 72, 246),
		SecondaryColor = rgb(78, 238, 232),
		AccentColor = rgb(255, 118, 212),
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

		local hammerSpec = HAMMER_SPECS[zoneIndex] or HAMMER_SPECS[1]
		local zoneData: IndexedZone = {
			ZoneIndex = zoneIndex,
			Name = zoneMeta.Name or meteorZone.Name,
			BannerStyle = if zoneIndex == 5 then "Cosmic" else (meteorZone.DecorStyle or zoneMeta.Name),
			Entries = entries,
			Hammer = hammerSpec,
			Aura = hammerSpec,
		}
		table.insert(indexedZones, zoneData)
		zonesByIndex[zoneIndex] = zoneData
	end
end

local GobblerIndexConfig = {
	INDEXED_ZONE_INDICES = INDEXED_ZONE_INDICES,
	BASE_REWARDS_BY_RARITY = BASE_REWARDS_BY_RARITY,
	ZONE_REWARD_MULT = ZONE_REWARD_MULT,
	BASE_HAMMER_KNOCKBACK = BASE_HAMMER_KNOCKBACK,
	HAMMER_SPECS = HAMMER_SPECS,
	ZONE_AURAS = HAMMER_SPECS,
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

function GobblerIndexConfig.GetHammerSpec(tierOrZoneIndex: number): HammerSpec?
	return HAMMER_SPECS[tierOrZoneIndex]
end

function GobblerIndexConfig.GetHammerOrDefault(tierOrZoneIndex: number?): HammerSpec
	if type(tierOrZoneIndex) == "number" then
		local spec = HAMMER_SPECS[math.clamp(math.floor(tierOrZoneIndex), 0, 5)]
		if spec then
			return spec
		end
	end
	return HAMMER_SPECS[0]
end

function GobblerIndexConfig.GetPickaxeAura(zoneIndex: number): HammerSpec?
	return HAMMER_SPECS[zoneIndex]
end

return GobblerIndexConfig
