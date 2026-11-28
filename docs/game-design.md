# Fantasy Kingdom — dokument projektowy (szkic)

> Żywy dokument. Decyzje oznaczone **[DO USTALENIA]** czekają na właściciela projektu — agenci nie rozstrzygają ich sami.

## Wizja

Strategiczna gra fantasy na Androida (później PC). Budujesz i rozwijasz królestwo, zarządzasz zasobami,
rekrutujesz jednostki i bohaterów, prowadzisz kampanie przeciw wrogim frakcjom.

## Platformy

- Android (główna): landscape, sterowanie dotykiem, sesje krótkie (5–15 min) z możliwością przerwania w dowolnym momencie.
- PC (później): ten sam kod, mysz + klawiatura.

## Założenia startowe (szkielet w kodzie)

- Zasoby: złoto, drewno, kamień, żywność, mana (`GameState.RESOURCE_KEYS`).
- Języki: **polski i angielski** — wybór przy pierwszym uruchomieniu, zmiana w menu głównym. ✅ zrobione
- Styl graficzny: jasny, bajkowy pixel art, stylizowane proporcje, postacie ~44 px (klatka 64 px), 8 kierunków. ✅ zatwierdzone (`docs/style-exploration/`)
- Przycisk „Zakończ turę” w placeholderowej scenie — model turowy jest roboczy.

## [DO USTALENIA]

- Turowa czy real-time? (4X / city-builder / taktyczna bitwa na siatce / mieszanka)
- Mapa: siatka kwadratowa, heksy czy izometria? (wpływa na tilesy i kamerę SpriteKiln — topdown 38°)
- Frakcje i ich styl (ludzie, elfy, krasnoludy, nieumarli…?)
- Kampania vs. pojedyncze scenariusze, AI przeciwnika, multiplayer?
- Model biznesowy (płatna, free + reklamy, premium bez reklam?)
