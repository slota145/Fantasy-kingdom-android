# Przekazanie sesji (handoff)

Aktualizuj na końcu każdego dużego zadania (zasada 11 w CLAUDE.md). Ostatnia aktualizacja: build 44 (2026-11-30).

## Stan gry (build 39)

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
- **Zapisy (build 40)**: wiele slotów — `scripts/core/save_slots.gd` (`user://saves/<id>.json` + `<id>.meta.json`
  z podsumowaniem dla listy), `GameState.slot` = autozapis bieżącej kampanii (`start_new()` w nowej grze),
  `save_copy()` = zamrożona kopia (Menu w grze → „Zapisz kopię”), wczytanie kopii gra dalej w autozapisie jej kampanii,
  koniec kampanii kasuje tylko autozapis. Ekran `scenes/ui/load_game.tscn` (menu główne → „Wczytaj grę”, usuwanie
  dwoma stuknięciami). Stary `user://campaign.json` przenosi się sam (`migrate`). Testy `test_save_slots.gd`, `test_game_state.gd`.
- **Ulepszenia**: ulepszony budynek (koszary/stajnie/świątynia) odblokowuje elitę; istniejące oddziały ulepsza się za
  różnicę ceny.
- **Aktualizacje w grze** (bez nowego APK): `tools/release.sh` → GitHub Actions publikuje paczkę (`docs/updates.md`).
- Testy: 197 w `tests/` + e2e (dotyk w bitwie uruchamia `tools/check.sh` pod xvfb).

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
6. ~~Bohaterowie + księga czarów~~ — zrobione (build 39), opis wyżej. Było: **bohaterowie + księga czarów** — bohater dowodzi armią (doświadczenie, poziomy,
   perki, księga czarów); czar: wybór w księdze pauzuje bitwę → czar na pasku → przeciągnięcie na pole z oznaczeniem
   zasięgu; ładne efekty. **Ustalone ankietami (2026-11-29)** — decyzje i 4 etapy wdrożenia w `docs/game-design.md`,
   sekcja „Bohaterowie i księga czarów”. Build 38 na telefonie: bez uwag. Potem: technologie + nowe budynki.

**Bohaterowie + księga czarów (build 39)** — decyzje: `docs/game-design.md` sekcja „Bohaterowie i księga czarów”.
- Logika: `scripts/core/world/heroes.gd` (`Campaign.heroes`), dane `data/heroes.json` (limit, koszt, XP, mana, kręgi,
  `auto_per_mana`), `data/hero_perks.json` (18 wspólnych + 12 rasowych, 3 stopnie, `auto`), `data/spells.json`
  (30 czarów: krąg, mana, nauka, `kind` + liczby efektu, `fx`/`color` wyglądu). Budynek `tavern`; Wieża magów ma
  ulepszenie (krąg 2; krąg 3 = ulepszona + poziom prowincji 3). Jedno źródło prawdy = pole `army`/`fleet` bohatera.
  Zaczepienia w `Campaign` (łączenie, `_enter`, zaokrętowanie, `attack()` → `auto_factor`, `after_battle`, połowa
  many przy auto-rozstrzyganiu, raport `hero/_xp/_fled`), `_update_alive` → `heroes.sync()`.
- Bitwa: `scripts/core/battle/battle_spells.gd` (`sim.spells`): `set_hero(team, spells, mana, max, perks)`, `cast`,
  strefy (`tick`), przyzwania (`life_t`), piętno, wskrzeszanie. Perki bojowe w `BattleSim` (`_out`, `hero_armor`,
  `hero_range`, `hero_frenzy`, `hero_death_mana`, maszyny `k_machine`). Strona bez bohatera nie rzuca czarów
  (stare `SPELLS`/mana królestwa usunięte z bitew lądowych; morskie bez zmian — nadal mana królestwa).
  AI bitewne: czary szkoły rasy najpierw, od najwyższego kręgu (`_needed` = próg wg rodzaju).
