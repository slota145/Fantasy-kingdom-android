# Historia buildów (szczegóły techniczne)

Archiwum z `docs/handoff.md` — **czytaj tylko potrzebną sekcję** (grep po nazwie systemu), nie cały plik.
Nowe wpisy dopisuj na końcu, a w handoffie zostaw jedną linię ze wskaźnikiem tutaj.

## Stan gry do buildu 41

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


## Kolejne etapy (build 39–44)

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


## Build 45 — etap 4 technologii (drogi, wieże, karawany, szpiedzy)
Decyzje: `docs/game-design.md` „Etap 4 — nowe akcje”. Reguły liczbowe: `data/campaign.json` (`road`, `caravan`, `spy`).
- **Punkty ruchu ×2** (`Campaign.MP_UNIT = 2`, `MOVE_POINTS = 6`): koszt terenu z `terrain.json` i premie ruchu
  (bohater, technologie) liczą się w „krokach” i są mnożone. Droga: krok między dwiema prowincjami z `roads[p] == 2`
  kosztuje połowę (min 1), nie dotyczy przepraw morskich. Panel pokazuje ruch w krokach (`_steps`: „2”, „1.5”).
  Zapis `version 4`; starsze zapisy mnożą `mp` armii ×2 przy wczytaniu.
- **Drogi**: `Campaign.roads` (0/1 w budowie/2), `build_road()` (przycisk w panelu własnej prowincji), gotowe w
  następnej turze; rysowane w `WorldMapView._draw_routes` (brązowy pas). Każdy może z nich korzystać. Sabotaż szpiega
  niszczy drogę, gdy w prowincji nie ma budynków.
- **Wieża strażnicza**: budynek `watchtower` (`no_slot` — nie zajmuje miejsca, `Campaign.used_slots()`), widzi
  `1 + sight` pierścieni (`reveal_rings`), alarm `tower_alert` w `begin_end_turn` (wroga armia, która weszła w zasięg
  w turze AI). Grafiki 6 ras: `building_watchtower[_<race>]`.
- **Karawany**: `scripts/core/world/caravans.gd` (`Campaign.caravans`): z miasta z rynkiem do innego swojego/
  sojuszniczego miasta (poz. ≥ 2 lub stolica, ≤ 10 kroków), droga omija ziemie wrogów; wroga armia/najeźdźcy na trasie
  = 0 złota. Wartość = base + per_step·kroki + per_level·(poziomy) + road_bonus·drogi (×1,25 do sojusznika).
  Szlak znika, gdy miasto zmieni właściciela, straci rynek albo sojusz się skończy. Złota kropkowana linia na mapie.
- **Szpiedzy**: `scripts/core/world/spies.gd` (`Campaign.spies`), figurka `spy_map` (rysowana tylko dla gracza).
  Werbunek w mieście (max 3), 2 kroki/turę po dowolnym terenie, widzi swoją prowincję + sąsiadów. Akcje w prowincji
  nie-sojuszniczego królestwa: sabotaż (losowy budynek albo droga), kradzież złota (15% zapasu, 20–150), kradzież
  nauki (2× nauka ofiary na turę). Szansa sukcesu/wykrycia z danych, wieża ofiary +20% wykrycia; złapany szpieg ginie
  i psuje opinię ofiary. Po akcji 2 tury ukrywania. AI: drogi od stolicy, wieże na granicy, karawany z rynków,
  1–2 szpiegów przeciw wrogom (zdarzenia `spy` trafiają do raportu tury gracza).
- Testy: `tests/test_stage4.gd`. Zrzut: `tools/screenshot.gd ... --campaign --stage4`.

## Build 46 — interfejs z ikonami, kręte drogi z wozami, wybór rasy zamkami
- Prośba właściciela po buildzie 45: mniej surowego tekstu, więcej intuicyjnych ikon; drogi organiczne zamiast
  prostych linii, z wozami; wybór rasy przez stuknięcie w zamek.
- Ikony: `tools/make_ui_icons.py` → `assets/ui/icons/` (16×16 + kontur, paleta jak `make_trait_icons.py`): surowce,
  nauka, ruch, miejsca, akcje (miasto, budowa, rekrutacja, okręty, karczma, droga, karawana, szpieg, sabotaż, podział,
  scalenie, atak, marsz, anuluj, zaokrętuj, ofiara, dyplomacja, następna, koniec tury, obrońcy) + `wagon.png` (wóz z koniem).
