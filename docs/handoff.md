# Przekazanie sesji (handoff)

Aktualizuj na końcu każdego dużego zadania (zasada 11 w CLAUDE.md). Ostatnia aktualizacja: build 38 (2026-11-29).

## Stan gry (build 38)

- **Kampania** (`scripts/core/world/`): proceduralna mapa prowincji, ekonomia (5 zasobów), budynki i poziomy
  prowincji (stolica mieści wszystkie budynki), armie z punktami ruchu, trasy wieloturowe, dzielenie/łączenie armii,
  obrona przed atakami AI (gracz wybiera: walcz / rozstrzygnij), dyplomacja (wojna/pokój/sojusz/handel, opinia),
  wydarzenia losowe (15, `data/events.json`), mgła wojny, zapis/odczyt, ustawienia nowej gry.
- **Bitwy** (`scripts/core/battle/`): masowe bitwy w czasie rzeczywistym (do ~4000 jednostek na S25), rozstawienie,
  oddziały i rozkazy, AI bitewna (3 poziomy = trudność kampanii) + przycisk Auto, teren (las, wzgórza, rzeki z
  brodami, skały, bajora) zależny od prowincji, oblężenia (mur, brama, blanki), czary gracza.
- **6 ras × 7 jednostek + 7 ulepszonych** (`data/units.json`, `data/races.json`, opis `docs/units.md`): Królestwo
  Światła, orkowie, nieumarli (wskrzeszanie), elfy leśne (regeneracja w lesie, trucizna), demony (ogień, urok,
  ciosy wokół), krasnoludy (runiczna osłona, proch, czołg parowy).
- **Wygląd ras** (build 23–25): każda rasa ma własny zamek i wioskę na mapie (`races.json` → `castle` / `village`,
  `KilnFrames.town_base`) i 9 własnych budynków w mieście (`building_<key>_<rasa>`, `KilnFrames.building_base(key, race)`;
  Światło = `building_<key>`). Flagi malowane rampą `team` (magenta) przemalowuje `assets/shaders/team_key.gdshader`
  na kolor właściciela (neutralne: szare); sprawdzanie `tools/scan_team_key.py`. Briefy: `docs/art-briefs/town-map.md`,
  `building-race.md`. Specy: `art/specs/props/towns/`, `art/specs/props/buildings/<rasa>/`.
- **Mapa kampanii (build 27)**: prowincje rysowane 2× większe (`CELL_PX` 16, każda komórka jako 2×2 podkomórki
  wygładzone regułą EPX w `world_map.gdshader`; `WorldMapView.sub_source` = ta sama reguła na CPU — dotyk, ozdoby).
  Logika mapy bez zmian (zapisy działają). Rzeki: `scripts/core/world/rivers.gd` (po granicach, od gór do morza,
  bez rng; `map.rivers`, `map.river_pairs` — na razie tylko ozdoba). Ozdoby: `scripts/world/map_decor.gd`
  (rozmieszczenie wg terenu) + jeden MultiMesh (`world_decor.gdshader`: kołysanie, mgła), grafiki `deco_<kind>`
  (`art/specs/props/map_deco/`, brief `docs/art-briefs/map-deco.md`, 34 rodzaje). Build 28: podłoże rysuje shader
  (wzór per teren: trawa, warstwy skał, zmarszczki wydm, kałuże — `ground()` w `world_map.gdshader`), ozdoby z cieniem,
  odcieniem i odbiciem, omijają rzeki (`MapDecor.FOOTPRINT`); rzeki to jeden mesh (wcześniej draw_line = lag).
  Build 30: kolor lądu z wygładzonej tekstury `land` (płynne przejścia terenów), granice państw = pas w kolorze
  właściciela (zamiast zalewania), brak linii granicy pod rzeką (`river_pairs`); podgląd mapy w `new_game.gd`.
  Build 31: gładkie granice — `province_smooth.gdshader` liczy raz (SubViewport) mapę prowincji 4 px/texel
  (31 ważonych próbek), obraz wraca na CPU (`smooth_province`: dotyk, ozdoby); bez GPU (headless) = kanciaste komórki.
  Generator ma wersje (`MapGenerator.VERSION`, `config.gen`; stare zapisy bez `gen` = 1 = okrągłe lądy, 2 = półwyspy,
  zatoki, 3 = ramiona, fiordy, wysepki — build 32). Wydmy rysuje shader (pole wydm), nie sprite'y. Rzeki: mniej, dopływy węższe (szerokość wg drogi od źródła).
  Koszt mierz `tools/bench_map.gd -- 160 0.9 [decor|rivers|map|markers]` (software GL — porównuj warianty).
