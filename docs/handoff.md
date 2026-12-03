# Przekazanie sesji (handoff)

Aktualizuj na końcu każdego dużego zadania (zasada 11 w CLAUDE.md). **Krótko** — szczegóły techniczne buildów idą do
`docs/history.md` (czytaj tylko potrzebną sekcję, grep). Ostatnia aktualizacja: build 70 (2026-12-02).

## Stan gry (build 45) — gdzie czego szukać
- Kampania `scripts/core/world/` (mapa, ekonomia, armie, dyplomacja, wydarzenia, tygodnie/najazdy, zapisy w slotach),
  bitwy `scripts/core/battle/` (masowe, AI, teren, oblężenia z wyłomami i machinami, czary bohaterów), bitwy morskie
  (`docs/naval.md`). 6 ras × 7 jednostek + elita (`docs/units.md`), perki ras (`data/perks.json`), bohaterowie +
  księga czarów, technologie etapy 1–4 (`data/techs.json`, `research.gd`, budynki z etapu 2, ulepszenia widoczne w
  bitwie i ikonki; etap 4: drogi, wieże strażnicze, karawany `caravans.gd`, szpiedzy `spies.gd`). Decyzje projektowe: `docs/game-design.md` (szukaj sekcji, nie czytaj całości).
- Szczegóły każdego systemu i buildu: `docs/history.md`. Testy: ~200 w `tests/` + e2e w `tools/check.sh`.

## Jak pracuje właściciel (ważne)
- Pisze po polsku, odpowiadaj po polsku. Lubi ankiety (`AskUserQuestion`) przy decyzjach — np. po jednym pytaniu na
  jednostkę nowej rasy, 2 ankiety po 4 pytania.
- Po każdej większej funkcji: `tools/check.sh` → commit → `tools/release.sh "PL" "EN"` → poczekaj na Actions →
  PR + merge do main → branch od nowa. Ma ogólną zgodę na wydania.
- Testuje na telefonie (Samsung Galaxy S25 Ultra). Prosi o zgłaszanie błędów od razu — zawsze dopytaj, co sprawdzić.
- Hook w sesji wymaga, żeby repo było czyste przed końcem tury (commituj też pliki agentów w trakcie pracy, „WIP”).
## Sprawdzone procedury

**Wydanie i scalenie** (branch roboczy z instrukcji sesji, tu przykładowo `$B`):
```bash
tools/check.sh
tools/release.sh "notatki PL" "notes EN"     # podbija build, commit "Release build N", push → Actions publikuje
for i in $(seq 1 40); do r=$(gh api "repos/slota145/Fantasy-kingdom-android/actions/runs?per_page=3" \
  --jq '.workflow_runs[] | select(.display_title|startswith("Release build N")) | "\(.status) \(.conclusion)"' | head -1)
  case "$r" in completed*) echo "$r"; break;; esac; sleep 15; done
N=$(gh api -X POST repos/slota145/Fantasy-kingdom-android/pulls -f title="..." -f head=$B -f base=main -F body=@pr.md --jq .number)
gh api -X PUT repos/slota145/Fantasy-kingdom-android/pulls/$N/merge -f merge_method=merge
git fetch origin main && git checkout -B $B origin/main && git push --force-with-lease origin $B
```
Opis PR kończy się linią z robotem i linkiem do sesji (z przypomnienia systemowego), commity — `Co-Authored-By`.

**Nowa rasa / grafiki:** `docs/art-briefs/README.md` (briefy + pułapki). 3 agenci `character-modeler` równolegle,
potem elita (1 agent na rasę), po każdym raporcie commit. Potem: dane (`units.json`, `races.json`, tłumaczenia,
armia testowa w `scenes/battle/battle.gd`, armia w `tools/battle_ai_duel.gd`), testy, balans, zrzuty.

**Balans:** cała macierz ras `tools/race_matrix.sh 30` (~2 min); pojedyncza para `tools/battle_ai_duel.gd -- 1 1 30 rasaA:rasaB` (armie ~1200 złota; `rasa+` = elita za te same
pieniądze); licz `grep -c winner=0`. Wynik skacze przy małych zmianach (prawo kwadratów) — szukaj progu i bierz
środek. Mnożniki elity: `tools/elite_mult.py` (hp/obrażenia z bazy × mnożnik rasy, pancerz +1).