- Widżety `scripts/ui/ui_kit.gd` (`UiKit`): `amount` (ikona+liczba), `cost_row` (koszt/zysk; czerwone gdy brak),
  `unit_tile`/`units_grid` (wizerunek jednostki wycięty z pierwszej klatki + liczba), `hero_tile` (portret, poziom,
  złota ramka gdy czeka poziom), `action_button` (kwadrat: ikona + krótki podpis, `meta caption` dla testów),
  `cost_button`, `text_cost_button`, `treasury`. Krótkie podpisy: klucze `ACT_*`.
- Użyte w: górnym pasku (surowce z przyrostem, nauka, koniec tury), panelu prowincji/floty/szpiega/trasy/desantu,
  przyciskach w rogu (Następna, Dyplomacja), ekranie miasta (zakładki z ikonami, skarbiec, koszty w przyciskach,
  statystyki jednostki ikonami). Teksty CITY_UPGRADE_BUILDING/UNITS, CITY_BUILD_SHIPS, CITY_TOTAL bez „(%s)”.
- Nowa gra: rząd kafli ze stolicą każdej rasy (kolor rasy) zamiast listy; `_race_idx`.
- Drogi (`world_map_view.gd`): `road_curve(p, q)` — krzywa Béziera z deterministycznym wygięciem + falowanie, strona
  wygięcia wybierana tak, by droga została w obu prowincjach (`province_at`); rysunek: obrzeże, ziemia, 2 koleiny.
  Dekoracje stojące na drodze (lub tuż pod nią) chowane w MultiMesh (`_clear_decor_on_roads`), warstwa dekoracji pod
  drogami. Wozy: ~1 na 2 odcinki (max 16) + złoty wóz na każdy otwarty szlak karawany (linia karawany też po krzywych);
  `_process` przesuwa je tam i z powrotem z postojami (rng tylko wizualny).
- Zrzut sieci dróg: `tools/screenshot.gd ... pl 30 --campaign --no-fog --roads 10 --zoom 1.2` (liczba klatek po języku
  jest wymagana, inaczej flagi się przesuwają).

## Build 47 — większe mapy i do 15 przeciwników
- Rozmiary w kreatorze: + Gigantyczna 250, Kolosalna 400, Epicka 550 prowincji. Sufit: tekstura wygładzonej mapy
  (szerokość mapy × 4 px) ≤ 4096 px na telefonach, najciaśniej na wyspach (550 → 4044 px). `MapGenerator.dimensions()`;
  test `tests/test_big_games.gd` pilnuje, żeby każdy rozmiar z `new_game.gd SIZES` się mieścił.
- Pomiary (kontener, programowy GL): generowanie 160 → 1,6 s, 500 → 4,9 s, 800 → 7,9 s (wątek + nakładka); tura AI
  ~20–30 ms; klatka mapy 160 → 27 ms, 500 → 37 ms, 800 → 47 ms; odświeżenie (tap) 14 → 33 → 48 ms; dekoracje 22k → 59k → 102k.
- Przeciwnicy: `Campaign.MAX_AI = 15`, 16 kolorów AI; `Campaign.ai_palette()` pomija kolory bliskie kolorowi gracza
  (wcześniej leśne elfy dzieliły zieleń z AI).
- Kamera: minimalny zoom dopasowany do wysokości świata (`min(0.15, 720 / wysokość)`).
- `tools/screenshot.gd`: flaga `--provinces N`.

## Build 48 — kreator nowej gry, scenariusze, wybór miejsca startu, nowe modyfikatory
- Decyzje z ankiet: `docs/game-design.md` „Nowa gra: kreator, scenariusze, modyfikatory”.
- Kreator (`scenes/ui/new_game.gd`): 3 strony (`_race_page`, `_world_page`, `_rules_page`), Wstecz/Dalej; suwaki
  `_slider()` (−/+, duży złoty uchwyt) — wielkość 30–550 co 10 (nazwa z `SIZES`), AI 1–15 (max = prowincje/4),
  kontynenty 2–5; kafle scenariuszy i modyfikatorów (`UiKit.action_button`, złota ramka = wybrane);
  wykluczenia: `excludes` w `data/modifiers.json` i scenariusza. Zrzut: `tools/screenshot.gd ... --step N`.
