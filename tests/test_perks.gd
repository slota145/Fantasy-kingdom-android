extends RefCounted
## Race perks (data/perks.json): battle perks in BattleSim, map perks in Campaign.

const MELEE := {"hp": 100, "damage": 14, "armor": 0, "range": 6, "radius": 9, "speed": 42, "cooldown": 1.0}
const RANGED := {"hp": 60, "damage": 9, "range": 260, "radius": 8, "speed": 40, "cooldown": 1.5,
		"projectile": true, "projectile_speed": 340, "hit_event": "release"}


func _sheet() -> BattleSheet:
	var s := BattleSheet.new()
	s.attack_frames = [0, 1, 2, 3]
	s.attack_ends = [0.2, 0.4, 0.6, 0.8]
	s.attack_length = 0.8
	s.event_time = {"hit": 0.4, "release": 0.4}
	return s


## A melee kind of the given race.
func _kind(sim: BattleSim, race: String, extra: Dictionary = {}, base: Dictionary = MELEE) -> int:
	var d := base.duplicate()
	d["race"] = race
	d.merge(extra, true)
	return sim.add_unit_type(race + str(sim.kind_names.size()), d, _sheet())


func _game(race: String, seed_value: int = 11) -> Campaign:
	return Campaign.new_game({"seed": seed_value, "provinces": 40, "map_type": "continents", "continents": 2,
			"ai_count": 3, "ai_aggression": 1, "difficulty": 1, "race": race, "modifiers": []})


# ------------------------------------------------------------------ data

func test_every_race_has_a_map_and_a_battle_perk() -> String:
	for race: String in GameData.table("races"):
		if not (GameData.table("races")[race] as Dictionary).get("enabled", false):
			continue   # coming soon: no units, perks or techs yet
		for type in ["map", "battle"]:
			var p := GameData.race_perk(race, type)
			if p == "":
				return "%s has no %s perk" % [race, type]
			if GameData.perk(p)["race"] != race:
				return "perk %s belongs to %s, listed by %s" % [p, GameData.perk(p)["race"], race]
	return ""


# ------------------------------------------------------------------ battle perks

func test_holy_ground_armours_home_defenders_only() -> String:
	var sim := BattleSim.new(1, 800, 400)
	sim.home_team = 1
	var k := _kind(sim, "light")
	var away := sim.add_unit(k, 0, 100, 100)
	var home := sim.add_unit(k, 1, 300, 100)
	sim._damage(away, 10.0)
	sim._damage(home, 10.0)
	var want := 90.0 + float(GameData.perk("holy_ground")["armor"])
	if not is_equal_approx(sim.hp[away], 90.0) or not is_equal_approx(sim.hp[home], want):
		return "holy ground: away %.1f (want 90), home %.1f (want %.1f)" % [sim.hp[away], sim.hp[home], want]
	return ""


func test_stubborn_dwarves_tougher_at_home_and_not_pushed() -> String:
	var sim := BattleSim.new(1, 800, 400)
	sim.home_team = 0
	var dwarf := _kind(sim, "dwarves")
	var orc := _kind(sim, "orcs")
	var d := sim.add_unit(dwarf, 0, 300, 200)
	var d_away := sim.add_unit(dwarf, 1, 600, 200)
	var want := 100.0 * float(GameData.perk("stubborn")["hp_home"])
	if not is_equal_approx(sim.max_hp[d], want) or not is_equal_approx(sim.max_hp[d_away], 100.0):
		return "stubborn hp: home %.0f (want %.0f), away %.0f (want 100)" % [sim.max_hp[d], want, sim.max_hp[d_away]]
	sim.add_unit(orc, 1, 305, 200)   # an enemy right on top of the dwarf
	sim._rebuild_grid()
	sim._separate()
	if not is_equal_approx(sim.px[d], 300.0):
		return "an enemy pushed the stubborn dwarf to x=%.1f" % sim.px[d]
	return ""


