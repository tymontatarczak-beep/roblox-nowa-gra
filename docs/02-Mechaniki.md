# Mechaniki gry (specyfikacja dla kodu)

## 1. Auto-Trening Siły i Kilofy (`src/shared/PickaxeConfig.luau`)
- W `Workspace` stoi strefa `TrainingPad` (jako zwykły Part przy spawnie).
- Kiedy gracz stoi na `TrainingPad`, serwer co `0.5s` automatycznie dodaje mu `Strength += StrengthGain` z aktualnie posiadanego kilofa (bez używania zawodnego `.Touched` — sprawdzanie pozycji po stronie serwera).
- 5 startowych kilofów (nazwy w grze po angielsku):
  1. `Wood Pickaxe` — Price: `0`, StrengthGain: `1`, DamageMult: `1`
  2. `Stone Pickaxe` — Price: `100`, StrengthGain: `4`, DamageMult: `2`
  3. `Iron Pickaxe` — Price: `750`, StrengthGain: `15`, DamageMult: `5`
  4. `Crystal Pickaxe` — Price: `4000`, StrengthGain: `60`, DamageMult: `15`
  5. `Cosmic Pickaxe` — Price: `25000`, StrengthGain: `250`, DamageMult: `50`

## 2. Meteory i noszenie skały (`src/shared/MeteorConfig.luau`)
- 5 tierów (Name / HP / IncubatorTime / CashPerSec):
  1. `Stone Meteor` — HP: `20`, Time: `5s`, Goober: `3 $/s`
  2. `Iron Meteor` — HP: `150`, Time: `10s`, Goober: `15 $/s`
  3. `Crystal Meteor` — HP: `1200`, Time: `15s`, Goober: `75 $/s`
  4. `Magma Meteor` — HP: `10000`, Time: `25s`, Goober: `400 $/s`
  5. `Cosmic Meteor` — HP: `80000`, Time: `40s`, Goober: `2500 $/s`
- Po zbiciu HP do 0 gracz dostaje skałę na plecy (Weld do HumanoidRootPart, maks. 1 skała naraz, WalkSpeed = 12).

## 3. Działka, Inkubator i Goobers
- Serwer przypisuje wolną działkę z `PlotTemplate` przy wejściu gracza.
- Podejście do `Incubator` ze skałą (ProximityPrompt: `"Place Rock"`) uruchamia timer.
- Po czasie wykluwa się Goober na wolnym `Slot_1..6` i dodaje Cash co sekundę; można go sprzedać (ProximityPrompt: `"Sell Goober"`).

## 4. Zapis danych (DataStore)
- Zapisujemy: `Strength`, `Cash`, `OwnedPickaxes`, `EquippedPickaxe`, `PlacedGoobers`.