**Zrzuty:** `tools/shot_battle.gd -- /tmp/b 400 [--auto] [--terrain forest] [--siege]`, `tools/shot_city.gd -- /tmp/c [rasa]`,
`tools/screenshot.gd ... --campaign [--event KEY] [--no-fog] [--ai 5] [--capital N] [--terrain T] [--river N] [--zoom Z]` (N = frakcja, kamera na jej stolicy). Zawsze obejrzyj PNG.
## Uwagi techniczne (łatwo się potknąć)
- Godot 4.7: tablice Packed* są współdzielone przez referencję (kopiuj `.duplicate()`); `Array.shuffle()` nie jest
  deterministyczne — używaj rng kampanii.
- Control (np. ColorRect tła) połyka dotyk — świat gry: `mouse_filter = IGNORE`.
- Bufory MultiMesh wgrywane surowo — ustaw `custom_aabb` (inaczej Godot odcina instancje).
- Atlas bitwy zawiera tylko jednostki z danej bitwy, w 3 kolumnach (limit tekstur 8192/4096 px na telefonach).
- Pancerz odejmuje się od każdego ciosu — szybkie słabe ciosy słabo działają na pancernych.
- Skrypt GDScript z błędem uruchomiony przez `-s` nie kończy się (wisi) — przy „zawieszeniu” sprawdź wyjście.
## Stan bieżący i następne kroki
- **Build 72: księga czarów jako książka** (PixelLab): `SpellBook` (`scripts/ui/spell_book.gd`) — otwarta księga
  4×, 3 czary na stronę, strzałki/przesunięcie palcem; w bitwie (wybór na pasek) i w karcie bohatera (przycisk
  z ikoną księgi → nauka). 42 ikony `assets/ui/spells/`, efekty `assets/vfx/spell_*` (darmowy VFX workbench:
  presety + „wybuch korzeni” właściciela; szare, barwione kolorem czaru; `BattleView.SPELL_VFX`). Wszystko
  odtwarza `tools/pixellab_spellbook.py`. Bez nowych efektów zostały: chain, wall, rain (rysowane kodem).
- **Build 70: wydajność dużych bitew** (zgłoszenie: armia ~1500 nieumarłych vs elfy w lesie z rzeką, na telefonie
  „sim 150 ms”). Siatka per drużyna + bbox w `_nearest_enemy_of`, leczący/nekromanci nie szukają co tick, tańsze
  `BattleRenderData` — ~2200 jedn. 28 → 17 ms/tick na PC (`docs/battle-prototype.md` „Optymalizacje”, nowe narzędzie
  `tools/bench_battle.gd`). Do sprawdzenia na telefonie: ile teraz pokazuje „sim … ms” w podobnej bitwie. Jeśli dalej
  za wolno: GDExtension (C++) albo tick 15 Hz / rzadsza separacja (zmienia odczucie walki — decyzja właściciela).
- **Build 52**: całe UI w stylu drewno + złoto (PixelLab, `UiTheme`) i pikselowy font Jersey 15 (`docs/history.md`
  „Build 52”) — do oceny na telefonie: czytelność fontu, ramki na różnych proporcjach ekranu.
- **Build 55:** decyzja właściciela — **wszystkie rasy przechodzą na PixelLab, rasa po rasie**. Gotowe: Światło
  (14 jednostek, `docs/pixellab-units.md` — procedura + id postaci). Szyki rzadsze (`BattleSim.FORMATION_GAP` 2.3 → 2.9
  promienia; balans bez zmian w granicach szumu). Poprawka: jednostki nie ścinają rogu do wody przy brodzie.
  Do oceny na telefonie: wygląd Światła, odstępy w szyku.
- **Build 69:** **Pryzmaci grywalni** (`docs/units.md` „Pryzmaci”, `docs/races-v2.md`): 14 jednostek PixelLab
  (elita nosorożca i skorpion przerobione po uwagach — bez „tęczowej parady”, skorpion skalno-kryształowy), perk
  bitwy odbicie 17% pocisków/promieni/czarów (`BattleSim._ranged_src`), promień pryzmatyka na 3/5 celów
  (`prism_beams`), perk mapy kopalnie kryształów (+złoto/mana z gór i wzgórz, armie −1 krok), 2 techy, 4 czary,
  2 perki bohatera, bohater, 17 budynków + wioska. **Lud Przypływu wchodzi na akweny** (uwaga właściciela: marsz po
  dnie był nieczytelny): armia na wybrzeżu podświetla akweny, wchodzi jako „głęboka” flota (`Campaign.dive`,
  `is_deep`), idzie 2 akweny/turę, ląduje, atakuje okręty (auto), okręty jej nie widzą jako celu. Do oceny na
  telefonie: wygląd Pryzmatów, promienie, czytelność wchodzenia w morze. Bohaterowie i ikona z build 68 zaakceptowane
  → można usunąć stare `assets/spritekiln/hero_*` (jeszcze nie usunięte). **Następnie:** kolejna nowa rasa z
  `docs/races-v2.md` (Smocza Dynastia / Wieczna Zima / Pajęcze Gniazdo — zapytaj którą; ankieta zasad i wyglądu).
