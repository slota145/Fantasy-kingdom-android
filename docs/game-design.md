# Fantasy Kingdom — dokument projektowy (szkic)

> Żywy dokument. Decyzje oznaczone **[DO USTALENIA]** czekają na właściciela projektu — agenci nie rozstrzygają ich sami.
> Sekcje „Propozycja” to rekomendacje agenta — obowiązują dopiero po akceptacji właściciela.

## Wizja (ustalone 2026-11-28)

Strategia fantasy na Androida (później PC) łącząca:
- **turową mapę strategiczną** — rozwój królestwa wybraną rasą, podbój, ekonomia (inspiracja: Total War, Heroes of Might and Magic),
- **bitwy w czasie rzeczywistym** z dużą liczbą jednostek, rozgrywane **automatycznie lub półautomatycznie** —
  gracz rzuca czary i używa umiejętności (inspiracja: Hero's Hour).
- **Proceduralnie generowana mapa.**
- **Wybór rasy** na starcie; każda rasa rozwija królestwo po swojemu.

Inspiracje mechaniczne, nie wizualne/treściowe — nie kopiujemy nazw, jednostek ani grafik tych gier.

## Platformy

- Android (główna): landscape, sterowanie dotykiem, możliwość przerwania gry w dowolnym momencie (autozapis).
- PC (później): ten sam kod, mysz + klawiatura.

## Rasy

Planowane na pewno: ludzie, królestwo anielskie, demony, leśne elfy, krasnoludy, orkowie, nieumarli.
Rozważane: wodne królestwo, magiczne królestwo.

**Propozycja (do akceptacji):**
- Połączyć ludzi i anioły w jedną rasę „Królestwo Światła”: piechota/łucznicy/rycerze + elitarne jednostki anielskie.
  Naturalny przeciwnik dla demonów.
- Wodne królestwo — zostawić, ale z unikalną mechaniką (premie na wybrzeżu/rzekach, ruch po wodzie), inaczej to tylko „niebiescy ludzie”.
- Magiczne królestwo — ryzyko pokrycia się z elfami i nieumarłymi; jeśli zostaje, to jako rasa „konstruktów” (golemy, gargulce, magowie).
- Każda rasa ma 1–2 **unikalne mechaniki**, np.: nieumarli wskrzeszają poległych po bitwie, demony korumpują prowincje,
  elfy mają premie w lasach, krasnoludy kopalnie i obronę, orkowie szał/morale, Światło — leczenie i morale.
- **MVP: 2 rasy** (np. Królestwo Światła vs. Orkowie albo Nieumarli), kolejne dodawane po ustabilizowaniu systemów.

## Mapa strategiczna

**[DO USTALENIA] prowincje czy heksy.**

**Propozycja: prowincje** (komórki Voronoi na proceduralnym terenie): duże cele dotykowe na telefonie, mniej i ważniejsze decyzje,
prostsze AI, łatwy autozapis; pod spodem może być siatka kafli tylko do rysowania terenu.
Heksy (jak Cywilizacja) dają więcej taktyki ruchu, ale małe pola na telefonie i dużo trudniejsze AI.

## Bitwy

- Czas rzeczywisty, automatyczne/półautomatyczne, czary i umiejętności gracza.
- **Propozycja techniczna:** symulacja bitwy jako czysta logika danych w `scripts/core/` (tablice jednostek, stały krok czasu,
  deterministyczna z seeda), widok tylko ją rysuje. Daje: setki jednostek bez setek węzłów, auto-rozstrzyganie
  bez oglądania, testy, powtórki. Jednostki w **oddziałach** (regimentach) — AI na poziomie oddziału, rysowanie per żołnierz.
- **Ryzyko nr 1 (sprawdzić prototypem przed resztą):** wydajność dużych bitew na telefonie oraz czytelność —
  postać 44 px przy wielu jednostkach na ekranie 1280×720; możliwe oddalenie kamery w bitwie albo osobna, mniejsza
  wersja sprite'ów bitewnych.

## Założenia startowe (szkielet w kodzie)

- Zasoby: złoto, drewno, kamień, żywność, mana (`GameState.RESOURCE_KEYS`) — robocze.
- Języki: **polski i angielski** — wybór przy pierwszym uruchomieniu, zmiana w menu głównym. ✅ zrobione
- Styl graficzny: jasny, bajkowy pixel art, stylizowane proporcje, postacie ~44 px (klatka 64 px), 8 kierunków. ✅ zatwierdzone (`docs/style-exploration/`)

## Decyzje właściciela (2026-11-28)

- **Mapa: prowincje** (proceduralne). Proste stawianie budynków i ulepszanie prowincji.
- **Ludzie + anioły = jedna rasa.** Pozostałe planowane: demony, leśne elfy, krasnoludy, orkowie, nieumarli; rozważane: wodne i magiczne królestwo.
- **Bitwy: na razie tylko czary** gracza; proste rozkazy oddziałom może w przyszłości.
- **Wielkość bitwy: ustalić sufit prototypem**, optymalizować ile się da. Dopuszczalne uproszczenie animacji w bitwie:
  zamiast chodu podskakiwanie sprite'a, 2 kierunki (lewo/prawo), tylko animacja ataku (+ machanie skrzydłami u skrzydlatych).
- **Zasoby: zostaje 5** (złoto, drewno, kamień, żywność, mana), możliwa korekta później.
- **Długa rozgrywka** z ekranem ustawień nowej gry: liczba prowincji, liczba graczy AI, ich agresja i trudność,
  typ mapy (wyspy, liczba kontynentów itd.), modyfikatory urozmaicające rozgrywkę.
- **Dyplomacja: tak. Mgła wojny: przełącznik w opcjach. Wydarzenia losowe: tak.**
- **Gra darmowa**; rozważane open source (licencja do ustalenia).

## Ulepszanie jednostek (pomysł właściciela, 2026-11-28 — zaplanowane PO dodaniu wszystkich ras)

Jak w Heroes: jednostka dostaje ulepszoną wersję — potężniejszy wygląd, lepsze statystyki, w przyszłości nowe
umiejętności. Wprowadzamy dopiero po dodaniu wszystkich ras (balans raz, na pełnym składzie).
- Już teraz: przy projektowaniu każdej nowej rasy zapisujemy w `brief` specu SpriteKiln pomysł na wygląd ulepszonej
  wersji (bez grafik i kodu), żeby rasa była od początku spójna.
- Technicznie: osobny wpis w `data/units.json` z `upgrade_of`; grafika = kopia specu z wariantem (zbroja, kolory,
  dodatki — ten sam szkielet i animacje); umiejętności z istniejącego zestawu (szarża, leczenie, latanie, regeneracja...).
- **Ustalone (właściciel):** ulepsza się po **ulepszeniu budynku**, **jeden poziom**, **istniejące oddziały też**
  (za różnicę ceny). Zrobione w buildzie 21 — opis w `docs/units.md`.

## Plan (pomysły właściciela, 2026-11-28)

Kolejność zaproponowana przez agenta (do potwierdzenia przez właściciela):
1. ~~Krasnoludy~~ — zrobione (build 22).
2. ~~**Wygląd ras na mapie i w mieście**~~ — zrobione (build 23–25): każda rasa własny zamek i wioska na mapie (12 znaczników), potem własne
   grafiki budynków w mieście (6 × 9).
3. ~~**Większe, ozdobione prowincje**~~ — zrobione (build 27): ozdoby zależne od terenu (drzewa, szczyty gór, wydmy, trzciny) jako jeden
   MultiMesh sortowany po y, rzeki wzdłuż granic (najpierw ozdoba, później może koszt ruchu). Zmierzyć wydajność.
4. **Żegluga:** ustalone 2026-11-29 — flota na akwenach, port, 3 typy okrętów na rasę, bitwy morskie w czasie
   rzeczywistym (ostrzał + abordaż), zostają tylko krótkie cieśniny. Szczegóły i etapy: `docs/naval.md`.
5. **Unikalne perki ras** — ustalone 2026-11-29 (ankieta): każda rasa ma **2 stałe perki: 1 na mapie + 1 w bitwie**,
   wyraziste; po wdrożeniu przeliczyć balans ras pojedynkami AI; opis perków przy wyborze rasy (nowa gra) i w karcie państwa.
   - **Królestwo Światła** — mapa: *Dyplomaci* (+opinia u wszystkich, tańszy handel, łatwiej o pokój i sojusz);
     bitwa: *Święta ziemia* (+2 pancerza wszystkim w obronie własnej prowincji).
   - **Orkowie** — mapa: *Łupy* (wygrana bitwa daje złoto, zdobycie prowincji = część skarbca wroga);
     bitwa: *Szał* (jednostka poniżej 50% hp zadaje +25% obrażeń).
   - **Nieumarli** — mapa: *Żniwa dusz* (pomysł właściciela): po bitwie można za manę wskrzesić część poległych
     **wrogich** jednostek; pula zależy od tego, ile jednostek wroga każdego poziomu poległo; z każdego poziomu, nie tylko
     szkielety, lepsze jednostki znacznie droższe. Bitwa: *Nieczuli* (odporni na truciznę i urok sukkuba).
   - **Elfy leśne** — mapa: *Puszcza rośnie* (pomysł właściciela): prowincje elfów dostają do swojego terenu także las,
     a w bitwie obronnej jest więcej lasu; po utracie prowincji dodatkowy las znika. Bitwa: *Bystre oko* (łucznicy
     +15% zasięgu, strzelają nad własnymi oddziałami bez kary).
   - **Demony** — mapa: *Ofiary krwi* (poświęcenie żołnierzy za manę albo złoto); bitwa: *Piekielny żar* (odporność
     na ogień, poległy demon wybucha słabym ogniem).
   - **Krasnoludy** — mapa: *Kopalnie* (góry i wzgórza +50% kamienia i złota, kopalnia tańsza); bitwa: *Upór*
     (nie cofają się, +20% hp w obronie).
   - **Wdrożone (build 37)** — `data/perks.json`, liczby strojone pojedynkami AI (`docs/units.md`). Zmiany względem
     ankiety (do potwierdzenia przez właściciela): Święta ziemia +0,5 pancerza (+2 dawało 78% wygranych w obronie);
     Szał +12% poniżej ¼ hp; Piekielny żar bez osłabienia kuli ognia (tylko brak podpalenia + wybuch); Bystre oko
     +15% zasięgu **i +10% obrażeń** (strzelanie nad swoimi nie ma kary w grze, a sam zasięg nic nie dawał); Upór
     „nie cofają się” = wróg ich nie spycha, +5% hp w domu. Ofiary krwi: 60% ceny w złocie albo 25% w manie, po 10
     żołnierzy; AI ich nie używa. Żniwa dusz: ¼ poległych wrogów każdego rodzaju, mana = cena w złocie^1,6 × 0,25
     (chłop 1, rycerz 7, anioł 175); AI wydaje do połowy many. Łupy: 25% ceny zabitych w złocie + 20% skarbca przy
     zdobyciu prowincji. Puszcza: plon lasu w prowincjach elfów (bez lasu), las w bitwie obronnej ≥ 22% pola, drzewa
     na mapie (`MapDecor` „woods”, shader chowa je poza prowincjami elfów).

## Żywsza kampania (decyzje właściciela, 2026-11-29)

Kolejność rozwoju ustalona przez właściciela: 1) żywsza kampania (ta sekcja), 2) bohaterowie + księga czarów,
3) technologie + nowe budynki.

