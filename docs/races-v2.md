# Nowe rasy — druga szóstka (plan, 2026-12-01)

Powód: tester (kolega właściciela) — gra wciąga, ale obecne rasy są „bardzo generyczne”. Cel: 6 ras dużo bardziej
oryginalnych, **każda z własną zasadą rozgrywki** (nie tylko inny wygląd). Decyzje z ankiet właściciela poniżej;
mechaniki to propozycje do potwierdzenia przy robieniu rasy. Kolejność: **najpierw Burzoskrzydli**.

Stan (build 69): Burzoskrzydli, Lud Przypływu i Pryzmaci włączeni (jednostki, perki, techy, czary, budynki). Wcześniej (build 65): rasy są w `data/races.json` z `enabled: false` (kafel „wkrótce” na ekranie nowej gry, drugi rząd),
stolice z PixelLab w `assets/pixellab/castle_<rasa>/` (też nowe stolice 6 obecnych ras; `tools/pixellab_castles.tsv` +
`tools/pixellab_castle.py` — flaga = magentowy klucz koloru gracza). Wioski (`village`) nowych ras = wioska Światła
(do zrobienia z rasą). Jednostek, perków, technologii ras i armii startowych jeszcze nie ma; testy pomijają rasy z
`enabled: false`. Włączenie rasy: jednostki + `units`/`start_army`/`perks`/`marker_unit` w `races.json`, 2 techy rasy,
strona w scenariuszu „Dobro kontra Zło” (`data/scenarios.json` → `sides`), `enabled: true`.

Uwaga projektowa: nie kopiować znanych ras z innych gier (np. jaszczuroludzie z Warhammera, Zergi) — własne
pomysły (smoki rządzą, jaszczury służą; bajkowa paleta).

## Lista kontrolna nowej rasy (z Burzoskrzydlich, build 66)
Ankiety (zasady + wygląd 7 jednostek i elit) → PixelLab 14 jednostek (`docs/pixellab-units.md`) → dane:
`units.json` (14 wpisów), `races.json` (`enabled`, `units`, `start_army`, `perks`, `marker_unit`, `faction_key`,
`village`), `perks.json` (perk mapy + bitwy, zamiana w nieumarłych `soul_harvest.raise_as`), `techs.json` (2 techy
rasy + `rules.ai`), `spells.json` (4 czary szkoły rasy, kręgi 1-2-2-3), `hero_perks.json` (2 perki rasy),
`heroes.json` (`names`), `scenarios.json` (strona), tłumaczenia (jednostki + `_DESC`, perki, techy, czary, perki
bohatera, `HERO_<RASA>_0..7`, `FACTION_<RASA>`), 17 budynków + wioska (PixelLab, `tools/pixellab_buildings.tsv`),
armie testowe (`scenes/battle/battle.gd`, `tools/battle_ai_duel.gd`, `tools/race_matrix.sh`), testy mechanik, balans.
Testy `test_every_race_*` / `test_data_is_well_formed` wyłapią braki.

## Dobre
### Burzoskrzydli / Stormwings (`stormwings`) — GOTOWE (build 66, `docs/units.md`)
Ptakoludzie powiązani z gromem, stolica na szczycie gór.
- Zasada: prawie wszystko lata (rzeki, mury, las nie przeszkadzają), ale mało hp i słaby pancerz.
- Pioruny łańcuchowe (przeskok na 2–3 cele). Mapa: premia w górach.
- **Decyzje z ankiety (2026-12-01):** **wszystkie jednostki latają** (mało hp, słaby pancerz); perk bitewny =
  **piorun łańcuchowy gromnika** (przeskok na 2–3 cele, słabnie; orzeł gromu też); perk mapy = **lot nad mapą**
  (armie mogą przelecieć nad 1 prowincją, także nad morzem/rzeką — zasięg ruchu +1). Wygląd: **mieszanka ptaków**
  (każda jednostka inny gatunek), barwy **błękit + złoto** (złote ozdoby-pioruny, lekkie skórzane pancerze).