- **Build 68 (nowy APK):** bohaterowie z PixelLab dla 8 ras (portrety, mapa) i nowa ikona gry (błękitne niebo,
  korona nad zamkiem). Do oceny na telefonie: ikona w launcherze (okrągła maska), portrety bohaterów; po akceptacji
  usunąć stare `assets/spritekiln/hero_*`.
- **Build 67:** **Lud Przypływu grywalny** (`docs/units.md`, `docs/history.md` „Build 67”): 14 jednostek PixelLab,
  marsz po dnie (armie idą wzdłuż wybrzeży akwenu bez okrętów), pływanie przez rzeki/stawy + mokra siła, hydry
  wielogłowe, czary, budynki. Burzoskrzydli zaakceptowani. Do oceny na telefonie: wygląd jednostek (krab po poprawce,
  lewiatan), czytelność pływania w rzece, marsz po dnie na mapie (czy ścieżki przez morze są czytelne), budynki.
  **Następnie: Pryzmaci** (ankieta zasad i wyglądu, lista kontrolna `docs/races-v2.md`). Otwarte: czy Lud Przypływu
  powinien walczyć na morzu (teraz brak okrętów; obcą flotę mogą ominąć dnem), balans par (orki/demony ich biją).
- **Build 66:** **Burzoskrzydli grywalni** (pierwsza nowa rasa, `docs/units.md`, `docs/history.md` „Build 66”):
  14 jednostek PixelLab, niski/wysoki lot, piorun łańcuchowy, podmuch szamana, lot nad mapą, czary, budynki.
  Lista kontrolna nowej rasy: `docs/races-v2.md`. Do oceny na telefonie: wygląd i czytelność ptaków w bitwie,
  latanie nad murami/rzekami, pioruny, ruch na mapie, budynki miasta. Elfy, krasnoludy, nowe stolice — zaakceptowane
  (stare eksporty usunięte). **Następnie: Lud Przypływu** (ankieta zasad i wyglądu jak przy Burzoskrzydlich).
  Otwarte: okręty Burzoskrzydlich (teraz brak — czy potrzebne?), balans par (Światło/nieumarli wygrywają z nimi).
- **Build 65:** plan 6 nowych, oryginalnych ras (`docs/races-v2.md`, feedback testera: obecne rasy generyczne) —
  na ekranie nowej gry jako „wkrótce” (2. rząd kafli); nowe stolice z PixelLab dla wszystkich 12 ras. **Następnie:
  Burzoskrzydli** (pierwsza nowa rasa; ankieta wyglądu jednostek, potem PixelLab jak w `docs/pixellab-units.md`).
- **Build 64:** krasnoludy z PixelLab (14 jednostek, wygląd z ankiety; podgląd
  `docs/style-exploration/pixellab-dwarves/battle_set.png`) — **wszystkie rasy są już z PixelLab**. Do oceny na
  telefonie: elfy i krasnoludy; po akceptacji usunąć ich stare eksporty SpriteKiln (`assets/spritekiln/<unit>_battle`,
  zostają machiny oblężnicze catapult/ram). Potem: wybór kolejnego dużego tematu z właścicielem (lista niżej).
- **Build 63:** leśne elfy z PixelLab (14 jednostek, wygląd z ankiety; podgląd
  `docs/style-exploration/pixellab-elves/battle_set.png`) — do oceny na telefonie. Demony i orki zaakceptowane, ich
  stare eksporty SpriteKiln usunięte. **Następnie: krasnoludy** (ostatnia rasa; ankieta wyglądu przed generacją),
  potem usunąć stare eksporty elfów po akceptacji.
- **Build 61–62:** cień/pivot jednostek PixelLab pod stopami (`tools/pixellab_units.tsv` + `tools/pixellab_regen.sh`);
  orki z PixelLab (podgląd `docs/style-exploration/pixellab-orcs/battle_set.png`) — do oceny na telefonie.
  Zostały: leśne elfy, krasnoludy (ankieta wyglądu przed generacją).
- **Build 60:** demony z PixelLab (14 jednostek, wygląd z ankiety, `docs/pixellab-units.md`; podgląd
  `docs/style-exploration/pixellab-demons/battle_set.png`) — do oceny na telefonie. Światło i nieumarli zaakceptowane,
  ich stare eksporty SpriteKiln usunięte. **Następnie: kolejna rasa** (zostały orki, elfy, krasnoludy; ankieta wyglądu).
