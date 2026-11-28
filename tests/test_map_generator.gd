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
