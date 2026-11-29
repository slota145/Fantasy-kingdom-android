extends SceneTree
## Naval AI duels for balance (headless): both fleets commanded by NavalAI, sides swapped every battle.
## godot --headless --path . -s "$PWD/tools/naval_duel.gd" -- <battles> <level> <fleetA> <fleetB> [terrain]
##   fleet = race:transports/warships/flagships[+cargo power], e.g. light:2/3/1+1500 orcs:0/4/1
##   terrain = open | coast | lake (default: random each battle)
## Prints one line per battle (winner=0 means fleet A won) and a summary; count wins with grep -c winner=0.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var battles := int(args[0]) if args.size() > 0 else 10
	var level := int(args[1]) if args.size() > 1 else 1
	var fa := String(args[2]) if args.size() > 2 else "light:0/3/0"
	var fb := String(args[3]) if args.size() > 3 else "orcs:0/3/0"
	var fixed_terrain := String(args[4]) if args.size() > 4 else ""
	var wins := 0
	var total_t := 0.0
	for b in battles:
		var kinds: Array[String] = ["open", "coast", "lake"]
		var terrain_kind := fixed_terrain if fixed_terrain != "" else kinds[b % 3]
		var swap := b % 2 == 1
		var probe := NavalSim.new(1, 100, 100)
		probe.load_ship_types()
		var a := _fleet(probe, fa)
		var c := _fleet(probe, fb)
		var n := AutoBattle.count(_names(probe, a[0])) + AutoBattle.count(_names(probe, c[0]))
		var size := NavalSim.field_size(n, terrain_kind)
		var sim := NavalSim.new(1000 + b, size.x, size.y, terrain_kind)
		sim.load_ship_types()
		var ta := 1 if swap else 0
		sim.setup_fleet(ta, a[0], a[1])
		sim.setup_fleet(1 - ta, c[0], c[1])
		var ai := [NavalAI.new(0, level), NavalAI.new(1, level)]
		sim.run_to_end(ai)
		var w := sim.winner
		var a_won := (w == ta)
		if a_won:
			wins += 1
		total_t += sim.time
		print("battle=%d terrain=%s winner=%d t=%.0f stanceA=%s stanceB=%s A_left=%s B_left=%s taken=%s/%s cargoA=%.2f" % [
			b, terrain_kind, 0 if a_won else 1, sim.time, NavalSim.STANCES[ai[ta].stance],
			NavalSim.STANCES[ai[1 - ta].stance], sim.ships_left(ta), sim.ships_left(1 - ta),
			AutoBattle.count(sim.ships_taken(ta)), AutoBattle.count(sim.ships_taken(1 - ta)), sim.cargo_left(ta)])
	print("SUMMARY A=%s B=%s wins_A=%d/%d avg_t=%.0f" % [fa, fb, wins, battles, total_t / maxf(battles, 1)])
	quit()


## [ships {kind: n}, cargo power]
func _fleet(sim: NavalSim, spec: String) -> Array:
	var race := spec.get_slice(":", 0)
	var rest := spec.get_slice(":", 1)
	var cargo := 0.0
	if rest.contains("+"):
		cargo = float(rest.get_slice("+", 1))
		rest = rest.get_slice("+", 0)
	var ships := {}
	var roles := ["transport", "warship", "flagship"]
	for r in 3:
		var n := int(rest.get_slice("/", r))
		if n > 0:
			ships[sim.kind_index("%s_%s_ship" % [race, roles[r]])] = n
	return [ships, cargo]


func _names(sim: NavalSim, ships: Dictionary) -> Dictionary:
	var out := {}
	for k: int in ships:
		out[sim.kind_names[k]] = ships[k]
	return out
