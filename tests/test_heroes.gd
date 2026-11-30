extends RefCounted
## Heroes (scripts/core/world/heroes.gd, data/heroes.json, hero_perks.json, spells.json).


func _game(seed_value: int = 5, race: String = "light") -> Campaign:
	return Campaign.new_game({"seed": seed_value, "provinces": 50, "map_type": "continents", "continents": 2,
			"ai_count": 2, "ai_aggression": 1, "difficulty": 1, "race": race, "modifiers": []})


func _hero(c: Campaign, f: int = 0) -> Dictionary:
	return c.heroes.of_faction(f)[0]


func _free_neighbour(c: Campaign, p: int) -> int:
	for q in c.map.neighbors[p]:
		if c.owner[q] == -1 and not c.map.is_sea_route(p, q):
			return q
	return -1


func test_data_is_well_formed() -> String:
	var spells: Dictionary = GameData.table("spells")["spells"]
	var schools := {}
	for s: String in spells:
		var sd: Dictionary = spells[s]
		if int(sd["circle"]) < 1 or int(sd["circle"]) > 3 or float(sd["mana"]) <= 0.0 or not sd.has("learn"):
			return "spell %s is malformed" % s
		schools[sd["school"]] = int(schools.get(sd["school"], 0)) + 1
	if int(schools.get("common", 0)) != 6:
		return "there should be 6 common spells"
	for race: String in GameData.table("races"):
		if not GameData.table("races")[race].get("enabled", true):
			continue
		if int(schools.get(race, 0)) != 4:
			return "%s should have a school of 4 spells, has %d" % [race, int(schools.get(race, 0))]
		if not GameData.table("heroes")["races"].has(race):
			return "%s has no hero" % race
		var own := 0
		for k: String in GameData.table("hero_perks")["perks"]:
			if String(Heroes.perk_data(k).get("race", "")) == race:
				own += 1
		if own != 2:
			return "%s should have 2 hero perks of its own" % race
	for k: String in GameData.table("hero_perks")["perks"]:
		var pd := Heroes.perk_data(k)
		if not ["war", "magic", "command", "rule"].has(String(pd["group"])):
			return "perk %s has a bad group" % k
		for field: String in pd["effects"]:
			if (pd["effects"][field] as Array).size() != 3:
				return "perk %s.%s needs 3 ranks" % [k, field]
	return ""


func test_every_kingdom_starts_with_a_hero_leading_its_army() -> String:
	var c := _game()
	for fac in c.factions:
		var hs := c.heroes.of_faction(fac["id"])
		if hs.size() != 1:
			return "faction %d should start with one hero" % fac["id"]
		var a := c.army_by_id(hs[0]["army"])
		if a.is_empty() or int(a["province"]) != int(fac["capital"]):
			return "the starting hero should lead the army in the capital"
		if not (hs[0]["spells"] as Array).has("heal"):
			return "a hero should know the starting spells"
		if float(hs[0]["mana"]) != c.heroes.mana_max(hs[0]):
			return "a new hero starts with full mana"
	var h := _hero(c)
	if not (h["spells"] as Array).has("bless"):
		return "a hero should know its school's first circle (bless for the light), has %s" % [h["spells"]]
	return ""


func test_hiring_needs_a_tavern_and_room() -> String:
	var c := _game()
	var cap := int(c.factions[0]["capital"])
	c.factions[0]["res"]["gold"] = 5000.0
	if c.heroes.can_hire(0, cap):
		return "no tavern yet"
	c.buildings[cap].append("tavern")
	if not c.heroes.can_hire(0, cap):
		return "a tavern should allow a second hero"
	var gold := float(c.factions[0]["res"]["gold"])
	var cost := float(c.heroes.hire_cost(0)["gold"])
	var h := c.heroes.hire(0, cap, 0)
	if h.is_empty() or c.heroes.of_faction(0).size() != 2:
		return "hiring failed"
	if absf(float(c.factions[0]["res"]["gold"]) - (gold - cost)) > 0.01:
		return "hiring should cost its price"
	if h["army"] != -1 or int(h["province"]) != cap:
		return "the only army has a hero: the new one should stand in the province"
	if c.heroes.can_hire(0, cap):
		return "the limit is reached"
	if float(c.heroes.hire_cost(0)["gold"]) <= cost:
		return "each next hero costs more"
	c.level[cap] = 3
	return "" if c.heroes.can_hire(0, cap) else "a level-3 capital should allow one more"


