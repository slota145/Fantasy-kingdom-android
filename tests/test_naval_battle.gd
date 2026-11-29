extends RefCounted

const WARSHIP := {"role": "warship", "hp": 1000, "damage": 30, "armor": 4, "range": 320, "radius": 36, "speed": 44,
		"cooldown": 2.0, "projectile_speed": 420, "capacity": 10}
const TRANSPORT := {"role": "transport", "hp": 700, "damage": 8, "armor": 2, "range": 200, "radius": 34, "speed": 34,
		"cooldown": 2.0, "projectile_speed": 340, "capacity": 40}
const STEAMER := {"role": "warship", "hp": 1200, "damage": 33, "armor": 7, "range": 360, "radius": 36, "speed": 35,
		"cooldown": 2.0, "projectile_speed": 420, "capacity": 10, "steam": true}


func _sheet() -> BattleSheet:
	var s := BattleSheet.new()
	s.attack_frames = [0, 1, 2, 3]
	s.attack_ends = [0.2, 0.4, 0.6, 0.8]
	s.attack_length = 0.8
	s.event_time = {"release": 0.4}
	return s


func _sim(seed_value: int = 7, kind: String = "open") -> NavalSim:
	var sim := NavalSim.new(seed_value, 2400, 1300, kind)
	sim.add_ship_type("warship", WARSHIP, _sheet())     # 0
	sim.add_ship_type("transport", TRANSPORT, _sheet()) # 1
	sim.add_ship_type("steamer", STEAMER, _sheet())     # 2
	return sim


func _run(sim: NavalSim, seconds: float, ai: Array = []) -> void:
	var limit := int(seconds / NavalSim.TICK)
	while not sim.is_over() and sim.ticks < limit:
		for c: NavalAI in ai:
			c.think(sim)
		sim.step()
		sim.fx_events.clear()


func test_battle_ends_with_a_winner() -> String:
	var sim := _sim()
	sim.setup_fleet(0, {0: 4})
	sim.setup_fleet(1, {0: 1})
	_run(sim, 300.0)
	if not sim.is_over():
		return "battle did not end (t=%.0f)" % sim.time
	return "" if sim.winner == 0 else "4 warships vs 1 should win, winner=%d" % sim.winner


func test_deterministic_for_same_seed() -> String:
	var out: Array[String] = []
	for n in 2:
		var sim := _sim(11)
		sim.setup_fleet(0, {0: 3, 1: 2}, 2000.0)
		sim.setup_fleet(1, {0: 3})
		var ai := [NavalAI.new(0, 1), NavalAI.new(1, 2)]
		_run(sim, 200.0, ai)
		out.append("%d %d %s %.3f" % [sim.winner, sim.ticks, sim.ships_left(sim.winner), sim.hp[0]])
	return "" if out[0] == out[1] else "different results: %s / %s" % out


func test_ram_damages_the_target() -> String:
	var sim := _sim()
	sim.terrain = NavalTerrain.new()   # no rocks
	sim.terrain.width = sim.width
	sim.terrain.height = sim.height
	var a := sim.add_ship(0, 0, 1000, 600, 0.0)
	var b := sim.add_ship(0, 1, 1080, 600, PI * 0.5)
	sim.speed[a] = 44.0
	sim.set_stance(0, NavalSim.STANCE_RAM)
	sim.set_stance(1, NavalSim.STANCE_RANGE)
	sim.cooldown[a] = 99.0
	sim.cooldown[b] = 99.0
	for n in 10:
		sim.step()
	if sim.hp[b] >= sim.k_hp[0] - 50.0:
		return "the ram did not hurt (hp %.0f)" % sim.hp[b]
	return "" if sim.hp[a] > sim.hp[b] else "the rammer should take less damage"


func test_boarding_takes_a_weak_ship() -> String:
	var sim := _sim()
	var a := sim.add_ship(1, 0, 1000, 600, 0.0)   # a transport full of soldiers
	sim.strength[a] = 2000.0
	sim.strength0[a] = 2000.0
	sim.cargo_share[a] = 1.0
	var b := sim.add_ship(0, 1, 1090, 600, PI)
	sim.set_stance(0, NavalSim.STANCE_BOARD)
	sim.set_stance(1, NavalSim.STANCE_RANGE)
	_run(sim, 60.0)
	if sim.captured[b] != 1 or sim.team[b] != 0:
		return "the warship was not taken (team %d, strength %.0f / %.0f)" % [sim.team[b], sim.strength[a], sim.strength[b]]
	if sim.winner != 0:
		return "taking the last enemy ship should win, winner=%d" % sim.winner
	if sim.ships_taken(0) != {"warship": 1}:
		return "ships_taken: %s" % sim.ships_taken(0)
	var left := sim.cargo_left(0)
	return "" if left > 0.3 and left < 1.0 else "soldiers left aboard %.2f" % left


func test_weak_crew_does_not_board() -> String:
	var sim := _sim()
	var a := sim.add_ship(1, 0, 1000, 600, 0.0)   # an empty transport
	var b := sim.add_ship(0, 1, 1200, 600, PI)
	sim.set_stance(0, NavalSim.STANCE_BOARD)
	sim.set_stance(1, NavalSim.STANCE_RANGE)
	_run(sim, 20.0)
	return "" if sim.grapple[a] == -1 else "a weak crew should not grapple a stronger one"


