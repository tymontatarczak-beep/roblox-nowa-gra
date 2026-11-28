--!strict
-- Central Robux Shop configuration (ReplicatedStorage/Shared/ShopConfig).
-- Paste your real Developer Product IDs and Gamepass IDs from Roblox Creator Hub below.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))

local ShopConfig = {}

-- ============================================================================
-- PRODUCTION MODE (Free Studio test purchases are permanently disabled)
-- ============================================================================
ShopConfig.TEST_FREE_PURCHASES = false

-- Temporary test toggle: when true (in Roblox Studio), resets all test shop purchases
-- (2x Cash, 2x Faster Orbs, Double Your Strength, Upgraded Training Rock) on every rejoin
-- so you can test buying from scratch each session. Set to `false` before release!
ShopConfig.RESET_SHOP_ON_REJOIN = false

-- ============================================================================
-- DEVELOPER PRODUCT IDS (Paste your real IDs from Roblox Creator Hub here!)
-- ============================================================================
local PRODUCT_IDS: { [string]: number } = {
	-- Featured: Magic Orb (0s hatch cooldown, delivered to Orb inventory)
	MagicOrb_1 = 0, -- TODO: Paste Developer Product ID for "Magic Orb (1x)" (79 Robux)
	MagicOrb_3 = 0, -- TODO: Paste Developer Product ID for "Magic Orb (3x)" (199 Robux)
	MagicOrb_10 = 0, -- TODO: Paste Developer Product ID for "Magic Orb (10x)" (599 Robux)

	-- Strength Section
	DoubleStrength = 0, -- TODO: Paste Developer Product ID for "Double Your Strength" (99 Robux)
	UpgradeRock = 0, -- TODO: Paste Developer Product ID for "Upgrade Training Rock" (49 Robux)
	StrengthPack_Small = 0, -- TODO: Paste Developer Product ID for "Starter Strength Pack" (29 Robux)
	StrengthPack_Medium = 0, -- TODO: Paste Developer Product ID for "Medium Strength Pack" (79 Robux)
	StrengthPack_Mega = 0, -- TODO: Paste Developer Product ID for "Mega Strength Pack" (199 Robux)

	-- Cash Section
	CashPack_Small = 0, -- TODO: Paste Developer Product ID for "Small Cash Pack" (29 Robux)
	CashPack_Medium = 0, -- TODO: Paste Developer Product ID for "Medium Cash Pack" (79 Robux)
	CashPack_Big = 0, -- TODO: Paste Developer Product ID for "Big Cash Pack" (199 Robux)

	-- Potions Section (5 min each)
	Potion_Speed = 0, -- TODO: Paste Developer Product ID for "x2 Speed Potion (5m)" (19 Robux)
	Potion_Strength = 0, -- TODO: Paste Developer Product ID for "x2 Strength Potion (5m)" (25 Robux)
	Potion_Cash = 0, -- TODO: Paste Developer Product ID for "x2 Cash Potion (5m)" (29 Robux)
	Potion_Bundle = 0, -- TODO: Paste Developer Product ID for "All Potions Bundle (x3)" (59 Robux)
}

ShopConfig.ProductIds = PRODUCT_IDS

-- ============================================================================
-- GAMEPASS IDS (Paste your real Gamepass IDs from Roblox Creator Hub here!)
-- ============================================================================
local GAMEPASS_IDS: { [string]: number } = {
	FasterOrbs = 0, -- TODO: Paste Gamepass ID for "2x Faster Orbs" (149 Robux) from Creator Hub
	DoubleCash = 0, -- TODO: Paste Gamepass ID for "2x Cash" (199 Robux) from Creator Hub
}

ShopConfig.GamepassIds = GAMEPASS_IDS

-- ============================================================================
-- TYPES
-- ============================================================================

export type ProductKind = "MagicOrb" | "DoubleStrength" | "UpgradeRock" | "StrengthPack" | "CashPack" | "Potion" | "PotionBundle"