func test_frenzy_wounded_orcs_hit_harder() -> String:
	var sim := BattleSim.new(1, 800, 400)
	var orc := _kind(sim, "orcs")
	var o := sim.add_unit(orc, 0, 100, 100)
	if sim._frenzy(o) != 1.0:
		return "a healthy orc is already in frenzy"
	sim.hp[o] = 20.0
	if not is_equal_approx(sim._frenzy(o), float(GameData.perk("frenzy")["damage"])):
		return "a wounded orc is not in frenzy"
	return ""


func test_unfeeling_undead_ignore_poison_and_charm() -> String:
	var sim := BattleSim.new(1, 800, 400)
	var bone := _kind(sim, "undead")
	var snake := _kind(sim, "wood_elves", {"poison": 5, "poison_time": 4})
	var temptress := _kind(sim, "demons", {"charm_time": 6, "damage": 0})
	var u := sim.add_unit(bone, 0, 100, 100)
	var s := sim.add_unit(temptress, 1, 120, 100)
	sim._poison(u, snake)
	if sim.poison_t[u] > 0.0:
		return "a skeleton was poisoned"
	sim._charm(s, u)
	if sim.team[u] != 0:
		return "a skeleton was charmed"
	var fire := _kind(sim, "demons", {"burn": 3, "burn_time": 3})
	sim._poison(u, fire)
	if sim.poison_t[u] <= 0.0:
		return "the undead should still burn"
	return ""


func test_keen_eye_elven_archers_shoot_further() -> String:
	var sim := BattleSim.new(1, 800, 400)
	var elf := _kind(sim, "wood_elves", {}, RANGED)
	var human := _kind(sim, "light", {}, RANGED)
	if not is_equal_approx(sim.k_range[elf], 260.0 * float(GameData.perk("keen_eye")["range"])) or sim.k_range[human] != 260.0:
		return "ranges: elf %.0f, human %.0f" % [sim.k_range[elf], sim.k_range[human]]
	BattleSim.perks_off = true
	var plain := _kind(sim, "wood_elves", {}, RANGED)
	BattleSim.perks_off = false
	if sim.k_range[plain] != 260.0:
		return "perks_off still lengthened the range"
	return ""


func test_hellfire_demons_fireproof_and_burst_when_they_fall() -> String:
	var sim := BattleSim.new(1, 800, 400)
	var imp := _kind(sim, "demons")
	var fire := _kind(sim, "demons", {"burn": 3, "burn_time": 3})
	var man := _kind(sim, "light")
	var d := sim.add_unit(imp, 0, 200, 200)
	var foe := sim.add_unit(man, 1, 220, 200)
	var far := sim.add_unit(man, 1, 600, 200)
	sim._poison(d, fire)
	if sim.poison_t[d] > 0.0:
		return "a demon caught fire"
	sim._rebuild_grid()
	sim._damage(d, 1000.0)
	if sim.poison_t[foe] <= 0.0 or sim.on_fire[foe] != 1:
		return "the fallen demon did not set the enemy next to it alight"
	if sim.poison_t[far] > 0.0:
		return "the blast reached a far enemy"
	return ""


func test_auto_resolve_counts_home_perks() -> String:
	var knights := {"knight": 50}
	if AutoBattle.power(knights, true) <= AutoBattle.power(knights, false):
		return "holy ground adds nothing to a home defence"
	if AutoBattle.power({"goblin": 50}) <= 50 * GameData.unit_power("goblin"):
		return "frenzy adds nothing in auto-resolve"
	return ""


# ------------------------------------------------------------------ map perks

func test_diplomats_are_liked_and_trade_better() -> String:
	var c := _game("light")
	var op: Dictionary = c.diplomacy.opinion(1, 0)
	if not op["reasons"].any(func(r: Array) -> bool: return r[0] == "OPINION_DIPLOMATS"):
		return "no diplomats reason in %s" % [op]
	c.diplomacy.set_trade(0, 1, true)
	if c.diplomacy.trade_income(0) <= c.diplomacy.trade_income(1):
		return "the Light does not trade better: %s vs %s" % [c.diplomacy.trade_income(0), c.diplomacy.trade_income(1)]
	return ""


