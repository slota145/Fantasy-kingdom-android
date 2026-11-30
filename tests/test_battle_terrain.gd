extends RefCounted

const MELEE := {"hp": 100, "damage": 14, "armor": 0, "range": 6, "radius": 9, "speed": 42, "cooldown": 1.0}
const RANGED := {"hp": 60, "damage": 9, "range": 200, "radius": 8, "speed": 40, "cooldown": 1.5,
		"projectile": true, "projectile_speed": 340, "hit_event": "release"}


func _sheet() -> BattleSheet:
	var s := BattleSheet.new()
	s.attack_frames = [0, 1]
	s.attack_ends = [0.2, 0.4]
	s.attack_length = 0.4
	s.event_time = {"hit": 0.2, "release": 0.2}
	return s


func _sim(t: BattleTerrain) -> BattleSim:
	var sim := BattleSim.new(3, t.width, t.height)
	sim.add_unit_type("melee", MELEE, _sheet())
	sim.add_unit_type("ranged", RANGED, _sheet())
	sim.terrain = t
	# a far-off enemy keeps the battle going (it holds its corner: nobody fights it)
	var foe := sim.add_squad(1, 0, 1, Vector2(t.width - 12.0, t.height - 12.0))
	sim.order_squad(foe, BattleSim.ORDER_HOLD)
	return sim


func _fill(t: BattleTerrain, r: Rect2, kind: int) -> void:
	for gy in t.gh:
		for gx in t.gw:
			if r.has_point(Vector2((gx + 0.5) * BattleTerrain.CELL, (gy + 0.5) * BattleTerrain.CELL)):
				t.cells[gy * t.gw + gx] = kind


## A straight river at x = 600 (half width 40) with one ford at y 520..640.
func _river_field() -> BattleTerrain:
	var t := BattleTerrain.new(1200, 800)
	t.river_half = 40.0
	t.river_x.resize(t.gh)
	t.river_x.fill(600.0)
	t.fords = [Vector2(520, 640)]
	_fill(t, Rect2(560, 0, 80, 800), BattleTerrain.WATER)
	_fill(t, Rect2(560, 520, 80, 120), BattleTerrain.FORD)
	return t


func test_generation_is_deterministic_and_keeps_zones_clear() -> String:
	var zones: Array[Rect2] = [Rect2(100, 60, 700, 1100), Rect2(1700, 60, 700, 1100)]
	for key: String in GameData.table("terrain"):
		var cfg: Dictionary = GameData.terrain(key)["battle"]
		cfg = cfg.duplicate()
		cfg["river"] = 1.0
		var a := BattleTerrain.generate(5, 2600, 1250, cfg, zones)
		var b := BattleTerrain.generate(5, 2600, 1250, cfg, zones)
		if a.cells != b.cells or a.prop_x != b.prop_x:
			return "%s: the same seed should give the same field" % key
		if not a.has_river() or a.fords.size() < 2:
			return "%s: a river with fords expected" % key
		for z in zones:
			for y in range(int(z.position.y), int(z.end.y), 16):
				for x in range(int(z.position.x), int(z.end.x), 16):
					if not a.passable(x, y):
						return "%s: water or rock inside a deployment zone at %d,%d" % [key, x, y]
	return ""


func test_units_cross_the_river_at_the_ford() -> String:
	var t := _river_field()
	var sim := _sim(t)
	var s := sim.add_squad(0, 0, 6, Vector2(300, 150))
	sim.order_squad(s, BattleSim.ORDER_MOVE, Vector2(900, 150))
	var limit := int(80.0 / BattleSim.TICK)
	while sim.ticks < limit:
		sim.step()
		if sim.is_over():
			return "the battle ended early"
		for i in sim.squad_units(s):
			if t.at(sim.px[i], sim.py[i]) == BattleTerrain.WATER:
				return "a unit walked into deep water at %.0f,%.0f" % [sim.px[i], sim.py[i]]
	var c := sim.squad_center(s)
	return "" if c.distance_to(Vector2(900, 150)) < 80.0 else "the squad should get across by the ford, at %s" % c


func test_rocks_are_walked_around() -> String:
	var t := BattleTerrain.new(1200, 800)
	_fill(t, Rect2(560, 330, 60, 140), BattleTerrain.ROCK)
	var sim := _sim(t)
	var s := sim.add_squad(0, 0, 1, Vector2(300, 400))
	sim.order_squad(s, BattleSim.ORDER_MOVE, Vector2(900, 400))
	for n in int(30.0 / BattleSim.TICK):
		sim.step()
		var i := sim.squad_units(s)[0]
		if t.at(sim.px[i], sim.py[i]) == BattleTerrain.ROCK:
			return "walked into the rock"
	return "" if sim.squad_center(s).distance_to(Vector2(900, 400)) < 40.0 else "should get round the rock, at %s" % sim.squad_center(s)


