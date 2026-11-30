extends SceneTree
## Touch in a battle (regression: the ground swallowed every touch): drag the camera, select a squad while
## deploying, cast a spell with a tap. godot --path . -s res://tests/e2e_battle_touch.gd (needs a display: xvfb-run)

func _initialize() -> void:
	_run.call_deferred()


func _push(e: InputEvent) -> void:
	root.push_input(e)
	await process_frame


func _touch(pos: Vector2, pressed: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = pos
	t.pressed = pressed
	await _push(t)


func _tap(pos: Vector2) -> void:
	await _touch(pos, true)
	await _touch(pos, false)


func _run() -> void:
	var scene: Node = (load("res://scenes/battle/battle.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for i in 5:
		await process_frame
	var fails := 0
	# deployment: tap one of your squads
	# a squad well inside the screen (the random test army can put one off-screen or under the HUD buttons)
	var safe := Rect2(Vector2(160, 110), scene.get_viewport().get_visible_rect().size - Vector2(320, 260))
	var sq := -1
	var screen := Vector2.ZERO
	for id in scene.sim.squad_count:
		var p: Vector2 = scene.get_canvas_transform() * scene.sim.squad_center(id)
		if scene.sim.sq_team[id] == 0 and (sq < 0 or safe.has_point(p)):
			sq = id
			screen = p
	await _tap(screen)
	print("E2E select squad: ", scene._sel_squad == sq)
	fails += 0 if scene._sel_squad == sq else 1
	scene._select_squad(-1)
	scene._start_fight()
	await process_frame
	# drag the camera
	var before: Vector2 = scene._camera.position
	await _touch(Vector2(640, 360), true)
	for k in 5:
		var d := InputEventScreenDrag.new()
		d.index = 0
		d.position = Vector2(640 - 20 * (k + 1), 360)
		d.relative = Vector2(-20, 0)
		await _push(d)
	await _touch(Vector2(540, 360), false)
	var moved: bool = scene._camera.position.x > before.x + 50.0
	print("E2E drag camera: ", moved)
	fails += 0 if moved else 1
	# a spell: pick it, tap the field
	scene.sim.mana[0] = 100.0
	scene._select_spell(&"fireball")
	await _tap(Vector2(640, 360))
	for i in 10:
		await process_frame
	var cast: bool = scene.sim.mana[0] < 100.0
	print("E2E cast spell: ", cast)
	fails += 0 if cast else 1
	print("E2E touch: ", "OK" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
