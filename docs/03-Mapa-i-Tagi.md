# Mapa w Roblox Studio (budowana ręcznie)

Skrypty nie generują mapy — podpinają się pod te nazwy:

## Workspace
- `Workspace/SpawnZone` — SpawnLocation, stoisko `PickaxeShop`.
- `Workspace/CraterZones` — części (CanCollide = false, Transparency = 1): `Zone_Outer`, `Zone_Mid`, `Zone_Center`.
- `Workspace/PlotSpawns` — punkty bazowe dla działek (`Plot_1` do `Plot_6`).

## ReplicatedStorage/Templates
- `PlotTemplate` — jedna wzorcowa działka: `Incubator` (z `ProximityPrompt`), folder `Slots` (`Slot_1`..`Slot_6`), `OwnerSign`.
- `Meteors` — 5 modeli meteorów (nazwy zgodne z `MeteorConfig.luau`).
- `Ziutki` — 5 prostych modeli Ziutków dla każdego tieru.