func test_mines_dwarves_dig_more_and_quarry_cheaper() -> String:
	var c := _game("dwarves")
	var p := -1
	for q in c.map.province_count:
		if c.map.terrain[q] == "mountains" and c.owner[q] == -1:
			p = q
			break
	if p < 0:
		return ""
	var plain := c.province_yield(p)
	c.owner[p] = 0
	var dug := c.province_yield(p)
	if dug["stone"] <= plain["stone"] or dug["gold"] <= plain["gold"]:
		return "mines: %s vs %s" % [dug, plain]
	if c.building_cost(0, "quarry")["gold"] >= GameData.building("quarry")["cost"]["gold"]:
		return "the quarry is not cheaper for dwarves"
	return ""


func test_elven_woods_grow_and_vanish_with_the_province() -> String:
	var c := _game("wood_elves")
	var p := -1
	for q in c.map.province_count:
		if c.map.terrain[q] == "plains" and c.owner[q] == -1:
			p = q
			break
	if p < 0:
		return ""
	var before := c.province_yield(p)
	c.owner[p] = 0
	if not c.has_woods(p) or c.province_yield(p).get("wood", 0.0) <= before.get("wood", 0.0):
		return "no woods in an elven plain"
	c.owner[p] = 1   # lost to a non-elf AI
	if c.factions[1]["race"] != "wood_elves" and c.has_woods(p):
		return "the woods stayed after the province was lost"
	return ""


func test_plunder_orcs_take_gold_for_kills() -> String:
	var c := _game("orcs")
	var gold := float(c.player()["res"]["gold"])
	var got := c._plunder(0, {"knight": 20}, 1, true)
	if got <= 0 or float(c.player()["res"]["gold"]) <= gold:
		return "no plunder"
	var lc := _game("light")
	if lc._plunder(0, {"goblin": 20}, 1, true) != 0:
		return "a non-orc plundered"
	return ""


func test_soul_harvest_costs_more_for_better_units_and_raises_them() -> String:
	var c := _game("undead")
	if c.harvest_cost("angel") <= c.harvest_cost("knight") * 3 or c.harvest_cost("knight") <= c.harvest_cost("peasant"):
		return "soul prices: peasant %d, knight %d, angel %d" % [c.harvest_cost("peasant"), c.harvest_cost("knight"), c.harvest_cost("angel")]
	var army := c.army_of(0, c.player()["capital"])
	if not c._offer_harvest(0, {"knight": 40, "peasant": 40}, army["id"]):
		return "no harvest offered to the undead player"
	c.player()["res"]["mana"] = 1000.0
	if c.pending_harvest["pool"].has("knight") or c.pending_harvest["pool"].has("peasant"):
		return "fallen enemies should rise as undead: %s" % c.pending_harvest["pool"]
	var n: int = c.pending_harvest["pool"]["zombie"]
	var had := int(army["units"].get("zombie", 0))
	if not c.harvest("zombie", n) or int(army["units"].get("zombie", 0)) != had + n:
		return "harvest did not raise %d zombies: %s" % [n, army["units"]]
	if c.harvest("zombie", 1):
		return "raised more than the pool"
	var ai := c.factions[1]
	ai["race"] = "undead"
	ai["res"]["mana"] = 200.0
	var ai_army := c.army_of(1, ai["capital"])
	var bones := int(ai_army["units"].get("skeleton", 0))
	c._offer_harvest(1, {"peasant": 40}, ai_army["id"])
	if int(ai_army["units"].get("skeleton", 0)) <= bones or not c.pending_harvest.is_empty():
		return "the undead AI did not buy its harvest"
	return ""