- UI: `scripts/ui/hero_screen.gd` (karta bohatera: awans 1 z 3, perki, księga z nauką; Tawerna),
  `scripts/ui/hero_art.gd` (portret wycinany z klatki idle, nazwy, opisy perków z liczbami), mapa: wiersz bohatera
  w panelu armii, bohaterowie bez armii (znacznik + przycisk), przycisk Tawerny, linia bohatera w oknach bitwy,
  raport XP/ucieczki; figurka bohatera zamiast żołnierza na znaczniku armii. Bitwa: portret = „Księga” (pauza),
  pasek 4 czarów, przeciąganie czaru na pole ze znacznikiem zasięgu (albo stuknięcie + stuknięcie), efekty
  12 stylów w `BattleView._draw_hero_spell`.
- Grafiki: `hero_<rasa>` (6, `art/specs/characters/hero_<rasa>/`, idle + cast, 96 px), `building_tavern[_<rasa>]`
  (6). Brief: `docs/art-briefs/hero.md`.
- Testy: `tests/test_heroes.gd` (17), `tests/test_spells.gd` (11). Zrzuty: `tools/screenshot.gd ... --campaign
  --hero|--tavern|--hero-panel`, `tools/shot_battle.gd -- /tmp/b 300 --spells`.
- Balans (`docs/units.md`, build 39): hp ras przeliczone bez czarów (44–58%); z bohaterami (cała księga, 60 many)
  średnie 34–69% i skrajne pary — **balans szkół czarów wstępny**. Wartość bohatera 10. poz. ~+27–35% armii.
- AI: wynajmuje (Tawerna w stolicy), wybiera perki od razu, uczy się czarów z najlepszej Wieży królestwa
  (skrót AI — jej bohaterowie stoją na froncie), buduje i ulepsza Wieżę w stolicy. Sim 100 tur ~10 ms/turę.
- Znane braki / pomysły: armie AI nie omijają niewidocznych armii elfów w lesie (AI widzi wszystko), bohater na
  mapie stoi zawsze z armią albo czeka w prowincji (nie chodzi sam), brak ekwipunku (decyzja: później), animacja
  `cast` bohatera nieużywana w bitwie (tylko portret), znacznik bohatera na mapie mały.

**Uwagi z telefonu (build 39):** Tawerna, księga w bitwie, balans czarów — OK. Znacznik bohatera za mały →
build 41: figurka 1,0× ze złotą obwódką (`HERO_GOLD` w `world_map_view.gd`), także na armii z bohaterem.

**Build 40–41 na telefonie: bez uwag** (sloty zapisów, znacznik bohatera).

**Technologie — etap 1 (build 42)** — decyzje i pełna lista: `docs/game-design.md`, „Technologie i nowe budynki”.
- Dane `data/techs.json`: 4 gałęzie × 5 poziomów × 2 + 2 rasowe na rasę (52), `effects` = liczby sumowane per
  frakcja, `unlock` (dziś działa tylko `academy`), `soon` = funkcja etapu 2/4 (badalna, „*” w drzewku, nic nie robi),
  koszty `rules.costs` [12,24,40,60,85], rasowe `race_costs`, wagi AI per rasa `rules.ai`.
- Logika `scripts/core/world/research.gd` (`Campaign.research`): stan per frakcja {done, current, points},
  `value(f, field)` (cache), `available/options/choose/add_points` (punkty przechodzą dalej; AI wybiera samo,
  gracz — w drzewku; nauka bez wyboru czeka w puli), `auto_factor` (auto-bitwy), `battle_values` (→ `BattleSim.set_tech`),
  `naval_hp`/`boarding` (bitwy morskie, `NavalSim.setup_fleet(..., hp_mult)`). Klasa jednostki: `Research.unit_class`
  (strzelcy = pociski/promienie, konnica = wymaga stajni, piechota = reszta, maszyny = inne).
- Nauka = klucz `science` w `province_yield`/`income` (nie jest zasobem w skarbcu): stolica `CAPITAL_YIELD` 2,
  Biblioteka 4, Akademia (ulepszenie, `upgrade_tech: writing`) +4 — wszystko × mnożnik poziomu prowincji.
