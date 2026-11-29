extends RefCounted


func _game(seed_value: int = 21, freq: int = 2) -> Campaign:
	return Campaign.new_game({"seed": seed_value, "provinces": 40, "map_type": "continents", "continents": 2,
			"ai_count": 3, "ai_aggression": 1, "difficulty": 1, "race": "light", "modifiers": [], "events": freq})


func _rich(c: Campaign) -> void:
	for k in c.player()["res"]:
		c.player()["res"][k] = 5000.0


## Gives the player a second (non-capital) province next to the capital.
func _second_province(c: Campaign) -> int:
	var cap: int = c.player()["capital"]
	for q in c.map.neighbors[cap]:
		if c.owner[q] == -1:
			c.owner[q] = 0
			return q
	return -1


func test_every_event_is_well_formed() -> String:
	var c := _game()
	_rich(c)
	_second_province(c)
	for r in c.map.neighbors[c.player()["capital"]]:
		if c.owner[r] != 0:
			c.owner[r] = 1   # a neighbour for the border dispute
			break
	c.turn = 20
	for key: String in GameData.table("events"):
		for a in c.armies:   # earlier events may have put soldiers in the small province: back to the capital
			if a["faction"] == 0:
				a["province"] = c.player()["capital"]
		var ev := c.random_events.make_event(0, key)
		if ev.is_empty():
			return "event %s does not fit a normal game" % key
		var n := c.random_events.choices(ev).size()
		if n == 0:
			return "event %s has no choices" % key
		for i in n:
			for e in c.random_events.effects(ev, i):
				if not ["res", "yield", "units", "lose_units", "opinion", "revolt", "level", "building"].has(e["type"]):
					return "event %s: unknown effect %s" % [key, e["type"]]
			if not c.random_events.choose(c.random_events.make_event(0, key), i):
				return "event %s choice %d failed for a rich player" % [key, i]
	return ""


func test_events_off_never_happen() -> String:
	var c := _game(21, 0)
	for i in 30:
		c.end_turn()
		if not c.random_events.pending.is_empty() or not c.random_events.mods.is_empty():
			return "events are off but one happened"
	return ""


func test_events_happen_often_and_get_answered() -> String:
	var c := _game(22, 3)
	var seen := 0
	for i in 25:
		c.begin_end_turn()
		c.pending_defenses.clear()
		c.finish_end_turn()
		seen += c.random_events.pending.size()
		c.answer_events_automatically()
	return "" if seen >= 3 else "frequent events: only %d for the player in 25 turns" % seen


func test_cost_is_paid_and_unaffordable_refused() -> String:
	var c := _game()
	c.turn = 10
	var ev := c.random_events.make_event(0, "mercenaries")
	var price: float = c.random_events.cost(ev, 0)["gold"]
	c.player()["res"]["gold"] = price - 1.0
	if c.random_events.choose(ev, 0):
		return "hiring without the gold should fail"
	c.player()["res"]["gold"] = price + 5.0
	var cap: int = c.player()["capital"]
	var before := AutoBattle.count(c.army_of(0, cap).get("units", {}))
	if not c.random_events.choose(ev, 0):
		return "hiring with the gold should work"
	if absf(float(c.player()["res"]["gold"]) - 5.0) > 0.01:
		return "the price was not paid"
	var after := 0
	for a in c.armies:
		if a["faction"] == 0:
			after += AutoBattle.count(a["units"])
	return "" if after > before else "no mercenaries joined"


func test_plague_cuts_yield_then_expires() -> String:
	var c := _game()
	var p: int = c.player()["capital"]
	var base: float = c.province_yield(p)["gold"]
	var ev := c.random_events.make_event(0, "plague")
	ev["province"] = p
	c.random_events.choose(ev, 1)   # endure: x0.4 for 5 turns
	var sick: float = c.province_yield(p)["gold"]
	if absf(sick - base * 0.4) > 0.01:
		return "plague should cut the yield to 40%% (%.1f -> %.1f)" % [base, sick]
	for i in 5:
		c.random_events.tick()
	return "" if absf(c.province_yield(p)["gold"] - base) < 0.01 else "the plague should be over after 5 turns"


func test_faction_harvest_changes_income() -> String:
	var c := _game()
	var food: float = c.income(0)["food"] + c.upkeep(0).get("food", 0.0)
	var ev := c.random_events.make_event(0, "good_harvest")
	c.random_events.choose(ev, 0)
	var more: float = c.income(0)["food"] + c.upkeep(0).get("food", 0.0)
	return "" if absf(more - food * 1.5) < 0.01 else "a good harvest should give +50%% food (%.1f -> %.1f)" % [food, more]


func test_revolt_frees_the_province() -> String:
	var c := _game()
	var q := _second_province(c)
	c.turn = 10
	var ev := c.random_events.make_event(0, "revolt")
	if ev.is_empty() or ev["province"] != q:
		return "the revolt should hit the only non-capital province"
	c.random_events.choose(ev, 1)
	return "" if c.owner[q] == -1 and c.garrison[q] > 0 else "the province should become free land with rebels"


func test_events_survive_save() -> String:
	var c := _game()
	c.random_events.pending.append(c.random_events.make_event(0, "envoy"))
	c.random_events.choose(c.random_events.make_event(0, "bad_harvest"), 1)
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	var c2 := Campaign.from_dict(d)
	if c2.random_events.pending.size() != 1 or c2.random_events.pending[0]["key"] != "envoy":
		return "the pending event was lost"
	if c2.random_events.mods.size() != 1 or c2.random_events.mods[0]["turns"] != 4:
		return "the timed effect was lost"
	return "" if c2.random_events.choose(c2.random_events.pending[0], 1) else "a loaded event cannot be answered"
