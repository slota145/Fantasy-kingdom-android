# Prototyp bitwy — architektura i wyniki

Stan: 2026-11-28. Cel: sprawdzić, ile jednostek udźwignie bitwa w czasie rzeczywistym na telefonie, i od razu
zoptymalizować wszystko, co się da.

## Jak uruchomić

- Gra → menu główne → **Bitwa testowa** (czary: kula ognia, leczenie, błyskawica; tempo 1×/2×/4×;
  przycisk „Jednostki” zmienia wielkość bitwy 100–2000) albo **Test wydajności** (benchmark).
- Benchmark z linii poleceń (także na wyeksportowanej grze): `<gra> -- --benchmark --quit-after-bench`.
  Wyniki: na ekranie, w logu (`BENCH {...}`) i w `user://benchmark.txt`.
- Sam koszt symulacji (headless, bez grafiki): `godot --headless --path . -s "$PWD/tools/bench_sim.gd" [-- 400 800 1600]`.

Sterowanie: przeciągnij jednym palcem = przesuń kamerę, dwoma palcami = zoom (kółko myszy na PC);
wybierz czar przyciskiem, potem stuknij w pole bitwy.

## Architektura

```
scripts/core/battle/battle_sim.gd          symulacja: tablice upakowane, siatka przestrzenna, stały krok 20 Hz, deterministyczna z seeda
scripts/core/battle/battle_sheet.gd        czyta eksport SpriteKiln (klatki ataku, czasy eventów hit/release)
scripts/core/battle/battle_render_data.gd  stan symulacji → bufory MultiMesh (sortowanie po y, klatki animacji)
scripts/battle/battle_view.gd              2 MultiMesh: wszystkie jednostki (wspólny atlas) + strzały; efekty czarów
scenes/battle/battle.gd                    kontroler: wątek roboczy, kamera, dotyk, HUD, benchmark
assets/shaders/battle_unit.gdshader        interpolacja między tickami, podskok, odbicie lewo/prawo, kolor drużyny, błysk trafienia
data/units.json                            statystyki jednostek (hp, obrażenia, pancerz, zasięg, prędkość...)
```

Decyzje projektowe:
- **Jednostki to dane, nie węzły.** Żadnego węzła na jednostkę: 5000 jednostek = 2 wywołania rysowania.
- **Grafika bitewna (decyzja właściciela):** 1 kierunek (`se`) odbijany lustrzanie, zamiast chodu podskok w shaderze,
  animacja tylko ataku. Spec: `art/specs/characters/<unit>_battle/` (`directions: [se]`, `remove: [animations.walk]`).
- **Wątek roboczy:** krok symulacji + budowa buforów liczą się na `WorkerThreadPool` równolegle z renderowaniem;
  główny wątek tylko wgrywa gotowy bufor (`RenderingServer.multimesh_set_buffer`). Gdy wątek nie nadąża,
  gra zwalnia (slow-mo) zamiast gubić kroki.
- **Interpolacja w shaderze:** CPU dotyka buforów 20×/s, a ruch jest płynny przy każdym FPS
  (pozycja poprzednia jest w `INSTANCE_CUSTOM`, uniform `interp`).
- **Sortowanie po y** sortowaniem kubełkowym O(n) — jeden MultiMesh dla wszystkich typów jednostek
  (atlasy łączone przy starcie bitwy), więc nakładanie się jest poprawne między typami.
- **Kolor drużyny w shaderze** (niebieski → karmazynowy) — jeden sprite na typ jednostki dla obu stron.
- **Determinizm:** ten sam seed + te same czary = ta sama bitwa (test `test_deterministic_for_same_seed`).
  Ta sama symulacja posłuży do automatycznego rozstrzygania bitew bez oglądania.

## Rozstawienie, oddziały i rozkazy (build 10)

- **Pole** zależne od liczby jednostek (`w = clamp(√n·90 + 1500, 2300, 6000)`, `h = 0.48·w`), strefy rozstawienia
  po bokach (30% szerokości). Benchmark pomija rozstawienie (armie blisko środka).
- **Oddziały** (`BattleSim.add_squad`, `split_squad`, `merge_squads`, `reform`): na start jeden oddział na typ,
  domyślny szyk `spawn_layout` — piechota w kolumnie na środku, strzelcy i uzdrowiciele 190 px za nią, szybka jazda
  i latający na skrzydłach. Gracz przeciąga oddziały w swojej strefie, „Podziel” / „Scal”, potem „Do boju!”.
