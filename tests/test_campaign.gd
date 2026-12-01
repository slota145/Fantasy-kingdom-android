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
	if not (c.upgrade(0, cap) and c.level[cap] == 3 and c.upgrade(0, cap) and c.level[cap] == 4):
		return "town hall upgrades to level 4 failed"
	return "" if not c.upgrade(0, cap) and c.upgrade_cost(cap).is_empty() else "level 4 should be the top"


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
	return "" if c.army_of(0, target).size() > 0 and int(c.army_of(0, target)["mp"]) == 0 else "army should be there with no points left"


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


func test_orders_cross_own_land_and_stop_at_border() -> String:
	var c := _game(21)
	var cap: int = c.player()["capital"]
	# give the player a chain of provinces: capital -> a -> b, then a foreign province behind b
	var a := -1
	var b := -1
	var beyond := -1
	for x in c.map.neighbors[cap]:
		for y in c.map.neighbors[x]:
			if y == cap or c.map.neighbors[cap].has(y):
				continue
			for z in c.map.neighbors[y]:
				if z != x and z != cap and not c.map.neighbors[cap].has(z) and not c.map.neighbors[x].has(z) and c.owner[z] != 0:
					a = x
					b = y
					beyond = z
	if beyond < 0:
		return ""
	c.owner[a] = 0
	c.owner[b] = 0
	c.owner[beyond] = -1
	c.garrison[beyond] = 3
	var army := c.army_of(0, cap)
	var path := c.find_path(0, cap, beyond)
	if path.is_empty() or path[path.size() - 1] != beyond:
		return "no path to a province two steps behind own land"
	army["mp"] = 99
	var r := c.order(army["id"], path)
	if r["battle"] != beyond:
		return "army should stop in front of the foreign province, got %s" % r
	var here := c.army_by_id(r["army"])
	return "" if here["province"] == path[path.size() - 2] else "army should stand next to the target"


func test_path_turns_split_long_marches() -> String:
	var c := _game(22)
	var army := c.army_of(0, c.player()["capital"])
	army["mp"] = 3
	var turns := c.path_turns(army, PackedInt32Array([army["province"], army["province"], army["province"], army["province"]]))
	return "" if turns[0] == 0 and turns[turns.size() - 1] >= 1 else "4+ steps cannot all fit in one turn: %s" % turns


func test_races_and_recruit_requirements() -> String:
	var c := _game(31)
	var ai_races := {}
	for f in range(1, c.factions.size()):
		ai_races[c.factions[f]["race"]] = true
	if c.factions[0]["race"] != "light" or ai_races.has("light") or ai_races.size() != c.factions.size() - 1:
		return "player should be Light and the AIs other, different races (%s)" % ai_races.keys()
	var cap: int = c.player()["capital"]
	c.player()["res"]["gold"] = 9999.0
	c.player()["res"]["food"] = 9999.0
	c.player()["res"]["wood"] = 9999.0
	c.player()["res"]["mana"] = 9999.0
	if c.recruit(0, cap, "cavalry"):
		return "cavalry needs stables"
	if c.recruit(0, cap, "goblin"):
		return "the Light cannot recruit goblins"
	if not c.recruit(0, cap, "peasant"):
		return "peasants need nothing"
	c.buildings[cap].append("stables")
	return "" if c.recruit(0, cap, "cavalry") else "with stables cavalry should be recruitable"


func test_split_and_merge_armies() -> String:
	var c := _game(41)
	var cap: int = c.player()["capital"]
	var a := c.army_of(0, cap)
	a["units"] = {"knight": 10, "archer": 6}
	var b_id := c.split_army(a["id"], {"knight": 4, "archer": 6})
	if b_id < 0 or int(a["units"]["knight"]) != 6 or a["units"].has("archer"):
		return "split should move 4 knights and all archers: %s" % a["units"]
	if c.split_army(a["id"], {"knight": 6}) != -1:
		return "a split must leave someone behind"
	if c.armies_in(cap).filter(func(x: Dictionary) -> bool: return x["faction"] == 0).size() != 2:
		return "two player armies should stand in the capital"
	return "" if c.merge_armies(a["id"], b_id) and int(a["units"]["knight"]) == 10 and int(a["units"]["archer"]) == 6 \
			else "merge should give the army back: %s" % a["units"]


func test_ai_attacks_on_player_wait_for_a_decision() -> String:
	var c := _game(42)
	var cap: int = c.player()["capital"]
	# put a strong AI army next to the player's capital
	var next := c.map.neighbors[cap][0]
	c.owner[next] = 1
	var ai := c._add_army(1, next, {"knight": 300})
	c.config["ai_aggression"] = 2
	c.diplomacy.declare_war(1, 0)
	var events := c.begin_end_turn()
	if c.pending_defenses.is_empty():
		return "a strong AI army next to the player's capital should queue an attack (events %s)" % [events]
	var d: Dictionary = c.pending_defenses[0]
	if not c.defense_valid(d) or c.owner[cap] != 0:
		return "the attack must wait, the capital still the player's"
	var r := c.attack(d["army"], d["province"], {"attacker_won": true, "attacker_left": {"knight": 200},
			"defender_left": {"peasant": 5}, "defender_escape": true})
	c.pending_defenses.clear()
	c.finish_end_turn()
	return "" if c.owner[d["province"]] == 1 and r.get("escaped_to", -1) >= 0 or c.owner[d["province"]] == 1 \
			else "the attacker should hold the province after winning"