export type ShopProduct = {
	Key: string,
	DisplayName: string,
	Subtitle: string?,
	Kind: ProductKind,
	ProductId: number,
	RobuxPrice: number,
	Amount: number, -- Orb count, Strength amount, Cash amount, duration seconds, or 1 for upgrades
	PotionKey: string?,
	Badge: string?,
}

export type ShopGamepass = {
	Key: string,
	DisplayName: string,
	Description: string,
	GamepassId: number,
	RobuxPrice: number,
	AttributeName: string,
	Badge: string?,
	TierColorTop: Color3,
	TierColorBot: Color3,
}

export type MagicOrbPet = {
	Key: string,
	DisplayName: string,
	Rarity: MeteorConfig.Rarity,
	Chance: number, -- Percentage (all entries sum to 100.0)
	ZoneIndex: number,
	MeteorId: number,
	Badge: string?,
	IsTopPet: boolean?,
}

-- ============================================================================
-- GAMEPASSES CATALOG
-- ============================================================================
local GAMEPASSES: { ShopGamepass } = {
	{
		Key = "FasterOrbs",
		DisplayName = "2x Faster Orbs",
		Description = "All regular Orbs hatch 2x faster!",
		GamepassId = GAMEPASS_IDS.FasterOrbs,
		RobuxPrice = 149,
		AttributeName = "OwnsFasterOrbs",
		Badge = "POPULAR",
		TierColorTop = Color3.fromRGB(92, 214, 255),
		TierColorBot = Color3.fromRGB(122, 56, 238),
	},
	{
		Key = "DoubleCash",
		DisplayName = "2x Cash",
		Description = "Permanently 2x Cash from Gobblers, selling & rewards!",
		GamepassId = GAMEPASS_IDS.DoubleCash,
		RobuxPrice = 199,
		AttributeName = "OwnsDoubleCash",
		Badge = "BEST VALUE",
		TierColorTop = Color3.fromRGB(255, 224, 68),
		TierColorBot = Color3.fromRGB(36, 198, 86),
	},
}

ShopConfig.Gamepasses = GAMEPASSES

-- ============================================================================
-- FEATURED: MAGIC ORB (0s hatch cooldown, Princess / Fantasy theme, Zone 3 balanced $/s)
-- ============================================================================
ShopConfig.MagicOrb = {
	Title = "MAGIC ORB",
	Subtitle = "Instant 0s Hatch!",
	CountdownSeconds = 6 * 86400 + 19 * 3600 + 20 * 60 + 50, -- Cosmetic countdown display
	MinSizeRoll = 1500, -- Robux Magic Orbs never roll tiny micro weights
	Pool = {
		{
			Key = "MagicFairy",
			DisplayName = "Magic Fairy",
			Rarity = "Rare",
			Chance = 40.0,
			ZoneIndex = 3,
			MeteorId = 3,
		},
		{
			Key = "MagicPixie",
			DisplayName = "Magic Pixie",
			Rarity = "Rare",
			Chance = 26.0,
			ZoneIndex = 3,
			MeteorId = 3,
		},
		{
			Key = "MagicUnicorn",
			DisplayName = "Magic Unicorn",
			Rarity = "Epic",
			Chance = 18.0,
			ZoneIndex = 3,
			MeteorId = 4,
		},
		{
			Key = "MagicWizard",
			DisplayName = "Magic Wizard",
			Rarity = "Epic",
			Chance = 11.0,
			ZoneIndex = 3,
			MeteorId = 4,
		},
		{
			Key = "MagicPrincess",
			DisplayName = "Magic Princess",
			Rarity = "Legendary",
			Chance = 4.5,
			ZoneIndex = 3,
			MeteorId = 5,
		},
		{
			Key = "MagicQueen",
			DisplayName = "Magic Queen",
			Rarity = "Mythic",
			Chance = 0.5,
			ZoneIndex = 3,
			MeteorId = 6,
			Badge = "MAGIC",
			IsTopPet = true,
		},
	} :: { MagicOrbPet },
	BuyButtons = {
		{
			Key = "MagicOrb_1",
			Label = "1 Orb",
			Count = 1,
			RobuxPrice = 79,
		},
		{
			Key = "MagicOrb_3",
			Label = "3 Orbs",
			Count = 3,
			RobuxPrice = 199,
		},
		{
			Key = "MagicOrb_10",
			Label = "10 Orbs",
			Count = 10,
			RobuxPrice = 599,
		},
	},
}

