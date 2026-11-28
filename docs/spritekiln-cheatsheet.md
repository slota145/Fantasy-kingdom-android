# SpriteKiln — ściągawka dla agentów

> Źródło: dokumentacja projektu [LucasJRamos/spritekiln](https://github.com/LucasJRamos/spritekiln)
> (README, `docs/agent/spec.md`, `docs/agent/workflow.md`, `docs/format.md`, `docs/engines/godot.md`),
> przeczytana 2026-11-28, wersja **0.4.0** (alpha, MIT), zainstalowana i sprawdzona w tym repo.
> Rzeczy oznaczone ⚠️ nie zostały zweryfikowane — sprawdź `spritekiln <cmd> -h`.
> Pełna dokumentacja agentowa (wygenerowana przez `init`) leży w `.spritekiln/agent/*.md` — to jest źródło prawdy,
> ta ściągawka to skrót. Skille Claude Code: `spritekiln`, `spritekiln-animation`, `spritekiln-splash-to-model`;
> subagenci: `character-modeler`, `animator`, `pixel-art-director` (`.claude/`).

## Czym to jest

SpriteKiln generuje **animowane sprite'y pixel-art** (8 kierunków top-down albo widok z boku)
z **proceduralnych modeli 3D opisanych w YAML**. Bez GPU, bez Blendera, bez AI-generatora obrazów —
to deterministyczny renderer. Jest zaprojektowany tak, żeby sterował nim agent kodujący (CLI + serwer MCP).

Robi: **postacie i propy** (jednostki, bohaterowie, budynki-jako-propy, przedmioty).
Nie robi: tilesetów, map, UI, ikon. Do tego patrz sekcja „Inne źródła grafik” na końcu.

## Instalacja

W tym kontenerze zainstalowane przez `uv tool install "spritekiln[mcp,fast]"` (renderer numba; `style preview` ≈ 14 s
z kompilacją). Kontener cloud jest ulotny — w nowej sesji sprawdź `spritekiln --version` i w razie potrzeby zainstaluj ponownie.

Wymaga Pythona ≥ 3.10. Zależności: numpy, Pillow, PyYAML.

```bash
pipx install "spritekiln[mcp]"            # CLI + serwer MCP (zalecane)
pipx install --force "spritekiln[mcp,fast]"  # + numba, ~6x szybszy render (pierwszy run kompiluje ~10 s)
# albo: uv tool install "spritekiln[mcp]"
# albo venv: python3 -m venv .venv && . .venv/bin/activate && pip install "spritekiln[mcp]"
spritekiln --version
```

Aktualizacja: `spritekiln update` (w folderze gry), potem `spritekiln update --files`.
Uwaga: nowa wersja może renderować inaczej (0.3 zmieniła cieniowanie) — po aktualizacji przerenderuj i porównaj.

## Setup w tym repo — ZROBIONY

`spritekiln init --engine godot --ai claude` został już uruchomiony (2026-11-28). Nie uruchamiaj go ponownie;
po aktualizacji SpriteKiln użyj `spritekiln update --files`.

`spritekiln.toml` (domyślne dla `spritekiln new`): specs `art/specs`, eksport `assets/spritekiln`,
`view = "topdown"`, `size = 64`, `palette = "fairytale"`, `camera = { pitch = 38, scale = 0.04 }`.

`init` utworzył:

`spritekiln.toml`, konfigurację MCP (`.mcp.json`), pliki AI (`.claude/skills`, `.claude/agents`,
`AGENTS.md`, `.spritekiln/agent/`) i **dopisał blok** `<!-- spritekiln:begin … end -->` na końcu `CLAUDE.md`
(nasze zasady nad nim zostały nienaruszone; blok jest regenerowany przez `update`, nie edytuj go).

## Styl gry (ustal RAZ, trzymaj się go)

Jeden widok i jedna kamera na całą grę (`camera.scale` i `pitch` wspólne dla wszystkich assetów).
Dla tej gry: **topdown, 8 kierunków** (patrz `CLAUDE.md` → „Kierunek graficzny”).

**Stan: styl ZAPISANY (2026-11-28)** — `spritekiln style` go pokaże; nie przeprowadzaj wywiadu ponownie.
topdown, 8 kierunków bez odbicia, postać 44 px / klatka 64 px, paleta `fairytale`, stylizowane proporcje,
minimalne twarze, płynna animacja, selective / soft / depth / highlights / bez ditheringu / classic.
Asset wzorcowy: `art/specs/characters/knight/knight.yaml`. Eksploracja stylu: `docs/style-exploration/`.

Pułapki odkryte przy rycerzu:
- Kity mają własne nazwy ramp z palety `gothic` (np. `plume` i `cape` → `blood`). Przy palecie `fairytale`
  zdefiniuj w specu `plume: {ramp: plume, ...}`, `cape: {ramp: cape, ...}`, `gold: {ramp: gold, finish: metal}`,
  inaczej `validate` zgłosi brak rampy.
- Hełm z pióropuszem + uniesiony miecz w ataku wychodzą poza klatkę → `camera: {center: [0, 1.06, 0]}`.
- Zmiana proporcji: `bones.head.scale`, `bones.pelvis.scale`, `bones.torso_rot.pos` (wysokość bioder),
  `ik.arm_L/leg_L.lengths` (patrz `art/specs/characters/knight_chibi/`).
- Każdy spec we własnym folderze — `out/` jest per folder i podglądy innych speców by się nadpisały.

```bash
spritekiln style                       # pokaż zapisany styl
spritekiln style set --view topdown --height 44 --size 64 --directions 8 --palette fairytale   # (już zapisane — tylko przykład składni)
spritekiln style preview [spec.yaml] [--field light] -o podglad.png
```

Wszystkie pola `style set` (sprawdzone `-h`): `--view topdown|side`, `--height` (px postaci ludzkiej → camera.scale),
`--size`, `--scale`, `--directions 8|4|2`, `--mirror yes|no`, `--palette`, `--colors "<nastrój>"`,
`--outline selective|dark|colored|none`, `--outline-color`, `--shading soft|flat|toon`, `--lines depth|depth+normal|none`,
`--highlights yes|no`, `--dither none|bayer2|bayer4`, `--light classic|top|dramatic|soft|flat`,
`--proportions stylized|chibi|realistic`, `--face minimal|simple|detailed`, `--animation fluid|snappy`,
`--snap yes|no`, `--references REF...`, `--notes`.

## Pętla pracy (najważniejsze!)

Render pełny trwa minuty (3 animacje × 8 kierunków ≈ 190 klatek). **Iteruj na `pose`** (~1 s / kierunek),
renderuj dopiero na końcu.

```bash
spritekiln new knight --template humanoid [--ref splash.png]   # nowy spec z szablonu
spritekiln validate art/specs/characters/knight/knight.yaml   # ZAWSZE po każdej edycji (literówki w kluczach są inaczej cicho ignorowane)
spritekiln pose <spec> --dirs all                             # podgląd pozy we wszystkich kierunkach
spritekiln pose <spec> --anim walk --frame 3 --dirs s,se,e
spritekiln pose <spec> --focus head --dirs all                # zbliżenie (do 12x) na kość/część
spritekiln pose <spec> --dirs all --changes                   # tylko kierunki zmienione edycją, przed/po
spritekiln arcs <spec> --anim attack --dirs s,e               # trajektorie dłoni/stóp, prędkość chodu
spritekiln render <spec> --draft                              # szybki, tylko GIF-y do preview-draft/, nie eksportuje
spritekiln review <spec> [--bg floor.png] [--against other.yaml] [--ref splash.png]
spritekiln render <spec> --export                             # pełny render + eksport do Godota
spritekiln export <spec>                                      # sam eksport ostatniego renderu
```

Flagi `render` (sprawdzone): `--anims`, `--dirs`, `-o/--out`, `--jobs`, `--force` (ignoruj cache), `--size`,
`--godot [PROJECT]`, `--export`, `--draft`, `--bg IMAGE`, `--tint`, `--backend`.

Inne: `--jobs 1` na słabej maszynie, `--backend numpy|numba|auto`, `spritekiln kits` (lista gotowych
akcesoriów), `spritekiln palette ramp "#5d4f6c" --steps 6`, `spritekiln palette extract <img>`,
`spritekiln ref prep <splash.png>`, `spritekiln ref compare <spec> <splash.png> --dir se`,
`spritekiln spec outline <spec>`, `spritekiln spec show <spec> parts.helm animations.walk`,
`spritekiln cache info|prune|clear` (cache w `.kilncache/`, zignorowany w git).

Pliki obrazów (`pose`, `review`) **obejrzyj** narzędziem Read — liczby z QA są tylko przybliżeniem.

## Serwer MCP

Start: `spritekiln mcp` (konfigurację `.mcp.json` pisze `init --ai claude`).
Narzędzia: `guide`, `style`, `style_preview`, `new`, `validate`, `pose` (z `changes`), `arcs`, `render`,
`review`, `ref_compare`, `export`, `schema`, `kits` (⚠️ docs podają dwie lekko różne listy).
Narzędzia obrazkowe zwracają PNG + liczby.

## Format specu YAML (skrót)

Plik: `art/specs/characters/<name>/<name>.yaml` (propy: `art/specs/props/...`).
Schemat dla edytora (pierwsza linia komentarza):
`# yaml-language-server: $schema=https://raw.githubusercontent.com/LucasJRamos/spritekiln/main/spritekiln/data/spec.schema.json`

```yaml
spritekiln: 1            # MUSI być pierwszym kluczem
name: knight
kind: character          # character | prop
view: topdown            # topdown (pitch 38°, 8 kier., cień) | side (pitch 0, [e, w], bez cienia)
size: 48                 # px klatki: 32 | 48 | 64 | 96 | 128
directions: 8            # 1 | 4 | 8 | [s, e, n, w]
mirror: true             # renderuj tylko s,se,e,ne,n; silnik odbija resztę. TYLKO dla symetrycznych postaci
extends: humanoid        # szablon: humanoid | side_humanoid
palette: ...             # nazwa wbudowanej, ścieżka albo lista
camera: {pitch: 38, scale: 0.050, center: [0, 1.0, 0]}   # scale = jednostki świata na piksel
shadow: {rx: 13.5, ry: 4.5, alpha: 120}
brief: {summary: ..., must_keep: [...], simplify: [...]}  # opis artystyczny + cechy do pilnowania
materials: {...}
bones: {...}
parts: {...}
animations: {...}
use: [{kit: helmet, at: head, with: {visor: true}}]
remove: [use.sword, parts.coat]
```

Kluczowe zasady:
- **Układ współrzędnych:** +Y w górę, +Z = przód postaci, +X = lewa strona postaci. Ziemia y=0. Człowiek 1.6–1.9 wysokości.
- **Kierunki (yaw°):** s 0, se 45, e 90, ne 135, n 180, nw −135, w −90, sw −45.
- **Symetria:** pisz tylko `_L` (kości, IK, części, kanały, sockety) — bliźniak `_R` generuje się sam.
- **Wyrażenia:** każda liczba/wektor może być stringiem, np. `"0.045*sin(p)"`. Zmienne: kanały, `p` (0..2π),
  `t`, `f`, `n`, `yaw`, `dir`, `sx`. Funkcje: sin cos clamp lerp smoothstep pulse noise; stałe pi, tau.
- **Kości:** `{parent, pos, rot, scale, inherit_rot, inherit_scale, at}`; `rot` = Euler w radianach (Ry·Rz·Rx).
- **IK (2 kości):** `ik: {arm_L: {start, space, target, lengths, pole, ...}}`.
- **Części:** `{material, space, blend, line, when, priority, min_cover, floating, prims, cut, paint}`.
  Prymitywy: sphere, ellipsoid, cone, chain, box, cylinder, torus, tri, membrane, arc, extrude, revolve, tube
  (`plane` tylko do cięcia). Modyfikatory: shell, elongate, twist, bend. Łączenia: `blend: 0.05` lub `{mode: chamfer|round|stairs, k, n}`.
- **Materiały:** `{ramp, emissive, finish: matte|soft|metal|glossy, outline, highlight, rim, dither, ...}`.
- **Animacje:** cykliczne (`frames`, `ms`, `events: {0: step_l}`, `channels`) albo kluczowane
  (`loop: false`, `keys: [{ms, event, set, tween, ease, carry}]`).
- **Sockety:** `sockets: {weapon_L: {bone, offset, when}}` — punkty zaczepienia (broń, efekty, pociski).
- **Timing:** `timing: {attack: {hit: 150ms}}` — sprawdzane przez `validate`/QA (60 fps, tolerancja 1 klatka).
- **Styl per asset:** `render: {outline: none, crease_angle: 50, min_run: 2}`;
  outline: selective|dark|colored|none, shading: soft|flat|toon, dither: none|bayer2|bayer4.
- Elementy cieńsze niż ~1/3 px znikają → `priority`, `min_cover`.

Pełne przykłady: `specs/characters/gargula/gargula.yaml` i `examples/godot` w repo SpriteKiln.
Przy pierwszym specu poproś MCP `guide`/`schema` albo przeczytaj `.spritekiln/agent/` (tworzy `init`).

## Wyjście renderu

Obok specu: `out/<name>/` (zignorowane w git — generowane):
`<name>.png` (atlas), `<name>_normal.png`, `<name>_emissive.png`, `<name>.json` (arkusz w formacie Aseprite „hash”
+ blok `spritekiln`: pivot, kierunki, sockety, eventy), `qa.json`, `preview/*.gif`.
Atlas: każda komórka `size×size`, bez przycinania, wiersz = (animacja, kierunek), kolumna = klatka.
Klatki nazwane `<anim>_<dir>_<i>`, tagi `<anim>_<dir>`.

## Eksport do Godota (to commitujemy)

`spritekiln render <spec> --export` → `assets/spritekiln/<name>/`:

| Plik | Co to |
|---|---|
| `<name>.png`, `<name>.json` | atlas + metadane |
| `<name>.tres` | `SpriteFrames`, jedna animacja na `<anim>_<dir>`, dokładne czasy klatek |
| `<name>_lit.tres` + `<name>_canvas.tres` | wersja z normal mapą (`CanvasTexture`) do `PointLight2D` (`--lit`) |
| `<name>_emissive.tres` | klatki emisyjne (blend additive) |
| `<name>.tscn` | gotowa scena z węzłem `KilnSprite2D` — **nadpisywana przy re-eksporcie** |

- Addon kopiuje się do `addons/spritekiln/` przy pierwszym eksporcie. Włącz: Project → Project Settings → Plugins
  (węzeł działa też bez włączonego pluginu). Commitujemy addon.
- **Nigdy nie edytuj `<name>.tscn`** — zrób scenę dziedziczącą (np. `scenes/units/knight_unit.tscn`) i tam dodawaj węzły/skrypty.
- Origin = punkt na ziemi pod stopami → włącz `y_sort_enabled` na rodzicu.

API `KilnSprite2D`:
```gdscript
sprite.play_anim(&"walk")          # gra "walk_<aktualny kierunek>"
sprite.face(velocity)              # ustaw kierunek z wektora
sprite.set_facing(&"ne")
sprite.facing_vector(); sprite.direction_names(); sprite.anim_names(); sprite.is_loop()
sprite.speed_scale = 1.5
var p: Vector2 = sprite.get_socket(&"weapon_R")   # Vector2.INF gdy ukryty
sprite.anim_event.connect(func(anim, event): ...) # eventy z YAML (np. "hit", "step_l")
sprite.anim_finished.connect(func(anim): ...)
```
Zwykły `AnimatedSprite2D` też odtworzy `<name>.tres` (klipy `<anim>_<dir>`).

## Licencje assetów

Kod SpriteKiln: MIT. Przykładowe assety (gargoyle, hunter, knight, kity, palety, szablony): CC0.
**Assety „showcase” (Templar, Huntress, RIN-7, Ranger, Thor) — all rights reserved, NIE używać w grze.**

## Inne źródła grafik (tilesy, mapy, UI)

SpriteKiln nie robi kafelków terenu, map ani UI. W tej sesji dostępny jest też serwer MCP **PixelLab**
(`create_topdown_tileset`, `create_isometric_tile`, `create_map`, `create_ui_asset`, …) —
płatne kredyty, więc pytaj użytkownika przed generowaniem. Trzymaj paletę spójną ze SpriteKiln
(`spritekiln palette extract` / `palette ramp`).
