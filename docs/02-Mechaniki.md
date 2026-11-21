# Mechaniki gry (specyfikacja dla kodu)

## 1. Trening Siły i Kilofy (`src/shared/PickaxeConfig.luau`)
- Kliknięcie kilofem (cooldown 0.4s, walidacja na serwerze) dodaje `Siła += StrengthGain`.
- Obrażenia zadawane meteorowi zależą od `Siły` gracza i `DamageMult` kilofa.
- 5 kilofów startowych:
  1. **Drewniany** — Cena: `0 $`, Trening: `+1`, Mnożnik DMG: `1x`
  2. **Kamienny** — Cena: `100 $`, Trening: `+4`, Mnożnik DMG: `2x`
  3. **Żelazny** — Cena: `750 $`, Trening: `+15`, Mnożnik DMG: `5x`
  4. **Kryształowy** — Cena: `4 000 $`, Trening: `+60`, Mnożnik DMG: `15x`
  5. **Kosmiczny** — Cena: `25 000 $`, Trening: `+250`, Mnożnik DMG: `50x`

## 2. Meteory i noszenie skały (`src/shared/MeteorConfig.luau`)
- 5 tierów (HP / Czas w Inkubatorze / Zarobek Ziutka na sek.):
  1. **Kamienny** — HP: `20`, Inkubator: `5s`, Ziutek: `3 $/s`
  2. **Żelazny** — HP: `150`, Inkubator: `10s`, Ziutek: `15 $/s`
  3. **Kryształowy** — HP: `1 200`, Inkubator: `15s`, Ziutek: `75 $/s`
  4. **Magmowy** — HP: `10 000`, Inkubator: `25s`, Ziutek: `400 $/s`
  5. **Kosmiczny** — HP: `80 000`, Inkubator: `40s`, Ziutek: `2 500 $/s`
- Po zbiciu HP do 0 gracz dostaje skałę na plecy (Weld do HumanoidRootPart, maks. 1 skała naraz, WalkSpeed zmniejszony do 12).

## 3. Działka, Inkubator i Ziutki
- Serwer przypisuje wolną działkę z `PlotTemplate` przy wejściu gracza.
- Podejście do `Incubator` ze skałą (ProximityPrompt) wkłada ją do środka i uruchamia odliczanie.
- Po czasie wykluwa się Ziutek dopasowany do tieru skały i trafia na wolny `Slot_1..6` (jeśli wszystkie pełne, komunikat o konieczności sprzedaży).
- Każdy Ziutek na slocie dodaje swoją stawkę do `Cash` co sekundę; gracz może sprzedać Ziutka ze slotu (ProximityPrompt).

## 4. Zapis danych (DataStore)
- Zapisujemy: `Strength`, `Cash`, `OwnedPickaxes`, `EquippedPickaxe`, `PlacedZiutki`.
