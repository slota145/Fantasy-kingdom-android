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

## [DO USTALENIA]

1. Mapa: prowincje czy heksy (patrz wyżej).
2. Ostateczna lista ras na start i czy ludzie + anioły to jedna rasa.
3. **Bohaterowie** — czy armią dowodzi bohater (poziomy, umiejętności, przedmioty, mana do czarów w bitwie)?
4. Sterowanie w bitwie: tylko czary/umiejętności, czy też proste rozkazy oddziałom (szarża / utrzymaj pozycję / odwrót) i ustawienie przed bitwą?
5. Rozmiar bitwy: docelowa liczba jednostek na polu (np. 100 / 300 / 500+).
6. Ekonomia: które zasoby zostają (5 to sporo na telefon), budowa miast vs. ulepszanie prowincji.
7. Tryby: kampania fabularna, sandbox/skirmish na losowej mapie, AI przeciwników, multiplayer (hot-seat / asynchroniczny)?
8. Warunki zwycięstwa i długość jednej rozgrywki.
9. Dyplomacja, mgła wojny, wydarzenia losowe?
10. Model biznesowy (płatna, free + reklamy, premium bez reklam?).
