extends RefCounted
## Province traits (data/traits.json): rolled on free land, their yields, discounts, defence, treasure, trade.


func _game(seed_value: int = 9) -> Campaign:
	return Campaign.new_game({"seed": seed_value, "provinces": 60, "map_type": "continents", "continents": 2,
			"ai_count": 2, "ai_aggression": 1, "difficulty": 1, "race": "light", "modifiers": []})


## A free province next to the player's capital, given trait `key` and handed to the player.
func _own_with(c: Campaign, key: String) -> int:
	for q in c.map.neighbors[int(c.player()["capital"])]:
		if c.owner[q] == -1:
			c.traits[q] = key
			c.owner[q] = 0
			return q
	return -1


func test_traits_are_rolled_but_not_on_capitals() -> String:
	var c := _game()
	var n := 0
	for p in c.map.province_count:
		if c.traits[p] != "":
			n += 1
			if c.is_capital(p):
				return "a capital got a trait"
			if not GameData.table("traits").has(c.traits[p]):
				return "unknown trait " + c.traits[p]
	return "" if n >= 8 else "too few traits: %d of %d" % [n, c.map.province_count]


func test_every_trait_has_text_and_icon() -> String:
	for k: String in GameData.table("traits"):
		if not GameData.table("traits")[k] is Dictionary:
			continue
		if not ResourceLoader.exists("res://assets/ui/traits/%s.png" % k):
			return "no icon for " + k
		if TranslationServer.translate("TRAIT_" + k.to_upper() + "_DESC") == "TRAIT_" + k.to_upper() + "_DESC":
			return "no text for " + k
	return ""


func test_wealth_trait_adds_yield() -> String:
	var c := _game()
	var p := _own_with(c, "")
	var before := float(c.province_yield(p).get("gold", 0.0))
	c.traits[p] = "gold_vein"
	return "" if float(c.province_yield(p)["gold"]) > before + 4.0 else "gold vein should add gold"


func test_rare_goods_raise_trade() -> String:
	var c := _game()
	c.diplomacy.relations[Diplomacy._key(0, 1)]["trade"] = true
	var base := c.diplomacy.trade_income(0)
	_own_with(c, "gems")
	var one := c.diplomacy.trade_income(0)
	_own_with(c, "silk")
	var two := c.diplomacy.trade_income(0)
	if base <= 0.0:
		return "no trade income to start with"
	return "" if one > base and two > one else "rare goods should raise trade income (%.1f, %.1f, %.1f)" % [base, one, two]


func test_stud_farm_cheaper_riders() -> String:
	var c := _game()
	var p := _own_with(c, "stud_farm")
	var here := float(c.recruit_cost("cavalry", 10, p)["gold"])
	var there := float(c.recruit_cost("cavalry", 10)["gold"])
	if here >= there:
		return "stud farm should make cavalry cheaper"
	return "" if float(c.recruit_cost("knight", 10, p)["gold"]) == float(c.recruit_cost("knight", 10)["gold"]) \
			else "stud farm should not discount foot soldiers"


func test_fortress_and_forge() -> String:
	var c := _game()
	var p := _own_with(c, "natural_fortress")
	if c.defense_bonus(p) <= 0.0:
		return "natural fortress should help defenders"
	c.traits[p] = "master_forge"
	return "" if float(c.unit_upgrade_cost("knight", 10, p)["gold"]) < float(c.unit_upgrade_cost("knight", 10)["gold"]) \
			else "master forge should make elite upgrades cheaper"


func test_ruins_treasure_once() -> String:
	var c := _game()
	var cap: int = c.player()["capital"]
	var target := -1
	for q in c.map.neighbors[cap]:
		if c.owner[q] == -1:
			target = q
			break
	c.traits[target] = "ruins"
	c.garrison[target] = 2
	var army := c.army_of(0, cap)
	army["units"] = {"knight": 300}
	var gold := float(c.player()["res"]["gold"])
	var r := c.attack(army["id"], target)
	if not r.get("won", false):
		return "the attack should win"
	if not r.has("treasure") or float(c.player()["res"]["gold"]) < gold + 200.0:
		return "the ruins' treasure should go to the conqueror"
	return "" if c.traits[target] == "" else "the ruins should be looted (trait gone)"


func test_holy_site_opinion() -> String:
	var c := _game()
	var before := int(c.diplomacy.opinion(1, 0)["value"])
	_own_with(c, "holy_site")
	return "" if int(c.diplomacy.opinion(1, 0)["value"]) > before else "a holy site should raise opinion"


func test_save_keeps_traits() -> String:
	var c := _game()
	var d := Campaign.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	return "" if d.traits == c.traits else "save lost traits"