- Scenariusze: `data/scenarios.json` + `scripts/core/world/scenarios.gd` (`Scenarios`): `ai_race` (wojna domowa,
  dobro/zło), `reserved` + `pick_hill` (Święta Stolica: najbliżej środka mapy, nie stolica), `setup_world`
  (`_share_land` — ostatnia twierdza 100%, imperium 50%), `setup_diplomacy` (sojusze/wojny + `Diplomacy.lock`),
  `tick` (licznik Świętej Stolicy → `winner`, bunty imperium), `on_week` (fale inwazji co 3 tyg. = najeźdźcy w
  prowincji najbliżej krawędzi każdego królestwa), `income_mult` (korupcja imperium ×0,6). Stan:
  `Campaign.scenario_state` (zapisywany). AI ceni Świętą Stolicę (+3 do oceny celu).
- Modyfikatory (12 nowych): efekty w `campaign.gd` przez `Scenarios.mod_value`; dyplomatyczne w `diplomacy.gd`
  (`locked`, wieczne wojny, opinia „Bratnie dwory”).
- Wybór miejsca startu: `config.pick_start` → mapa w trybie wyboru (`world_map.gd` `_clear_for_pick`, `_start_pick`,
  `_pick_tapped`, `_begin_at`): pusty świat bez mgły, stuknięcie → potwierdzenie → `Campaign.new_game(cfg + start,
  ta sama mapa)`. `Campaign.start_candidates()`, `_pick_capitals(count, first, reserved)`. Zrzut: `--pick`.
- UI: licznik Świętej Stolicy w górnym pasku, korona na mapie, panel prowincji; dyplomacja: zablokowane relacje.
- Testy: `tests/test_scenarios.gd` (13), `test_settings` łapie wiersze CSV z nadmiarem kolumn (przecinek bez cudzysłowu).

## Build 50 — animowane menu główne (PixelLab)
- Grafiki z PixelLab (płatny generator — na prośbę właściciela, 2026-11-30): tło `create_image_pro` 640×360
  (ref: zamek `castle_map`, ~25 generacji), chmury 128×64 (4 warianty, użyte 3), smok 64×64 — pierwszy był zbyt
  infantylny (uwaga właściciela), drugi „majestatyczny, groźny, NIE cute/chibi” (16 wariantów, wybrany nr 14),
  animacje `animate_image` (smok 8 klatek, flagi zamku 8 klatek; ostatnia = pierwsza → pętla). Razem ~49 generacji.
  Smok rysowany w skali 0,5 krajobrazu (1 px smoka = 1 px ekranu) — daleko, nad górami, wolne uderzenia skrzydeł.
- `assets/ui/menu/` (bg, cloud0-2, dragon.png i flags.png = paski klatek). Flagi: z klatek wzięte tylko piksele flag + 2 px wokół (kontur; bez tego stary kontur zostawał jako czarne paski — build 51)
  (różowe; reszta przezroczysta), bo model ruszał też niebo.
- `scripts/ui/menu_backdrop.gd` (`MenuBackdrop`): tło „cover” (dowolne proporcje ekranu), chmury dryfują i znikają
  przed zamkiem, smok przelatuje co 9–16 s, flagi 7 kl/s. Menu przesunięte w lewą część (`Center` anchor_right 0.42).

## Build 52 — UI drewno + złoto (PixelLab) i pikselowy font
- Decyzja właściciela (ankieta 2026-11-30): styl **drewno + złoto**, zakres: wspólny zestaw UI, HUD mapy, ekrany
  kampanii, HUD bitwy, pikselowy font. Dźwięk/muzyka później (patrz handoff).
- Grafiki PixelLab `create_ui_asset` (paleta z `fairytale.yaml`: wood/gold/cape/ink) + `create_ui_states`
  (pressed/disabled/selected), ~65 generacji. Elementy pocięte do `assets/ui/kit/` (1 px tekstury = 1 jednostka UI):
  panel (duże okna, złote narożniki z rubinem), frame (smukła ramka), button(+stany), tile(+stany), slot, ribbon,
  bar/bar_red/bar_blue/bar_white (white = szara kopia wypełnienia, barwiona modulate), strip (górny pasek), knob.
  Napisy wypalone w szablonie = bezużyteczne — generuj elementy przez `pieces` BEZ etykiet („NO text”).
