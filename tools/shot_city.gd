extends SceneTree
## Screenshots of the city screen tabs: xvfb-run -a godot --path . --rendering-driver opengl3 -s "$PWD/tools/shot_city.gd" -- /tmp/city [race] [--tech]   (writes /tmp/city_<tab>.png; env SHOT_UNIT=<unit> for the recruit preview)
func _initialize() -> void:
	_run.call_deferred()
func _shot(path: String) -> void:
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
func _run() -> void:
	TranslationServer.set_locale("pl")
	var gs: Node = root.get_node("GameState")
	gs.campaign = Campaign.new_game({"seed": 42, "provinces": 60, "map_type": "continents", "continents": 3, "ai_count": 3, "fog": false,
			"race": OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "light"})
	var c: Campaign = gs.campaign
	for k in c.player()["res"]:
		c.player()["res"][k] = 900.0
	var cap: int = c.player()["capital"]
	c.buildings[cap].append("stables")
	if OS.get_cmdline_user_args().has("--tech"):   # every technology: the stage 2 buildings, siege machines
		for k: String in Research.all():
			c.research.state[0]["done"].append(k)
		c.research._cache.clear()
		c.buildings[cap].append("siege_workshop")
	change_scene_to_file("res://scenes/world/world_map.tscn")
	await process_frame
	await process_frame
	var s := current_scene
	var out := OS.get_cmdline_user_args()[0]
	await _shot(out + "_panel.png")
	for t in ["overview", "build", "recruit"]:
		s._city.open(c, cap, t)
		await _shot(out + "_" + t + ".png")
	s._city._unit = "catapult" if OS.get_cmdline_user_args().has("--tech") else "cavalry"
	if OS.get_environment("SHOT_UNIT") != "":   # env SHOT_UNIT=ent: that unit in the recruit preview
		s._city._unit = OS.get_environment("SHOT_UNIT")
	s._city._amount = 5
	s._city._rebuild()
	for i in 70:
		await process_frame
	await _shot(out + "_recruit2.png")
	# upgraded barracks: paladins, and upgrading the knights of the army here
	c.player()["res"]["gold"] = 2000.0
	c.upgrade_building(0, cap, "barracks")
	s._city._unit = "knight_elite"
	s._city._rebuild()
	for i in 70:
		await process_frame
	await _shot(out + "_elite.png")
	s._city.open(c, cap, "build")
	await _shot(out + "_build2.png")
	if c.is_coastal(cap):   # ships: before the port (needs), then with a port and a flagship needing the upgrade
		s._city.open(c, cap, "ships")
		await _shot(out + "_ships0.png")
		(c.buildings[cap] as Array).append("port")
		c.build_ships(0, cap, c.ship_roster(0)[1], 2)
		s._city.open(c, cap, "ships")
		await _shot(out + "_ships.png")
		s._city._ship = c.ship_roster(0)[2]
		s._city._rebuild()
		await _shot(out + "_ships2.png")
		s._city.open(c, cap, "build")
		s._city.get_child(1).get_child(0).get_child(2).get_child(0).scroll_vertical = 2000
		await _shot(out + "_build3.png")
	quit()