func test_soul_harvest_raises_by_role() -> String:
	var want := {"peasant": "skeleton", "knight": "zombie", "archer": "skeleton_archer", "cavalry": "death_knight",
		"priest": "necromancer", "troll": "lich", "angel": "bone_dragon", "knight_elite": "zombie_elite",
		"lich": "lich", "catapult": "", "gate": ""}
	for k: String in want:
		if Campaign.raised_as(k) != want[k]:
			return "%s rises as '%s', expected '%s'" % [k, Campaign.raised_as(k), want[k]]
	for k: String in GameData.table("units"):
		if k.begins_with("_"):
			continue
		var u := GameData.unit(k)
		if k.ends_with("_ship") or u.get("structure", false) or str(u.get("race", "")) in ["undead", "any", "none"]:
			continue
		var into := Campaign.raised_as(k)
		if into == "" or str(GameData.unit(into).get("race", "")) != "undead":
			return "%s has no undead form (raise_as)" % k
	return ""


func test_blood_sacrifice_demons_trade_soldiers_for_mana() -> String:
	var c := _game("demons")
	var army := c.army_of(0, c.player()["capital"])
	var kind: String = army["units"].keys()[0]
	var n: int = army["units"][kind]
	var mana := float(c.player()["res"]["mana"])
	if not c.sacrifice(army["id"], kind, 5, "mana"):
		return "sacrifice refused"
	if int(army["units"][kind]) != n - 5 or float(c.player()["res"]["mana"]) <= mana:
		return "sacrifice gave nothing or took no soldiers"
	var lc := _game("light")
	var la := lc.army_of(0, lc.player()["capital"])
	if lc.sacrifice(la["id"], la["units"].keys()[0], 1, "gold"):
		return "a non-demon could sacrifice"
	return ""


func test_storm_chain_lightning_jumps_to_more_enemies() -> String:
	var sim := BattleSim.new(1, 800, 400)
	var mage := _kind(sim, "stormwings", {"chain": true, "range": 150})
	var man := _kind(sim, "light")
	var m := sim.add_unit(mage, 0, 100, 200)
	var a := sim.add_unit(man, 1, 240, 200)
	var b := sim.add_unit(man, 1, 270, 200)
	var c := sim.add_unit(man, 1, 300, 200)
	var far := sim.add_unit(man, 1, 700, 200)
	sim._rebuild_grid()
	sim._damage(a, 20.0)
	sim._chain(m, a, 20.0)
	var jumps := int(GameData.perk("storm_chain")["jumps"])
	var hit := 0
	for u in [b, c]:
		if sim.hp[u] < sim.max_hp[u]:
			hit += 1
	if hit != mini(jumps, 2):
		return "the lightning jumped to %d enemies, want %d" % [hit, mini(jumps, 2)]
	if sim.hp[far] < sim.max_hp[far]:
		return "the lightning jumped too far"
	if sim.hp[b] <= sim.hp[a]:
		return "the jump should be weaker than the first strike"
	BattleSim.perks_off = true
	var sim2 := BattleSim.new(1, 800, 400)
	var mage2 := _kind(sim2, "stormwings", {"chain": true, "range": 150})
	BattleSim.perks_off = false
	var man2 := _kind(sim2, "light")
	var m2 := sim2.add_unit(mage2, 0, 100, 200)
	var a2 := sim2.add_unit(man2, 1, 240, 200)
	var b2 := sim2.add_unit(man2, 1, 270, 200)
	sim2._rebuild_grid()
	sim2._chain(m2, a2, 20.0)
	if sim2.hp[b2] < sim2.max_hp[b2]:
		return "without the perk the lightning still jumped"
	return ""


func test_wind_gust_blows_enemies_away_but_not_dwarves() -> String:
	var sim := BattleSim.new(1, 800, 400)
	var shaman := _kind(sim, "stormwings", {"heal": 10, "gust": 50, "gust_push": 30, "gust_stun": 0.5})
	var man := _kind(sim, "light")
	var dwarf := _kind(sim, "dwarves")
	var s := sim.add_unit(shaman, 0, 300, 200)
	var e := sim.add_unit(man, 1, 330, 200)
	var d := sim.add_unit(dwarf, 1, 270, 200)
	sim._rebuild_grid()
	sim._gust(s)
	if sim.px[e] < 355.0 or sim.stun_t[e] <= 0.0:
		return "the gust did not blow the enemy away (x=%.0f)" % sim.px[e]
	if not is_equal_approx(sim.px[d], 270.0) or sim.stun_t[d] <= 0.0:
		return "a stubborn dwarf should stagger but not move"
	return ""


