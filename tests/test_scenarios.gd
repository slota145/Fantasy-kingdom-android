extends RefCounted
## Scenarios, the chosen start and the modifiers of the new game setup (scripts/core/world/scenarios.gd).


func _game(extra: Dictionary = {}) -> Campaign:
	var cfg := {"seed": 9, "provinces": 70, "map_type": "pangaea", "ai_count": 4, "race": "light", "fog": true,
			"modifiers": []}
	cfg.merge(extra, true)
	return Campaign.new_game(cfg)


func _owned(c: Campaign, f: int) -> int:
	var n := 0
	for p in c.map.province_count:
		if c.owner[p] == f:
			n += 1
	return n


func test_chosen_start_is_the_capital() -> String:
	var probe := _game()
	var cands := probe.start_candidates()
	var start: int = cands[cands.size() / 2]
	var c := Campaign.new_game(probe.config.merged({"start": start}), probe.map)
	if int(c.player()["capital"]) != start or c.owner[start] != 0:
		return "the player should start in the chosen province"
	var d := c._steps_from(start)
	for fac in c.factions:
		if not fac["player"] and d[int(fac["capital"])] < 2:
			return "an AI capital right next to the chosen start"
	if c.map != probe.map:
		return "the start pick should reuse the generated world"
	return ""


func test_good_vs_evil_sides_are_locked() -> String:
	var c := _game({"scenario": "good_vs_evil", "race": "dwarves"})
	var evil := 0
	for fac in c.factions:
		var f: int = fac["id"]
		var side := Scenarios.side_of(String(fac["race"]))
		if side == "evil":
			evil += 1
		if f == 0:
			continue
		var want := Diplomacy.ALLIANCE if side == "good" else Diplomacy.WAR
		if c.diplomacy.state(0, f) != want:
			return "%s should be %s with the dwarves" % [fac["race"], want]
	if evil == 0:
		return "nobody on the evil side"
	for fac in c.factions:
		if Scenarios.side_of(String(fac["race"])) == "good" and int(fac["id"]) != 0:
			c.diplomacy.declare_war(0, int(fac["id"]))
			if c.diplomacy.at_war(0, int(fac["id"])):
				return "a locked alliance was broken"
			return ""
	return "no good ally to test"


func test_last_stand_ai_holds_the_world() -> String:
	var c := _game({"scenario": "last_stand"})
	if _owned(c, 0) != 1:
		return "the player should hold exactly one province, has %d" % _owned(c, 0)
	var free := _owned(c, -1)
	if free > c.map.province_count / 10:
		return "%d provinces left free" % free
	if float(c.player()["res"]["gold"]) <= 300.0:
		return "the last stronghold should start richer"
	return ""


func test_king_of_hill_holder_wins() -> String:
	var c := _game({"scenario": "king_of_hill", "ai_count": 2})
	var hill := int(c.scenario_state.get("hill", -1))
	if hill < 0 or c.is_capital(hill):
		return "no Holy City (or it is a capital)"
	if Scenarios.extra_yield(c, hill).is_empty() == false:
		return "a free Holy City yields to nobody"
	c.owner[hill] = 0
	if float(c.province_yield(hill).get("science", 0.0)) <= 0.0:
		return "the Holy City should give science"
	for i in int(Scenarios.data("king_of_hill")["hold_turns"]):
		c.owner[hill] = 0
		c.end_turn()
		if c.winner == 0:
			return ""
	return "holding the Holy City long enough should win (turns %s)" % c.scenario_state.get("turns")


func test_invasion_waves_come() -> String:
	var c := _game({"scenario": "invasion", "ai_count": 2, "events": 0})
	var every := int(Scenarios.data("invasion")["every_weeks"])
	var cap: int = c.player()["capital"]
	for q in c.map.neighbors[cap]:   # a province for the horde to seize
		if c.owner[q] == -1:
			c.owner[q] = 0
			break
	var turns := every * int(GameData.table("campaign")["week_turns"])
	for i in turns:
		c.end_turn()
	if int(c.scenario_state.get("wave", 0)) < 1:
		return "no wave by week %d" % c.week()
	for p: int in c.invaders:
		if c.owner[p] == 0:
			return ""
	return "the horde should seize a province of the player"


func test_civil_war_one_race() -> String:
	var c := _game({"scenario": "civil_war", "race": "orcs"})
	for fac in c.factions:
		if fac["race"] != "orcs":
			return "%s in a civil war of orcs" % fac["race"]
	return ""


