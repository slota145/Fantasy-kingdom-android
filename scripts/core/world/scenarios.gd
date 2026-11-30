class_name Scenarios
extends RefCounted
## Scenarios of the new game setup (data/scenarios.json): how the world is set up and what happens each turn.
## State of a running scenario lives in Campaign.scenario_state (saved with the game):
##   king_of_hill: {"hill": province, "holder": faction or -1, "turns": n}
##   fallen_empire: {"empire": faction}
##   invasion: {"wave": n}


static func data(key: String) -> Dictionary:
	return GameData.table("scenarios").get(key, {})


static func current(c: Campaign) -> String:
	return String(c.config.get("scenario", "normal"))


## "good" / "evil" / "" (good_vs_evil sides, data/scenarios.json).
static func side_of(race: String) -> String:
	var sides: Dictionary = data("good_vs_evil").get("sides", {})
	for s: String in sides:
		if (sides[s] as Array).has(race):
			return s
	return ""


## The race of AI faction i (1..), or "" to let the campaign pick as usual.
static func ai_race(c: Campaign, i: int) -> String:
	var player_race := String(c.config.get("race", "light"))
	match current(c):
		"civil_war":
			return player_race
		"good_vs_evil":   # odd AIs on the other side, even ones with the player (so both sides have kingdoms)
			var mine := side_of(player_race)
			var sides: Dictionary = data("good_vs_evil")["sides"]
			var other := "evil" if mine == "good" else "good"
			var pool: Array = sides[other] if i % 2 == 1 else (sides[mine] as Array).filter(
					func(r: String) -> bool: return r != player_race)
			if pool.is_empty():
				pool = sides[mine]
			return String(pool[(i / 2) % pool.size()])
	return ""


## The Holy City: the land province nearest the middle of the map (not `avoid`).
static func pick_hill(c: Campaign, avoid: int = -1) -> int:
	var mid := Vector2(c.map.width, c.map.height) * 0.5
	var best := -1
	var best_d := INF
	for p in c.map.province_count:
		if p == avoid:
			continue
		var d := c.map.center[p].distance_squared_to(mid)
		if d < best_d:
			best_d = d
			best = p
	return best


## Before the capitals are picked: provinces that must not become a capital.
static func reserved(c: Campaign) -> Array[int]:
	var out: Array[int] = []
	if current(c) == "king_of_hill":
		var hill := pick_hill(c, int(c.config.get("start", -1)))
		c.scenario_state["hill"] = hill
		out.append(hill)
		for q in c.map.neighbors[hill]:
			out.append(q)
	return out


## After the factions stand on the map (before diplomacy): land, armies, garrisons.
static func setup_world(c: Campaign) -> void:
	var d := data(current(c))
	match current(c):
		"last_stand":   # the AIs share every free province (nearest capital wins); the player keeps one
			_share_land(c, func(f: int) -> bool: return f != 0, 1.0)
			var res: Dictionary = c.factions[0]["res"]
			for k: String in res:
				res[k] = float(res[k]) * float(d.get("player_res_mult", 1.0))
			var a := c.army_of(0, int(c.factions[0]["capital"]))
			for k: String in a.get("units", {}):
				a["units"][k] = int(round(int(a["units"][k]) * float(d.get("player_army_mult", 1.0))))
		"fallen_empire":   # faction 1 rules about half the land
			c.scenario_state["empire"] = 1
			_share_land(c, func(f: int) -> bool: return f == 1, float(d.get("share", 0.5)))
		"king_of_hill":
			var hill := int(c.scenario_state.get("hill", -1))
			if hill >= 0:
				c.garrison[hill] = int(round(c.garrison[hill] * float(d.get("garrison_mult", 3.0))))
				c.level[hill] = 2
				c.scenario_state["holder"] = -1
				c.scenario_state["turns"] = 0
		"invasion":
			c.scenario_state["wave"] = 0


## Gives free provinces to the factions `takes` accepts, each to the nearest of their capitals (in steps),
## until `share` of all land is owned by them.
static func _share_land(c: Campaign, takes: Callable, share: float) -> void:
	var n := c.map.province_count
	var dist := PackedInt32Array()
	dist.resize(n)
	dist.fill(-1)
	var who := PackedInt32Array()
	who.resize(n)
	who.fill(-1)
	var queue: Array[int] = []
	for fac in c.factions:
		if takes.call(int(fac["id"])):
			var cap := int(fac["capital"])
			dist[cap] = 0
			who[cap] = int(fac["id"])
			queue.append(cap)
	var target := int(ceil(n * share))
	var owned := 0
	for p in n:
		if c.owner[p] >= 0 and takes.call(c.owner[p]):
			owned += 1
	var head := 0
	while head < queue.size() and owned < target:
		var p := queue[head]
		head += 1
		for q in c.map.neighbors[p]:
			if dist[q] >= 0:
				continue
			dist[q] = dist[p] + 1
			who[q] = who[p]
			if c.owner[q] == -1:
				c.owner[q] = who[q]
				c.garrison[q] = 0
				owned += 1
				if owned >= target:
					break
			if c.owner[q] == -1 or c.owner[q] == who[q]:
				queue.append(q)   # spread only through land it now owns


