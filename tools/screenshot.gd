extends SceneTree
## Screenshot a scene (needs a display: xvfb-run on servers).
## xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tools/screenshot.gd -- <scene.tscn> <out.png> [locale] [frames]
## tools/ has .gdignore, so run it via an absolute path: -s "$PWD/tools/screenshot.gd".

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var scene_path := args[0]
	var out := args[1]
	if args.size() > 2:
		TranslationServer.set_locale(args[2])
	if args.has("--campaign"):   # scenes that need a running campaign (the world map)
		root.get_node("GameState").campaign = Campaign.new_game({"seed": 42, "provinces": 60, "map_type": "continents",
				"continents": 3, "fog": not args.has("--no-fog"),
				"ai_count": int(args[args.find("--ai") + 1]) if args.has("--ai") else 3})
	if args.has("--event"):   # world map: a pending random event (key after the flag) shows its popup
		var camp = root.get_node("GameState").campaign
		camp.turn = 10
		camp.random_events.pending.append(camp.random_events.make_event(0, args[args.find("--event") + 1]))
	var scene := (load(scene_path) as PackedScene).instantiate()
	root.add_child(scene)
	var frames := int(args[3]) if args.size() > 3 else 10
	if args.has("--turns"):   # world map: let the AI play a few turns first
		var camp = root.get_node("GameState").campaign
		for t in 8:
			camp.end_turn()
	for i in frames:
		await process_frame
	if args.has("--capital"):   # world map: centre on faction N's capital (e.g. to see another race's castle)
		var camp = root.get_node("GameState").campaign
		scene.camera.position = scene.view.province_pos(camp.factions[int(args[args.find("--capital") + 1])]["capital"])
		for i in 3:
			await process_frame
	if args.has("--terrain"):   # world map: centre on the first province of that terrain (e.g. desert)
		var camp = root.get_node("GameState").campaign
		var t: String = args[args.find("--terrain") + 1]
		for p in camp.map.province_count:
			if camp.map.terrain[p] == t:
				scene.camera.position = scene.view.province_pos(p)
				break
		for i in 3:
			await process_frame
	if args.has("--river"):   # world map: centre on the mouth of river N
		var camp = root.get_node("GameState").campaign
		var r: PackedVector2Array = camp.map.rivers[int(args[args.find("--river") + 1]) % camp.map.rivers.size()]
		scene.camera.position = r[r.size() - 1] * WorldMapView.CELL_PX
		for i in 3:
			await process_frame
	if args.has("--zoom"):   # world map: camera zoom (e.g. 0.3 to see a whole continent)
		var z := float(args[args.find("--zoom") + 1])
		scene.camera.zoom = Vector2(z, z)
		for i in 3:
			await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
