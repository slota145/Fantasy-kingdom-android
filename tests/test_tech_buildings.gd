extends RefCounted
## Technology stage 2 buildings (data/buildings.json): forge, granary, mine, siege workshop and the siege machines.


func _game(seed_value: int = 5, race: String = "light") -> Campaign:
	var c := Campaign.new_game({"seed": seed_value, "provinces": 50, "map_type": "continents", "continents": 2,
			"ai_count": 2, "ai_aggression": 1, "difficulty": 1, "race": race, "modifiers": []})
	for k in ["gold", "wood", "stone", "food", "mana"]:
		c.player()["res"][k] = 9000.0
	return c


func _learn(c: Campaign, f: int, keys: Array) -> void:
	for k: String in keys:
		c.research.state[f]["done"].append(k)
	c.research._cache.clear()


## A province of terrain t given to faction f (or -1 when the map has none).
func _land(c: Campaign, f: int, t: String) -> int:
	for p in c.map.province_count:
		if c.map.terrain[p] == t and not c.is_capital(p):
			c.owner[p] = f
			c.invaders.erase(p)
			return p
	return -1


func test_buildings_need_their_tech() -> String:
	var c := _game()
	var cap: int = c.player()["capital"]
	for b in ["forge", "granary", "siege_workshop"]:
		if c.build_options(cap).has(b):
			return "%s should need its technology" % b
	_learn(c, 0, ["smithing", "iron_plough", "coinage", "granaries", "mana_crystals", "cartography", "thick_hulls",
			"engineering"])
	for b in ["forge", "granary", "siege_workshop"]:
		if not c.build(0, cap, b):
			return "could not build %s after its technology" % b
	return ""


func test_mine_only_on_hills_and_mountains() -> String:
	var c := _game()
	_learn(c, 0, ["iron_plough", "coinage", "mining"])
	var hill := _land(c, 0, "hills")
	var plain := _land(c, 0, "plains")
	if hill < 0 or plain < 0:
		return "the test map needs hills and plains"
	if c.build_options(plain).has("mine"):
		return "no mine on the plains"
	var base := float(c.province_yield(hill).get("gold", 0.0))
	if not c.build(0, hill, "mine"):
		return "a mine should go on the hills"
	if float(c.province_yield(hill)["gold"]) <= base:
		return "a mine should give gold"
	var with_mine := float(c.province_yield(hill)["gold"])
	c.traits[hill] = "gold_vein"
	var vein := float(c.province_yield(hill)["gold"]) - with_mine
	var trait_gold := float(GameData.table("traits")["gold_vein"]["yield"]["gold"]) * (1.0 + 0.5 * (c.level[hill] - 1))
	return "" if vein > trait_gold + 0.5 else "a gold vein should raise the mine's gold (got +%.1f)" % vein


func test_dwarves_mine_with_deep_shafts() -> String:
	var c := _game(5, "dwarves")
	var hill := _land(c, 0, "hills")
	if c.build_options(hill).has("mine"):
		return "no mine without a technology"
	_learn(c, 0, ["iron_plough", "coinage", "deep_shafts"])
	return "" if c.build_options(hill).has("mine") else "deep shafts should unlock the mine"


func test_forge_arms_the_whole_kingdom_once() -> String:
	var c := _game()
	_learn(c, 0, ["smithing"])
	var cap: int = c.player()["capital"]
	if c.research.battle_values(0).has("dmg_all"):
		return "no forge, no bonus"
	c.build(0, cap, "forge")
	if absf(float(c.research.battle_values(0).get("dmg_all", 0.0)) - 0.1) > 0.001:
		return "a forge should give +10% damage"
	var other := _land(c, 0, "plains")
	c.level[other] = 3
	c.build(0, other, "forge")
	if absf(float(c.research.battle_values(0).get("dmg_all", 0.0)) - 0.1) > 0.001:
		return "two forges must not stack"
	if c.research.battle_values(0).has("armor"):
		return "armour only from an upgraded forge"
	if not c.upgrade_building(0, cap, "forge"):
		return "could not upgrade the forge"
	if absf(float(c.research.battle_values(0).get("armor", 0.0)) - 1.0) > 0.001:
		return "an upgraded forge should give +1 armour"
	return "" if c.research.auto_factor(0, {"knight": 10}) > 1.0 else "the forge should count in auto-resolve"


