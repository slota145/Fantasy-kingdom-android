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
	sim.spells.set_hero(0, ["fireball"], 100.0, 100.0)
	if not sim.cast(&"fireball", Vector2(600, 350), 0):
		return "cast failed"
	if sim.hp[near_enemy] >= 100.0:
		return "enemy in radius not damaged"
	if sim.hp[far_enemy] < 100.0 or sim.hp[friend] < 100.0:
		return "fireball hit a unit it should not"
	return "" if sim.mana[0] == 100.0 - float(BattleSpells.data(&"fireball")["mana"]) else "mana not spent"


func test_cast_needs_mana() -> String:
	var sim := _sim()
	sim.add_unit(0, 1, 600, 350)
	if sim.cast(&"fireball", Vector2(600, 350), 0):
		return "no hero: no spells"
	sim.spells.set_hero(0, ["lightning"], 10.0, 100.0)
	if sim.cast(&"fireball", Vector2(600, 350), 0):
		return "a spell the hero does not know"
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


func test_healer_heals_wounded_ally() -> String:
	var sim := _sim()
	var healer := sim.add_unit_type("healer", {"hp": 50, "damage": 0, "heal": 20, "range": 150, "radius": 9,
			"speed": 40, "cooldown": 1.0, "hit_event": "cast"}, _sheet())
	var h := sim.add_unit(healer, 0, 500, 350)
	var hurt := sim.add_unit(0, 0, 560, 350)
	sim.hp[hurt] = 30.0
	sim.add_unit(0, 1, 1150, 650)   # a far enemy so the battle is on
	for n in 60:
		sim.step()
	return "" if sim.hp[hurt] > 30.0 and sim.alive[h] == 1 else "healer did not heal (hp %.1f)" % sim.hp[hurt]


func test_charge_hits_harder() -> String:
	var dmg := []
	for charge in [1.0, 3.0]:
		var sim := _sim(3)
		var rider := sim.add_unit_type("rider", {"hp": 300, "damage": 20, "range": 6, "radius": 9, "speed": 80,
				"cooldown": 5.0, "charge": charge}, _sheet())
		sim.add_unit(rider, 0, 200, 350)
		var target := sim.add_unit(0, 1, 600, 350)
		sim.cooldown[sim.count - 2] = 0.0
		var before := sim.hp[target]
		for n in 200:
			sim.step()
			if sim.hp[target] < before:
				break
		dmg.append(before - sim.hp[target])
	return "" if dmg[1] > dmg[0] * 2.0 else "charge should multiply the first blow: %s" % [dmg]


func test_flyers_pass_over_ground_units() -> String:
	var sim := _sim()
	var flyer := sim.add_unit_type("flyer", {"hp": 100, "damage": 10, "range": 6, "radius": 9, "speed": 40,
			"cooldown": 1.0, "fly": true}, _sheet())
	var f := sim.add_unit(flyer, 0, 600, 350)
	var g := sim.add_unit(0, 0, 600, 350)   # same spot, but one flies
	for n in 10:
		sim.step()
	var d := Vector2(sim.px[f] - sim.px[g], sim.py[f] - sim.py[g]).length()
	return "" if d < 2.0 else "a flyer and a ground unit should not push each other (%.1f apart)" % d


func test_squads_split_merge_and_formation() -> String:
	var sim := _sim()
	var sq := sim.add_squad(0, 0, 20, Vector2(300, 350))
	var other := sim.split_squad(sq)
	if other < 0 or sim.squad_units(sq).size() != 10 or sim.squad_units(other).size() != 10:
		return "split should give two squads of 10"
	if not sim.merge_squads(sq, other) or sim.squad_units(sq).size() != 20:
		return "merge should give the squad back"
	var r := sim.squad_rect(sq)
	return "" if r.size.x > 0 and r.size.y > r.size.x else "a formation should be wider than deep: %s" % r


func test_hold_order_keeps_the_post() -> String:
	var sim := _sim()
	var mine := sim.add_squad(0, 0, 10, Vector2(200, 350))
	sim.add_squad(1, 0, 10, Vector2(1000, 350))
	sim.order_squad(mine, BattleSim.ORDER_HOLD)
	var before := sim.squad_center(mine)
	for n in 60:
		sim.step()
	var moved := sim.squad_center(mine).distance_to(before)
	return "" if moved < 10.0 else "a holding squad should stay while the enemy is far (moved %.1f)" % moved


func test_move_order_walks_to_the_point() -> String:
	var sim := _sim()
	var mine := sim.add_squad(0, 0, 10, Vector2(200, 200))
	sim.add_squad(1, 0, 10, Vector2(1100, 650))
	sim.order_squad(mine, BattleSim.ORDER_HOLD, Vector2(400, 500))
	for n in 200:
		sim.step()
	var d := sim.squad_center(mine).distance_to(Vector2(400, 500))
	return "" if d < 20.0 else "the squad should stand at the ordered point (%.1f away)" % d


