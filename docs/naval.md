# Żegluga (naval) — decyzje i plan

Decyzje właściciela (ankieta 2026-11-29):
- **Flota na morzu**: morze podzielone na **akweny** (sea zones, ~2 prowincje wielkości). W **porcie** buduje się okręty;
  flota pływa po akwenach jak armia, przewozi armie, walczy z wrogimi flotami.
- **Bitwy morskie w czasie rzeczywistym**, styl **ostrzał + abordaż** (okręty strzelają i taranują, wojsko na pokładzie
  zwiększa siłę abordażu, czary działają). Do czasu etapu 3 — auto-rozstrzyganie.
- Stałe szlaki morskie: zostają **tylko krótkie cieśniny** (nowe mapy; stare zapisy bez zmian — wersja generatora).
- **3 typy okrętów na rasę** (transportowiec, okręt wojenny, ciężki okręt), każda rasa własny wygląd (18 grafik).
- Kolejność: **1)** akweny, port, okręty, rejsy, transport, AI, auto-rozstrzyganie → wydanie; **2)** grafiki okrętów;
  **3)** bitwy morskie w czasie rzeczywistym → wydanie.

## Etap 1 — logika (scripts/core/world/), bez UI

### Akweny (`scripts/core/world/sea_zones.gd`, `class_name SeaZones`)
- Wszystkie komórki wody dzielone na akweny ~`2 * MapGenerator.CELLS_PER_PROVINCE` komórek (rośnięcie z ziaren, jak
  prowincje). Jeziora też dostają akwen(y).
- **Deterministyczne i bez ruszania rng mapy** (własny `RandomNumberGenerator` z ziarna configu ^ stała) — mapy starych
  zapisów pozostają takie same; akweny dostają też stare zapisy.
- Pola w `WorldMap`: `sea_zone: PackedInt32Array` (akwen komórki, -1 = ląd), `sea_count`, `sea_center: PackedVector2Array`
  (komórka wewnątrz akwenu, w miarę blisko środka), `sea_neighbors: Array[PackedInt32Array]`,
  `sea_coasts: Array[PackedInt32Array]` (prowincje stykające się z akwenem), `province_seas: Array[PackedInt32Array]`.

### Cieśniny (generator v4)
- `MapGenerator.VERSION = 4`: zostają tylko szlaki morskie, gdzie lądy dzieli wąska woda (≤ ~5 komórek przerwy). Przy
  `gen < 4` szlaki jak dawniej (stare zapisy).

### Okręty i floty
- Okręty to wpisy w `data/units.json` z `"naval": true`, `"race"`, `"role"` (`transport` / `warship` / `flagship`),
  `"capacity"` (ilu żołnierzy wiezie), statystykami bitewnymi (hp, damage, range, armor, speed, cooldown, radius — pod
  etap 3), `cost`, `upkeep`, `requires` (`port`; ciężki okręt: ulepszony port), `sheet` (grafika: `<race>_<role>_ship`).
  Okręty NIE trafiają do listy rekrutacji lądowej ani do bitew lądowych.
- Budynek **`port`** (`data/buildings.json`): tylko w prowincji nadmorskiej; `recruit` okrętów; `upgrade_cost` → ciężki okręt.
- `Campaign.fleets`: `{id, faction, zone, ships: {kind: n}, mp, path: [zones], cargo: {kind: n}}`; `FLEET_MOVE_POINTS = 3`.
- Budowa: okręty pojawiają się we flocie gracza w akwenie przy porcie (łączą się z flotą stojącą tam).
- Zaokrętowanie: armia w prowincji nadmorskiej + własna flota w akwenie przy niej, armia ma ruch, pojemność wystarcza.
- Wyokrętowanie: do prowincji nadmorskiej przy akwenie floty — własna = przemarsz, wroga/neutralna = atak (ta sama
  ścieżka co atak lądowy: okno walcz/rozstrzygnij, obrona AI).
- Wejście do akwenu z wrogą flotą (wojna) = bitwa morska (na razie auto). Przegrana flota tonie razem z ładunkiem.
- Utrzymanie okrętów (złoto, drewno). Mgła wojny: floty widzą akwen i jego wybrzeża.
- AI: port + kilka okrętów, gdy wróg jest za morzem; inwazja (zaokrętuj, płyń, wyląduj i atakuj); atak na słabsze floty.
- Zapis/odczyt flot; stare zapisy bez flot działają.

