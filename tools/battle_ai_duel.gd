extends SceneTree
## Battle AI duel: the same army on both sides, commanders of two levels, sides swapped every other battle.
## godot --headless --path . -s "$PWD/tools/battle_ai_duel.gd" -- [level_a level_b battles army]
## army: light | orcs | undead | elves | demons | mixed (light vs orcs) | a:b (race a vs race b, e.g. light:undead);
## a "+" after a race = its elite units for the same gold (e.g. light+:orcs+); terrain: a province terrain key for the battlefield (default: open);
## siege: N = team B holds a castle of level N (walls + gate) — measures what walls are worth
## env: PERKS_OFF=1 (race perks off), PERKS_ONLY=<perk> (only that battle perk works),
##      HOME_RACE=<race> (that race defends its own province: holy ground, stubborn)
##      HERO_A / HERO_B = "book" or "attack:3,defense:2": the first / second race (team 0 / 1) gets a hero with its
##      race's book and these perks (unset = none); HERO_MANA=100; SCALE_A / SCALE_B = 1.3 (army size factor).
##      MACHINES_A = "catapult:10,ram:10": siege machines added to the first army (use with siege: what they are worth)
##      TECH_A / TECH_B = "armor:1,dmg_all:0.1" (or "all" = every military technology): the first / second race's
##      technologies (BattleSim.set_tech) — a tech's worth = the SCALE_B that evens it out
##      A hero's worth: the SCALE_B that evens it out (count winner=0, not "A won", when the levels are equal)

const ARMIES := {
	"light": {"peasant": 40, "archer": 30, "knight": 40, "cavalry": 12, "priest": 6, "griffin_rider": 6},
	"orcs": {"goblin": 40, "orc_warrior": 40, "axe_thrower": 30, "wolf_rider": 12, "shaman": 6, "wyvern_rider": 6},
	"elves": {"dryad": 40, "elf_archer": 30, "blade_dancer": 30, "stag_rider": 12, "druid": 6, "ent": 4},
	"demons": {"imp": 40, "fire_hurler": 28, "horned_warrior": 38, "hellhound": 12, "succubus": 6, "gargoyle": 5},
	"dwarves": {"miner": 36, "rifleman": 22, "ironshield": 28, "ram_rider": 12, "runesmith": 6, "gyrocopter": 5},
	"undead": {"skeleton": 40, "skeleton_archer": 30, "zombie": 40, "death_knight": 12, "necromancer": 6, "lich": 5},
	"stormwings": {"swallow_scout": 40, "storm_archer": 30, "thunderer": 12, "shrike_rider": 12, "wind_shaman": 6, "great_eagle": 7},
	"tidefolk": {"tide_warrior": 40, "frog_javelin": 30, "crab_guard": 30, "shark_rider": 12, "tide_priestess": 6, "sea_hydra": 4},
	"undead_late": {"skeleton": 484, "zombie": 255, "skeleton_archer": 467, "necromancer": 29, "lich": 88, "bone_dragon": 37, "death_knight": 200},
	"elves_ents": {"ent": 200, "elf_archer": 250, "dryad": 150, "druid": 20},
	"prismborn": {"prism_blade": 40, "shard_thrower": 30, "quartz_halberdier": 24, "crystal_rhino_rider": 10, "prismatic": 6, "geode_crawler": 3},
}   # about 1200 gold each


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var la := int(args[0]) if args.size() > 0 else 1
	var lb := int(args[1]) if args.size() > 1 else 0
	var battles := int(args[2]) if args.size() > 2 else 10
	var army: String = args[3] if args.size() > 3 else "light"
	var terrain: String = args[4] if args.size() > 4 else ""
	var siege := int(args[5]) if args.size() > 5 else 0
	var wins := 0
	var left_sum := 0.0
	var secs := 0.0
	for b in battles:
		var a_side := b % 2   # A plays team 0 in even battles, team 1 in odd ones
		var pair := ("light:orcs" if army == "mixed" else army).split(":")
		var comp_a: Dictionary = _scaled(_army(pair[0]), float(OS.get_environment("SCALE_A")) if OS.get_environment("SCALE_A") != "" else 1.0)
		var comp_b: Dictionary = _scaled(_army(pair[pair.size() - 1]), float(OS.get_environment("SCALE_B")) if OS.get_environment("SCALE_B") != "" else 1.0)
		for m in OS.get_environment("MACHINES_A").split(",", false):
			comp_a[m.get_slice(":", 0)] = int(m.get_slice(":", 1))
		# the first race is always team 0 (tools/race_matrix.sh counts winner=0); only the AI levels swap sides
		var heroes: Array = [OS.get_environment("HERO_A"), OS.get_environment("HERO_B")]
		var r := run(1000 + b / 2, comp_a, comp_b, la if a_side == 0 else lb, lb if a_side == 0 else la, terrain,
				(1 - a_side) if siege > 0 else -1, siege,
				_home_team(pair), heroes)
		if r["winner"] == a_side:
			wins += 1
			left_sum += r["left"][a_side] / float(r["start"][a_side])
		secs += r["time"]
		print("battle %d: A=team %d winner=%d left=%s t=%.0fs" % [b, a_side, r["winner"], r["left"], r["time"]])
	print("A (level %d) vs B (level %d): A won %d/%d, A kept %.0f%% of its army when winning, avg %.0f s" %
			[la, lb, wins, battles, 100.0 * left_sum / maxi(wins, 1), secs / battles])
	quit()