- **Tygodnie:** 7 tur = tydzień (HUD: „Tydzień 3, dzień 5”). Co tydzień neutralne garnizony rosną **liczebnie
  i jakościowo** (od tyg. 2 strzelcy/piechota liniowa, od 4 konnica i ciężkie jednostki, od 6 elita).
  **Tempo przyrostu wybiera gracz w ustawieniach nowej gry.**
- **Rasy neutralnych:** wg terenu + ok. 25% szans na inną rasę (bagna → nieumarli, las → elfy, góry/wzgórza →
  krasnoludy, pustynia → orkowie, śnieg → demony/nieumarli, równiny → Światło).
- **Ratusz:** budynek z 4 poziomami = poziom prowincji 1–4 (MAX_LEVEL 4). Każdy poziom: +1 miejsce na budynek,
  więcej złota i plonów. Zastępuje osobną akcję „ulepsz prowincję”. **Stolica nadal mieści wszystkie budynki.**
- **Cechy prowincji** (wszystkie 4 grupy): rzadkie surowce (+handel, więcej za różne), bogactwa naturalne
  (żyzne ziemie, żyła złota, źródło magii, stary las), militarne (stadnina, naturalna twierdza, kuźnia mistrzów),
  ruiny (silniejszy garnizon + skarb) i miejsca święte (+opinia, +morale). Ikonka na mapie + opis w panelu.
