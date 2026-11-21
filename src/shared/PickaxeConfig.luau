--!strict
-- Pickaxe config (see docs/02-Mechaniki.md)
export type Pickaxe = {
	Name: string,
	Price: number,
	StrengthGain: number,
	DamageMult: number,
}

local List: { Pickaxe } = {
	{ Name = "Wood Pickaxe", Price = 0, StrengthGain = 1, DamageMult = 1 },
	{ Name = "Stone Pickaxe", Price = 100, StrengthGain = 4, DamageMult = 2 },
	{ Name = "Iron Pickaxe", Price = 750, StrengthGain = 15, DamageMult = 5 },
	{ Name = "Crystal Pickaxe", Price = 4000, StrengthGain = 60, DamageMult = 15 },
	{ Name = "Cosmic Pickaxe", Price = 25000, StrengthGain = 250, DamageMult = 50 },
}

local ByName: { [string]: Pickaxe } = {}
for _, pickaxe in List do
	ByName[pickaxe.Name] = pickaxe
end

return {
	List = List,
	ByName = ByName,
	Default = "Wood Pickaxe",
}
