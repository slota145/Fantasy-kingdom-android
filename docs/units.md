# Jednostki i rasy

Dane: `data/units.json` (statystyki, koszty, wymagania), `data/races.json` (składy ras, armie startowe).
Grafiki bitewne: `art/specs/characters/<unit>_battle/` → `assets/spritekiln/<unit>_battle/` (reguły w CLAUDE.md).

Zdolności: **runiczna osłona** (dodatkowy pancerz sojuszników na kilka sekund), **czarny proch** (dym z lufy),
**podpalanie** (jak trucizna, ogniem; także w zwarciu), **ciosy wokół** (zwarcie z `splash`),
**urok** (wróg walczy dla ciebie przez kilka sekund), **regeneracja w lesie**, **trucizna** (obrażenia w czasie, przez pancerz), **wskrzeszanie** (nekromanta: trupy → szkielety), **wybuch** (pocisk rani wrogów wokół celu), **leczenie** (leczy najbardziej rannego sojusznika w zasięgu), **szarża** (mnożnik pierwszego ciosu po rozpędzie),
**latanie** (przelatuje nad piechotą, rysowany na wierzchu, pętla machania skrzydłami), **regeneracja** (hp/s).
Każda rasa ma 7 jednostek.

## Królestwo Światła

| jednostka | hp | obrażenia | zasięg | prędkość | zdolności | koszt | wymaga |
|---|---:|---:|---:|---:|---|---|---|
| Chłopi z widłami | 45 | 6 | 6 | 42 | — | 3 gold, 1 food | — |
| Łucznicy | 60 | 9 | 260 | 40 | dystans | 7 gold, 2 wood | koszary |
| Rycerze | 105 | 14 | 6 | 42 | — | 8 gold, 2 food | koszary |
| Kawaleria | 170 | 18 | 10 | 78 | szarża ×2.5 | 22 gold, 4 food | stajnie |
| Kapłani | 55 | 0 | 170 | 38 | leczy 15 | 15 gold, 2 mana | świątynia |
| Jeźdźcy gryfów | 210 | 22 | 10 | 86 | szarża ×1.8, lata | 35 gold, 4 food, 2 mana | stajnie, poziom 2 |
| Anioły | 300 | 32 | 10 | 70 | lata | 60 gold, 10 mana | świątynia, poziom 3 |

Armia startowa: Chłopi z widłami 20, Łucznicy 10, Rycerze 10

## Orkowie

| jednostka | hp | obrażenia | zasięg | prędkość | zdolności | koszt | wymaga |
|---|---:|---:|---:|---:|---|---|---|
| Gobliny | 35 | 5 | 6 | 50 | — | 2 gold, 1 food | — |
| Orkowie wojownicy | 115 | 15 | 6 | 40 | — | 9 gold, 2 food | koszary |
| Miotacze toporów | 70 | 11 | 190 | 40 | dystans | 8 gold, 2 wood | koszary |
| Szamani | 60 | 0 | 160 | 38 | leczy 12 | 14 gold, 2 mana | świątynia |
| Wilczy jeźdźcy | 160 | 17 | 10 | 85 | szarża ×2.2 | 20 gold, 5 food | stajnie |
| Jeźdźcy wiwern | 230 | 24 | 10 | 84 | szarża ×1.8, lata | 34 gold, 5 food, 2 mana | stajnie, poziom 2 |
| Trolle | 420 | 38 | 10 | 32 | regeneracja 3/s | 55 gold, 8 food | koszary, poziom 3 |

Armia startowa: Gobliny 24, Orkowie wojownicy 12, Miotacze toporów 8

## Nieumarli (Nekropolia)

Nieumarli nic nie jedzą: rekrutacja i utrzymanie bez żywności. Nekromanci wskrzeszają świeżych poległych obu stron
(do 12 s po śmierci) jako szkielety, które zostają w armii po bitwie (w rozstrzyganiu automatycznym: do 3 na
nekromantę, najwyżej ¼ poległych). Pociski liszy wybuchają.