-- ============================================================================
-- STRENGTH & CASH CONFIG
-- ============================================================================
ShopConfig.DoubleStrength = {
	Key = "DoubleStrength",
	RobuxPrice = 99,
	MaxDoubles = 10, -- Up to x1024 (2^10)
}

ShopConfig.UpgradeRock = {
	Key = "UpgradeRock",
	RobuxPrice = 49,
}

ShopConfig.StrengthPacks = {
	{
		Key = "StrengthPack_Small",
		DisplayName = "Starter Strength",
		Amount = 250,
		RobuxPrice = 29,
		TierColorTop = Color3.fromRGB(92, 214, 255),
		TierColorBot = Color3.fromRGB(34, 132, 238),
	},
	{
		Key = "StrengthPack_Medium",
		DisplayName = "Medium Strength",
		Amount = 1500,
		RobuxPrice = 79,
		Badge = "POPULAR",
		TierColorTop = Color3.fromRGB(204, 108, 255),
		TierColorBot = Color3.fromRGB(118, 42, 224),
	},
	{
		Key = "StrengthPack_Mega",
		DisplayName = "Mega Strength",
		Amount = 6000,
		RobuxPrice = 199,
		Badge = "BEST VALUE",
		TierColorTop = Color3.fromRGB(255, 206, 62),
		TierColorBot = Color3.fromRGB(238, 114, 24),
	},
}

ShopConfig.CashPacks = {
	{
		Key = "CashPack_Small",
		DisplayName = "Small Cash Pack",
		Amount = 2500,
		RobuxPrice = 29,
		TierColorTop = Color3.fromRGB(102, 246, 128),
		TierColorBot = Color3.fromRGB(32, 186, 68),
	},
	{
		Key = "CashPack_Medium",
		DisplayName = "Medium Cash Pack",
		Amount = 15000,
		RobuxPrice = 79,
		Badge = "POPULAR",
		TierColorTop = Color3.fromRGB(64, 232, 198),
		TierColorBot = Color3.fromRGB(22, 152, 148),
	},
	{
		Key = "CashPack_Big",
		DisplayName = "Big Cash Pack",
		Amount = 65000,
		RobuxPrice = 199,
		Badge = "BEST VALUE",
		TierColorTop = Color3.fromRGB(255, 222, 72),
		TierColorBot = Color3.fromRGB(236, 142, 22),
	},
}

ShopConfig.Potions = {
	{
		Key = "Potion_Speed",
		PotionKey = "Speed",
		DisplayName = "x2 Speed Potion",
		DurationLabel = "5 min",
		Description = "2x Walk Speed",
		RobuxPrice = 19,
		LiquidColor = Color3.fromRGB(58, 224, 255),
		TierColorTop = Color3.fromRGB(72, 232, 255),
		TierColorBot = Color3.fromRGB(26, 128, 242),
	},
	{
		Key = "Potion_Strength",
		PotionKey = "Strength",
		DisplayName = "x2 Strength Potion",
		DurationLabel = "5 min",
		Description = "2x Training Strength",
		RobuxPrice = 25,
		LiquidColor = Color3.fromRGB(246, 78, 220),
		TierColorTop = Color3.fromRGB(255, 96, 224),
		TierColorBot = Color3.fromRGB(154, 36, 228),
	},
	{
		Key = "Potion_Cash",
		PotionKey = "Cash",
		DisplayName = "x2 Cash Potion",
		DurationLabel = "5 min",
		Description = "2x All Cash",
		RobuxPrice = 29,
		LiquidColor = Color3.fromRGB(72, 248, 96),
		TierColorTop = Color3.fromRGB(98, 252, 114),
		TierColorBot = Color3.fromRGB(26, 182, 58),
	},
	{
		Key = "Potion_Bundle",
		PotionKey = "All",
		DisplayName = "All Potions Bundle",
		DurationLabel = "x3 (5 min each)",
		Description = "Speed + Strength + Cash!",
		RobuxPrice = 59,
		Badge = "BEST VALUE",
		LiquidColor = Color3.fromRGB(255, 214, 62),
		TierColorTop = Color3.fromRGB(255, 212, 68),
		TierColorBot = Color3.fromRGB(228, 92, 214),
	},
}

