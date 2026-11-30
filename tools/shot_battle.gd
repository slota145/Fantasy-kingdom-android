extends SceneTree
## Battle screenshots: deployment, a split squad, and the clash of the lines.
## xvfb-run -a godot --path . --rendering-driver opengl3 -s "$PWD/tools/shot_battle.gd" -- /tmp/battle [units] [--auto] [--terrain forest] [--siege] [--blight wasteland|scorched] [--spells] [--machines] [--tech]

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
	if args.has("--machines"):   # a siege with catapults and rams in the attacking army
		setup["walls"] = 2
		setup["wall_team"] = 1
		setup["comp0"] = {"knight": total / 4, "archer": total / 6, "catapult": 8, "ram": 6}
		setup["comp1"] = {"orc_warrior": total / 5, "axe_thrower": total / 6}
	if args.has("--tech"):   # blue: every upgrade at the top tier (armour glint, gold weapons, burning arrows)
		setup["tech0"] = {"armor": 3.0, "dmg_all": 0.1, "dmg_infantry": 0.2, "dmg_ranged": 0.3, "dmg_cavalry": 0.2}
		setup["tech1"] = {"armor": 1.0}
		setup["comp0"] = {"knight": total / 4, "archer": total / 6, "cavalry": total / 20}
		setup["comp1"] = {"orc_warrior": total / 5, "axe_thrower": total / 6}
	for t in 2:   # an army of your own: --comp0 knight:60,knight_elite:60 (blue) / --comp1 ... (red)
		var flag := "--comp%d" % t
		if args.has(flag):
			var comp := {}
			for part in String(args[args.find(flag) + 1]).split(","):
				var kv := part.split(":")
				comp[kv[0]] = int(kv[1])
			setup["comp%d" % t] = comp
	scene.start_battle(total, 300.0, setup)
	print("atlas ", scene.view._unit_mat.get_shader_parameter("atlas").get_size())
	await _shot(out + "_deploy.png")
	if args.has("--tech"):   # close-ups of the glint sweeping over the blue army
		var cam: Camera2D = scene._camera
		var blue := Vector2.ZERO
		var nb := 0
		for i in scene.sim.count:
			if scene.sim.team[i] == 0:
				blue += Vector2(scene.sim.px[i], scene.sim.py[i])
				nb += 1
		cam.zoom = Vector2(3.0, 3.0)
		cam.position = blue / maxf(nb, 1)
		for f in 4:
			await _shot(out + "_tech%d.png" % f, 12)
	var first := -1
	for id in scene.sim.squad_count:
		if scene.sim.sq_team[id] == 0 and scene.sim.kind_names[scene.sim.sq_kind[id]] == "knight":
			first = id
			break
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
	if args.has("--tech") and scene.sim.proj_count > 0:   # a close-up of burning arrows in flight
		var arrows := Vector2.ZERO
		for i in scene.sim.proj_count:
			arrows += Vector2(scene.sim.pr_ex[i], scene.sim.pr_ey[i])
		scene._speed = 0.25
		scene._camera.zoom = Vector2(3.0, 3.0)
		scene._camera.position = arrows / scene.sim.proj_count
		await _shot(out + "_arrows.png", 3)
		scene._speed = 4.0
	if args.has("--spells"):   # the hero's spells: the drag marker, the open spellbook, and cast effects
		scene._camera.zoom = Vector2(1.0, 1.0)
		scene._camera.position = Vector2(scene.sim.width * 0.5, scene.sim.height * 0.5)
		for i in 5:
			await process_frame
		var spells: PackedStringArray = scene.sim.spells.known[0]
		scene.sim.mana[0] = 500.0
		var center := Vector2(scene.sim.width * 0.5, scene.sim.height * 0.5)
		for k in mini(spells.size(), 4):   # cast a few right into the fight
			scene._queue_cast(StringName(spells[spells.size() - 1 - k]), center + Vector2(k * 70 - 100, k * 30 - 40))
		for i in 6:
			await process_frame
		scene._drag_spell = scene._bar[0]
		scene._drag_moved = true
		scene._drag_screen = scene.get_viewport_rect().size * 0.5 + Vector2(-150, -60)
		scene._overlay.queue_redraw()
		await _shot(out + "_spells.png", 2)
		scene._drag_spell = ""
		scene._toggle_book()
		await _shot(out + "_book.png", 5)
		scene._toggle_book()
	scene._camera.zoom = Vector2(1.2, 1.2)
	for i in 450:
		await process_frame
	scene._camera.position = Vector2(scene.sim.width * 0.5, scene.sim.height * 0.5)
	await _shot(out + "_clash.png", 5)
	if args.has("--machines"):   # the wall after the machines' work: breaches
		for i in 600:
			await process_frame
		print("breaches ", scene.sim.breaches, " gate ", scene.sim.gate_standing())
		scene._camera.zoom = Vector2(1.0, 1.0)
		scene._camera.position = Vector2(scene.sim.terrain.river_x[0], scene.sim.height * 0.5)
		await _shot(out + "_walls.png", 5)
	quit()
