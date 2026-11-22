# Mapa w Roblox Studio (szkielet / greybox)

## Workspace
- `Workspace/TrainingPad` — strefa auto-treningu (Anchored = true) przy Spawnie.
- `Workspace/SpawnZone` — centralny plac ze `SpawnLocation` oraz stoiskiem `PickaxeShop`.
- `Workspace/PlotSpawns` — 6 dużych baz (`Plot_1`..`Plot_6`, rozmiar 46x1x46) ułożonych obok siebie w półkole za/wokół Spawnu, zwróconych przodem do placu.
- `Workspace/MeteorZones` — 5 dużych, prostokątnych stref ułożonych jedna za drugą coraz dalej od Spawnu (w stronę `-Z`):
  - `Zone_1` — Stone Meteors (najbliżej Spawnu)
  - `Zone_2` — Iron Meteors
  - `Zone_3` — Crystal Meteors
  - `Zone_4` — Magma Meteors
  - `Zone_5` — Cosmic Meteors (najdalej)

## ReplicatedStorage/Templates
- `PlotTemplate` — wzorcowa działka: `Incubator` (z `ProximityPrompt`), folder `Slots` (`Slot_1`..`Slot_6`), `OwnerSign`.
- `Meteors` — 5 modeli meteorów (nazwy z `MeteorConfig.luau`).
- `Goobers` — 5 prostych modeli Gooberów dla każdego tieru.