- **Najazd:** atak bez przejmowania — łupy (~3 tury dochodu prowincji) + spustoszenie na 3 tury (dochód −50%),
  armia zostaje na swoim polu. Na neutralnych: łupy, garnizon osłabiony. **AI też najeżdża** (zwłaszcza orkowie).
- **Ziemia nieumarłych i demonów:** prowincje zajęte przez nieumarłych stopniowo zmieniają się w jałowe
  czarno-szare pustkowie, przez demony — w spaloną ziemię. Bez kar dla nich; inna rasa po odbiciu ma −30%
  żywności, aż ziemia się odrodzi. Pole bitwy ma pasujące podłoże.
- **Wydarzenie tygodnia:** na początku tygodnia losowa zasada na 7 tur (np. urodzaj, tydzień smoka). Pomysł
  właściciela: wydarzenie **najazdu neutralnych** na jedną prowincję gracza — blokuje jej dochód, dopóki
  wojsko najeźdźców nie zostanie pokonane.
- **Bohaterowie** (zmiana decyzji z 2026-11-28 — będą, w etapie 2): dowodzą armiami, doświadczenie, perki,
  księga czarów. Czary: wybór w księdze zatrzymuje grę, czar trafia na pasek czarów, skąd przeciąga się go na
  pole bitwy z oznaczeniem zasięgu; ładne efekty czarów.

## Bohaterowie i księga czarów (decyzje właściciela z ankiet, 2026-11-29)

- **Liczba:** limit bohaterów rośnie — start 1, +1 za Tawernę (gdziekolwiek w królestwie), +1 za Ratusz stolicy
  poz. 3 i jeszcze +1 za poz. 4 (maks. 4; stolica startuje na poz. 2). Armia bez
  bohatera działa jak dziś, ale **nie rzuca czarów** w bitwie.
- **Rekrutacja:** nowy budynek **Tawerna** — co tydzień 2–3 kandydatów do wynajęcia za złoto. Pierwszy bohater
  na start gry za darmo.
- **Jeden typ bohatera na rasę** (6 postaci); kim zostanie (wojownik / mag / dowódca), decydują wybory perków.
- **Awans:** co poziom wybór 1 z 3 losowanych perków (atak, obrona, magia, mana, ruch, ekonomia, perki rasy);
  maks. ok. poziom 10. Doświadczenie z bitew (i najazdów).
- **Porażka:** bohater ucieka ranny do stolicy na 2–3 tury, zachowuje poziom i księgę.
- **Na polu bitwy:** nie walczy — dowodzi z tyłu (portret w rogu, rzuca czary, daje bonusy perków).
- **Mana:** własna pula bohatera (rośnie z poziomem i perkami), odnawia się co turę na mapie, nie w bitwie.
  Mana królestwa przestaje zasilać czary bitewne (do nowego użycia — np. nauka czarów / czary mapy).
- **Czary:** 6 wspólnych (kula ognia, leczenie, błyskawica, spowolnienie, przyspieszenie, tarcza) + 4 w szkole
  każdej rasy = 30 czarów w 3 kręgach. Kręgi odblokowuje **Wieża magów** poz. 1–3 (pełni rolę Gildii); bohater
  uczy się czarów, stojąc w prowincji z Wieżą. Bohater ma księgę swojej rasy.
- **Rzucanie (wcześniejsza decyzja):** otwarcie księgi pauzuje bitwę → wybrany czar trafia na pasek → przeciągnięcie
  na pole z oznaczeniem zasięgu; ładne efekty.
- **Ekwipunek:** nie teraz — artefakty w osobnym, późniejszym etapie (np. z ruin i skarbów).
- **Grafiki (SpriteKiln):** figurka bohatera na mapie (zamiast sztandaru armii) + portret do UI i bitwy, po 1 na rasę.
- **AI** też ma bohaterów: wynajmuje, awansuje, uczy się i rzuca czary.

**Perki bohatera (ankieta 2026-11-29):**
- Pula awansu = 4 grupy: **Wojna** (atak, pancerz, szarża konnicy, zasięg strzelców, morale), **Magia** (mana,
  moc czarów, tańsze czary, odnowa many, czar na start bitwy), **Dowództwo** (ruch armii +1, niższe utrzymanie,
  więcej doświadczenia, wywiad we mgle), **Władanie** (gdy stoi w prowincji: złoto/plony, tańsza rekrutacja,
  szybsza budowa, opinia sąsiadów).