-- ============================================================================
-- UNIFIED PRODUCT CATALOG & LOOKUPS
-- ============================================================================
local PRODUCTS: { ShopProduct } = {
	{
		Key = "MagicOrb_1",
		DisplayName = "Magic Orb (1x)",
		Subtitle = "1 Instant-Hatch Magic Orb",
		Kind = "MagicOrb",
		ProductId = PRODUCT_IDS.MagicOrb_1,
		RobuxPrice = 79,
		Amount = 1,
	},
	{
		Key = "MagicOrb_3",
		DisplayName = "Magic Orb (3x)",
		Subtitle = "3 Instant-Hatch Magic Orbs",
		Kind = "MagicOrb",
		ProductId = PRODUCT_IDS.MagicOrb_3,
		RobuxPrice = 199,
		Amount = 3,
	},
	{
		Key = "MagicOrb_10",
		DisplayName = "Magic Orb (10x)",
		Subtitle = "10 Instant-Hatch Magic Orbs",
		Kind = "MagicOrb",
		ProductId = PRODUCT_IDS.MagicOrb_10,
		RobuxPrice = 599,
		Amount = 10,
	},
	{
		Key = "DoubleStrength",
		DisplayName = "Double Your Strength",
		Subtitle = "Permanently 2x Training Strength",
		Kind = "DoubleStrength",
		ProductId = PRODUCT_IDS.DoubleStrength,
		RobuxPrice = 99,
		Amount = 1,
	},
	{
		Key = "UpgradeRock",
		DisplayName = "Upgrade Training Rock",
		Subtitle = "Instant Next Rock Level",
		Kind = "UpgradeRock",
		ProductId = PRODUCT_IDS.UpgradeRock,
		RobuxPrice = 49,
		Amount = 1,
	},
	{
		Key = "StrengthPack_Small",
		DisplayName = "Starter Strength Pack",
		Subtitle = "+250 Strength",
		Kind = "StrengthPack",
		ProductId = PRODUCT_IDS.StrengthPack_Small,
		RobuxPrice = 29,
		Amount = 250,
	},
	{
		Key = "StrengthPack_Medium",
		DisplayName = "Medium Strength Pack",
		Subtitle = "+1,500 Strength",
		Kind = "StrengthPack",
		ProductId = PRODUCT_IDS.StrengthPack_Medium,
		RobuxPrice = 79,
		Amount = 1500,
	},
	{
		Key = "StrengthPack_Mega",
		DisplayName = "Mega Strength Pack",
		Subtitle = "+6,000 Strength",
		Kind = "StrengthPack",
		ProductId = PRODUCT_IDS.StrengthPack_Mega,
		RobuxPrice = 199,
		Amount = 6000,
	},
	{
		Key = "CashPack_Small",
		DisplayName = "Small Cash Pack",
		Subtitle = "+$2,500 Cash",
		Kind = "CashPack",
		ProductId = PRODUCT_IDS.CashPack_Small,
		RobuxPrice = 29,
		Amount = 2500,
	},
	{
		Key = "CashPack_Medium",
		DisplayName = "Medium Cash Pack",
		Subtitle = "+$15,000 Cash",
		Kind = "CashPack",
		ProductId = PRODUCT_IDS.CashPack_Medium,
		RobuxPrice = 79,
		Amount = 15000,
	},
	{
		Key = "CashPack_Big",
		DisplayName = "Big Cash Pack",
		Subtitle = "+$65,000 Cash",
		Kind = "CashPack",
		ProductId = PRODUCT_IDS.CashPack_Big,
		RobuxPrice = 199,
		Amount = 65000,
	},
	{
		Key = "Potion_Speed",
		DisplayName = "x2 Speed Potion (5m)",
		Subtitle = "2x Walk Speed for 5 min",
		Kind = "Potion",
		PotionKey = "Speed",
		ProductId = PRODUCT_IDS.Potion_Speed,
		RobuxPrice = 19,
		Amount = 300,
	},
	{
		Key = "Potion_Strength",
		DisplayName = "x2 Strength Potion (5m)",
		Subtitle = "2x Training Strength for 5 min",
		Kind = "Potion",
		PotionKey = "Strength",
		ProductId = PRODUCT_IDS.Potion_Strength,
		RobuxPrice = 25,
		Amount = 300,
	},
	{
		Key = "Potion_Cash",
		DisplayName = "x2 Cash Potion (5m)",
		Subtitle = "2x All Cash for 5 min",
		Kind = "Potion",
		PotionKey = "Cash",
		ProductId = PRODUCT_IDS.Potion_Cash,
		RobuxPrice = 29,
		Amount = 300,
	},
	{
		Key = "Potion_Bundle",
		DisplayName = "All Potions Bundle (x3)",
		Subtitle = "All 3 Potions (+5 min each)",
		Kind = "PotionBundle",
		ProductId = PRODUCT_IDS.Potion_Bundle,
		RobuxPrice = 59,
		Amount = 300,
	},
}