func test_sky_flight_every_step_costs_the_same() -> String:
	var c := _game("stormwings")
	var f := 0
	var hills := -1
	for p in c.map.terrain.size():
		if int(GameData.terrain(c.map.terrain[p]).get("move", 1)) > 1 and c.map.neighbors[p].size() > 0:
			hills = p
			break
	if hills < 0:
		return "no rough province on the map"
	var from: int = c.map.neighbors[hills][0]
	if c.step_cost(from, hills, f) != Campaign.MP_UNIT:
		return "a flying army pays %d to enter rough land" % c.step_cost(from, hills, f)
	if c.step_cost(from, hills, -1) <= Campaign.MP_UNIT:
		return "the test province is not rough for others"
	var a: Dictionary = {}
	for army in c.armies:
		if int(army["faction"]) == f:
			a = army
			break
	if c.heroes.move_points(a) < Campaign.MOVE_POINTS + Campaign.MP_UNIT:
		return "the Stormwings do not fly further"
	return ""


func test_stormwings_kingdoms_play_many_turns() -> String:
	var c := _game("stormwings", 21)
	for f in range(1, c.factions.size()):
		c.factions[f]["race"] = "stormwings"   # AI Stormwings too (no ships, flying armies)
	for i in 30:
		c.end_turn()
	if c.turn < 30:
		return "turns did not advance"
	for a in c.armies:
		if int(a["mp"]) < 0:
			return "an army has negative movement points"
	return ""


func test_seabed_march_walks_along_the_sea() -> String:
	var c := _game("tidefolk")
	var f := 0
	for p in c.map.province_count:
		for z in c.map.province_seas[p]:
			for q in c.map.sea_coasts[z]:
				if q == p or c.map.are_neighbors(p, q):
					continue
				if not c.march_neighbors(f, p).has(q):
					return "the Tidefolk cannot march from %d to %d along sea zone %d" % [p, q, z]
				if c.step_cost(p, q, f) != Campaign.MP_UNIT * int(GameData.perk("seabed_march")["sea_step"]):
					return "a sea-floor march costs %d" % c.step_cost(p, q, f)
				if c.march_neighbors(-1, p).has(q):
					return "others can march along the sea floor too"
				for r in c.map.province_count:   # a strait: a plain step for the Tidefolk
					for s in c.map.neighbors[r]:
						if c.map.is_sea_route(r, s) and c.step_cost(r, s, f) != Campaign.MP_UNIT:
							return "a strait costs the Tidefolk %d" % c.step_cost(r, s, f)
				return ""
	return "no two coasts of one sea zone on the map"