- Perki mają **do 3 stopni** (ponowny wybór wzmacnia, np. +10% → +20% → +30%).
- **2 perki rasy** bohatera w puli każdej rasy (losowane jak inne). Propozycja (do zatwierdzenia), stopnie I / II / III:

| Rasa | Perk | Grupa | Działanie |
|---|---|---|---|
| Światło | Paladyn | Wojna | +10 / 20 / 30% obrażeń armii przeciw nieumarłym i demonom; od I stopnia armia odporna na strach i urok |
| Światło | Pobożny | Magia | czary leczące i Wskrzeszenie −15 / 25 / 35% many, leczenie +10 / 20 / 30% |
| Orkowie | Herszt | Władanie | łupy z najazdów i zdobytych prowincji +25 / 50 / 75%; od III stopnia spustoszenie trwa +1 turę |
| Orkowie | Krwiożerczy | Wojna | perk Szał włącza się wcześniej (próg HP +10 / 20 / 30 pkt. proc.); Żądza krwi trwa +25 / 50 / 75% |
| Nieumarli | Pan grobów | Magia | wskrzeszanie (nekromanci, Powstanie zmarłych) +20 / 40 / 60% szybciej i więcej; Żniwa dusz +10 / 20 / 30% |
| Nieumarli | Lisz | Magia | każdy poległy (wróg lub swój) w bitwie daje bohaterowi 1 / 2 / 3 many — jedyna odnowa many w bitwie |
| Elfy | Strażnik puszczy | Dowództwo | I: armia w lesie niewidoczna dla wrogów na mapie; II: +1 ruch, gdy armia zaczyna turę w lesie (las i tak kosztuje 1); III: bitwa w lesie — +20% obrażeń przez pierwsze 20 s (zasadzka) |
| Elfy | Mistrz łuku | Wojna | strzelcy +10 / 20 / 30% zasięgu i +5 / 10 / 15% obrażeń |
| Demony | Pan ognia | Magia | podpalenia (perk Piekielny ogień, Ogniste piętno) +25 / 50 / 75% obrażeń; czary ogniste −10 / 20 / 30% many |
| Demony | Kusiciel | Wojna | szansa i czas uroku (sukkubusy) +25 / 50 / 75%; od III stopnia Krwawy pakt nie kosztuje HP |
| Krasnoludy | Mistrz run | Magia | osłona runiczna kowala run i czary Run trwają +30 / 60 / 90% dłużej; od III stopnia +1 pancerz osłony |
| Krasnoludy | Inżynier | Wojna | machiny (rusznice, żyrokopter, czołg parowy) +10 / 20 / 30% HP i obrażeń; brama w oblężeniu pada 2× szybciej od II stopnia |

- Siła bohatera na 10. poziomie: **wyraźnie odczuwalna — ok. +30–40% siły armii** (perki + czary); duża armia
  nadal wygrywa z małą. Mierzyć pojedynkami AI.

**Księga czarów (ankieta 2026-11-29)** — kręgi szkoły rasy 1 / 2 / 1 (krąg 3 = najsilniejszy):

| Szkoła | Krąg 1 | Krąg 2 | Krąg 3 |
|---|---|---|---|
| Wspólne (wszyscy) | Leczenie, Przyspieszenie | Kula ognia, Spowolnienie | Błyskawica (łańcuch), Tarcza (−obrażenia od pocisków) |
| Światło — Święta wiara | Błogosławieństwo (+obrażenia) | Święty krąg (strefa leczenia), Osąd (słup światła, ×2 vs nieumarli/demony) | Wskrzeszenie poległych |
| Orkowie — Szamani krwi | Żądza krwi (+szybkość i obrażenia, −pancerz) | Ryk wodza (strach), Totem wściekłości (strefa szału) | Trzęsienie ziemi |
| Nieumarli — Nekromancja | Wyssanie życia | Powstanie zmarłych, Zaraza (przenosi się) | Taniec śmierci (polegli wstają na chwilę) |
| Elfy — Mowa natury | Splątanie (korzenie) | Ostrza liści, Gaj (las na polu bitwy) | Gniew prastarych (przyzwanie entu) |
| Demony — Piekielny ogień | Ogniste piętno (wybuch przy śmierci) | Krwawy pakt, Szczelina piekieł (ściana ognia) | Deszcz siarki |
| Krasnoludy — Runy | Runa żelaza (+pancerz) | Runa gromu (pułapka), Kamienna ściana | Runa przodków (duch przodka) |

Kolejność czarów w kręgach 1–2 szkoły rasy (który jest pierwszy) — propozycja agenta, do korekty po testach.

**Etapy wdrożenia:**
Wszystkie 4 etapy zrobione (build 39, 2026-11-30); szczegóły techniczne w `docs/handoff.md`.
1. ✅ Logika bohatera (`scripts/core/world/heroes.gd`, `data/heroes.json`): Tawerna, wynajem, limit, przypisanie do
   armii, doświadczenie, poziomy, perki 1 z 3, mana, ucieczka po porażce, zapis; AI. Testy.
2. Czary: `data/spells.json` (30 czarów), `BattleSim` czyta księgę bohatera i jego manę; nowe efekty (spowolnienie,
   przyspieszenie, tarcza + szkoły ras); Wieża magów 1–3 i nauka. Auto-rozstrzyganie liczy bohatera. Testy, balans.
3. UI: Tawerna, karta bohatera (perki, księga), okno awansu, w bitwie portret + księga z pauzą + pasek + przeciąganie
   z zasięgiem, efekty czarów.
4. Grafiki: 6 figurek na mapę + 6 portretów (agenci SpriteKiln, brief w `docs/art-briefs/`).

## Technologie i nowe budynki (decyzje właściciela z ankiet, 2026-11-30)

