--!strict
-- Konfiguracja kilofów (wg docs/02-Mechaniki.md)
export type Pickaxe = {
	Name: string,
	Price: number,
	StrengthGain: number,
	DamageMult: number,
}

local PickaxeConfig: { [number]: Pickaxe } = {
	{ Name = "Drewniany", Price = 0, StrengthGain = 1, DamageMult = 1 },
	{ Name = "Kamienny", Price = 100, StrengthGain = 4, DamageMult = 2 },
	{ Name = "Żelazny", Price = 750, StrengthGain = 15, DamageMult = 5 },
	{ Name = "Kryształowy", Price = 4000, StrengthGain = 60, DamageMult = 15 },
	{ Name = "Kosmiczny", Price = 25000, StrengthGain = 250, DamageMult = 50 },
}

-- Szybkie wyszukiwanie po nazwie
local ByName: { [string]: Pickaxe } = {}
for _, pickaxe in PickaxeConfig do
	ByName[pickaxe.Name] = pickaxe
end

return {
	List = PickaxeConfig,
	ByName = ByName,
	Default = "Drewniany",
}
