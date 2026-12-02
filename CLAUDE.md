# CLAUDE.md — Fantasy Kingdom

Strategiczna gra fantasy 2D na **Androida** (później PC), silnik **Godot 4.7** (GDScript),
grafiki postaci/propów z **SpriteKiln** (pixel art z modeli YAML).
Właściciel pisze po polsku — odpowiadaj po polsku. Kod, nazwy i komentarze w kodzie po angielsku.
Gra jest **dwujęzyczna: polski + angielski**, gracz wybiera język przy pierwszym uruchomieniu (i zmienia w menu).

## Przeczytaj zanim zaczniesz

| Plik | Kiedy |
|---|---|
| `docs/godot-cheatsheet.md` | zawsze przy pracy z kodem/scenami |
| `docs/spritekiln-cheatsheet.md` | przy tworzeniu/zmianie grafik postaci i propów |
| `docs/android-build.md` | przy eksporcie/budowaniu APK |
| `docs/game-design.md` | przy decyzjach o mechanice — punkty **[DO USTALENIA]** decyduje właściciel, nie agent |
| `docs/updates.md` | przy wydawaniu wersji i zmianach w `project.godot`/autoloadach (aktualizacje bez nowego APK) |
| `docs/units.md` | przy dodawaniu/zmianie jednostek i ras (tabela składów, jak dodać jednostkę) |
| `docs/battle-prototype.md` | przy pracy nad bitwami: architektura (dane zamiast węzłów, wątek, MultiMesh), AI, teren, oblężenia, wydajność |
| `docs/handoff.md` | **na starcie nowej sesji** — stan projektu, ostatnie zmiany, następne kroki, prompt startowy |
| `docs/history.md` | szczegóły techniczne dawnych buildów — tylko potrzebna sekcja (grep), nigdy całość |
| `docs/audio.md` | przy dźwięku/muzyce: `Sound`, `AudioMix`, `data/audio.json`, nowe dźwięki z PixelLab |
| `docs/pixellab-units.md` | **jednostki bitewne z PixelLab** (decyzja 2026-11-30: wszystkie rasy, po kolei) — procedura, id postaci |
| `docs/art-briefs/` | przy zlecaniu grafik agentom SpriteKiln (gotowe briefy: jednostka, rasa, elita, budynek + pułapki) |

## Struktura repo

```
project.godot, export_presets.cfg   konfiguracja Godota (Android / Linux / Windows)
scenes/        sceny .tscn (+ skrypt danej sceny obok, np. scenes/main/main.gd)
               start: main/boot.tscn → ui/language_select.tscn (1. uruchomienie) → ui/main_menu.tscn
               → ui/new_game.tscn (ustawienia) → world/world_map.tscn (mapa kampanii; „Kontynuuj” wczytuje zapis)
               battle/battle.tscn — bitwa (testowa / z kampanii / benchmark; opis: docs/battle-prototype.md)
               battle/naval_battle.tscn — bitwa morska (NavalSim; opis: docs/naval.md)
  main/ ui/ world/ units/ battle/
scripts/       skrypty współdzielone
  autoload/    singletony: Updater (ładuje pobraną aktualizację — NIE zmieniaj bez nowego APK), EventBus (globalne sygnały),
               Settings (ustawienia, język), UpdateService (sprawdzanie/pobieranie aktualizacji), GameState (stan)
  core/        czysta logika gry (RefCounted, bez węzłów) — testowalna; core/battle/ = bitwa: battle_sim
               (symulacja), battle_ai (dowódca), battle_terrain (teren, mury), battle_render_data,
               naval_sim / naval_ai / naval_terrain (bitwa morska);
               core/world/ = kampania: map_generator, campaign (stan, ekonomia, armie, tury, ulepszenia),
               campaign_ai, auto_battle, diplomacy, events (wydarzenia losowe)
  audio/       Sound (muzyka + efekty; węzeł pod autoloadem Settings) — opis: docs/audio.md
  battle/      widok bitwy (MultiMesh), naval_view (bitwa morska: Sprite2D na okręt, woda w shaderze)
  world/       widok mapy kampanii (WorldMapView: jeden shader + tekstury per prowincja)
  ui/          TouchCamera (przesuwanie/pinch/tap — używaj dla dużych map), UiTheme (wygląd drewno+złoto: panele,
               przyciski, kafle — używaj zamiast StyleBoxFlat; grafiki assets/ui/kit/)
  ui/ world/ units/
data/          dane balansu (JSON / .tres)
localization/  translations.csv (klucz,en,pl) + wygenerowane .translation (commitowane)
assets/        to, co trafia do gry: spritekiln/ (eksport SpriteKiln), ui/, fonts/, audio/
art/specs/     źródła SpriteKiln (YAML) — .gdignore, Godot ich nie importuje, do buildu nie trafiają
tests/         testy headless (run_tests.gd + test_*.gd)
tools/         check.sh, release.sh, import_audio.sh + audio_sources.tsv (dźwięki z PixelLab → OGG), make_ui_icons.py (ikony UI), screenshot.gd / shot_battle.gd / shot_city.gd / shot_naval.gd (zrzuty), bench_sim.gd, bench_battle.gd (koszt realistycznej bitwy: rasy, teren, AI, dane renderu),
               battle_ai_duel.gd / naval_duel.gd (pojedynki AI — balans), elite_mult.py (statystyki elity), scan_team_blue.py
docs/          dokumentacja i ściągawki
addons/        pluginy Godota (np. addons/spritekiln/ — kopiuje się przy pierwszym eksporcie)
```

