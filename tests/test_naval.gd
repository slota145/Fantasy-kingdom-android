extends RefCounted
## Sea zones, straits, ports, ships, fleets, embarking / landing, naval battles and the AI at sea (docs/naval.md).


func _game(seed_value: int = 11, map_type: String = "continents") -> Campaign:
	return Campaign.new_game({"seed": seed_value, "provinces": 40, "map_type": map_type, "continents": 2,
			"ai_count": 3, "ai_aggression": 1, "difficulty": 1, "race": "light", "modifiers": []})


func _rich(c: Campaign, f: int = 0) -> void:
	for k in c.factions[f]["res"]:
		c.factions[f]["res"][k] = 99999.0


## A neutral coastal province `a` (given to the player, with a port on zone z) and another neutral coast `b` of z.
func _harbour(c: Campaign) -> Dictionary:
	for a in c.map.province_count:
		if c.owner[a] != -1 or not c.is_coastal(a):
			continue
		var z := c.port_zone(a)
		for b in c.map.sea_coasts[z]:
			if b != a and c.owner[b] == -1 and not c.map.are_neighbors(a, b):
				c.owner[a] = 0
				c.garrison[a] = 0
				(c.buildings[a] as Array).append("port")
				return {"a": a, "b": b, "zone": z}
	return {}


# ------------------------------------------------------------------ map

func test_sea_zones_cover_water_connected_and_sane() -> String:
	for type in ["continents", "islands"]:
		var cfg := {"seed": 7, "provinces": 30, "map_type": type, "continents": 3, "gen": MapGenerator.VERSION}
		var m := MapGenerator.generate(cfg)
		if m.sea_count < 3:
			return "%s: too few sea zones (%d)" % [type, m.sea_count]
		var area := PackedInt32Array()
		area.resize(m.sea_count)
		for i in m.cell.size():
			var z := m.sea_zone[i]
			if (m.cell[i] == WorldMap.WATER) != (z >= 0):
				return "%s: cell %d: water and sea zones must match" % [type, i]
			if z >= 0:
				area[z] += 1
		if area != m.sea_area:
			return "%s: sea_area is wrong" % type
		for z in m.sea_count:
			if _zone_reach(m, z) != area[z]:
				return "%s: zone %d is not one connected piece" % [type, z]
			if area[z] > SeaZones.TARGET_CELLS * 4:
				return "%s: zone %d is huge (%d cells)" % [type, z, area[z]]
			if area[z] < SeaZones.MIN_CELLS and not m.sea_neighbors[z].is_empty():
				return "%s: zone %d is tiny (%d cells)" % [type, z, area[z]]
			var c := m.sea_center[z]
			if m.zone_at(int(c.x), int(c.y)) != z:
				return "%s: the marker of zone %d is outside it" % [type, z]
			for o in m.sea_neighbors[z]:
				if not m.sea_neighbors[o].has(z):
					return "%s: sea neighbours must be symmetric" % type
		# coasts from scratch
		var want := {}
		for y in m.height:
			for x in m.width:
				var z := m.zone_at(x, y)
				if z < 0:
					continue
				for d in MapGenerator.DIRS:
					var p := m.cell_at(x + d.x, y + d.y)
					if p >= 0 and x + d.x >= 0 and y + d.y >= 0 and x + d.x < m.width and y + d.y < m.height:
						want[Vector2i(z, p)] = true
		var listed := 0
		for z in m.sea_count:
			for p in m.sea_coasts[z]:
				listed += 1
				if not want.has(Vector2i(z, p)) or not m.province_seas[p].has(z):
					return "%s: province %d is not on the coast of zone %d" % [type, p, z]
		if listed != want.size():
			return "%s: some coasts are missing (%d of %d)" % [type, listed, want.size()]
		if type == "islands":
			var again := MapGenerator.generate(cfg)
			if again.sea_zone != m.sea_zone or again.sea_coasts != m.sea_coasts:
				return "%s: sea zones must be deterministic" % type
	var old := MapGenerator.generate({"seed": 9, "provinces": 20, "map_type": "continents", "continents": 3})
	return "" if old.sea_count > 0 else "old maps get sea zones too"