func test_assign_split_and_merge() -> String:
	var c := _game()
	var h := _hero(c)
	var a: int = h["army"]
	var b := c.split_army(a, {"knight": 5})
	if b < 0 or c.heroes.of_army(a) != h or not c.heroes.of_army(b).is_empty():
		return "a split leaves the hero with the old army"
	if not c.heroes.unassign(h["id"]) or h["army"] != -1:
		return "unassign failed"
	if not c.heroes.assign(h["id"], b):
		return "the hero should take the other army in the same province"
	if not c.merge_armies(a, b) or c.heroes.of_army(a) != h:
		return "merging should bring the hero along to the joined army"
	return ""


func test_xp_levels_and_perk_choice() -> String:
	var c := _game()
	var h := _hero(c)
	c.heroes.gain_xp(h, 30.0)   # levels 2 and 3 (10, 25)
	if int(h["pending"]) != 2 or (h["offer"] as Array).size() != 3:
		return "30 xp should give 2 levels to choose, offer 3 perks (pending %d, offer %s)" % [h["pending"], h["offer"]]
	var first: String = h["offer"][0]
	if c.heroes.choose_perk(h["id"], "no_such_perk"):
		return "only an offered perk can be taken"
	if not c.heroes.choose_perk(h["id"], first) or int(h["level"]) != 2 or c.heroes.rank(h, first) != 1:
		return "choosing a perk should level the hero up"
	if (h["offer"] as Array).size() != 3:
		return "the second level should offer again"
	var second: String = h["offer"][0]
	c.heroes.choose_perk(h["id"], second)
	if int(h["level"]) != 3 or int(h["pending"]) != 0 or not (h["offer"] as Array).is_empty():
		return "both levels should be taken"
	for k: String in h["perks"]:
		var race := String(Heroes.perk_data(k).get("race", ""))
		if race != "" and race != "light":
			return "a light hero should never be offered another race's perk (%s)" % k
	return ""


func test_perk_ranks_add_up() -> String:
	var c := _game()
	var h := _hero(c)
	h["perks"] = {"attack": 2}
	if absf(c.heroes.value(h, "damage") - float(Heroes.perk_data("attack")["effects"]["damage"][1])) > 0.001:
		return "attack II should give its rank-II value"
	h["perks"] = {"attack": 3}
	var pool := c.heroes._perk_pool(h)
	if pool.has("attack"):
		return "a perk at rank III should not be offered again"
	return ""


func test_hero_wins_battles_better_and_gains_xp() -> String:
	var c := _game()
	var h := _hero(c)
	var cap := int(c.factions[0]["capital"])
	var target := _free_neighbour(c, cap)
	if target < 0:
		return "no free neighbour in this map"
	c.garrison[target] = 4
	var r := c.attack(h["army"], target)
	if not r["won"]:
		return "the starting army should beat a small garrison"
	if float(h["xp"]) <= 0.0:
		return "the winner's hero should gain experience"
	if c.heroes.province_of(h) != target:
		return "the hero marches with its army"
	var plain := c.heroes.auto_factor({})
	h["level"] = 10
	h["perks"] = {"attack": 3, "defense": 3, "charge": 2, "morale": 1}
	h["mana"] = 75.0
	if c.heroes.auto_factor(h) < plain + 0.25 or c.heroes.auto_factor(h) > plain + 0.45:
		return "a level-10 war hero with mana should be worth about +30%% in auto-resolve, is %.2f" % c.heroes.auto_factor(h)
	return ""


