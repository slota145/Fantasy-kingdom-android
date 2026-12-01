# Jednostki bitewne z PixelLab (decyzja właściciela 2026-11-30)

Wszystkie rasy przechodzą ze SpriteKiln na PixelLab, **po kolei, rasa po rasie**. Gotowe: **Światło** (build 55), **nieumarli** (build 58).
Kolejność dalej: do ustalenia z właścicielem (orki, elfy, demony, krasnoludy). Przed generacją: ankieta z propozycjami wyglądu (właściciel tego chce).
Stare eksporty SpriteKiln zostają w `assets/spritekiln/` (powrót = zmiana `sheet` w `data/units.json`) — do
usunięcia, gdy właściciel zaakceptuje nowe grafiki.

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
