# Jednostki bitewne z PixelLab (decyzja właściciela 2026-11-30)

Wszystkie rasy przechodzą ze SpriteKiln na PixelLab, **po kolei, rasa po rasie**. Gotowe: **Światło** (build 55), **nieumarli** (build 58), **demony** (build 60), **orki** (build 62), **leśne elfy** (build 63), **krasnoludy** (build 64) — wszystkie rasy.
Przy nowych jednostkach: najpierw ankieta z propozycjami wyglądu (właściciel tego chce).
Stare eksporty SpriteKiln zostają w `assets/spritekiln/` (powrót = zmiana `sheet` w `data/units.json`) — do
usunięcia, gdy właściciel zaakceptuje nowe grafiki (wszystkie 6 ras: usunięte 2026-12-01; zostają machiny oblężnicze).

## Procedura dla jednej rasy (~130 generacji na 14 jednostek)
1. **Postać** — `create_character_pro_flash`: `view: "high top-down"`, `seed: 11`, `style_image.url` = obrót
   `south-east` rycerza-wzorca (`get_character 73128391-e247-4f98-8787-f858d3408220` → `rotations.south-east`),
   `usage_description` „Match the pixel art style, outline, shading, proportions and character size of this knight”.
   Rozmiar: piechota 64, jeźdźcy/wierzchowce 96 (`template_id: custom`), największe jednostki rasy 128.
   Opis kończy się: „Bright saturated fairytale colors, purple-tinted shadows, soft shading, selective dark outline.”
   Ulepszona = ta sama wielkość, **znacznie** inny wygląd (więcej płyty/złota, inna broń); największa jednostka rasy (smok/anioł) i jej ulepszenie — 128; mag latający (lisz) 96, większy od zwykłego maga.
2. **Animacje** — `animate_character` (v3), `directions: ["south-east"]`, `keep_first_frame: false`:
   `idle` 6 klatek („standing in place, breathing calmly, holding …”; latające: „hovering, wings flapping slowly”),
   `attack` 8 klatek (opis ruchu broni). Koszt 1 gen. (64 px), 2 (96–128), 3–4 (168).
   Limit Tier 2: **10 zadań naraz** — puszczaj paczkami po 10, czekaj `wait_for_jobs` (timeout ≤ 55 s, klient ucina 60 s).
3. **Obejrzyj ataki** (arkusz klatek) — powtórz zły (nowa nazwa np. `attack2`, 1 gen.). Typowe wpadki: broń
   zamienia się w inną (widły → kosa), łuk „łamie się” albo tylko się unosi (opisz rękę: „right hand pulls the
   bowstring far back to the chin”), cięcie wygląda jak blok (opisz zamach: „raising the sword high, then swinging it
   down hard”). Najlepiej od razu 2–3 warianty opisu (v3 i `pixminimax`) i wybrać.
4. **Pobierz i skonwertuj**: `curl -o x.zip https://api.pixellab.ai/mcp/characters/<id>/download` (rozpakuj do
   pustego katalogu), potem `tools/pixellab_sheet.py <katalog> assets/pixellab/<unit>_battle <unit>_battle
   --attack <nazwa> --hit <klatka trafienia> --windup <hit-2> --event hit|release|cast`.
   Cień i punkt zaczepienia (pivot) = stopy: piksele nieprzezroczyste w ≥60% klatek (broń/ogon/bicz się ruszają).
   Gdy wypada obok stóp (wierzchowce, ogony, miecze przy ziemi) — `--feet x,y`. **Każdą jednostkę dopisz do
   `tools/pixellab_units.tsv`**; `tools/pixellab_regen.sh [unit…]` odtwarza arkusze z PixelLab (bez generacji).
5. `data/units.json` → `sheet: res://assets/pixellab/<unit>_battle/<unit>_battle`, import, `tools/check.sh`,
   zrzut `tools/shot_battle.gd -- /tmp/b 300 --comp0 <rasa…> --comp1 …`, arkusz `battle_set.png` (skrypt w historii commita).