func test_tidefolk_dive_into_the_sea_and_land() -> String:
	var c := _game("tidefolk")
	var a: Dictionary = {}
	var zone := -1
	for army in c.armies:
		if int(army["faction"]) == 0:
			for p in c.map.province_count:   # put the army on a coast
				if not c.map.province_seas[p].is_empty():
					c.owner[p] = 0
					army["province"] = p
					zone = c.map.province_seas[p][0]
					break
			a = army
			break
	if zone < 0:
		return "no own coast"
	var other := c.armies.filter(func(x: Dictionary) -> bool: return int(x["faction"]) != 0)
	if not other.is_empty() and c.can_dive(other[0], zone) and not c.has_perk(int(other[0]["faction"]), "seabed_march"):
		return "others can walk into the sea"
	var n := AutoBattle.count(a["units"])
	var r := c.dive(a["id"], zone)
	if r.is_empty() or c.armies.has(a):
		return "the army did not walk into the sea"
	var fl := c.fleet_by_id(r["fleet"])
	if not Campaign.is_deep(fl) or AutoBattle.count(fl["cargo"]) != n or not (fl["ships"] as Dictionary).is_empty():
		return "the deep army is wrong: %s" % fl
	# enemy ships in the zone cannot attack it, but it sinks them
	var foe := 1
	c.diplomacy.declare_war(0, foe)
	var ship := ""
	for k: String in GameData.table("units"):
		if c.is_ship(k):
			ship = k
			break
	var enemy := c._add_fleet(foe, zone, {ship: 1})
	if c.diplomacy.at_war(0, foe):
		if not c.hostile_fleets(foe, zone).filter(func(e: Dictionary) -> bool: return e["faction"] == 0).is_empty():
			return "ships can attack the army on the sea floor"
		var b := c.naval_battle(fl["id"], zone)
		if b.is_empty() or not b["won"] or c.fleets.has(enemy):
			return "the deep army did not sink a lone ship: %s" % b
	fl["mp"] = 1
	var sites := c.landing_sites(fl)
	var home := -1
	for p in sites:
		if c.is_friendly(0, p):
			home = p
			break
	if home < 0:
		return "no own coast to land on"
	var land := c.disembark(fl["id"], home)
	if land.get("type", "") != "landed" or c.fleets.has(fl):
		return "landing on its own coast should end the deep army: %s" % land
	return ""


func test_tide_strength_swim_and_wet_bonus() -> String:
	var sim := BattleSim.new(1, 800, 400)
	var t := BattleTerrain.new(800, 400)
	for cy in t.gh:   # a band of water at x 384..432
		for cx in range(24, 27):
			t.cells[cy * t.gw + cx] = BattleTerrain.WATER
	sim.terrain = t
	var fish := _kind(sim, "tidefolk")
	var man := _kind(sim, "light")
	var a := sim.add_unit(fish, 0, 400, 200)   # in the water
	var b := sim.add_unit(fish, 0, 100, 200)   # far from it
	var m := sim.add_unit(man, 1, 400, 100)
	if not sim._passable(a, 400, 200) or sim._passable(m, 400, 100):
		return "only the Tidefolk may swim"
	if not is_equal_approx(sim._ground_speed(a), float(GameData.perk("tide_strength")["swim_speed"])):
		return "the Tidefolk should swim at swim_speed"
	var wet := sim._out(a, -1)
	var dry := sim._out(b, -1)
	if not is_equal_approx(wet / dry, float(GameData.perk("tide_strength")["damage"])):
		return "in the water they hit x%.2f, want x%s" % [wet / dry, GameData.perk("tide_strength")["damage"]]
	if not t.wet_at(400 + 40, 200) or t.wet_at(100, 200):
		return "'by the water' reaches the wrong distance"
	return ""


func test_hydra_heads_bite_several_enemies() -> String:
	var sim := BattleSim.new(1, 800, 400)
	var hydra := _kind(sim, "tidefolk", {"heads": 3, "range": 14, "radius": 20, "hp": 2000, "speed": 0})
	var man := _kind(sim, "light", {"damage": 0, "speed": 0})
	sim.add_unit(hydra, 0, 400, 200)
	var foes: Array[int] = []
	for v: Vector2 in [Vector2(428, 200), Vector2(400, 228), Vector2(400, 172), Vector2(372, 200)]:
		foes.append(sim.add_unit(man, 1, v.x, v.y))
	for i in 200:
		sim.step()
	var bitten := 0
	for u in foes:
		if sim.hp[u] < sim.max_hp[u]:
			bitten += 1
	if bitten < 3:
		return "the hydra bit only %d enemies" % bitten
	return ""


func test_tidefolk_kingdoms_play_many_turns() -> String:
	var c := _game("tidefolk", 21)
	for f in range(1, c.factions.size()):
		c.factions[f]["race"] = "tidefolk"   # AI Tidefolk too (armies on the sea floor)
	for i in 30:
		c.end_turn()
	if c.turn < 30:
		return "turns did not advance"
	for a in c.armies:
		if int(a["mp"]) < 0:
			return "an army has negative movement points"
	return ""