func test_beaten_hero_flees_home_wounded() -> String:
	var c := _game()
	var h := _hero(c)
	var cap := int(c.factions[0]["capital"])
	var target := _free_neighbour(c, cap)
	c.garrison[target] = 400
	var a: int = h["army"]
	var r := c.attack(a, target)
	if r["won"]:
		return "the garrison should win"
	if h["army"] != -1 or int(h["province"]) != cap or int(h["wounded"]) != int(Heroes.rules()["wounded_turns"]):
		return "the beaten hero should be wounded in the capital (army %d, province %d, wounded %d)" % [h["army"], h["province"], h["wounded"]]
	if float(h["xp"]) <= 0.0:
		return "the loser still learns something"
	var other := c.army_by_id(a)
	if not other.is_empty() and c.heroes.can_assign(h["id"], other["id"]):
		return "a wounded hero cannot lead"
	for i in int(Heroes.rules()["wounded_turns"]):
		c.end_turn()
	if int(h["wounded"]) != 0:
		return "wounds should heal in %d turns" % int(Heroes.rules()["wounded_turns"])
	return ""


func test_mana_regenerates_each_turn() -> String:
	var c := _game()
	var h := _hero(c)
	c.heroes.spend_mana(h["id"], 25.0)
	var before := float(h["mana"])
	c.end_turn()
	if float(h["mana"]) <= before or float(h["mana"]) > c.heroes.mana_max(h):
		return "mana should come back each turn, up to the maximum"
	h["perks"] = {"mana": 2}
	if absf(c.heroes.mana_max(h) - float(Heroes.rules()["mana_base"]) * 1.5) > 0.01:
		return "mana II should give +50% mana"
	return ""


func test_learning_needs_a_mage_tower_of_the_circle() -> String:
	var c := _game()
	var h := _hero(c)
	var cap := int(c.factions[0]["capital"])
	c.factions[0]["res"]["mana"] = 500.0
	if not c.heroes.learnable(h).is_empty():
		return "no tower: nothing to learn"
	c.buildings[cap].append("mage_tower")
	var l := c.heroes.learnable(h)
	if not l.has("haste") or l.has("fireball"):
		return "a tower teaches circle 1 only, got %s" % [l]
	if not c.heroes.learn(h["id"], "haste") or not (h["spells"] as Array).has("haste"):
		return "learning failed"
	c.upgraded[cap].append("mage_tower")
	if not c.heroes.learnable(h).has("fireball") or c.heroes.learnable(h).has("lightning"):
		return "an upgraded tower teaches circle 2"
	c.level[cap] = 3
	if not c.heroes.learnable(h).has("resurrection"):
		return "an upgraded tower at level 3 teaches circle 3 (the light's resurrection)"
	if c.heroes.learnable(h).has("raise_dead"):
		return "a light hero cannot learn the undead school"
	return ""


func test_map_perks() -> String:
	var c := _game()
	var h := _hero(c)
	var cap := int(c.factions[0]["capital"])
	var a := c.army_by_id(h["army"])
	var gold := float(c.province_yield(cap)["gold"])
	var up := float(c.upkeep(0).get("gold", 0.0))
	var cost := float(c.recruit_cost("knight", 10, cap)["gold"])
	var build := float(c.building_cost(0, "market", cap)["gold"])
	h["perks"] = {"stewardship": 1, "logistics": 2, "recruiter": 3, "builder": 1, "pathfinder": 1}
	if absf(float(c.province_yield(cap)["gold"]) - gold * 1.1) > 0.01:
		return "stewardship I: +10% gold where the hero stands"
	if up > 0.0 and absf(float(c.upkeep(0).get("gold", 0.0)) - up * 0.8) > 0.01:
		return "logistics II: −20% upkeep of the hero's army"
	if absf(float(c.recruit_cost("knight", 10, cap)["gold"]) - cost * 0.7) > 0.01:
		return "recruiter III: −30% recruit cost"
	if float(c.building_cost(0, "market", cap)["gold"]) >= build:
		return "builder: cheaper buildings where the hero stands"
	if c.heroes.move_points(a) != Campaign.MOVE_POINTS + Campaign.MP_UNIT:
		return "pathfinder I: +1 move"
	c.end_turn()
	if int(c.army_by_id(h["army"])["mp"]) != Campaign.MOVE_POINTS + Campaign.MP_UNIT:
		return "the pathfinder's army starts the turn with more points"
	return ""


