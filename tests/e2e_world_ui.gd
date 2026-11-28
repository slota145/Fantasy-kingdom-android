extends SceneTree
## Drives the world map UI headless: tap the army, tap a neutral neighbour twice (plan + confirm),
## auto-resolve the battle, end turns. godot --headless --path . -s res://tests/e2e_world_ui.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	gs.campaign = Campaign.new_game({"seed": 42, "provinces": 60, "map_type": "continents", "continents": 3, "ai_count": 3})
	var scene: Node = (load("res://scenes/world/world_map.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var c: Campaign = gs.campaign
	var cap: int = c.player()["capital"]
	var army: Dictionary = c.army_of(0, cap)
	army["units"] = {"knight": 150, "archer": 50}
	var target := -1
	for q in c.map.neighbors[cap]:
		if c.owner[q] == -1:
			target = q
	scene._on_tap(scene.view.province_pos(cap))
	print("E2E army selected=", scene.sel_army == army["id"], " reachable=", c.reachable(army).size())
	scene._on_tap(scene.view.province_pos(target))
	print("E2E plan=", scene.plan_path)
	scene._on_tap(scene.view.province_pos(target))   # confirm
	for i in 30:
		await process_frame
	print("E2E prebattle popup=", scene._popup.visible, " text=", scene._popup_label.text.replace("\n", " | "))
	scene._auto_battle(army["id"], target)
	await process_frame
	print("E2E conquered=", c.owner[target] == 0, " result=", scene._popup_label.text.replace("\n", " | "))
	scene._popup.visible = false
	for t in 5:
		scene._end_turn()
		scene._popup.visible = false
	print("E2E turn=", c.turn, " provinces=", Array(c.owner).count(0))
	quit()
