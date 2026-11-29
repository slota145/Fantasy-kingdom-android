extends SceneTree
## Map -> naval pre-battle "Fight" -> real naval battle (NavalSim, Auto) -> back to the map with the outcome;
## then an AI fleet attacks the player's fleet at the turn's end -> "Defend" -> battle -> map, the turn goes on.
## godot --headless --path . -s res://tests/e2e_naval_battle.gd   (prints "E2E naval battle: OK")

var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("E2E naval battle ", what, ": ", "ok" if cond else "FAILED")
	_ok = _ok and cond


func _fight_to_end(battle: Node) -> void:
	battle._set_waiting(false)
	battle._set_auto(true)
	battle._speed = 4.0
	var t0 := Time.get_ticks_msec()
	while not battle.sim.is_over() and Time.get_ticks_msec() - t0 < 120000:
		await process_frame


func _run() -> void:
	TranslationServer.set_locale("en")
	var gs: Node = root.get_node("GameState")
	gs.campaign = Campaign.new_game({"seed": 42, "provinces": 60, "map_type": "continents", "continents": 3, "ai_count": 3})
	var c: Campaign = gs.campaign
	c.player()["res"]["mana"] = 60.0
	# our fleet and an enemy fleet in neighbouring zones, at war
	var z := -1
	var other := -1
	for q in c.map.sea_count:
		if c.map.sea_neighbors[q].size() > 0:
			z = q
			other = c.map.sea_neighbors[q][0]
			break
	var foe := 1
	c.diplomacy.declare_war(0, foe)
	var mine := c._add_fleet(0, z, {c.ship_roster(0)[1]: 4, c.ship_roster(0)[2]: 1})
	c._add_fleet(foe, other, {c.ship_roster(foe)[1]: 2})
	change_scene_to_file("res://scenes/world/world_map.tscn")
	await process_frame
	await process_frame
	current_scene._naval_fight(mine["id"], other, false)
	await process_frame
	await process_frame
	var battle := current_scene
	_check(battle.name == "NavalBattle" and battle.campaign_mode, "scene")
	_check(battle.sim.active_count(0) == 5 and battle.sim.active_count(1) == 2, "fleets")
	await _fight_to_end(battle)
	_check(battle.sim.is_over(), "battle over")
	print("E2E naval battle winner=", battle.sim.winner, " ours=", battle.sim.ships_left(0))
	var won: bool = battle.sim.winner == 0
	battle._back_to_map(false)
	for i in 4:
		await process_frame
	var map_scene := current_scene
	_check(map_scene.name != "NavalBattle", "back on the map")
	_check(not won or (c.fleet_by_id(mine["id"]).get("zone", -1) == other and c.hostile_fleets(0, other).is_empty()), "outcome applied")
	_check(map_scene._popup.visible, "result shown")

	# an AI fleet attacks ours during the AI's turn: the player defends
	var ours := c.fleet_by_id(mine["id"])
	if ours.is_empty():
		ours = c._add_fleet(0, z, {c.ship_roster(0)[1]: 2})
	var nz: int = c.map.sea_neighbors[ours["zone"]][0]
	var raider := c._add_fleet(foe, nz, {c.ship_roster(foe)[1]: 2})
	c.ending_turn = true
	c.queue_naval_defense(raider["id"], ours["zone"])
	gs.save_campaign()
	map_scene._continue_turn()
	await process_frame
	_check(map_scene._popup.visible and map_scene._popup_label.text.contains("attacks your fleet"), "defence prompt")
	map_scene._naval_fight(raider["id"], ours["zone"], true)
	c.pending_defenses.pop_front()
	await process_frame
	await process_frame
	battle = current_scene
	_check(battle.name == "NavalBattle" and battle.campaign_mode, "defence battle scene")
	await _fight_to_end(battle)
	battle._back_to_map(false)
	for i in 4:
		await process_frame
	_check(current_scene.name != "NavalBattle" and current_scene._popup.visible, "defence result shown")
	print("E2E naval battle: ", "OK" if _ok else "FAILED")
	quit()
