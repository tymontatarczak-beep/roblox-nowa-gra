--!strict
-- Server-authoritative Fuse Machine handler:
-- Listens on FuseGobblersRequest({ id1, id2, id3 }), strictly validates ownership of 3 unique
-- inventory Goobers (never placed base Goobers), removes them (and clears held item if equipped),
-- rolls upgraded Orb rarity & Size (1..10,000) with Luck & Lucky Size Boost, grants the new Orb
-- into CoreInventory, fires FuseResultEvent for the 1.5s client UI reveal, and sends a candy toast.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))
local GooberConfig = require(Shared:WaitForChild("GooberConfig"))
local ZoneConfig = require(Shared:WaitForChild("ZoneConfig"))
local CoreInventory = require(script.Parent.CoreInventory)
local HeldItem = require(script.Parent.HeldItem)
local Remotes = require(script.Parent.Remotes)

local fuseRequestRemote = Remotes.Get("FuseGobblersRequest")
local fuseResultRemote = Remotes.Get("FuseResultEvent")
local noticeRemote = Remotes.Get("Notice")

local COOLDOWN_SECONDS = 1.6
local REVEAL_NOTICE_DELAY = 1.5

local RARITY_TO_RANK: { [MeteorConfig.Rarity]: number } = {
	Common = 1,
	Uncommon = 2,
	Rare = 3,
	Epic = 4,
	Legendary = 5,
	Mythic = 6,
	Cosmic = 7,
	Secret = 8,
	Eternal = 9,
}

local RANK_TO_RARITY: { MeteorConfig.Rarity } = {
	"Common",
	"Uncommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
	"Cosmic",
	"Secret",
	"Eternal",
}

local MAX_RANK = #RANK_TO_RARITY

local rng = Random.new()
local lastFuseAt: { [Player]: number } = {}

local function colorToHex(c: Color3): string
	return string.format(
		"#%02X%02X%02X",
		math.clamp(math.round(c.R * 255), 0, 255),
		math.clamp(math.round(c.G * 255), 0, 255),
		math.clamp(math.round(c.B * 255), 0, 255)
	)
end

