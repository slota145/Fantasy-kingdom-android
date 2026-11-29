class_name NavalAI
extends RefCounted
## The commander of one fleet in a naval battle: picks the stance (the only order there is) and casts spells.
## Levels as in BattleAI (0 easy, 1 normal, 2 hard = the campaign's difficulty). Runs before NavalSim.step()
## on the same thread, so it stays deterministic. The player's Auto button uses it too.

const THINK_EVERY := [40, 20, 20]         # ticks between stance decisions, by level
const SPELL_EVERY := [160, 60, 30]        # ticks between spell checks
const REVIEW_EVERY := [0, 200, 100]       # ticks between stance reviews after the first (0 = never)

var team: int
var level: int
var fixed := false          # the player picked the stance: keep it (Auto off for stances, spells only)
var stance := -1


func _init(ai_team: int, ai_level: int = 1) -> void:
	team = ai_team
	level = clampi(ai_level, 0, 2)


func think(sim: NavalSim) -> void:
	if sim.is_over():
		return
	if not fixed and sim.ticks % THINK_EVERY[level] == 0:
		if stance < 0 or (REVIEW_EVERY[level] > 0 and sim.ticks % REVIEW_EVERY[level] == 0):
			stance = choose_stance(sim, team, level)
			sim.set_stance(team, stance)
	if sim.ticks % SPELL_EVERY[level] == SPELL_EVERY[level] / 2:
		_spells(sim)


## The best stance against what the enemy has: board with far more soldiers, save the cargo from a
## stronger enemy, ram with heavier (or ramming) hulls, else shoot from range.
static func choose_stance(sim: NavalSim, of_team: int, ai_level: int) -> int:
	var mine := _fleet(sim, of_team)
	var theirs := _fleet(sim, 1 - of_team)
	if ai_level == 0:
		return NavalSim.STANCE_RANGE if mine["fire"] >= theirs["fire"] else NavalSim.STANCE_BOARD
	var strong_fire: bool = mine["fire"] * mine["hull"] >= theirs["fire"] * theirs["hull"]
	if mine["cargo"] > 0.0 and not strong_fire and mine["board"] < theirs["board"] * 1.5:
		return NavalSim.STANCE_ESCORT
	if mine["board"] > theirs["board"] * 1.6:
		return NavalSim.STANCE_BOARD
	if mine["ram"] > 0.0 and mine["hull"] > theirs["hull"] * 0.9:
		return NavalSim.STANCE_RAM
	if mine["reach"] >= theirs["reach"] or strong_fire:
		return NavalSim.STANCE_RANGE
	if mine["hull"] > theirs["hull"] * 1.2:
		return NavalSim.STANCE_RAM
	return NavalSim.STANCE_BOARD if mine["board"] > theirs["board"] else NavalSim.STANCE_RANGE


static func _fleet(sim: NavalSim, of_team: int) -> Dictionary:
	var out := {"fire": 0.0, "hull": 0.0, "board": 0.0, "cargo": 0.0, "ram": 0.0, "reach": 0.0}
	var n := 0
	for i in sim.count:
		if not sim.active(i) or sim.team[i] != of_team:
			continue
		var k := sim.kind[i]
		n += 1
		out["fire"] += sim.k_dmg[k] / sim.k_cd[k] * (1.0 + sim.k_splash[k] / 100.0)
		out["hull"] += sim.hp[i] * (1.0 + sim.k_armor[k] * 0.05)
		out["board"] += sim.strength[i]
		out["cargo"] += sim.strength[i] - sim.k_crew[k] if sim.cargo_share[i] > 0.0 else 0.0
		out["reach"] += sim.k_range[k]
		if sim.k_charge[k] > 1.0:
			out["ram"] += 1.0
	out["reach"] /= maxf(n, 1)
	return out


func _spells(sim: NavalSim) -> void:
	var spells: Dictionary = sim.cfg.get("spells", {})
	var mana := sim.mana[team]
	# a fair wind when it blows against us (sailing ships only care)
	var w := sim.wind()
	var our_dir := 0.0 if team == 0 else PI
	if level >= 1 and cos(w.x - our_dir) * w.y < -0.1 and mana >= float(spells["wind"]["cost"]) + 20.0:
		if sim.cast(&"wind", Vector2(sim.width * 0.5, sim.height * 0.5), team):
			return
	# repair a badly hit ship (hard)
	if level >= 2:
		for i in sim.count:
			if sim.active(i) and sim.team[i] == team and sim.hp[i] < sim.k_hp[sim.kind[i]] * 0.45 \
					and mana >= float(spells["heal"]["cost"]) + 30.0:
				if sim.cast(&"heal", Vector2(sim.px[i], sim.py[i]), team):
					return
	# a fireball where it hits two hulls (or the biggest one), a lightning over a cluster
	var best := -1
	var best_n := 0
	for j in sim.count:
		if not sim.active(j) or sim.team[j] == team:
			continue
		var n := 0
		for u in sim._ships_in_radius(Vector2(sim.px[j], sim.py[j]), float(spells["fireball"]["radius"])):
			if sim.team[u] != team:
				n += 1
		if n > best_n or (n == best_n and best >= 0 and sim.k_hp[sim.kind[j]] > sim.k_hp[sim.kind[best]]):
			best = j
			best_n = n
	if best < 0:
		return
	var at := Vector2(sim.px[best], sim.py[best])
	if best_n >= 3 and level >= 1:
		sim.cast(&"lightning", at, team)
	elif best_n >= 2 or level == 0 or mana > 80.0:
		sim.cast(&"fireball", at, team)