Uwagi z telefonu do builda 39: Tawerna, księga w bitwie i balans czarów — OK; znacznik bohatera na mapie za mały
(build 41: figurka bohatera 1,0× ze złotą obwódką).

- **Zdobywanie:** nowy zasób **nauka** (punkty z budynków: Biblioteka, ulepszenie → Akademia). Co turę punkty płyną
  do wybranej technologii (jak w Civilization).
- **Drzewko:** gałęzie tematyczne wspólne dla ras (propozycja: Gospodarka, Wojsko, Magia, Żegluga/Fortyfikacje),
  każda 4–6 poziomów, + 1–2 technologie rasowe na rasę.
- **Efekty (wszystkie 4 rodzaje):** bonusy liczbowe (+% plonów, tańsze jednostki, +pancerz/obrażenia, mana, ruch),
  odblokowanie nowych budynków, nowe akcje, ulepszenia jednostek.
- **Tempo:** całe drzewko w ~40–60 tur typowej kampanii; AI bada wg charakteru rasy.
- **Nowe budynki:** Biblioteka/Akademia (nauka), Kuźnia (broń/zbroje: +obrażenia/+pancerz), Spichlerz (zapas
  żywności, wzrost) + Kopalnia (złoto/klejnoty na wzgórzach i w górach), Warsztat oblężniczy (machiny w bitwie:
  katapulta, taran — do murów).
- **Nowe akcje:** drogi (szybszy ruch, widoczne na mapie), szpiedzy (podgląd pod mgłą, sabotaż), karawany (handel
  między własnymi/sojuszniczymi miastami), zwiad/mapa świata (zasięg widzenia, wieże strażnicze).
- **Wygląd ulepszeń jednostek:** efekt w shaderze (połysk zbroi, ogień na pociskach) + ikonka w karcie jednostki,
  bez nowych sprite'ów.
- **Ekran:** osobny ekran drzewka (przycisk „Nauka” w pasku), stuknięcie = opis + „Badaj”, postęp bieżącego badania
  na pasku.

**Proponowane etapy** (każdy kończy się wydaniem):
1. Logika: zasób nauka, `data/techs.json` (gałęzie, koszty, efekty jako dane), `scripts/core/world/research.gd`
   (wybór, postęp, efekty liczbowe podpięte do `Campaign`/`BattleSim`/`AutoBattle`), Biblioteka/Akademia, AI, zapis,
   testy. Ekran drzewka + pasek postępu.
2. Nowe budynki: Kuźnia, Spichlerz, Kopalnia, Warsztat oblężniczy (machiny w bitwie oblężniczej) + grafiki 6 ras
   (agenci SpriteKiln, brief `docs/art-briefs/building-race.md`).
3. Ulepszenia jednostek z technologii (shader + ikonki), balans pojedynkami AI.
4. Nowe akcje: drogi, zwiad/wieże, karawany, szpiedzy (każda osobno, w tej kolejności — do potwierdzenia).
**Etap 4 — nowe akcje (ankieta 2026-11-30), jeden build:**
- **Drogi** (Brukowane drogi): akcja „Zbuduj drogę” we własnej prowincji (złoto + kamień, czas budowy). Ruch między
  dwiema prowincjami z drogą kosztuje połowę. Z drogi korzysta **każdy** (też wróg po zdobyciu). Na mapie: linie
  między ośrodkami prowincji.
- **Wieże strażnicze** (Oczy maga): tani budynek w prowincji, widzi 2 pierścienie sąsiadów dalej + ostrzeżenie, gdy
  wroga armia wchodzi w zasięg. Grafiki 6 ras (SpriteKiln).
- **Karawany** (Szlaki kupieckie): stały szlak między dwoma własnymi/sojuszniczymi miastami, złoto co turę zależne od
  długości i poziomów miast; wróg na trasie przerywa handel. Bez jednostki.
- **Szpiedzy** (Wywiad): agent na mapie (rekrutowany w mieście, niewidoczny dla wroga). Akcje: podgląd pod mgłą
  (prowincja + okolica + skład armii), sabotaż, kradzież złota/nauki; szansa wykrycia przy akcji.

**Lista technologii (ankieta 2026-11-30)** — 4 gałęzie × 5 poziomów × 2 technologie. Poziom N+1 odblokowuje się
po zbadaniu jednej z dwóch technologii poziomu N; drugą można dobadać później (nic nie przepada).
(e2)/(e4) = odblokowanie z etapu 2/4: w etapie 1 widoczne i badalne, opis „funkcja w przygotowaniu”; gdy etap wejdzie,
zbadane od razu działają.

| Poz. | Gospodarka | Wojsko | Magia | Żegluga i fortyfikacje |
|---|---|---|---|---|
| 1 | Pług żelazny: +15% żywności · Piły wodne: +15% drewna i kamienia | Musztra: rekrutacja −10% złota · Kowalstwo: Kuźnia (e2) | Kryształy many: +20% many · Zwoje: nauka czarów −25% | Kartografia: okręty +1 ruch · Kamieniarstwo: mury −25% kosztu |
| 2 | Pieniądz bity: +15% złota · Pismo: Akademia (ulepszenie Biblioteki) | Hartowana stal: piechota +10% obrażeń · Kolczugi: wszyscy +1 pancerz | Medytacja: bohaterowie +20% max many · Astrologia: +20% nauki | Mocne kadłuby: okręty +20% HP · Grube mury: bonus murów +30% → +45% HP |
| 3 | Spichlerze: Spichlerz (e2) · Górnictwo: Kopalnia (e2) | Logistyka: armie +1 ruch · Kwatermistrzostwo: utrzymanie −15% | Kanały mocy: czary −10% many · Oczy maga: wieże strażnicze (e4) | Stocznie: okręty −15% kosztu · Inżynieria: Warsztat oblężniczy (e2) |
| 4 | Cechy rzemieślnicze: budynki −15% kosztu · Brukowane drogi: drogi (e4) | Płonące pociski: strzelcy +15% obrażeń · Ciężka jazda: konnica +15% obrażeń, +10% HP | Zaklęte ostrza: wszyscy +5% obrażeń · Odnowa: bohater +50% regeneracji many | Abordaż: +20% siły w abordażu · Wywiad: szpiedzy (e4) |
| 5 | Bankowość: +10% wszystkich dochodów · Szlaki kupieckie: karawany (e4) | Sztuka wojny: bohaterowie +25% XP, auto-bitwy +10% · Gwardia: ulepszanie do elity −25% | Arcymagia: krąg 3 bez wymogu poziomu 3 · Źródło mocy: +2 many z każdej prowincji | Admiralicja: floty +10% siły w bitwach morskich · Twierdza: prowincja z murami −30% strat obrońców w auto-bitwie |

