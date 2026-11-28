# Eksploracja stylu graficznego (SpriteKiln)

Materiał do podjęcia decyzji o stylu gry. Wszystko wygenerowane z jednego modelu bajkowego rycerza
(`art/specs/characters/knight/knight.yaml`, paleta robocza `art/specs/palettes/fairytale.yaml`).
**Decyzja (2026-11-28):** stylizowane proporcje, klatka 64 px (postać ~44 px), selective + soft + classic,
minimalne twarze, płynna animacja, paleta `fairytale`, 8 kierunków bez odbicia — zapisane w `spritekiln.toml`.

| Plik | Co pokazuje |
|---|---|
| `01-opcje-stylu.png` | ten sam rycerz w każdej opcji wykończenia: kontur, cieniowanie, linie, odblaski, dithering, światło (gwiazdka = domyślne) |
| `02-proporcje.png` | chibi (głowa 1.8×) / stylizowane (1.25×) / realistyczne (1.0×), 5 kierunków, ta sama skala |
| `03-rozmiar-na-ekranie.png` | ten sam rycerz przy klatce 32 / 48 / 64 px (postać ok. 22 / 33 / 44 px wysokości), w tym samym powiększeniu |
| `04-*.gif` | animacje stylizowanego rycerza (idle, chód, atak) w 8 kierunkach |

Warianty proporcji: `art/specs/characters/knight_chibi/`, `art/specs/characters/knight_realistic/`
(dziedziczą z `knight.yaml`, zmieniają tylko skalę głowy, tułowia i długości kończyn).

Regeneracja:
```bash
spritekiln style preview art/specs/characters/knight/knight.yaml -o docs/style-exploration/01-opcje-stylu.png
spritekiln pose art/specs/characters/<wariant>/<wariant>.yaml --dirs s,se,e,ne,n --no-crop --scale 4
spritekiln render art/specs/characters/knight/knight.yaml --anims idle,walk,attack
```
