# Brief: etap 4 technologii — wieża strażnicza (6 ras) + figurka szpiega

## WATCHTOWER (building, 6 versions) — rules of docs/art-briefs/building-race.md
(prop, `directions: [s]`, `size: 96`, 1-frame `idle`, camera unchanged: pitch 38, scale 0.04).
Specs: Kingdom of Light = `art/specs/props/buildings/building_watchtower/building_watchtower.yaml`
(`name: building_watchtower`); other races =
`art/specs/props/buildings/<race>/building_watchtower_<race>/building_watchtower_<race>.yaml`
(`name: building_watchtower_<race>`). Export: `spritekiln export <spec>`.
Must say "a tall lookout that sees far" at a glance: a slender tall tower or platform with a lookout deck on top,
a signal fire / brazier or a horn, a ladder or stairs. Small `team` (magenta) pennant on top allowed.
Ideas: light = stone-and-timber tower with a blue cone roof and a lit brazier; orcs = a lashed-log stilt platform
with a hide roof, horn and skull; undead = a thin gothic bone spire with a green beacon; wood_elves = a lookout
deck high in a slender living tree with a ladder and a lantern; demons = an obsidian horned pylon with a fire
eye on top; dwarves = a squat-but-tall dressed-stone tower with a bronze spyglass and a rune beacon.

## SPY (campaign map figure, shared by all races)
Spec `art/specs/characters/spy_map/spy_map.yaml`, `name: spy_map`, `directions: [se]`, `size: 64`, one clip
`idle` (calm 4-frame loop: cloak sways). Shown small on the campaign map (scale ~0.75, frame 0) next to a province.
A hooded agent in a dark-violet cloak (NOT black, NOT royal blue — hue 0.55-0.72 forbidden), a mask over the
lower face, eyes visible, a dagger at the belt, maybe a small rolled scroll. Must read as "sneaky agent", different
from heroes and soldiers. Export: `spritekiln export <spec>` → `assets/spritekiln/spy_map/`.

Do NOT edit the shared palette, other specs, game code or data; do NOT commit (the lead commits).
REPORT (short): export paths, one line on the look, anything imperfect.