- `scripts/ui/ui_theme.gd` (`UiTheme`): 9-slice `StyleBoxTexture` (marginesy w `SLICE`/`CONTENT`), `build()` = globalny
  Theme. **Settings._ready scala go z `ThemeDB.get_default_theme()`** — motyw na root Window NIE dochodzi do węzłów pod
  CanvasLayer (HUD mapy/bitwy). Pomocnicze: `panel()`, `frame()`, `tile(state)`, `button(state)`,
  `style_button(b, square, tint, toggle)` (toggle = jasny „selected” gdy włączony), `frame_for(color)` (stare płaskie
  kolory → odcień: neutralny fiolet = bez tintu, zielony/czerwony… = ten odcień), `bar_fill(color, tint)`,
  `add_backdrop(parent)` (animowane tło menu przyciemnione — nowa gra, wczytaj, aktualizacje, język).
- `UiKit.tile_style` → drewniany kafel (wyróżniony = „selected”). Pełnoekranowe ekrany (miasto, dyplomacja, bohater,
  badania) w dużej ramce `panel()`, marginesy 30.
- Font: PixelLab `create_font` nie ma polskich liter → **Jersey 15** (Google Fonts, SIL OFL; licencja
  `assets/fonts/Jersey15-OFL.txt`), przeskalowany 1,3× przez `unitsPerEm` 1350→1040 (fontTools), nazwa „Jersey 15 FK”
  — rozmiary czcionek w kodzie zostały bez zmian. Odrzucone: Pixelify Sans („B” wygląda jak „G”), VT323, Silkscreen
  (bez polskich liter).

## Build 53 — dźwięk i muzyka (PixelLab)
- System audio: `Sound` (węzeł pod autoloadem `Settings`, bez zmian w `project.godot`), `AudioMix` (logika, testy
  `tests/test_audio.gd`), katalog `data/audio.json`, suwaki `SoundSettings`. Opis: `docs/audio.md`.
- Muzyka (bajkowa orkiestra, pętle PixelLab `make_music_loop`): menu, mapa kampanii, bitwa, bitwa morska; fanfara
  zwycięstwa i lament porażki po bitwie. Przenikanie 1,2 s przy zmianie sceny.
- 25 efektów: kliknięcia UI, monety, budowa, rekrutacja, marsz, dzwon końca tury, wydarzenie, odkrycie technologii,
  róg bitewny, szczęk broni (3 warianty), salwa strzał, katapulta, głaz w mur, brama, czary (ogień, światło),
  taran i zatonięcie okrętu, pętle: wrzawa bitwy, fale morza.
- `tools/import_audio.sh` + `tools/audio_sources.tsv` (pobieranie z biblioteki PixelLab, OGG, normalizacja głośności).
- Rozmiar: ~11 MB (muzyka ~2,3 MB na utwór, Vorbis q3).

## Build 66 — Burzoskrzydli (pierwsza nowa rasa)
- Ankiety właściciela: wszystko lata, perk bitewny = piorun łańcuchowy gromnika, perk mapy = lot nad mapą; wygląd —
  mieszanka ptaków, błękit + złoto; tier 6 wielki orzeł → orzeł gromu, tier 7 feniks powietrza → feniks burzy.
- `BattleSim`: `chain` (`_chain`, perk `storm_chain`: skoki/zasięg/osłabienie w `perks.json`, tech `chain_jumps`),
  `gust` / `gust_push` / `gust_stun` (`_gust` przy każdym czarze szamana; krasnoludy i machiny tylko się chwieją),
  `low_flight` → `k_air` (kolizje i blokowanie liczone dla „powietrza”, teren dla `k_fly`), linia „back” dla
  zasięgu ≥ 100. `BattleAI._role_of_kind`: dystansowe = pocisk albo zasięg ≥ 100; oskrzydlający = prędkość ≥ 70
  (wcześniej każdy latający — inne rasy bez zmian, ich latające mają ≥ 70). Efekty: `gust`, wiązka `wind`, piorun.
- Kampania: `step_cost` = 1 krok dla `sky_flight`, `Heroes.move_points` +1. Brak okrętów (pusty `ship_roster`).
- 4 czary (Tylny wiatr, Wir, Uderzenie gromu, Burza), 2 perki bohatera (Pan przestworzy, Oko burzy), 2 techy
  (Jeźdźcy wiatru, Wezwanie gromu), 17 budynków + wioska z PixelLab.
- Usunięte stare eksporty SpriteKiln elfów i krasnoludów (zaakceptowane PixelLab).