func test_envoy_raises_opinion() -> String:
	var c := _game()
	var before := int(c.diplomacy.opinion(1, 0)["value"])
	_hero(c)["perks"] = {"envoy": 2}
	return "" if int(c.diplomacy.opinion(1, 0)["value"]) == before + 10 else "envoy II: +10 opinion"


func test_embarked_hero_sails_and_lands() -> String:
	var c := _game()
	var h := _hero(c)
	var a := c.army_by_id(h["army"])
	var fl := c._add_fleet(0, 0, {}, {})
	c.heroes.on_embark(a, fl["id"])
	c.armies.erase(a)
	if h["fleet"] != fl["id"] or h["army"] != -1:
		return "the hero should go aboard with its army"
	c.heroes.sync()
	if h["fleet"] != fl["id"]:
		return "a hero aboard an existing fleet is fine"
	var b := c._add_army(0, int(c.factions[0]["capital"]), {"knight": 3})
	c.heroes.on_land(fl["id"], b)
	if h["army"] != b["id"] or h["fleet"] != -1:
		return "the hero should come ashore with the soldiers"
	c.heroes.on_embark(b, fl["id"])
	c.armies.erase(b)
	c.fleets.erase(fl)
	c.heroes.sync()
	return "" if int(h["wounded"]) > 0 and h["fleet"] == -1 else "a hero whose fleet sank flees home"


func test_save_keeps_heroes() -> String:
	var c := _game()
	var h := _hero(c)
	c.heroes.gain_xp(h, 12.0)
	h["perks"] = {"attack": 2}
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	var c2 := Campaign.from_dict(d)
	var h2 := c2.heroes.by_id(h["id"])
	if h2.is_empty() or int(h2["army"]) != int(h["army"]) or c2.heroes.rank(h2, "attack") != 2:
		return "a loaded hero should keep its army and perks"
	if (h2["offer"] as Array) != (h["offer"] as Array) or absf(float(h2["xp"]) - float(h["xp"])) > 0.01:
		return "a loaded hero should keep its experience and the waiting offer"
	if (c2.heroes.candidates.get(0, []) as Array).size() != (c.heroes.candidates[0] as Array).size():
		return "the tavern candidates should be saved"
	var old := c.to_dict()
	old.erase("heroes")
	var c3 := Campaign.from_dict(JSON.parse_string(JSON.stringify(old)))
	return "" if c3.heroes.of_faction(0).size() == 1 else "an old save should get the free starting heroes"


func test_ai_uses_heroes() -> String:
	var c := _game(7)
	for i in 40:
		c.end_turn()
		if c.winner != -1:
			break
	for fac in c.factions:
		if fac["player"] or not fac["alive"]:
			continue
		for h in c.heroes.of_faction(fac["id"]):
			if not (h["offer"] as Array).is_empty():
				return "the AI should pick its heroes' perks"
	var any_level := false
	for h in c.heroes.heroes:
		if h["faction"] != 0 and int(h["level"]) > 1:
			any_level = true
	return "" if any_level else "after 40 turns some AI hero should have levelled up"


func test_hero_of_a_fallen_kingdom_is_lost() -> String:
	var c := _game()
	var h := c.heroes.of_faction(1)[0]
	c.heroes.unassign(h["id"])
	for p in c.map.province_count:
		if c.owner[p] == 1:
			c.owner[p] = -1
	c.heroes.sync()
	return "" if c.heroes.of_faction(1).is_empty() else "a hero with no land to flee to is lost"