- **Rozkazy** (kolejkowane do wątku jak czary): „Naprzód” (szuka wroga), „Stój” (trzyma pozycję, walczy tylko z
  wrogiem bliżej niż 170 px; strzelcy strzelają w zasięgu), „Idź tutaj” (stań w szyku w wskazanym miejscu).
- **Szyk zamiast kupy**: jednostka wręcz z nieruchomym sojusznikiem tuż przed sobą czeka (zamiast się przepychać),
  po 1,2 s przesuwa się w bok, szukając luki na końcu linii. Koszt: ~+20% czasu symulacji przy 3200 jednostkach.
- **Pociski**: strzały i topory 24×12 px lecące łukiem z cieniem na ziemi, pył przy pudle, iskra przy trafieniu,
  promień leczenia (złoty kapłana, zielony szamana); efektów najwyżej 160 naraz.

## AI bitewna (build 13)

`scripts/core/battle/battle_ai.gd` — dowódca jednej drużyny: co 10 ticków (0,5 s) wydaje rozkazy oddziałom,
co 1–2 s rzuca czary. Działa w wątku roboczym przed `sim.step()` (deterministyczna jak symulacja).
Poziom = trudność kampanii (bitwa testowa: normalny); benchmark zostaje przy prostej szarży (porównywalne wyniki).
Przycisk **Auto** w bitwie oddaje oddziały gracza temu samemu dowódcy (poziom trudny); każdy rozkaz ręczny go wyłącza.

| Poziom | Zachowanie |
|---|---|
| łatwy | wszyscy naprzód, kula ognia co 6 s w losowego wroga (dawne zachowanie) |
| normalny | piechota maszeruje jedną linią (rozkaz `MOVE`) i szarżuje z 330 px; słabsza armia lub obrońca czeka do 20 s; strzelcy podchodzą na zasięg i cofają się przed piechotą; jazda i latający szarżują z linią, po zderzeniu uderzają na strzelców/uzdrowicieli w zasięgu 450 px (latający 800 px); kula ognia / błyskawica tam, gdzie trafi ≥ 4 wrogów |
| trudny | jak normalny + czary dwa razy częściej + leczenie z nadwyżki many |

Nowy rozkaz w symulacji: `ORDER_MOVE` — marsz na pozycję bez zatrzymywania się do walki (piechota oddaje tylko
wrogowi, który stoi tuż przy niej), po dojściu jak „Stój”.

**Naprawiony błąd „Stój”:** jednostka trzymająca pozycję, odciągnięta dalej niż 255 px od posterunku, wracała na
niego, ignorując wroga, który ją bił — teraz zawsze oddaje wrogowi w swoim zasięgu (dotyczyło też gracza).

Pomiary: `tools/battle_ai_duel.gd -- A B bitwy armia` (ta sama armia po obu stronach albo Światło vs orkowie,
strony zamieniane co bitwę, 40 bitew; `AI_OFF=flank,kite` wyłącza taktyki do porównań):

| Pojedynek | Wynik A |
|---|---:|
| normalny vs łatwy (Światło vs orkowie) | 29/40 |
| normalny vs łatwy (orkowie vs orkowie) | 27/40 |
| trudny vs łatwy | 27/40 |
| trudny vs normalny | 19/40 |

Wnioski z pomiarów: w tej symulacji **skupiona szarża jest bardzo silna** (prawo kwadratów Lanchestera) — każda
taktyka, która dzieli armię albo opóźnia część wojska, przegrywa: odwód trzymany z tyłu (−), jazda wysłana w objazd
przed starciem (2/40!). Wycięte. Największy zysk: celowane czary i jazda na strzelców po zderzeniu.

## Teren pola bitwy (build 14)

`scripts/core/battle/battle_terrain.gd` — siatka 16 px z typami: otwarte, **las**, **wzgórze**, **woda**, **bród**,
**skała**, plus dekoracje (dąb, sosna, skała, krzak). Generowane z seeda i terenu prowincji — blok `battle` w
`data/terrain.json` (udział lasu, gaje, wzgórza, skały, szansa rzeki, bajora, rodzaj drzew, krzaki). Bitwa testowa
losuje teren; benchmark zostaje na otwartym polu.