- **Żegluga — etap 1 (build 34)**: akweny, port, 18 okrętów (3 na rasę), floty, zaokrętowanie/desant, auto-bitwy
  morskie, AI morskie, cieśniny tylko krótkie (generator v4). Opis, stan i braki: `docs/naval.md`.
- **Bitwy morskie (build 35)**: w czasie rzeczywistym (`NavalSim`, `docs/naval.md`). Build 36: woda bez prostokątów
  na telefonie (hash bez `sin` w `naval_water.gdshader` i `battle_ground.gdshader` — `sin` dużych liczb na mobilnym GPU
  jest niedokładny).
- **Perki ras (build 37)**: każda rasa 1 perk mapy + 1 bitewny (`data/perks.json`, `races.json` → `perks`, decyzje i
  zmiany względem ankiety: `docs/game-design.md` pkt 5). Bitewne w `BattleSim` (`k_perk`, `home_team` = obrońca własnej
  prowincji, `max_hp` na jednostkę), w auto-rozstrzyganiu `AutoBattle.perk_factor` (`auto_power`, `auto_power_home`).
  Mapy w `Campaign` (`has_perk`, `has_woods`, `building_cost`, `_plunder`, `harvest*` + `pending_harvest`, `sacrifice*`),
  Dyplomaci w `Diplomacy.opinion/trade_income`. UI: perki w nowej grze i w Dyplomacji (karta własnego królestwa),
  okno Żniw dusz po bitwie, „Ofiara krwi” w panelu armii, łupy w raporcie. Las elfów na mapie = drzewa „woods” w
  `MapDecor` chowane shaderem (`states.a`). Testy `tests/test_perks.gd`. Balans: `tools/race_matrix.sh`
  (`PERKS_OFF`, `PERKS_ONLY`, `HOME_RACE`), wyniki w `docs/units.md` (rasy 44–55%).
- **Żywsza kampania (build 38)** — decyzje właściciela: `docs/game-design.md` sekcja „Żywsza kampania”.
  Reguły w `data/campaign.json` (tydzień, rasy neutralnych wg terenu, składy garnizonów wg tygodnia `garrison_tiers`,
  tempo wzrostu = `config.neutral_growth`, Ratusz, najazd, ziemia ras), `data/traits.json` (13 cech prowincji,
  ikony generuje `tools/make_trait_icons.py` → `assets/ui/traits/`), `data/weekly.json` (9 wydarzeń tygodnia).
  W `Campaign`: `week()/day()/quality_week()`, `garrison_units(strength, race, qweek)` (deterministyczne, budżet mocy
  w rycerzach rozdzielany od najlepszego tieru w dół), `garrison_base/garrison_race`, `traits/trait_data/rare_goods`,
  `attack(..., raid)` + `_raid_won/raid_loot/devastated`, `blight/blight_kind/_spread_blight` (shader mapy
  `blighted()`, ozdoby `dead`, pole bitwy `battle_ground.blight` + `battle_unit.prop_blight`), `week_event/_roll_week`,
  `invaders` (prowincja → {race, units}; `defender_faction()` = -1 dla najeźdźców we własnej prowincji).
  Stolica = MAX_LEVEL 4 przez Ratusz (`upgrade()`/`upgrade_cost()` z danych), karta Ratusza w `city_screen.gd`.
  Zrzuty: `tools/screenshot.gd ... --race undead --blight`, `--raid`, `--invade`; `tools/shot_battle.gd ... --blight scorched`.
  Testy: `tests/test_weeks.gd` (tygodnie, garnizony, najazdy, ziemia, wydarzenia tygodnia), `tests/test_traits.gd`.
  Symulacja 120 tur AI: ~6 ms/turę, wolne ziemie znikają ok. 8. tygodnia.
- **Ulepszenia**: ulepszony budynek (koszary/stajnie/świątynia) odblokowuje elitę; istniejące oddziały ulepsza się za
  różnicę ceny.
- **Aktualizacje w grze** (bez nowego APK): `tools/release.sh` → GitHub Actions publikuje paczkę (`docs/updates.md`).
- Testy: 144 w `tests/` + e2e (dotyk w bitwie uruchamia `tools/check.sh` pod xvfb).

## Jak pracuje właściciel (ważne)
- Pisze po polsku, odpowiadaj po polsku. Lubi ankiety (`AskUserQuestion`) przy decyzjach — np. po jednym pytaniu na
  jednostkę nowej rasy, 2 ankiety po 4 pytania.
- Po każdej większej funkcji: `tools/check.sh` → commit → `tools/release.sh "PL" "EN"` → poczekaj na Actions →
  PR + merge do main → branch od nowa. Ma ogólną zgodę na wydania.
