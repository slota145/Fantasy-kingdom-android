extends SceneTree
## Naval battle screenshots: before the fight, the battle under way, a close-up of the clash.
## xvfb-run -a godot --path . --rendering-driver opengl3 -s "$PWD/tools/shot_naval.gd" -- /tmp/naval [raceA raceB] [--terrain coast] [--stance board] [--seed N] [--locale en]
## Ticks are stepped by hand (time-independent), so the pictures show the same moments on any machine.

func _initialize() -> void:
	_run.call_deferred()


func _shot(path: String, frames: int = 10) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	TranslationServer.set_locale(args[args.find("--locale") + 1] if args.has("--locale") else "pl")
	var out: String = args[0]
	root.get_node("GameState").battle_mode = &"play"
	var scene: Node = (load("res://scenes/battle/naval_battle.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var setup: Dictionary = scene._test_setup()
	if args.size() > 2 and not args[1].begins_with("--"):
		var a := args[1]
		var b := args[2]
		setup["ships0"] = {"%s_transport_ship" % a: 1, "%s_warship_ship" % a: 3, "%s_flagship_ship" % a: 1}
		setup["ships1"] = {"%s_transport_ship" % b: 1, "%s_warship_ship" % b: 4, "%s_flagship_ship" % b: 1}
	if args.has("--terrain"):
		setup["terrain"] = args[args.find("--terrain") + 1]
	if args.has("--seed"):
		setup["seed"] = int(args[args.find("--seed") + 1])
	scene.start_battle(setup)
	if args.has("--stance"):
		scene._on_stance(NavalSim.STANCES.find(StringName(args[args.find("--stance") + 1])))
	await _shot(out + "_start.png", 20)
	scene._set_waiting(false)
	scene._speed = 0.0   # stepped by hand below
	for i in 600:   # 30 s
		_tick(scene)
		if i % 4 == 0:
			await process_frame
	await _shot(out + "_battle.png", 3)
	scene._camera.zoom = Vector2(1.3, 1.3)
	var c := Vector2.ZERO
	var n := 0
	for i in scene.sim.count:
		if scene.sim.active(i):
			c += Vector2(scene.sim.px[i], scene.sim.py[i])
			n += 1
	scene._camera.position = c / maxf(n, 1)
	for i in 200:
		_tick(scene)
		if i % 4 == 0:
			await process_frame
	await _shot(out + "_close.png", 3)
	for i in 3000:
		if scene.sim.is_over():
			break
		_tick(scene)
	await _shot(out + "_end.png", 10)
	quit()


func _tick(scene: Node) -> void:
	var sim: NavalSim = scene.sim
	if sim.is_over():
		return
	scene._enemy_ai.think(sim)
	if scene._player_ai != null:
		scene._player_ai.think(sim)
	sim.step()
	scene.view.add_effects(sim.fx_events)
	sim.fx_events.clear()
	scene.view.interp = 1.0
