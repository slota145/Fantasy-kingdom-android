extends SceneTree
## Headless cost of the battle simulation only (no rendering).
## godot --headless --path . -s "$PWD/tools/bench_sim.gd" [-- 200 400 800 1600]

func _initialize() -> void:
	var sizes: Array = []
	for a in OS.get_cmdline_user_args():
		sizes.append(int(a))
	if sizes.is_empty():
		sizes = [200, 400, 800, 1600, 2400, 3200]
	print("units  ms/tick(avg)  ms/tick(max)  ticks")
	for total: int in sizes:
		var sim := BattleSim.new(1, 3200, 1600)
		sim.load_unit_types("res://data/units.json")
		var knight := sim.kind_index("knight")
		var archer := sim.kind_index("archer")
		var comp := {knight: total * 3 / 8, archer: total / 8} if archer >= 0 else {knight: total / 2}
		sim.spawn_army(0, comp, Vector2(900, 800))
		sim.spawn_army(1, comp, Vector2(2300, 800))
		var sum := 0.0
		var worst := 0.0
		var n := 0
		while n < 400 and not sim.is_over():   # 20 s of battle
			var t0 := Time.get_ticks_usec()
			sim.step()
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			sum += ms
			worst = maxf(worst, ms)
			n += 1
		print("%5d  %12.2f  %12.2f  %5d" % [total, sum / n, worst, n])
	quit()
