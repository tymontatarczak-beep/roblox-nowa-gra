# Lista zadań (Checklista MVP)

- [x] **Etap 1:** Statystyki (Strength, Cash), angielski HUD, config 5 kilofów i strefa auto-treningu (`TrainingPad`).
- [x] **Etap 1.5:** Szkielet mapy — 6 dużych baz w półkolu + 5 dużych stref.
- [x] **Etap 2:** 5 różnych biomów (Meadow, Desert, Frost, Volcano, Void) + cykl 5-minutowego dnia + 6 deterministycznych typów meteorów na biom + ukryte nazwy/HP (sam healthbar + przycisk Mine) + skała na plecach i czerwony kwadratowy przycisk DROP.
- [ ] **Etap 3:** Przypisywanie bazy z półkola (`Plot_1..6`) + `Incubator` (`Place Rock`) z odliczaniem `IncubatorTime` (skalowanym przez `SizeMultiplier`) i ujawnieniem `GooberName` dopiero po wykluciu (czytane z `CarriedRockZone`/`CarriedRockId`/`CarriedRockSize`). Koniec dnia teleportuje graczy na bazę zamiast na Spawn (obecnie: `SpawnLocation`).
- [ ] **Etap 4:** Wykluwanie Gooberów na `Slot_1..6` + pasywny Cash (`BaseCashPerSec * SizeMultiplier`) + sprzedawanie (`Sell Goober`) + sklep z kilofami (`PickaxeShop`).
- [ ] **Etap 5:** Zapis DataStore (`Strength`, `Cash`, `OwnedPickaxes`, `EquippedPickaxe`, `PlacedGoobers`; opcjonalnie `CurrentDay`).
- [ ] **Etap 6:** Lepsze modele, dźwięki/efekty, eventy pogodowe i płatny stun za Robuxy.