- Testuje na telefonie (Samsung Galaxy S25 Ultra). Prosi o zgłaszanie błędów od razu — zawsze dopytaj, co sprawdzić.
- Hook w sesji wymaga, żeby repo było czyste przed końcem tury (commituj też pliki agentów w trakcie pracy, „WIP”).

## Sprawdzone procedury

**Wydanie i scalenie** (branch roboczy z instrukcji sesji, tu przykładowo `$B`):
```bash
tools/check.sh
tools/release.sh "notatki PL" "notes EN"     # podbija build, commit "Release build N", push → Actions publikuje
for i in $(seq 1 40); do r=$(gh api "repos/slota145/Fantasy-kingdom-android/actions/runs?per_page=3" \
  --jq '.workflow_runs[] | select(.display_title|startswith("Release build N")) | "\(.status) \(.conclusion)"' | head -1)
  case "$r" in completed*) echo "$r"; break;; esac; sleep 15; done
N=$(gh api -X POST repos/slota145/Fantasy-kingdom-android/pulls -f title="..." -f head=$B -f base=main -F body=@pr.md --jq .number)
gh api -X PUT repos/slota145/Fantasy-kingdom-android/pulls/$N/merge -f merge_method=merge
git fetch origin main && git checkout -B $B origin/main && git push --force-with-lease origin $B
```
Opis PR kończy się linią z robotem i linkiem do sesji (z przypomnienia systemowego), commity — `Co-Authored-By`.

**Nowa rasa / grafiki:** `docs/art-briefs/README.md` (briefy + pułapki). 3 agenci `character-modeler` równolegle,
potem elita (1 agent na rasę), po każdym raporcie commit. Potem: dane (`units.json`, `races.json`, tłumaczenia,
armia testowa w `scenes/battle/battle.gd`, armia w `tools/battle_ai_duel.gd`), testy, balans, zrzuty.

**Balans:** cała macierz ras `tools/race_matrix.sh 30` (~2 min); pojedyncza para `tools/battle_ai_duel.gd -- 1 1 30 rasaA:rasaB` (armie ~1200 złota; `rasa+` = elita za te same
pieniądze); licz `grep -c winner=0`. Wynik skacze przy małych zmianach (prawo kwadratów) — szukaj progu i bierz
środek. Mnożniki elity: `tools/elite_mult.py` (hp/obrażenia z bazy × mnożnik rasy, pancerz +1).

**Zrzuty:** `tools/shot_battle.gd -- /tmp/b 400 [--auto] [--terrain forest] [--siege]`, `tools/shot_city.gd -- /tmp/c [rasa]`,
`tools/screenshot.gd ... --campaign [--event KEY] [--no-fog] [--ai 5] [--capital N] [--terrain T] [--river N] [--zoom Z]` (N = frakcja, kamera na jej stolicy). Zawsze obejrzyj PNG.

## Uwagi techniczne (łatwo się potknąć)
- Godot 4.7: tablice Packed* są współdzielone przez referencję (kopiuj `.duplicate()`); `Array.shuffle()` nie jest
  deterministyczne — używaj rng kampanii.
- Control (np. ColorRect tła) połyka dotyk — świat gry: `mouse_filter = IGNORE`.
- Bufory MultiMesh wgrywane surowo — ustaw `custom_aabb` (inaczej Godot odcina instancje).
- Atlas bitwy zawiera tylko jednostki z danej bitwy, w 3 kolumnach (limit tekstur 8192/4096 px na telefonach).
- Pancerz odejmuje się od każdego ciosu — szybkie słabe ciosy słabo działają na pancernych.
- Skrypt GDScript z błędem uruchomiony przez `-s` nie kończy się (wisi) — przy „zawieszeniu” sprawdź wyjście.

## Następne kroki (plan właściciela — `docs/game-design.md`, sekcja „Plan”)
1. ~~Wygląd ras na mapie i w mieście~~ — zrobione (build 23–25). Ewentualne poprawki po uwagach właściciela
   (zgłoszone słabsze: kamieniołom orków, żywopłot elfów słabo widoczny na zielonej mapie, zamek nieumarłych
   podobny kształtem do zamku Światła).
2. ~~Większe, ozdobione prowincje~~ — zrobione (build 27). Do sprawdzenia na telefonie: FPS mapy i czas wczytania
   (rozmieszczenie ozdób ~0,3 s na PC dla 60 prowincji). Później: wpływ rzek na grę (bitwa z rzeką, koszt ruchu).
3. **Żegluga** — etapy 1 i 3 zrobione (build 34–36). Znane braki (`docs/naval.md`): kanciaste granice akwenów, ikony
   okrętów w mieście bez koloru flagi, proste AI morskie (eskorty, blokady), niezmierzony balans abordażu z wojskiem.
   Na zrzucie z telefonu przyciski czarów zasłaniały okręty wroga przy prawej krawędzi.