- Skład (7, zwykła → elita):
  1. `swallow_scout` — jaskółka (granatowo-biała, rozwidlony ogon, błękitna chusta, krótki oszczep) → złote okucia, dwa oszczepy.
  2. `storm_archer` — sokół wędrowny (szaroniebieski, ciemne „wąsy”, długi łuk, żółte groty) → złoty łuk, iskrzące strzały.
  3. `thunderer` — kruk w błękitnej szacie ze złotymi błyskawicami, berło z kulą burzy (piorun łańcuchowy) → korona z iskier.
  4. `wind_shaman` — brązowa płomykówka, prosta laska (leczy / odpycha podmuchem) → **arcyszaman burzy**: wielki śnieżny
     puchacz, złota maska, płaszcz z błękitnych piór, laska z wirującą kulą wiatru i 3 dzwonkami (ma się wyraźnie różnić).
  5. `shrike_rider` (96) — dzierzba/sikora w lekkiej kolczudze z lancą na wielkim błękitnym dzierzbówcu (krótkie
     skrzydła, haczykowaty dziób, czarna maska, złota uprząż); szarża.
  6. `great_eagle` (128) — bielik w złotych naramiennikach i hełmie z grzebieniem, długi ogon → **orzeł gromu**:
     ciemnoniebieskie pióra ze świecącymi żółtymi żyłkami-błyskawicami, iskry w szponach.
  7. `air_phoenix` (128, najsilniejsza; pomysł właściciela) — **feniks powietrza**: jasnobłękitny/biały, długi ogon z
     wstęg piór jak wiatr, przejrzyste krawędzie → **feniks burzy**: granat + złoto, ogon zakończony błyskawicami,
     korona z iskier. Oba epickie, z długim ptasim ogonem.

### Lud Przypływu / Tidefolk (`tidefolk`) — GOTOWE (build 67, `docs/units.md`)
Lud ryb i krabów (rybia łuska, muszle, koral) — nie wodne elfy.
- Zasada: armie przepływają morze bez okrętów, w bitwie przechodzą rzeki w dowolnym miejscu; słabsi z dala od wody.
- Skład (propozycja): piechota z trójzębami, oszczepnik, krabi gwardzista (ciężka), kapłanka przypływu (leczy),
  jeździec na rekinie / koniku morskim, hydra (kilka ataków naraz), **lewiatan** (najsilniejsza).
- Naturalny wróg: Wieczna Zima (woda płynie — lód zamraża).
- **Decyzje z ankiety (2026-12-01):** perk mapy = **marsz po dnie** (armie przechodzą morze i rzeki bez okrętów —
  prowincja morska = zwykły ruch); perk bitwy = **brody wszędzie + mokra siła** (przechodzą rzeki w dowolnym miejscu;
  w wodzie / przy wodzie +obrażenia i regeneracja); słabość = **wolni na lądzie** (niska prędkość, mało strzelców).
  Barwy: **turkus + niebieski + zielone wodorosty** (wodorosty jako ozdoby, muszle, koral jako akcent).
  Burzoskrzydli zaakceptowani na telefonie (bez uwag).
- Skład (7, zwykła → elita):
  1. `tide_warrior` — rybolud podobny do okonia (pasiasta łuska), tarcza z muszli, trójząb → koralowy pancerz, złoty trójząb.
  2. `frog_javelin` — smukły żabolud z płetwami, kołczan oszczepów z kłów narwala → rzuca harpunem na linie.
  3. `crab_guard` — groźny krab-weteran (kanciasty, kolczasty, bordo; pierwsza wersja „zbyt infantylna”), szczypce-tarcza
     i topór → czempion w muszli-zbroi z koralowym toporem.
  4. `tide_priestess` — syrena-kapłanka na krótkich nogach-płetwach, laska z muszlą i perłą, welon z wodorostów (leczy)
     → arcykapłanka-meduza (przezroczysty kapelusz, świecące macki).
  5. `shark_rider` (96) — rybolud z lancą-harpunem na rekinie z krótkimi płetwami-łapami; szarża → rycerz w koralowej
     zbroi na rekinie młocie.
  6. `sea_hydra` (128) — morska hydra, 3 węgorzowe głowy z płetwami, turkusowa łuska, wodorosty (kilka ataków naraz)
     → 5 głów, świecące oczy.
  7. `leviathan` (128, najsilniejsza) — wężowaty lewiatan (morski wąż-wieloryb z płetwami, sunie na brzuchu, gejzer
     z grzbietu) → pradawny lewiatan z rafą na grzbiecie.