func test_forest_slows_and_hides_from_arrows() -> String:
	var t := BattleTerrain.new(1200, 800)
	_fill(t, Rect2(0, 400, 1200, 400), BattleTerrain.FOREST)
	var sim := _sim(t)
	var open := sim.add_squad(0, 0, 1, Vector2(100, 200))
	var wood := sim.add_squad(0, 0, 1, Vector2(100, 600))
	sim.order_squad(open, BattleSim.ORDER_MOVE, Vector2(1100, 200))
	sim.order_squad(wood, BattleSim.ORDER_MOVE, Vector2(1100, 600))
	for n in 100:
		sim.step()
	var d_open := sim.squad_center(open).x - 100.0
	var d_wood := sim.squad_center(wood).x - 100.0
	if d_wood > d_open * 0.75:
		return "the forest should slow the march (%.0f vs %.0f px)" % [d_wood, d_open]
	# missiles: archers shoot at two dummies, one in the open and one in the wood
	var t2 := BattleTerrain.new(1200, 800)
	_fill(t2, Rect2(700, 400, 200, 200), BattleTerrain.FOREST)
	var sim2 := _sim(t2)
	var a := sim2.add_unit(1, 0, 300, 450)
	var hits := [0, 0]
	for target_y: float in [250.0, 500.0]:
		for n in 200:
			sim2._spawn_arrow(a, sim2.add_unit(0, 0, 800, target_y))
			sim2.pr_ex[sim2.proj_count - 1] = 800.0   # no scatter: every arrow would hit
			sim2.pr_ey[sim2.proj_count - 1] = target_y
	for n in 60:
		sim2._update_projectiles()
	for i in sim2.count:
		if sim2.kind[i] == 0 and sim2.hp[i] < 100.0:
			hits[0 if sim2.py[i] < 400.0 else 1] += 1
	return "" if hits[1] < hits[0] * 0.8 else "the forest should stop some arrows (open %d, wood %d)" % hits


func test_hill_hits_harder() -> String:
	var t := BattleTerrain.new(1200, 800)
	_fill(t, Rect2(0, 0, 400, 800), BattleTerrain.HILL)
	var sim := _sim(t)
	var up := sim.add_unit(0, 0, 300, 400)
	var down := sim.add_unit(1, 0, 500, 400)
	if absf(sim._height_bonus(up, down) - BattleTerrain.HILL_DAMAGE) > 0.001:
		return "from the hill: x%.2f" % sim._height_bonus(up, down)
	if sim._height_bonus(down, up) != 1.0:
		return "uphill should have no bonus"
	var archer := sim.add_unit(1, 0, 200, 300)
	return "" if sim._range_of(archer) > 200.0 else "archers on a hill should reach further"


## A siege field: a wall at x = 700, defenders (team 1) on the right, the gate in the middle.
func _siege(gate_hp: float = 400.0) -> BattleSim:
	var zones: Array[Rect2] = [Rect2(60, 60, 300, 680), Rect2(820, 60, 300, 680)]
	var t := BattleTerrain.generate(1, 1200, 800, {}, zones, 700.0, 1.0)
	var sim := BattleSim.new(3, 1200, 800)
	sim.add_unit_type("melee", MELEE, _sheet())
	sim.add_unit_type("ranged", RANGED, _sheet())
	sim.add_unit_type("gate", {"hp": 1, "damage": 0, "range": 0, "radius": 34, "speed": 0, "cooldown": 99,
			"structure": true}, _sheet())
	sim.terrain = t
	sim.add_gate(2, 1, Vector2(700, 400), gate_hp)
	return sim


func test_siege_wall_holds_until_the_gate_falls() -> String:
	var sim := _siege(400.0)
	var attackers := sim.add_squad(0, 0, 8, Vector2(300, 250))
	var defenders := sim.add_squad(1, 0, 4, Vector2(1000, 400))
	sim.order_squad(defenders, BattleSim.ORDER_HOLD)
	var gate_fell := -1.0
	for n in int(120.0 / BattleSim.TICK):
		sim.step()
		if sim.is_over():
			break
		if gate_fell < 0.0 and not sim.gate_standing():
			gate_fell = sim.time
		if sim.gate_standing():
			for i in sim.squad_units(attackers):
				if sim.px[i] > 712.0:
					return "an attacker got behind the wall before the gate fell"
	if gate_fell < 0.0:
		return "the attackers should break the gate"
	if sim.terrain.at(700, 400) == BattleTerrain.WALL:
		return "the gateway should open"
	return "" if sim.winner == 0 else "8 against 4 should win once inside, winner %d" % sim.winner


func test_gate_is_not_a_soldier() -> String:
	var sim := _siege()
	if sim.alive_count[1] != 0:
		return "the gate must not count as a soldier"
	sim.add_unit(0, 0, 300, 400)
	sim.add_unit(0, 1, 1000, 400)
	sim._damage(sim.count - 1, 1e6)
	sim._update_winner()
	if sim.winner != 0:
		return "with every defender dead the attackers win (the gate still stands)"
	return "" if sim.survivors(1).is_empty() else "the gate is not a survivor"


