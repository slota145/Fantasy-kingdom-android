PROJECT: /home/user/Fantasy-kingdom-android (Godot mobile strategy game; battle sprites made with SpriteKiln 0.4.0, CLI `spritekiln`). Read first: CLAUDE.md (art direction + battle-variant rules), .spritekiln/agent/workflow.md, style.md, spec.md (section "Bases and kits: extends, remove, use"), docs/spritekiln-cheatsheet.md. Run `spritekiln style` — the style is recorded, do NOT change it.

TASK: ELITE (upgraded) versions of existing battle units. In the game a unit can be upgraded once (like Heroes of Might and Magic): the elite must be instantly recognisable as "the same unit, but grander and more powerful" — same silhouette family, same animations, richer equipment.

RULES for each elite:
- Spec at art/specs/characters/<base>_elite_battle/<base>_elite_battle.yaml with `name: <base>_elite_battle` and `extends: ../<base>_battle/<base>_battle.yaml` (inherit everything: skeleton, parts, ramps, animations, events, camera, size). Override/add only what changes the LOOK: materials/ramps (richer colours, gold/brass trim, glows), extra or bigger parts (helmets, crests, plumes, pauldrons, capes, horns, weapon upgrades), small scale bumps (e.g. 1.05–1.1 on the body) if the frame allows. Keep `directions: [se]`, the same frame size, the same clips and EXACTLY the same gameplay event (name and frame) as the base — the game reads them.
- The upgrade look: use the `# upgrade idea:` line in the base spec's header if it has one, otherwise the idea given below. Put the idea you used as a `# upgrade of <base>: ...` comment at the top.
- Colours: never edit art/specs/palettes/fairytale.yaml; new ramps in the spec's own `ramps:`. Team colour: the game recolours saturated royal blue (hue 0.55–0.72) to crimson for the enemy — KINGDOM OF LIGHT elites must KEEP their royal-blue cloth (tabards, banners, capes) so they recolour; every other race must have NO royal blue.
- Check: `spritekiln validate`, `spritekiln pose <spec> --dirs se` and LOOK at the PNG next to the base (`spritekiln pose ../<base>_battle/...` or its contact sheet), the attack contact sheet must still read; then `spritekiln render <spec>` (fix QA errors such as clipping — enlarge nothing beyond the frame), then `spritekiln export <spec>` → assets/spritekiln/<base>_elite_battle/.
- Do NOT touch base specs, other agents' specs, game code or data; no git commits. Other agents work on the other races in parallel.

REPORT (short): per elite — spec path, what changed, event name/frame (same as base?), QA warnings left, contact sheet path, anything imperfect.

IDEAS for races without a recorded idea:
KINGDOM OF LIGHT
- peasant → halberdier: a steel kettle helmet, a padded royal-blue gambeson with a white tabard stripe, a halberd instead of the pitchfork.
- archer → royal marksman: a royal-blue feathered hat with a white plume, a gold-trimmed blue tabard, a longer bow with gold tips.
- knight → paladin: gilded trim on the plate, a white-and-royal-blue tabard with a gold sun emblem, a plume on the helm, a softly glowing sword edge.
- cavalry → horse guard: royal-blue horse barding with gold trim, a plumed helm, gilded rider armour.
- priest → high priest: a tall mitre, gold-embroidered robes, a staff topped with a radiant gold sun.
- griffin_rider → griffin knight: golden armour plates on the griffin's chest and head, the rider in a plumed helm with a royal-blue cape.
- angel → archangel: bigger golden-tipped wings, a flaming sword, a golden crown-halo.
ORCS
- goblin → hobgoblin: taller and broader, an iron helmet, a chainmail shirt, a round shield with red war paint.
- orc_warrior → berserker: bigger, red war paint all over, spiked iron pauldrons, a bone trophy necklace.
- axe_thrower → headhunter: a skull mask over the face, a bandolier of axes across the chest, a fur cloak.
- shaman → great shaman: a big antler-and-skull headdress, a fur mantle, glowing green fetishes on the staff.
- wolf_rider → warg rider: a bigger black warg in spiked iron armour, the rider in a horned helm.
- wyvern_rider → wyvern lord: iron plates and spikes on the wyvern's head and neck, the rider with a tall war banner.
- troll → war troll: bolted iron armour plates, chains, a huge spiked club.