func _zone_reach(m: WorldMap, z: int) -> int:
	var start := -1
	for i in m.sea_zone.size():
		if m.sea_zone[i] == z:
			start = i
			break
	var seen := {start: true}
	var stack: Array[int] = [start]
	while not stack.is_empty():
		var i: int = stack.pop_back()
		for d in MapGenerator.DIRS:
			var x := i % m.width + d.x
			var y := i / m.width + d.y
			if m.zone_at(x, y) == z and not seen.has(y * m.width + x):
				seen[y * m.width + x] = true
				stack.append(y * m.width + x)
	return seen.size()


func test_v4_keeps_only_short_straits() -> String:
	var dropped := 0
	for s in [4, 10]:
		var cfg := {"seed": s, "provinces": 40, "map_type": "continents", "continents": 2, "gen": 4}
		var m := MapGenerator.generate(cfg)
		for r in m.sea_routes:
			var gap := _water_gap(m, r.x, r.y)
			if gap > MapGenerator.MAX_STRAIT:
				return "seed %d: a sea route %s crosses %d water cells" % [s, r, gap]
			if not m.are_neighbors(r.x, r.y):
				return "a strait must link neighbours"
		var cfg3 := cfg.duplicate()
		cfg3["gen"] = 3
		var m3 := MapGenerator.generate(cfg3)
		dropped += m3.sea_routes.size() - m.sea_routes.size()
	return "" if dropped > 0 else "v4 should drop long sea routes"