**Technologie rasowe** (2 na rasę: wczesna ≈ wymaga poziomu 2 swojej gałęzi, szczyt ≈ po poziomie 5):
- Światło: Święte śluby (Świątynia +2 many, leczenie kapłanów +20%) · Krucjata (+15% obrażeń przeciw nieumarłym
  i demonom, +10% przeciw reszcie).
- Orkowie: Krwawe łupy (perk Łupieżca +50% złota) · Wielka Horda (rekrutacja −20%, +1 ruch armii z bohaterem).
- Nieumarli: Plugawa ziemia (pustkowie we własnych prowincjach daje +1 many zamiast kar) · Wieczna armia (Żniwa dusz
  −30% many i 1/3 poległych zamiast 1/4).
- Elfy leśne: Ścieżki leśne (las i bagna kosztują 1 ruchu) · Pieśń Puszczy (regeneracja z lasu wszędzie, połowa siły).
- Demony: Pakty krwi (Ofiara krwi 75% złota / 35% many) · Brama Otchłani (raz na 5 tur darmowy oddział w stolicy).
- Krasnoludy: Głębokie sztolnie (Kopalnia (e2) od razu dostępna, +25% złota ze wzgórz i gór) · Runiczna kuźnia
  (wszyscy +1 pancerz, runiczna osłona +50%).

**Etap 1 wdrożony (build 42)** — szczegóły techniczne w `docs/handoff.md`.

**Nauka:** stolica +2/turę (pierwsza technologia po ~5 turach), Biblioteka +4 (× poziom prowincji), Akademia +8.
Całe drzewko ~50 tur przy 2–3 bibliotekach.

**Etap 2 — nowe budynki (ankieta 2026-11-30).** Build 42 na telefonie: bez uwag.
- **Kuźnia** (Kowalstwo): działa na całe królestwo, nie sumuje się — jedna Kuźnia = wszystkie armie +10% obrażeń;
  ulepszona Kuźnia = dodatkowo +1 pancerz.
- **Spichlerz** (Spichlerze): zapas + wzrost — prowincja +żywność, armie stojące w niej płacą −25% żywności
  utrzymania, ulepszenie poziomu tej prowincji −25% kosztu; każdy Spichlerz = 3 tury głodu bez dezercji.
- **Kopalnia** (Górnictwo; krasnoludy — Głębokie sztolnie — od razu): tylko wzgórza i góry, złoto (góry ×2) + trochę
  kamienia; cecha prowincji „żyła złota”/„klejnoty” = +50%.
- **Warsztat oblężniczy** (Inżynieria): rekrutacja **Katapulty** i **Tarana** w prowincji z Warsztatem (zwykłe
  oddziały: armia, utrzymanie). Katapulta: daleki zasięg, wielkie obrażenia murów i bramy, słaba na wojsko. Taran:
  bije tylko bramę i mur, bardzo wytrzymały.
- **Wyłomy:** mur dzieli się na odcinki z HP; zniszczony odcinek = nowe przejście.
- **Grafika:** machiny wspólne dla ras (2 sprite'y, proporczyk w kolorze drużyny); 4 budynki × 6 ras = 24 grafiki.

**Etap 2 wdrożony (build 43).** Liczby: Kuźnia 120 zł/30 drewna/40 kamienia (ulepszenie 200/40/80); Spichlerz
80 zł/50 drewna, +3 żywności (równiny ×2); Kopalnia 100 zł/40 drewna, +8 złota +2 kamienia (góry ×2, żyła złota /
klejnoty ×1,5); Warsztat 150 zł/80 drewna/40 kamienia. Mur: 2 odcinki z każdej strony bramy (zdrowie bramy × 1,5).
W auto-rozstrzyganiu 20 machin znosi mury całkiem (mniej — proporcjonalnie). Głód: każdy Spichlerz = 3 tury bez
dezercji (raport „Spichlerze wystarczą jeszcze na N tur”).

**Etap 3 — widoczne ulepszenia (ankieta 2026-11-30).** Build 43 na telefonie: bez uwag.
- **Wygląd w bitwie:** subtelny połysk — błysk przesuwający się co kilka sekund po metalu jednostki (jasne,
  mało nasycone piksele): chłodny biały = pancerz, złoty = obrażenia, mocniejszy z każdym stopniem (0–3);
  strzały i topory ulepszonych strzelców płoną (płomień na grocie, dłuższy z poziomem).
- **Ikonki** (`assets/ui/upgrades/`, `tools/make_upgrade_icons.py`): miecz / płonąca strzała / kopia (obrażenia
  piechoty / strzelców / konnicy), tarcza (pancerz), serce (zdrowie konnicy), krzyż (leczenie), runa (osłona
  runiczna), słońce (krucjata). Pokazywane w **karcie jednostki** (pełny opis), **panelu armii na mapie**
  (rząd ikon z liczbami) i na **pasku oddziału w bitwie** (rozstawienie i walka).

**Żniwa dusz — przemiana (decyzja właściciela 2026-11-30):** wskrzeszony wróg wstaje jako nieumarły **tej samej
roli**: lekka piechota → Szkielet, ciężka piechota → Zombie, strzelec → Szkielet łucznik, konnica → Rycerz śmierci,
mag/kapłan → Nekromanta, duży potwór / latający → Lisz, smok / anioł / władca otchłani / czołg → Kościany smok;
elita → elita tej jednostki; nieumarli zostają sobą; machiny i budowle nie wstają. Tabela: `data/perks.json` →
`soul_harvest.raise_as`; cena many = cena wskrzeszonego nieumarłego.

## Nowa gra: kreator, scenariusze, modyfikatory (decyzje właściciela z ankiet, 2026-11-30)

- **Kreator w 3 krokach** (każdy krok na jednym ekranie, Wstecz/Dalej): 1) rasa (zamki) + scenariusz, 2) świat
  (typ mapy, suwak wielkości 30–550, kontynenty, ziarno, podgląd, opcja „wybierz miejsce startu”), 3) przeciwnicy
  i zasady (suwak AI 1–15, agresja, trudność, wydarzenia, wzrost, mgła, modyfikatory).
