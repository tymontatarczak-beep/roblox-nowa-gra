# Stacja Meteorów — Pomysł i MVP

## Główna pętla rozgrywki
1. Gracz trenuje **Siłę** machając kilofem.
2. W kraterze spadają meteory (5 poziomów rzadkości). Gracz rozbija meteor kilofem.
3. Po rozbiciu meteoru gracz podnosi **Skałę na plecy** (lekko zwalnia) i niesie ją na swoją działkę.
4. Na działce wrzuca skałę do **Inkubatora**. Po krótkim odliczaniu wykluwa się **Ziutek**.
5. Ziutek trafia na wolne stanowisko na działce i pasywnie generuje **Kasę ($/s)**.
6. Za Kasę gracz kupuje lepsze kilofy (wyższy mnożnik treningu i obrażeń) oraz ulepszenia działki.

## Zakres MVP (Wersja 1.0 — robimy najpierw)
- Trening Siły + HUD (Siła i Kasa) + sklep z 5 kilofami.
- Spadanie meteorów w kraterze (5 tierów), HP i podnoszenie skały na plecy.
- Automatyczne przypisywanie działki graczowi + Inkubator z odliczaniem.
- Wykluwanie Ziutków na slotach + pasywna Kasa + sprzedawanie słabszych Ziutków.
- Zapis postępu (DataStore).

## Faza 2 (Po działającym MVP)
- Eventy pogodowe na serwerze i świecące mutacje Ziutków.
- Płatne produkty (Developer Products): **Stun/Ragdoll wybranego gracza** na kilka sekund oraz **Zrzut Rzadkiego Meteoru / Eventu** dla całego serwera.
- Zarabianie offline + efekty wizualne i dźwięki (juice).
