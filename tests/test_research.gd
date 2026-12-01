extends RefCounted
## Technologies (scripts/core/world/research.gd, data/techs.json) and their effects in the campaign and battles.


func _game(seed_value: int = 5, race: String = "light") -> Campaign:
	return Campaign.new_game({"seed": seed_value, "provinces": 50, "map_type": "continents", "continents": 2,
			"ai_count": 2, "ai_aggression": 1, "difficulty": 1, "race": race, "modifiers": []})


func _learn(c: Campaign, f: int, keys: Array) -> void:
	for k: String in keys:
		c.research.state[f]["done"].append(k)
	c.research._cache.clear()


func test_data_is_well_formed() -> String:
	for b in Research.branches():
		for lvl in range(1, 6):
			if Research.at(b, lvl).size() != 2:
				return "%s level %d should have 2 techs" % [b, lvl]
	for race: String in GameData.table("races"):
		if not (GameData.table("races")[race] as Dictionary).get("enabled", false):
			continue   # coming soon: no units, perks or techs yet
		if Research.race_techs(race).size() != 2:
			return "%s should have 2 race techs" % race
	for k: String in Research.all():
		if Research.cost(k) <= 0.0:
			return "%s has no cost" % k
		for key in ["TECH_" + k.to_upper(), "TECH_" + k.to_upper() + "_DESC"]:
			if TranslationServer.translate(key) == key:
				return "missing text " + key
	return ""


func test_every_faction_starts_with_capital_science() -> String:
	var c := _game()
	if c.research.state.size() != c.factions.size():
		return "no research state per faction"
	if c.income(0).get("science", 0.0) <= 0.0:
		return "the capital should give science"
	c.end_turn()
	if c.player()["res"].has("science"):
		return "science must not become a stored resource"
	if c.research.points(0) <= 0.0:
		return "the player's points should wait for a choice"
	return ""


func test_levels_open_one_after_another() -> String:
	var c := _game()
	if c.research.available(0, "coinage"):
		return "level 2 should need a level 1 tech of its branch"
	if not c.research.available(0, "iron_plough"):
		return "level 1 should be open"
	_learn(c, 0, ["iron_plough"])
	if not c.research.available(0, "coinage") or not c.research.available(0, "writing"):
		return "both level 2 techs should open after one level 1 tech"
	if c.research.available(0, "tempered_steel"):
		return "another branch must stay closed"
	if c.research.available(0, "bloody_loot") or c.research.available(0, "holy_vows"):
		return "race techs: only own race, after their level"
	_learn(c, 0, ["mana_crystals", "meditation"])
	if not c.research.available(0, "holy_vows"):
		return "holy vows should open after a level 2 magic tech"
	return ""


func test_points_complete_a_tech_and_carry_over() -> String:
	var c := _game()
	if not c.research.choose(0, "iron_plough"):
		return "could not choose"
	var done := c.research.add_points(0, Research.cost("iron_plough") + 5.0)
	if done != ["iron_plough"] or not c.research.known(0, "iron_plough"):
		return "the tech should be learned"
	if absf(c.research.points(0) - 5.0) > 0.01 or c.research.current(0) != "":
		return "the rest carries over and the player chooses again"
	var ai := c.research.add_points(1, 1000.0)
	if ai.size() < 3 or c.research.current(1) == "":
		return "the AI should pick on by itself"
	return ""


func test_yield_and_cost_effects() -> String:
	var c := _game()
	var cap: int = c.player()["capital"]
	var food := float(c.province_yield(cap)["food"])
	var gold := float(c.recruit_cost("knight", 10, cap)["gold"])
	var farm := float(c.building_cost(0, "farm", cap)["gold"])
	_learn(c, 0, ["iron_plough", "drill", "guilds"])
	if absf(float(c.province_yield(cap)["food"]) - food * 1.15) > 0.01:
		return "iron plough: +15% food"
	if absf(float(c.recruit_cost("knight", 10, cap)["gold"]) - gold * 0.9) > 0.01:
		return "drill: -10% gold"
	if float(c.building_cost(0, "farm", cap)["gold"]) >= farm:
		return "guilds: cheaper buildings"
	return ""


func test_library_and_academy() -> String:
	var c := _game()
	var cap: int = c.player()["capital"]
	c.player()["res"]["gold"] = 5000.0
	c.player()["res"]["stone"] = 5000.0
	c.player()["res"]["wood"] = 5000.0
	var base := float(c.province_yield(cap)["science"])
	if not c.build(0, cap, "library"):
		return "could not build a library"
	var lib := float(c.province_yield(cap)["science"])
	if lib <= base:
		return "a library should add science"
	if c.can_upgrade_building(cap, "library"):
		return "the academy needs Writing"
	_learn(c, 0, ["iron_plough", "writing"])
	if not c.upgrade_building(0, cap, "library"):
		return "could not upgrade to an academy"
	if absf(float(c.province_yield(cap)["science"]) - base - (lib - base) * 2.0) > 0.01:
		return "the academy should double the library's science"
	return ""