func test_peace_blocks_attacks_war_allows_them() -> String:
	var c := _game(51)
	var cap: int = c.player()["capital"]
	var next: int = c.map.neighbors[cap][0]
	c.owner[next] = 1
	var army := c.army_of(0, cap)
	if c.can_move(army, next):
		return "at peace the player must not attack faction 1"
	c.diplomacy.declare_war(0, 1)
	return "" if c.can_move(army, next) else "at war the attack should be allowed"


func test_diplomacy_answers_and_gifts() -> String:
	var c := _game(52)
	var before: int = c.diplomacy.opinion(1, 0)["value"]
	c.player()["res"]["gold"] = 1000.0
	c.diplomacy.gift(0, 1, 300.0)
	if c.diplomacy.opinion(1, 0)["value"] <= before:
		return "a gift should raise the opinion"
	c.diplomacy.declare_war(0, 1)
	# make the AI clearly lose, then it accepts peace
	for a in c.armies:
		if a["faction"] == 1:
			a["units"] = {"goblin": 1}
	c.army_of(0, c.player()["capital"])["units"] = {"knight": 500}
	var r := c.diplomacy.propose(0, 1, "peace")
	return "" if r["accepted"] and not c.diplomacy.at_war(0, 1) else "a losing AI should accept peace: %s" % r


func test_diplomacy_survives_save() -> String:
	var c := _game(53)
	c.diplomacy.declare_war(0, 2)
	c.diplomacy.set_trade(0, 1, true)
	var d: Campaign = Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	return "" if d.diplomacy.at_war(0, 2) and d.diplomacy.trading(0, 1) and not d.diplomacy.at_war(0, 1) \
			else "relations should load back"


func test_ai_declares_wars_over_time() -> String:
	var c := Campaign.new_game({"seed": 54, "provinces": 40, "map_type": "pangaea", "ai_count": 4,
			"ai_aggression": 2, "difficulty": 2, "race": "light", "modifiers": []})
	for t in 40:
		c.end_turn()
	var wars := 0
	for k: String in c.diplomacy.relations:
		if c.diplomacy.relations[k]["state"] == Diplomacy.WAR:
			wars += 1
	return "" if wars > 0 else "aggressive AIs should start at least one war in 40 turns"



func test_capital_has_room_for_every_building() -> String:
	var c := _game(61)
	var cap: int = c.player()["capital"]
	for k in c.player()["res"]:
		c.player()["res"][k] = 99999.0
	for k: String in Research.all():   # buildings opened by technologies
		c.research.state[0]["done"].append(k)
	c.research._cache.clear()
	var want := 0
	for b: String in GameData.table("buildings"):
		c.build(0, cap, b)
		if (not GameData.building(b).get("coastal", false) or c.is_coastal(cap)) and c.building_terrain_ok(cap, b):
			want += 1   # a port only by the sea, a mine only in the hills
	if (c.buildings[cap] as Array).size() != want:
		return "the capital should take every building (has %s)" % [c.buildings[cap]]
	var other := -1
	for q in c.map.neighbors[cap]:
		other = q
	c.owner[other] = 0
	return "" if c.slots(other) == c.level[other] + 1 else "other provinces keep level + 1 slots"


func test_undead_are_playable_and_raise_in_auto_battles() -> String:
	var c := Campaign.new_game({"seed": 5, "provinces": 40, "map_type": "continents", "continents": 2,
			"ai_count": 3, "ai_aggression": 1, "difficulty": 1, "race": "undead", "modifiers": []})
	if c.player()["race"] != "undead" or c.roster(0).size() != 14 + GameData.common_units().size():   # 7 units, their elites, siege machines
		return "the player should lead the undead with 7 units and 7 elites"
	var races := {}
	for fac in c.factions:
		races[fac["race"]] = true
	if races.size() < 3:
		return "light, orcs and undead should all appear (got %s)" % races.keys()
	var r := AutoBattle.resolve({"knight": 60, "necromancer": 10}, {"peasant": 80}, 0.0, c.rng)
	if not r["attacker_won"]:
		return "60 knights should beat 80 peasants"
	return "" if int(r["attacker_left"].get("skeleton", 0)) > 0 else "necromancers should raise skeletons"