- Efekty podpięte: plony (`yield_*`), koszty budynków/murów/rekrutacji/okrętów/elity/nauki czarów, utrzymanie,
  ruch armii i flot (`fleet_move_points`), `step_cost(from, to, f)` (Ścieżki leśne), mury (`defense_bonus`),
  Twierdza (`_spare` w `attack`), bohaterowie (XP, mana, regeneracja, krąg 3 bez poziomu), czary −10% w bitwie,
  perki ras (łupy, żniwa, ofiara krwi, Brama Otchłani `_abyss_gate`, pustkowie, osłona runiczna, regeneracja).
- UI: `scripts/ui/research_screen.gd` (siatka gałęzie × poziomy, opis + „Badaj” po prawej), przycisk „Nauka NN% /
  nazwa” w górnym pasku (`world_map.gd`, pasek ścieśniony: odstęp 8, „Zakończ turę” 150 px), raport tury
  „Zbadano…” + przycisk „Wybierz”, karta Biblioteki w mieście („Ulepszenie wymaga technologii: Pismo”).
- AI: Biblioteka i Akademia w stolicy przed rekrutacją, druga Biblioteka, priorytet Pisma/Astrologii.
  Tempo (symulacja 80 tur): AI 30–40 technologii; gracz z 2–3 akademiami ~50 tur na całe drzewko.
- Grafiki: `building_library[_<rasa>]` (6; brief: `docs/art-briefs/building-race.md` + opis w briefie agentów).
- Testy `tests/test_research.gd` (11). Zrzuty: `tools/screenshot.gd ... --campaign --research|--research-bar`.
- Znane uproszczenia: bonusy technologii nie są widoczne w karcie jednostki (etap 3: shader + ikonki); Admiralicja
  = +10% HP okrętów (nie „siła”); Krucjata działa na rasy undead/demons (także przyzwanych); AI nie wybiera
  technologii pod sytuację (tylko wagi rasy).

**Build 42 na telefonie: bez uwag.**

**Technologie — etap 2: nowe budynki (build 43)** — decyzje z ankiety i liczby: `docs/game-design.md`
(„Etap 2 — nowe budynki”, „Etap 2 wdrożony”).
- Dane: `buildings.json` → `forge` (`kingdom` / `kingdom_upgraded` = efekty jak technologie, nie sumują się),
  `granary` (`food_upkeep_cut`, `level_cost_cut`, `famine_turns`), `mine` (`terrain`, `trait_bonus`/`trait_mult`),
  `siege_workshop`; pole `tech` = to, co technologia odblokowuje (`unlock`), np. Głębokie sztolnie też dają `mine`.
  Technologie Kowalstwo/Spichlerze/Górnictwo/Inżynieria/Głębokie sztolnie bez `soon`.
- `Campaign`: `kingdom_bonus(f, field)` (→ `Research.total()` w `battle_values`/`auto_factor`), `_building_value`,
  `famine_turns` + `fac["famine"]` (licznik tur głodu, zdarzenie `famine_held`), `building_terrain_ok`,
  `upgrade_cost` −25% ze Spichlerzem, `upkeep` −25% żywności armii stojących przy Spichlerzu, `roster` +
  `GameData.common_units()` (race `any`), `defense_bonus(p, against)` + `siege_share` (machiny w auto-bitwie).
- Bitwa: odcinki muru, wyłomy, Katapulta i Taran — opis w `docs/battle-prototype.md` „Machiny oblężnicze i wyłomy”.
- AI: Kuźnia (→ ulepszenie), Spichlerz, Warsztat w stolicy wg złota; Kopalnia zamiast kamieniołomu na wzgórzach;
  `_siege_train` — kilka machin do armii stolicy (do połowy `siege_full`). AI nie celuje machinami w konkretne zamki.
- UI: karty budynków z opisami, „Nie na tym terenie” (Kopalnia), zdolność „×N obrażeń murom” w karcie jednostki.
- Grafiki: 24 budynki (`building_<key>[_<rasa>]`), `catapult_battle`, `ram_battle`, prop `wall_breach`; brief
  `docs/art-briefs/tech-buildings.md`. Uwaga agenta: dachy Światła są terakotowe (brief mówił „niebieskie” — błąd briefu).