local function pickMeteorForZoneAndRarity(zoneIndex: number, targetRarity: MeteorConfig.Rarity): (number, MeteorConfig.Meteor)
	local clampedZone = math.clamp(zoneIndex, 1, #MeteorConfig.Zones)
	local zone = MeteorConfig.GetZone(clampedZone) or MeteorConfig.Zones[1]
	local candidates: { MeteorConfig.Meteor } = {}

	for _, meteor in zone.Meteors do
		if meteor.Rarity == targetRarity then
			table.insert(candidates, meteor)
		end
	end

	if #candidates == 0 then
		-- Search across all configured zones (e.g. Zone 2 for Cosmic NebulaGobbler when fusing Zone 1 Legendaries)
		for zIdx, zCfg in MeteorConfig.Zones do
			for _, meteor in zCfg.Meteors do
				if meteor.Rarity == targetRarity then
					table.insert(candidates, meteor)
				end
			end
			if #candidates > 0 then
				clampedZone = zIdx
				zone = zCfg
				break
			end
		end
	end

	if #candidates == 0 then
		zone = MeteorConfig.Zones[1]
		clampedZone = 1
	end

	local chosen = if #candidates > 0 then candidates[rng:NextInteger(1, #candidates)] else zone.Meteors[#zone.Meteors]
	return clampedZone, chosen
end

Players.PlayerRemoving:Connect(function(player: Player)
	lastFuseAt[player] = nil
end)

fuseRequestRemote.OnServerEvent:Connect(function(player: Player, rawIds: any)
	if type(rawIds) ~= "table" then
		return
	end

	local now = os.clock()
	if (now - (lastFuseAt[player] or 0)) < COOLDOWN_SECONDS then
		return
	end

	-- Validate exactly 3 unique non-empty string IDs
	local cleanIds: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, value in rawIds do
		if type(value) ~= "string" or value == "" then
			fuseResultRemote:FireClient(player, { Success = false, Error = "Invalid selection." })
			return
		end
		if seen[value] then
			fuseResultRemote:FireClient(player, { Success = false, Error = "Select 3 different Gobblers!" })
			return
		end
		seen[value] = true
		table.insert(cleanIds, value)
	end

	if #cleanIds ~= 3 then
		fuseResultRemote:FireClient(player, { Success = false, Error = "Bring 3 Gobblers to Fuse!" })
		return
	end

	-- Verify player owns all 3 as inventory Goobers (never placed base Goobers)
	local verifiedItems: { CoreInventory.CoreItem } = {}
	for _, id in cleanIds do
		local item = CoreInventory.GetById(player, id)
		if not item or item.ItemKind ~= "Goober" then
			fuseResultRemote:FireClient(player, { Success = false, Error = "One or more Gobblers are no longer in your bag!" })
			return
		end
		table.insert(verifiedItems, item)
	end

	lastFuseAt[player] = now

	-- Atomically remove the 3 Goobers from inventory and unequip if held in hand
	local removed = CoreInventory.RemoveBatchByIds(player, cleanIds, "Goober")
	if #removed ~= 3 then
		-- Safety rollback if anything changed unexpectedly
		for _, item in removed do
			CoreInventory.RestoreGoober(player, item)
		end
		fuseResultRemote:FireClient(player, { Success = false, Error = "Fusion failed. Please try again!" })
		return
	end

	for _, item in removed do
		HeldItem.ClearIfHolding(player, item.Id)
	end

	-- Compute average rank, size, and zone from the 3 fused Gobblers
	local r1 = RARITY_TO_RANK[removed[1].Rarity] or 1
	local r2 = RARITY_TO_RANK[removed[2].Rarity] or 1
	local r3 = RARITY_TO_RANK[removed[3].Rarity] or 1
	local avgRank = (r1 + r2 + r3) / 3
	local baseRank = math.clamp(math.floor(avgRank + 0.5), 1, MAX_RANK)

	local avgSize = (removed[1].SizeLevel + removed[2].SizeLevel + removed[3].SizeLevel) / 3
	local avgZone = math.clamp(math.floor((removed[1].ZoneIndex + removed[2].ZoneIndex + removed[3].ZoneIndex) / 3 + 0.5), 1, #MeteorConfig.Zones)

	-- Roll final rarity rank & bonus size
	local finalRank: number
	local extraSizeBonus = 0
	local wasLuckyJump = false

	if r1 == MAX_RANK and r2 == MAX_RANK and r3 == MAX_RANK then
		-- 3x Mythic: guaranteed Mythic Orb with +15% to +50% bonus size
		finalRank = MAX_RANK
		extraSizeBonus = rng:NextNumber(0.15, 0.50)
	else
		local rarityRoll = rng:NextNumber()
		if rarityRoll < 0.70 then
			-- 70%: +1 tier upgrade (3x Legendary upgrades to Mythic!)
			finalRank = math.min(MAX_RANK, baseRank + 1)
		elseif rarityRoll < 0.90 then
			-- 20%: Lucky Jump (+2 tiers)
			finalRank = math.min(MAX_RANK, baseRank + 2)
			wasLuckyJump = true
		else
			-- 10%: Same tier, compensated with +25% bonus size
			finalRank = baseRank
			extraSizeBonus = 0.25
		end
	end

	local finalRarity: MeteorConfig.Rarity = RANK_TO_RARITY[finalRank] or "Common"

	-- Roll Size (1..10,000) with 10% Lucky Size Boost
	local isLuckySize = rng:NextNumber() < 0.10
	local randMult = if isLuckySize then rng:NextNumber(1.40, 1.75) else rng:NextNumber(0.85, 1.35)
	local finalSize = math.clamp(math.floor(avgSize * (randMult + extraSizeBonus) + 0.5), ZoneConfig.MIN_SIZE, ZoneConfig.MAX_SIZE)

	local chosenZone, chosenMeteor = pickMeteorForZoneAndRarity(avgZone, finalRarity)
	local addedOrb = CoreInventory.Add(player, chosenZone, chosenMeteor.Id, finalSize)
	if not addedOrb then
		-- Should never happen since 3 items were just removed, but guard safely
		for _, item in removed do
			CoreInventory.RestoreGoober(player, item)
		end
		fuseResultRemote:FireClient(player, { Success = false, Error = "Could not add fused Orb to bag!" })
		return
	end

	local weightKg = GooberConfig.CalculateWeightKg(finalSize, chosenZone)
	local rarityColorForHex = if finalRarity == "Eternal"
		then MeteorConfig.GetRarityNeonColor("Eternal")
		elseif finalRarity == "Secret" then MeteorConfig.GetRarityNeonColor("Secret")
		elseif finalRarity == "Cosmic" then MeteorConfig.GetRarityNeonColor("Cosmic")
		elseif finalRarity == "Mythic" then MeteorConfig.GetRarityNeonColor("Mythic")
		else MeteorConfig.GetRarityColor(finalRarity)
	local rarityHex = colorToHex(rarityColorForHex)

	-- Send result to client to play the 1.5s fusion animation & 3D Orb reveal
	fuseResultRemote:FireClient(player, {
		Success = true,
		ItemId = addedOrb.Id,
		ZoneIndex = addedOrb.ZoneIndex,
		MeteorId = addedOrb.MeteorId,
		MeteorType = addedOrb.MeteorType,
		Rarity = finalRarity,
		SizeLevel = finalSize,
		WeightKg = weightKg,
		WasLuckyJump = wasLuckyJump,
		WasLuckySize = isLuckySize,
	})

	-- Fire vibrant notification toast right as the 1.5s reveal completes
	task.delay(REVEAL_NOTICE_DELAY, function()
		if not player.Parent then
			return
		end
		noticeRemote:FireClient(
			player,
			string.format(
				'⚗️ Fused a <font color="%s">%s Orb</font> (<font color="#FFD43B">%s</font>)! ✨',
				rarityHex,
				finalRarity,
				ZoneConfig.FormatWeightKg(weightKg)
			)
		)
	end)
end)
