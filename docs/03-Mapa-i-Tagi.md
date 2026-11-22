# Mapa w Roblox Studio (szkielet / greybox)

## Workspace
- `Workspace/TrainingPad` — strefa auto-treningu (Anchored = true) przy Spawnie.
- `Workspace/SpawnZone` — centralny plac ze `SpawnLocation` oraz stoiskiem `PickaxeShop`.
- `Workspace/PlotSpawns` — 6 dużych baz (`Plot_1`..`Plot_6`, rozmiar 46x1x46) ułożonych w półkole za Spawnem.
- `Workspace/MeteorZones` — rozszerzalna aleja biomów ułożonych kolejno w stronę `-Z` na podstawie tabeli z `MeteorConfig.luau`:
  - `Zone_1` (Meadow — trawa)
  - `Zone_2` (Desert — piasek/ziemia)
  - `Zone_3` (Frost — mróz/lód)
  - `Zone_4` (Volcano — wulkan/lawa)
  - `Zone_5` (Void — kosmos)

## ReplicatedStorage/Templates
- `PlotTemplate` — wzorcowa działka: `Incubator`, folder `Slots` (`Slot_1`..`Slot_6`), `OwnerSign`.
