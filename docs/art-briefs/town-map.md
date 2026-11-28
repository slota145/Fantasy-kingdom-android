PROJECT: /home/user/Fantasy-kingdom-android (Godot mobile strategy game, art from SpriteKiln). The art style IS recorded (`spritekiln style`): top-down 3/4 camera (pitch 38), palette `fairytale`, selective outline, soft shading, bright fairytale colours with violet (never black) shadows. Read first: CLAUDE.md, .spritekiln/agent/workflow.md, style.md, spec.md, modeling.md. Study the existing map markers of the Kingdom of Light — they set the scale, density and look every race must match: art/specs/props/castle_map/castle_map.yaml (capital) and art/specs/props/village_map/village_map.yaml (ordinary province). Render them (`spritekiln pose <spec>`) and look at them first.

TASK: strategic-map markers for one race: its CAPITAL (castle) and its ordinary PROVINCE (village). They stand on the campaign map on top of a province coloured by terrain (greens, tans, greys, white snow, blue water nearby) and are drawn small on a phone (castle ~82 px, village ~61 px on screen), so silhouette and 2-3 big colour masses matter more than detail.

Specs (both `kind: prop`, `view: topdown`, `directions: [s]`, `palette: fairytale`, a 1-frame static `idle` like the Light markers, keep `camera.pitch: 38` and `camera.scale: 0.04`; change only `camera.center` / `shadow` / the root bone scale):
- `art/specs/props/towns/castle_<race>/castle_<race>.yaml`, `name: castle_<race>`, `size: 96` — about as big and heavy in the frame as castle_map.
- `art/specs/props/towns/village_<race>/village_<race>.yaml`, `name: village_<race>`, `size: 64` — a small cluster, about as big as village_map.
(<race> = the race key given below, e.g. `castle_wood_elves`.)

OWNER FLAG (mandatory): every castle AND village carries a flag or banner painted with the palette ramp `team` (magenta). The game repaints exactly that magenta to the owner faction's colour (two factions can share a race). Rules:
- Flag clearly visible from the camera: castle ≥ ~40 px of flag, village ≥ ~12 px. Put it high (top of the keep / a pole / a totem), facing the camera, not hidden behind a roof.
- NOTHING else may be saturated magenta/pink-violet (hue ~290-320°, saturated). Violet shadows of the shared palette are fine. Check the final PNG: `tools/scan_team_key.py assets/spritekiln/<name>/<name>.png` — the count must be roughly your flag area only.

COLOURS: do NOT edit the shared palette art/specs/palettes/fairytale.yaml (other agents work in parallel); add any ramp you need in your own spec's `ramps:` block (5-6 tones, bright, the darkest tone violet-ish, never black). Existing named ramps you can use: stone, plaster, roof, leaf, pine, wood, gold, cape, cloth, steel, leather, team. Each race must read as ITS race at a glance and differ from the others by colour scheme AND silhouette.

Original designs only (nothing copied from known games). Keep 2+ px margins in the frame (QA).

LOOP: validate -> pose (look at the PNG; also look at it at 1x — that is about the in-game size) -> fix; when happy `spritekiln render <spec>`, fix QA errors, `spritekiln export <spec>` (writes assets/spritekiln/<name>/). Do NOT touch other specs, game code or data; do NOT commit.

REPORT (short): per asset — spec path, export path, flag key-pixel count, anything imperfect.

## Race concepts (approved by the owner 2026-11-28)

- **orcs** — palisade and tents. Castle: a ring fort of sharpened, slightly leaning log stakes, two wooden watch towers, a big totem pole with skulls/tusks and the `team` war banner on top, war drums by the gate. Village: 2-3 round huts covered with hides (leather/brown), a campfire, a small totem with a `team` banner. Earthy browns, bone white, rusty iron; no stone castle look.
- **undead** — gothic necropolis. Castle: dark violet-grey stone keep with sharp spires and pointed arches, glowing sickly-green windows (bright green ramp, the "lit" look), a tattered `team` banner on the tallest spire. Village: a few crypts/mausoleums, gravestones, a dead leafless tree, a small green ghost-light; a `team` pennant on a crypt. Must stay readable on dark provinces: use pale bone/ghost-green highlights.
- **wood_elves** — the great tree. Castle: an enormous tree (wide trunk, broad canopy) with wooden platforms and small leaf-roofed pavilions on it, white/gold elven railings, a `team` banner hanging from a branch. Village: 2-3 small round houses at the feet of / among trees, big mushrooms, flowers; a `team` pennant. The map ground is often green: make the canopy a distinct golden-green/teal-spring tone (own ramp) with light trunks and white-gold details so it does not vanish on grass.
- **demons** — obsidian citadel. Castle: black-crimson obsidian walls with spikes and curved horns on the towers, lava moat/cracks glowing orange-yellow, red glow, a `team` banner on the central horned spire. Village: jagged rock huts on cracked ground with lava seams, a fire brazier; a `team` pennant. Do not use saturated pink/magenta for the glow — keep fire orange/red/yellow.
- **dwarves** — fortress in the rock. Castle: a great stone gate carved into the face of a mountain (grey-brown rock mass), golden runes around the gate, two smoking chimneys / vents in the rock, a `team` banner over the gate. Village: stone houses with turf roofs (green tops) and a mine entrance with a small ore cart on rails; a `team` pennant. Solid, low and wide; stone, bronze/gold, warm forge light.
- **light** (already exists — castle_map / village_map, keep the look): only change the castle's red pennant to the `team` ramp and add a small `team` pennant on a pole to the village (e.g. on house A's roof or a pole by the well). The village without an owner is drawn with a neutral grey flag by the game.