## Diplomacy at the start (after Diplomacy.setup).
static func setup_diplomacy(c: Campaign) -> void:
	var dip := c.diplomacy
	var n := c.factions.size()
	match current(c):
		"good_vs_evil":
			for a in n:
				for b in range(a + 1, n):
					var same := side_of(String(c.factions[a]["race"])) == side_of(String(c.factions[b]["race"]))
					dip._set_state(a, b, Diplomacy.ALLIANCE if same else Diplomacy.WAR)
					dip.lock(a, b)
		"fallen_empire":
			var e := int(c.scenario_state.get("empire", 1))
			for a in n:
				if a != e:
					dip._set_state(a, e, Diplomacy.WAR)
	if c.has_modifier("no_diplomacy"):
		for a in n:
			for b in range(a + 1, n):
				dip._set_state(a, b, Diplomacy.WAR)
				dip.lock(a, b)


## Income multiplier of faction f (the fallen empire's corruption).
static func income_mult(c: Campaign, f: int) -> float:
	if current(c) == "fallen_empire" and int(c.scenario_state.get("empire", -1)) == f:
		return float(data("fallen_empire").get("income_mult", 1.0))
	return 1.0


## Extra yield of province p (the Holy City).
static func extra_yield(c: Campaign, p: int) -> Dictionary:
	if current(c) == "king_of_hill" and int(c.scenario_state.get("hill", -1)) == p and c.owner[p] >= 0:
		return data("king_of_hill").get("yield", {})
	return {}


## Each turn (after income): the Holy City's count, the empire's rebellions. Adds report events.
static func tick(c: Campaign, events: Array[Dictionary]) -> void:
	match current(c):
		"king_of_hill":
			var hill := int(c.scenario_state.get("hill", -1))
			if hill < 0:
				return
			var holder := c.owner[hill]
			if holder >= 0 and holder == int(c.scenario_state.get("holder", -1)):
				c.scenario_state["turns"] = int(c.scenario_state.get("turns", 0)) + 1
			else:
				c.scenario_state["holder"] = holder
				c.scenario_state["turns"] = 1 if holder >= 0 else 0
			if holder >= 0 and int(c.scenario_state["turns"]) >= int(data("king_of_hill").get("hold_turns", 10)) \
					and c.winner == -1:
				c.winner = holder
				events.append({"type": "victory" if holder == 0 else "defeat", "reason": "hill", "by": holder})
		"fallen_empire":
			_rebellions(c, events)


## Far provinces of the empire break away, more often as the weeks go by.
static func _rebellions(c: Campaign, events: Array[Dictionary]) -> void:
	var e := int(c.scenario_state.get("empire", 1))
	if e >= c.factions.size() or not c.factions[e]["alive"]:
		return
	var d := data("fallen_empire")
	var chance := minf(float(d["rebel_base"]) + float(d["rebel_per_week"]) * (c.week() - 1), float(d["rebel_max"]))
	var near := c._steps_from(int(c.factions[e]["capital"]))
	var vis := c.visible_to(0)
	for p in c.map.province_count:
		if c.owner[p] != e or near[p] <= int(d["safe_steps"]) or not c.armies_in(p).is_empty():
			continue
		if c.rng.randf() < chance:
			c.owner[p] = -1
			c.garrison[p] = maxi(c.garrison_base[p], 6)
			c.garrison_race[p] = c.default_neutral_race(p)
			c.invaders.erase(p)
			if vis[p] == 1:
				events.append({"type": "rebellion", "province": p})


## A new week: invasion waves (scenario), the long winter's notice (modifier).
static func on_week(c: Campaign, events: Array[Dictionary]) -> void:
	if c.has_modifier("long_winter") and winter(c):
		events.append({"type": "winter"})
	if current(c) != "invasion":
		return
	var d := data("invasion")
	if c.week() % int(d["every_weeks"]) != 0:
		return
	var wave := int(c.scenario_state.get("wave", 0)) + 1
	c.scenario_state["wave"] = wave
	var strength := int(round(float(d["strength"]) * (1.0 + float(d["growth"]) * (wave - 1))))
	events.append({"type": "horde_wave", "wave": wave})
	for fac in c.factions:
		if not fac["alive"]:
			continue
		var p := _edge_province(c, int(fac["id"]))
		if p < 0:
			continue
		c.invaders[p] = {"race": c.default_neutral_race(p), "units": Campaign.garrison_units(strength,
				c.default_neutral_race(p), c.quality_week())}
		if fac["player"]:
			events.append({"type": "horde", "province": p})
	for p in c.map.province_count:   # the free land near the edges fills with raiders too
		if c.owner[p] == -1 and _edge_distance(c, p) < 12.0:
			c.garrison[p] = int(round(c.garrison[p] * (1.0 + float(d["neutral_growth"]))))


## f's province nearest the edge of the world (not the capital, no army or invaders there), -1 if none.
static func _edge_province(c: Campaign, f: int) -> int:
	var best := -1
	var best_d := INF
	for p in c.map.province_count:
		if c.owner[p] != f or c.is_capital(p) or c.invaders.has(p) or not c.armies_in(p).is_empty():
			continue
		var d := _edge_distance(c, p)
		if d < best_d:
			best_d = d
			best = p
	return best


static func _edge_distance(c: Campaign, p: int) -> float:
	var pos := c.map.center[p]
	return minf(minf(pos.x, c.map.width - pos.x), minf(pos.y, c.map.height - pos.y))


## Is this a week of the long winter (modifier)?
static func winter(c: Campaign) -> bool:
	return c.has_modifier("long_winter") and c.week() % int(GameData.table("modifiers")["long_winter"]["every_weeks"]) == 0


## The value of a modifier's field (1.0 / default when the modifier is off).
static func mod_value(c: Campaign, key: String, field: String, default: float = 1.0) -> float:
	if not c.has_modifier(key):
		return default
	return float(GameData.table("modifiers").get(key, {}).get(field, default))
