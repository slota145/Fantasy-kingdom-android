# CLAUDE.md — Fantasy Kingdom

Strategiczna gra fantasy 2D na **Androida** (później PC), silnik **Godot 4.7** (GDScript),
grafiki postaci/propów z **SpriteKiln** (pixel art z modeli YAML).
Właściciel pisze po polsku — odpowiadaj po polsku. Kod, nazwy i komentarze w kodzie po angielsku;
teksty widoczne dla gracza po polsku (docelowo przez tłumaczenia).

## Przeczytaj zanim zaczniesz

| Plik | Kiedy |
|---|---|
| `docs/godot-cheatsheet.md` | zawsze przy pracy z kodem/scenami |
| `docs/spritekiln-cheatsheet.md` | przy tworzeniu/zmianie grafik postaci i propów |
| `docs/android-build.md` | przy eksporcie/budowaniu APK |
| `docs/game-design.md` | przy decyzjach o mechanice — punkty **[DO USTALENIA]** decyduje właściciel, nie agent |

## Struktura repo

```
project.godot, export_presets.cfg   konfiguracja Godota (Android / Linux / Windows)
scenes/        sceny .tscn (+ skrypt danej sceny obok, np. scenes/main/main.gd)
  main/ ui/ world/ units/
scripts/       skrypty współdzielone
  autoload/    singletony: GameState (stan), EventBus (globalne sygnały)
  core/        czysta logika gry (RefCounted, bez węzłów) — testowalna
  ui/ world/ units/
data/          dane balansu (JSON / .tres)
assets/        to, co trafia do gry: spritekiln/ (eksport SpriteKiln), ui/, fonts/, audio/
art/specs/     źródła SpriteKiln (YAML) — .gdignore, Godot ich nie importuje, do buildu nie trafiają
tests/         testy headless (run_tests.gd + test_*.gd)
tools/         skrypty pomocnicze (check.sh)
docs/          dokumentacja i ściągawki
addons/        pluginy Godota (np. addons/spritekiln/ — kopiuje się przy pierwszym eksporcie)
```

## Komendy

```bash
tools/check.sh                                          # import + testy + smoke run — PRZED KAŻDYM COMMITEM
godot --headless --path . -s res://tests/run_tests.gd   # same testy
spritekiln validate <spec.yaml>                         # po każdej edycji specu
spritekiln pose <spec.yaml> --dirs all                  # szybki podgląd (obejrzyj PNG narzędziem Read)
spritekiln render <spec.yaml> --export                  # finalny render → assets/spritekiln/<name>/
```

## Zasady

1. **Mobile first.** Każda funkcja musi działać dotykiem (landscape, 1280×720 bazowo, różne proporcje ekranu).
   Mysz/klawiatura jako dodatek pod PC — nie zakładaj hovera ani prawego przycisku jako jedynej drogi.
2. **Statyczne typy w GDScript**, taby, konwencje z `docs/godot-cheatsheet.md`.
3. **Logika oddzielona od widoku:** reguły gry w `scripts/core/` (testowalne), sceny tylko wyświetlają i przekazują input.
   Systemy rozmawiają przez sygnały / `EventBus`.
4. **Dane, nie hardcode:** statystyki jednostek, koszty, budynki → `data/`.
5. **Testy:** nowa logika w `scripts/core/` = nowy `tests/test_*.gd`. `tools/check.sh` musi przechodzić.
6. **Grafika:**
   - Postacie/jednostki/propy: SpriteKiln, jeden wspólny styl i kamera (topdown, 8 kierunków) dla całej gry.
   - Nie edytuj ręcznie wygenerowanych plików w `assets/spritekiln/` ani `out/` — zmieniaj YAML i renderuj ponownie.
   - Nie edytuj `assets/spritekiln/<name>/<name>.tscn` (nadpisywany) — rób sceny dziedziczące w `scenes/units/`.
   - Nie używaj assetów „showcase” SpriteKiln (all rights reserved). Przykłady CC0 są OK.
   - Generatory płatne (PixelLab MCP) — tylko po zgodzie właściciela.
7. **Commituj** `.uid` i `.import` razem z plikami. Nie commituj `.godot/`, `build/`, APK, keystore'ów.
8. Pracuj na wskazanym branchu, małe commity z opisem po angielsku.

## Kierunek graficzny (roboczy — potwierdzić z właścicielem)

- Pixel art, filtr Nearest, snap do pikseli (ustawione w `project.godot`).
- SpriteKiln: `view: topdown`, `directions: 8`, `mirror: true` dla symetrycznych postaci, rozmiar jednostki 48 px.

## Stan środowiska (cloud)

- Godot 4.7.2 jest zainstalowany (`godot`). Brak export templates i Android SDK → APK tylko lokalnie (patrz `docs/android-build.md`).
- SpriteKiln **nie jest jeszcze zainstalowany** — `pipx install "spritekiln[mcp]"`, potem jednorazowo
  `spritekiln init --engine godot --ai claude` (uwaga: `init` modyfikuje ten plik — scal zmiany, zachowaj te zasady).
