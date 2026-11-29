PROJECT: /home/user/Fantasy-kingdom-android (Godot mobile strategy game, art from SpriteKiln). The art style IS recorded (`spritekiln style`): top-down 3/4 camera (pitch 38), palette `fairytale`, selective outline, soft shading, bright fairytale colours with violet (never black) shadows. Read first: CLAUDE.md, .spritekiln/agent/workflow.md, style.md, spec.md, modeling.md, animation.md; then docs/art-briefs/battle-unit.md (battle-version rules: one direction `se`, the game mirrors it) and the race brief of your races (docs/art-briefs/race-<race>.md where it exists) and the race's map castle art/specs/props/towns/castle_<race>/ (look at its export) — the ships must belong to that race.

TASK: warships of one race, used both in naval battles (seen from above, many on screen) and as the fleet marker on the campaign map.
- Spec `art/specs/characters/ships/<race>_<role>_ship/<race>_<role>_ship.yaml`, `name: <race>_<role>_ship`, `kind: character` (or prop if better for a rigid model — it must still animate), `directions: [se]`, `palette: fairytale`, keep camera pitch 38 and `camera.scale` 0.04.
- Frame: transport 96, warship 96, flagship 128 (if 128 is not allowed use 96 and fill it). The hull sits on the waterline: no ground shadow (`shadow: null`), a darker waterline band at the bottom of the hull; NO water drawn around it (the game draws the sea).
- Clips: `idle` — a loop of gentle rocking on the waves (4-6 frames, hull and mast sway 1-2 px, sails/flags flutter); `attack` — the ship's weapon fires (cannon puff / volley of arrows / fire bolt / boarding hooks…) with ONE event `release` on the frame the shot leaves.
- Roles: **transport** (wide, deep hull, cargo, few weapons — reads "carries troops"); **warship** (sleek, armed, banners); **flagship** (big, heavy, the race's pride).
- A flag/pennant in the `team` palette ramp (magenta, repainted to the owner's colour — see docs/art-briefs/town-map.md "OWNER FLAG") on each ship; nothing else magenta. Light race ships may use royal blue sails (the battle shader repaints Light's blue for enemies); other races must avoid saturated royal blue (tools/scan_team_blue.py).
- Do NOT edit the shared palette; new ramps in each spec's `ramps:` block. Original designs only (nothing from known games).

Race concepts (adapt freely):
- light: white-and-gold hulls, royal-blue sails with a sun emblem, gilded prow; flagship a three-masted galleon.
- orcs: crude spiked longboats and rafts of logs, hide sails with red war paint, skull/tusk figureheads, drums; flagship a huge ram-ship.
- undead: ghost ships of dark bone and rotten wood, tattered black-violet sails, sickly green ghost-lights; flagship a bone galleon.
- wood_elves: swan- and leaf-shaped white-gold hulls, leaf-green sails like wings; flagship a living-tree ship with a canopy.
- demons: obsidian and crimson hulls with horns and spikes, red sails, fire braziers and lava glow; flagship an infernal dreadnought.
- dwarves: steam-powered ironclads, bronze and grey stone/iron, funnels with smoke, paddle wheels, gold runes, no sails; flagship a rune monitor with a big gun.

LOOP: validate -> pose (look at the PNG) -> fix; arcs + contact sheet for the clips; render; fix QA; `spritekiln export <spec>`. Do NOT touch other specs, game code or data; do NOT commit.
REPORT (short): per ship — export path, frame size, event frame, anything imperfect.
