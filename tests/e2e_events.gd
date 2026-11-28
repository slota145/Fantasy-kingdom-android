extends SceneTree
## Drives the random-event popup headless: an event waits at the start of a turn, "End turn" shows it first,
## a choice is paid and applied, then the turn can end.
## godot --headless --path . -s res://tests/e2e_events.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	gs.campaign = Campaign.new_game({"seed": 42, "provinces": 60, "map_type": "continents", "continents": 3,
			"ai_count": 3, "events": 3})
	var c: Campaign = gs.campaign
	c.turn = 10
	c.random_events.pending.append(c.random_events.make_event(0, "mercenaries"))
	var scene: Node = (load("res://scenes/world/world_map.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	print("E2E event shown on load=", scene._event_panel.visible, " title=", scene._event_title.text,
			" choices=", scene._event_choices.get_child_count())
	var gold_before: float = c.player()["res"]["gold"]
	var units_before := 0
	for a in c.armies:
		if a["faction"] == 0:
			units_before += AutoBattle.count(a["units"])
	(scene._event_choices.get_child(0) as Button).pressed.emit()   # hire
	await process_frame
	var units_after := 0
	for a in c.armies:
		if a["faction"] == 0:
			units_after += AutoBattle.count(a["units"])
	print("E2E hired: gold ", gold_before, " -> ", c.player()["res"]["gold"], " soldiers ", units_before, " -> ",
			units_after, " panel=", scene._event_panel.visible, " pending=", c.random_events.pending.size())
	var turns := 0
	for i in 12:   # frequent events: play turns, answering whatever comes with the last choice
		scene._end_turn()
		for k in 40:
			await process_frame
			if scene._event_panel.visible:
				var n: int = scene._event_choices.get_child_count()
				(scene._event_choices.get_child(n - 1) as Button).pressed.emit()
			elif scene._popup.visible:
				(scene._popup_buttons.get_child(scene._popup_buttons.get_child_count() - 1) as Button).pressed.emit()
		turns += 1
	print("E2E turns=", turns, " now turn=", c.turn, " pending=", c.random_events.pending.size(), " mods=", c.random_events.mods.size())
	quit()