| jednostka | hp | obrażenia | zasięg | prędkość | zdolności | koszt | wymaga |
|---|---:|---:|---:|---:|---|---|---|
| Szkielety | 40 | 6 | 6 | 42 | — | 3 gold | — |
| Szkielety łucznicy | 50 | 8 | 250 | 40 | dystans | 7 gold, 2 wood | koszary |
| Zombie | 150 | 13 | 6 | 30 | regeneracja 1/s | 8 gold | koszary |
| Rycerze śmierci | 190 | 20 | 10 | 76 | szarża ×2.4 | 25 gold, 1 mana | stajnie |
| Nekromanci | 50 | 0 | 150 | 38 | wskrzesza poległych jako szkielety | 16 gold, 3 mana | świątynia |
| Lisze | 160 | 14 | 220 | 50 | lata, wybuch 30 px (30%), dystans | 38 gold, 6 mana | świątynia, poziom 2 |
| Kościane smoki | 380 | 36 | 12 | 72 | szarża ×1.6, lata | 65 gold, 12 mana | świątynia, poziom 3 |

Armia startowa: Szkielety 24, Szkielety łucznicy 10, Zombie 10

Lisz był za silny (20/20): wybuch 40 px / 60% → 30 px / 30%, obrażenia 18 → 14, co 2,5 s.

## Elfy leśne (Puszcza)

Atut rasy: las — driady i enty regenerują się między drzewami (bitwy w prowincjach leśnych im sprzyjają).
Leśny smok zieje trującą chmurą: obrażenia w czasie, które ignorują pancerz (zatruci są lekko zieloni).

| jednostka | hp | obrażenia | zasięg | prędkość | zdolności | koszt | wymaga |
|---|---:|---:|---:|---:|---|---|---|
| Driady | 56 | 7 | 6 | 46 | w lesie +3/s | 3 gold, 1 wood | — |
| Elfi łucznicy | 55 | 12 | 300 | 42 | dystans | 8 gold, 2 wood | koszary |
| Tancerze ostrzy | 115 | 15 | 6 | 46 | — | 9 gold, 2 food | koszary |
| Druidzi | 55 | 0 | 170 | 38 | leczy 14 | 15 gold, 2 mana | świątynia |
| Jeźdźcy na jeleniach | 180 | 18 | 10 | 84 | szarża ×2.3 | 21 gold, 4 food | stajnie |
| Enty | 480 | 34 | 10 | 28 | regeneracja 2/s, w lesie +4/s | 45 gold, 25 wood | koszary, poziom 2 |
| Leśne smoki | 330 | 22 | 110 | 74 | lata, chmura 45 px, trucizna 5/s × 4 s, dystans | 62 gold, 10 mana | świątynia, poziom 3 |

Armia startowa: Driady 20, Elfi łucznicy 12, Tancerze ostrzy 10

## Demony (Otchłań)

Atut rasy: ogień — miotacze, ogary i władcy otchłani podpalają (obrażenia w czasie przez pancerz, pomarańczowy
odcień); władca otchłani trafia też wszystkich wokół celu. Sukkuby oczarowują wrogiego żołnierza (do 200 hp)
na 6 s — walczy po stronie demonów (różowy odcień), potem wraca; po bitwie liczy się do swojej armii.

| jednostka | hp | obrażenia | zasięg | prędkość | zdolności | koszt | wymaga |
|---|---:|---:|---:|---:|---|---|---|
| Chochliki | 40 | 6 | 6 | 52 | — | 2 gold, 1 food | — |
| Miotacze ognia | 62 | 9 | 200 | 40 | podpala 3/s × 3 s, dystans | 8 gold, 1 wood, 1 mana | koszary |
| Rogaci wojownicy | 118 | 15 | 6 | 40 | — | 9 gold, 2 food | koszary |
| Sukkuby | 60 | 0 | 160 | 40 | urok 6 s (cele ≤ 200 hp) | 18 gold, 3 mana | świątynia |
| Ogary piekielne | 150 | 15 | 8 | 88 | szarża ×1.8, podpala 3/s × 2 s | 18 gold, 3 food | stajnie |
| Gargulce | 270 | 20 | 10 | 72 | lata | 34 gold, 8 stone, 1 mana | stajnie, poziom 2 |
| Władcy otchłani | 480 | 34 | 12 | 34 | podpala 4/s × 3 s, ciosy wokół 45 px | 62 gold, 10 mana | świątynia, poziom 3 |

Armia startowa: Chochliki 24, Miotacze ognia 10, Rogaci wojownicy 10

## Krasnoludy (Twierdza, build 22)

