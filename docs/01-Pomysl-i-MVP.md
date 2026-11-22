# Meteor Station — Concept & MVP

## Język gry
- Cała gra (UI, przyciski, nazwy po wykluciu, komunikaty, leaderstats) jest w 100% po **ANGIELSKU**.

## Główna pętla rozgrywki
1. Gracz trenuje **Strength** na **Training Pad** przy bazie (auto-trening).
2. Gra działa w cyklu **5-minutowych dni** (`DAY_DURATION = 300s`). Nowe meteory spadają WYŁĄCZNIE na początku każdego dnia.
3. Mapa ma 5 wyraźnie różnych biomów ułożonych kolejno coraz dalej od Spawnu (**Meadow -> Desert -> Frost -> Volcano -> Void**), łatwych do rozbudowy o kolejne krainy.
4. Każda kraina ma **6 stałych, odróżniających się wizualnie rodzajów meteorów** + losowy rozmiar (`0.75x`–`1.85x`).
5. **Zero nazw przed wykluciem:** Nigdzie na meteorze ani podczas noszenia skały nie ma nazwy ani cyfr HP — nad meteorem jest TYLKO healthbar i przycisk `Mine`. Gracz rozpoznaje typy po wyglądzie.
6. Wykopana skała trafia na plecy (na dole ekranu pojawia się tylko czerwony kwadratowy przycisk `DROP`).
7. Każdy rodzaj meteoru **zawsze wykluwa tego samego Goobera** w Inkubatorze — dopiero po wykluciu gracz widzi jego nazwę i zarobek (`$/s`).
8. Gdy kończy się 5-minutowy dzień, wszystkich teleportuje z powrotem na Spawn/Bazę, stare meteory znikają i startuje nowy dzień z nowym zrzutem.
