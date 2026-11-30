extends RefCounted
## Heroes' spells and battle perks (scripts/core/battle/battle_spells.gd, data/spells.json).


func _sim() -> BattleSim:
	var sim := BattleSim.new(3, 1200.0, 700.0)
	sim.load_unit_types("res://data/units.json")
	return sim


func _field(sim: BattleSim, kind0: String = "knight", kind1: String = "orc_warrior") -> void:
	sim.add_squad(0, sim.kind_index(kind0), 20, Vector2(560, 350))
	sim.add_squad(1, sim.kind_index(kind1), 20, Vector2(640, 350))


func _all_spells() -> Array:
	return GameData.table("spells")["spells"].keys()


func test_every_spell_casts_and_the_battle_goes_on() -> String:
	for s: String in _all_spells():
		var sim := _sim()
		_field(sim)
		sim.spells.set_hero(0, [s], 200.0, 200.0)
		for n in 30:   # some fallen soldiers for the raising spells
			sim.step()
		if not sim.cast(StringName(s), Vector2(620, 350), 0):
			return "%s could not be cast" % s
		for n in 200:
			sim.step()
		if sim.fx_events.is_empty() and sim.ticks < 0:
			return "unreachable"
	return ""


func test_buffs_and_debuffs() -> String:
	var sim := _sim()
	var a := sim.add_unit(sim.kind_index("knight"), 0, 300, 300)
	var e := sim.add_unit(sim.kind_index("orc_warrior"), 1, 340, 300)
	sim.spells.set_hero(0, ["haste", "slow", "bless", "iron_rune", "entangle"], 300.0, 300.0)
	sim.cast(&"haste", Vector2(300, 300), 0)
	sim.cast(&"slow", Vector2(340, 300), 0)
	sim.cast(&"bless", Vector2(300, 300), 0)
	sim.cast(&"entangle", Vector2(340, 300), 0)
	if sim.spd_v[a] <= 0.0 or sim.spd_t[a] <= 0.0:
		return "haste should speed the ally up"
	if sim.spd_v[e] >= 0.0:
		return "slow should slow the enemy down"
	if sim.dmg_v[a] <= 0.0 or sim._out(a, e) <= 1.0:
		return "bless should add damage"
	if sim.root_t[e] <= 0.0:
		return "roots should hold the enemy"
	if sim.spd_t[e] <= 0.0 or sim.dmg_t[e] > 0.0:
		return "a debuff should not bless the enemy"
	return ""


func test_judgment_burns_the_unholy_harder() -> String:
	var sim := _sim()
	var undead := sim.add_unit(sim.kind_index("zombie"), 1, 300, 300)
	var orc := sim.add_unit(sim.kind_index("orc_warrior"), 1, 700, 300)
	sim.spells.set_hero(0, ["judgment"], 300.0, 300.0)
	var hu := sim.hp[undead]
	var ho := sim.hp[orc]
	sim.cast(&"judgment", Vector2(300, 300), 0)
	sim.cast(&"judgment", Vector2(700, 300), 0)
	var du := hu - sim.hp[undead]
	var dor := ho - sim.hp[orc]
	return "" if du > dor * 1.5 else "judgment should hit undead about twice as hard (%.0f vs %.0f)" % [du, dor]


func test_summons_vanish_after_their_time() -> String:
	var sim := _sim()
	var foe := sim.add_unit(sim.kind_index("orc_warrior"), 1, 1100, 650)
	sim.hp[foe] = 1e9   # the battle must last
	sim.max_hp[foe] = 1e9
	sim.spells.set_hero(0, ["wrath_of_ancients"], 300.0, 300.0)
	var before := sim.alive_count[0]
	sim.cast(&"wrath_of_ancients", Vector2(200, 200), 0)
	if sim.alive_count[0] != before + int(BattleSpells.data(&"wrath_of_ancients")["count"]):
		return "the ents should join the battle"
	if not sim.spells.summon_kinds().has(sim.kind_index("ent")):
		return "the view must load the ent's sprite"
	for n in int(float(BattleSpells.data(&"wrath_of_ancients")["time"]) / BattleSim.TICK) + 5:
		sim.step()
	return "" if sim.alive_count[0] == before else "summoned ents should vanish"


