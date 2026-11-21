# Mapa w Roblox Studio (budowana ręcznie)

## Workspace
- `Workspace/TrainingPad` — płaski klocek (Anchored = true) przy bazie/spawnie, na którym stoi gracz, żeby automatycznie trenować Strength.
- `Workspace/SpawnZone` — SpawnLocation, stoisko `PickaxeShop`.
- `Workspace/CraterZones` — części (CanCollide = false, Transparency = 1): `Zone_Outer`, `Zone_Mid`, `Zone_Center`.
- `Workspace/PlotSpawns` — punkty bazowe dla działek (`Plot_1`..`Plot_6`).

## ReplicatedStorage/Templates
- `PlotTemplate` — jedna wzorcowa działka: `Incubator` (z `ProximityPrompt`), folder `Slots` (`Slot_1`..`Slot_6`), `OwnerSign`.
- `Meteors` — 5 modeli meteorów (nazwy z `MeteorConfig.luau`).
- `Goobers` — 5 prostych modeli Gooberów dla każdego tieru.
