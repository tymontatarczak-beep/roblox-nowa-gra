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
	Featured: boolean?,
	Badge: string?,
}

export type RarityStyle = {
	Color: Color3,
	Hex: string,
	CardTop: Color3,
	CardBottom: Color3,
	StrokeColor: Color3,
	PillBg: Color3,
	PillText: Color3,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local RARITY_STYLES: { [Rarity]: RarityStyle } = {
	Starter = {
		Color = rgb(196, 210, 228),
		Hex = "#C4D2E4",
		CardTop = rgb(188, 200, 220),
		CardBottom = rgb(116, 128, 150),
		StrokeColor = rgb(214, 226, 244),
		PillBg = rgb(36, 44, 62),
		PillText = rgb(232, 242, 255),
	},
	Common = {
		Color = rgb(196, 212, 232),
		Hex = "#C4D4E8",
		CardTop = rgb(188, 202, 222),
		CardBottom = rgb(110, 124, 148),
		StrokeColor = rgb(216, 230, 248),
		PillBg = rgb(34, 44, 64),
		PillText = rgb(236, 244, 255),
	},
	Uncommon = {
		Color = rgb(78, 240, 102),
		Hex = "#4EF066",
		CardTop = rgb(74, 228, 104),
		CardBottom = rgb(22, 138, 54),
		StrokeColor = rgb(118, 255, 138),
		PillBg = rgb(14, 52, 26),
		PillText = rgb(146, 255, 162),
	},
	Rare = {
		Color = rgb(58, 184, 255),
		Hex = "#3AB8FF",
		CardTop = rgb(56, 182, 255),
		CardBottom = rgb(18, 88, 208),
		StrokeColor = rgb(116, 220, 255),
		PillBg = rgb(14, 38, 78),
		PillText = rgb(144, 226, 255),
	},
	Epic = {
		Color = rgb(196, 84, 255),
		Hex = "#C454FF",
		CardTop = rgb(186, 72, 255),
		CardBottom = rgb(94, 24, 182),
		StrokeColor = rgb(220, 136, 255),
		PillBg = rgb(44, 16, 76),
		PillText = rgb(232, 168, 255),
	},
	Legendary = {
		Color = rgb(255, 206, 42),
		Hex = "#FFCE2A",
		CardTop = rgb(255, 214, 56),
		CardBottom = rgb(226, 112, 14),
		StrokeColor = rgb(255, 234, 102),
		PillBg = rgb(74, 38, 8),
		PillText = rgb(255, 236, 128),
	},
	Cosmic = {
		Color = rgb(255, 108, 216),
		Hex = "#FF6CD8",
		CardTop = rgb(255, 92, 198),
		CardBottom = rgb(134, 36, 222),
		StrokeColor = rgb(255, 216, 68),
		PillBg = rgb(62, 16, 76),
		PillText = rgb(255, 198, 244),
	},
}

local List: { Pickaxe } = {
	{
		Id = "WoodenPickaxe",
		Name = "Wooden Pickaxe",
		Rarity = "Common",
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
		Rarity = "Uncommon",
		Price = 120000,
		StrengthMult = 2.5,
		InShop = true,
		World = 1,
	},
	{
		Id = "AmethystPickaxe",
		Name = "Amethyst Pickaxe",
		Rarity = "Rare",
		Price = 850000,
		StrengthMult = 3.0,
		InShop = true,
		World = 1,
	},
	{
		Id = "SolarPickaxe",
		Name = "Solar Pickaxe",
		Rarity = "Rare",
		Price = 5000000,
		StrengthMult = 3.5,
		InShop = true,
		World = 1,
	},
	{
		Id = "CandyPickaxe",
		Name = "Candy Pickaxe",
		Rarity = "Epic",
		Price = 25000000,
		StrengthMult = 4.5,
		InShop = true,
		World = 1,
		Featured = true,
		Badge = "NEW",
	},
}

local ShopList: { Pickaxe } = {}
local ById: { [string]: Pickaxe } = {}
local ByName: { [string]: Pickaxe } = {}
local MaxStrengthMult = 1.0

for _, pickaxe in List do
	ById[pickaxe.Id] = pickaxe
	ByName[pickaxe.Name] = pickaxe
	if pickaxe.StrengthMult > MaxStrengthMult then
		MaxStrengthMult = pickaxe.StrengthMult
	end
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
PickaxeConfig.MaxStrengthMult = MaxStrengthMult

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
