# Nowe rasy — druga szóstka (plan, 2026-12-01)

Powód: tester (kolega właściciela) — gra wciąga, ale obecne rasy są „bardzo generyczne”. Cel: 6 ras dużo bardziej
oryginalnych, **każda z własną zasadą rozgrywki** (nie tylko inny wygląd). Decyzje z ankiet właściciela poniżej;
mechaniki to propozycje do potwierdzenia przy robieniu rasy. Kolejność: **najpierw Burzoskrzydli**.

Stan (build 65): rasy są w `data/races.json` z `enabled: false` (kafel „wkrótce” na ekranie nowej gry, drugi rząd),
stolice z PixelLab w `assets/pixellab/castle_<rasa>/` (też nowe stolice 6 obecnych ras; `tools/pixellab_castles.tsv` +
`tools/pixellab_castle.py` — flaga = magentowy klucz koloru gracza). Wioski (`village`) nowych ras = wioska Światła
(do zrobienia z rasą). Jednostek, perków, technologii ras i armii startowych jeszcze nie ma; testy pomijają rasy z
`enabled: false`. Włączenie rasy: jednostki + `units`/`start_army`/`perks`/`marker_unit` w `races.json`, 2 techy rasy,
strona w scenariuszu „Dobro kontra Zło” (`data/scenarios.json` → `sides`), `enabled: true`.

Uwaga projektowa: nie kopiować znanych ras z innych gier (np. jaszczuroludzie z Warhammera, Zergi) — własne
pomysły (smoki rządzą, jaszczury służą; bajkowa paleta).

## Dobre
### Burzoskrzydli / Stormwings (`stormwings`)
Ptakoludzie powiązani z gromem, stolica na szczycie gór.
- Zasada: prawie wszystko lata (rzeki, mury, las nie przeszkadzają), ale mało hp i słaby pancerz.
- Pioruny łańcuchowe (przeskok na 2–3 cele). Mapa: premia w górach.
- Skład (propozycja): zwiadowca z oszczepem, łucznik burzy, „gromnik” (piorun łańcuchowy), szaman wiatru (leczy /
  odpycha), jeździec na biegającym ptaku (szarża), wielki orzeł → **orzeł gromu** (najsilniejsza).

### Lud Przypływu / Tidefolk (`tidefolk`)
Lud ryb i krabów (rybia łuska, muszle, koral) — nie wodne elfy.
- Zasada: armie przepływają morze bez okrętów, w bitwie przechodzą rzeki w dowolnym miejscu; słabsi z dala od wody.
- Skład (propozycja): piechota z trójzębami, oszczepnik, krabi gwardzista (ciężka), kapłanka przypływu (leczy),
  jeździec na rekinie / koniku morskim, hydra (kilka ataków naraz), **lewiatan** (najsilniejsza).
- Naturalny wróg: Wieczna Zima (woda płynie — lód zamraża).

### Pryzmaci / Prismborn (`prismborn`)
Humanoidzi, którym z ciała wyrastają kryształy; magowie-pryzmatycy, kryształowe bestie jako wierzchowce.
- Zasada (propozycja): odbijają część obrażeń od czarów i pocisków; światło pryzmatów.
- Barwy: fiolety, róże, tęczowe odblaski, gładkie fasety (odróżnić od lodu!).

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