func test_archers_shoot_soldiers_not_the_gate() -> String:
	var sim := _siege()
	var archer := sim.add_unit(1, 0, 560, 400)   # in front of the gate
	var soldier := sim.add_unit(0, 1, 760, 300)   # on the ramparts, in reach
	for n in 40:
		sim.step()
	if sim.target[archer] == sim.gate:
		return "the archer should aim at the soldier, not the gate"
	return "" if sim.terrain.at(sim.px[soldier], sim.py[soldier]) == BattleTerrain.RAMPART and sim._high(BattleTerrain.RAMPART) \
			else "the soldier should stand on the ramparts (high ground)"


func test_forest_heals_its_own() -> String:
	var t := BattleTerrain.new(1200, 800)
	_fill(t, Rect2(0, 0, 600, 800), BattleTerrain.FOREST)
	var sim := _sim(t)
	var dryad := sim.add_unit_type("dryad", {"hp": 50, "damage": 6, "range": 6, "radius": 10, "speed": 40,
			"cooldown": 1.0, "regen_forest": 3}, _sheet())
	var inside := sim.add_unit(dryad, 0, 300, 200)
	var outside := sim.add_unit(dryad, 0, 900, 200)
	sim.order_squad(sim.add_squad(0, 0, 1, Vector2(100, 700)), BattleSim.ORDER_HOLD)
	for u in [inside, outside]:
		sim.hp[u] = 10.0
		sim.squad[u] = sim.squad[sim.count - 1]   # hold with the dummy squad: stand still
		sim.home_x[u] = sim.px[u]
		sim.home_y[u] = sim.py[u]
	for n in 40:
		sim.step()
	if sim.hp[inside] < 15.0:
		return "a dryad in the forest should heal (hp %.1f)" % sim.hp[inside]
	return "" if absf(sim.hp[outside] - 10.0) < 0.01 else "outside the forest it does not heal (hp %.1f)" % sim.hp[outside]


## A siege with the whole castle front (gate + wall sections) and a catapult kind (index 4).
func _siege_works(gate_hp: float) -> BattleSim:
	var zones: Array[Rect2] = [Rect2(60, 60, 300, 680), Rect2(820, 60, 300, 680)]
	var sim := BattleSim.new(3, 1200, 800)
	sim.add_unit_type("melee", MELEE, _sheet())
	sim.add_unit_type("ranged", RANGED, _sheet())
	sim.add_unit_type("gate", {"hp": 1, "damage": 0, "range": 0, "radius": 34, "speed": 0, "cooldown": 99,
			"structure": true}, _sheet())
	sim.add_unit_type("wall_section", {"hp": 1, "damage": 0, "range": 0, "radius": 26, "speed": 0, "cooldown": 99,
			"structure": true, "wall_section": true}, _sheet())
	sim.add_unit_type("catapult", {"hp": 100, "damage": 20, "range": 300, "radius": 14, "speed": 30, "cooldown": 1.5,
			"projectile": true, "projectile_speed": 300, "hit_event": "release", "siege": 5.0}, _sheet())
	sim.terrain = BattleTerrain.generate(1, 1200, 800, {}, zones, 700.0, 1.0)
	sim.add_walls(1, 700.0, gate_hp)
	return sim


func test_wall_has_sections_only_machines_break() -> String:
	var sim := _siege_works(1e6)
	if sim.terrain.section_ys.size() != 2 * BattleTerrain.SECTIONS_PER_SIDE or sim.walls.size() != 5:
		return "the wall should have %d sections (%d)" % [2 * BattleTerrain.SECTIONS_PER_SIDE, sim.terrain.section_ys.size()]
	sim.add_squad(0, 0, 8, Vector2(300, 250))
	sim.order_squad(sim.add_squad(1, 0, 2, Vector2(1000, 400)), BattleSim.ORDER_HOLD)
	for n in int(30.0 / BattleSim.TICK):
		sim.step()
	for w in sim.walls:
		if w != sim.gate and sim.hp[w] < sim.max_hp[w]:
			return "soldiers must not damage wall sections"
	return ""


func test_catapults_breach_the_wall() -> String:
	var sim := _siege_works(300.0)
	sim.hp[sim.gate] = 1e6   # the gate holds: the way in is a breach
	sim.max_hp[sim.gate] = 1e6
	sim.add_squad(0, 4, 3, Vector2(300, 400))
	var attackers := sim.add_squad(0, 0, 6, Vector2(250, 250))
	sim.order_squad(sim.add_squad(1, 0, 2, Vector2(1000, 400)), BattleSim.ORDER_HOLD)
	var breached := -1.0
	for n in int(150.0 / BattleSim.TICK):
		sim.step()
		if breached < 0.0 and sim.breaches > 0:
			breached = sim.time
		if sim.is_over():
			break
	if breached < 0.0:
		return "catapults should breach a wall section"
	var inside := false
	for i in sim.squad_units(attackers):
		inside = inside or sim.px[i] > 712.0
	if not inside and sim.winner != 0:
		return "the attackers should get in through the breach (winner %d)" % sim.winner
	return "" if sim.gate_standing() else "the gate should still stand (they went through the breach)"