- **Wybór miejsca startu** — opcja w kreatorze: po wygenerowaniu świata mapa bez mgły, stuknięcie prowincji →
  „Czy jesteś pewien?” → AI losują swoje miejsca z dala od gracza.
- **Scenariusze** (jeden na grę, „Zwykła gra” domyślnie):
  - *Dobro kontra Zło* — Dobro: Królestwo Światła, Leśne elfy, Krasnoludy; Zło: Demony, Orkowie, Nieumarli.
    Strony w trwałym sojuszu (nie do zerwania), wojna z drugą stroną; gracz należy do sojuszu swojej rasy.
  - *Ostatnia twierdza* — AI dzielą całą mapę, gracz ma 1 prowincję; AI walczą też między sobą (normalna dyplomacja).
  - *Król góry* — Święta Stolica na środku mapy (duże zyski); kto utrzyma ją 10 tur z rzędu — wygrywa.
  - *Inwazja z zewnątrz* — co 3 tygodnie z krawędzi mapy przychodzą coraz silniejsze hordy (najeźdźcy).
  - *Wojna domowa* — wszystkie AI tej samej rasy co gracz.
  - *Imperium upadłe* — jedno AI-imperium ma połowę mapy i słabnie (bunty), małe królestwa w pokoju ze sobą,
    w wojnie z imperium.
- **Nowe modyfikatory** (12): ekonomiczne — Ubogie ziemie (−30% plonów), Złota gorączka (więcej cech prowincji),
  Długa zima (żywność −50% co trzeci tydzień); wojskowe — Tanie armie (rekrutacja −30%), Weterani (start z 2×
  armią i bohaterem 3 poz.), Bez litości (podbite prowincje tracą poziom); magiczne/świat — Uczone królestwa (nauka
  ×2), Era smoków (silniejsze wolne ziemie, większe łupy), Wieczna noc (mniejszy zasięg widzenia); dyplomatyczne —
  Wieczne wojny (AI nie zawiera pokoju), Sojusznicze AI (AI chętniej się sprzymierzają), Bez dyplomacji (wszyscy
  w wojnie ze wszystkimi, bez pokoju). Wykluczające się pary wyklucza kreator.

## Stan implementacji (2026-11-28)

- **Mapa prowincji** (`scripts/core/world/`): proceduralna (kontynenty / pangea / archipelag), prowincje z terenem,
  szlaki morskie łączą lądy. Deterministyczna z ziarna — zapis gry przechowuje tylko stan, mapa odtwarza się z ustawień.
- **Ekran nowej gry**: rasa (na razie grywalne tylko Królestwo Światła, reszta „wkrótce”), wielkość mapy, typ,
  liczba kontynentów, przeciwnicy, agresja, trudność, mgła wojny, modyfikatory (bogate ziemie, burza magii,
  szybki start, barbarzyńskie ziemie), ziarno.
- **Ekonomia**: 5 zasobów, dochód z terenu + budynków × poziom prowincji, bonus stolicy, utrzymanie wojska;
  9 budynków (`data/buildings.json`), ulepszanie prowincji do poziomu 3 (więcej slotów i dochodu); **stolica ma miejsce na wszystkie budynki**, inne prowincje poziom + 1.
- **Armie i ruch**: rekrutacja w koszarach (po 10). Każda armia ma 3 punkty ruchu na turę (góry/bagna kosztują 2,
  szlak morski +1). Stuknij armię → podświetlenie zasięgu; stuknij cel → trasa z numerami tur; drugie stuknięcie
  potwierdza. Armie maszerują przez własne ziemie (rozkazy wielotur kontynuują się same), zatrzymują się przed obcą
  prowincją. „Następna armia” przełącza między armiami z ruchem.
- **Bitwy z mapy** (decyzja: czary rzuca królestwo — wariant B): przed atakiem okno z siłami i szansami →
  „Walcz” (prawdziwa bitwa BattleSim ze składem obu armii; czary płacone maną królestwa, bez regeneracji;
  mury = obrońcy +30% zdrowia; teren prowincji = kolor pola bitwy; „Odwrót” kończy bitwę przegraną z ocalałymi),
  „Rozstrzygnij” (Lanchester, `auto_battle.gd`) albo „Wstrzymaj”. Bitwy AI rozstrzygają się automatycznie.
- **AI**: buduje, ulepsza, rekrutuje, zajmuje wolne ziemie i atakuje słabszych (agresja/trudność z ustawień).
- **Autozapis** po każdej akcji i turze; „Kontynuuj” w menu.
- **Dzielenie i łączenie armii**: kilka armii gracza w jednej prowincji (nie łączą się same — armie AI tak),
  „Podziel armię” (suwak na typ jednostek, „Pół na pół”), „Połącz armie w tej prowincji”; stuknięcie prowincji
  przełącza między armiami.