## Komendy

```bash
tools/check.sh                                          # import + testy + smoke run — PRZED KAŻDYM COMMITEM
godot --headless --path . -s res://tests/run_tests.gd   # same testy
xvfb-run -a godot --path . --rendering-driver opengl3 -s "$PWD/tools/screenshot.gd" -- res://scenes/ui/main_menu.tscn /tmp/shot.png pl
                                                        # zrzut ekranu sceny (obejrzyj PNG) — sprawdzaj UI wizualnie
godot --headless --path . -s "$PWD/tools/bench_sim.gd"   # koszt symulacji bitwy (ms/tick) dla 200..3200 jednostek
godot --headless --path . --export-debug "Android" build/android/fantasy-kingdom-debug.apk   # APK (setup: docs/android-build.md)
tools/release.sh [--apk] "notatki PL" "notes EN"        # wydanie aktualizacji (docs/updates.md)
spritekiln validate <spec.yaml>                         # po każdej edycji specu
spritekiln pose <spec.yaml> --dirs all                  # szybki podgląd (obejrzyj PNG narzędziem Read)
spritekiln render <spec.yaml> --export                  # finalny render → assets/spritekiln/<name>/
godot --headless --path . -s "$PWD/tools/battle_ai_duel.gd" -- 1 1 30 dwarves:orcs   # balans: wygrane = grep -c winner=0
```

Scalanie do main po każdej większej funkcji (właściciel tego chce): PR przez `gh api -X POST repos/<owner>/<repo>/pulls`,
merge `gh api -X PUT .../pulls/N/merge -f merge_method=merge`, potem branch roboczy od nowa z `origin/main`
(`git checkout -B <branch> origin/main && git push --force-with-lease`). Szczegóły i przykład: `docs/handoff.md`.

## Zasady

1. **Mobile first.** Każda funkcja musi działać dotykiem (landscape, 1280×720 bazowo, różne proporcje ekranu).
   Mysz/klawiatura jako dodatek pod PC — nie zakładaj hovera ani prawego przycisku jako jedynej drogi.
2. **Statyczne typy w GDScript**, taby, konwencje z `docs/godot-cheatsheet.md`.
3. **Logika oddzielona od widoku:** reguły gry w `scripts/core/` (testowalne), sceny tylko wyświetlają i przekazują input.
   Systemy rozmawiają przez sygnały / `EventBus`.
4. **Dane, nie hardcode:** statystyki jednostek, koszty, budynki → `data/`.
5. **Lokalizacja — każdy tekst widoczny dla gracza przez klucz tłumaczenia**, nigdy wpisany na sztywno:
   - Dodaj wiersz do `localization/translations.csv` z **oboma** językami (`KLUCZ,English,Polski`) — test
     `test_every_key_translated` pilnuje, żeby żadnej kolumny nie brakowało. Klucze `UPPER_SNAKE` z prefiksem obszaru (`MENU_`, `HUD_`, `RES_`, `UNIT_`…).
   - W scenach: `text = "MENU_NEW_GAME"` (Label/Button tłumaczą się same). W kodzie: `tr("HUD_TURN") % turn`.
   - Wyjątek: nazwy języków na ekranie wyboru (`auto_translate_mode = 2` = wyłączone).
   - Polskie teksty bywają ~30% dłuższe — UI musi to mieścić. Po zmianie CSV uruchom import (`tools/check.sh`) i commituj `.translation`.