### Pryzmaci / Prismborn (`prismborn`) — GOTOWE (build 69, `docs/units.md`)
Humanoidzi, którym z ciała wyrastają kryształy; magowie-pryzmatycy, kryształowe bestie jako wierzchowce.
- Zasada (propozycja): odbijają część obrażeń od czarów i pocisków; światło pryzmatów.
- Barwy: fiolety, róże, tęczowe odblaski, gładkie fasety (odróżnić od lodu!).
- **Decyzje z ankiety (2026-12-01):** perk bitwy = **odbicie pocisków i czarów** (część obrażeń od strzał/czarów
  wraca w strzelającego); perk mapy = **kopalnie kryształów** (góry i wzgórza dają dodatkowy dochód, premia w górach);
  słabość = **powolni** (niższa prędkość w bitwie i na mapie). Barwy: **fiolet + róż + tęczowe odblaski**, skóra
  ciepła szarofioletowa, złote ozdoby.
- Skład (7, zwykła → elita):
  1. `prism_blade` — szermierz z kryształowymi ostrzami wyrastającymi wprost z przedramion (bez broni w ręku) → dłuższe, tęczowe ostrza.
  2. `shard_thrower` — miotacz odłamków: rzuca kryształowymi odłamkami z kolców wyrastających z pleców (jak jeżozwierz) → odłamki świecą.
  3. `quartz_halberdier` — halabardnik w płytowej zbroi z półprzezroczystego kwarcu → zbroja ametystowa z tęczą.
  4. `prismatic` — pryzmatyk bojowy: szata z kryształowym kołnierzem, laska z wirującym pryzmatem; promień rozszczepia
     się na 3 cele → elita 5 celów.
  5. `crystal_rhino_rider` (96) — jeździec na ciężkim kryształowym nosorożcu (kryształowy róg i płyty; mocna szarża) → róg-pryzmat.
  6. `geode_crawler` (128) — duży pająkopodobny czworonożny stwór z kamienia, odnóża zakończone kryształem, kryształy
     wyrastają z grzbietu → elita: czworonożny kryształowy skorpion z kryształem na końcu ogona.
  7. `crystal_colossus` (128, najsilniejsza) — humanoidalny tytan z kryształów, pryzmat w piersi strzela tęczowym
     promieniem → pradawny kolos z koroną z kryształów.
- Feedback Ludu Przypływu (2026-12-01): wygląd OK; marsz po dnie **nieczytelny** („stojąc przy brzegu nie wiem, gdzie
  mogę przejść”) → armie mają **wchodzić na akweny** (stać na morzu, podświetlone pola jak floty), **bez okrętów**;
  na morzu **atakują floty, a floty nie mogą ich zaatakować**. Bohaterowie i ikona z build 68 zaakceptowane.

## Złe
### Smocza Dynastia / Dragon Dynasty (`dragons`)
Smoki rządzą, jaszczuroludzie im służą.
- Zasada: mało jednostek, każda potężna; „skarbiec” — im więcej złota, tym silniejsze smoki.
- Skład (propozycja): jaszczur-giermek, plujący kwasem, gwardzista w łusce, smoczy kapłan, jeździec na raptorze,
  rogata bestia-taran, czerwony smok → **czarny smok** (dużo droższy od innych najsilniejszych, większy i potężniejszy).

### Wieczna Zima / Everwinter (`everwinter`)
Lodowe królestwo (zimowy władca, lodowe olbrzymy). Barwy: biel, chłodny błękit, sople, futra.
- Zasada: mróz w bitwie (trafieni zwalniają, mocno zamrożeni stają na chwilę); na mapie zima — ich prowincje
  zamarzają, obce armie tracą tam żołnierzy, zamarznięte rzeki da się przejść.

### Pajęcze Gniazdo / Spider Brood (`spiders`)
Pajęcze królestwo, gniazda pod ziemią.
- Zasada: **tunele na mapie świata** (szybki przerzut armii między własnymi prowincjami, ataki z zaskoczenia);
  w bitwie sieci (spowalniają) i jad. Najsilniejsza: królowa matka / olbrzymi pająk.

## Odrzucone w ankietach
Rój owadów (zastąpiony pająkami z tunelami), Lalkarze, Królestwo cienia (za blisko nieumarłych/demonów),
Lud grzybni, wodne elfy, węże (łuski jak smoki).
