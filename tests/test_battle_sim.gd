extends RefCounted

const MELEE := {"hp": 100, "damage": 14, "armor": 4, "range": 6, "radius": 9, "speed": 42, "cooldown": 1.0}
const RANGED := {"hp": 60, "damage": 9, "range": 260, "radius": 8, "speed": 40, "cooldown": 1.5,
		"projectile": true, "projectile_speed": 340, "hit_event": "release"}


func _sheet() -> BattleSheet:
	var s := BattleSheet.new()
	s.attack_frames = [0, 1, 2, 3]
	s.attack_ends = [0.2, 0.4, 0.6, 0.8]
	s.attack_length = 0.8
	s.event_time = {"hit": 0.4, "release": 0.4}
	return s


func _sim(seed_value: int = 7) -> BattleSim:
	var sim := BattleSim.new(seed_value, 1200, 700)
	sim.add_unit_type("melee", MELEE, _sheet())
	sim.add_unit_type("ranged", RANGED, _sheet())
	return sim


func _run(sim: BattleSim, max_seconds: float) -> void:
	var limit := int(max_seconds / BattleSim.TICK)
	while not sim.is_over() and sim.ticks < limit:
		sim.step()


func test_battle_ends_with_a_winner() -> String:
	var sim := _sim()
	sim.spawn_army(0, {0: 30, 1: 10}, Vector2(300, 350))
	sim.spawn_army(1, {0: 10}, Vector2(900, 350))
	_run(sim, 180.0)
	if not sim.is_over():
		return "battle did not end in 180 s (alive %s)" % sim.alive_count
	return "" if sim.winner == 0 else "40 vs 10 should win, winner=%d" % sim.winner


func test_deterministic_for_same_seed() -> String:
	var a := _sim(42)
	var b := _sim(42)
	for s: BattleSim in [a, b]:
		s.spawn_army(0, {0: 20, 1: 10}, Vector2(300, 350))
		s.spawn_army(1, {0: 20, 1: 10}, Vector2(900, 350))
		for n in 200:
			s.step()
	return "" if a.px == b.px and a.hp == b.hp else "same seed must give the same battle"


func test_units_do_not_stack() -> String:
	var sim := _sim()
	for n in 20:
		sim.add_unit(0, 0, 600, 350)   # all on one point
	for n in 40:
		sim.step()
	var min_d := INF
	for i in sim.count:
		for j in range(i + 1, sim.count):
			min_d = minf(min_d, Vector2(sim.px[i] - sim.px[j], sim.py[i] - sim.py[j]).length())
	return "" if min_d > 4.0 else "units still overlap (min distance %.2f)" % min_d


func test_fireball_hits_only_enemies_in_radius() -> String:
	var sim := _sim()
	var near_enemy := sim.add_unit(0, 1, 600, 350)
	var far_enemy := sim.add_unit(0, 1, 900, 350)
	var friend := sim.add_unit(0, 0, 610, 350)
	sim.mana[0] = 100.0
	if not sim.cast(&"fireball", Vector2(600, 350), 0):
		return "cast failed"
	if sim.hp[near_enemy] >= 100.0:
		return "enemy in radius not damaged"
	if sim.hp[far_enemy] < 100.0 or sim.hp[friend] < 100.0:
		return "fireball hit a unit it should not"
	return "" if sim.mana[0] == 70.0 else "mana not spent"


func test_cast_needs_mana() -> String:
	var sim := _sim()
	sim.add_unit(0, 1, 600, 350)
	sim.mana[0] = 10.0
	return "" if not sim.cast(&"lightning", Vector2(600, 350), 0) else "cast without mana"


func test_archers_shoot_arrows() -> String:
	var sim := _sim()
	sim.add_unit(1, 0, 300, 350)
	var enemy := sim.add_unit(0, 1, 500, 350)
	var shot := false
	for n in 100:
		sim.step()
		shot = shot or sim.proj_count > 0
	return "" if shot and sim.hp[enemy] < 100.0 else "archer did not shoot/hit (hp %.1f)" % sim.hp[enemy]
