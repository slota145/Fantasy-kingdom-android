extends SceneTree
## Naval balance: every race against every other with fleets worth the same gold (one flagship + warships),
## both led by NavalAI, sides swapped every battle, terrains in turn. Prints the win matrix and each race's
## overall share of wins (aim: about 50 % each).
## godot --headless --path . -s "$PWD/tools/naval_balance.gd" -- [battles per pair=10] [budget gold=1200] [level=1] [races...]

const RACES: PackedStringArray = ["light", "orcs", "undead", "wood_elves", "demons", "dwarves"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var battles := int(args[0]) if args.size() > 0 else 10
	var budget := float(args[1]) if args.size() > 1 else 1200.0
	var level := int(args[2]) if args.size() > 2 else 1
	var races := RACES
	if args.size() > 3:
		races = PackedStringArray(args.slice(3))
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/units.json"))
	var fleets := {}
	for r in races:
		var w := float(units["%s_warship_ship" % r]["cost"]["gold"])
		var f := float(units["%s_flagship_ship" % r]["cost"]["gold"])
		fleets[r] = {"%s_warship_ship" % r: maxi(1, int(round((budget - f) / w))), "%s_flagship_ship" % r: 1}
		print("fleet ", r, " ", fleets[r])
	var wins := {}
	var games := {}
	var kinds: Array[String] = ["open", "coast", "lake"]
	for a in races:
		wins[a] = 0
		games[a] = 0
	var line := "%-11s" % ""
	for b in races:
		line += "%11s" % b
	print(line)
	var matrix := {}
	for i in races.size():
		for j in range(i + 1, races.size()):
			var a := races[i]
			var b := races[j]
			var aw := 0
			for n in battles:
				var swap := n % 2 == 1
				var terrain := kinds[n % 3]
				var ships := AutoBattle.count(fleets[a]) + AutoBattle.count(fleets[b])
				var size := NavalSim.field_size(ships, terrain)
				var sim := NavalSim.new(7000 + n * 31 + i * 7 + j, size.x, size.y, terrain)
				sim.load_ship_types()
				var ta := 1 if swap else 0
				sim.setup_fleet(ta, _idx(sim, fleets[a]))
				sim.setup_fleet(1 - ta, _idx(sim, fleets[b]))
				sim.run_to_end([NavalAI.new(0, level), NavalAI.new(1, level)])
				if sim.winner == ta:
					aw += 1
			matrix[a + ":" + b] = aw
			matrix[b + ":" + a] = battles - aw
			wins[a] += aw
			wins[b] += battles - aw
			games[a] += battles
			games[b] += battles
	for a in races:
		line = "%-11s" % a
		for b in races:
			line += "%11s" % ("-" if a == b else "%d/%d" % [matrix[a + ":" + b], battles])
		print(line + "   total %d%%" % int(round(100.0 * wins[a] / maxf(games[a], 1))))
	quit()


func _idx(sim: NavalSim, ships: Dictionary) -> Dictionary:
	var out := {}
	for k: String in ships:
		out[sim.kind_index(k)] = ships[k]
	return out
