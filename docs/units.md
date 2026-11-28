# Jednostki i rasy

Dane: `data/units.json` (statystyki, koszty, wymagania), `data/races.json` (składy ras, armie startowe).
Grafiki bitewne: `art/specs/characters/<unit>_battle/` → `assets/spritekiln/<unit>_battle/` (reguły w CLAUDE.md).

Zdolności: **wskrzeszanie** (nekromanta: trupy → szkielety), **wybuch** (pocisk rani wrogów wokół celu), **leczenie** (leczy najbardziej rannego sojusznika w zasięgu), **szarża** (mnożnik pierwszego ciosu po rozpędzie),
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

## Balans ras (TYMCZASOWY)

Mierzony `tools/battle_ai_duel.gd -- 1 1 40 <rasa_a>:<rasa_b>` (te same poziomy AI, armie ~1200 złota,
40 bitew, strony zamieniane; liczymy wygrane pierwszej rasy: `grep -c winner=0`). Cel: każda para ~50%.

| build | Światło–orkowie | Światło–nieumarli | nieumarli–orkowie | zmiany |
|---|---:|---:|---:|---|
| 17 | 4/20 | 12/30 | 10/30 | — |
| 18 | 20/40 | 24/40 | 20/40 | rycerz hp 100 → 105, kapłan leczy 14 → 15, ork wojownik hp 125 → 115 |

**To balans tymczasowy** (decyzja właściciela): ulepszenia jednostek i unikalne cechy (perki) ras wszystko
przetasują — wtedy liczymy od nowa tym samym narzędziem.

## Jak dodać jednostkę

1. Spec bitewny (agent `character-modeler`, brief jak w `docs/units.md` → reguły w CLAUDE.md), `spritekiln export`.
2. Wpis w `data/units.json` (statystyki, `hit_event`, koszt, `requires`), nazwa w `localization/translations.csv`
   (`UNIT_X`, `UNIT_X_PLURAL`), dodanie do `units` rasy w `data/races.json`.
3. Duże jednostki: klatka 96 — renderer sam wyrównuje wszystkie klatki do wspólnego punktu na ziemi.
4. Jednostki Światła noszą królewski niebieski (przemalowywany na karmazyn dla wroga); orkowie i nieumarli nie mogą mieć
   tego niebieskiego. Drużynę i tak widać po cienkim konturze (niebieski = ty, czerwony = wróg).
5. W nagłówku specu zapisz `# upgrade idea: ...` — pomysł na wygląd ulepszonej wersji (ulepszenia po wszystkich rasach).