- **Obrona**: ataki AI na prowincje lub armie gracza zatrzymują koniec tury (`pending_defenses`) — okno ataku
  z siłami i szansami → „Broń się” (bitwa jako obrońca, mury = +30% zdrowia twoich wojsk, „Odwrót” ratuje
  ocalałych do sąsiedniej prowincji) albo „Rozstrzygnij”. Stan tury zapisuje się (`ending_turn`), więc zamknięcie
  gry w trakcie obrony nic nie psuje.
- **Dyplomacja** (`scripts/core/world/diplomacy.gd`, ekran „Dyplomacja”): stany wojna / pokój / sojusz dla każdej
  pary frakcji + umowy handlowe (+6 złota/turę obu stronom). Start w pokoju; atakować można tylko frakcje, z którymi
  jest wojna (i wolne ziemie). Opinia AI (−100…100) z powodami: rasa (orkowie vs Światło), wspólna granica, wojna,
  sojusz, handel, pamięć (prezenty, zdrady — zerwanie traktatu młodszego niż 10 tur). Akcje gracza: wojna (z
  potwierdzeniem), pokój, sojusz, handel, prezenty 100/300 złota, zerwanie sojuszu/handlu. AI: wypowiada wojny
  słabszym sąsiadom, których nie lubi (od 6. tury, zależnie od agresji), proponuje pokój gdy przegrywa, sojusz/handel
  gdy lubi; sojusznicy dołączają do wojen; sojusznicy dzielą widoczność we mgle. Propozycje AI = okienka
  „Przyjmij / Odrzuć” na końcu tury. Stare zapisy (bez dyplomacji) wczytują się ze stanem „wszyscy w wojnie”.
- **Wydarzenia losowe** (build 12): `scripts/core/world/events.gd` + `data/events.json` (15 wydarzeń: ekonomia,
  wojsko, magia, dyplomacja). Na początku tury każda frakcja może dostać jedno (szansa wg ustawienia nowej gry:
  wyłączone / rzadkie 12% / normalne 25% / częste 40%). Gracz wybiera w okienku z obrazkiem (koszt i skutki
  opisane na przyciskach, niedostępne wyszarzone); AI wybiera losowo z tego, na co ją stać. Skutki: zasoby,
  jednostki, opinia, bunt (prowincja wraca do wolnych ziem), poziom, darmowy budynek, czasowe mnożniki dochodu
  (prowincji lub całej frakcji — widoczne w panelu prowincji). Kwoty rosną z turą (+6%/turę, do ×3).
  Nowe wydarzenie = wpis w JSON + teksty `EVT_<KLUCZ>_TITLE/_TEXT` i przyciski w `translations.csv`.
- **AI bitewna** (build 13): dowódca wg trudności kampanii, przycisk „Auto” dla gracza — opis i pomiary w
  `docs/battle-prototype.md`.
- **Teren pola bitwy** (build 14): las, wzgórza, rzeka z brodami, skały, bajora — zależnie od prowincji
  (`docs/battle-prototype.md`).
- **Oblężenia** (build 15): mury prowincji stoją na polu bitwy — mur, brama do rozbicia, blanki dla łuczników.
- **Nieumarli** (build 17): trzecia grywalna rasa — „Nekropolia”, wskrzeszanie, wybuchające pociski (`docs/units.md`).
- **Elfy leśne** (build 19): czwarta rasa — „Puszcza”, regeneracja w lesie, trucizna (`docs/units.md`).
- **Krasnoludy** (build 22): szósta rasa — „Twierdza”, runiczna osłona, rusznice, żyrokopter, czołg parowy (+ elita).
- **Ulepszone jednostki** (build 21): 35 elitarnych wersji z własnymi grafikami, ulepszanie budynków i oddziałów.
- **Demony** (build 20): piąta rasa — „Otchłań”, podpalanie, ciosy wokół, urok sukkubusa. Wszystkie planowane rasy
  są w grze → kolej na ulepszenia jednostek i perki ras (decyzje właściciela w sekcji ulepszeń).
- **Balans ras** (build 18): wyrównany pojedynkami AI (`docs/units.md`) — tymczasowy, do przeliczenia po ulepszeniach
  jednostek i unikalnych perkach ras (pomysł właściciela: każda rasa dostanie własne perki).
- **Żywsza kampania** (build 38): tygodnie (7 tur, `data/campaign.json`), neutralni 6 ras wg terenu rosnący co
  tydzień liczebnie i jakościowo (tempo w nowej grze: brak / wolny / normalny / szybki), Ratusz = poziom prowincji
  1–4 (karta w zakładce Budowa), cechy prowincji (`data/traits.json`, 13 cech, ikony `tools/make_trait_icons.py`),
  najazdy (łupy + spustoszenie; AI też, orkowie częściej), pustkowie nieumarłych / spalona ziemia demonów (mapa,
  ozdoby, pole bitwy, −30% żywności innym rasom), wydarzenie tygodnia (`data/weekly.json`, 9 rodzajów, w tym
  najazd wolnych wojowników blokujący dochód prowincji). Testy: `tests/test_weeks.gd`, `tests/test_traits.gd`.
- Jeszcze nie ma: bohaterów.

## [DO USTALENIA]

1. ~~Bohaterowie~~ — ustalone ankietami 2026-11-29 (sekcja „Bohaterowie i księga czarów”).
2. Tryby: kampania fabularna, sandbox na losowej mapie, multiplayer (hot-seat / asynchroniczny)?
3. Warunki zwycięstwa.
4. Licencja (jeśli open source): kod i grafiki osobno.