## Światło — postacie PixelLab
| jednostka | id | atak (klatka trafienia) |
|---|---|---|
| peasant | 8a7771f0-acd6-4d3e-b934-e0a0ee5ae67e | attack2 (4) |
| peasant_elite | 6f2c6cea-c899-4b6f-bb12-fed20afd0494 | attack (6) |
| archer | a1e08683-65a6-4137-9730-ea7601123bd1 | attack3 (6, release) |
| archer_elite | 94c8ba45-90ec-4a6d-a08e-cafc21686895 | attack (6, release) |
| knight | 73128391-e247-4f98-8787-f858d3408220 | attack (4) |
| knight_elite | e138f45d-850f-4043-a9d5-da168c64913a | attack (5) |
| priest | 766109b1-6e3e-441a-8b24-708a4159d551 | attack (3, cast) |
| priest_elite | 63313ff7-6f99-4d92-b4b5-36aa3a26f70d | attack (2, cast) |
| cavalry | d959d5fe-0049-4ed1-a2fd-43badba1a4bc | attack (3) |
| cavalry_elite | dd7a449a-21e9-4455-9985-98f0ef3945ee | attack (3) |
| griffin_rider | f2a7119e-bd20-47fe-a0d1-a6e6ead4284f | attack (4) |
| griffin_rider_elite | 05afddc7-ac8d-4c1d-bc5e-1ba584d6acb9 | attack (3) |
| angel (128) | 1ef75dd8-ae4c-48d2-a1ff-37c3c08ca01b | attack2 (4) |
| angel_elite — serafin (128) | 97302d4e-11f4-4eca-acf8-82a57f0a32bd | attack (3) |
Podgląd: `docs/style-exploration/pixellab-light/battle_set.png`. Koszt Światła: ~120 generacji.

## Nieumarli — postacie PixelLab (build 58, 2026-12-01)
Wygląd wybrany w ankiecie: szkielet goły z mieczem → czempion w napierśniku z hełmem, buzdyganem i tarczą; łucznik
z łukiem → strzelec z ciężką kuszą; zombie atakuje rękami → osiłek ze złamanym mieczem w resztkach zbroi; rycerz
śmierci z kosą → władca ze sztandarem z czaszką (koń w zbroi); nekromanta = stary mag z kosturem → arcynekromanta z
lewitującą księgą; lisz (96 px, lata) = król-szkielet → arcylisz czteroręki; kościany smok → dwugłowy smok grozy
(oba 128 px). Magia zielona.
| jednostka | id | atak (klatka trafienia) |
|---|---|---|
| skeleton | 80253a7e-d5f9-4aa5-b720-5457dd22938f | attack (6) |
| skeleton_elite | 267ec62d-c939-42a1-a733-9ceb8a44d6af | attack (5) |
| skeleton_archer | f4723c97-1901-4f92-bdfe-63155fd552ee | attack (6, release) |
| skeleton_archer_elite | f48800f7-74a9-43d7-8b07-3d1a7e371533 | attack3 pixminimax (3, release) |
| zombie | ab75ea8d-5b14-4a46-b9e9-2a8cd96b940d | attack3 pixminimax (5) |
| zombie_elite | d9e02929-a28a-4776-a0b7-a579e38577db | attack (6) |
| necromancer | 81ad7c2a-9ff6-4c57-bab8-e81357c936e2 | attack (5, cast) |
| necromancer_elite | 8119f0ca-4265-4178-b905-abc26862aac1 | attack (5, cast) |
| death_knight (96) | 422cbd8b-aa26-4a25-889f-6147b7b9525e | attack (4) |
| death_knight_elite (96) | 20b92994-1e80-47d0-8046-24c6011b6459 | attack (5) |
| lich (96) | 16098cf0-6b1d-474b-962e-c2f3609e8de8 | attack (6, release) |
| lich_elite (96) | 13d99527-b9dc-4d85-a082-654a013c533b | attack (6, release) |
| bone_dragon (128) | fec5f404-b61a-4f71-8391-0e15153c8eb2 (poprawiony build 59; styl = obrót smoka grozy) | attack2 pixminimax (5), idle pixminimax |
| bone_dragon_elite (128) | 467df115-ddf4-4668-bd4c-40d2caceacd9 | attack (5) |
Podgląd: `docs/style-exploration/pixellab-undead/battle_set.png`. Koszt nieumarłych: ~125 generacji.

