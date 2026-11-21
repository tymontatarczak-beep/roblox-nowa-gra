# Meteor Station — Concept & MVP

## Język gry
- Cała gra (UI, nazwy przedmiotów, leaderstats, komunikaty, ProximityPrompt) jest w 100% po **ANGIELSKU**.

## Główna pętla rozgrywki
1. Gracz staje na **Training Pad** (strefa treningu przy bazie, działa jak bieżnia) — **Strength** nabija się automatycznie co 0.5s.
2. W kraterze spadają meteory (5 poziomów rzadkości). Gracz rozbija je kilofem (im wyższy Strength i lepszy kilof, tym szybciej).
3. Po rozbiciu meteoru gracz podnosi **Meteor Rock** na plecy (lekko zwalnia) i niesie na swoją działkę.
4. Na działce wrzuca skałę do **Incubator**. Po odliczaniu wykluwa się **Goober** (kosmiczny stworek).
5. Goober trafia na wolny slot na działce i pasywnie generuje **Cash ($/s)**.
6. Za Cash gracz kupuje lepsze **Pickaxes** (wyższy mnożnik treningu i obrażeń).

## Zakres MVP (Wersja 1.0)
- Strefa auto-treningu (`TrainingPad`), HUD (Strength & Cash) i config 5 kilofów.
- Testowa mapa + spawner 5 meteorów w kraterze, HP i noszenie skały na plecach.
- Przypisywanie działki + działający Incubator z odliczaniem.
- Wykluwanie Gooberów na slotach + pasywny Cash + sprzedaż + sklep z kilofami.
- Zapis postępu (DataStore).

## Faza 2 (Po działającym MVP)
- Eventy pogodowe na serwerze i świecące mutacje Gooberów.
- Developer Products za Robuxy: **Stun/Ragdoll** wybranego gracza oraz **Server Meteor Event**.
- Zarabianie offline + efekty wizualne i dźwięki (juice).