| Teren | Działanie (tylko jednostki naziemne; latające ignorują teren) |
|---|---|
| las | wolniej (×0,65, jazda ×0,45), 35% pocisków grzęźnie w gałęziach |
| wzgórze | +20% obrażeń w dół, łucznicy +20% zasięgu, wolniej ×0,85 |
| bród / bajoro | wolno (×0,5) |
| woda, skała | nie do przejścia — rzeka tylko brodami (`BattleTerrain.route`), skały omijane (`_avoid_obstacles`) |

Rysowanie: drzewa i skały są w tym samym MultiMeshu co jednostki (sortowanie po y — jednostki chowają się za
drzewami), podłoże maluje `assets/shaders/battle_ground.gdshader` z maski (R las, G wzgórze, B woda, A bród;
wygładzona i poszarpana szumem). Grafiki: `art/specs/props/battle/` (SpriteKiln, `directions: [se]`, jedna klatka).

AI: czekająca armia zajmuje pobliskie wzgórze, łucznicy szukają wzgórza albo lasu; przez rzekę — brodami.
Pojedynki na terenie (normalny vs łatwy, 30 bitew): wzgórza 21, las 22, bagna 17.
Koszt: sprawdzenia terenu wpisane w pętle (bez wywołań funkcji) — narzut przy 3200 jednostkach w granicach szumu (≤ 10%).

## Oblężenia (build 15)

Gdy broniona prowincja ma **mury**, bitwa (oglądana) toczy się pod zamkiem: przed strefą obrońcy staje mur od góry
do dołu pola, z **bramą** pośrodku i basztami na końcach (zamiast premii +30% zdrowia, która zostaje tylko
w rozstrzyganiu automatycznym). Bitwa testowa: 30% szans na oblężenie (wróg za murami).

- **Mur** — teren `WALL` (nie do przejścia); routing jak rzeka, „brodem” jest brama (`BattleTerrain._wall`).
- **Brama** — „budowla” (`structure` w `data/units.json`): jednostka, która się nie rusza i nie walczy, nie liczy się
  do zwycięstwa ani do ocalałych; zdrowie 2000 × (0,6 + 0,4 × poziom miasta), pancerz 8. Piechota atakująca,
  której cel stoi za murem, bije w bramę; łucznicy strzelają do żołnierzy w zasięgu, bramę biorą tylko gdy nie ma
  nikogo innego; kapłani jej nie leczą. Gdy padnie — przejście się otwiera (chmura pyłu).
- **Blanki** (`RAMPART`, 80 px za murem) — jak wzgórze (+20% obrażeń, łucznicy +20% zasięgu) i osłona: połowa
  pocisków odbija się od kamienia.
- **Latający** przelatują nad murem.
- **AI obrońcy** czeka za murami, dopóki stoi brama; jej strzelcy zajmują blanki. AI atakującego wali w bramę.

Pojedynki (ta sama armia, normalny vs normalny, 30 bitew, atakujący A): bez murów 15/30, mury poz. 1 — 7/30,
poz. 3 — 6/30 (bitwa ~220 s; stąd brama 2000 zamiast 2500).

## Machiny oblężnicze i wyłomy (build 43)

- **Odcinki muru** — budowle `wall_section` (`data/units.json`, `wall_section: true`): `BattleTerrain.SECTIONS_PER_SIDE`
  (2) na każdą stronę bramy, na wybranych segmentach (`section_ys`, `_pick_sections`), zdrowie = brama × 1,5.
  Nie ma ich w siatce przestrzennej — zwykłe wojsko ich nie widzi ani nie bije; tylko jednostki z `siege` > 1.
  `BattleSim.add_walls(team, wall_x, gate_hp)` stawia bramę i odcinki (bitwa i `tools/battle_ai_duel.gd`).
- **Wyłom** — padnięty odcinek: `BattleTerrain.open_breach(y)` dopisuje „bród” szerokości bramy, komórki muru →
  OPEN, segmenty → prop `wall_breach` (`props_version` → `BattleRenderData` odświeża propy), `sim.breaches += 1`.
  Routing omija zamkniętą bramę, gdy jest wyłom; dopóki brak przejścia, piechota nadal wali w bramę
  (`gate_closed` = brama stoi i brak wyłomów). AI obrońcy przestaje czekać za murem po pierwszym wyłomie.
