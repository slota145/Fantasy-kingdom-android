PROJECT: /home/user/Fantasy-kingdom-android (Godot mobile strategy game, art from SpriteKiln). The art style IS recorded (`spritekiln style`): top-down 3/4 camera (pitch 38), palette `fairytale`, selective outline, soft shading, bright fairytale colours with violet (never black) shadows. Read first: CLAUDE.md, .spritekiln/agent/workflow.md, style.md, spec.md, modeling.md. Look at the map markers for scale and look: art/specs/props/village_map/village_map.yaml (64 px village, its tree!) and art/specs/props/castle_map/castle_map.yaml; and at the battlefield props art/specs/props/battle/ (tree_oak, tree_pine, bush, rock) for shapes you can adapt.

TASK: small terrain decorations scattered by the hundreds over the campaign map (a "painted map" look). They stand on the map ground (province colours: plains green, forest dark green, hills olive, mountains grey, desert sand, snow white, swamp murky green) and are drawn at 1x, many overlapping in a forest — so: tiny, a clear silhouette, 2-3 tones per material, a dark contact edge at the bottom, NO ground shadow ellipse (`shadow: null`; overlapping shadows make mud).

Specs: `art/specs/props/map_deco/deco_<kind>/deco_<kind>.yaml`, `name: deco_<kind>`, `kind: prop`, `view: topdown`, `directions: [s]`, `palette: fairytale`, a 1-frame static `idle`, keep `camera.pitch: 38` and `camera.scale: 0.04`; size the object with the root bone scale and `camera.center`. Pivot (ground point) at the bottom centre of the object. Keep 1+ px margins.

The set (frame size → object height in the frame):
| kind | frame | look |
|---|---|---|
| oak | 32 | round deciduous tree, ~22 px tall, like village_map's tree |
| oak2 | 32 | a second, different deciduous tree (taller/oval or two-lobed) — forests mix both |
| pine | 32 | conifer, ~26 px tall, the battle tree_pine's blue-green |
| pine_snow | 32 | the pine with snow on the branches (white/pale-lilac snow) |
| bush | 32 | a low round bush, ~10 px tall |
| rock | 32 | 2-3 grey boulders, ~10 px tall |
| hill | 48 | a gentle grassy mound with a small rock, ~18 px tall, ~44 px wide (olive-green grass ramp so it reads on olive hills) |
| mountain | 64 | a rocky mountain peak, ~44 px tall, ~58 px wide, grey-violet rock, a little snow cap |
| mountain_snow | 64 | the same, mostly snow-covered |
| dune | 48 | a sand dune with a curved crest, ~14 px tall, ~44 px wide, warm sand tones lighter than the desert ground |
| cactus | 32 | a cactus (or a small palm), ~18 px tall |
| reeds | 32 | a clump of swamp reeds / cattails, ~14 px tall |
| dead_tree | 32 | a bare twisted dead tree, ~22 px tall (swamps, wastelands) |

COLOURS: do NOT edit the shared palette (other work goes on in parallel); add any ramp in your own spec's `ramps:` block (5-6 tones, darkest violet-ish, never black). Existing ramps: stone, plaster, roof, leaf, pine, wood, gold, cape, cloth, steel, leather. Nothing saturated magenta (that hue is the team-colour key). Original designs only.

LOOP per asset: validate -> pose (look at the PNG, also at 1x) -> fix; render; fix QA; `spritekiln export <spec>` (writes assets/spritekiln/deco_<kind>/). At the end put them all on the province colours at 1x (a forest of 20 overlapping trees, a mountain range of 5 peaks) and check they read. Do NOT touch other specs, game code or data; do NOT commit.

REPORT (short): per asset — export path, frame size, object bbox in px, anything imperfect.

## Set 2 (more variety, 2026-11-29)

Same rules as above. The owner wants the objects to **sit on their ground**: build each from the colours of the terrain it
stands on (ground hexes in data/terrain.json: plains #8cc65a, forest #3f8f4a, hills, mountains, snow, desert, swamp —
read them) — e.g. desert rocks are warm sandstone, rocks on snow wear snow caps, swamp plants are murky olive. Ground-level
pieces (flowers, lily_pond, grass) must not look like stickers: low, soft, few outline pixels, colours close to the ground.

Vegetation (agent A): birch (white trunk, light leaves, 32), oak_autumn (gold-orange oak for variety, 32), pine_tall
(narrow tall conifer, 32), willow (drooping swamp tree, murky green, 32), palm (desert oasis palm, 32), flowers (a low
patch of tiny flowers, white/yellow/pink, ~6 px tall, 32), grass_tall (a tuft of tall grass, ~10 px, 32), mushrooms
(a little red/white toadstool group, ~8 px, 32), fallen_log (mossy log on the ground, ~8 px tall, 32), stump (tree
stump, ~8 px, 32).

Minerals and landforms (agent B): mountain2 (one tall sharp peak, 64) + mountain2_snow, mountain3 (low wide double
peak, rocky, 64), hill2 (a hill with a rocky crag on top, 48), rock_sand (warm sandstone rocks, 32), mesa (a small
flat-topped sandstone butte, ~20 px, 48), bones (a sun-bleached skull and ribs half in sand, 32), rock_snow (boulders
with snow caps, 32), snowdrift (soft wind-shaped drift with a few ice shards, 48), lily_pond (a small murky pond with
lily pads, flat, ~8 px, 48), boulder_moss (mossy boulder, forest/swamp, 32).