6. **Testy:** nowa logika w `scripts/core/` = nowy `tests/test_*.gd`. `tools/check.sh` musi przechodzić.
7. **Grafika:**
   - **Jednostki bitewne: PixelLab** (decyzja właściciela 2026-11-30, rasa po rasie — `docs/pixellab-units.md`;
     zgoda na generacje dla tego zadania). Reszta postaci/propów: SpriteKiln, jeden wspólny styl i kamera (topdown, 8 kierunków) dla całej gry.
   - **Wersje bitewne jednostek** (`art/specs/characters/<unit>_battle/`): `directions: [se]` (gra odbija lustrzanie),
     tylko `idle` + `attack` (z eventem `hit` albo `release`), bez chodu — gra robi podskok w shaderze.
     Wpis w `data/units.json` wskazuje eksport (`assets/spritekiln/<unit>_battle/<unit>_battle`).
   - Nie edytuj ręcznie wygenerowanych plików w `assets/spritekiln/` ani `out/` — zmieniaj YAML i renderuj ponownie.
   - Nie edytuj `assets/spritekiln/<name>/<name>.tscn` (nadpisywany) — rób sceny dziedziczące w `scenes/units/`.
   - Nie używaj assetów „showcase” SpriteKiln (all rights reserved). Przykłady CC0 są OK.
   - Generatory płatne (PixelLab MCP) — tylko po zgodzie właściciela.
8. **Commituj** `.uid` i `.import` razem z plikami. Nie commituj `.godot/`, `build/`, APK, keystore'ów.
9. Pracuj na wskazanym branchu, małe commity z opisem po angielsku.
10. **Wydania:** właściciel dał ogólną zgodę na publikowanie wydań (2026-11-28) — po skończonej, przetestowanej
    zmianie, którą warto sprawdzić na telefonie, wydaj ją `tools/release.sh` i napisz właścicielowi, co weszło.
    **Aktualizacje:** zmiana w `project.godot`, `export_presets.cfg` albo `scripts/autoload/updater.gd` wymaga
    nowego APK — wydaj ją z `tools/release.sh --apk` (szczegóły: `docs/updates.md`).
11. **Długie sesje — oszczędzanie tokenów (polecenie właściciela, 2026-11-28):** po zakończeniu dużego zadania w długiej
    sesji zaktualizuj `docs/handoff.md` (krótko: stan, następne kroki, otwarte decyzje; szczegóły buildu → `docs/history.md`) i napisz właścicielowi
    **gotowy prompt do następnej sesji** (krótki, po polsku, wskazujący `docs/handoff.md`), żeby mógł zacząć nową
    sesję zamiast ciągnąć starą. Wszystko, czego potrzebuje następna sesja (briefy agentów, skrypty, decyzje), ma być
    w repo — nie w scratchpadzie, który znika z sesją.
12. **Balans** mierz pojedynkami AI (`tools/battle_ai_duel.gd`), nie na oko; zapisuj wyniki w `docs/units.md`.
    Obecny balans ras jest tymczasowy (do przeliczenia po perkach ras).

## Kierunek graficzny (ZATWIERDZONY 2026-11-28, zapisany w `spritekiln.toml` → `[style]`)

- Pixel art, filtr Nearest, snap do pikseli (ustawione w `project.godot`).
- SpriteKiln: topdown 38°, **8 kierunków bez odbicia**, postać ludzka ~44 px na klatce **64 px** (`camera.scale` 0.04).
- **Proporcje stylizowane** (głowa 1.25×), **twarze minimalne** (tylko oczy), **animacja płynna** (chód 8 klatek).
- Wykończenie: kontur `selective`, cieniowanie `soft`, linie `depth`, odblaski tak, bez ditheringu, światło `classic`.
- Paleta **`fairytale`** (`art/specs/palettes/fairytale.yaml`): jasna, nasycona, bajkowa; cienie fioletowe, nigdy czarne.
  Nowe materiały = nowe rampy w tej palecie (`spritekiln palette ramp "#hex" --steps 6`, potem rozjaśnij dolne tony).
