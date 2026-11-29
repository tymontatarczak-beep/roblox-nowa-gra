--!strict
-- Central Robux Shop configuration (ReplicatedStorage/Shared/ShopConfig).
-- Paste your real Developer Product IDs and Gamepass IDs from Roblox Creator Hub below.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeteorConfig = require(Shared:WaitForChild("MeteorConfig"))

local ShopConfig = {}

-- ============================================================================
-- TESTING / QA FLAGS (!!! PRZED PUBLIKACJĄ NA ŻYWO USTAW NA `false` !!!)
-- ============================================================================
-- Temporary test toggle: when true (in Roblox Studio ONLY), resets shop state
-- (2x Cash, 2x Faster Orbs, Double Your Strength, Upgraded Training Rock) on every rejoin
-- so you can test buying from scratch each session. Must remain `false` in production!
ShopConfig.RESET_SHOP_ON_REJOIN = false

-- !!! PRZED PUBLIKACJĄ GRY DLA GRACZY PRZEŁĄCZ NA `false` !!!
-- Gdy `true`, Gamepassy są traktowane przy wejściu jako NIEposiadane (pomija
-- MarketplaceService:UserOwnsGamePassAsync), dzięki czemu konto twórcy / testowe
-- widzi w sklepie cenę Robux zamiast "OWNED!", a kliknięcie wywołuje PromptGamePassPurchase.
-- Domyślnie działa TYLKO w Roblox Studio (bezpieczne na produkcji, dopóki ALLOW_LIVE = false).
ShopConfig.FORCE_GAMEPASS_UNOWNED_FOR_TESTING = true

-- !!! ZAWSZE `false` NA PRODUKCJI !!!
-- Ustaw `true` wyłącznie na czas ręcznych testów na prywatnym opublikowanym serwerze
-- (wtedy zadziała tylko dla `game.CreatorId` lub ID wpisanych w `FORCE_GAMEPASS_UNOWNED_USER_IDS`).
ShopConfig.FORCE_GAMEPASS_UNOWNED_ALLOW_LIVE = false

-- Opcjonalna lista UserId objętych trybem testowym Gamepassów.
-- Pusta tabela `{}` = wszystkie konta w Studio (lub wyłącznie `game.CreatorId` gdy ALLOW_LIVE = true).
-- Przykład: `[12345678] = true`
ShopConfig.FORCE_GAMEPASS_UNOWNED_USER_IDS = {} :: { [number]: boolean }

-- Opcjonalna lista kluczy Gamepassów do wymuszenia jako nieposiadane.
-- Pusta tabela `{}` = WSZYSTKIE Gamepassy z katalogu (`FasterOrbs`, `DoubleCash`).
-- Przykład: `FasterOrbs = true`
ShopConfig.FORCE_GAMEPASS_UNOWNED_KEYS = {} :: { [string]: boolean }

-- ============================================================================
-- DEVELOPER PRODUCT IDS (Production IDs from Roblox Creator Hub)
-- ============================================================================
local PRODUCT_IDS: { [string]: number } = {
	-- Featured: Magic Orb (0s hatch cooldown, delivered to Orb inventory)
	MagicOrb_1 = 3737362485, -- "Magic Orb (1x)" (79 Robux)
	MagicOrb_3 = 3737362659, -- "Magic Orb (3x)" (199 Robux)
	MagicOrb_10 = 3737362768, -- "Magic Orb (10x)" (599 Robux)

	-- Strength Section (6-tier progressive Double Your Strength ladder)
	DoubleStrength_x2 = 3737365743, -- "Double Your Strength (x2)" (3 Robux)
	DoubleStrength_x4 = 3737365779, -- "Double Your Strength (x4)" (9 Robux)
	DoubleStrength_x8 = 3737365810, -- "Double Your Strength (x8)" (25 Robux)
	DoubleStrength_x16 = 3737365852, -- "Double Your Strength (x16)" (49 Robux)
	DoubleStrength_x32 = 3737365890, -- "Double Your Strength (x32)" (99 Robux)
	DoubleStrength_x64 = 3737365919, -- "Double Your Strength (x64)" (199 Robux)

	-- Training Rock Upgrades (4-tier progressive ladder: Lv.2 .. Lv.5)
	UpgradeRock_Lv2 = 3737373621, -- "Golden Vein Rock (Lv.2)" (49 Robux)
	UpgradeRock_Lv3 = 3737373660, -- "Emerald Crystal Rock (Lv.3)" (149 Robux)
	UpgradeRock_Lv4 = 3737373711, -- "Lava Core Rock (Lv.4)" (299 Robux)
	UpgradeRock_Lv5 = 3737373765, -- "Cosmic Crystal Rock (Lv.5)" (499 Robux)

	-- Strength Packs
	StrengthPack_Small = 3737366017, -- "Small Strength Pack" (29 Robux)
	StrengthPack_Medium = 3737366048, -- "Medium Strength Pack" (79 Robux)
	StrengthPack_Mega = 3737366096, -- "Mega Strength Pack" (199 Robux)

	-- Cash Packs
	CashPack_Small = 3737366175, -- "Small Cash Pack" (29 Robux)
	CashPack_Medium = 3737366270, -- "Medium Cash Pack" (79 Robux)
	CashPack_Big = 3737366334, -- "Mega Cash Pack" (199 Robux)

	-- Potions Section (5 min each)
	Potion_Speed = 3737366387, -- "x2 Speed Potion (5m)" (19 Robux)
	Potion_Strength = 3737366438, -- "x2 Strength Potion (5m)" (25 Robux)
	Potion_Cash = 3737366481, -- "x2 Cash Potion (5m)" (29 Robux)
	Potion_Bundle = 3737366533, -- "All Potions Bundle (x3)" (59 Robux)
}

