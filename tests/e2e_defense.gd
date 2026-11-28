extends SceneTree
## AI attacks the player -> defence prompt -> "Defend" -> battle as the defender -> back -> turn finishes.
## Also splits and merges an army. godot --headless --path . -s res://tests/e2e_defense.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	gs.campaign = Campaign.new_game({"seed": 42, "provinces": 60, "map_type": "continents", "continents": 3,
			"ai_count": 3, "ai_aggression": 2})
	var c: Campaign = gs.campaign
	var cap: int = c.player()["capital"]
	var next: int = c.map.neighbors[cap][0]
	c.owner[next] = 1
	c._add_army(1, next, {"orc_warrior": 70, "goblin": 40, "troll": 4})
	c.diplomacy.declare_war(1, 0)
	var mine: Dictionary = c.army_of(0, cap)
	mine["units"] = {"knight": 40, "archer": 20}
	change_scene_to_file("res://scenes/world/world_map.tscn")
	await process_frame
	await process_frame
	var s := current_scene
	# split + merge through the UI
	s._open_split(mine["id"])
	(s._split_sliders["knight"] as HSlider).value = 10
	s._do_split(mine["id"])
	print("E2E split: armies here=", s._player_armies(cap).size(), " selected units=", c.army_by_id(s.sel_army)["units"])
	var other: int = s.sel_army
	c.merge_armies(mine["id"], other)
	print("E2E merged: armies here=", s._player_armies(cap).size(), " units=", mine["units"])
	s._end_turn()
	print("E2E defence prompt=", s._popup.visible, " pending=", c.pending_defenses.size(), " text=", s._popup_label.text.replace("\n", " | "))
	if c.pending_defenses.is_empty():
		quit(1)
		return
	s._defend_fight(c.pending_defenses[0])
	await process_frame
	await process_frame
	var battle := current_scene
	print("E2E battle defends=", battle.campaign_mode, " allies=", battle.sim.alive_count[0], " enemies=", battle.sim.alive_count[1])
	battle._start_fight()   # skip the deployment
	battle._speed = 4.0
	var t0 := Time.get_ticks_msec()
	while not battle.sim.is_over() and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	print("E2E battle winner=", battle.sim.winner)
	battle._back_to_map(false)
	for i in 4:
		await process_frame
	var map_scene := current_scene
	print("E2E back: popup=", map_scene._popup_label.text.replace("\n", " | "), " owner of capital=", c.owner[cap])
	# OK on the defence result continues the turn
	(map_scene._popup_buttons.get_child(0) as Button).pressed.emit()
	await process_frame
	print("E2E after OK: ending_turn=", c.ending_turn, " turn=", c.turn, " popup=", map_scene._popup_label.text.replace("\n", " | "))
	quit()
