extends SceneTree
## World map cost: xvfb-run -a godot --path . --rendering-driver opengl3 -s "$PWD/tools/bench_map.gd" -- 160 [zoom] [decor|rivers|map|markers]
## Prints setup time, average frame time while the camera pans, and the cost of one refresh (a tap).
## Software GL in the container exaggerates fill cost — compare variants, not absolute numbers.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 160
	var z := float(args[1]) if args.size() > 1 else 0.9
	var t := Time.get_ticks_msec()
	var gs: Node = root.get_node("GameState")
	gs.campaign = Campaign.new_game({"seed": 42, "provinces": n, "map_type": "continents", "continents": 3,
			"ai_count": 5, "fog": true})
	var t_gen := Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	var scene: Node = (load("res://scenes/world/world_map.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var t_scene := Time.get_ticks_msec() - t
	scene.camera.zoom = Vector2(z, z)
	var hide := args[2] if args.size() > 2 else ""   # decor / rivers / map / markers: hide that layer
	for c in scene.view.get_children():
		if (hide == "decor" and c is MultiMeshInstance2D) or (hide == "map" and c is Sprite2D) \
				or (hide == "rivers" and c == scene.view._rivers) or (hide == "markers" and c == scene.view._markers):
			c.visible = false
	for i in 10:
		await process_frame
	t = Time.get_ticks_usec()
	var frames := 120
	for i in frames:
		scene.camera.position += Vector2(6, 2)
		await process_frame
	var frame_ms := (Time.get_ticks_usec() - t) / 1000.0 / frames
	t = Time.get_ticks_usec()
	for i in 10:
		scene._refresh()
	var refresh_ms := (Time.get_ticks_usec() - t) / 1000.0 / 10
	print("BENCH %s provinces=%d zoom=%.2f campaign=%d ms scene=%d ms frame=%.1f ms refresh=%.1f ms decor=%d rivers=%d" % [hide, n, z,
			t_gen, t_scene, frame_ms, refresh_ms, scene.view.decor_count, gs.campaign.map.rivers.size()])
	quit()