func test_holding_unit_hits_back_far_from_its_post() -> String:
	# regression: a holding unit used to walk back to its post while an enemy beside it kept hitting it
	var sim := _sim()
	var s := sim.add_squad(0, 0, 1, Vector2(300, 350))
	sim.order_squad(s, BattleSim.ORDER_HOLD, Vector2(300, 350))
	var u := sim.squad_units(s)[0]
	sim.px[u] = 700.0   # dragged far away from the post
	sim.add_unit(0, 1, 715.0, 350.0)
	var enemy := sim.count - 1
	sim.hp[u] = 10000.0   # survives to fight back
	_run(sim, 6.0)
	return "" if sim.hp[enemy] < sim.k_hp[0] else "the holding unit should fight the enemy next to it"


func test_move_order_marches_past_enemies() -> String:
	var sim := _sim()
	var s := sim.add_squad(0, 0, 4, Vector2(200, 200))
	sim.add_squad(1, 0, 4, Vector2(500, 500))   # off to the side of the march
	sim.order_squad(s, BattleSim.ORDER_MOVE, Vector2(900, 200))
	_run(sim, 18.0)
	var c := sim.squad_center(s)
	return "" if c.distance_to(Vector2(900, 200)) < 60.0 else "the squad should reach its post, at %s" % c


func test_ai_archers_step_back_from_melee() -> String:
	var sim := _sim()
	var archers := sim.add_squad(1, 1, 10, Vector2(800, 350))
	sim.add_squad(0, 0, 10, Vector2(730, 350))   # melee right in front of them
	var ai := BattleAI.new(sim, 1, 1)
	var before := sim.squad_center(archers).x
	for i in 40:
		ai.think()
		sim.step()
	return "" if sim.squad_center(archers).x > before + 40.0 else "AI archers should back away from melee"


func test_ai_fireball_finds_the_crowd() -> String:
	var sim := _sim()
	sim.add_squad(0, 0, 16, Vector2(900, 350))   # a crowd
	for i in 12:   # and scattered loners
		sim.add_unit(0, 0, 100.0 + i * 70.0, 60.0)
	sim.add_squad(1, 0, 4, Vector2(200, 600))
	sim.spells.set_hero(1, ["fireball"], 30.0, 30.0)
	sim.mana_regen = 0.0
	var ai := BattleAI.new(sim, 1, 1)
	while sim.ticks < BattleAI.SPELL_EVERY[1]:
		ai.think()
		sim.step()
	if sim.mana[1] >= 30.0:
		return "the AI should have cast its fireball"
	var hurt := 0
	for i in sim.count:
		if sim.team[i] == 0 and sim.hp[i] < sim.k_hp[0]:
			hurt += 1
	return "" if hurt >= 6 else "the fireball should hit the crowd, hurt %d" % hurt


func test_ai_weaker_army_waits() -> String:
	var sim := _sim()
	var mine := sim.add_squad(1, 0, 8, Vector2(1000, 350))
	sim.add_squad(0, 0, 30, Vector2(200, 350))
	var ai := BattleAI.new(sim, 1, 1)
	if not ai.defensive:
		return "8 against 30 should defend"
	var start := sim.squad_center(mine)
	for i in 100:
		ai.think()
		sim.step()
	return "" if sim.squad_center(mine).distance_to(start) < 40.0 else "the weaker army should hold its ground"


func test_necromancer_raises_the_fallen() -> String:
	var sim := _sim()
	var necro := sim.add_unit_type("necro", {"hp": 50, "damage": 0, "range": 150, "radius": 9, "speed": 38,
			"cooldown": 1.0, "raise": "melee", "hit_event": "cast"}, _sheet())
	var n := sim.add_unit(necro, 1, 600, 350)
	for i in 4:   # four enemies fall right next to it
		var e := sim.add_unit(0, 0, 640 + i * 20, 350)
		sim._damage(e, 1e6)
	sim.add_unit(0, 0, 100, 650)   # someone left to fight
	var before := sim.alive_count[1]
	for t in int(8.0 / BattleSim.TICK):
		sim.step()
	if sim.raised < 2:
		return "the necromancer should raise the fallen (raised %d)" % sim.raised
	if sim.alive_count[1] < before + 2:
		return "raised skeletons join the necromancer's side"
	return "" if int(sim.survivors(1).get("melee", 0)) >= 2 else "raised soldiers count as survivors"


func test_bursting_bolt_hits_a_crowd() -> String:
	var sim := _sim()
	var lich := sim.add_unit_type("lich", {"hp": 100, "damage": 20, "range": 220, "radius": 10, "speed": 40,
			"cooldown": 2.0, "projectile": true, "projectile_speed": 300, "splash": 40, "hit_event": "release"}, _sheet())
	var shooter := sim.add_unit(lich, 1, 300, 350)
	var crowd: PackedInt32Array = []
	for i in 6:
		crowd.append(sim.add_unit(0, 0, 500 + (i % 3) * 14, 340 + (i / 3) * 14))
	sim._rebuild_grid()
	sim._spawn_arrow(shooter, crowd[0])
	sim.pr_ex[0] = sim.px[crowd[0]]
	sim.pr_ey[0] = sim.py[crowd[0]]
	for t in 40:
		sim._update_projectiles()
	var hurt := 0
	for u in crowd:
		if sim.hp[u] < sim.k_hp[0]:
			hurt += 1
	return "" if hurt >= 4 else "the bolt should burst over the crowd (hurt %d)" % hurt