Atut rasy: pancerz i proch. Kowal run daje sojusznikom wokół rannego +5 pancerza na 6 s (złota poświata);
strzelcy z rusznicami i czołg parowy strzelają rzadko, ale mocno (dym z lufy); bomby żyrokoptera i pociski
czołgu wybuchają. Słabość: ogień demonów pali przez pancerz. Maszyny — oryginalny projekt (nie kopia z innych gier).

| jednostka | hp | obrażenia | pancerz | zasięg | prędkość | zdolności | koszt | wymaga |
|---|---:|---:|---:|---:|---:|---|---|---|
| Górnicy | 50 | 6 | 1 | 6 | 38 | — | 3 gold, 1 food | — |
| Strzelcy z rusznicami | 60 | 24 | 2 | 240 | 36 | czarny proch, dystans | 9 gold, 2 wood | koszary |
| Żelazne tarcze | 125 | 12 | 6 | 6 | 34 | — | 10 gold, 2 food, 1 stone | koszary |
| Kowale run | 70 | 0 | 3 | 150 | 36 | osłona +5 pancerza na 6 s | 16 gold, 2 mana | świątynia |
| Jeźdźcy na baranach | 175 | 17 | 5 | 10 | 74 | szarża ×2.4 | 22 gold, 4 food | stajnie |
| Żyrokoptery | 200 | 20 | 4 | 70 | 78 | lata, wybuch 40 px, dystans | 36 gold, 8 wood, 4 stone | stajnie, poziom 2 |
| Czołgi parowe | 650 | 30 | 10 | 230 | 26 | wybuch 45 px, czarny proch, dystans | 70 gold, 20 wood, 30 stone | koszary, poziom 3 |

Armia startowa: Górnicy 20, Strzelcy z rusznicami 8, Żelazne tarcze 10.
Balans (20 bitew): vs orkowie 14, Światło 14, nieumarli 10, elfy 10, demony 4 → ~52%.

## Burzoskrzydli (Gniazdo, build 66)

Atut rasy: **wszystko lata** (rzeki, mury, las, wzgórza nie przeszkadzają), ale mało zdrowia i słaby pancerz.
Skrzydlata piechota (zwiadowcy, łucznicy, gromnicy, szamani) lata **nisko** (`low_flight`): przelatuje nad terenem,
ale w walce zderza się z wrogiem i trzyma linię — bez tego wrogowie przechodzili „pod” linią i wybijali strzelców
(0/10 wygranych). Jeźdźcy, orły i feniksy latają wysoko (nad bitwą). Perk bitewny **Piorun łańcuchowy**
(`storm_chain`): cios gromnika (oraz orła gromu i feniksa burzy) przeskakuje na 2 kolejnych wrogów w 70 px, ×0,6
za skok; technologia Wezwanie gromu +1 skok. Perk mapy **Lot nad mapą** (`sky_flight`): każdy krok kosztuje 1
(góry, las, bagno, przeprawa morska), +1 krok ruchu na turę. Nie mają okrętów.

| jednostka | hp | obrażenia | pancerz | zasięg | prędkość | zdolności | koszt | wymaga |
|---|---:|---:|---:|---:|---:|---|---|---|
| Jaskółczy zwiadowcy | 48 | 10 | 0 | 8 | 62 | niski lot | 4 gold, 1 food | — |
| Łucznicy burzy | 60 | 12 | 0 | 240 | 56 | niski lot, dystans | 8 gold, 2 wood | koszary |
| Gromnicy | 66 | 18 | 1 | 150 | 50 | niski lot, piorun łańcuchowy (zasięg 150) | 14 gold, 2 mana | koszary |
| Szamani wiatru | 60 | 0 | 0 | 160 | 50 | niski lot, leczy 12, podmuch (45 px, odrzut 28 px, 0,5 s) | 15 gold, 2 mana | świątynia |
| Jeźdźcy na dzierzbówcach | 168 | 23 | 2 | 10 | 90 | lata, szarża ×2.4 | 22 gold, 4 food | stajnie |
| Wielkie orły | 276 | 33 | 2 | 12 | 92 | lata, szarża ×1.8 | 38 gold, 4 food, 2 mana | stajnie, poziom 2 |
| Feniksy powietrza | 360 | 41 | 3 | 12 | 80 | lata, cios skrzydłami 35 px, regeneracja 2/s | 62 gold, 10 mana | świątynia, poziom 3 |