4. ~~Unikalne perki ras~~ — zrobione (build 37). Do sprawdzenia na telefonie: okno Żniw dusz, Ofiara krwi, karta
   królestwa w Dyplomacji, las elfów na mapie. Do potwierdzenia przez właściciela: zmiany liczb względem ankiety
   (`docs/game-design.md` pkt 5 „Wdrożone”). AI nie używa Ofiar krwi.

5. ~~Żywsza kampania~~ — zrobione (build 38). Do sprawdzenia na telefonie: karta Ratusza, ikonki cech (czytelność),
   okno najazdu (4 przyciski), dwulinijkowy licznik tygodnia w pasku, pustkowie/spalona ziemia (mapa i bitwa), FPS
   mapy z nowym shaderem. Znane uproszczenia: AI rzadko rozbudowuje Ratusze poza stolicą; najeźdźcy w zajętej
   prowincji bronią murów; ikony cech rysowane skryptem (nie SpriteKiln) — można zlecić ładniejsze.
6. **Następny etap (plan właściciela): bohaterowie + księga czarów** — bohater dowodzi armią (doświadczenie, poziomy,
   perki, księga czarów); czar: wybór w księdze pauzuje bitwę → czar na pasku → przeciągnięcie na pole z oznaczeniem
   zasięgu; ładne efekty. **Ustalone ankietami (2026-11-29)** — decyzje i 4 etapy wdrożenia w `docs/game-design.md`,
   sekcja „Bohaterowie i księga czarów”. Build 38 na telefonie: bez uwag. Potem: technologie + nowe budynki.

**Bohaterowie — etap 1 zrobiony (logika, bez UI i bez wydania):** `scripts/core/world/heroes.gd` (`Campaign.heroes`),
dane `data/heroes.json` (zasady: limit, koszt, XP, mana, kręgi), `data/hero_perks.json` (18 wspólnych + 12 rasowych,
3 stopnie), `data/spells.json` (30 czarów: krąg, mana, koszt nauki; liczby efektów to pierwsze przymiarki — etap 2).
Nowy budynek `tavern` (`heroes: true`; grafiki jeszcze brak — test `test_every_race_has_town_art` go pomija jak port),
Wieża magów ma ulepszenie (krąg 2; krąg 3 = ulepszona + poziom prowincji 3). Bohater: `{id, faction, race, name,
level, xp, mana, perks, spells, army|fleet|province, wounded, offer, pending}`; jedno źródło prawdy = pole `army`
bohatera (armie nie wiedzą o bohaterze). Zaczepienia w `Campaign`: łączenie/dzielenie armii, `_enter` (AI łączy),
zaokrętowanie/desant/powrót na okręt, Ofiara krwi i głód (`on_army_gone`), `attack()` (`auto_factor` w
`AutoBattle.resolve`, `after_battle`: XP + ranny do stolicy), `_update_alive()` → `heroes.sync()` (bohater bez
armii / na utraconej ziemi ucieka), `finish_end_turn` (`move_points`, `tick`: rany, mana, kandydaci co tydzień),
koszty (rekrutacja, budowa z `p`, utrzymanie), plony, widoczność (zwiad), opinia (`OPINION_HERO_ENVOY`).
AI: `heroes.ai_turn` przed ekonomią (perki, wynajem, przydział, nauka), buduje Tawernę i ulepsza Wieżę.
Testy `tests/test_heroes.gd` (16). Sim 100 tur AI: ~7 ms/turę, bohaterowie AI dochodzą do poz. 8–10, rzadko się
uczą czarów (Wieże stoją z dala od frontu) — do poprawy w etapie 2.
Zmiany względem ankiety (powiedziane właścicielowi): limit = 1 +1 za Tawernę +1 za Ratusz stolicy 3 i 4 (maks. 4);
Strażnik puszczy II = +1 ruch na start tury w lesie (las już kosztuje 1).
**Następny krok: etap 2** — czary w `BattleSim` z księgi i many bohatera (armia bez bohatera bez czarów), efekty
bojowe perków (Wojna/Magia/rasowe), auto-rozstrzyganie z czarami, balans pojedynkami. Potem etap 3 (UI) i wydanie.

Otwarte decyzje: warunki zwycięstwa/tryby, licencja (open source?), dźwięk (PixelLab
płatny — tylko za zgodą).

## Prompt startowy dla nowej sesji
> Cześć! Kontynuujemy Fantasy Kingdom. Przeczytaj CLAUDE.md i docs/handoff.md. „Żywsza kampania” (build 38) jest
> gotowa — najpierw zapytaj mnie, co wyszło na telefonie, potem zaplanujmy ankietami bohaterów i księgę czarów.
