extends SceneTree
## Cost of a realistic campaign-like battle (two races, terrain, AI), per tick, split by phase.
## godot --headless --path . -s "$PWD/tools/bench_battle.gd" -- [scale race_a:race_b terrain ticks]
## e.g. -- 8 undead:elves forest 600  (scale 8 = ~2000 units, like a late-campaign army)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var scale := float(args[0]) if args.size() > 0 else 8.0
	var pair: PackedStringArray = (args[1] if args.size() > 1 else "undead:elves").split(":")
	var terrain: String = args[2] if args.size() > 2 else "forest"
	var ticks := int(args[3]) if args.size() > 3 else 600
	var Duel: GDScript = load("res://tools/battle_ai_duel.gd")
	var comps: Array = []
	var total := 0
	for r in pair:
		var c: Dictionary = Duel._scaled(Duel.ARMIES[r], scale)
		comps.append(c)
		for k: String in c:
			total += int(c[k])
	var w := clampf(sqrt(float(total)) * 90.0 + 1500.0, 2300.0, 6000.0)
	var h := w * 0.48
	var seed_v := int(args[4]) if args.size() > 4 else 7
	var sim := BattleSim.new(seed_v, w, h)
	sim.load_unit_types("res://data/units.json")
	var zones: Array[Rect2] = [Rect2(w * 0.08, h * 0.06, w * 0.3, h * 0.88), Rect2(w * 0.62, h * 0.06, w * 0.3, h * 0.88)]
	sim.terrain = BattleTerrain.generate(seed_v * 31, w, h, GameData.terrain(terrain)["battle"], zones, -1.0, -1.0)
	for t in 2:
		var by := {}
		for k: String in comps[t]:
			by[sim.kind_index(k)] = int(comps[t][k])
		sim.spawn_layout(t, by, zones[t])
	var data := BattleRenderData.new()
	var all_sheets: Array[BattleSheet] = []
	all_sheets.append_array(sim.sheets)
	for pname in BattleTerrain.PROP_NAMES:
		all_sheets.append(BattleSheet.load_from("res://assets/spritekiln/%s/%s" % [pname, pname]))
	var offs := PackedInt32Array()
	offs.resize(all_sheets.size())
	data.setup(all_sheets, offs, 3, Vector2.ZERO)
	data.set_flyers(sim.k_fly)
	data.set_props(sim.terrain, sim.sheets.size())
	print("props %d" % data.prop_x.size())
	var t_data := 0.0
	var t_tot_data := 0.0
	var ais := [BattleAI.new(sim, 0, 1, false), BattleAI.new(sim, 1, 1, false)]
	print("units %d  field %.0fx%.0f river %s" % [total, w, h, sim.terrain.has_river()])
	var t_ai := 0.0
	var t_sim := 0.0
	var worst := 0.0
	var win := 0.0
	var n := 0
	while n < ticks and not sim.is_over():
		var t0 := Time.get_ticks_usec()
		for ai: BattleAI in ais:
			ai.think()
		var t1 := Time.get_ticks_usec()
		sim.step()
		var t2 := Time.get_ticks_usec()
		data.build(sim)
		t_data += (Time.get_ticks_usec() - t2) / 1000.0
		t_tot_data += (Time.get_ticks_usec() - t2) / 1000.0
		t_ai += (t1 - t0) / 1000.0
		t_sim += (t2 - t1) / 1000.0
		worst = maxf(worst, (t2 - t0) / 1000.0)
		win += (t2 - t0) / 1000.0
		n += 1
		if n % 100 == 0:
			print("tick %d alive %d/%d  last 100 ticks: %.2f ms/tick" % [n, sim.alive_count[0], sim.alive_count[1], win / 100.0])
			win = 0.0
			print("   render data %.2f ms/tick" % (t_data / 100.0))
			t_data = 0.0
	print("ticks %d  ai %.2f ms  sim %.2f ms  render data %.2f ms  worst %.2f ms" % [n, t_ai / n, t_sim / n, t_tot_data / n, worst])
	quit()