Armia startowa: Jaskółczy zwiadowcy 20, Łucznicy burzy 10, Gromnicy 4.
Balans (20 bitew/parę, `battle_ai_duel.gd -- 1 1 20 stormwings:X`): vs krasnoludy 12, orkowie 8, demony 14, elfy 18,
Światło 4, nieumarli 2 → ~48%. Strojenie: statystyki z pierwszego projektu ×1,2 hp i ×1,36 obrażeń (pierwsza wersja
0/120). Elita ×1,22 hp / ×1,18 obrażeń (`stormwings+:stormwings` 8/12).

## Lud Przypływu (Rafa, build 67)

Atut rasy: **woda**. Perk bitewny **Siła przypływu** (`tide_strength`): przepływają rzeki i stawy w dowolnym miejscu
(×1,35 prędkości w wodzie i na brodzie), a w wodzie i do 3 kratek (48 px) od niej biją ×1,2 i leczą się 2 hp/s
(`BattleTerrain.wet_at`). Perk mapy **Marsz po dnie** (`seabed_march`): przeprawa morska kosztuje zwykły krok, a z
wybrzeża armia dojdzie na każde wybrzeże tego samego akwenu za 2 kroki (`Campaign.march_neighbors`) — bez okrętów.
Słabość: wolni na lądzie, mało strzelców. Hydra gryzie kilku wrogów naraz (`heads`: 3, elita 5 — każda głowa pełny cios
we wroga w zasięgu).

| jednostka | hp | obrażenia | pancerz | zasięg | prędkość | zdolności | koszt | wymaga |
|---|---:|---:|---:|---:|---:|---|---|---|
| Wojownicy przypływu | 53 | 7 | 1 | 9 | 36 | trójząb (dłuższy zasięg) | 4 gold, 1 food | — |
| Żabi oszczepnicy | 58 | 12 | 0 | 180 | 40 | dystans (krótszy) | 8 gold, 1 wood | koszary |
| Krabi gwardziści | 116 | 12 | 5 | 6 | 30 | ciężka piechota | 10 gold, 2 food | koszary |
| Kapłanki przypływu | 62 | 0 | 0 | 170 | 34 | leczy 14 | 15 gold, 2 mana | świątynia |
| Jeźdźcy na rekinach | 175 | 19 | 4 | 10 | 70 | szarża ×2.4 | 22 gold, 4 food | stajnie |
| Morskie hydry | 285 | 19 | 4 | 14 | 46 | 3 głowy, regeneracja 2/s | 40 gold, 4 food, 2 mana | stajnie, poziom 2 |
| Lewiatany | 420 | 40 | 6 | 14 | 44 | ugryzienie obszarowe 35 px | 64 gold, 10 mana | świątynia, poziom 3 |

Armia startowa: Wojownicy przypływu 20, Żabi oszczepnicy 8, Krabi gwardziści 6.
Balans (12 bitew/parę, `battle_ai_duel.gd -- 1 1 12 tidefolk:X`, pole z rzeką lub bez): vs Światło 10, nieumarli 12,
krasnoludy 6, Burzoskrzydli 8, orkowie 2, elfy 6, demony 0 → ~52%. Pierwsza wersja wygrywała 84/84 (wojownicy za
mocni jak na 4 złota). Elita ~×1,22 hp / ×1,17 obrażeń (`tidefolk+:tidefolk` 10/12).

## Pryzmaci (Kryształowe królestwo, build 69)

Atut rasy: **kryształ**. Perk bitewny **Odbicie pryzmatu** (`prism_reflect`): 17% obrażeń od pocisków, magicznych
promieni (cios z dystansu > 40 px bez pocisku: gromnik, pryzmatyk, kolos) i czarów jednostka nie dostaje, a przy
pocisku / promieniu wraca to w strzelającego (`BattleSim._ranged_src`). Pryzmatyk: promień rozszczepia się na 3 wrogów
(`prism_beams`, dodatkowe ×0,6; elita 5; tech Soczewki pryzmatów +1). Perk mapy **Kopalnie kryształów**
(`crystal_mines`): wzgórza +1,5 złota +0,5 many, góry +2,5 złota +1 many; armie o 1 krok wolniejsze. Słabość: powolni.

