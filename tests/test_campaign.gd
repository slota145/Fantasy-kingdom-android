extends RefCounted


func _game(seed_value: int = 11) -> Campaign:
	return Campaign.new_game({"seed": seed_value, "provinces": 40, "map_type": "continents", "continents": 2,
			"ai_count": 3, "ai_aggression": 1, "difficulty": 1, "race": "light", "modifiers": []})


func test_new_game_sets_capitals() -> String:
	var c := _game()
	if c.factions.size() != 4:
		return "expected 4 factions"
	for fac in c.factions:
		if c.owner[fac["capital"]] != fac["id"] or c.army_of(fac["id"], fac["capital"]).is_empty():
			return "faction %d has no capital or army" % fac["id"]
	return ""


func test_build_and_upgrade_spend_resources() -> String:
	var c := _game()
	var cap: int = c.player()["capital"]
	var gold: float = c.player()["res"]["gold"]
	if not c.build(0, cap, "market"):
		return "could not build a market in the capital"
	if c.build(0, cap, "market"):
		return "built the same building twice"
	if float(c.player()["res"]["gold"]) >= gold:
		return "building was free"
	c.player()["res"]["gold"] = 5000.0
	c.player()["res"]["wood"] = 5000.0
	c.player()["res"]["stone"] = 5000.0
	return "" if c.upgrade(0, cap) and c.level[cap] == 3 and not c.upgrade(0, cap) else "upgrade to level 3 (max) failed"


func test_conquer_neutral_neighbour() -> String:
	var c := _game()
	var cap: int = c.player()["capital"]
	var army := c.army_of(0, cap)
	army["units"] = {"knight": 200}
	var target := -1
	for q in c.map.neighbors[cap]:
		if c.owner[q] == -1:
			target = q
			break
	if target < 0:
		return ""   # capital surrounded by others: nothing to test on this seed
	var r := c.move_army(army["id"], target)
	if not r.get("won", false) or c.owner[target] != 0:
		return "200 knights should take a neutral province: %s" % r
	return "" if c.army_of(0, target).size() > 0 and int(c.army_of(0, target)["moves"]) == 0 else "army should be there with no moves left"


func test_ai_plays_many_turns() -> String:
	var c := _game(5)
	for t in 40:
		c.end_turn()
	var owned := 0
	for p in c.map.province_count:
		if c.owner[p] > 0:
			owned += 1
	return "" if owned > 3 else "AI did not expand in 40 turns (owns %d)" % owned


func test_save_load_roundtrip() -> String:
	var c := _game(8)
	for t in 5:
		c.end_turn()
	var text := JSON.stringify(c.to_dict())
	var d: Campaign = Campaign.from_dict(JSON.parse_string(text))
	if d.owner != c.owner or d.turn != c.turn or d.armies.size() != c.armies.size():
		return "loaded state differs"
	c.end_turn()
	d.end_turn()
	return "" if d.owner == c.owner else "the game must continue the same after loading"