## Stan
- Etap 1 (build 34): logika (`sea_zones.gd`, floty w `campaign.gd`, AI w `campaign_ai.gd`, `tests/test_naval.gd`), UI
  (akweny i floty w `world_map_view.gd` + `world_map.gdshader`, sterowanie w `scenes/world/world_map.gd`, zakładka
  „Okręty” w `city_screen.gd`, e2e `tests/e2e_naval_ui.gd`), grafiki 18 okrętów i portu 6 ras.
- Etap 3 (build 35): bitwy morskie w czasie rzeczywistym — opis niżej.
- Znane braki: granice akwenów kanciaste (komórki 16 px), ikony okrętów na liście w mieście bez koloru flagi, proste AI
  morskie w kampanii (bez eskort i blokad), balans transportów z wojskiem (abordaż) niezmierzony.

## Etap 2 — grafiki: `docs/art-briefs/ship.md` (zrobione)
## Etap 3 — bitwy morskie w czasie rzeczywistym

Decyzje właściciela (ankieta 2026-11-29):
- **Podstawa**: `BattleSim` w trybie morskim (okręt = jednostka z `naval`; wątek, MultiMesh, determinizm, czary, HUD
  jak na lądzie). Okręt ma kurs, ograniczony skręt i bezwładność; kadłuby się odpychają.
- **Grafika**: okręty przerenderowane w **8 kierunkach** (18 specyfikacji, modele bez zmian); gra wybiera kierunek
  najbliższy kursowi. Tonięcie (przechył, zanurzenie) w shaderze, woda (fale, piana) shaderem.
- **Walka**: ostrzał pociskami rasy z socketu `muzzle`; taran (obrażenia wg prędkości i masy); **abordaż abstrakcyjny
  + zdobycie** — sczepione okręty, pasek walki, siła = wojsko na pokładzie (ładunek + załoga); przegrany okręt
  przechodzi do zwycięzcy i zostaje w jego flocie po bitwie.
- **Wojsko na pokładzie liczy się tylko do abordażu** (nie strzela, nie leczy).
- **Sterowanie: tylko taktyka ogólna** — gracz wybiera postawę floty i rzuca czary, okręty płyną same (AI-dowódca).
  Postawy: **ostrzał z dystansu**, **abordaż**, **taran / szarża**, **ochrona transportów** (wojenne zasłaniają
  transportowce, transporty z tyłu i mogą uciec z bitwy).
- **Wiatr**: losowy kierunek (strzałka w HUD), żaglowce szybsze z wiatrem / wolniejsze pod wiatr, parowce krasnoludów
  niezależne; nowy czar **„Pomyślny wiatr”** obraca wiatr na chwilę na korzyść rzucającego.
- **Pole zależne od akwenu**: przy lądzie brzeg na krawędzi + mielizny/skały, otwarte morze = woda z pojedynczymi
  skałami, jezioro = węższe pole. Skały blokują ruch i osłaniają przed ostrzałem.
- **Kampania**: w oknie przed bitwą „Walcz” + „Rozstrzygnij”; okno także, gdy AI atakuje flotę gracza (naprawia brak
  okna przy dopłynięciu w kolejnej turze). Wynik przez `outcome` w `Campaign.naval_battle()` (plus zdobyte okręty).
- **Auto-rozstrzyganie = ta sama symulacja bez grafiki** (także AI vs AI) — zamiast wzoru siły floty.
- Menu: „Bitwa morska testowa”. Testy `tests/test_naval_battle.gd`, balans pojedynkami AI (tryb morski
  `battle_ai_duel.gd`), wyniki w tym pliku i `docs/units.md`.

Kolejność: symulacja + testy → render 8 kierunków okrętów → widok (woda, okręty, tonięcie, wiatr) → postawy i AI →
kampania (okno, wynik, auto = symulacja) → balans → wydanie.

### Jak to działa (build 35)