- Testy: `tests/test_tech_buildings.gd` (9), w `test_battle_terrain.gd` 2 nowe (odcinki, wyłom). Zrzuty:
  `tools/shot_city.gd -- /tmp/c dwarves --tech`, `tools/shot_battle.gd -- /tmp/b 300 --machines`.
- Do sprawdzenia na telefonie: wyłom słabo widoczny z góry (gruz zasłaniają sąsiednie segmenty — widać obniżenie
  muru i chmurę pyłu); czytelność 4 nowych kart budynków; machiny wolne (18–22) — czy nie nudzą w bitwie.

**Build 43 na telefonie: bez uwag.**

**Technologie — etap 3: widoczne ulepszenia (build 44)** — decyzje z ankiety: `docs/game-design.md` („Etap 3”).
- Shader `battle_unit.gdshader`: flagi instancji `8 × stopień pancerza + 32 × stopień obrażeń` (0–3, z
  `BattleRenderData.upgrade_tiers(sim)` ← `sim.tech_armor`/`tech_dmg`) → błysk przesuwający się po metalu (jasne,
  mało nasycone piksele; biały = pancerz, złoty = obrażenia). `battle_arrow.gdshader`: `custom.w` = stopień obrażeń
  strzelców → płomień na grocie strzały / ostrzu topora.
- Ikonki: `tools/make_upgrade_icons.py` → `assets/ui/upgrades/` (8; generator używa `render()` z
  `make_trait_icons.py`). Logika `Research.unit_upgrades(values, kind)` / `army_upgrades(values, units)` (values =
  `battle_values(f)` albo `sim.tech[t]`), widżet `scripts/ui/upgrade_icons.gd` (`row`, `list`). Wpięte: karta
  jednostki (`city_screen._fill_stats`), panel armii (`world_map.gd`), pasek oddziału (`battle.gd`).
- Balans: `TECH_A`/`TECH_B` w `tools/battle_ai_duel.gd` (`all` = cała gałąź wojskowa); wyniki w `docs/units.md`
  („Technologie w bitwie”) — ulepszenia warte dużo więcej niż zakładało auto-rozstrzyganie → `Research.auto_factor`
  przekalibrowany (`AUTO_QUALITY_EXP` 1,35, `AUTO_ARMOR` 0,2). Liczb technologii nie zmieniano.
- Zrzuty: `tools/shot_battle.gd -- /tmp/b 300 --tech` (`_tech0..3` zbliżenia połysku, `_arrows` płonące strzały),
  `tools/shot_city.gd -- /tmp/c light --tech` (karta elity z ulepszeniami, panel armii).
- Do sprawdzenia na telefonie: czy połysk jest widoczny, ale nie męczy (prędkość `TIME * 0.32`, siła `0.18 + 0.12 ×
  stopień`); czytelność ikonek 26–30 px.

**Żniwa dusz — przemiana (build 44):** wskrzeszony wróg wstaje jako nieumarły tej samej roli (`Campaign.raised_as`,
tabela `data/perks.json` → `soul_harvest.raise_as`; elita → elita; cena many wg nieumarłego). Test
`test_soul_harvest_raises_by_role` pilnuje, żeby każda jednostka ras miała formę — **nowa jednostka = nowy wpis w `raise_as`**.

**Następny krok: etap 4** — drogi, zwiad/wieże, karawany, szpiedzy (`docs/game-design.md`, „Technologie i nowe
budynki”). Otwarte pytanie do właściciela: czy pełna gałąź wojskowa (+45% siły armii) nie jest za mocna.

Otwarte decyzje: warunki zwycięstwa/tryby, licencja (open source?), dźwięk (PixelLab
płatny — tylko za zgodą).

## Prompt startowy dla nowej sesji
> Cześć! Kontynuujemy Fantasy Kingdom. Przeczytaj CLAUDE.md i docs/handoff.md. Build 44 (etap 3 technologii:
> połysk ulepszonych jednostek, płonące strzały, ikonki ulepszeń; przemiana wskrzeszonych u nieumarłych) jest
> gotowy — zapytaj, co wyszło na telefonie. Potem etap 4 technologii (drogi, zwiad/wieże, karawany, szpiedzy) —
> zacznij krótką ankietą.