local byKey: { [string]: ShopProduct } = {}
local byProductId: { [number]: ShopProduct } = {}
local gamepassByKey: { [string]: ShopGamepass } = {}
local gamepassById: { [number]: ShopGamepass } = {}

for _, prod in PRODUCTS do
	byKey[prod.Key] = prod
	if prod.ProductId > 0 then
		byProductId[prod.ProductId] = prod
	end
end

for _, gp in GAMEPASSES do
	gamepassByKey[gp.Key] = gp
	if gp.GamepassId > 0 then
		gamepassById[gp.GamepassId] = gp
	end
end

ShopConfig.Products = PRODUCTS

function ShopConfig.GetByKey(key: string): ShopProduct?
	return byKey[key]
end

function ShopConfig.GetByProductId(productId: number): ShopProduct?
	if productId <= 0 then
		return nil
	end
	return byProductId[productId]
end

function ShopConfig.GetGamepassByKey(key: string): ShopGamepass?
	return gamepassByKey[key]
end

function ShopConfig.GetGamepassById(gamepassId: number): ShopGamepass?
	if gamepassId <= 0 then
		return nil
	end
	return gamepassById[gamepassId]
end

function ShopConfig.GetStrengthMultiplier(doubles: number): number
	local clamped = math.clamp(math.floor(doubles), 0, ShopConfig.DoubleStrength.MaxDoubles)
	return math.floor(2 ^ clamped + 0.5)
end

-- Weighted roll for one Magic Orb Gobbler using ShopConfig.MagicOrb.Pool chances.
function ShopConfig.RollMagicOrbPet(rng: Random?): MagicOrbPet
	local pool = ShopConfig.MagicOrb.Pool
	local total = 0
	for _, entry in pool do
		total += entry.Chance
	end
	local roll = if rng then rng:NextNumber(0, total) else math.random() * total
	local acc = 0
	for _, entry in pool do
		acc += entry.Chance
		if roll <= acc then
			return entry
		end
	end
	return pool[1]
end

return ShopConfig
