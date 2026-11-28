# Briefy dla agentów SpriteKiln

Gotowe polecenia dla agentów `character-modeler` (`.claude/agents/`), sprawdzone przy 6 rasach (84 jednostki).
Agent zna tylko to, co dostanie — dlatego brief ma być kompletny.

| plik | do czego |
|---|---|
| `battle-unit.md` | ogólne zasady wersji bitewnej jednostki (`<unit>_battle`, `[se]`, idle + attack, jeden event) |
| `race-<rasa>.md` | wspólny wygląd rasy + lista jej 7 jednostek (przykłady: undead, elves, demons, dwarves) |
| `elite-unit.md` | ulepszone wersje (`<unit>_elite_battle`, `extends` specu podstawowego) — z pomysłami dla Światła i orków |
| `building.md` | ilustracje budynków do menu miasta (`building_<key>`, prop 96 px) |
| `building-race.md` | 9 budynków jednej rasy (`building_<key>_<rasa>`, 1 agent na rasę) + pomysły dla 5 ras |
| `town-map.md` | zamek i wioska rasy na mapie (`castle_<rasa>` / `village_<rasa>`) + flaga w kolorze frakcji (rampa `team`) |

## Jak zlecić nową rasę
1. Złącz `battle-unit.md` + nowy `race-<rasa>.md` (wzór: `race-dwarves.md`) w jeden plik w scratchpadzie.
2. 3 agenci równolegle (jednostki 1–3, 4–5, 6–7), każdy dostaje ścieżkę briefu i swoją listę.
3. Po wszystkich podstawowych: 1 agent na rasę z `elite-unit.md` (elita dziedziczy spec podstawowy).
4. Po każdym raporcie: commit (hook wymaga czystego repo), na końcu `godot --headless --path . --import`.

## Lekcje (pułapki, na które agenci już trafili)
- **Niebieski drużyny:** shader przemalowuje nasycony niebieski (hue 0,55–0,72) na karmazyn — ale TYLKO u jednostek
  Światła (`race: light`). Inne rasy nie powinny mieć królewskiego niebieskiego (niebiesko-szara stal łatwo wpada
  w ten zakres). Skan: `tools/scan_team_blue.py`.
- **`use:` w elicie:** jeśli elita powtórzy wpis `use:` (ten sam `as`) z bazy, wszystkie nadpisania części tego kitu
  z bazy po cichu znikają. Elita nie powinna mieć `use:`; zmienia kształty w `parts:`.
- **Klatka:** duże jednostki 96 px, latające wiszą ~0,6 nad ziemią (cień zostaje), idle latających to pętla.
  Elity rzadko mogą urosnąć — klatka ogranicza; różnicę dają kolory i dodatki.
- **Jeden event w ataku** (`hit` / `release` / `cast`) — gra czyta jego czas. `windup` w starszych jednostkach nie szkodzi.
- **Maszyny i rzeczy znane z innych gier:** zawsze oryginalny projekt (np. czołg parowy krasnoludów).
