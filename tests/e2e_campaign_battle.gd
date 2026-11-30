extends SceneTree
## Map -> "Fight" -> real battle (BattleSim) -> back to the map with the outcome.
## godot --headless --path . -s res://tests/e2e_campaign_battle.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	gs.campaign = Campaign.new_game({"seed": 42, "provinces": 60, "map_type": "continents", "continents": 3, "ai_count": 3})
	var c: Campaign = gs.campaign
	var cap: int = c.player()["capital"]
	var army: Dictionary = c.army_of(0, cap)
	army["units"] = {"knight": 60, "archer": 20}
	c.player()["res"]["mana"] = 80.0
	var target := -1
	for q in c.map.neighbors[cap]:
		if c.owner[q] == -1:
			target = q
	change_scene_to_file("res://scenes/world/world_map.tscn")
	await process_frame
	await process_frame
	current_scene._fight(army["id"], target)
	await process_frame
	await process_frame
	var battle := current_scene
	print("E2E battle scene=", battle.name, " campaign_mode=", battle.campaign_mode, " allies=", battle.sim.alive_count[0],
			" enemies=", battle.sim.alive_count[1], " mana=", battle.sim.mana[0], " max=", battle.sim.mana_cap[0])
	battle._start_fight()   # skip the deployment
	battle._speed = 4.0
	battle._queue_cast(&"fireball", Vector2(battle.sim.width * 0.6, battle.sim.height * 0.5))
	var t0 := Time.get_ticks_msec()
	while not battle.sim.is_over() and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	print("E2E battle over=", battle.sim.is_over(), " winner=", battle.sim.winner, " survivors=", battle.sim.survivors(0),
			" mana left=", battle.sim.mana[0])
	battle._back_to_map(false)
	await process_frame
	await process_frame
	await process_frame
	var map_scene := current_scene
	print("E2E back on map=", map_scene.name, " owner=", c.owner[target], " army there=", c.army_of(0, target).get("units", {}),
			" mana=", c.player()["res"]["mana"], " popup=", map_scene._popup_label.text.replace("\n", " | "))
	quit()