func test_escort_transports_escape() -> String:
	var sim := _sim(3)
	sim.setup_fleet(0, {0: 1, 1: 2}, 1500.0)
	sim.setup_fleet(1, {0: 5})
	sim.set_stance(0, NavalSim.STANCE_ESCORT)
	sim.set_stance(1, NavalSim.STANCE_RAM)
	_run(sim, 300.0)
	var gone := 0
	for i in sim.count:
		gone += sim.escaped[i]
	if gone < 1:
		return "no transport escaped"
	if sim.winner != 1:
		return "the escorting side left the sea: the enemy should hold it (winner %d)" % sim.winner
	return "" if sim.cargo_left(0) > 0.3 else "the soldiers that escaped should survive (%.2f)" % sim.cargo_left(0)


func test_wind_speeds_sails_not_steam() -> String:
	var sim := _sim()
	var s := sim.add_ship(0, 0, 500, 300, 0.0)
	var t := sim.add_ship(2, 0, 500, 900, 0.0)
	sim.wind_dir = 0.0
	var with_wind := sim.wind_factor(s)
	sim.wind_dir = PI
	var against := sim.wind_factor(s)
	if with_wind <= 1.1 or against >= 0.9:
		return "wind factor with %.2f against %.2f" % [with_wind, against]
	return "" if is_equal_approx(sim.wind_factor(t), 1.0) else "steam should ignore the wind"


func test_wind_spell_turns_the_wind() -> String:
	var sim := _sim()
	sim.add_ship(0, 0, 500, 300, 0.0)
	sim.add_ship(0, 1, 2000, 300, PI)
	sim.wind_dir = PI   # against team 0
	if not sim.cast(&"wind", Vector2.ZERO, 0):
		return "cast failed"
	if absf(sim.wind().x) > 0.01:
		return "the wind should blow towards team 1"
	for n in int(30.0 / NavalSim.TICK):
		sim.step()
	return "" if is_equal_approx(sim.wind().x, PI) else "the spell should wear off"


func test_rock_blocks_missiles() -> String:
	var t := NavalTerrain.new()
	t.rock_x = [500.0]
	t.rock_y = [500.0]
	t.rock_r = [40.0]
	if not t.rock_between(Vector2(300, 500), Vector2(700, 500)):
		return "a rock in the line should block"
	return "" if not t.rock_between(Vector2(300, 300), Vector2(700, 300)) else "a clear line should not be blocked"


func test_fleets_spawn_in_water() -> String:
	for kind: String in ["open", "coast", "lake"]:
		for seed_value in 6:
			var size := NavalSim.field_size(16, kind)
			var sim := NavalSim.new(seed_value, size.x, size.y, kind)
			sim.add_ship_type("warship", WARSHIP, _sheet())
			sim.add_ship_type("transport", TRANSPORT, _sheet())
			sim.setup_fleet(0, {0: 5, 1: 3})
			sim.setup_fleet(1, {0: 8})
			for i in sim.count:
				if not sim.terrain.water_at(sim.px[i], sim.py[i], sim.k_radius[sim.kind[i]] * 0.8):
					return "%s seed %d: ship %d on land at %s" % [kind, seed_value, i, Vector2(sim.px[i], sim.py[i])]
	return ""


func test_ai_picks_board_and_escort() -> String:
	var sim := _sim()
	sim.setup_fleet(0, {0: 2}, 6000.0)
	sim.setup_fleet(1, {0: 2})
	var s := NavalAI.choose_stance(sim, 0, 1)
	if s != NavalSim.STANCE_BOARD:
		return "lots of soldiers aboard should board, got %s" % NavalSim.STANCES[s]
	var sim2 := _sim()
	sim2.setup_fleet(0, {1: 2}, 800.0)
	sim2.setup_fleet(1, {0: 4})
	s = NavalAI.choose_stance(sim2, 0, 1)
	return "" if s == NavalSim.STANCE_ESCORT else "transports against warships should flee, got %s" % NavalSim.STANCES[s]


func test_real_ships_auto_resolve() -> String:
	var size := NavalSim.field_size(10, "coast")
	var sim := NavalSim.new(5, size.x, size.y, "coast")
	sim.load_ship_types()
	if sim.kind_index("orcs_flagship_ship") < 0:
		return "ships not loaded"
	sim.setup_fleet(0, {sim.kind_index("light_warship_ship"): 3, sim.kind_index("light_transport_ship"): 2}, 1500.0)
	sim.setup_fleet(1, {sim.kind_index("orcs_warship_ship"): 2, sim.kind_index("orcs_flagship_ship"): 1})
	sim.run_to_end([NavalAI.new(0, 2), NavalAI.new(1, 2)])
	return "" if sim.is_over() else "auto-resolve did not finish"


func test_time_limit_ends_the_battle() -> String:
	var sim := _sim()
	sim.add_ship(0, 0, 300, 300, 0.0)
	sim.add_ship(0, 1, 2100, 1000, PI)
	sim.set_stance(0, NavalSim.STANCE_RANGE)
	sim.set_stance(1, NavalSim.STANCE_RANGE)
	sim.k_dmg[0] = 0.0   # nobody can hurt anybody
	sim.k_armor[0] = 0.0
	sim.run_to_end()
	return "" if sim.is_over() and sim.winner == sim.defender else "a draw should go to the defender (%d)" % sim.winner
