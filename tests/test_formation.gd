extends RefCounted
## The player's deployment is remembered between battles: formation_of → apply_formation.

const MELEE := {"hp": 100, "damage": 14, "armor": 4, "range": 6, "radius": 9, "speed": 42, "cooldown": 1.0}


func _sim() -> BattleSim:
	var sim := BattleSim.new(7, 1200, 700)
	var s := BattleSheet.new()
	s.attack_frames = [0, 1]
	s.attack_ends = [0.2, 0.4]
	s.attack_length = 0.4
	s.event_time = {"hit": 0.2}
	sim.add_unit_type("melee", MELEE, s)
	return sim


func _team_squads(sim: BattleSim) -> Array:
	var out := []
	for q in sim.squad_count:
		if sim.sq_team[q] == 0 and sim.squad_units(q).size() > 0:
			out.append(q)
	return out


func test_formation_round_trip() -> String:
	var zone := Rect2(100, 50, 360, 600)
	var a := _sim()
	a.spawn_layout(0, {0: 40}, zone)
	var first: int = _team_squads(a)[0]
	var second := a.split_squad(first)
	a.reform(first, zone.position + Vector2(180, 150))
	a.reform(second, zone.position + Vector2(180, 450))
	var f := a.formation_of(0, zone)
	if f.size() != 2:
		return "expected 2 squads in the formation, got %d" % f.size()
	var b := _sim()
	b.spawn_layout(0, {0: 40}, zone)
	b.apply_formation(0, f, zone)
	var sq := _team_squads(b)
	if sq.size() != 2:
		return "expected 2 squads after apply, got %d" % sq.size()
	var g := b.formation_of(0, zone)
	for i in 2:
		var p := Vector2(f[i]["x"], f[i]["y"])
		var best := INF
		for e in g:
			best = minf(best, p.distance_to(Vector2(e["x"], e["y"])))
		if best > 0.08:
			return "squad %d moved: %.3f" % [i, best]
	return ""


func test_formation_ignores_missing_kinds() -> String:
	var zone := Rect2(100, 50, 360, 600)
	var b := _sim()
	b.spawn_layout(0, {0: 10}, zone)
	b.apply_formation(0, [{"kind": "dragon", "share": 1.0, "x": 0.5, "y": 0.5}], zone)
	return "" if _team_squads(b).size() == 1 else "unknown kind changed squads"