func test_granary_feeds_armies_and_cheapens_the_town_hall() -> String:
	var c := _game()
	_learn(c, 0, ["iron_plough", "coinage", "granaries"])
	var cap: int = c.player()["capital"]
	for a in c.armies.duplicate():
		if a["faction"] == 0:
			c.armies.erase(a)
	c._add_army(0, cap, {"knight": 50})
	var food := float(c.upkeep(0).get("food", 0.0))
	var hall := int(c.upgrade_cost(cap).get("gold", 0))
	c.build(0, cap, "granary")
	if float(c.upkeep(0)["food"]) > food * 0.76:
		return "an army by a granary should eat 25% less (%.2f -> %.2f)" % [food, c.upkeep(0)["food"]]
	if hall > 0 and int(c.upgrade_cost(cap)["gold"]) >= hall:
		return "a granary should cheapen the town hall"
	return ""


func test_granary_holds_off_famine() -> String:
	var c := _game()
	_learn(c, 0, ["iron_plough", "coinage", "granaries"])
	var cap: int = c.player()["capital"]
	c.build(0, cap, "granary")
	for a in c.armies.duplicate():
		if a["faction"] == 0:
			c.armies.erase(a)
	var army := c._add_army(0, cap, {"knight": 3000})   # eats far more than the land gives
	for turn in 3:
		c.player()["res"]["food"] = 0.0
		c.end_turn()
		if int(army["units"].get("knight", 0)) < 3000:
			return "the granary should hold off desertion on turn %d" % (turn + 1)
	c.player()["res"]["food"] = 0.0
	c.end_turn()
	return "" if int(army["units"].get("knight", 0)) < 3000 else "after the granary's turns the army deserts"


func test_every_race_raises_siege_machines_at_a_workshop() -> String:
	for race: String in GameData.table("races"):
		var c := _game(5, race)
		var roster := c.roster(0)
		if not roster.has("catapult") or not roster.has("ram"):
			return "%s should be able to raise siege machines" % race
	var c := _game()
	var cap: int = c.player()["capital"]
	if c.can_recruit(cap, "catapult"):
		return "a catapult needs a siege workshop"
	_learn(c, 0, ["iron_plough", "mana_crystals", "cartography", "thick_hulls", "engineering"])
	c.build(0, cap, "siege_workshop")
	return "" if c.recruit(0, cap, "catapult") else "the workshop should raise catapults"


func test_siege_machines_cut_the_walls_in_auto_resolve() -> String:
	var c := _game()
	var p := _land(c, 1, "plains")
	(c.buildings[p] as Array).append("walls")
	var full := c.defense_bonus(p)
	if full <= 0.0:
		return "walls should defend"
	var some := c.defense_bonus(p, {"knight": 50, "catapult": 10})
	if not (some < full and some > 0.0):
		return "10 machines should cut part of the walls (%.2f of %.2f)" % [some, full]
	return "" if c.defense_bonus(p, {"knight": 50, "ram": 10, "catapult": 10}) < 0.001 \
			else "20 machines should cancel the walls"


func test_ai_builds_the_new_buildings() -> String:
	var c := _game(11)
	for f in range(1, c.factions.size()):
		_learn(c, f, ["smithing", "iron_plough", "coinage", "granaries", "mining"])
		c.factions[f]["res"]["gold"] = 5000.0
		c.factions[f]["res"]["wood"] = 5000.0
		c.factions[f]["res"]["stone"] = 5000.0
	for t in 12:
		c.end_turn()
	var seen := {}
	for p in c.map.province_count:
		if c.owner[p] > 0:
			for b: String in c.buildings[p]:
				seen[b] = true
	return "" if seen.has("forge") and seen.has("granary") else "the AI should build forges and granaries (%s)" % str(seen.keys())
