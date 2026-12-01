class_name Heroes
extends RefCounted
## Heroes of the campaign (docs/game-design.md, "Bohaterowie i księga czarów"): one hero type per race, hired in a
## tavern, leading an army (or standing in a province), gaining experience in battles, choosing 1 of 3 perks per
## level, carrying a spellbook and its own mana. A beaten hero flees wounded to its capital.
##
## A hero is a Dictionary:
##   {id, faction, race, name (index into the race's names), level, xp, mana, perks: {key: rank},
##    spells: [keys], army: id or -1, fleet: id or -1, province (where it stands without an army / fleet),
##    wounded: turns left, offer: [perk keys] (a level-up choice waiting, empty if none), pending: levels waiting}
## Data: data/heroes.json (rules), data/hero_perks.json, data/spells.json.

var c: Campaign
var heroes: Array[Dictionary] = []
var next_id: int = 1
var candidates: Dictionary = {}   # faction -> [{name, perk}] for hire in its taverns (new every week)


func _init(campaign: Campaign) -> void:
	c = campaign


static func rules() -> Dictionary:
	return GameData.table("heroes")["rules"]


static func perk_data(key: String) -> Dictionary:
	return GameData.table("hero_perks")["perks"].get(key, {})


static func spell_data(key: String) -> Dictionary:
	return GameData.table("spells")["spells"].get(key, {})


## Every faction starts with a free hero leading its first army.
func setup() -> void:
	for fac in c.factions:
		var f: int = fac["id"]
		var h := _new_hero(f, c.rng.randi_range(0, _name_count(fac["race"]) - 1), "")
		var a := c.army_of(f, int(fac["capital"]))
		if not a.is_empty():
			h["army"] = a["id"]
		h["province"] = int(fac["capital"])
	roll_candidates()


func _name_count(race: String) -> int:
	return maxi(int(GameData.table("heroes")["races"].get(race, {}).get("names", 1)), 1)


func _new_hero(f: int, name: int, perk: String) -> Dictionary:
	var race: String = c.factions[f]["race"]
	var h := {"id": next_id, "faction": f, "race": race, "name": name, "level": 1, "xp": 0.0, "mana": 0.0,
			"perks": {}, "spells": [], "army": -1, "fleet": -1, "province": int(c.factions[f]["capital"]),
			"wounded": 0, "offer": [], "pending": 0}
	next_id += 1
	if perk != "":
		h["perks"][perk] = 1
	for s: String in rules()["start_spells"]:
		h["spells"].append(s)
	for s: String in GameData.table("spells")["spells"]:
		var sd := spell_data(s)
		if String(sd["school"]) == race and int(sd["circle"]) == 1 and not (h["spells"] as Array).has(s):
			h["spells"].append(s)
	h["mana"] = mana_max(h)
	heroes.append(h)
	return h


# ------------------------------------------------------------------ queries

func by_id(id: int) -> Dictionary:
	for h in heroes:
		if h["id"] == id:
			return h
	return {}


func of_army(army_id: int) -> Dictionary:
	if army_id < 0:
		return {}
	for h in heroes:
		if h["army"] == army_id:
			return h
	return {}


func of_fleet(fleet_id: int) -> Dictionary:
	for h in heroes:
		if h["fleet"] == fleet_id:
			return h
	return {}


