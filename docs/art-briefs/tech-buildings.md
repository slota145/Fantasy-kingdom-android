# Brief: budynki etapu 2 technologii + machiny oblężnicze

Wspólne zasady budynków: `docs/art-briefs/building-race.md` (prop, `directions: [s]`, `size: 96`, 1-klatkowy `idle`,
kamera bez zmian). Specy: Światło = `art/specs/props/buildings/building_<key>/building_<key>.yaml`, inne rasy =
`art/specs/props/buildings/<race>/building_<key>_<race>/building_<key>_<race>.yaml`. Export: `spritekiln export <spec>`.

## Budynki (4 klucze × 6 ras)
- **forge** — kuźnia: kowadło, palenisko z żarem, komin z dymem, stojak z mieczami/tarczami (= broń i zbroje).
- **granary** — spichlerz: wysoki magazyn zboża na podmurówce, worki, snopy (= zapas żywności).
- **mine** — kopalnia: wejście sztolni w skale, wózek z rudą/złotem na torach, podpory (= złoto z gór).
- **siege_workshop** — warsztat oblężniczy: szopa z belkami, niedokończona katapulta/rama tarana, koła (= machiny).
Mały sztandar `team` (magenta) dozwolony tylko na warsztacie i kuźni.

Pomysły ras:
- light: kamienno-ryglowe, niebieskie dachy (jak reszta zestawu Światła).
- orcs: kuźnia = palenisko w beczce, kowadło z kamienia, kości; spichlerz = palowa chata z workami pod skórami;
  kopalnia = dziura w skale z rozklekotanym wózkiem i czaszką; warsztat = plac z bali z prymitywną katapultą.
- undead: kuźnia z zielonym ogniem; spichlerz = krypta-ossuarium ze zbożem; kopalnia = grobowa sztolnia z zieloną
  latarnią; warsztat = kościana machina w budowie.
- wood_elves: kuźnia pod żywym drzewem z złotym żarem; spichlerz = owalny kosz-magazyn na pniu; kopalnia = grota
  kryształów z mchem; warsztat = altana z jasnego drewna z łukową balistą.
- demons: kuźnia z lawą; spichlerz = obsydianowy silos z ognistymi paprykami; kopalnia = szyb z lawą i złotem;
  warsztat = kolczasta kuźnia machin.
- dwarves: kuźnia runiczna z miechem; spichlerz w skale z darniowym dachem; kopalnia = wielka brama sztolni z torami
  i mosiężnym wózkiem; warsztat = kamienna hala z mosiężną katapultą.

## Machiny oblężnicze (wspólne dla ras) — brief jednostki bitewnej `docs/art-briefs/battle-unit.md`
- `catapult_battle`: `size: 96`, drewno + żelazo, mały proporczyk w królewskim niebieskim (`cloth` rycerza —
  gra przemalowuje na kolor wroga), 1–2 obsługi to tylko sugestia (może być sama machina). `attack` = ramię wyrzuca
  kamień, event `release`, ~800 ms. `idle` = machina w spoczynku (gra robi podskok przy ruchu — machina może
  stać nieruchomo).
- `ram_battle`: `size: 96`, taran pod daszkiem na kołach (dach ze skór/desek), niebieski proporczyk. `attack` = bal
  cofa się i uderza, event `hit`, ~800 ms.
- `wall_breach` (prop bitwy, `art/specs/props/battle/wall_breach/`): gruz zniszczonego odcinka muru, w tej samej
  skali i kamieniu co `art/specs/props/battle/wall_segment/wall_segment.yaml` (obejrzyj jego eksport).