func test_resurrection_brings_back_the_fallen() -> String:
	var sim := _sim()
	var dead: Array[int] = []
	for n in 6:
		dead.append(sim.add_unit(sim.kind_index("knight"), 0, 300 + n * 10, 300))
	sim.add_unit(sim.kind_index("knight"), 0, 200, 200)
	sim.add_unit(sim.kind_index("orc_warrior"), 1, 1100, 650)
	for i in dead:
		sim._damage(i, 9999.0, true)
	var alive_before := sim.alive_count[0]
	sim.spells.set_hero(0, ["resurrection"], 300.0, 300.0)
	sim.cast(&"resurrection", Vector2(320, 300), 0)
	return "" if sim.alive_count[0] > alive_before else "resurrection should raise some of the fallen"


func test_war_cry_and_paladin_courage() -> String:
	var sim := _sim()
	var e := sim.add_unit(sim.kind_index("knight"), 1, 300, 300)
	sim.add_unit(sim.kind_index("orc_warrior"), 0, 100, 100)
	sim.spells.set_hero(0, ["war_cry"], 300.0, 300.0)
	sim.spells.set_hero(1, [], 0.0, 1.0, {"paladin": 1})
	sim.cast(&"war_cry", Vector2(300, 300), 0)
	return "" if sim.stun_t[e] <= 0.0 else "a paladin's army does not fear"


func test_spell_cost_perks() -> String:
	var sim := _sim()
	sim.spells.set_hero(0, ["heal", "fireball"], 100.0, 100.0, {"thrift": 2, "pious": 1, "opening": 3})
	if sim.spells.cost(0, &"fireball") != 0.0:
		return "opening III: the first spell is free"
	sim.spells.casts[0] = 1
	var heal := float(BattleSpells.data(&"heal")["mana"])
	if absf(sim.spells.cost(0, &"heal") - heal * 0.8 * 0.85) > 0.01:
		return "thrift II and pious I make healing cheaper"
	return ""


func test_war_perks_change_the_numbers() -> String:
	var sim := _sim()
	var k := sim.add_unit(sim.kind_index("knight"), 0, 300, 300)
	var e := sim.add_unit(sim.kind_index("zombie"), 1, 320, 300)
	var a := sim.add_unit(sim.kind_index("archer"), 0, 200, 300)
	var plain_range := sim._range_of(a)
	sim.spells.set_hero(0, [], 0.0, 1.0, {"attack": 2, "paladin": 1, "archery": 1, "defense": 2})
	var want := 1.0 + float(Heroes.perk_data("attack")["effects"]["damage"][1]) + float(Heroes.perk_data("paladin")["effects"]["damage_vs_evil"][0])
	if absf(sim._out(k, e) - want) > 0.001:
		return "attack II + paladin I vs undead = %.2f, got %.2f" % [want, sim._out(k, e)]
	if sim._range_of(a) <= plain_range:
		return "archery should add range"
	var hp := sim.hp[k]
	sim._damage(k, 10.0)
	var taken := hp - sim.hp[k]
	return "" if taken < 10.0 - sim.k_armor[sim.kind[k]] - 0.5 else "defense II should add armour"


func test_lich_drinks_deaths() -> String:
	var sim := _sim()
	var e := sim.add_unit(sim.kind_index("knight"), 1, 300, 300)
	sim.add_unit(sim.kind_index("knight"), 1, 900, 300)
	sim.add_unit(sim.kind_index("skeleton"), 0, 100, 100)
	sim.spells.set_hero(0, [], 10.0, 100.0, {"lich": 2})
	sim._damage(e, 9999.0, true)
	return "" if sim.mana[0] == 12.0 else "lich II: +2 mana for a death"


func test_ai_casts_from_its_book() -> String:
	var sim := _sim()
	sim.add_squad(0, sim.kind_index("knight"), 16, Vector2(700, 350))
	sim.add_squad(1, sim.kind_index("orc_warrior"), 16, Vector2(400, 350))
	sim.spells.set_hero(1, ["earthquake"], 100.0, 100.0)
	sim.mana_regen = 0.0
	var ai := BattleAI.new(sim, 1, 1)
	for n in BattleAI.SPELL_EVERY[1] * 2:
		ai.think()
		sim.step()
	return "" if sim.mana[1] < 100.0 else "the AI hero should cast its earthquake on the crowd"


func test_no_hero_no_spells() -> String:
	var sim := _sim()
	_field(sim)
	sim.mana[1] = 100.0
	var ai := BattleAI.new(sim, 1, 2)
	for n in BattleAI.SPELL_EVERY[2] * 3:
		ai.think()
		sim.step()
	return "" if sim.mana[1] == 100.0 else "a side without a hero casts nothing"
