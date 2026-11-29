# Przekazanie sesji (handoff)

Aktualizuj na końcu każdego dużego zadania (zasada 11 w CLAUDE.md). Ostatnia aktualizacja: build 35 (2026-11-29).

## Stan gry (build 35, main = PR #33)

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
- **Żegluga — etap 3 (build 35)**: bitwy morskie w czasie rzeczywistym (`NavalSim`/`NavalAI`/`NavalTerrain`,
  scena `scenes/battle/naval_battle.tscn`, widok `scripts/battle/naval_view.gd`): postawy floty (Ostrzał / Abordaż /
  Taran / Osłona), abordaż ze zdobywaniem okrętów, taran, wiatr + czar „Pomyślny wiatr”, naprawa, skały, mielizny,
  wybrzeże/jezioro wg akwenu; okręty w 8 kierunkach. Kampania: „Walcz” w oknie bitwy morskiej, obrona floty przed AI,
  flota czeka przed wrogiem, auto-rozstrzyganie = ta sama symulacja. Balans okrętów zmierzony (45–54%). Opis: `docs/naval.md`.
- **Ulepszenia**: ulepszony budynek (koszary/stajnie/świątynia) odblokowuje elitę; istniejące oddziały ulepsza się za
  różnicę ceny.
- **Aktualizacje w grze** (bez nowego APK): `tools/release.sh` → GitHub Actions publikuje paczkę (`docs/updates.md`).
- Testy: 101 w `tests/` + e2e (żegluga, bitwa morska z mapy, dotyk w bitwie — `tools/check.sh`).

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

**Balans:** `tools/battle_ai_duel.gd -- 1 1 30 rasaA:rasaB` (armie ~1200 złota; `rasa+` = elita za te same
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
3. **Żegluga** — etapy 1–3 zrobione (build 34–35). Do sprawdzenia na telefonie: bitwa morska (FPS wody, czytelność
   okrętów, przyciski postaw), czas tury AI (auto-bitwa 8×8 okrętów ~0,3 s na PC). Możliwe dalsze kroki: balans
   transportów z wojskiem (abordaż) i trudnego AI, lepsze AI morskie w kampanii (eskorty, blokady), przemalowanie
   niebieskich żagli Światła u wroga, okręty wspierające desant w bitwie lądowej.
4. **Unikalne perki ras** — ankieta z propozycjami; potem przeliczyć balans.

Otwarte decyzje: warunki zwycięstwa/tryby, licencja (open source?), bohaterowie (na razie nie), dźwięk (PixelLab
płatny — tylko za zgodą).

## Prompt startowy dla nowej sesji
> Cześć! Kontynuujemy Fantasy Kingdom. Przeczytaj CLAUDE.md i docs/handoff.md. Bitwy morskie (build 35) są gotowe —
> najpierw zapytaj mnie, co wyszło na telefonie, potem zaproponuj w ankiecie następny krok (perki ras albo poprawki żeglugi).