## "armor:1,dmg_all:0.1" -> {armor: 1.0, dmg_all: 0.1}; "all" = every common military technology.
static func tech_env(text: String) -> Dictionary:
	if text == "all":
		text = "armor:1,dmg_all:0.05,dmg_infantry:0.1,dmg_ranged:0.15,dmg_cavalry:0.15,hp_cavalry:0.1"
	var out := {}
	for pair in text.split(",", false):
		out[pair.get_slice(":", 0)] = float(pair.get_slice(":", 1))
	return out


static func _scaled(units: Dictionary, f: float) -> Dictionary:
	var out := {}
	for k: String in units:
		out[k] = maxi(1, int(round(float(units[k]) * f)))
	return out


## The team of HOME_RACE (it defends its own province), -1 if not set or not in this pair.
static func _home_team(pair: PackedStringArray) -> int:
	var home := OS.get_environment("HOME_RACE")
	if home == "":
		return -1
	if pair[0].trim_suffix("+") == home:
		return 0
	return 1 if pair[pair.size() - 1].trim_suffix("+") == home else -1


## "light" = the base army; "light+" = the same gold in elite units (count / 1.6).
static func _army(key: String) -> Dictionary:
	if not key.ends_with("+"):
		return ARMIES[key]
	var out := {}
	var base: Dictionary = ARMIES[key.trim_suffix("+")]
	for k: String in base:
		out[k + "_elite"] = maxi(1, int(round(base[k] / 1.6)))
	return out


## heroes: per team "" (no hero), "book" (a hero with its race's whole book, no perks) or "attack:3,defense:2"
## (perks; the book too).
static func run(seed_value: int, comp0: Dictionary, comp1: Dictionary, level0: int, level1: int,
		terrain: String = "", wall_team: int = -1, walls: int = 0, home_team: int = -1, heroes: Array = ["", ""]) -> Dictionary:
	var total := 0
	for c: Dictionary in [comp0, comp1]:
		for k: String in c:
			total += int(c[k])
	var w := clampf(sqrt(float(total)) * 90.0 + 1500.0, 2300.0, 6000.0)
	var h := w * 0.48
	var sim := BattleSim.new(seed_value, w, h)
	BattleSim.perks_off = OS.get_environment("PERKS_OFF") == "1"   # PERKS_OFF=1: race perks switched off
	BattleSim.perks_only = OS.get_environment("PERKS_ONLY")        # PERKS_ONLY=frenzy: just this one
	sim.home_team = home_team
	sim.load_unit_types("res://data/units.json")
	sim.mana_regen = 0.0
	# heroes (env HERO_A / HERO_B): their race's whole book, HERO_MANA mana (default 100) and the given perks
	for t in 2:
		var perk_env: String = heroes[t]
		if perk_env == "":
			continue
		var comp: Dictionary = comp0 if t == 0 else comp1
		var race := String(GameData.unit(String(comp.keys()[0])).get("race", "light"))
		var book: Array = []
		for s: String in GameData.table("spells")["spells"]:
			var school := String(BattleSpells.data(s)["school"])
			var only := OS.get_environment("HERO_BOOK")   # "common" / "school": only those spells
			if (school == "common" and only != "school") or (school == race and only != "common"):
				book.append(s)
		var hp := {}
		for pair in perk_env.split(",", false):
			if pair.contains(":"):
				hp[pair.get_slice(":", 0)] = int(pair.get_slice(":", 1))
		sim.spells.set_hero(t, book, float(OS.get_environment("HERO_MANA")) if OS.get_environment("HERO_MANA") != "" else 100.0,
				100.0, hp)
	var by := func(c: Dictionary) -> Dictionary:
		var out := {}
		for k: String in c:
			out[sim.kind_index(k)] = int(c[k])
		return out
	var zones: Array[Rect2] = [Rect2(w * 0.08, h * 0.06, w * 0.3, h * 0.88), Rect2(w * 0.62, h * 0.06, w * 0.3, h * 0.88)]
	if terrain != "" or wall_team >= 0:
		var wall_x := -1.0
		if wall_team >= 0:
			wall_x = zones[1].position.x - 60.0 if wall_team == 1 else zones[0].end.x + 60.0
		sim.terrain = BattleTerrain.generate(seed_value * 31, w, h, GameData.terrain(terrain if terrain != "" else "plains")["battle"],
				zones, wall_x, 1.0 if wall_team == 1 else -1.0)
		if wall_team >= 0:
			sim.add_walls(wall_team, wall_x, 2000.0 * (0.6 + 0.4 * walls))
	for t in 2:   # technologies (env TECH_A / TECH_B)
		sim.set_tech(t, tech_env(OS.get_environment("TECH_A" if t == 0 else "TECH_B")))
	sim.spawn_layout(0, by.call(comp0), zones[0])
	sim.spawn_layout(1, by.call(comp1), zones[1])
	var ais := [BattleAI.new(sim, 0, level0, wall_team == 0), BattleAI.new(sim, 1, level1, wall_team == 1)]
	for t in OS.get_environment("AI_OFF").split(",", false):   # tuning: AI_OFF=kite,reserve switches tactics off
		for ai: BattleAI in ais:
			ai.tactics[t] = false
	for t in OS.get_environment("AI_ON").split(",", false):   # AI_ON=kite switches tactics back on
		for ai: BattleAI in ais:
			ai.tactics[t] = true
	var start := [sim.alive_count[0], sim.alive_count[1]]
	while not sim.is_over() and sim.time < 400.0:
		for ai: BattleAI in ais:
			ai.think()
		sim.step()
	return {"winner": sim.winner, "left": [sim.alive_count[0], sim.alive_count[1]], "start": start, "time": sim.time}