func test_poison_breath_keeps_hurting() -> String:
	var sim := _sim()
	var dragon := sim.add_unit_type("dragon", {"hp": 300, "damage": 10, "range": 110, "radius": 18, "speed": 0,
			"cooldown": 99, "projectile": true, "projectile_speed": 200, "splash": 40, "splash_damage": 0.5,
			"poison": 5, "poison_time": 4, "hit_event": "release"}, _sheet())
	var d := sim.add_unit(dragon, 1, 400, 350)
	var a := sim.add_unit(0, 0, 500, 350)
	var b := sim.add_unit(0, 0, 515, 360)   # beside the target: caught in the cloud
	sim.k_armor[0] = 20.0   # armour stops the hit, not the poison
	sim._rebuild_grid()
	sim._spawn_arrow(d, a)
	sim.pr_ex[0] = 500.0
	sim.pr_ey[0] = 350.0
	for n in 20:
		sim._update_projectiles()
	if sim.poison_t[a] <= 0.0 or sim.poison_t[b] <= 0.0:
		return "the target and its neighbour should be poisoned"
	var hp_before: float = sim.hp[b]
	sim.k_speed[0] = 0.0
	for n in int(3.0 / BattleSim.TICK):
		sim.step()
	return "" if sim.hp[b] < hp_before - 10.0 else "poison should keep hurting through armour (%.1f -> %.1f)" % [hp_before, sim.hp[b]]


func test_succubus_charms_then_it_wears_off() -> String:
	var sim := _sim()
	var succ := sim.add_unit_type("succ", {"hp": 60, "damage": 0, "range": 160, "radius": 10, "speed": 0,
			"cooldown": 1.0, "charm_time": 2, "charm_max_hp": 150, "hit_event": "cast"}, _sheet())
	sim.add_unit(succ, 1, 300, 350)
	var victim := sim.add_unit(0, 0, 420, 350)
	sim.add_unit(0, 0, 1100, 650)   # an enemy far away keeps the battle going
	sim.k_speed[0] = 0.0
	var charmed := false
	for t in int(3.0 / BattleSim.TICK):
		sim.step()
		if sim.team[victim] == 1:
			charmed = true
			break
	if not charmed:
		return "the succubus should charm the soldier next to her"
	if sim.alive_count[0] != 1 or sim.alive_count[1] != 2:
		return "a charmed soldier counts for its new side (%s)" % sim.alive_count
	if int(sim.survivors(0).get("melee", 0)) != 2:
		return "survivors are counted by their own side"
	sim.cooldown[0] = 99.0   # no second charm: watch this one wear off
	for t in int(2.5 / BattleSim.TICK):
		sim.step()
	return "" if sim.team[victim] == 0 else "the charm should wear off"


func test_burning_cleave_hits_around() -> String:
	var sim := _sim()
	var lord := sim.add_unit_type("lord", {"hp": 400, "damage": 30, "range": 12, "radius": 18, "speed": 0,
			"cooldown": 1.0, "splash": 45, "splash_damage": 0.5, "burn": 4, "burn_time": 3, "hit_event": "hit"}, _sheet())
	sim.add_unit(lord, 1, 400, 350)
	var a := sim.add_unit(0, 0, 432, 350)
	var b := sim.add_unit(0, 0, 450, 380)   # next to the target
	sim.k_speed[0] = 0.0
	sim.k_dmg[0] = 0.0
	for t in int(1.5 / BattleSim.TICK):
		sim.step()
	if sim.hp[b] >= sim.k_hp[0]:
		return "the blow should also hit the soldier beside the target"
	return "" if sim.on_fire[b] == 1 and sim.poison_t[b] > 0.0 else "the blow should set it on fire"


func test_runic_shield_adds_armour() -> String:
	var sim := _sim()
	var smith := sim.add_unit_type("smith", {"hp": 70, "damage": 0, "range": 150, "radius": 10, "speed": 0,
			"cooldown": 1.0, "shield": 5, "shield_time": 3, "shield_radius": 60, "hit_event": "cast"}, _sheet())
	sim.add_unit(smith, 0, 300, 350)
	var a := sim.add_unit(0, 0, 400, 350)
	var b := sim.add_unit(0, 0, 420, 370)
	sim.hp[a] = 50.0   # wounded: the smith goes for it
	sim.add_unit(0, 1, 1100, 650)   # an enemy far away keeps the battle going
	sim.k_speed[0] = 0.0
	for t in int(2.0 / BattleSim.TICK):
		sim.step()
	if sim.shield_t[a] <= 0.0 or sim.shield_t[b] <= 0.0:
		return "the wounded soldier and its neighbour should be shielded"
	var before := sim.hp[b]
	sim._damage(b, 20.0)   # armour 4 + shield 5: 11 gets through
	return "" if absf(before - sim.hp[b] - 11.0) < 0.01 else "the shield should stop 9 of 20 (lost %.1f)" % (before - sim.hp[b])