## Water cells between provinces a and b (breadth-first from a's coast), or 99.
func _water_gap(m: WorldMap, a: int, b: int) -> int:
	var dist := {}
	var queue: Array[int] = []
	for i in m.cell.size():
		if m.cell[i] == a:
			dist[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		if dist[i] > 12:
			break
		for d in MapGenerator.DIRS:
			var x := i % m.width + d.x
			var y := i / m.width + d.y
			if x < 0 or y < 0 or x >= m.width or y >= m.height:
				continue
			var n := y * m.width + x
			if dist.has(n):
				continue
			if m.cell[n] == b:
				return dist[i]
			if m.cell[n] == WorldMap.WATER:
				dist[n] = int(dist[i]) + 1
				queue.append(n)
	return 99


# ------------------------------------------------------------------ ports and ships

func test_ships_stay_out_of_land_rosters_and_battles() -> String:
	var c := _game()
	for f in c.factions.size():
		for k in c.roster(f):
			if c.is_ship(k):
				return "a ship in a land roster"
		var ships := c.ship_roster(f)
		if ships.size() != 3:
			return "every race has three ships (got %s)" % [ships]
		for i in 3:
			if GameData.unit(ships[i])["role"] != Campaign.SHIP_ROLES[i]:
				return "ships go transport, warship, flagship"
	var n := 0
	for k: String in GameData.table("units"):
		var u: Dictionary = GameData.unit(k)
		if u.get("naval", false):
			n += 1
			if k != "%s_%s_ship" % [u["race"], u["role"]] or int(u.get("capacity", 0)) <= 0:
				return "bad ship entry %s" % k
	if n != 18:
		return "expected 18 ships, got %d" % n
	var sim := BattleSim.new(1)
	sim.load_unit_types("res://data/units.json")
	for k in sim.kind_names:
		if c.is_ship(k):
			return "ships must not join land battles"
	return ""


func test_port_only_on_coast() -> String:
	var c := _game()
	_rich(c)
	var inland := -1
	var coast := -1
	for p in c.map.province_count:
		if c.owner[p] != -1:
			continue
		if c.is_coastal(p) and coast < 0:
			coast = p
		elif not c.is_coastal(p) and inland < 0:
			inland = p
	if inland < 0 or coast < 0:
		return "the map needs an inland and a coastal province"
	c.owner[inland] = 0
	c.owner[coast] = 0
	if c.build_options(inland).has("port") or c.build(0, inland, "port"):
		return "no port inland"
	if not c.build_options(coast).has("port") or not c.build(0, coast, "port"):
		return "a coastal province can build a port"
	return ""


func test_building_ships_needs_a_port() -> String:
	var c := _game()
	_rich(c)
	var h := _harbour(c)
	if h.is_empty():
		return "no harbour on this map"
	var a: int = h["a"]
	(c.buildings[a] as Array).erase("port")
	var ships := c.ship_roster(0)
	if c.build_ships(0, a, ships[0]):
		return "no ships without a port"
	(c.buildings[a] as Array).append("port")
	if c.recruit(0, a, ships[0], 1):
		return "ships are not recruited as soldiers"
	if not c.build_ships(0, a, ships[0], 2) or not c.build_ships(0, a, ships[1]):
		return "a port builds transports and warships"
	if c.build_ships(0, a, ships[2]):
		return "the flagship needs an upgraded port"
	if not c.upgrade_building(0, a, "port") or not c.build_ships(0, a, ships[2]):
		return "an upgraded port builds the flagship"
	var fl := c.fleet_at(0, h["zone"])
	if c.fleets.size() != 1 or fl.is_empty() or int(fl["ships"][ships[0]]) != 2 or int(fl["mp"]) != 0:
		return "new ships gather in one fleet in the harbour zone, sailing next turn: %s" % [c.fleets]
	var up := c.upkeep(0)
	return "" if float(up.get("gold", 0)) > 0.0 and float(up.get("wood", 0)) > 0.0 else "ships cost upkeep"


# ------------------------------------------------------------------ fleets

func test_embark_respects_capacity_and_points() -> String:
	var c := _game()
	_rich(c)
	var h := _harbour(c)
	var a: int = h["a"]
	var transport := c.ship_roster(0)[0]
	c.build_ships(0, a, transport)
	var fl := c.fleet_at(0, h["zone"])
	var cap := c.fleet_capacity(fl)
	if cap != int(GameData.unit(transport)["capacity"]):
		return "capacity is the ships' capacity"
	var army := c._add_army(0, a, {"knight": cap + 5})
	if c.embark(army["id"], fl["id"]):
		return "too many soldiers for one transport"
	if not c.embark(army["id"], fl["id"], {"knight": cap - 5}):
		return "part of an army can board"
	if int(fl["cargo"]["knight"]) != cap - 5 or int(army["units"]["knight"]) != 10:
		return "wrong split on boarding: %s / %s" % [fl["cargo"], army["units"]]
	army["mp"] = 0
	army["units"] = {"knight": 5}
	if c.embark(army["id"], fl["id"]):
		return "an army without points cannot board"
	army["mp"] = Campaign.MOVE_POINTS
	if not c.embark(army["id"], fl["id"]) or not c.army_by_id(army["id"]).is_empty():
		return "the rest boards and the army is gone"
	return "" if c.fleet_space(fl) == 0 else "the fleet should be full"


func test_fleet_movement_points_and_orders() -> String:
	var c := _game()
	_rich(c)
	var h := _harbour(c)
	c.build_ships(0, h["a"], c.ship_roster(0)[1])
	var fl := c.fleet_at(0, h["zone"])
	if not c.fleet_reachable(fl).is_empty():
		return "a new fleet sails next turn"
	fl["mp"] = Campaign.FLEET_MOVE_POINTS
	var reach := c.fleet_reachable(fl)
	for z: int in reach:
		if int(reach[z]) > Campaign.FLEET_MOVE_POINTS:
			return "reach beyond the fleet's points"
	# the farthest zone
	var far := -1
	var best := -1
	for z in c.map.sea_count:
		var p := c.find_fleet_path(0, fl["zone"], z)
		if p.size() > best:
			best = p.size()
			far = z
	if best <= Campaign.FLEET_MOVE_POINTS:
		return "the sea is too small for this test"
	var path := c.find_fleet_path(0, fl["zone"], far)
	var turns := c.fleet_path_turns(fl, path)
	if turns[Campaign.FLEET_MOVE_POINTS - 1] != 0 or turns[Campaign.FLEET_MOVE_POINTS] != 1:
		return "path turns are wrong: %s" % turns
	var r := c.order_fleet(fl["id"], path)
	if (r["moved"] as Array).size() != Campaign.FLEET_MOVE_POINTS or int(fl["mp"]) != 0:
		return "a fleet sails 3 zones a turn"
	if fl["zone"] != path[Campaign.FLEET_MOVE_POINTS - 1]:
		return "the fleet should be at the third zone"
	c.end_turn()
	var expect := path[mini(2 * Campaign.FLEET_MOVE_POINTS, path.size()) - 1]
	return "" if c.fleet_by_id(fl["id"]).get("zone", -1) == expect else "the order goes on next turn"


func test_naval_battle_sinks_the_loser_with_its_cargo() -> String:
	var c := _game()
	_rich(c)
	var h := _harbour(c)
	var z: int = h["zone"]
	var other: int = c.map.sea_neighbors[z][0]
	var ships0 := c.ship_roster(0)
	var ships1 := c.ship_roster(1)
	var mine := c._add_fleet(0, z, {ships0[1]: 6})
	var theirs := c._add_fleet(1, other, {ships1[0]: 1, ships1[1]: 1}, {"knight": 20})
	if not c.hostile_fleets(0, other).is_empty():
		return "no battle at peace"
	c.diplomacy.declare_war(0, 1)
	if c.fleet_reachable(mine).has(other) == false:
		return "a zone with an enemy fleet can be attacked"
	var r := c.move_fleet(mine["id"], other)
	if r.get("type", "") != "naval_battle" or not r["won"]:
		return "6 warships should beat 2 ships: %s" % r
	# the loser sinks, or what got away (escaped transports) falls back to another zone; the winner holds the zone
	if not c.fleets.has(mine) or mine["zone"] != other:
		return "the winner holds the zone: %s / mine %s" % [r, mine]
	if c.fleets.has(theirs) and (theirs["zone"] == other or AutoBattle.count(theirs["ships"]) == 0):
		return "the loser's survivors should fall back: %s" % theirs
	var left := AutoBattle.count(theirs["ships"]) if c.fleets.has(theirs) else 0
	if int(r["defender_lost"]) != 2 - left or AutoBattle.count(mine["ships"]) > 6 or int(r["attacker_lost"]) < 0:
		return "wrong losses: %s" % r
	if int(mine["mp"]) != 0:
		return "a battle ends the fleet's turn"
	# deterministic with the campaign rng
	var c2 := _game()
	_rich(c2)
	var h2 := _harbour(c2)
	var m2 := c2._add_fleet(0, h2["zone"], {ships0[1]: 6})
	c2._add_fleet(1, other, {ships1[0]: 1, ships1[1]: 1}, {"knight": 20})
	c2.diplomacy.declare_war(0, 1)
	var r2 := c2.move_fleet(m2["id"], other)
	return "" if r2 == r else "naval battles must be deterministic"


func test_disembark_marches_or_attacks() -> String:
	var c := _game()
	_rich(c)
	var h := _harbour(c)
	var a: int = h["a"]
	var b: int = h["b"]
	var fl := c._add_fleet(0, h["zone"], {c.ship_roster(0)[0]: 3}, {"knight": 100})
	if not c.landing_sites(fl).has(a) or not c.landing_sites(fl).has(b):
		return "both coasts are landing sites"
	var home := c.disembark(fl["id"], a, {"knight": 10})
	if home.get("type", "") != "landed" or int(c.army_by_id(home["army"])["units"]["knight"]) != 10:
		return "landing at home is a march: %s" % home
	if int(c.army_by_id(home["army"])["mp"]) != 0:
		return "coming ashore takes the turn"
	var land := c.disembark(fl["id"], b)
	if land.get("type", "") != "landing" or int(land["battle"]) != b or not (fl["cargo"] as Dictionary).is_empty():
		return "landing on a foreign coast is a battle: %s" % land
	if not c.defense_valid({"army": land["army"], "province": b}):
		return "a landing can be queued as an attack"
	if not c.cancel_landing(land["army"]) or int(fl["cargo"].get("knight", 0)) != 90:
		return "a landing can go back aboard"
	var r := c.land_attack(fl["id"], b)
	if r.get("type", "") != "battle" or not r["won"] or c.owner[b] != 0:
		return "90 knights should take a neutral coast: %s" % r
	var army := c.army_of(0, b)
	return "" if not army.is_empty() and not army.has("landing") else "the landing army holds the province"


func test_failed_landing_rows_back() -> String:
	var c := _game()
	_rich(c)
	var h := _harbour(c)
	var b: int = h["b"]
	c.garrison[b] = 400
	var fl := c._add_fleet(0, h["zone"], {c.ship_roster(0)[0]: 1}, {"peasant": 20})
	var r := c.land_attack(fl["id"], b)
	if r.is_empty() or r["won"]:
		return "20 peasants should not take a fortress"
	for a in c.armies:
		if a.has("landing"):
			return "no landing army left on the beach"
	return "" if AutoBattle.count(fl["cargo"]) == 2 else "the survivors (10 %%) go back aboard: %s" % fl["cargo"]


func test_fleets_survive_save_and_old_saves_load() -> String:
	var c := _game()
	_rich(c)
	var h := _harbour(c)
	c.build_ships(0, h["a"], c.ship_roster(0)[0], 2)
	var fl := c.fleet_at(0, h["zone"])
	fl["cargo"] = {"knight": 12}
	fl["path"] = [c.map.sea_neighbors[h["zone"]][0]]
	var land := c.disembark(fl["id"], h["b"], {"knight": 2})
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	var c2 := Campaign.from_dict(d)
	var fl2 := c2.fleet_by_id(fl["id"])
	if fl2.is_empty() or fl2["ships"] != fl["ships"] or fl2["cargo"] != fl["cargo"] or fl2["path"] != fl["path"] \
			or fl2["zone"] != fl["zone"] or c2.next_fleet_id != c.next_fleet_id:
		return "fleets must survive a save: %s vs %s" % [fl2, fl]
	if int(c2.army_by_id(land["army"]).get("landing", -1)) != fl["id"]:
		return "a landing must survive a save"
	if c2.map.sea_zone != c.map.sea_zone:
		return "the sea zones must be the same after loading"
	d.erase("fleets")
	d.erase("next_fleet_id")
	var old := Campaign.from_dict(d)
	if not old.fleets.is_empty():
		return "an old save has no fleets"
	old.end_turn()
	return ""


func test_visibility_of_fleets() -> String:
	var c := _game()
	var far := -1
	var seas := c.sea_visible_to(0)
	for z in c.map.sea_count:
		if seas[z] == 0 and not c.map.sea_coasts[z].is_empty():
			far = z
			break
	if far < 0:
		return "the player should not see the whole sea at the start"
	c._add_fleet(0, far, {c.ship_roster(0)[0]: 1})
	var vis := c.visible_to(0)
	for p in c.map.sea_coasts[far]:
		if vis[p] == 0:
			return "a fleet sees the coasts of its zone"
	return "" if c.sea_visible_to(0)[far] == 1 else "a fleet sees its zone"


# ------------------------------------------------------------------ the AI at sea

func test_ai_launches_naval_invasion_on_islands() -> String:
	var c := Campaign.new_game({"seed": 3, "provinces": 30, "map_type": "islands", "continents": 2,
			"ai_count": 2, "ai_aggression": 2, "difficulty": 2, "race": "light", "modifiers": ["quick_start"]})
	var t0 := Time.get_ticks_msec()
	var sailed := false
	for t in 50:
		for e in c.end_turn():
			if e.get("landing", false):
				print("  AI naval invasion in turn %d (%d ms)" % [c.turn, Time.get_ticks_msec() - t0])
				return ""
		for fl in c.fleets:
			if fl["faction"] != 0 and not (fl["cargo"] as Dictionary).is_empty():
				sailed = true
		if c.winner != -1:
			break
	return "no AI naval invasion in 50 turns (an army aboard: %s, fleets: %d)" % [sailed, c.fleets.size()]


func test_watched_naval_battle_keeps_taken_ships() -> String:
	var c := _game()
	var h := _harbour(c)
	var z: int = h["zone"]
	var other: int = c.map.sea_neighbors[z][0]
	var s0 := c.ship_roster(0)
	var s1 := c.ship_roster(1)
	var mine := c._add_fleet(0, z, {s0[0]: 2}, {"knight": 30})
	c._add_fleet(1, other, {s1[1]: 2})
	c.diplomacy.declare_war(0, 1)
	# as the naval battle scene reports it: we won, boarded one of theirs, lost a third of our soldiers
	var r := c.naval_battle(mine["id"], other, {"attacker_won": true, "attacker_left": {s0[0]: 2, s1[1]: 1},
			"defender_left": {}, "attacker_cargo": 0.66, "defender_cargo": 0.0})
	if not r["won"] or int(r["attacker_taken"]) != 1 or int(r["defender_lost"]) != 2:
		return "result: %s" % r
	if int(mine["ships"].get(s1[1], 0)) != 1 or mine["zone"] != other:
		return "the taken ship should sail with the winner: %s" % mine
	if int(mine["cargo"]["knight"]) != 20:
		return "a third of the soldiers fell: %s" % mine["cargo"]
	return "" if c.hostile_fleets(0, other).is_empty() else "the beaten fleet should be gone"


func test_ai_attack_on_player_fleet_waits_for_the_player() -> String:
	var c := _game()
	var h := _harbour(c)
	var z: int = h["zone"]
	var other: int = c.map.sea_neighbors[z][0]
	var mine := c._add_fleet(0, z, {c.ship_roster(0)[1]: 1})
	var theirs := c._add_fleet(1, other, {c.ship_roster(1)[1]: 4})
	c.diplomacy.declare_war(0, 1)
	c.ending_turn = true
	theirs["path"] = [z]
	var r := c.advance_fleet(theirs["id"])
	if not (r["battle"] as Dictionary).is_empty() or c.pending_defenses.size() != 1:
		return "the attack should be queued for the player: %s / %s" % [r, c.pending_defenses]
	var d: Dictionary = c.pending_defenses[0]
	if not c.defense_valid(d):
		return "the queued naval attack should be valid"
	var loaded := Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	if loaded.pending_defenses.size() != 1 or not loaded.pending_defenses[0].has("fleet"):
		return "the queued naval attack should survive a save: %s" % loaded.pending_defenses
	var nb := c.naval_battle(d["fleet"], d["zone"])
	if nb.is_empty() or nb["won"] != true:
		return "4 warships should beat 1: %s" % nb
	return "" if not c.fleets.has(mine) or mine["zone"] != z else "the player's fleet should be gone from the zone"


func test_player_fleet_stops_before_an_enemy_fleet() -> String:
	var c := _game()
	var h := _harbour(c)
	var z: int = h["zone"]
	var other: int = c.map.sea_neighbors[z][0]
	var mine := c._add_fleet(0, z, {c.ship_roster(0)[1]: 2})
	c._add_fleet(1, other, {c.ship_roster(1)[1]: 1})
	c.diplomacy.declare_war(0, 1)
	mine["path"] = [other]
	mine["mp"] = 0
	var waiting := false
	for e in c.finish_end_turn():
		if e["type"] == "fleet_waiting" and int(e["zone"]) == other:
			waiting = true
		if e["type"] == "naval_battle":
			return "the battle should wait for the player"
	return "" if waiting and mine["zone"] == z else "the fleet should wait before the enemy (zone %d)" % mine["zone"]


func test_auto_naval_battle_uses_the_simulation() -> String:
	var c := _game()
	var h := _harbour(c)
	var z: int = h["zone"]
	var other: int = c.map.sea_neighbors[z][0]
	var t0 := Time.get_ticks_msec()
	var mine := c._add_fleet(0, z, {c.ship_roster(0)[1]: 6, c.ship_roster(0)[2]: 2})
	c._add_fleet(1, other, {c.ship_roster(1)[1]: 6, c.ship_roster(1)[2]: 2})
	c.diplomacy.declare_war(0, 1)
	var r := c.naval_battle(mine["id"], other)
	var ms := Time.get_ticks_msec() - t0
	if r.is_empty():
		return "no battle"
	print("    auto naval battle 8 vs 8: %d ms" % ms)
	return "" if ms < 4000 else "auto-resolve too slow: %d ms" % ms