## Demony — postacie PixelLab (build 60, 2026-12-01)
Wygląd z ankiety: chochlik ze skrzydełkami i widłami → bies z płonącą głową/torsem/rękami; miotacz z kulą ognia na
łańcuchu → przywoływacz w szacie z kulami ognia w dłoniach; byko-demon z młotem → czempion w czarnej zbroi z płonącym
młotem; demonica z biczem → arcyczarodziejka (tors okryty żarem, płonące włosy i skrzydła, ognisty bicz); czarny ogar
z płonącą grzywą → dwugłowy ogar (96 px); gargulec kamienny → obsydianowy z lawą (96 px); władca otchłani = minotaur
z ogromnym mieczem → arcywładca z ognistym biczem, ognistymi skrzydłami i płonącą głową (128 px). Ogień pomarańczowo-żółty.
| jednostka | id | atak (klatka trafienia) |
|---|---|---|
| imp | 24ca78dc-4866-4f6b-abb9-eff482cbeadc | attack3 pixminimax (3) |
| imp_elite | af08ebbc-c031-4a8d-a0e5-49b1b8ee394e | attack (5) |
| fire_hurler | 2e57abd8-67eb-41d0-a6ec-5e6a6381f470 | attack (6, release) |
| fire_hurler_elite | 51afa94c-ca2f-4c11-9e86-4ed041c3b543 | attack2 pixminimax (5, release) |
| horned_warrior | 5abd09a5-d653-4959-a09c-86d59bfaca27 | attack (5) |
| horned_warrior_elite | 877dc8dc-2806-4169-838c-f57c944715d0 | attack (5) |
| succubus | 3571a947-cb27-47e3-87ca-82bc5f60aa58 | attack (4, cast) |
| succubus_elite | 988edee8-77c9-4cd1-9877-3f285af2bfb0 | attack (3, cast) |
| hellhound (96, szablon dog) | ee8f4888-0eb2-4180-a3e9-f14bbb3120b1 | attack2 pixminimax (5) |
| hellhound_elite (96) | 133b2c31-5805-41bd-b57a-12b63b002a77 | attack2 pixminimax (5) |
| gargoyle (96) | 21f0654d-a5cb-401c-97bf-e40b0a004ec4 | attack (3) |
| gargoyle_elite (96) | 544f1a64-67fc-48f6-85cb-92d78dbcd38d | attack (5) |
| abyss_lord (128) | 3faaf238-cd19-4a7b-a471-a96223164cbd | attack2 pixminimax (4) |
| abyss_lord_elite (128) | b15efb63-9dc0-408e-b6b2-6c2e187a1ae4 | attack (4) |
Podgląd: `docs/style-exploration/pixellab-demons/battle_set.png`. Koszt demonów: ~125 generacji. Wniosek: przy
wypadach (słabe pchnięcie/ugryzienie, znikająca broń) `pixminimax` za 1 gen. zwykle naprawia ruch.

## Orki — postacie PixelLab (build 62, 2026-12-01)
Wygląd z ankiety: goblin z nożem i tarczką → hobgoblin w hełmie i kolczudze z mieczem; ork z toporem i tarczą →
berserker z nagim torsem w czerwonej farbie i dwoma toporami; miotacz z pasem toporków → łowca głów w masce z czaszki
z trofeami; stary szaman z kosturem-czaszką → wielki szaman z porożem i totemem; ork z włócznią na szarym wilku (96)
→ ork z toporem na czarnym wargu w zbroi; leśny troll z maczugą z pnia (128) → troll wojenny w płytach z kolczastym
młotem; ork z włócznią na zielonej wiwernie (128) → pan wiwern na czerwonej opancerzonej wiwernie. Skóra zielona, barwy czerwone.
Id, ataki i klatki trafień: `tools/pixellab_units.tsv` (pan wiwern: idle = `idle2`). Podgląd:
`docs/style-exploration/pixellab-orcs/battle_set.png`. Koszt orków: ~125 generacji.