- **Machiny** (`race: "any"` — każda rasa, rekrutacja w prowincji z Warsztatem oblężniczym): Katapulta (zasięg 420,
  `siege` ×4, celuje najpierw w odcinki muru, bramę na końcu) i Taran (`siege` ×6, najbliższa budowla — zwykle brama).
  Mnożnik `siege` w `_out()` tylko przeciw budowlom. Sprite'y wspólne (`catapult_battle`, `ram_battle`), niebieski
  proporczyk przemalowywany na kolor wroga.
- Auto-rozstrzyganie: machiny zmniejszają bonus murów (`Campaign.siege_share`, `campaign.json` → `siege_full` 20 machin = 0).

Pojedynki (Światło vs Światło, oblężenie poz. 2, 12 bitew, A atakuje): bez machin 1/12, +6 katapult +4 tarany
(~440 złota, ⅓ armii) 6/12, +10 +10 — 5/12 (więcej nie pomaga). Zrzut: `tools/shot_battle.gd -- /tmp/b 300 --machines`.

## Pociski niewidoczne — naprawione (build 17)

Bufory MultiMesh są wgrywane „na surowo” (`multimesh_set_buffer`), więc granice, z którymi Godot odcina obiekty
poza ekranem, zostawały te z pierwszego wgrania — strzały wystrzelone później w innym miejscu były odcinane.
Teraz wszystkie MultiMeshe bitwy mają `custom_aabb` = całe pole. Kontur drużyny: shader jednostek rysuje 1 px obrys
(niebieski / czerwony) wokół żołnierzy; propy i brama bez obrysu (`COLOR.g < 0`).

## Optymalizacje zrobione

| Zmiana | Efekt |
|---|---|
| Szukanie wroga tylko co 8 ticków (rozłożone po jednostkach), nieudane szukanie czeka na swoją kolejkę | symulacja **5× szybsza** (1600 jedn.: 57 → 12 ms/tick) |
| Siatka przestrzenna (listy w tablicach), szukanie pierścieniami komórek | brak porównań każdy-z-każdym |
| Pętle na lokalnych kopiach tablic (copy-on-write) | mniej narzutu GDScript |
| Separacja z limitem 10 sąsiadów na jednostkę | stały koszt w ścisku |
| MultiMesh + jeden bufor na tick, interpolacja i podskok w shaderze | render = 2 draw calle, CPU nie liczy pozycji co klatkę |
| Symulacja na osobnym wątku | render i symulacja równolegle |
| Build 70: siatka osobno dla każdej drużyny + ramka (bbox) drużyny — szukanie wroga chodzi tylko po wrogach i kończy się od razu, gdy wróg jest dalej niż zasięg; `_blocked` / leczący chodzą tylko po swoich | szukanie wroga 8–9 → 0.7–2 ms/tick; w ścisku (tłum własnych przy brodzie) nie przegląda sojuszników |
| Build 70: leczący, nekromanci i sukkuby po nieudanym szukaniu czekają na swoją kolejkę (cel −2), zamiast szukać co tick | koniec ~600 komórek na leczącego na tick, gdy nikt nie jest ranny |
| Build 70: dane renderu — drzewa/propy liczone do sortowania raz na bitwę, nieprzesunięte propy nie są przepisywane, stała część macierzy pisana raz, tablice symulacji jako zmienne lokalne | dane renderu 5.4 → 2.3 ms/tick (las, ~1400 drzew) |

Pomiar build 70 (`tools/bench_battle.gd -- 1 undead_late:elves_ents forest 1200`: ~2200 jednostek, las + rzeka, AI,
armia jak z późnej kampanii): symulacja + dane renderu **28.2 → 16.9 ms/tick** (−40%), najgorszy tick 98 → 38 ms;
`tools/bench_sim.gd` (rycerze, równina): 2000 jedn. 17.9 → 13.5 ms, 3200 jedn. 31.6 → 20.9 ms.
Teraz największe kawałki: separacja (~5.5 ms) i reszta pętli jednostek (~6 ms) — dalej już tylko GDExtension (C++).

## Wyniki (kontener cloud: 4 vCPU, renderowanie programowe lavapipe — NIE telefon)

Wyeksportowana gra, benchmark w trakcie walki:

