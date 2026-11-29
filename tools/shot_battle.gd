extends SceneTree
## Battle screenshots: deployment, a split squad, and the clash of the lines.
## xvfb-run -a godot --path . --rendering-driver opengl3 -s "$PWD/tools/shot_battle.gd" -- /tmp/battle [units] [--auto] [--terrain forest] [--siege] [--blight wasteland|scorched]

func _initialize() -> void:
	_run.call_deferred()


func _shot(path: String, frames: int = 20) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func _run() -> void:
	TranslationServer.set_locale("pl")
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var total := int(args[1]) if args.size() > 1 else 300
	var scene: Node = (load("res://scenes/battle/battle.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var setup := {}
	if args.has("--terrain"):   # the province terrain of the battlefield (else a random one)
		setup["terrain"] = args[args.find("--terrain") + 1]
	if args.has("--blight"):   # the undead's wasteland / the demons' scorched earth under the field
		setup["blight"] = Vector2(1.0, 1.0 if args[args.find("--blight") + 1] == "scorched" else 0.5)
	if args.has("--siege"):   # the enemy holds a level-2 castle
		setup["walls"] = 2
	scene.start_battle(total, 300.0, setup)
	print("atlas ", scene.view._unit_mat.get_shader_parameter("atlas").get_size())
	await _shot(out + "_deploy.png")
	var first := -1
	for id in scene.sim.squad_count:
		if scene.sim.sq_team[id] == 0 and scene.sim.kind_names[scene.sim.sq_kind[id]] == "knight":
			first = id
	scene._select_squad(first)
	scene._split_selected()
	await _shot(out + "_split.png")
	scene._start_fight()
	scene._set_auto(args.has("--auto"))   # both armies led by the battle AI
	scene._speed = 4.0
	scene._fit_camera(true)
	for i in 250:
		await process_frame
	await _shot(out + "_overview.png", 5)
	scene._camera.zoom = Vector2(1.2, 1.2)
	for i in 450:
		await process_frame
	scene._camera.position = Vector2(scene.sim.width * 0.5, scene.sim.height * 0.5)
	await _shot(out + "_clash.png", 5)
	quit()