## Leśne elfy — postacie PixelLab (build 63, 2026-12-01)
Wygląd z ankiety: driada z kory, włosy z liści, sukienka z pnączy, pazury-gałązki → starsza driada w jesiennych
liściach z koroną kwiatów, kolcami z kory i świecącymi żyłkami soku; łowczyni z rudą kitą w skórzanej zbroi z łukiem
z rogu → mistrzyni łuku w zielono-złotej zbroi z liści z łukiem z żywego drewna; tancerz z dwoma liściastymi ostrzami
i kasztanowym warkoczem → mistrz ostrzy ze złotozieloną poświatą i szarfą z czerwonych liści; druid z porożem i
kosturem z żywego drewna → starszy druid z porożem-koroną z kwiatami i kosturem-drzewkiem ze świecącymi owocami;
elf z włócznią na brązowym jeleniu (96) → władca na białym jeleniu z glewią; ent-dąb (128) → prastary ent ze
srebrną korą, jesienną koroną i runami; zielony liściasty smok (128) → prastary z grzywą z mchu, porożem, jesiennymi
skrzydłami i zarodnikami. Barwy: zieleń + złoto + jesienna czerwień, magia złotozielona.
Id, ataki i klatki trafień: `tools/pixellab_units.tsv`. Enty: atak `attack2` pixminimax (v3 zamieniał koronę w ogień
albo dorabiał rogi); driada i jeźdźcy na jeleniach też `attack2` pixminimax. Podgląd:
`docs/style-exploration/pixellab-elves/battle_set.png`. Koszt elfów: ~135 generacji.


## Krasnoludy — postacie PixelLab (build 64, 2026-12-01)
Wygląd z ankiety: rudobrody górnik w skórzanej czapce ze świeczką z kilofem → brygadzista w okutym hełmie z latarnią,
w kaftanie z ćwiekami, z dwuręcznym kilofem; siwobrody strzelec w czerwonej tunice i hełmie z rondem z rusznicą →
snajper z goglami, bandolierem i długim karabinem z lunetą; żelazna tarcza = krasnolud za wysoką tarczą z włócznią
→ falanga z pawężą z kolcami i halabardą; młody kowal run z obcęgami i rozżarzonym metalem → mistrz z kowadłem na
łańcuchach na plecach i płonącym młotem; jeździec z młotem na kudłatym baranie (96) → rycerz z kopią na baranie w
żelaznej masce; mały żyrokopter (96) → bojowy dwuwirnikowy ze strzelcem; parowy wóz wojenny na 6 kołach (128) →
runiczny moloch. Barwy: stal + mosiądz + czerwień, runy złoto-pomarańczowe.
Id, ataki i klatki trafień: `tools/pixellab_units.tsv`. Czołgi: `attack2` pixminimax (v3 strzelał w 1. klatce i
zmieniał wygląd ulepszonego); snajper i żelazna tarcza też `attack2` pixminimax (v3: błysk zza głowy, tarcza zmieniała
kształt). Podgląd: `docs/style-exploration/pixellab-dwarves/battle_set.png`. Koszt krasnoludów: ~160 generacji.
**Wszystkie 6 ras są już z PixelLab.**



## Burzoskrzydli — postacie PixelLab (build 66, 2026-12-01, pierwsza nowa rasa)
Wygląd z ankiety (mieszanka ptaków, błękit + złoto): jaskółka z oszczepem → harcownik ze złotymi okuciami i dwoma
oszczepami; sokół z długim łukiem → złoty łuk, iskrzące strzały; kruk-gromnik z berłem burzy → pan burzy z koroną
z iskier; płomykówka z prostą laską → arcyszaman burzy (śnieżny puchacz, złota maska, płaszcz z błękitnych piór,
laska z kulą wiatru); dzierzba/sikora z lancą na dzierzbówcu (96) → rycerz w płytach na opancerzonym dzierzbówcu;
bielik w złotym hełmie (128) → orzeł gromu (granat + świecące żyłki-błyskawice); feniks powietrza (128,
biało-błękitny, długi ogon ze wstęg) → feniks burzy (granat + złoto, ogon zakończony piorunami). Idle: „hovering,
wings flapping slowly”. Id, ataki i klatki trafień: `tools/pixellab_units.tsv` (szaman: `attack2` pixminimax — v3
zmieniał laskę). Podgląd: `docs/style-exploration/pixellab-stormwings/battle_set.png`.
Budynki miasta (17) i wioska też z PixelLab (`create_map_object` 96×96, high top-down, selective outline;
`tools/pixellab_buildings.tsv` → `tools/pixellab_castle.py --buildings` → `assets/pixellab/building_<b>_<rasa>/`;
`KilnFrames.building_base` szuka najpierw tam). Zgoda właściciela na budynki/wioski nowych ras w PixelLab (2026-12-01).
Koszt rasy: ~150 generacji (jednostki) + ~20 (budynki).


