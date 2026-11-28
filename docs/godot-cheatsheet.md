# Godot 4.7 — ściągawka dla agentów

Wersja w kontenerze: **Godot 4.7.2 stable** (`/usr/local/bin/godot`, sam silnik, bez export templates).
Projekt: GDScript, renderer **GL Compatibility** (najszersze wsparcie telefonów z Androidem).

## Komendy CLI (headless, bez okna)

```bash
godot --headless --path . --import                   # import assetów, tworzy .godot/ i pliki .uid/.import
godot --headless --path . -s res://tests/run_tests.gd   # testy
godot --headless --path . --quit-after 60            # odpal główną scenę na 60 klatek (smoke test)
godot --headless --path . --check-only -s res://path/script.gd   # sam parse skryptu
godot --headless --path . --export-debug "Android" build/android/fk.apk   # wymaga templates + SDK, patrz android-build.md
tools/check.sh                                       # wszystko powyżej naraz — uruchamiaj przed commitem
# zrzut ekranu sceny (headless nie renderuje, więc przez Xvfb); ostatni argument = język (pl/en, opcjonalny)
xvfb-run -a godot --path . --rendering-driver opengl3 -s "$PWD/tools/screenshot.gd" -- res://scenes/ui/main_menu.tscn /tmp/shot.png pl
```

Uwaga: przy *pierwszym* imporcie świeżego klonu bez plików `.translation` Godot wypisze „Cannot open file …translation”
— uruchom import drugi raz (dlatego `.translation` są commitowane). `ERR_CANT_OPEN` przy zrzutach to brak audio w Xvfb — ignoruj.

Szukaj w wyjściu `SCRIPT ERROR`, `Parse Error`, `ERROR:` — Godot często zwraca kod 0 mimo błędów.

## Co commitować

- TAK: `project.godot`, `export_presets.cfg`, `*.tscn`, `*.tres`, `*.gd`, **`*.gd.uid`**, **`*.import`**, `icon.svg`, `addons/`.
- NIE: `.godot/`, `build/`, `*.apk/*.aab`, `export_credentials.cfg`, keystore'y.
- Pliki `.uid` (Godot 4.4+) trzymają stałe ID zasobów — przenosząc plik, przenieś też jego `.uid`/`.import`.

## Edycja plików scen ręcznie (.tscn)

Agenci nie mają edytora, więc piszą `.tscn` tekstowo:
- Nagłówek: `[gd_scene load_steps=N format=3]` (N = liczba ext/sub resources + 1; Godot to toleruje i poprawi).
- `[ext_resource type="Script" path="res://..." id="1_x"]` → użycie `script = ExtResource("1_x")`.
- Węzeł: `[node name="X" type="Label" parent="UI/Root"]`; korzeń nie ma `parent`, dzieci korzenia mają `parent="."`.
- `unique_name_in_owner = true` → w skrypcie `%X`.
- Po edycji zawsze `tools/check.sh` (wyłapie złe ścieżki/ID).

## Konwencje GDScript w tym projekcie

- **Tablice `Packed*Array` są w Godot 4.7 współdzielone przez referencję** (sprawdzone): `var y := x`,
  argument funkcji i element `Array` wskazują na te same dane — zapis przez nie zmienia oryginał.
  Kopia tylko jawnie: `x.duplicate()`.
- Statyczne typowanie wszędzie: `var hp: int = 10`, `func f(a: int) -> void:`.
- Taby do wcięć. `snake_case` dla plików, funkcji, zmiennych; `PascalCase` dla `class_name` i węzłów; `UPPER_CASE` stałe.
- Prywatne: prefiks `_`. Sygnały w czasie przeszłym: `turn_ended`, `unit_moved`.
- `@onready var x: Label = %X` zamiast `get_node` w `_process`.
- Logika gry (reguły, obliczenia) w czystych klasach `RefCounted` w `scripts/core/` — testowalne bez scen.
- Komunikacja między systemami przez `EventBus` (autoload) albo sygnały, nie przez sięganie po ścieżkach drzewa.
- Dane balansu (jednostki, budynki, koszty) w `data/*.json` lub zasobach `.tres` (`class_name ... extends Resource`), nie w kodzie.

Autoloady (`project.godot` → `[autoload]`, w tej kolejności): `EventBus`, `Settings`, `GameState`.
Ścieżki scen trzymaj w `Scenes` (`scripts/core/scenes.gd`): `get_tree().change_scene_to_file(Scenes.MAIN_MENU)`.

## Lokalizacja (PL + EN)

- Źródło: `localization/translations.csv` — kolumny `keys,en,pl`. Godot importuje to do `translations.{en,pl}.translation`
  (zarejestrowane w `project.godot` → `[internationalization]`, fallback `en`).
- `Label.text`/`Button.text` równe kluczowi tłumaczą się automatycznie; w kodzie `tr("KEY")`, z formatem `tr("HUD_TURN") % n`.
- Zmiana języka: `Settings.set_locale("pl")` → zapis do `user://settings.cfg` + sygnał `EventBus.locale_changed`.
  Teksty ustawiane z kodu odśwież po tym sygnale (auto-tłumaczone węzły odświeżą się same).
- Pierwsze uruchomienie (brak zapisanego języka) → `language_select.tscn`; podświetlony język urządzenia (`OS.get_locale_language()`).
- Liczba mnoga po polsku (1 jednostka / 2 jednostki / 5 jednostek) — gdy będzie potrzebna, przejdź na pliki `.po` (`tr_n`), CSV tego nie obsługuje.

## Mobile / Android — rzeczy, o których łatwo zapomnieć

- Bazowa rozdzielczość 1280×720, `stretch/mode=canvas_items`, `aspect=expand`, orientacja **landscape**.
  UI kotwicz do krawędzi (`anchors_preset`) — telefony mają różne proporcje (19.5:9 itd.) i wcięcia (notch):
  `DisplayServer.get_display_safe_area()`.
- Dotyk: `InputEventScreenTouch`, `InputEventScreenDrag`, pinch = `InputEventMagnifyGesture`, pan = `InputEventPanGesture`.
  `emulate_touch_from_mouse=true` pozwala testować myszką na PC. Projektuj input tak, żeby działał i dotykiem, i myszą (wersja PC).
- Cele dotykowe ≥ ~48 dp (u nas przyciski ≥ 64–72 px w 720p).
- Pixel art: `default_texture_filter=0` (Nearest) i `snap_2d_transforms_to_pixel=true` już ustawione.
- Wydajność: unikaj pracy w `_process` gdy niepotrzebna (gra turowa → logika na zdarzeniach), używaj `TileMapLayer`
  dla terenu, atlasów zamiast osobnych tekstur, `VisibleOnScreenNotifier2D` dla dużych map.
- Cykl życia: zapis stanu na `NOTIFICATION_APPLICATION_PAUSED` / `NOTIFICATION_WM_GO_BACK_REQUEST` (przycisk wstecz).
- Zapis gry: `user://` (np. `user://save.json`), nigdy `res://` (read-only na Androidzie).

## Przydatne węzły dla strategii 2D

`TileMapLayer` (teren, siatka), `AStarGrid2D` (ścieżki po siatce), `Camera2D` (zoom/pan),
`CanvasLayer` (HUD nad światem), `Node2D` z `y_sort_enabled` (sortowanie jednostek), `Timer`, `Tween`.