func test_movement_effects() -> String:
	var c := _game(5, "wood_elves")
	var a: Dictionary = c.armies.filter(func(x: Dictionary) -> bool: return x["faction"] == 0)[0]
	var mp := c.heroes.move_points(a)
	_learn(c, 0, ["drill", "chainmail", "logistics"])
	if c.heroes.move_points(a) != mp + Campaign.MP_UNIT:
		return "logistics: +1 movement"
	var forest := -1
	for p in c.map.province_count:
		if c.map.terrain[p] == "forest" or c.map.terrain[p] == "swamp":
			forest = p
			break
	var q: int = c.map.neighbors[forest][0]
	var before := c.step_cost(q, forest, 0)
	_learn(c, 0, ["forest_paths"])
	if c.step_cost(q, forest, 0) != before - (int(GameData.terrain(c.map.terrain[forest]).get("move", 1)) - 1) * Campaign.MP_UNIT:
		return "forest paths: forest and swamp cost 1"
	if c.step_cost(q, forest, 1) != before:
		return "other factions keep the full cost"
	if c.fleet_move_points(0) != Campaign.FLEET_MOVE_POINTS:
		return "fleets unchanged without cartography"
	return ""


func test_battle_values_and_auto_factor() -> String:
	var c := _game()
	var army := {"knight": 20, "archer": 10, "cavalry": 5}
	if c.research.auto_factor(0, army) != 1.0 or not c.research.battle_values(0).is_empty():
		return "no techs: no effect"
	_learn(c, 0, ["drill", "chainmail", "iron_plough"])
	var bv := c.research.battle_values(0)
	if float(bv.get("armor", 0.0)) != 1.0:
		return "chainmail should give +1 armour in battle"
	if c.research.auto_factor(0, army) <= 1.0:
		return "techs should strengthen an auto-resolved army"
	if Research.unit_class("cavalry") != Research.CLASS_CAVALRY or Research.unit_class("archer") != Research.CLASS_RANGED \
			or Research.unit_class("knight") != Research.CLASS_INFANTRY:
		return "unit classes"
	return ""


func test_battle_sim_uses_tech() -> String:
	var sims: Array[float] = []
	for with_tech in [false, true]:
		var sim := BattleSim.new(1, 2000.0, 1000.0)
		sim.load_unit_types("res://data/units.json")
		if with_tech:
			sim.set_tech(0, {"armor": 1.0, "hp_cavalry": 0.1, "dmg_all": 0.1})
		var i := sim.add_unit(sim.kind_index("cavalry"), 0, 100.0, 100.0)
		sims.append(sim.max_hp[i])
		if with_tech and sim._out(i, -1) < 1.09:
			return "dmg_all should raise the damage"
	if sims[1] <= sims[0]:
		return "heavy cavalry: more health"
	return ""


func test_save_and_load_keep_research() -> String:
	var c := _game()
	_learn(c, 0, ["iron_plough"])
	c.research.choose(0, "coinage")
	c.research.state[0]["points"] = 7.0
	var d := Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	if not d.research.known(0, "iron_plough") or d.research.current(0) != "coinage" or d.research.points(0) != 7.0:
		return "research lost on save/load"
	var old := c.to_dict()
	old.erase("research")
	var e := Campaign.from_dict(JSON.parse_string(JSON.stringify(old)))
	if e.research.state.size() != e.factions.size() or not e.research.done_list(0).is_empty():
		return "an old save should start with no techs"
	return ""


func test_ai_researches_over_a_campaign() -> String:
	var c := _game(7)
	for i in 30:
		c.end_turn()
		if c.winner != -1:
			break
	for f in range(1, c.factions.size()):
		if c.factions[f]["alive"] and c.research.done_list(f).is_empty():
			return "AI %d learned nothing in 30 turns" % f
	return ""


func test_unit_upgrades_list_what_applies() -> String:
	var c := _game()
	if not Research.unit_upgrades(c.research.battle_values(0), "knight").is_empty():
		return "a fresh kingdom should have no upgrades"
	_learn(c, 0, ["tempered_steel", "chainmail", "fire_arrows", "heavy_cavalry", "holy_vows"])
	var v := c.research.battle_values(0)
	var icons := func(kind: String) -> Array:
		return Research.unit_upgrades(v, kind).map(func(e: Dictionary) -> String: return e["icon"])
	if icons.call("knight") != ["melee", "armor"]:
		return "knight: %s" % [icons.call("knight")]
	if icons.call("archer") != ["ranged", "armor"]:
		return "archer: %s" % [icons.call("archer")]
	if icons.call("cavalry") != ["cavalry", "armor", "health"]:
		return "cavalry: %s" % [icons.call("cavalry")]
	if not icons.call("priest").has("heal"):
		return "priest: %s" % [icons.call("priest")]
	var dmg: Dictionary = Research.unit_upgrades(v, "archer")[0]
	if int(dmg["value"]) != 15 or TranslationServer.translate(String(dmg["key"])) == String(dmg["key"]):
		return "archer damage entry: %s" % dmg
	var army := Research.army_upgrades(v, {"knight": 10, "archer": 5})
	if army.size() != 3:
		return "army upgrades should merge the shields: %s" % [army]
	for e in army:
		if not ResourceLoader.exists("res://assets/ui/upgrades/%s.png" % e["icon"]):
			return "missing icon " + String(e["icon"])
	return ""


## AI duels (docs/units.md): the whole military branch (TECH_A=all) evens out about ×1.45 of the light army.
func test_auto_factor_matches_duels() -> String:
	var c := _game()
	_learn(c, 0, ["tempered_steel", "chainmail", "fire_arrows", "heavy_cavalry", "enchanted_blades"])
	var m := c.research.auto_factor(0, {"peasant": 40, "archer": 30, "knight": 40, "cavalry": 12, "priest": 6, "griffin_rider": 6})
	return "" if m > 1.35 and m < 1.6 else "full military techs should be worth about ×1.45 in auto-resolve, are ×%.2f" % m