ShopConfig.ProductIds = PRODUCT_IDS

-- ============================================================================
-- GAMEPASS IDS (Production IDs from Roblox Creator Hub)
-- ============================================================================
local GAMEPASS_IDS: { [string]: number } = {
	FasterOrbs = 2098315931, -- "2x Faster Orbs" (149 Robux)
	DoubleCash = 2101891216, -- "2x Cash" (199 Robux)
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

export type DoubleStrengthTier = {
	Level: number, -- 1..6
	Key: string,
	Multiplier: number, -- 2, 4, 8, 16, 32, 64
	RobuxPrice: number,
	ProductId: number,
}

export type UpgradeRockTier = {
	TargetLevel: number, -- 2..5
	Key: string,
	DisplayName: string,
	RobuxPrice: number,
	ProductId: number,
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
local DOUBLE_STRENGTH_TIERS: { DoubleStrengthTier } = {
	{
		Level = 1,
		Key = "DoubleStrength_x2",
		Multiplier = 2,
		RobuxPrice = 3,
		ProductId = PRODUCT_IDS.DoubleStrength_x2,
	},
	{
		Level = 2,
		Key = "DoubleStrength_x4",
		Multiplier = 4,
		RobuxPrice = 9,
		ProductId = PRODUCT_IDS.DoubleStrength_x4,
	},
	{
		Level = 3,
		Key = "DoubleStrength_x8",
		Multiplier = 8,
		RobuxPrice = 25,
		ProductId = PRODUCT_IDS.DoubleStrength_x8,
	},
	{
		Level = 4,
		Key = "DoubleStrength_x16",
		Multiplier = 16,
		RobuxPrice = 49,
		ProductId = PRODUCT_IDS.DoubleStrength_x16,
	},
	{
		Level = 5,
		Key = "DoubleStrength_x32",
		Multiplier = 32,
		RobuxPrice = 99,
		ProductId = PRODUCT_IDS.DoubleStrength_x32,
	},
	{
		Level = 6,
		Key = "DoubleStrength_x64",
		Multiplier = 64,
		RobuxPrice = 199,
		ProductId = PRODUCT_IDS.DoubleStrength_x64,
	},
}

ShopConfig.DoubleStrength = {
	MaxDoubles = #DOUBLE_STRENGTH_TIERS, -- 6 tiers: x2, x4, x8, x16, x32, x64
	Tiers = DOUBLE_STRENGTH_TIERS,
}

local UPGRADE_ROCK_TIERS: { UpgradeRockTier } = {
	{
		TargetLevel = 2,
		Key = "UpgradeRock_Lv2",
		DisplayName = "Golden Vein Rock",
		RobuxPrice = 49,
		ProductId = PRODUCT_IDS.UpgradeRock_Lv2,
	},
	{
		TargetLevel = 3,
		Key = "UpgradeRock_Lv3",
		DisplayName = "Emerald Crystal Rock",
		RobuxPrice = 149,
		ProductId = PRODUCT_IDS.UpgradeRock_Lv3,
	},
	{
		TargetLevel = 4,
		Key = "UpgradeRock_Lv4",
		DisplayName = "Lava Core Rock",
		RobuxPrice = 299,
		ProductId = PRODUCT_IDS.UpgradeRock_Lv4,
	},
	{
		TargetLevel = 5,
		Key = "UpgradeRock_Lv5",
		DisplayName = "Cosmic Crystal Rock",
		RobuxPrice = 499,
		ProductId = PRODUCT_IDS.UpgradeRock_Lv5,
	},
}

ShopConfig.UpgradeRock = {
	MaxLevel = 5,
	Tiers = UPGRADE_ROCK_TIERS,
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
		Key = "DoubleStrength_x2",
		DisplayName = "Double Your Strength (x2)",
		Subtitle = "Permanently x2 Training Strength",
		Kind = "DoubleStrength",
		ProductId = PRODUCT_IDS.DoubleStrength_x2,
		RobuxPrice = 3,
		Amount = 1,
	},
	{
		Key = "DoubleStrength_x4",
		DisplayName = "Double Your Strength (x4)",
		Subtitle = "Permanently x4 Training Strength",
		Kind = "DoubleStrength",
		ProductId = PRODUCT_IDS.DoubleStrength_x4,
		RobuxPrice = 9,
		Amount = 2,
	},
	{
		Key = "DoubleStrength_x8",
		DisplayName = "Double Your Strength (x8)",
		Subtitle = "Permanently x8 Training Strength",
		Kind = "DoubleStrength",
		ProductId = PRODUCT_IDS.DoubleStrength_x8,
		RobuxPrice = 25,
		Amount = 3,
	},
	{
		Key = "DoubleStrength_x16",
		DisplayName = "Double Your Strength (x16)",
		Subtitle = "Permanently x16 Training Strength",
		Kind = "DoubleStrength",
		ProductId = PRODUCT_IDS.DoubleStrength_x16,
		RobuxPrice = 49,
		Amount = 4,
	},
	{
		Key = "DoubleStrength_x32",
		DisplayName = "Double Your Strength (x32)",
		Subtitle = "Permanently x32 Training Strength",
		Kind = "DoubleStrength",
		ProductId = PRODUCT_IDS.DoubleStrength_x32,
		RobuxPrice = 99,
		Amount = 5,
	},
	{
		Key = "DoubleStrength_x64",
		DisplayName = "Double Your Strength (x64)",
		Subtitle = "Permanently x64 Training Strength",
		Kind = "DoubleStrength",
		ProductId = PRODUCT_IDS.DoubleStrength_x64,
		RobuxPrice = 199,
		Amount = 6,
	},
	{
		Key = "UpgradeRock_Lv2",
		DisplayName = "Golden Vein Rock (Lv.2)",
		Subtitle = "Upgrade Training Rock to Level 2",
		Kind = "UpgradeRock",
		ProductId = PRODUCT_IDS.UpgradeRock_Lv2,
		RobuxPrice = 49,
		Amount = 2,
	},
	{
		Key = "UpgradeRock_Lv3",
		DisplayName = "Emerald Crystal Rock (Lv.3)",
		Subtitle = "Upgrade Training Rock to Level 3",
		Kind = "UpgradeRock",
		ProductId = PRODUCT_IDS.UpgradeRock_Lv3,
		RobuxPrice = 149,
		Amount = 3,
	},
	{
		Key = "UpgradeRock_Lv4",
		DisplayName = "Lava Core Rock (Lv.4)",
		Subtitle = "Upgrade Training Rock to Level 4",
		Kind = "UpgradeRock",
		ProductId = PRODUCT_IDS.UpgradeRock_Lv4,
		RobuxPrice = 299,
		Amount = 4,
	},
	{
		Key = "UpgradeRock_Lv5",
		DisplayName = "Cosmic Crystal Rock (Lv.5)",
		Subtitle = "Upgrade Training Rock to Level 5",
		Kind = "UpgradeRock",
		ProductId = PRODUCT_IDS.UpgradeRock_Lv5,
		RobuxPrice = 499,
		Amount = 5,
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
	if clamped <= 0 then
		return 1
	end
	local tier = DOUBLE_STRENGTH_TIERS[clamped]
	return if tier then tier.Multiplier else math.floor(2 ^ clamped + 0.5)
end

function ShopConfig.GetNextDoubleStrengthTier(doubles: number): DoubleStrengthTier?
	local clamped = math.clamp(math.floor(doubles), 0, ShopConfig.DoubleStrength.MaxDoubles)
	return DOUBLE_STRENGTH_TIERS[clamped + 1]
end

function ShopConfig.CanPurchaseDoubleStrength(doubles: number, productKey: string): (boolean, DoubleStrengthTier?)
	local nextTier = ShopConfig.GetNextDoubleStrengthTier(doubles)
	if not nextTier then
		return false, nil
	end
	return nextTier.Key == productKey, nextTier
end

function ShopConfig.GetNextUpgradeRockTier(currentLevel: number): UpgradeRockTier?
	local nextLevel = math.floor(currentLevel) + 1
	for _, tier in UPGRADE_ROCK_TIERS do
		if tier.TargetLevel == nextLevel then
			return tier
		end
	end
	return nil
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

-- Returns true when a Gamepass should be treated as UNOWNED for QA/creator testing.
-- Ignores live servers unless `FORCE_GAMEPASS_UNOWNED_ALLOW_LIVE` is explicitly enabled.
function ShopConfig.IsGamepassForcedUnownedForTesting(userId: number, gamepassKey: string?): boolean
	if ShopConfig.FORCE_GAMEPASS_UNOWNED_FOR_TESTING ~= true then
		return false
	end
	if not RunService:IsStudio() and ShopConfig.FORCE_GAMEPASS_UNOWNED_ALLOW_LIVE ~= true then
		return false
	end
	if gamepassKey ~= nil and next(ShopConfig.FORCE_GAMEPASS_UNOWNED_KEYS) ~= nil then
		if ShopConfig.FORCE_GAMEPASS_UNOWNED_KEYS[gamepassKey] ~= true then
			return false
		end
	end
	if next(ShopConfig.FORCE_GAMEPASS_UNOWNED_USER_IDS) ~= nil then
		return ShopConfig.FORCE_GAMEPASS_UNOWNED_USER_IDS[userId] == true
	end
	if RunService:IsStudio() then
		return true
	end
	return game.CreatorId > 0 and userId == game.CreatorId
end

return ShopConfig
