# Mechaniki gry (specyfikacja dla kodu)

## 1. Auto-Trening i Kilofy (`src/shared/PickaxeConfig.luau`)
- `TrainingPad` dodaje automatycznie `Strength += StrengthGain` co `0.5s`.
- 5 startowych kilofów: `Wood Pickaxe`, `Stone Pickaxe`, `Iron Pickaxe`, `Crystal Pickaxe`, `Cosmic Pickaxe`.

## 2. Biomy, Cykl Dnia i Meteory (`src/shared/MeteorConfig.luau`)
- `DAY_DURATION = 300` (5 minut — łatwa do zmiany stała na górze pliku do testów).
- Strefy (biomy) zdefiniowane jako rozszerzalna tablica (1..5, łatwo dopisać 6, 7...):
  1. `Meadow` (trawa)
  2. `Desert` (piasek/ziemia)
  3. `Frost` (śnieg/lód)
  4. `Volcano` (bazalt/lawa)
  5. `Void` (kosmos/fiolet)
- Każdy biom ma **6 unikalnych typów meteorów** (każdy ma stałe powiązanie 1:1 z konkretnym `GooberName`, który ujawni się dopiero w Inkubatorze).
- Losowy `SizeMultiplier` (`0.75` – `1.85`) skaluje wygląd meteoru, jego `MaxHP` i późniejszy zarobek Goobera.
- Nowe meteory pojawiają się WYŁĄCZNIE na początku każdego dnia. Koniec dnia teleportuje graczy na Spawn/Bazę (niesiona skała zostaje na plecach), czyści pole i zaczyna nowy dzień.

## 3. Kopanie i Noszenie Skały (bez nazw i cyfr HP)
- Nad meteorem: WYŁĄCZNIE czysty Healthbar (zero nazw, zero liczb HP).
- Na meteorze: `ProximityPrompt` z samym napisem `"Mine"` (`ObjectText = ""`).
- Kliknięcie `"Mine"` uruchamia automatyczne kopanie po stronie serwera (tick `0.5s`, obrażenia `(1 + Strength) * DamageMult`, przerwanie przy odejściu > 18 studów).
- Po wykopaniu skała pojawia się na plecach (`WeldConstraint`, `WalkSpeed = 12`). Zapisujemy w atrybutach gracza: `CarriedRockZone`, `CarriedRockId`, `CarriedRockSize`.
- UI podczas noszenia: **brak jakiegokolwiek napisu o nazwie skały** — na dole ekranu pojawia się wyłącznie czerwony kwadratowy przycisk `"DROP"`.