func test_prism_reflect_turns_missiles_back() -> String:
	var sim := BattleSim.new(1, 800, 400)
	var crystal := _kind(sim, "prismborn", {"hp": 1000, "damage": 0, "speed": 0})
	var plain := _kind(sim, "light", {"hp": 1000, "damage": 0, "speed": 0})
	var archer := _kind(sim, "light", {"hp": 1000, "speed": 0}, RANGED)
	var c := sim.add_unit(crystal, 0, 400, 200)
	var p := sim.add_unit(plain, 0, 400, 300)
	var a := sim.add_unit(archer, 1, 600, 250)
	sim._ranged_src = a
	sim._damage(c, 50.0)
	sim._damage(p, 50.0)
	sim._ranged_src = -2
	var share := float(GameData.perk("prism_reflect")["reflect"])
	if not is_equal_approx(1000.0 - sim.hp[c], 50.0 * (1.0 - share)) or not is_equal_approx(1000.0 - sim.hp[p], 50.0):
		return "a missile took %.1f / %.1f, want %.1f / 50" % [1000.0 - sim.hp[c], 1000.0 - sim.hp[p], 50.0 * (1.0 - share)]
	if not is_equal_approx(1000.0 - sim.hp[a], 50.0 * share):
		return "the shooter took %.1f back, want %.1f" % [1000.0 - sim.hp[a], 50.0 * share]
	sim._damage(c, 50.0)   # a plain blow: no reflection
	if not is_equal_approx(1000.0 - sim.hp[c], 50.0 * (1.0 - share) + 50.0):
		return "a melee blow was reflected"
	return ""


func test_prism_beam_splits() -> String:
	var sim := BattleSim.new(1, 800, 400)
	var mage := _kind(sim, "prismborn", {"prism_beams": 3, "range": 150, "damage": 20, "hit_event": "hit", "hp": 2000, "speed": 0})
	var man := _kind(sim, "light", {"damage": 0, "speed": 0})
	sim.add_unit(mage, 0, 300, 200)
	var foes: Array[int] = []
	for v: Vector2 in [Vector2(400, 200), Vector2(410, 240), Vector2(410, 160), Vector2(420, 280)]:
		foes.append(sim.add_unit(man, 1, v.x, v.y))
	for i in 120:
		sim.step()
	var hit := 0
	for u in foes:
		if sim.hp[u] < sim.max_hp[u]:
			hit += 1
	if hit < 3:
		return "the prism beam struck only %d enemies" % hit
	return ""


func test_crystal_mines_and_slow_armies() -> String:
	var c := _game("prismborn")
	var hill := -1
	for p in c.map.province_count:
		if c.map.terrain[p] == "mountains" or c.map.terrain[p] == "hills":
			hill = p
			break
	if hill < 0:
		return "no hills on the map"
	c.owner[hill] = -1
	var before: Dictionary = c.province_yield(hill)
	c.owner[hill] = 0
	var y: Dictionary = GameData.perk("crystal_mines")["yield"][c.map.terrain[hill]]
	var after: Dictionary = c.province_yield(hill)
	if float(after.get("mana", 0.0)) <= float(before.get("mana", 0.0)) and float(y["mana"]) > 0.0:
		return "crystal mines give no mana: %s -> %s" % [before, after]
	var a: Dictionary = {}
	for army in c.armies:
		if int(army["faction"]) == 0:
			a = army
			break
	if c.heroes.move_points(a) >= Campaign.MOVE_POINTS:
		return "the Prismborn are not slower on the map"
	return ""


func test_prismborn_kingdoms_play_many_turns() -> String:
	var c := _game("prismborn", 21)
	for f in range(1, c.factions.size()):
		c.factions[f]["race"] = "prismborn"
	for i in 30:
		c.end_turn()
	if c.turn < 30:
		return "turns did not advance"
	return ""
