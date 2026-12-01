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
		if not (GameData.table("races")[race] as Dictionary).get("enabled", false):
			continue   # coming soon: no units, perks or techs yet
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


# ------------------------------------------------------------------ raids

func _raid_setup(c: Campaign) -> Array:
	var cap: int = c.player()["capital"]
	var target := -1
	for q in c.map.neighbors[cap]:
		if c.owner[q] == -1:
			target = q
			break
	c.owner[target] = 1
	c.diplomacy.relations[Diplomacy._key(0, 1)]["state"] = Diplomacy.WAR
	var army := c.army_of(0, cap)
	army["units"] = {"knight": 300}
	return [army, target, cap]


func test_raid_takes_loot_and_devastates() -> String:
	var c := _game()
	var s := _raid_setup(c)
	var target: int = s[1]
	c.factions[1]["res"]["gold"] = 1000.0
	var gold := float(c.player()["res"]["gold"])
	var income := float(c.province_yield(target)["gold"])
	var r := c.attack(s[0]["id"], target, {}, true)
	if not r.get("won", false) or not r.get("raid", false):
		return "the raid should win"
	if c.owner[target] != 1:
		return "a raid must not take the province"
	if int(c.army_by_id(s[0]["id"])["province"]) != int(s[2]):
		return "the raiders should stay home"
	if float(c.player()["res"]["gold"]) <= gold or float(c.factions[1]["res"]["gold"]) >= 1000.0:
		return "loot should move from the victim to the raider"
	if c.devastated[target] <= 0 or float(c.province_yield(target)["gold"]) >= income:
		return "the raided province should yield less"
	for i in 4:
		c.finish_end_turn()
	return "" if c.devastated[target] == 0 else "devastation should wear off"


func test_raid_on_free_land_weakens_garrison() -> String:
	var c := _game()
	var s := _raid_setup(c)
	var target: int = s[1]
	c.owner[target] = -1
	c.garrison[target] = 40
	var r := c.attack(s[0]["id"], target, {}, true)
	if not r.get("won", false):
		return "the raid should win"
	return "" if c.owner[target] == -1 and c.garrison[target] < 40 else "free land should stay free with a weaker garrison"


func test_ai_raids_sometimes() -> String:
	var c := _game(2, 31)
	c.config["ai_aggression"] = 2
	for i in 80:
		c.begin_end_turn()
		if c.pending_defenses.any(func(d: Dictionary) -> bool: return d.get("raid", false)) \
				or c.devastated.count(0) < c.devastated.size():
			return ""
		c.pending_defenses.clear()
		c.finish_end_turn()
	return "the AI never raided in 80 turns"


# ------------------------------------------------------------------ blight

func test_undead_land_withers_and_heals() -> String:
	var c := Campaign.new_game({"seed": 5, "provinces": 50, "map_type": "continents", "continents": 2,
			"ai_count": 2, "ai_aggression": 0, "difficulty": 1, "race": "undead", "modifiers": []})
	var cap: int = c.player()["capital"]
	if c.blight[cap] < 1.0 or c.blight_kind[cap] != "wasteland":
		return "the undead capital should start as wasteland"
	var p := -1
	for q in c.map.neighbors[cap]:
		if c.owner[q] == -1:
			p = q
			break
	c.owner[p] = 0
	for i in 2:
		c._spread_blight()
	if c.blight[p] <= 0.0 or c.blight[p] >= 1.0:
		return "new undead land should wither step by step (%.2f)" % c.blight[p]
	for i in 4:
		c._spread_blight()
	var food_undead := float(c.province_yield(p).get("food", 0.0))
	c.owner[p] = 1   # taken by a living race
	if c.blight_of(1) != "":
		return "faction 1 should be a living race for this test"
	if float(c.province_yield(p).get("food", 0.0)) >= food_undead:
		return "the wasteland should feed a living race less"
	for i in 10:
		c._spread_blight()
	return "" if c.blight[p] == 0.0 and c.blight_kind[p] == "" else "the land should heal under a living race"


func test_save_keeps_blight() -> String:
	var c := Campaign.new_game({"seed": 5, "provinces": 50, "map_type": "continents", "continents": 2,
			"ai_count": 2, "ai_aggression": 0, "difficulty": 1, "race": "demons", "modifiers": []})
	var d := Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	return "" if d.blight == c.blight and d.blight_kind == c.blight_kind else "save lost blight"


# ------------------------------------------------------------------ week events

func test_week_event_rolled_each_week() -> String:
	var c := _game()
	var seen := {}
	for i in 7 * 12:
		c.end_turn()
		if c.day() == 1 and c.week() >= 2:
			if c.week_event == "":
				return "week %d has no event" % c.week()
			seen[c.week_event] = true
	return "" if seen.size() >= 4 else "too few different weeks: %s" % [seen.keys()]


func test_week_events_off_with_random_events_off() -> String:
	var c := _game()
	c.config["events"] = 0
	c.turn = 7
	c.finish_end_turn()
	return "" if c.week_event == "" else "no week event when random events are off"


func test_week_multipliers() -> String:
	var c := _game()
	var gold := float(c.income(0)["gold"])
	var p := Array(c.owner).find(-1)
	var def := AutoBattle.power(c.defenders(p, 0))
	var cost := float(c.recruit_cost("knight", 10)["gold"])
	c.week_event = "merchants"
	if float(c.income(0)["gold"]) <= gold:
		return "merchants week should add gold"
	c.week_event = "dragon"
	if AutoBattle.power(c.defenders(p, 0)) <= def:
		return "dragon week should strengthen free lands"
	c.week_event = "recruits"
	return "" if float(c.recruit_cost("knight", 10)["gold"]) < cost else "recruits week should make soldiers cheaper"


func test_invasion_blocks_income_until_beaten() -> String:
	var c := _game()
	var cap: int = c.player()["capital"]
	var p := -1
	for q in c.map.neighbors[cap]:
		if c.owner[q] == -1:
			p = q
			break
	c.owner[p] = 0
	var gold := float(c.income(0)["gold"])
	if c._invade(0, 10) != p:
		return "the only other province should be invaded"
	if not c.province_yield(p).is_empty() or float(c.income(0)["gold"]) >= gold:
		return "an invaded province should give nothing"
	if c.is_friendly(0, p) or not c.can_attack(0, p):
		return "the owner should be able to attack the invaders"
	var army := c.army_of(0, cap)
	army["units"] = {"knight": 300}
	var r := c.attack(army["id"], p)
	if not r.get("won", false) or int(r["defender"]) != -1:
		return "the owner should beat the invaders (defender = free land)"
	if c.invaders.has(p) or c.owner[p] != 0:
		return "the province should be free of invaders and still the owner's"
	return "" if float(c.province_yield(p).get("gold", 0.0)) > 0.0 else "income should come back"


func test_save_keeps_week_and_invaders() -> String:
	var c := _game()
	var cap: int = c.player()["capital"]
	for q in c.map.neighbors[cap]:
		if c.owner[q] == -1:
			c.owner[q] = 0
			break
	c.week_event = "invasion"
	c._invade(0, 10)
	var d := Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	return "" if d.week_event == "invasion" and d.invaders.size() == c.invaders.size() \
			and d.invaders.keys()[0] is int else "save lost the week or the invaders"