## Build 67 — Lud Przypływu (druga nowa rasa)
- Ankiety właściciela: perk mapy = marsz po dnie, perk bitwy = brody wszędzie + mokra siła, słabość = wolni na lądzie;
  barwy turkus + niebieski + zielone wodorosty; skład: rybolud-okoń, żabolud z oszczepami, krab, syrena-kapłanka,
  rybolud na rekinie, morska hydra, wężowaty lewiatan. Poprawki w trakcie: krab „zbyt infantylny” → groźny weteran;
  żabolud-elita bez skojarzeń z Żółwiami Ninja; lewiatan wężowaty (pierwszy wyszedł pionowym wielorybem).
- `BattleSim`: `PERK_TIDE` — `_blocks(t, swim)` / `_passable(i, …)` (woda przejezdna dla nich; omijanie przeszkód i
  odpychanie też), bez trasy przez bród gdy rzeka (nie mur), `_ground_speed` ×`swim_speed` w wodzie/brodzie,
  `_out` ×`damage` i regeneracja gdy `terrain.wet_at` (siatka „przy wodzie” liczona leniwie, 3 kratki). `heads`
  (`k_heads`): jeden cios gryzie tylu wrogów w zasięgu (hydra 3, elita 5).
- Kampania: `march_neighbors(f, p)` (sąsiedzi + wybrzeża akwenów prowincji dla `seabed_march`), `is_march_neighbor`;
  używane w `find_path`, `reachable`, `can_move`, ataku z kolejki, obronie i `CampaignAI._choose_target`.
  `step_cost`: cieśnina = 1 krok, marsz wzdłuż akwenu = `sea_step` (2). Brak okrętów (pusty `ship_roster`).
- 4 czary (Prąd wsteczny, Fala przypływu, Uzdrawiające źródło, Wezwanie głębin — 2 hydry), 2 perki bohatera (Strażnik
  rafy, Jeździec prądów), 2 techy (Taktyka rafy, Pieśń głębin), 17 budynków + wioska z PixelLab, strona „dobra” w
  scenariuszu. Testy: `test_seabed_march_*`, `test_tide_strength_*`, `test_hydra_heads_*`, kampania 30 tur.

## Build 68 — bohaterowie z PixelLab, ikona gry
- 8 bohaterów PixelLab (6 starych ras w nowej grafice + Burzoskrzydli: orzeł-władca burzy, Lud Przypływu: królowa
  syren); `HeroArt.base` → `assets/pixellab/hero_<rasa>_battle` (stare SpriteKiln jako zapas). Brakujące tytuły
  `HERO_TITLE_STORMWINGS` / `_TIDEFOLK` dodane, test `test_every_race_has_a_hero`.
- Ikona gry z PixelLab (`docs/pixellab-units.md` „Ikona gry”): `icon.png` zamiast `icon.svg`, ikony launchera
  Androida w `export_presets.cfg` → wydanie z nowym APK.

## Build 69 — Pryzmaci (trzecia nowa rasa), Lud Przypływu na akwenach
- Ankiety: perk bitwy odbicie pocisków i czarów, perk mapy kopalnie kryształów, słabość powolni; barwy fiolet + róż +
  tęcza. `BattleSim`: `PERK_PRISM` — `_damage` zmniejsza obrażenia o `reflect` gdy `_ranged_src != -2` (pocisk:
  `pr_src`, promień: cios z dystansu > `MAGIC_REACH` bez pocisku, czar: -1 w `cast`/`spells.tick`) i oddaje je
  strzelającemu (fx `beam` kind `prism`, tęczowe linie w `battle_view`). `k_prism` (`prism_beams`) +
  `_prism_split` (tech `prism_beams` w `Research.BATTLE_FIELDS`). Kampania: `crystal_mines.yield` per teren w
  `province_yield` (tech `crystal_yield`), `move: -1` w `Heroes.move_points`. Balans: bez perku 0/10, odbicie 30% →
  prawie 12/12, 17% → ~55%.
- Lud Przypływu: `Campaign.dive(army, zone)` → flota `deep: true` bez okrętów (ładunek = armia, pojemność ∞,
  `sea_moves` 2), `hostile_fleets` pomija głębokie (nie blokują, nie można ich atakować), `_deep_battle` (AutoBattle
  armia vs okręty, ładunek wroga = bonus obrony), `_drop_empty_deep` po lądowaniu / na koniec tury, `fleet_at(..., deep)`.
  UI: akweny podświetlone przy wybranej armii, 2 stuknięcia / przycisk „W morze”, panel głębokiej armii, atak na
  okręty w tym samym akwenie, marker z bąblami. Test `test_tidefolk_dive_into_the_sea_and_land`.