| jednostka | hp | obrażenia | pancerz | zasięg | prędkość | zdolności | koszt | wymaga |
|---|---:|---:|---:|---:|---:|---|---|---|
| Pryzmatyczne ostrza | 60 | 8 | 2 | 9 | 32 | — | 5 gold, 1 food | — |
| Miotacze odłamków | 58 | 11 | 1 | 190 | 32 | dystans | 8 gold, 1 stone | koszary |
| Kwarcowi halabardnicy | 120 | 13 | 6 | 12 | 28 | ciężka piechota | 11 gold, 2 stone | koszary |
| Pryzmatycy | 60 | 14 | 0 | 150 | 30 | promień na 3 cele | 15 gold, 2 mana | świątynia |
| Jeźdźcy na nosorożcach | 200 | 20 | 6 | 10 | 58 | szarża ×2.6 | 26 gold, 4 food | stajnie |
| Geodowe pełzacze | 300 | 21 | 6 | 14 | 36 | 2 cele naraz | 42 gold, 3 stone, 1 mana | stajnie, poziom 2 |
| Kryształowe kolosy | 430 | 36 | 7 | 140 | 30 | promień obszarowy 35 px | 66 gold, 10 mana | świątynia, poziom 3 |

Armia startowa: ostrza 20, miotacze 8, halabardnicy 6.
Balans (10 bitew/parę, `battle_ai_duel.gd -- 1 1 10 prismborn:X`): bez perku 0/10 z każdym; odbicie 30% → 12/12
prawie wszędzie, 15% → 26/60, 20% → 52/80, **17%**: Światło 4, orkowie 6, nieumarli 10, elfy 6, demony 0,
krasnoludy 8, Burzoskrzydli 0, Lud Przypływu 10 → 44/80 (~55%). Elita ~×1,23 hp / ×1,2 obrażeń (nie mierzona).

## Ulepszone jednostki (elita, build 21)

Decyzja właściciela: ulepszenie odblokowuje **ulepszony budynek** (koszary / stajnie / świątynia — `upgrade_cost`
w `data/buildings.json`), **jeden poziom**, a **istniejące oddziały można ulepszyć** (armia stojąca w prowincji
z ulepszonym budynkiem, płaci się różnicę ceny). Każda jednostka ma wersję `<klucz>_elite` w `data/units.json`
(`upgrade`/`upgrade_of`, `elite: true`, `requires.upgraded` = budynek, który trzeba ulepszyć; najtańsze jednostki
bez budynku → koszary). Grafika: `art/specs/characters/<klucz>_elite_battle/` — `extends` specu podstawowego,
zmienia tylko wygląd (te same klatki i eventy).

Wartości generowane z jednostki podstawowej: pancerz +1, zdolności mocniejsze (leczenie ×1,3, regeneracja ×1,5,
urok +2 s, wskrzeszanie co 0,75 czasu, trucizna/ogień +1–2/s, szarża +0,3), złoto ×1,6, reszta ×1,5. Zdrowie i
obrażenia — mnożnik zależny od rasy, dobrany pojedynkami „ulepszone za te same pieniądze vs podstawowe”
(`battle_ai_duel.gd -- 1 1 20 light+:light`) tak, żeby ulepszenie było mniej więcej tak samo opłacalne w każdej
rasie (wspólny mnożnik dawał 2/20 orkom i 18/20 elfom):

| rasa | zdrowie | obrażenia |
|---|---:|---:|
| Światło | ×1,165 | ×1,12 |
| orkowie | ×1,4 | ×1,4 |
| nieumarli | ×1,37 | ×1,29 |
| elfy | ×1,24 | ×1,18 |
| demony | ×1,4 | ×1,35 |
| krasnoludy | ×1,365 | ×1,31 |
| Burzoskrzydli | ×1,22 | ×1,18 |
| Lud Przypływu | ×1,22 | ×1,17 |

Uwaga do pomiarów: przy armiach o równym koszcie mała przewaga daje niemal pewną wygraną (prawo kwadratów), więc
wynik skacze np. z 4/20 do 20/20 przy zmianie zdrowia o 3% — „x/20” mówi głównie, kto ma przewagę.

## Machiny oblężnicze (wszystkie rasy, build 43)

| Jednostka | Zdrowie | Obrażenia | Pancerz | Zasięg | Szybkość | Przeciw murom | Koszt | Wymaga |
|---|---|---|---|---|---|---|---|---|
| Katapulta (`catapult`) | 140 | 36 (wybuch 36) | 2 | 420 | 18 | ×4, odcinki muru najpierw | 45 zł, 24 drewna, 6 kamienia | Warsztat oblężniczy |
| Taran (`ram`) | 420 | 24 | 8 | wręcz | 22 | ×6, najbliższa budowla | 35 zł, 30 drewna | Warsztat oblężniczy |