- **Build 58–59:** nieumarli z PixelLab (59: nowy zwykły kościany smok) (14 jednostek, wygląd z ankiety; lisz 96 px, smoki 128 px; podgląd
  `docs/style-exploration/pixellab-undead/battle_set.png`). Do oceny na telefonie. **Następnie: kolejna rasa** (zapytaj
  którą; przed generacją ankieta z propozycjami wyglądu), stare eksporty SpriteKiln usunąć po akceptacji.
- **Build 53**: dźwięk i muzyka z PixelLab (Tier 2) — `docs/audio.md`. Do oceny na telefonie: głośności (trim
  `volume_db` w `data/audio.json`), wrzawa bitwy, klikanie przycisków, pętle muzyki (czy szew niesłyszalny), suwaki
  „Dźwięk” w menu. Muzyka: take 1 z dwóch — ID drugich wersji w `tools/audio_sources.tsv`.
- Build 52 (UI drewno + złoto, font Jersey 15) — właściciel: „super”.
- **Build 50**: animowane menu główne z grafik PixelLab (`docs/history.md` „Build 50”) — do oceny na telefonie.
- **Build 48**: kreator nowej gry w 3 krokach (suwaki), 6 scenariuszy, wybór miejsca startu, 12 nowych
  modyfikatorów — do sprawdzenia na telefonie: wygoda suwaków i kafli, każdy scenariusz (zwłaszcza balans: Ostatnia
  twierdza, Imperium upadłe, siła fal Inwazji, 10 tur Króla góry). Szczegóły: `docs/history.md` „Build 48”.
- **Build 47**: mapy do 550 prowincji (Gigantyczna/Kolosalna/Epicka) i do 15 przeciwników — do sprawdzenia na
  telefonie: czas generowania i płynność dużej mapy (sufit tekstur 4096 px, `docs/history.md` „Build 47”).
- Build 46 (UI z ikonami — `UiKit`, `assets/ui/icons/`; kręte drogi z wozami; wybór rasy zamkami) — do
  sprawdzenia na telefonie: czytelność ikon i podpisów pod kwadratami, kafelki armii, portret bohatera, ekran miasta,
  drogi i wozy (płynność na S25), wybór rasy. Szczegóły: `docs/history.md` „Build 46”.
- **Dalsze upiększanie UI** (kierunek właściciela: mniej tekstu, więcej ikon): zostały tekstowe — raport tury,
  okna przed bitwą/po bitwie, wydarzenia, dyplomacja, ekran bohatera/badania, menu główne. `UiKit` gotowy do użycia.
- Balans etapu 4 (koszty, szanse szpiegów, złoto karawan) na oko — do korekty po uwagach.
- **Otwarte pytanie:** czy pełna gałąź wojskowa (+45% siły armii, `docs/units.md` „Technologie w bitwie”) nie jest za mocna.
- Znane braki z wcześniejszych etapów (AI morskie, wpływ rzek na grę, itp.): `docs/history.md`.
- Otwarte decyzje / duże tematy do wyboru z właścicielem: warunki zwycięstwa/tryby, licencja (open source?),
  dalszy dźwięk (PixelLab Tier 2, ~4750 gen. do 2026-12-30): muzyka per rasa, ambient mapy, głosy jednostek.

## Oszczędzanie tokenów (polecenie właściciela 2026-11-30)
- Nie czytaj całych dużych plików (`game-design.md`, `history.md`, `units.md`) — `grep -n` i czytaj fragment.
- Pojedynki AI/balans uruchamiaj jednym poleceniem w tle i czekaj **jednym** długim Monitorem (każde
  powiadomienie = nowa tura = koszt całego kontekstu). Mniej partii (8–12), mniej wariantów naraz.
- Zrzuty ekranu: tylko te, które trzeba obejrzeć (każdy obraz ~1,5k tokenów); zmniejszaj/przycinaj PNG.
- Po dużym zadaniu: handoff + nowa sesja (zasada 11).

## Prompt startowy dla nowej sesji
> Cześć! Kontynuujemy Fantasy Kingdom. Przeczytaj CLAUDE.md i docs/handoff.md. Pryzmaci i wchodzenie Ludu Przypływu
> na akweny weszły w build 69 — zapytaj o ocenę na telefonie. Potem kolejna nowa rasa z docs/races-v2.md (zapytaj
> którą; ankieta zasad i wyglądu jednostek, lista kontrolna w races-v2.md).
