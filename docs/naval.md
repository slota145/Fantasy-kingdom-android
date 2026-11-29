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

## Stan (build 34)
- Etap 1 zrobiony: logika (`sea_zones.gd`, floty w `campaign.gd`, AI w `campaign_ai.gd`, `tests/test_naval.gd`), UI
  (akweny i floty w `world_map_view.gd` + `world_map.gdshader`, sterowanie w `scenes/world/world_map.gd`, zakładka
  „Okręty” w `city_screen.gd`, e2e `tests/e2e_naval_ui.gd`), grafiki 18 okrętów i portu 6 ras.
- Znane braki: granice akwenów kanciaste (komórki 16 px), ikony okrętów na liście w mieście bez koloru flagi, proste AI
  morskie (bez eskort i blokad), bitwa przy dopłynięciu w kolejnej turze rozstrzyga się bez okna, balans okrętów
  niezmierzony.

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