| jednostki | FPS | symulacja ms/tick (śr. / maks.) |
|---:|---:|---:|
| 200 | 108 | 1.4 / 3.9 |
| 800 | 71 | 7.8 / 14.8 |
| 1600 | 66 | 15.1 / 23.2 |
| 2400 | 55 | 23.2 / 39.5 |
| 3200 | 47 | 27.6 / 50.2 |
| 5000 | 34 | 43.6 / 68.4 |

Budżet wątku symulacji to 50 ms/tick (20 Hz). Koszt rośnie liniowo: ~9 ms na 1000 jednostek na tym CPU.
Telefon ze średniej półki ma rdzeń ok. 2–3× wolniejszy → **szacunkowo 1500–2500 jednostek** zanim symulacja
przestanie nadążać. Renderowanie na GPU telefonu — do zmierzenia (APK z benchmarkiem).

## Wyniki na telefonie (Samsung Galaxy S25 Ultra, SM-S938B, Snapdragon 8 Elite, Adreno 830, 120 Hz)

Pełny benchmark po poprawce (główny wątek nie czeka na symulację), 2026-11-28:

| jednostki | FPS | najgorsza klatka ms | symulacja ms (śr.) | symulacja ms (maks.) | tempo |
|---:|---:|---:|---:|---:|---:|
| 200 | 120 | 8.3 | 7.6 | 12.4 | 100% |
| 400 | 120 | 8.3 | 12.3 | 18.4 | 99% |
| 800 | 120 | 8.3 | 19.9 | 29.5 | 100% |
| 1200 | 120 | 16.7 | 21.4 | 32.0 | 100% |
| 1600 | 121 | 9.1 | 26.4 | 36.9 | 100% |
| 2000 | 120 | 10.0 | 29.7 | 41.5 | 99% |
| 2400 | 121 | 9.3 | 30.5 | 49.5 | 100% |
| 3200 | 120 | 8.3 | 31.5 | 48.2 | 100% |
| 4000 | 120 | 8.3 | 39.0 | 42.3 | 100% |
| 5000 | 120 | 8.3 | 58.6 | 62.2 | **75%** |

Werdykt benchmarku: **płynnie (50+ FPS, pełne tempo) do 4000 jednostek**. Przy 5000 obraz dalej 120 FPS,
ale symulacja nie mieści się w 50 ms i bitwa zwalnia do 75% tempa.

Pierwszy pomiar (przed poprawką, gdy główny wątek czekał na symulację): do 3200 jedn. 120 FPS,
przy ~4900 jedn. cały obraz spadał do 20 FPS.

Wnioski:
- **GPU nie jest ograniczeniem** — 120 FPS (limit ekranu) do 3200 jednostek.
- **Ograniczeniem jest CPU (symulacja).** Sufit na flagowcu: ~3200–4000 jednostek.
- Przy małych bitwach symulacja jest relatywnie wolna (8.8 ms przy 200 jedn. vs 1.4 ms na PC) — najpewniej Android
  trzyma lekko obciążony wątek na energooszczędnym rdzeniu z niskim taktowaniem; nie przeszkadza (budżet 50 ms).
- Telefony ze średniej półki mają CPU ok. 2–3× wolniejsze → szacunkowo **1000–1500 jednostek**.
- **Poprawione po teście:** gdy symulacja nie nadążała, główny wątek na nią czekał i cały obraz spadał do 20 FPS.
  Teraz główny wątek nigdy nie czeka — ekran, kamera i UI zostają płynne, a zwalnia tylko bitwa
  (benchmark mierzy to kolumną „tempo”: 100% = bitwa w czasie rzeczywistym).

## Następne kroki (jeśli sufit na telefonie będzie za niski)

1. **GDExtension (C++) dla `BattleSim`** — gorące pętle 10–50× szybsze i łatwe wielowątkowanie; największy zysk.
   Koszt: kompilacja natywna per architektura Androida (do ustawienia w CI).
2. Tick 15 Hz zamiast 20 Hz (interpolacja ukryje różnicę) — −25% kosztu.
3. Separacja co drugi tick, szukanie wroga co 12 ticków przy dużych armiach.
4. Mniejsze sprite'y bitewne (klatka 48) przy oddalonej kamerze, jeśli GPU będzie wąskim gardłem.