Wartość (pojedynki, oblężenie poz. 2): bez machin atakujący 1/12, z 6+4 — 6/12, z 10+10 — 5/12 (`MACHINES_A` w
`tools/battle_ai_duel.gd`). Opis wyłomów: `docs/battle-prototype.md`.

## Balans ras (TYMCZASOWY)

Mierzony `tools/battle_ai_duel.gd -- 1 1 40 <rasa_a>:<rasa_b>` (te same poziomy AI, armie ~1200 złota,
40 bitew, strony zamieniane; liczymy wygrane pierwszej rasy: `grep -c winner=0`). Cel: każda para ~50%.

| build | Światło–orkowie | Światło–nieumarli | nieumarli–orkowie | zmiany |
|---|---:|---:|---:|---|
| 17 | 4/20 | 12/30 | 10/30 | — |
| 18 | 20/40 | 24/40 | 20/40 | rycerz hp 100 → 105, kapłan leczy 14 → 15, ork wojownik hp 125 → 115 |

Build 20 — wszystkie pary (30 bitew, wygrane rasy w wierszu; Ś–O, Ś–N, N–O z builda 18, 40 bitew):

| | Światło | Orkowie | Nieumarli | Elfy | Demony | średnio |
|---|---:|---:|---:|---:|---:|---:|
| Światło | — | 50% | 60% | 33% | 27% | ~42% |
| Orkowie | 50% | — | 50% | 67% | 27% | ~48% |
| Nieumarli | 40% | 50% | — | 73% | 67% | ~57% |
| Elfy | 67% | 33% | 27% | — | 67% | ~48% |
| Demony | 73% | 73% | 33% | 33% | — | ~53% |

Zmiany w buildzie 20: chochlik 40 hp / 6, ogar 150 hp / 15, rogaty wojownik 118 hp, tancerz ostrzy 14 obrażeń,
elfi łucznik 11 obrażeń. Do poprawy później: Światło najsłabsze, nieumarli najsilniejsi.

Elfy (build 19, otwarte pole; w lesie są silniejsze): elfy–Światło 32/40, elfy–orkowie 12/40, elfy–nieumarli 24/40.
Pancerz odejmuje się od każdego ciosu, więc szybkie słabe ciosy przegrywają z pancernymi — tancerze i łucznicy elfów
dostali mocniejsze, rzadsze ciosy (pierwsza wersja: 0/30 ze wszystkimi).

**To balans tymczasowy** (decyzja właściciela): ulepszenia jednostek i unikalne cechy (perki) ras wszystko
przetasują — wtedy liczymy od nowa tym samym narzędziem.

### Build 37 — z perkami ras (2026-11-29)

Narzędzie: `tools/race_matrix.sh [bitwy]` (wszystkie 15 par, `battle_ai_duel.gd`, poziom AI 1–1, otwarte pole).
Przełączniki: `PERKS_OFF=1` (bez perków), `PERKS_ONLY=<perk>` (tylko jeden perk bitewny),
`HOME_RACE=<rasa>` (ta rasa broni własnej prowincji — Święta ziemia, Upór). ~2 min na 30 bitew/parę (4 rdzenie).

Wartość perków bitewnych (średnia rasy, 30 bitew/parę, bez perków: Ś 50, O 50, N 56, E 37, D 65, K 40):

| perk | pierwsza wersja | po strojeniu | wynik rasy | `auto_power` |
|---|---|---|---:|---:|
| Szał (orkowie) | +25% obrażeń poniżej 50% hp → 82% | +12% poniżej 25% hp | ~58% (+8) | 1.05 |
| Piekielny żar (demony) | ½ obrażeń od kuli ognia + wybuch → 100% | bez podpalenia + wybuch 36 px, 2/s × 3 s | 69% (+4) | 1.03 |
| Nieczuli (nieumarli) | bez trucizny i uroku | bez zmian | 61% (+5) | 1.03 |
| Bystre oko (elfy) | +15% zasięgu → bez efektu | +15% zasięgu, +10% obrażeń strzał | 42% (+5) | 1.03 |
| Święta ziemia (Światło, w domu) | +2 pancerza → 78% | +0,5 pancerza | 61% (+11) | dom 1.07 |
| Upór (krasnoludy) | +20% hp w domu → 66% | nie do zepchnięcia (zawsze, +8) + 5% hp w domu | ~55% w domu | 1.05, dom ×1.05 |