```
scripts/core/battle/naval_sim.gd      symulacja: okręty w tablicach (kilkadziesiąt — bez siatki), 20 Hz, deterministyczna
scripts/core/battle/naval_terrain.gd  pole: brzeg (góra/dół), skały (blokują ruch i pociski), mielizny (zwalniają)
scripts/core/battle/naval_ai.gd       dowódca floty: wybór postawy + czary (poziomy jak BattleAI); też przycisk Auto
scripts/battle/naval_view.gd          widok: woda (assets/shaders/naval_water.gdshader), Sprite2D na okręt
                                      (assets/shaders/naval_ship.gdshader: kolor flagi, błysk, tonięcie), efekty
scenes/battle/naval_battle.tscn/.gd   scena: postawy, czary, kamera, HUD; test z menu albo bitwa z kampanii
data/naval.json                       strojenie: skręt i załoga wg roli, abordaż, taran, wiatr, czary, limit czasu
```

- **Okręt**: kurs, skręt (`turn` °/s wg roli; wolniej w miejscu), bezwładność, odpychanie kadłubów (cięższy mniej).
  Grafika: kierunek najbliższy kursowi (8 kierunków, `BattleSheet.dir_idle/dir_attack`).
- **Ostrzał**: pocisk rasy z celowaniem w przyszłą pozycję i rozrzutem rosnącym z odległością (szybki okręt trudniej
  trafić); skała na linii strzału zatrzymuje pocisk; rozprysk, podpalenie (demony), regeneracja (nieumarli).
- **Taran**: dziób w kierunku wroga (cos ≥ 0,7) przy ≥ 55% prędkości: obrażenia = 10% hp taranującego × `charge`
  × prędkość; taranujący dostaje 30%; 3 s przerwy.
- **Abordaż**: w postawie „Abordaż” okręt z siłą ≥ 80% siły celu sczepia się przy kontakcie (liny, pasek
  przeciągania). Siła = załoga (`crew` wg roli: 120 / 300 / 700) + wojsko na pokładzie (moc jednostek
  `GameData.unit_power`, rozdzielona wg ładowności). Co sekundę każda strona traci `board_rate` (10%) siły drugiej +
  10. Okręt bez siły przechodzi do zwycięzcy (30% jego siły przechodzi jako załoga pryzowa); wojsko na nim ginie.
- **Postawy** (jedyny rozkaz gracza, zmiana w każdej chwili): Ostrzał (trzymaj ~85% zasięgu), Abordaż, Taran,
  Osłona (transporty uciekają za własną krawędź i opuszczają bitwę z wojskiem, okręty wojenne stają między nimi a wrogiem).
- **Wiatr**: losowy kierunek, żaglowce ×(1 + 0,3·cos(kurs − wiatr)), min 0,55; parowce krasnoludów (`steam`) bez zmian.
  Czar „Pomyślny wiatr” (30 many): wiatr w stronę wroga rzucającego, siła 0,45, 20 s.
- **Czary**: kula ognia (podpala), naprawa (zamiast leczenia), błyskawica (łańcuch po okrętach), pomyślny wiatr.
- **Koniec**: strona bez okrętów na polu przegrywa (uciekłe transporty przeżywają); limit 300 s → wygrywa większa
  pozostała siła, przy remisie obrońca.
- **Kampania**: okno przed bitwą „Walcz / Rozstrzygnij / Wstrzymaj”; atak AI na flotę gracza czeka na odpowiedź
  (`pending_defenses` z `fleet`/`zone`, zapisywane); flota gracza płynąca dalej w nowej turze zatrzymuje się przed
  wrogą flotą (`fleet_waiting`). Auto-rozstrzyganie = ta sama symulacja bez grafiki (`Campaign.simulate_naval`,
  ~0,3 s dla 8 na 8 okrętów na PC). Wynik (`Campaign.naval_battle(..., outcome)`): zwycięzca zajmuje akwen z
  pozostałymi i zdobytymi okrętami, wojsko na pokładzie wg `cargo_left`; ocalałe okręty przegranego cofają się do
  wolnego sąsiedniego akwenu (brak — toną). Pole bitwy: jezioro (akwen bez sąsiadów), wybrzeże (akwen przy lądzie),
  otwarte morze.
- **Narzędzia**: `tools/shot_naval.gd` (zrzuty), `tools/naval_duel.gd` (pojedynek dwóch flot), `tools/naval_balance.gd`
  (macierz ras przy równym budżecie). Testy: `tests/test_naval_battle.gd`, e2e `tests/e2e_naval_battle.gd`.