func of_faction(f: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h in heroes:
		if h["faction"] == f:
			out.append(h)
	return out


## Where the hero is on the map: its army's / fleet's place or the province it stands in (-1 at sea).
func province_of(h: Dictionary) -> int:
	if h["army"] >= 0:
		var a := c.army_by_id(h["army"])
		return int(a["province"]) if not a.is_empty() else int(h["province"])
	if h["fleet"] >= 0:
		return -1
	return int(h["province"])


## Heroes of f standing in p without an army (and not wounded): they can take an army there.
func idle_in(p: int, f: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h in heroes:
		if h["faction"] == f and h["army"] < 0 and h["fleet"] < 0 and int(h["province"]) == p and int(h["wounded"]) == 0:
			out.append(h)
	return out


func limit(f: int) -> int:
	var cap := int(c.factions[f]["capital"])
	var lvl := c.level[cap] if c.owner[cap] == f else 1
	var n := int(rules()["limit"].get(str(lvl), 1))
	for p in c.map.province_count:
		if c.owner[p] == f and has_tavern(p):
			return n + int(rules().get("tavern_bonus", 0))
	return n


func hire_cost(f: int) -> Dictionary:
	var out := {}
	var n := of_faction(f).size()
	var base: Dictionary = rules()["hire_cost"]
	var per: Dictionary = rules()["hire_cost_per_hero"]
	for k: String in base:
		out[k] = float(base[k]) + float(per.get(k, 0)) * maxi(n - 1, 0)
	return out


func has_tavern(p: int) -> bool:
	for b: String in c.buildings[p]:
		if GameData.building(b).get("heroes", false):
			return true
	return false


func can_hire(f: int, p: int) -> bool:
	return c.owner[p] == f and has_tavern(p) and of_faction(f).size() < limit(f) \
			and not (candidates.get(f, []) as Array).is_empty() and c.can_afford(f, hire_cost(f))


## Hires candidate `index` of f's tavern pool in province p. The hero takes an army there that has none, or stands
## in p. Returns the hero (empty if not possible).
func hire(f: int, p: int, index: int) -> Dictionary:
	var pool: Array = candidates.get(f, [])
	if not can_hire(f, p) or index < 0 or index >= pool.size():
		return {}
	c._pay(f, hire_cost(f))
	var cand: Dictionary = pool[index]
	pool.remove_at(index)
	var h := _new_hero(f, int(cand["name"]), String(cand["perk"]))
	h["province"] = p
	for a in c.armies_in(p):
		if a["faction"] == f and of_army(a["id"]).is_empty() and not a.has("landing"):
			h["army"] = a["id"]
			break
	return h


## New candidates in every faction's tavern pool (each week).
func roll_candidates() -> void:
	candidates.clear()
	for fac in c.factions:
		var f: int = fac["id"]
		var pool: Array = []
		var used: Array = []
		for h in of_faction(f):
			used.append(int(h["name"]))
		for i in int(rules()["candidates"]):
			var n := _name_count(fac["race"])
			var name := c.rng.randi_range(0, n - 1)
			for tries in n:
				if not used.has(name):
					break
				name = (name + 1) % n
			used.append(name)
			var perks := _perk_pool({"race": fac["race"], "perks": {}})
			pool.append({"name": name, "perk": perks[c.rng.randi_range(0, perks.size() - 1)] if not perks.is_empty() else ""})
		candidates[f] = pool


# ------------------------------------------------------------------ armies

func can_assign(hero_id: int, army_id: int) -> bool:
	var h := by_id(hero_id)
	var a := c.army_by_id(army_id)
	return not h.is_empty() and not a.is_empty() and a["faction"] == h["faction"] and int(h["wounded"]) == 0 \
			and of_army(army_id).is_empty() and not a.has("landing") and province_of(h) == int(a["province"]) \
			and h["fleet"] < 0


## Puts the hero at the head of an army in its province (it may leave another army there).
func assign(hero_id: int, army_id: int) -> bool:
	if not can_assign(hero_id, army_id):
		return false
	var h := by_id(hero_id)
	h["army"] = army_id
	h["province"] = int(c.army_by_id(army_id)["province"])
	return true


## The hero leaves its army and stays in the army's province.
func unassign(hero_id: int) -> bool:
	var h := by_id(hero_id)
	if h.is_empty() or h["army"] < 0:
		return false
	var a := c.army_by_id(h["army"])
	if a.is_empty() or a.has("landing"):
		return false
	h["province"] = int(a["province"])
	h["army"] = -1
	return true


## Army `from` joins army `into`: its hero comes along, or stays in the province if `into` has one.
func on_merge(from_id: int, into_id: int) -> void:
	var h := of_army(from_id)
	if h.is_empty():
		return
	var into := c.army_by_id(into_id)
	h["province"] = int(into["province"]) if not into.is_empty() else int(h["province"])
	h["army"] = into_id if of_army(into_id).is_empty() else -1


## The army is gone without a battle (sacrificed, starved, disbanded): its hero stays in the province.
func on_army_gone(a: Dictionary) -> void:
	var h := of_army(a["id"])
	if not h.is_empty():
		h["army"] = -1
		h["province"] = int(a["province"])


## The whole army went aboard a fleet: its hero sails along (a fleet carries one hero).
func on_embark(a: Dictionary, fleet_id: int) -> void:
	var h := of_army(a["id"])
	if h.is_empty():
		return
	h["army"] = -1
	if of_fleet(fleet_id).is_empty():
		h["fleet"] = fleet_id
	else:
		h["province"] = int(a["province"])


## Soldiers went ashore from a fleet as army a: the fleet's hero leads them.
func on_land(fleet_id: int, a: Dictionary) -> void:
	var h := of_fleet(fleet_id)
	if h.is_empty() or not of_army(a["id"]).is_empty():
		return
	h["fleet"] = -1
	h["army"] = a["id"]
	h["province"] = int(a["province"])


## A landing army went back aboard (fleet_id, -1 if the fleet is gone: then the hero is lost with the soldiers).
func on_reembark(a: Dictionary, fleet_id: int) -> void:
	var h := of_army(a["id"])
	if h.is_empty():
		return
	h["army"] = -1
	if fleet_id >= 0 and of_fleet(fleet_id).is_empty():
		h["fleet"] = fleet_id
	else:
		wound(h)


## The hero's fleet is gone (sunk or taken): it flees home wounded.
func check_fleets() -> void:
	for h in heroes.duplicate():
		if h["fleet"] >= 0:
			var fl := c.fleet_by_id(h["fleet"])
			if fl.is_empty() or fl["faction"] != h["faction"]:
				wound(h)


## Heroes whose army or fleet vanished in a way nobody reported (a lost battle): they flee home wounded.
## A hero standing alone in a province its kingdom lost flees too.
func sync() -> void:
	for h in heroes.duplicate():
		if h["army"] >= 0 and c.army_by_id(h["army"]).is_empty():
			wound(h)
		elif h["army"] < 0 and h["fleet"] < 0 and c.owner[int(h["province"])] != h["faction"]:
			wound(h)
	check_fleets()


## A beaten hero flees wounded to its capital (or another province of its kingdom); with no land left it is lost.
func wound(h: Dictionary) -> void:
	h["army"] = -1
	h["fleet"] = -1
	var f: int = h["faction"]
	var home := int(c.factions[f]["capital"])
	if c.owner[home] != f:
		home = -1
		for p in c.map.province_count:
			if c.owner[p] == f:
				home = p
				break
	if home < 0:
		heroes.erase(h)
		return
	h["province"] = home
	h["wounded"] = int(rules()["wounded_turns"])


# ------------------------------------------------------------------ battles

## The hero leading the defence of p against f: of the first army there (of another faction) that has one.
func defending_hero(p: int, f: int) -> Dictionary:
	for a in c.armies_in(p):
		if a["faction"] != f:
			var h := of_army(a["id"])
			if not h.is_empty():
				return h
	for h in heroes:   # a hero standing alone in its own province leads the garrison
		if h["faction"] != f and h["army"] < 0 and h["fleet"] < 0 and int(h["province"]) == p \
				and c.owner[p] == h["faction"] and int(h["wounded"]) == 0:
			return h
	return {}


## The hero's worth in an auto-resolved battle: a multiplier of its army's power.
func auto_factor(h: Dictionary) -> float:
	if h.is_empty():
		return 1.0
	var f := 1.0 + float(rules()["auto_per_level"]) * (int(h["level"]) - 1)
	f += float(rules().get("auto_per_mana", 0.0)) * float(h["mana"]) * (1.0 + value(h, "spell_power"))   # its spells
	for k: String in h["perks"]:
		f += float(perk_data(k).get("auto", 0.0)) * int(h["perks"][k])
	return f


## After a battle: the winner's hero gains experience, the loser's flees home wounded (with a share of it).
## killed_by_*: power the side's soldiers killed, in knights.
func after_battle(att: Dictionary, def: Dictionary, attacker_won: bool, killed_by_att: float, killed_by_def: float,
		raid: bool = false) -> void:
	var share := float(rules()["raid_xp"]) if raid else 1.0
	var loser := float(rules()["loser_xp"])
	if not att.is_empty():
		gain_xp(att, killed_by_att * share * (1.0 if attacker_won else loser))
	if not def.is_empty():
		gain_xp(def, killed_by_def * (loser if attacker_won else 1.0))
	if not attacker_won and not att.is_empty() and heroes.has(att):
		wound(att)   # it leaves the beaten army's survivors behind
	if attacker_won and not def.is_empty() and heroes.has(def) and not raid:
		wound(def)
	elif attacker_won and raid and not def.is_empty() and def["army"] >= 0 and c.army_by_id(def["army"]).is_empty():
		wound(def)   # the raided army was wiped out


# ------------------------------------------------------------------ experience and perks

func xp_for(level: int) -> float:
	var t: Array = rules()["xp"]
	return float(t[clampi(level - 1, 0, t.size() - 1)])


func max_level() -> int:
	return (rules()["xp"] as Array).size()


## Gives the hero the experience of `level` at once: the levels wait as perk choices (the AI picks at once).
func raise_to(h: Dictionary, level: int) -> void:
	level = mini(level, max_level())
	if int(h["level"]) + int(h["pending"]) >= level:
		return
	h["xp"] = maxf(float(h["xp"]), xp_for(level))
	h["pending"] = level - int(h["level"])
	_next_offer(h)


func gain_xp(h: Dictionary, amount: float) -> void:
	if amount <= 0.0:
		return
	amount *= float(rules()["xp_per_knight"]) * (1.0 + value(h, "xp") + _tech(h, "hero_xp"))
	h["xp"] = float(h["xp"]) + amount
	while int(h["level"]) + int(h["pending"]) < max_level() and float(h["xp"]) >= xp_for(int(h["level"]) + int(h["pending"]) + 1):
		h["pending"] = int(h["pending"]) + 1
	_next_offer(h)


## The perks the hero could take: any it has below rank III, its race's own included.
func _perk_pool(h: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k: String in GameData.table("hero_perks")["perks"]:
		var pd := perk_data(k)
		var race := String(pd.get("race", ""))
		if (race == "" or race == String(h["race"])) and int(h["perks"].get(k, 0)) < 3:
			out.append(k)
	return out


func _next_offer(h: Dictionary) -> void:
	if not (h["offer"] as Array).is_empty() or int(h["pending"]) <= 0:
		return
	var pool := _perk_pool(h)
	var offer: Array = []
	for i in mini(int(rules()["offer"]), pool.size()):
		var j := c.rng.randi_range(0, pool.size() - 1)
		offer.append(pool[j])
		pool.remove_at(j)
	h["offer"] = offer
	if offer.is_empty():   # nothing left to learn: the level comes anyway
		_level_up(h)
	elif not c.factions[h["faction"]]["player"]:
		choose_perk(h["id"], _ai_pick(h))   # the AI chooses at once


## Takes one of the offered perks: the hero goes up a level (its mana grows with it).
func choose_perk(hero_id: int, key: String) -> bool:
	var h := by_id(hero_id)
	if h.is_empty() or not (h["offer"] as Array).has(key):
		return false
	h["perks"][key] = int(h["perks"].get(key, 0)) + 1
	h["offer"] = []
	_level_up(h)
	return true


func _level_up(h: Dictionary) -> void:
	var before := mana_max(h)
	h["level"] = int(h["level"]) + 1
	h["pending"] = maxi(int(h["pending"]) - 1, 0)
	h["mana"] = minf(float(h["mana"]) + mana_max(h) - before, mana_max(h))
	_next_offer(h)


func rank(h: Dictionary, key: String) -> int:
	return int(h.get("perks", {}).get(key, 0)) if not h.is_empty() else 0


## Sum of a perk effect over the hero's perks at their ranks (0 if none).
func value(h: Dictionary, field: String) -> float:
	if h.is_empty():
		return 0.0
	return float(perk_values(h["perks"]).get(field, 0.0))


## Every effect of a set of perks ({key: rank}) summed: {field: value}. Battles use it (BattleSpells).
static func perk_values(perks: Dictionary) -> Dictionary:
	var out := {}
	for k: String in perks:
		var fx: Dictionary = perk_data(k).get("effects", {})
		for field: String in fx:
			var r := clampi(int(perks[k]), 1, (fx[field] as Array).size())
			out[field] = float(out.get(field, 0.0)) + float(fx[field][r - 1])
	return out


## Largest value of a perk effect among f's heroes (kingdom-wide effects such as an envoy's).
func best(f: int, field: String) -> float:
	var v := 0.0
	for h in heroes:
		if h["faction"] == f:
			v = maxf(v, value(h, field))
	return v


## Hero of f standing in p (with an army or alone), for the "rule" perks of a province.
func ruler_in(p: int, f: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h in heroes:
		if h["faction"] == f and province_of(h) == p:
			out.append(h)
	return out


## Strongest local effect of f's heroes standing in p (stewardship, recruiter, builder).
func local(p: int, f: int, field: String) -> float:
	if p < 0 or f < 0:
		return 0.0
	var v := 0.0
	for h in ruler_in(p, f):
		v = maxf(v, value(h, field))
	return v


func army_value(a: Dictionary, field: String) -> float:
	return value(of_army(int(a.get("id", -1))), field) if not a.is_empty() else 0.0


# ------------------------------------------------------------------ mana and spells

func mana_max(h: Dictionary) -> float:
	var r := rules()
	var m := float(r["mana_base"]) + float(r["mana_per_level"]) * (int(h["level"]) - 1)
	return m * (1.0 + value(h, "mana_max") + _tech(h, "hero_mana_max"))


## A technology effect of the hero's kingdom (Research.value).
func _tech(h: Dictionary, field: String) -> float:
	return c.research.value(int(h["faction"]), field) if c.research != null and not h.is_empty() else 0.0


func mana_regen(h: Dictionary) -> float:
	return float(rules()["mana_regen"]) * (1.0 + value(h, "mana_regen") + _tech(h, "hero_mana_regen"))


## The spell circle province p teaches (0 = none): data/heroes.json -> circles.
func circle_in(p: int) -> int:
	var best_circle := 0
	var circles: Dictionary = rules()["circles"]
	for k: String in circles:
		var need: Dictionary = circles[k]
		if need.has("building") and not (c.buildings[p] as Array).has(need["building"]):
			continue
		if need.has("upgraded") and not c.is_upgraded(p, need["upgraded"]):
			continue
		var archmagic := c.research != null and c.owner[p] >= 0 and c.research.value(c.owner[p], "circle3") > 0.0
		if c.level[p] < int(need.get("level", 1)) and not archmagic:
			continue
		best_circle = maxi(best_circle, int(k))
	return best_circle


## The spells of the hero's book (common + its race's school), in circle order.
func book(h: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for circle in [1, 2, 3]:
		for s: String in GameData.table("spells")["spells"]:
			var sd := spell_data(s)
			if int(sd["circle"]) == circle and (String(sd["school"]) == "common" or String(sd["school"]) == String(h["race"])):
				out.append(s)
	return out


## Spells the hero can learn where it stands now (an own province with a mage tower of the circle).
## anywhere = true: in the kingdom's best mage tower wherever it stands (the AI's shortcut: its heroes stay at the front).
func learnable(h: Dictionary, anywhere: bool = false) -> Array[String]:
	var out: Array[String] = []
	var p := province_of(h)
	var circle := 0
	if anywhere:
		for q in c.map.province_count:
			if c.owner[q] == h["faction"]:
				circle = maxi(circle, circle_in(q))
	elif p < 0 or c.owner[p] != h["faction"]:
		return out
	else:
		circle = circle_in(p)
	for s in book(h):
		if int(spell_data(s)["circle"]) <= circle and not (h["spells"] as Array).has(s):
			out.append(s)
	return out


## f: the learning kingdom (scrolls make spells cheaper to learn; -1 = full price).
func learn_cost(spell: String, f: int = -1) -> Dictionary:
	var cost: Dictionary = (spell_data(spell).get("learn", {}) as Dictionary).duplicate()
	var cut := c.research.value(f, "learn_cost") if c.research != null else 0.0
	if cut > 0.0:
		for k: String in cost:
			cost[k] = roundi(float(cost[k]) * (1.0 - cut))
	return cost


func learn(hero_id: int, spell: String) -> bool:
	var h := by_id(hero_id)
	if h.is_empty() or not learnable(h, not c.factions[h["faction"]]["player"]).has(spell) \
			or not c.can_afford(h["faction"], learn_cost(spell, h["faction"])):
		return false
	c._pay(h["faction"], learn_cost(spell, h["faction"]))
	h["spells"].append(spell)
	return true


## Mana the hero spent in a watched battle.
func spend_mana(hero_id: int, amount: float) -> void:
	var h := by_id(hero_id)
	if not h.is_empty():
		h["mana"] = clampf(float(h["mana"]) - amount, 0.0, mana_max(h))


# ------------------------------------------------------------------ turns

## Start of a new turn: wounds heal, mana returns; a new week brings new tavern candidates.
func tick(new_week: bool) -> void:
	sync()
	for h in heroes:
		if int(h["wounded"]) > 0:
			h["wounded"] = int(h["wounded"]) - 1
		h["mana"] = minf(float(h["mana"]) + mana_regen(h), mana_max(h))
	if new_week:
		roll_candidates()


## Movement points of the army at the start of a turn (pathfinder perk).
## An elven warden's army starting the turn in a forest gets more (forest_move).
func move_points(a: Dictionary) -> int:
	var steps := int(army_value(a, "move"))   # bonuses count in plain steps
	if c.research != null:   # logistics; the great horde (an army led by a hero)
		var f := int(a["faction"])
		steps += int(c.research.value(f, "move"))
		if not of_army(int(a.get("id", -1))).is_empty():
			steps += int(c.research.value(f, "hero_army_move"))
	if c.map.terrain[int(a["province"])] == "forest":
		steps += int(army_value(a, "forest_move"))
	if c.has_perk(int(a["faction"]), "sky_flight"):   # the Stormwings fly further
		steps += int(GameData.perk("sky_flight").get("move", 0))
	if c.has_perk(int(a["faction"]), "crystal_mines"):   # the heavy Prismborn walk shorter
		steps += int(GameData.perk("crystal_mines").get("move", 0))
	var mp := Campaign.MOVE_POINTS + steps * Campaign.MP_UNIT
	return mp


## The army is hidden from other kingdoms (an elven warden in the forest).
func hidden(a: Dictionary) -> bool:
	return army_value(a, "forest_hidden") > 0.0 and c.map.terrain[int(a["province"])] == "forest"


# ------------------------------------------------------------------ AI

## An AI kingdom's heroes: hire when it can spare the gold, lead the strongest army without a hero, pick perks
## (war first, then magic), learn spells.
func ai_turn(f: int) -> void:
	for h in of_faction(f):
		while not (h["offer"] as Array).is_empty():
			choose_perk(h["id"], _ai_pick(h))
	var res: Dictionary = c.factions[f]["res"]
	if of_faction(f).size() < limit(f) and float(res.get("gold", 0)) > float(hire_cost(f).get("gold", 0)) + 250.0:
		for p in c.map.province_count:
			if can_hire(f, p):
				hire(f, p, 0)
				break
	for h in of_faction(f):
		if h["army"] < 0 and h["fleet"] < 0 and int(h["wounded"]) == 0:
			var best_army := _ai_army_for(h)
			if best_army >= 0:
				assign(h["id"], best_army)
		for s in learnable(h, true):
			if float(res.get("mana", 0)) > float(learn_cost(s, f).get("mana", 0)) + 10.0:
				learn(h["id"], s)


func _ai_pick(h: Dictionary) -> String:
	var order := ["war", "magic", "command", "rule"]
	var offer: Array = h["offer"]
	var pick: String = offer[0]
	for o: String in offer:
		var g := order.find(String(perk_data(o).get("group", "rule")))
		if g < order.find(String(perk_data(pick).get("group", "rule"))) or (String(perk_data(o).get("race", "")) != "" and g <= 1):
			pick = o
	return pick


func _ai_army_for(h: Dictionary) -> int:
	var p := int(h["province"])
	var best_id := -1
	var best_power := 0.0
	for a in c.armies_in(p):
		if a["faction"] == h["faction"] and of_army(a["id"]).is_empty() and not a.has("landing"):
			var pw := AutoBattle.power(a["units"])
			if pw > best_power:
				best_power = pw
				best_id = a["id"]
	return best_id


# ------------------------------------------------------------------ save / load

func to_dict() -> Dictionary:
	var cand := {}
	for f: int in candidates:
		cand[str(f)] = candidates[f]
	return {"heroes": heroes, "next_id": next_id, "candidates": cand}


func from_dict(d: Dictionary) -> void:
	heroes.clear()
	for h: Dictionary in d.get("heroes", []):
		var perks := {}
		for k: String in h.get("perks", {}):
			perks[k] = int(h["perks"][k])
		var spells: Array = []
		for s: String in h.get("spells", []):
			spells.append(s)
		var offer: Array = []
		for o: String in h.get("offer", []):
			offer.append(o)
		heroes.append({"id": int(h["id"]), "faction": int(h["faction"]), "race": String(h["race"]),
				"name": int(h.get("name", 0)), "level": int(h.get("level", 1)), "xp": float(h.get("xp", 0)),
				"mana": float(h.get("mana", 0)), "perks": perks, "spells": spells, "army": int(h.get("army", -1)),
				"fleet": int(h.get("fleet", -1)), "province": int(h.get("province", 0)),
				"wounded": int(h.get("wounded", 0)), "offer": offer, "pending": int(h.get("pending", 0))})
	next_id = int(d.get("next_id", heroes.size() + 1))
	candidates.clear()
	var cand: Dictionary = d.get("candidates", {})
	for k: String in cand:
		var pool: Array = []
		for cd: Dictionary in cand[k]:
			pool.append({"name": int(cd["name"]), "perk": String(cd.get("perk", ""))})
		candidates[int(k)] = pool
