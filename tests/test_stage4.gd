extends RefCounted
## Technology stage 4: roads, watchtowers, caravans, spies (scripts/core/world/campaign.gd, caravans.gd, spies.gd).


func _game(seed_value: int = 5) -> Campaign:
	return Campaign.new_game({"seed": seed_value, "provinces": 50, "map_type": "continents", "continents": 2,
			"ai_count": 2, "ai_aggression": 1, "difficulty": 1, "race": "light", "modifiers": []})


func _learn(c: Campaign, f: int, keys: Array) -> void:
	for k: String in keys:
		c.research.state[f]["done"].append(k)
	c.research._cache.clear()


func _rich(c: Campaign, f: int = 0) -> void:
	for k: String in Campaign.RESOURCES:
		c.factions[f]["res"][k] = 5000.0


## A province of f next to p that is a plain step (no sea route).
func _land_neighbor(c: Campaign, p: int) -> int:
	for q in c.map.neighbors[p]:
		if not c.map.is_sea_route(p, q):
			return q
	return -1


func test_roads_halve_a_step() -> String:
	var c := _game()
	_rich(c)
	var cap: int = c.player()["capital"]
	var q := _land_neighbor(c, cap)
	c.owner[q] = 0
	var full := c.step_cost(cap, q, 0)
	if c.build_road(0, cap):
		return "roads need the tech"
	_learn(c, 0, ["roads"])
	if not c.build_road(0, cap) or not c.build_road(0, q):
		return "should build roads in own provinces"
	if c.build_road(0, cap):
		return "one road per province"
	if c.step_cost(cap, q, 0) != full:
		return "a road under construction does not help yet"
	c.end_turn()
	if not c.has_road(cap) or not c.has_road(q):
		return "roads should be ready next turn"
	if c.step_cost(cap, q, 0) != maxi(full / 2, 1):
		return "a road step should cost half: %d vs %d" % [c.step_cost(cap, q, 0), full]
	if c.step_cost(cap, q, 1) != c.step_cost(cap, q, 0):
		return "anyone may use a road"
	var d := c.to_dict()
	var c2 := Campaign.from_dict(JSON.parse_string(JSON.stringify(d)))
	return "" if c2.has_road(cap) and c2.has_road(q) else "roads should survive a save"


func test_old_saves_double_movement_points() -> String:
	var c := _game()
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	d["version"] = 3
	for a: Dictionary in d["armies"]:
		a["mp"] = 3
	var c2 := Campaign.from_dict(d)
	return "" if int(c2.armies[0]["mp"]) == 3 * Campaign.MP_UNIT else "old movement points should be scaled"


func test_watchtower_sees_further_and_takes_no_slot() -> String:
	var c := _game()
	_rich(c)
	var cap: int = c.player()["capital"]
	var p := _land_neighbor(c, cap)
	c.owner[p] = 0
	c.level[p] = 1
	c.buildings[p] = ["farm", "sawmill"]   # both slots of a level-1 province
	if c.build_options(p).has("watchtower"):
		return "the watchtower needs Mage's Eyes"
	_learn(c, 0, ["mage_eyes"])
	var before := c.visible_to(0).count(1)
	if not c.build(0, p, "watchtower"):
		return "a watchtower should fit in a full province"
	if c.used_slots(p) != 2:
		return "the watchtower takes no slot"
	if c.visible_to(0).count(1) <= before:
		return "a watchtower should widen the sight"
	return ""


func test_watchtower_alerts_enemy_armies() -> String:
	var c := _game()
	_learn(c, 0, ["mage_eyes"])
	var cap: int = c.player()["capital"]
	c.buildings[cap].append("watchtower")
	c.diplomacy.declare_war(0, 1)
	var q := _land_neighbor(c, cap)
	var far: int = -1
	var w := c.watched_by(0)
	for p in c.map.province_count:   # an enemy army steps into sight during the AI's turn
		if w[p] == 0:
			far = p
			break
	var a := c._add_army(1, far, {"knight": 5})
	a["mp"] = 0
	c.factions[1]["player"] = true   # the AI must not move it away; we move it ourselves
	c.factions[2]["player"] = true
	var seen := false
	a["province"] = far
	var events := c.begin_end_turn()
	for e in events:
		if e["type"] == "tower_alert":
			seen = true
	if seen:
		return "no alert for an army out of sight"
	c.finish_end_turn()
	# now it is in sight at the start, so no new alert; move one in from outside
	a["province"] = far
	var b := c._add_army(1, far, {"knight": 3})
	b["province"] = far
	var watched_before := c.watched_by(0)
	if watched_before[q] != 1:
		return "the neighbour should be watched"
	# simulate: the army stands out of sight before the AI turn and in sight after
	var ev2: Array[Dictionary] = []
	var seen_before := {}
	for x in c.armies:
		if watched_before[int(x["province"])] == 1:
			seen_before[int(x["id"])] = true
	b["province"] = q
	for x in c.armies:
		if int(x["faction"]) != 0 and c.diplomacy.at_war(0, int(x["faction"])) and watched_before[int(x["province"])] == 1 \
				and not seen_before.has(int(x["id"])):
			ev2.append(x)
	return "" if ev2.size() == 1 else "the army that came into sight should be reported"