- **Asset wzorcowy:** `art/specs/characters/knight/knight.yaml` — nowe postacie mają do niego pasować
  (`spritekiln review <spec> --against art/specs/characters/knight/knight.yaml`).
- Materiały eksploracji stylu (do porównań): `docs/style-exploration/`.
- Zmiana stylu tylko na wyraźne polecenie właściciela.

## Stan środowiska (cloud)

- Skrypt startowy środowiska (Default) instaluje: Godot 4.7.2, SpriteKiln, export templates, Android SDK
  (`/opt/android-sdk`) i ustawia ścieżki edytora → `godot --headless --path . --export-debug "Android" ...` działa od razu.
  Jeśli czegoś brakuje (np. inne środowisko) — ręczne komendy w `docs/android-build.md`.
- SpriteKiln 0.4.0: projekt już zainicjowany (`spritekiln.toml`, `.mcp.json`, `.claude/skills|agents`, `.spritekiln/agent/`).
  Kontener cloud jest ulotny — jeśli `spritekiln` nie istnieje: `uv tool install "spritekiln[mcp,fast]"`
  (albo `pipx install ...`). **Nie uruchamiaj ponownie `init`** — do odświeżenia plików AI służy `spritekiln update --files`.
- Blok `spritekiln:begin…end` poniżej generuje SpriteKiln — nie edytuj go ręcznie.

<!-- spritekiln:begin (generated from docs/agent by spritekiln; edit the sources, not this block) -->
## SpriteKiln assets
Sprites in this project are made with SpriteKiln: a YAML spec (skeleton, SDF primitives, materials, palette,
animations) is rendered into animated 8-direction pixel art (atlas + JSON + normal/emissive maps).

Read before working on an asset: `.spritekiln/agent/workflow.md` (commands and the working loop), `.spritekiln/agent/style.md` (the
project's art style) and `.spritekiln/agent/spec.md` (the spec format). Then, as needed: `.spritekiln/agent/modeling.md`,
`.spritekiln/agent/splash-to-model.md`, `.spritekiln/agent/animation.md`, `.spritekiln/agent/art-direction.md` and `.spritekiln/agent/recipe.md` (the modeler → art
director → animator recipe).

Rules that matter:
- Art style first: run `spritekiln style` before the first asset of a session. If no style is recorded,
  interview the user with the questions of `.spritekiln/agent/style.md` and record the answers before generating
  anything. Follow the recorded style in every asset; change it only when the user explicitly asks.
- Run `spritekiln validate <spec>` after every edit; problems come with file:line:column.
- Iterate with `spritekiln pose <spec> --dirs all` (about 1 s per direction); `spritekiln render` only at the end.
  After an edit to a model you have already seen whole, `--changes` shows only the directions that changed.
- Tie each `must_keep` trait of the `brief` to its parts in `review.keep`: QA then says where it stops reading.
- Judge a clip's motion on `spritekiln arcs <spec> --anim <clip>` before its contact sheet.
- A character's head and hair are decided in its `brief.head` and judged up close with
  `spritekiln pose <spec> --focus head --dirs all`: on a normal preview a face is a few pixels.
- Never call something visual good without looking at the PNG. If you cannot see images, use the numbers of
  `spritekiln review` (value, contrast, pixels per material, IoU) and `qa.json`.
- Keep the camera pitch, light and `camera.scale` shared by every asset of the game.
- Outputs under `out/` are generated: never edit them.
- `spritekiln export <spec>` hands a render to the engine configured in `spritekiln.toml`.
- With an MCP client, `spritekiln mcp` serves these operations as tools that return images and JSON.

Claude Code: skills `spritekiln`, `spritekiln-splash-to-model`, `spritekiln-animation`; agents `character-modeler`, `animator`, `pixel-art-director` (see `recipe.md` for the order; send an art director's fixes to the agent that made the model or the clips, with SendMessage, instead of starting a new one).
<!-- spritekiln:end -->
