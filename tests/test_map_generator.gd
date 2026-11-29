extends RefCounted


func _map(type: String, seed_value: int = 4, provinces: int = 40) -> WorldMap:
	return MapGenerator.generate({"seed": seed_value, "provinces": provinces, "map_type": type, "continents": 3})


func test_deterministic() -> String:
	var a := _map("continents")
	var b := _map("continents")
	return "" if a.cell == b.cell and a.terrain == b.terrain and a.names == b.names else "same seed must give the same map"


func test_every_province_reachable() -> String:
	for type in ["continents", "islands", "pangaea"]:
		var m := _map(type, 9, 50)
		var seen := {0: true}
		var queue: Array[int] = [0]
		while not queue.is_empty():
			var p: int = queue.pop_back()
			for q in m.neighbors[p]:
				if not seen.has(q):
					seen[q] = true
					queue.append(q)
		if seen.size() != m.province_count:
			return "%s: only %d of %d provinces reachable" % [type, seen.size(), m.province_count]
	return ""


func test_province_count_close_to_requested() -> String:
	var m := _map("continents", 2, 60)
	return "" if absi(m.province_count - 60) <= 6 else "asked 60 provinces, got %d" % m.province_count


func test_province_markers_inside() -> String:
	var m := _map("islands", 6, 50)
	for p in m.province_count:
		var c := m.center[p]
		if m.cell_at(int(c.x), int(c.y)) != p:
			return "marker of province %d is outside it" % p
	return ""


func test_rivers_follow_borders_to_the_sea() -> String:
	var m := MapGenerator.generate({"seed": 5, "provinces": 60, "map_type": "continents", "continents": 3})
	if m.rivers.is_empty():
		return "a 60-province map should have rivers"
	for r in m.rivers:
		if r.size() < Rivers.MIN_LENGTH / 2 + 1:
			return "river too short (%d points)" % r.size()
		for i in range(1, r.size()):
			if absf(r[i].x - r[i - 1].x) + absf(r[i].y - r[i - 1].y) != 1.0:
				return "river points must be neighbouring cell corners"
		var end := r[r.size() - 1]
		if not Rivers._touches_sea(m, int(end.x), int(end.y)) and not _ends_on_river(m, r):
			return "a river should end at the sea or join another river"
	for pair: Vector2i in m.river_pairs:
		if not m.are_neighbors(pair.x, pair.y):
			return "a river separates provinces %s that are not neighbours" % pair
	var again := MapGenerator.generate({"seed": 5, "provinces": 60, "map_type": "continents", "continents": 3})
	if again.rivers != m.rivers:
		return "rivers should be deterministic"
	return ""


func _ends_on_river(m: WorldMap, r: PackedVector2Array) -> bool:
	var end := r[r.size() - 1]
	for o in m.rivers:
		if o != r and o.has(end):
			return true
	return false


func test_decorations_stay_off_water_and_town_centres() -> String:
	var m := MapGenerator.generate({"seed": 5, "provinces": 60, "map_type": "continents", "continents": 3})
	var t := Time.get_ticks_msec()
	var items := MapDecor.plan(m, WorldMapView.CELL_PX)
	print("  decorations: %d in %d ms" % [items.size(), Time.get_ticks_msec() - t])
	if items.size() < 60 * 10:
		return "a 60-province map should be richly decorated (got %d)" % items.size()
	var kinds := {}
	for it in items:
		var pos: Vector2 = it["pos"]
		var p: int = it["province"]
		if p < 0 or m.cell_at(int(pos.x / WorldMapView.CELL_PX), int(pos.y / WorldMapView.CELL_PX)) != p:
			return "a decoration stands outside its province"
		var c: Vector2 = (m.center[p] + Vector2(0.5, 0.5)) * WorldMapView.CELL_PX
		if absf(pos.x - c.x) < MapDecor.CLEAR_RX and pos.y - c.y > -MapDecor.CLEAR_TOP and pos.y - c.y < MapDecor.CLEAR_BOTTOM:
			return "a decoration covers a province's castle / village"
		kinds[it["kind"]] = true
	for k in ["oak", "mountain"]:
		if not kinds.has(k):
			return "expected some %s (got %s)" % [k, kinds.keys()]
	if MapDecor.plan(m, WorldMapView.CELL_PX) != items:
		return "decorations should be deterministic"
	return ""


func test_generator_version_keeps_old_saves() -> String:
	var cfg := {"seed": 9, "provinces": 60, "map_type": "continents", "continents": 3}
	var old := MapGenerator.generate(cfg)   # a save from before versions has no "gen": version 1
	var v1 := cfg.duplicate()
	v1["gen"] = 1
	if MapGenerator.generate(v1).cell != old.cell:
		return "gen 1 must be the map of a config without a version"
	var v2 := cfg.duplicate()
	v2["gen"] = MapGenerator.VERSION
	if MapGenerator.generate(v2).cell == old.cell:
		return "the new generator should make a different (ragged) map"
	var c := Campaign.new_game(cfg)
	if int(c.config.get("gen", 0)) != MapGenerator.VERSION:
		return "a new game should store the generator version"
	var loaded := Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	if loaded.map.cell != c.map.cell:
		return "a saved game must load the same map"
	return ""
