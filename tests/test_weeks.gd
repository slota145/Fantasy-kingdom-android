extends RefCounted
## Weeks, neutral garrisons of many races that grow each week (data/campaign.json).


func _game(growth: int = 2, seed_value: int = 5) -> Campaign:
	return Campaign.new_game({"seed": seed_value, "provinces": 50, "map_type": "continents", "continents": 2,
			"ai_count": 2, "ai_aggression": 1, "difficulty": 1, "race": "light", "modifiers": [],
			"neutral_growth": growth})


func _power(units: Dictionary) -> float:
	var s := 0.0
	for k: String in units:
		s += GameData.unit_power(k) * int(units[k])
	return s


func test_week_and_day() -> String:
	var c := _game()
	c.turn = 1
	if c.week() != 1 or c.day() != 1:
		return "turn 1 should be week 1 day 1"
	c.turn = 7
	if c.week() != 1 or c.day() != 7:
		return "turn 7 should be week 1 day 7"
	c.turn = 8
	return "" if c.week() == 2 and c.day() == 1 else "turn 8 should be week 2 day 1"


func test_neutral_races_vary() -> String:
	var c := _game()
	var races := {}
	for p in c.map.province_count:
		if c.owner[p] == -1:
			races[c.garrison_race[p]] = true
	return "" if races.size() >= 3 else "free provinces should be held by several races, got %s" % [races.keys()]


func test_garrison_power_matches_strength() -> String:
	for race: String in GameData.table("races"):
		for qweek in [1, 3, 4, 5, 6, 9]:
			var units := Campaign.garrison_units(12, race, qweek)
			var want := 12.0 * GameData.unit_power("knight")
			var got := _power(units)
			if got < want * 0.95 or got > want * 1.35:
				return "%s week %d: power %.0f, want ~%.0f (%s)" % [race, qweek, got, want, units]
			for k: String in units:
				if String(GameData.unit(k).get("race", "")) != race:
					return "%s garrison has %s" % [race, k]
	return ""


func test_quality_rises_with_weeks() -> String:
	var early := Campaign.garrison_units(30, "orcs", 1)
	var late := Campaign.garrison_units(30, "orcs", 8)
	if early.has("troll") or early.has("orc_warrior_elite"):
		return "week 1 garrison should have no heavy or elite units: %s" % [early]
	if not late.keys().any(func(k: String) -> bool: return k.ends_with("_elite")):
		return "week 8 garrison should field elite units: %s" % [late]
	return "" if AutoBattle.count(late) < AutoBattle.count(early) else "better troops should mean fewer soldiers"


func test_garrisons_grow_each_week() -> String:
	var c := _game(2)
	var p := Array(c.owner).find(-1)
	var start := c.garrison[p]
	for i in 7:
		c.end_turn()
	if c.owner[p] != -1:
		return ""   # somebody took it
	return "" if c.garrison[p] > start else "garrison should grow in week 2 (%d -> %d)" % [start, c.garrison[p]]


func test_growth_off_keeps_garrisons() -> String:
	var c := _game(0)
	var p := Array(c.owner).find(-1)
	var start := c.garrison[p]
	c.turn = 7
	c.finish_end_turn()
	return "" if c.garrison[p] == start and c.quality_week() == 1 else "growth off should keep garrisons as they are"


func test_garrison_growth_is_capped() -> String:
	var c := _game(3)
	var p := Array(c.owner).find(-1)
	c.turn = 7 * 40
	for i in 30:
		c._weekly_growth()
	var cap := int(round(c.garrison_base[p] * float(GameData.table("campaign")["growth_cap"])))
	return "" if c.garrison[p] <= cap else "garrison %d over cap %d" % [c.garrison[p], cap]


func test_militia_is_owner_race() -> String:
	var c := _game()
	var cap := int(c.factions[1]["capital"])
	var d := c.defenders(cap, 0)
	for k: String in d:
		if String(GameData.unit(k).get("race", "")) != String(c.factions[1]["race"]):
			return "militia of %s has %s" % [c.factions[1]["race"], k]
	return ""


func test_save_keeps_neutral_races() -> String:
	var c := _game()
	var d := Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	return "" if d.garrison_race == c.garrison_race and d.garrison_base == c.garrison_base else "save lost neutral races"