func test_fallen_empire_crumbles() -> String:
	var c := _game({"scenario": "fallen_empire", "ai_count": 3})
	var e := int(c.scenario_state.get("empire", -1))
	var start := _owned(c, e)
	if start < c.map.province_count * 0.4:
		return "the empire holds only %d of %d" % [start, c.map.province_count]
	if not c.diplomacy.at_war(0, e) or c.diplomacy.at_war(0, 2):
		return "small kingdoms: war with the empire, peace with each other"
	if Scenarios.income_mult(c, e) >= 1.0 or Scenarios.income_mult(c, 0) != 1.0:
		return "only the empire suffers corruption"
	c.turn = 1 + 10 * int(GameData.table("campaign")["week_turns"])   # late: rebellions at their most likely
	var events: Array[Dictionary] = []
	for i in 20:
		Scenarios.tick(c, events)
	if _owned(c, e) >= start:
		return "far provinces should break away (%d -> %d)" % [start, _owned(c, e)]
	return ""


func test_economy_modifiers() -> String:
	var base := _game()
	var poor := _game({"modifiers": ["poor_lands"]})
	var learned := _game({"modifiers": ["learned"]})
	var cap: int = base.player()["capital"]
	if float(poor.province_yield(cap)["gold"]) >= float(base.province_yield(cap)["gold"]):
		return "poor lands should yield less"
	if float(learned.province_yield(cap).get("science", 0.0)) <= float(base.province_yield(cap).get("science", 0.0)):
		return "learned kingdoms: more science"
	var cheap := _game({"modifiers": ["cheap_armies"]})
	if float(cheap.recruit_cost("knight", 10, cap)["gold"]) >= float(base.recruit_cost("knight", 10, cap)["gold"]):
		return "cheap armies should cost less"
	var rush := _game({"modifiers": ["gold_rush"]})
	var count := func(c: Campaign) -> int: return Array(c.traits).filter(func(t: String) -> bool: return t != "").size()
	if count.call(rush) <= count.call(base):
		return "gold rush: more traits"
	return ""


func test_long_winter_halves_food() -> String:
	var c := _game({"modifiers": ["long_winter"]})
	var cap: int = c.player()["capital"]
	var food := float(c.province_yield(cap)["food"])
	c.turn = 1 + 2 * int(GameData.table("campaign")["week_turns"])   # week 3
	if not is_equal_approx(float(c.province_yield(cap)["food"]), food * 0.5):
		return "winter week: food should be halved"
	return ""


func test_veterans_and_dragons() -> String:
	var base := _game()
	var vet := _game({"modifiers": ["veterans", "age_of_dragons"]})
	if AutoBattle.count(vet.army_of(1, int(vet.factions[1]["capital"]))["units"]) \
			<= AutoBattle.count(base.army_of(1, int(base.factions[1]["capital"]))["units"]):
		return "veterans: a bigger start army"
	for h in vet.heroes.heroes:
		if int(h["level"]) + int(h["pending"]) < 3:
			return "veterans: heroes at level 3 (or the player's levels waiting)"
	var sum := func(c: Campaign) -> int:
		var t := 0
		for p in c.map.province_count:
			if c.owner[p] == -1:
				t += c.garrison[p]
		return t
	if sum.call(vet) <= sum.call(base):
		return "age of dragons: stronger free lands"
	return ""


func test_diplomacy_modifiers() -> String:
	var none := _game({"modifiers": ["no_diplomacy"]})
	if not none.diplomacy.at_war(1, 2) or not none.diplomacy.locked(0, 1):
		return "no diplomacy: everybody at war, for good"
	if none.diplomacy.answer(1, 0, "peace")["accepted"]:
		return "no diplomacy: no peace"
	var eternal := _game({"modifiers": ["eternal_wars"]})
	eternal.diplomacy.declare_war(0, 1)
	if eternal.diplomacy.answer(1, 0, "peace")["accepted"]:
		return "eternal wars: the AI never makes peace"
	var allied := _game({"modifiers": ["alliance_ai"]})
	if int(allied.diplomacy.opinion(1, 2)["value"]) <= int(_game().diplomacy.opinion(1, 2)["value"]):
		return "allied AI: AIs like each other more"
	return ""


func test_eternal_night_sees_less() -> String:
	var base := _game()
	var night := _game({"modifiers": ["eternal_night"]})
	var cap: int = base.player()["capital"]
	for c: Campaign in [base, night]:   # a second province, without an army, away from the capital
		for p in c.map.province_count:
			if c.owner[p] == -1 and c._steps_from(cap)[p] == 3:
				c.owner[p] = 0
				break
	var seen := func(v: PackedByteArray) -> int: return Array(v).filter(func(x: int) -> bool: return x == 1).size()
	if seen.call(night.visible_to(0)) >= seen.call(base.visible_to(0)):
		return "eternal night: less is seen"
	return ""


func test_scenario_state_is_saved() -> String:
	var c := _game({"scenario": "king_of_hill"})
	var back := Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	if int(back.scenario_state.get("hill", -1)) != int(c.scenario_state["hill"]):
		return "the Holy City should survive a save"
	var g := _game({"scenario": "good_vs_evil"})
	var g2 := Campaign.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())))
	if not g2.diplomacy.locked(0, 1):
		return "locked relations should survive a save"
	return ""