Lekcje: kula ognia AI rozstrzyga pojedynki (3 kule na skupione słabe jednostki) — każda odporność na nią jest
ogromna, więc „odporność na ogień” = tylko brak podpalenia. Zasięg sam nic nie daje — AI i tak dochodzi do zwarcia.

Po perkach rasy przeliczone mnożnikiem hp wszystkich jednostek rasy (baza i elita): Światło ×1.03, elfy ×1.05,
krasnoludy ×1.04, nieumarli ×0.99, demony ×0.98 (orkowie bez zmian). Wynik (40 bitew/parę, wygrane rasy w wierszu):

| | Światło | Orkowie | Nieumarli | Elfy | Demony | Krasnoludy | średnio |
|---|---:|---:|---:|---:|---:|---:|---:|
| Światło | — | 50% | 70% | 70% | 15% | 45% | 50% |
| Orkowie | 50% | — | 65% | 60% | 40% | 45% | 52% |
| Nieumarli | 30% | 35% | — | 20% | 100% | 35% | 44% |
| Elfy | 30% | 40% | 80% | — | 85% | 40% | 55% |
| Demony | 85% | 60% | 0% | 15% | — | 85% | 49% |
| Krasnoludy | 55% | 55% | 65% | 60% | 15% | — | 50% |

Pary są mocno „papier–kamień–nożyce” (np. nieumarli zawsze biją demony), ale średnie ras mieszczą się w 44–55%.
Wynik skacze przy małych zmianach (−3% hp orków: 58% → 10%) — zmieniaj o 1–2% i mierz całą macierz.

## Balans okrętów (bitwy morskie, 2026-11-29)

Pomiar: `tools/naval_balance.gd -- 16 1200 1` — każda rasa z każdą, flota za ~1200 złota (1 okręt flagowy +
okręty wojenne: Światło 6, orkowie 10, nieumarli 6, elfy 7, demony 6, krasnoludy 5), obie strony prowadzi NavalAI
(normalny), strony i teren (otwarte morze / wybrzeże / jezioro) zmieniane co bitwę, 16 bitew na parę.

|            | light | orcs | undead | elves | demons | dwarves | razem |
|---|---|---|---|---|---|---|---|
| light      | -     | 13/16 | 4/16 | 3/16 | 8/16 | 8/16 | 45% |
| orcs       | 3/16  | -    | 12/16 | 9/16 | 7/16 | 9/16 | 50% |
| undead     | 12/16 | 4/16 | -    | 9/16 | 4/16 | 7/16 | 45% |
| wood_elves | 13/16 | 7/16 | 7/16 | -    | 9/16 | 7/16 | 54% |
| demons     | 8/16  | 9/16 | 12/16 | 7/16 | -    | 6/16 | 53% |
| dwarves    | 8/16  | 7/16 | 9/16 | 9/16 | 10/16 | -   | 54% |

Zmiany względem etapu 1 (okręty wojenne / flagowe): Światło hp 1150 / 2500, pancerz okrętu wojennego 5 (transport
hp 800); orkowie hp 760 / 1680, obrażenia 27 / 50 (transport 560) — 10 tanich okrętów wygrywało wszystko;
nieumarli regeneracja 3,5 / 6,5 (transport 2) zamiast 6 / 10; elfy hp 935 / 2040; krasnoludy hp 1150, pancerz 6 / 8.
Wynik jest bardzo czuły (prawo kwadratów: +70 hp elfów zmieniało 36% na 79%) — zmieniaj małymi krokami.
Pary są „kamień-papier-nożyce” (Światło bije orków, przegrywa z elfami i nieumarłymi). Nie mierzone jeszcze:
transporty z wojskiem (abordaż) i trudny poziom AI.

## Technologie w bitwie (etap 3, 2026-11-30)

Pojedynki `tools/battle_ai_duel.gd -- 1 1 12 light:light` z `TECH_A=...` (technologie tylko drużyny A) i `SCALE_B`
(armia B powiększona) — wynik = próg `SCALE_B`, przy którym A przestaje wygrywać (liczba wygranych winner=0):

