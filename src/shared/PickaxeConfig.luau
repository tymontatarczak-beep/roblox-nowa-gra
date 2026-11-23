--!strict
-- Extensible pickaxe configuration (World 1 starter + 5 shop rarities).
-- To add future worlds, append new entries to `List` with `World = 2`, etc.

export type Rarity = "Starter" | "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Cosmic"

export type Pickaxe = {
	Id: string,
	Name: string,
	Rarity: Rarity,
	Price: number,
	StrengthMult: number,
	InShop: boolean,
	World: number,
}

export type RarityStyle = {
	Color: Color3,
	Hex: string,
	CardTop: Color3,
	CardBottom: Color3,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local RARITY_STYLES: { [Rarity]: RarityStyle } = {
	Starter = {
		Color = rgb(218, 174, 118),
		Hex = "#DAAE76",
		CardTop = rgb(184, 142, 94),
		CardBottom = rgb(120, 86, 52),
	},
	Common = {
		Color = rgb(185, 192, 204),
		Hex = "#B9C0CC",
		CardTop = rgb(168, 176, 192),
		CardBottom = rgb(98, 106, 122),
	},
	Uncommon = {
		Color = rgb(78, 235, 96),
		Hex = "#4EEB60",
		CardTop = rgb(72, 224, 98),
		CardBottom = rgb(26, 144, 58),
	},
	Rare = {
		Color = rgb(58, 175, 255),
		Hex = "#3AAFFF",
		CardTop = rgb(58, 176, 255),
		CardBottom = rgb(22, 96, 212),
	},
	Epic = {
		Color = rgb(198, 82, 255),
		Hex = "#C652FF",
		CardTop = rgb(196, 78, 255),
		CardBottom = rgb(108, 32, 196),
	},
	Legendary = {
		Color = rgb(255, 208, 42),
		Hex = "#FFD02A",
		CardTop = rgb(255, 216, 62),
		CardBottom = rgb(224, 124, 16),
	},
	Cosmic = {
		Color = rgb(168, 59, 255),
		Hex = "#A83BFF",
		CardTop = rgb(212, 107, 255),
		CardBottom = rgb(91, 23, 184),
	},
}

local List: { Pickaxe } = {
	{
		Id = "WoodenPickaxe",
		Name = "Wooden Pickaxe",
		Rarity = "Starter",
		Price = 0,
		StrengthMult = 1.0,
		InShop = false,
		World = 1,
	},
	{
		Id = "StonePickaxe",
		Name = "Stone Pickaxe",
		Rarity = "Common",
		Price = 1500,
		StrengthMult = 1.5,
		InShop = true,
		World = 1,
	},
	{
		Id = "MossyPickaxe",
		Name = "Mossy Pickaxe",
		Rarity = "Uncommon",
		Price = 15000,
		StrengthMult = 2.0,
		InShop = true,
		World = 1,
	},
	{
		Id = "AquaPickaxe",
		Name = "Aqua Pickaxe",
		Rarity = "Rare",
		Price = 120000,
		StrengthMult = 2.5,
		InShop = true,
		World = 1,
	},
	{
		Id = "AmethystPickaxe",
		Name = "Amethyst Pickaxe",
		Rarity = "Epic",
		Price = 850000,
		StrengthMult = 3.0,
		InShop = true,
		World = 1,
	},
	{
		Id = "SolarPickaxe",
		Name = "Solar Pickaxe",
		Rarity = "Legendary",
		Price = 5000000,
		StrengthMult = 3.5,
		InShop = true,
		World = 1,
	},
}

local ShopList: { Pickaxe } = {}
local ById: { [string]: Pickaxe } = {}
local ByName: { [string]: Pickaxe } = {}

for _, pickaxe in List do
	ById[pickaxe.Id] = pickaxe
	ByName[pickaxe.Name] = pickaxe
	if pickaxe.InShop then
		table.insert(ShopList, pickaxe)
	end
end

local DefaultId = "WoodenPickaxe"

local PickaxeConfig = {}
PickaxeConfig.List = List
PickaxeConfig.ShopList = ShopList
PickaxeConfig.ById = ById
PickaxeConfig.ByName = ByName
PickaxeConfig.DefaultId = DefaultId
PickaxeConfig.Default = DefaultId
PickaxeConfig.RarityStyles = RARITY_STYLES

function PickaxeConfig.Get(idOrName: string?): Pickaxe?
	if type(idOrName) ~= "string" then
		return nil
	end
	return ById[idOrName] or ByName[idOrName]
end

function PickaxeConfig.GetOrDefault(idOrName: string?): Pickaxe
	return PickaxeConfig.Get(idOrName) or ById[DefaultId]
end

function PickaxeConfig.GetRarityStyle(rarity: Rarity): RarityStyle
	return RARITY_STYLES[rarity] or RARITY_STYLES.Common
end

function PickaxeConfig.GetRarityColor(rarity: Rarity): Color3
	return PickaxeConfig.GetRarityStyle(rarity).Color
end

function PickaxeConfig.GetRarityHex(rarity: Rarity): string
	return PickaxeConfig.GetRarityStyle(rarity).Hex
end

local SUFFIXES = { "", "K", "M", "B", "T", "Qa" }

function PickaxeConfig.FormatCash(amount: number): string
	local absN = math.abs(amount)
	if absN < 1000 then
		return "$" .. tostring(math.floor(amount + 0.5))
	end
	local tier = math.min(math.floor(math.log10(absN) / 3), #SUFFIXES - 1)
	local scaled = amount / (10 ^ (tier * 3))
	local text = string.format("%.1f", scaled):gsub("%.0$", "")
	return "$" .. text .. SUFFIXES[tier + 1]
end

function PickaxeConfig.FormatMult(mult: number): string
	local rounded = math.floor(mult * 10 + 0.5) / 10
	if rounded == math.floor(rounded) then
		return "x" .. tostring(math.floor(rounded))
	end
	return "x" .. string.format("%.1f", rounded)
end

return PickaxeConfig
