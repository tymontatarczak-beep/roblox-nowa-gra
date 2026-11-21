# Projekt: Nowa gra Roblox (Luau + Rojo)

## Struktura Rojo
- Edytuj pliki wyłącznie na dysku w `src/` (Rojo synchronizuje je ze Studio).
- `src/server/` -> `ServerScriptService/Server` (logika gry, DataStore, walidacja)
- `src/client/` -> `StarterPlayer/StarterPlayerScripts/Client` (UI, efekty, sterowanie)
- `src/shared/` -> `ReplicatedStorage/Shared` (konfiguracje i moduły wspólne)

## Twarde zasady
- NIE generuj mapy, terenu ani dekoracji skryptami — mapa i modele powstają ręcznie w Roblox Studio.
- Skrypty mają jedynie podpinać się pod istniejące foldery w `Workspace` albo tagi `CollectionService`.
- Pisz krótki, modularny kod w nowoczesnym Luau (`task.wait`, `task.spawn`, `task.defer` zamiast starego `wait`/`spawn`).
- Nie modyfikuj ani nie usuwaj działających plików spoza bieżącego zadania.
- Po każdej zmianie napisz krótko po polsku, które pliki zmieniłeś i jak to przetestować w Studio.

## Dokumentacja
- Przed rozpoczęciem każdego zadania przeczytaj odpowiednie pliki z folderu `docs/`.
- Po zakończeniu etapu odhacz go w `docs/04-Zadania.md`.

## Język gry
- Odpowiadaj użytkownikowi po polsku, ale WSZYSTKIE teksty widoczne w grze (UI, leaderstats, nazwy przedmiotów, ProximityPrompt, komunikaty) muszą być wyłącznie po angielsku.

## Język gry
- Odpowiadaj użytkownikowi po polsku, ale WSZYSTKIE teksty widoczne w grze (UI, leaderstats, nazwy przedmiotów, ProximityPrompt, komunikaty) muszą być wyłącznie po angielsku.