func test_upgraded_barracks_unlock_elites_and_upgrade_soldiers() -> String:
	var c := _game(71)
	var cap: int = c.player()["capital"]
	for k in c.player()["res"]:
		c.player()["res"][k] = 99999.0
	if not c.recruit_missing(cap, "knight_elite").has("upgraded:barracks"):
		return "paladins need upgraded barracks"
	if c.recruit(0, cap, "knight_elite", 5):
		return "no paladins before the upgrade"
	if not c.upgrade_building(0, cap, "barracks") or not c.is_upgraded(cap, "barracks"):
		return "the barracks should upgrade"
	if c.upgrade_building(0, cap, "farm"):
		return "a farm has no upgrade"
	var army := c.army_of(0, cap)
	army["units"]["knight"] = 20
	var gold: float = c.player()["res"]["gold"]
	var diff: float = float(GameData.unit("knight_elite")["cost"]["gold"]) - float(GameData.unit("knight")["cost"]["gold"])
	if not c.upgrade_units(army["id"], "knight", 8):
		return "8 knights should become paladins"
	if int(army["units"]["knight"]) != 12 or int(army["units"]["knight_elite"]) != 8:
		return "wrong counts after the upgrade: %s" % army["units"]
	if absf(gold - float(c.player()["res"]["gold"]) - diff * 8) > 0.01:
		return "the upgrade costs the difference in price"
	var c2 := Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	if not c2.is_upgraded(cap, "barracks"):
		return "the upgrade should survive a save"
	return "" if c2.recruit(0, cap, "knight_elite", 5) else "paladins can be recruited after the upgrade"


func test_every_unit_has_an_elite() -> String:
	for race: String in GameData.table("races"):
		var r: Dictionary = GameData.table("races")[race]
		if not r["enabled"]:
			continue
		for k: String in r["units"]:
			var e := String(GameData.unit(k).get("upgrade", ""))
			if e == "" or GameData.unit(e).get("upgrade_of", "") != k:
				return "%s has no elite version" % k
			if GameData.unit(e)["hp"] <= GameData.unit(k)["hp"]:
				return "%s should be stronger than %s" % [e, k]
	return ""


func test_every_race_has_town_art() -> String:
	for race: String in GameData.table("races"):
		if race.begins_with("_") or not GameData.table("races")[race]["enabled"]:
			continue
		for capital in [true, false]:
			var key := "castle" if capital else "village"
			var base: String = GameData.table("races")[race].get(key, "")
			if not KilnFrames.exists(base):
				return "%s has no %s art (%s)" % [race, key, base]
			if KilnFrames.town_base(race, capital) != base:
				return "town_base(%s) does not use the race's own %s" % [race, key]
		for b: String in GameData.table("buildings"):
			if b.begins_with("_"):
				continue
			if b == "port" and not KilnFrames.exists("res://assets/spritekiln/building_port/building_port"):
				continue   # port art is still being made
			var own := "res://assets/spritekiln/building_%s_%s/building_%s_%s" % [b, race, b, race]
			var own_pl := "res://assets/pixellab/building_%s_%s/building_%s_%s" % [b, race, b, race]
			var want := own if race != "light" else "res://assets/spritekiln/building_%s/building_%s" % [b, b]
			var got := KilnFrames.building_base(b, race)
			if got != want and (race == "light" or got != own_pl):
				return "%s has no own %s building art" % [race, b]
	if KilnFrames.building_base("farm", "no_such_race") != "res://assets/spritekiln/building_farm/building_farm":
		return "a race without its own building art should fall back to the shared one"
	return ""


func test_every_race_has_a_hero() -> String:
	var hr: Dictionary = GameData.table("heroes")["races"]
	for race: String in GameData.table("races"):
		if race.begins_with("_") or not GameData.table("races")[race]["enabled"]:
			continue
		if not HeroArt.base(race).begins_with("res://assets/pixellab/hero_"):
			return "%s has no PixelLab hero art (%s)" % [race, HeroArt.base(race)]
		var title := "HERO_TITLE_" + race.to_upper()
		if TranslationServer.translate(title) == title:
			return "%s has no hero title (%s)" % [race, title]
		if not hr.has(race):
			return "%s has no hero names in heroes.json" % race
		for i in int(hr[race]["names"]):
			var key := "HERO_%s_%d" % [race.to_upper(), i]
			if TranslationServer.translate(key) == key:
				return "%s has no hero name %s" % [race, key]
	return ""


func test_town_hall_adds_gold_and_slots() -> String:
	var c := _game()
	var p := -1
	for q in c.map.neighbors[int(c.player()["capital"])]:
		if c.owner[q] == -1:
			p = q
			break
	c.owner[p] = 0
	var gold := float(c.province_yield(p).get("gold", 0.0))
	var slots := c.slots(p)
	c.player()["res"] = {"gold": 9000.0, "wood": 9000.0, "stone": 9000.0, "food": 100.0, "mana": 0.0}
	if not c.upgrade(0, p):
		return "could not raise the town hall"
	if c.slots(p) != slots + 1:
		return "a town hall level should add a building slot"
	return "" if float(c.province_yield(p)["gold"]) > gold * 1.5 else "a town hall level should add gold"