## Lud Przypływu — postacie PixelLab (build 67, 2026-12-01)
Wygląd z ankiety (turkus + niebieski + zielone wodorosty): rybolud-okoń z trójzębem i tarczą z muszli → koralowy
pancerz, złoty trójząb; żabolud z oszczepami z kłów narwala → harpunnik (kaptur z płetwy, lina u pasa — pierwsza
wersja z opaską przypominała Żółwie Ninja); krab: pierwsza wersja „zbyt infantylna” (oczy na słupkach) → **groźny
krab-weteran** (kanciasty, kolczasty, bordo) → czempion w muszli-zbroi z koralowym toporem; syrena-kapłanka z laską
z perłą → arcykapłanka-meduza; rybolud z harpunem na rekinie z łapami (96) → rycerz na rekinie młocie; morska hydra
3 głowy (128) → prastara 5 głów z koralem; lewiatan (128): pierwsza wersja wyszła pionowym wielorybem — dobra jest
**wężowata** (seed 12, „lying low, coiled in S-curves, horizontal”) → pradawny z rafą na grzbiecie.
Id, ataki i klatki trafień: `tools/pixellab_units.tsv`. `attack2` pixminimax: krab-elita, obie hydry, pradawny
lewiatan (v3 prawie się nie ruszały). Podgląd: `docs/style-exploration/pixellab-tidefolk/battle_set.png`.
Budynki (17) + wioska: `tools/pixellab_buildings.tsv` (rynek, kopalnia, biblioteka, port powtórzone z „a single
compact … building … on a small round base” — bez tego wychodziły rozsypane rekwizyty albo wnętrze).
Koszt rasy: ~165 generacji (jednostki) + ~25 (budynki).

## Pryzmaci — postacie PixelLab (build 69, 2026-12-01)
Wygląd z ankiety (fiolet + róż + tęczowe odblaski, szarofioletowa skóra, złoto): szermierz z ostrzami z przedramion,
miotacz odłamków (kolce na plecach jak jeżozwierz), halabardnik w kwarcu → ametyst, pryzmatyk z laską-pryzmatem,
jeździec na kryształowym nosorożcu (96), geodowy pełzacz (128, kamienny „pająk” na 4 nogach) → skorpion, kryształowy
kolos (128) strzelający promieniem z piersi. Poprawki właściciela: elita nosorożca pierwsza „jak z parady równości”
(tęczowa) → ciemny kamień + ametyst + złoto, bez tęczy (seed 12); skorpion pierwszy „zwykły” → golem ze skał z
wystającymi kryształami (seed 12, 176 px klatka). `attack2` pixminimax: nosorożec. Id: `tools/pixellab_units.tsv`;
budynki: `tools/pixellab_buildings.tsv`. Koszt rasy ~200 generacji.

## Bohaterowie — PixelLab (build 68, 2026-12-01)
Jeden bohater na rasę, 64 px (jak jednostki, ale bogatsi: korona, peleryna), `idle` 6 + `cast` 8 klatek, id w
`tools/pixellab_units.tsv` (`hero_<rasa>` → `assets/pixellab/hero_<rasa>_battle/`). `HeroArt.base` bierze najpierw
PixelLab, potem stary SpriteKiln (`assets/spritekiln/hero_<rasa>` — do usunięcia po akceptacji). Wygląd: stare rasy
te same koncepcje (król-paladyn, wódz-szaman orków, król-lisz, arcydruid z porożem, władca demonów z płonącym
mieczem, król krasnoludów z młotem run); Burzoskrzydli — orzeł-władca burzy z włócznią-piorunem; Lud Przypływu —
królowa syren z laską z muszlą. Test `test_every_race_has_a_hero` (grafika PixelLab, tytuł, imiona).

## Ikona gry (build 68)
`create_image_pro` 128×128 (4 kandydatki; właściciel: błękitne niebo z chmurami, korona na środku nad zamkiem).
Źródło `assets/ui/icon/icon_source_95.png` (przycięte z ramki), `icon.png` 512 (ikona projektu), Android:
`icon_192.png` + adaptacyjna `adaptive_background_432.png` (obraz zmniejszony ×3 z powieleniem brzegów, żeby korona
mieściła się w okrągłej masce) i pusta `adaptive_foreground_432.png` (`export_presets.cfg` → `launcher_icons/*`).