| Technologie A | ×1,1 | ×1,15 | ×1,2 | ×1,3 | ×1,35 | ×1,42 | ×1,5 | próg |
|---|---|---|---|---|---|---|---|---|
| pancerz +1 (`armor:1`) | | 12/12 | | 0/12 | | | | ~×1,22 |
| obrażenia +15% (`dmg_all:0.15`) | 12/12 | | 10/12 | | | | | ~×1,22+ |
| cała gałąź wojskowa (`all`) | 20/20 | | 20/20 | | 16/16 | 10/12 | 0/10 | ~×1,45 |

Wniosek: w prawdziwej bitwie ulepszenia są warte dużo więcej niż sqrt(obrażenia × zdrowie) (stary wzór
auto-rozstrzygania dawał ×1,04 / ×1,07 / ×1,12). `Research.auto_factor` liczy teraz (obrażenia × zdrowie)^1,35 ×
(1 + 0,2 × pancerz) → cała gałąź ≈ ×1,5 (test `test_auto_factor_matches_duels`). Liczby technologii bez zmian —
do decyzji właściciela, czy pełna gałąź wojskowa (+45% armii, więcej niż bohater 10. poziomu ~+30%) nie jest za silna.

## Jak dodać jednostkę

1. Spec bitewny (agent `character-modeler`, brief jak w `docs/units.md` → reguły w CLAUDE.md), `spritekiln export`.
2. Wpis w `data/units.json` (statystyki, `hit_event`, koszt, `requires`), nazwa w `localization/translations.csv`
   (`UNIT_X`, `UNIT_X_PLURAL`), dodanie do `units` rasy w `data/races.json`.
3. Duże jednostki: klatka 96 — renderer sam wyrównuje wszystkie klatki do wspólnego punktu na ziemi.
4. Jednostki Światła noszą królewski niebieski (przemalowywany na karmazyn dla wroga); orkowie i nieumarli nie mogą mieć
   tego niebieskiego. Drużynę i tak widać po cienkim konturze (niebieski = ty, czerwony = wróg).
5. W nagłówku specu zapisz `# upgrade idea: ...` — pomysł na wygląd ulepszonej wersji (ulepszenia po wszystkich rasach).

### Build 39 — bohaterowie i księga czarów (2026-11-30)

Czary rzuca teraz tylko bohater (z księgi i swojej many), a nie królestwo. Dawny balans (44–55%) opierał się na tym,
że obie strony miały 100 many na kulę ognia, błyskawicę i leczenie. Bez czarów rasy rozjechały się (Światło 28%,
orkowie 13%, elfy 82%), więc hp wszystkich jednostek rasy przeliczono mnożnikiem: orkowie ×1.11, Światło ×1.05,
nieumarli ×1.01, elfy ×0.945, demony ×0.935, krasnoludy ×0.94.

Narzędzie: `tools/race_matrix.sh` + nowe zmienne `tools/battle_ai_duel.gd`: `HERO_A` / `HERO_B` (`book` albo perki
`attack:3,defense:2`), `HERO_MANA`, `HERO_BOOK=common|school`, `SCALE_A` / `SCALE_B` (wielkość armii).
`BattleSpells.tally` zlicza rzucone czary (do analizy).

| warunki | Światło | orkowie | nieumarli | elfy | demony | krasnoludy |
|---|---:|---:|---:|---:|---:|---:|
| bez bohaterów (30 bitew/parę) | 44% | 46% | 48% | 54% | 58% | 48% |
| bohaterowie z całą księgą, 60 many | 40% | 34% | 40% | 69% | 66% | 49% |

Z bohaterami wyniki par są skrajne (0/30 albo 30/30) i skaczą przy każdej zmianie czaru — **balans szkół czarów jest
wstępny**. Zasada przyjęta przy strojeniu: czar ataku ≈ 20 obrażeń na punkt many (tłum 8–25 wrogów), krąg 3 trochę
więcej; buffy droższe (14 → 18–20 many). AI rzuca najpierw czary szkoły rasy (od najwyższego kręgu), potem wspólne.
Do zrobienia: więcej różnych ziaren w pojedynkach, pomiar przy starcie kampanii (30 many, Leczenie + krąg 1).

Wartość bohatera (lustro Światło–Światło, `SCALE_B`): księga bez perków ~+5–10% armii; wojownik 10. poz.
(atak III, obrona III, szarża II, morale I) ~+27%; z księgą ~+35%; mag 10. poz. (moc III, mana III, oszczędność III,
175 many) ~+20%. Auto-rozstrzyganie: `Heroes.auto_factor` (perki `auto` + 0,0006 × mana).