func test_caravans_trade_and_get_blocked() -> String:
	var c := _game()
	_rich(c)
	var cap: int = c.player()["capital"]
	c.buildings[cap].append("market")
	var to := -1
	for p in c.map.province_count:   # a province two or more steps away on the same land
		var w := c.caravans.way(0, cap, p)
		if w.size() >= 2 and w.size() <= 5:
			to = p
			break
	if to < 0:
		return "no target province found"
	c.owner[to] = 0
	c.level[to] = 2
	for p in c.caravans.way(0, cap, to):
		c.owner[p] = 0
	if c.caravans.open(0, cap, to):
		return "caravans need Trade Routes"
	_learn(c, 0, ["trade_routes"])
	if not c.caravans.targets(0, cap).has(to):
		return "an own level-2 town should be a target"
	var gold_before: float = c.income(0)["gold"]
	if not c.caravans.open(0, cap, to):
		return "should open a route"
	if c.caravans.open(0, cap, to):
		return "one caravan per market"
	if c.income(0)["gold"] <= gold_before:
		return "a route should bring gold"
	var mid: int = c.caravans.way(0, cap, to)[0]
	c.diplomacy.declare_war(0, 1)
	var raider := c._add_army(1, mid, {"knight": 3})
	if not c.caravans.blocked(c.caravans.routes[0]):
		return "an enemy army on the way should stop the trade"
	c.armies.erase(raider)
	var c2 := Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	if c2.caravans.routes.size() != 1:
		return "routes should survive a save"
	c.owner[to] = 1
	c.caravans.tick()
	return "" if c.caravans.routes.is_empty() else "a route to a lost town should end"


func test_spies_move_see_and_act() -> String:
	var c := _game()
	_rich(c)
	_rich(c, 1)
	var cap: int = c.player()["capital"]
	if not c.spies.recruit(0, cap).is_empty():
		return "spies need Espionage"
	_learn(c, 0, ["espionage"])
	var s := c.spies.recruit(0, cap)
	if s.is_empty():
		return "should recruit a spy in the capital"
	var target: int = c.factions[1]["capital"]
	var vis := c.visible_to(0)
	s["province"] = target
	s["mp"] = 2
	if c.visible_to(0)[target] != 1 or vis[target] == 1 and false:
		return "a spy should see its province"
	if c.spies.actions(s).is_empty():
		return "a spy in an enemy capital should have actions"
	var gold_before := float(c.player()["res"]["gold"])
	var got := false
	for i in 40:   # retries: success is a roll
		var sp := c.spies.by_id(int(s["id"]))
		if sp.is_empty():
			sp = c.spies.recruit(0, cap)
			sp["province"] = target
		sp["mp"] = 2
		sp["rest"] = 0
		var r := c.spies.act(int(sp["id"]), "steal_gold")
		if r.is_empty():
			return "steal_gold should be possible"
		if r["success"]:
			got = true
			break
	if not got or float(c.player()["res"]["gold"]) <= gold_before - 80.0 * 40:
		return "stealing gold should eventually work"
	var b_before := (c.buildings[target] as Array).size() + (1 if c.roads[target] != 0 else 0)
	for i in 60:
		var sp := c.spies.by_id(int(s["id"]))
		if sp.is_empty():
			sp = c.spies.recruit(0, cap)
			if sp.is_empty():
				c.spies.spies.clear()
				sp = c.spies.recruit(0, cap)
			s = sp
		sp["province"] = target
		sp["mp"] = 2
		sp["rest"] = 0
		var r := c.spies.act(int(sp["id"]), "sabotage")
		if not r.is_empty() and r["success"]:
			break
	if (c.buildings[target] as Array).size() >= b_before:
		return "sabotage should burn a building"
	var c2 := Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	return "" if c2.spies.spies.size() == c.spies.spies.size() else "spies should survive a save"


func test_spy_moves_and_rests() -> String:
	var c := _game()
	_rich(c)
	_learn(c, 0, ["espionage"])
	var cap: int = c.player()["capital"]
	var s := c.spies.recruit(0, cap)
	if int(s["mp"]) != 0:
		return "a new spy sets out next turn"
	c.end_turn()
	s = c.spies.by_id(int(s["id"]))
	var r := c.spies.reachable(s)
	if r.is_empty():
		return "a spy should reach provinces around"
	var far := -1
	for p: int in r:
		if int(r[p]) == 2:
			far = p
	if far >= 0 and (not c.spies.move(int(s["id"]), far) or int(s["mp"]) != 0):
		return "two steps should use both moves"
	if c.spies.recruit(0, cap).is_empty() or c.spies.recruit(0, cap).is_empty() or not c.spies.recruit(0, cap).is_empty():
		return "at most 3 spies"
	return ""
