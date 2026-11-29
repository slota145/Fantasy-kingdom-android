class_name Campaign
extends RefCounted
## The strategic game: factions, province ownership, buildings, armies, turns and the AI.
## Pure data (no nodes). The map is regenerated from config on load, so a save holds only the state.

const RESOURCES: PackedStringArray = ["gold", "wood", "stone", "food", "mana"]
const MAX_LEVEL := 3
const AI_COLORS: PackedStringArray = ["#d8443c", "#2f9b4f", "#e08a1e", "#8a52c8", "#1fa3a8", "#d6b21c", "#d4508f"]
const RECRUIT_BATCH := 10
const MOVE_POINTS := 3
const CAPITAL_YIELD := {"gold": 12, "food": 4, "wood": 2, "stone": 2, "mana": 1}   # the court and its lands

var config: Dictionary = {}
var map: WorldMap
var turn: int = 1
var factions: Array[Dictionary] = []    # {id, race, color, player, alive, res: {gold..mana}, capital}
var owner: PackedInt32Array = []        # faction id or -1 (neutral)
var level: PackedInt32Array = []
var buildings: Array = []               # per province: Array of building keys
var upgraded: Array = []                # per province: Array of upgraded building keys (elite units)
var garrison: PackedInt32Array = []     # neutral defenders (knights)
var armies: Array[Dictionary] = []      # {id, faction, province, units: {kind: n}, mp, path: [provinces]}
var next_army_id: int = 1
var rng := RandomNumberGenerator.new()
var winner: int = -1                    # faction id once only one is left
## AI attacks on the player waiting for the player's choice (fight / auto-resolve): [{army, province}].
## While it is not empty the turn is between begin_end_turn() and finish_end_turn().
var pending_defenses: Array[Dictionary] = []
var ending_turn: bool = false
var diplomacy: Diplomacy
## Offers from AI factions waiting for the player's answer: [{from, kind: peace|alliance|trade}]
var pending_proposals: Array[Dictionary] = []   # between begin_end_turn() and finish_end_turn() (survives save/load)
var random_events: CampaignEvents               # random events and their timed effects


# ------------------------------------------------------------------ setup

static func new_game(cfg: Dictionary) -> Campaign:
	var c := Campaign.new()
	c.config = cfg.duplicate(true)
	if not c.config.has("gen"):
		c.config["gen"] = MapGenerator.VERSION   # loaded saves keep the version they were made with
	c.map = MapGenerator.generate(c.config)
	c.rng.seed = int(cfg.get("seed", 1)) * 7919 + 1
	var n := c.map.province_count
	c.owner.resize(n)
	c.owner.fill(-1)
	c.level.resize(n)
	c.level.fill(1)
	c.garrison.resize(n)
	for p in n:
		c.buildings.append([])
		c.upgraded.append([])
		var g := float(GameData.terrain(c.map.terrain[p]).get("garrison", 8))
		if c.has_modifier("barbarian_lands"):
			g *= 2.0
		c.garrison[p] = int(round(g * c.rng.randf_range(0.8, 1.3)))
	var ai_count := clampi(int(cfg.get("ai_count", 3)), 1, AI_COLORS.size())
	var capitals := c._pick_capitals(ai_count + 1)
	var quick := c.has_modifier("quick_start")
	for i in capitals.size():
		var race: String = cfg.get("race", "light") if i == 0 else c._ai_race(i)
		var color: String = GameData.table("races").get(race, {}).get("color", "#3f6fe0") if i == 0 else AI_COLORS[i - 1]
		var res := {"gold": 300, "wood": 120, "stone": 100, "food": 120, "mana": 20}
		if quick:
			for k: String in res:
				res[k] *= 3
		c.factions.append({"id": i, "race": race, "color": color, "player": i == 0, "alive": true,
				"res": res, "capital": capitals[i]})
		var cap := capitals[i]
		c.owner[cap] = i
		c.level[cap] = 2
		c.buildings[cap] = ["barracks", "farm"]
		c.garrison[cap] = 0
		var army: Dictionary = (GameData.table("races")[race].get("start_army", {"knight": 20}) as Dictionary).duplicate()
		if quick:
			for k: String in army:
				army[k] *= 2
		c._add_army(i, cap, army)
	c.diplomacy = Diplomacy.new(c)
	c.diplomacy.setup(Diplomacy.PEACE)
	c.random_events = CampaignEvents.new(c)
	return c


## AI races: every playable race takes turns, starting with the one the player did not pick.
func _ai_race(i: int) -> String:
	var races: Array[String] = []
	for k: String in GameData.table("races"):
		if GameData.table("races")[k]["enabled"]:
			races.append(k)
	var player_race: String = config.get("race", "light")
	races.sort_custom(func(a: String, b: String) -> bool: return a != player_race and b == player_race)
	return races[(i - 1) % races.size()]


## Capitals far apart: the first on a big landmass, each next one the province farthest (in steps) from the others.
func _pick_capitals(count: int) -> PackedInt32Array:
	var n := map.province_count
	var mass_size := {}
	for p in n:
		mass_size[map.landmass[p]] = mass_size.get(map.landmass[p], 0) + 1
	var candidates: Array[int] = []
	for p in n:
		if mass_size[map.landmass[p]] >= 4:
			candidates.append(p)
	if candidates.is_empty():
		for p in n:
			candidates.append(p)
	var chosen: PackedInt32Array = [candidates[rng.randi() % candidates.size()]]
	var dist := _steps_from(chosen[0])
	while chosen.size() < mini(count, candidates.size()):
		var best := -1
		var best_d := -1
		for p in candidates:
			if chosen.has(p):
				continue
			if dist[p] > best_d:
				best_d = dist[p]
				best = p
		chosen.append(best)
		var d2 := _steps_from(best)
		for p in n:
			dist[p] = mini(dist[p], d2[p])
	return chosen


func _steps_from(start: int) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(map.province_count)
	dist.fill(1 << 20)
	dist[start] = 0
	var queue: Array[int] = [start]
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		for q in map.neighbors[p]:
			if dist[q] > dist[p] + 1:
				dist[q] = dist[p] + 1
				queue.append(q)
	return dist


func has_modifier(key: String) -> bool:
	return (config.get("modifiers", []) as Array).has(key)


func player() -> Dictionary:
	return factions[0]


# ------------------------------------------------------------------ economy

func province_yield(p: int) -> Dictionary:
	var out := {}
	var t := map.terrain[p]
	var base: Dictionary = GameData.terrain(t).get("yield", {})
	for k: String in base:
		out[k] = out.get(k, 0.0) + float(base[k])
	for b: String in buildings[p]:
		var bd := GameData.building(b)
		var mult := 2.0 if (bd.get("terrain_bonus", []) as Array).has(t) else 1.0
		for k: String in bd.get("yield", {}):
			out[k] = out.get(k, 0.0) + float(bd["yield"][k]) * mult
	var o := owner[p]
	if o >= 0 and factions[o]["capital"] == p:
		for k: String in CAPITAL_YIELD:
			out[k] = out.get(k, 0.0) + float(CAPITAL_YIELD[k])
	var lvl_mult := 1.0 + 0.5 * (level[p] - 1)
	var rich := 1.5 if has_modifier("rich_lands") else 1.0
	for k: String in out:
		out[k] *= lvl_mult * rich
		if random_events != null:
			out[k] *= random_events.province_mult(p, k)
		if k == "mana" and has_modifier("magic_storm"):
			out[k] *= 2.0
	return out


func upkeep(f: int) -> Dictionary:
	var out := {}
	for a in armies:
		if a["faction"] != f:
			continue
		for kind: String in a["units"]:
			var u: Dictionary = GameData.unit(kind).get("upkeep", {})
			for k: String in u:
				out[k] = out.get(k, 0.0) + float(u[k]) * int(a["units"][kind])
	return out


## Net change per turn (yields − upkeep); AI income is scaled by difficulty.
func income(f: int) -> Dictionary:
	var out := {}
	for k in RESOURCES:
		out[k] = 0.0
	for p in map.province_count:
		if owner[p] == f:
			var y := province_yield(p)
			for k: String in y:
				out[k] += y[k]
	if random_events != null:
		for k: String in out:
			out[k] *= random_events.faction_mult(f, k)
	if not factions[f]["player"]:
		var mult: float = [0.8, 1.0, 1.25][clampi(int(config.get("difficulty", 1)), 0, 2)]
		for k: String in out:
			out[k] *= mult
	if diplomacy != null:
		out["gold"] += diplomacy.trade_income(f)
	var up := upkeep(f)
	for k: String in up:
		out[k] -= up[k]
	return out


func can_afford(f: int, cost: Dictionary) -> bool:
	var res: Dictionary = factions[f]["res"]
	for k: String in cost:
		if float(res.get(k, 0)) < float(cost[k]):
			return false
	return true


func _pay(f: int, cost: Dictionary) -> void:
	var res: Dictionary = factions[f]["res"]
	for k: String in cost:
		res[k] = float(res.get(k, 0)) - float(cost[k])


## Building slots: a capital has room for every building, other provinces level + 1.
func slots(p: int) -> int:
	if is_capital(p):
		return GameData.table("buildings").size()
	return level[p] + 1


func is_capital(p: int) -> bool:
	return owner[p] >= 0 and int(factions[owner[p]]["capital"]) == p


func build_options(p: int) -> Array[String]:
	var out: Array[String] = []
	if (buildings[p] as Array).size() >= slots(p):
		return out
	for b: String in GameData.table("buildings"):
		if not (buildings[p] as Array).has(b):
			out.append(b)
	return out


func build(f: int, p: int, b: String) -> bool:
	var cost: Dictionary = GameData.building(b).get("cost", {})
	if owner[p] != f or not build_options(p).has(b) or not can_afford(f, cost):
		return false
	_pay(f, cost)
	(buildings[p] as Array).append(b)
	return true


func upgrade_cost(p: int) -> Dictionary:
	return {"gold": 150 * level[p], "wood": 60 * level[p], "stone": 60 * level[p]}


func upgrade(f: int, p: int) -> bool:
	if owner[p] != f or level[p] >= MAX_LEVEL or not can_afford(f, upgrade_cost(p)):
		return false
	_pay(f, upgrade_cost(p))
	level[p] += 1
	return true


func recruit_cost(kind: String, count: int) -> Dictionary:
	var out := {}
	var c: Dictionary = GameData.unit(kind).get("cost", {})
	for k: String in c:
		out[k] = float(c[k]) * count
	return out


## Unit types faction f can raise (its race's list, cheapest first, each followed by its elite version).
func roster(f: int) -> Array[String]:
	var out: Array[String] = []
	for k: String in GameData.table("races").get(factions[f]["race"], {}).get("units", []):
		out.append(k)
		var elite := String(GameData.unit(k).get("upgrade", ""))
		if elite != "":
			out.append(elite)
	return out


# ------------------------------------------------------------------ building upgrades and elite units

func can_upgrade_building(p: int, b: String) -> bool:
	return (buildings[p] as Array).has(b) and not (upgraded[p] as Array).has(b) \
			and not GameData.building(b).get("upgrade_cost", {}).is_empty()


func upgrade_building(f: int, p: int, b: String) -> bool:
	var cost: Dictionary = GameData.building(b).get("upgrade_cost", {})
	if owner[p] != f or not can_upgrade_building(p, b) or not can_afford(f, cost):
		return false
	_pay(f, cost)
	(upgraded[p] as Array).append(b)
	return true


func is_upgraded(p: int, b: String) -> bool:
	return (upgraded[p] as Array).has(b)


## What upgrading n soldiers of `kind` to its elite version costs: the difference in price.
func unit_upgrade_cost(kind: String, n: int) -> Dictionary:
	var elite := String(GameData.unit(kind).get("upgrade", ""))
	var out := {}
	if elite == "":
		return out
	var a: Dictionary = GameData.unit(kind).get("cost", {})
	var b: Dictionary = GameData.unit(elite).get("cost", {})
	for k: String in b:
		var diff := (float(b[k]) - float(a.get(k, 0))) * n
		if diff > 0.0:
			out[k] = diff
	return out


## Upgrades n soldiers of `kind` in army `army_id` (in a province of f where the elite can be raised).
func upgrade_units(army_id: int, kind: String, n: int) -> bool:
	var a := army_by_id(army_id)
	var elite := String(GameData.unit(kind).get("upgrade", ""))
	if a.is_empty() or elite == "" or n <= 0:
		return false
	var f: int = a["faction"]
	var p: int = a["province"]
	n = mini(n, int(a["units"].get(kind, 0)))
	var cost := unit_upgrade_cost(kind, n)
	if n <= 0 or owner[p] != f or not recruit_missing(p, elite).is_empty() or not can_afford(f, cost):
		return false
	_pay(f, cost)
	a["units"][kind] = int(a["units"][kind]) - n
	if int(a["units"][kind]) == 0:
		a["units"].erase(kind)
	a["units"][elite] = int(a["units"].get(elite, 0)) + n
	return true


## What province p still lacks to raise `kind`: [missing building keys..., "level:N"]; empty = can recruit.
func recruit_missing(p: int, kind: String) -> Array[String]:
	var out: Array[String] = []
	var req: Dictionary = GameData.unit(kind).get("requires", {})
	for b: String in req.get("buildings", []):
		if not (buildings[p] as Array).has(b):
			out.append(b)
	for b: String in req.get("upgraded", []):
		if not (upgraded[p] as Array).has(b):
			out.append("upgraded:" + b)
	if level[p] < int(req.get("level", 1)):
		out.append("level:%d" % int(req.get("level", 1)))
	return out


func can_recruit(p: int, kind: String = "") -> bool:
	if owner[p] < 0:
		return false
	if kind == "":
		return roster(owner[p]).any(func(k: String) -> bool: return recruit_missing(p, k).is_empty())
	return roster(owner[p]).has(kind) and recruit_missing(p, kind).is_empty()


func recruit(f: int, p: int, kind: String, count: int = RECRUIT_BATCH) -> bool:
	var cost := recruit_cost(kind, count)
	if owner[p] != f or not can_recruit(p, kind) or not can_afford(f, cost):
		return false
	_pay(f, cost)
	var a := army_of(f, p)
	if a.is_empty():
		_add_army(f, p, {kind: count})
		armies[armies.size() - 1]["mp"] = 0   # fresh recruits march next turn
	else:
		a["units"][kind] = int(a["units"].get(kind, 0)) + count
	return true


# ------------------------------------------------------------------ armies

func _add_army(f: int, p: int, units: Dictionary) -> Dictionary:
	var a := {"id": next_army_id, "faction": f, "province": p, "units": units.duplicate(), "mp": MOVE_POINTS, "path": []}
	next_army_id += 1
	armies.append(a)
	return a


func army_by_id(id: int) -> Dictionary:
	for a in armies:
		if a["id"] == id:
			return a
	return {}


func army_of(f: int, p: int) -> Dictionary:
	for a in armies:
		if a["faction"] == f and a["province"] == p:
			return a
	return {}


func armies_in(p: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for a in armies:
		if a["province"] == p:
			out.append(a)
	return out


## Who defends a province against faction `f`: armies of other factions there, else the garrison/militia.
func defenders(p: int, f: int) -> Dictionary:
	var units := {}
	for a in armies_in(p):
		if a["faction"] != f and (diplomacy == null or diplomacy.at_war(f, a["faction"])):
			for k: String in a["units"]:
				units[k] = int(units.get(k, 0)) + int(a["units"][k])
	if units.is_empty():
		if owner[p] == -1:
			units = garrison_units(garrison[p])
		elif owner[p] != f:
			units = {"knight": 4 * level[p]}   # militia
	return units


## Free lands are held by militia: peasants and archers worth `strength` knights.
static func garrison_units(strength: int) -> Dictionary:
	if strength <= 0:
		return {}
	return {"peasant": int(ceil(strength * 1.5)), "archer": int(ceil(strength * 0.5))}


func defense_bonus(p: int) -> float:
	return float(GameData.building("walls").get("defense", 0.3)) if (buildings[p] as Array).has("walls") else 0.0


## Movement points to enter `to` from `from`: the terrain's "move" cost, +1 across a sea route.
func step_cost(from: int, to: int) -> int:
	var c := int(GameData.terrain(map.terrain[to]).get("move", 1))
	return c + (1 if map.is_sea_route(from, to) else 0)


## f may attack p: free land, or a province / armies of factions f is at war with.
func can_attack(f: int, p: int) -> bool:
	if owner[p] >= 0 and owner[p] != f and not diplomacy.at_war(f, owner[p]):
		return false
	for a in armies_in(p):
		if a["faction"] != f and not diplomacy.at_war(f, a["faction"]):
			return false
	return owner[p] != f or not defenders(p, f).is_empty()


## f can walk into p without a fight: it owns p and no other faction's army stands there.
func is_friendly(f: int, p: int) -> bool:
	return owner[p] == f and defenders(p, f).is_empty()


## Cheapest route for faction f from `from` to `to`. It runs through f's own provinces; only the last step may
## enter a foreign one (that step is a battle). Returns the provinces after `from`, empty if unreachable.
func find_path(f: int, from: int, to: int) -> PackedInt32Array:
	var dist := {from: 0}
	var prev := {}
	var open: Array[int] = [from]
	while not open.is_empty():
		var best := 0
		for i in open.size():
			if dist[open[i]] < dist[open[best]]:
				best = i
		var u: int = open[best]
		open.remove_at(best)
		if u == to:
			break
		if u != from and not is_friendly(f, u):
			continue   # a battle ends the march: no passing through
		for v in map.neighbors[u]:
			if not is_friendly(f, v) and not can_attack(f, v):
				continue   # at peace with its owner: no way through or into it
			var d: int = dist[u] + step_cost(u, v)
			if not dist.has(v) or d < dist[v]:
				dist[v] = d
				prev[v] = u
				if not open.has(v):
					open.append(v)
	if not prev.has(to):
		return PackedInt32Array()
	var path: PackedInt32Array = []
	var p := to
	while p != from:
		path.insert(0, p)
		p = prev[p]
	return path


## Provinces the army can reach this turn with its points (province -> points used).
func reachable(army: Dictionary) -> Dictionary:
	var f: int = army["faction"]
	var start: int = army["province"]
	var mp: int = army["mp"]
	var dist := {start: 0}
	var open: Array[int] = [start]
	while not open.is_empty():
		var u: int = open.pop_back()
		if u != start and not is_friendly(f, u):
			continue
		for v in map.neighbors[u]:
			if not is_friendly(f, v) and not can_attack(f, v):
				continue
			var d: int = dist[u] + step_cost(u, v)
			if d <= mp and (not dist.has(v) or d < dist[v]):
				dist[v] = d
				open.append(v)
	dist.erase(start)
	return dist


## For each step of `path`: in which turn the army gets there (0 = this turn).
func path_turns(army: Dictionary, path: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = []
	var left: int = army["mp"]
	var turn := 0
	var from: int = army["province"]
	for p in path:
		var cost := step_cost(from, p)
		if cost > left:
			turn += 1
			left = MOVE_POINTS
		left -= cost
		out.append(turn)
		from = p
	return out


func can_move(army: Dictionary, target: int) -> bool:
	return not army.is_empty() and map.are_neighbors(army["province"], target) \
			and int(army["mp"]) >= step_cost(army["province"], target) \
			and (is_friendly(army["faction"], target) or can_attack(army["faction"], target))


## Gives an army a route and marches it as far as it can this turn (the rest continues next turns).
func order(army_id: int, path: PackedInt32Array) -> Dictionary:
	var a := army_by_id(army_id)
	if a.is_empty():
		return {}
	a["path"] = Array(path)
	return advance(army_id)


## Marches along the army's route through friendly provinces. Stops when out of points, at the end, or in
## front of a foreign province: then "battle" is that province (if the army has the points to attack it).
## Returns {moved: [provinces walked], battle: province or -1, army: id}.
func advance(army_id: int) -> Dictionary:
	var a := army_by_id(army_id)
	var walked: Array[int] = []
	var battle := -1
	while not a.is_empty() and not (a["path"] as Array).is_empty():
		var nxt: int = a["path"][0]
		var cost := step_cost(a["province"], nxt)
		if int(a["mp"]) < cost:
			break
		if not is_friendly(a["faction"], nxt):
			battle = nxt
			break
		a["mp"] = int(a["mp"]) - cost
		(a["path"] as Array).pop_front()
		walked.append(nxt)
		a = _enter(a, nxt)
	return {"moved": walked, "battle": battle, "army": a.get("id", army_id)}


## One step (AI, tests): walk into a friendly neighbour, or attack a foreign one (auto-resolved).
func move_army(army_id: int, target: int) -> Dictionary:
	var a := army_by_id(army_id)
	if not can_move(a, target):
		return {}
	if is_friendly(a["faction"], target):
		a["mp"] = int(a["mp"]) - step_cost(a["province"], target)
		a["path"] = []
		_enter(a, target)
		return {"type": "move", "province": target}
	return attack(army_id, target)


## Attacks a neighbouring foreign province. `outcome` comes from a watched battle
## ({attacker_won, attacker_left, defender_left}); empty = auto-resolve. Attacking uses up the army's turn.
## Returns {type: "battle", won, province, attacker, defender, attacker_lost, defender_lost}.
func attack(army_id: int, target: int, outcome: Dictionary = {}) -> Dictionary:
	var a := army_by_id(army_id)
	if a.is_empty():
		return {}
	var queued := int(a.get("queued_attack", -1)) == target and map.are_neighbors(a["province"], target)
	if not can_move(a, target) and not queued:
		return {}
	a.erase("queued_attack")
	var f: int = a["faction"]
	var def_units := defenders(target, f)
	var def_faction := owner[target]
	var r := outcome if not outcome.is_empty() else AutoBattle.resolve(a["units"], def_units, defense_bonus(target), rng)
	a["mp"] = 0
	a["path"] = []
	var result := {"type": "battle", "won": r["attacker_won"], "province": target, "attacker": f,
			"defender": def_faction, "attacker_lost": AutoBattle.count(a["units"]) - AutoBattle.count(r["attacker_left"]),
			"defender_lost": AutoBattle.count(def_units) - AutoBattle.count(r["defender_left"])}
	if r["attacker_won"]:
		var escaped: Dictionary = r.get("defender_left", {}) if r.get("defender_escape", false) else {}
		for other in armies_in(target):
			if other["faction"] != f:
				armies.erase(other)
		if not escaped.is_empty() and def_faction >= 0:
			# a defender who retreated from the battle: the survivors flee to a neighbouring friendly province
			for q in map.neighbors[target]:
				if is_friendly(def_faction, q):
					var fled := _add_army(def_faction, q, escaped)
					fled["mp"] = 0
					result["escaped_to"] = q
					break
		garrison[target] = 0
		a["units"] = r["attacker_left"]
		if AutoBattle.count(a["units"]) == 0:
			armies.erase(a)   # a pyrrhic victory: nobody left to hold the province
		else:
			owner[target] = f
			_enter(a, target)
	else:
		a["units"] = r["attacker_left"]
		if AutoBattle.count(a["units"]) == 0:
			armies.erase(a)
		var others := armies_in(target).filter(func(o: Dictionary) -> bool: return o["faction"] != f)
		if others.is_empty():
			if owner[target] == -1:
				garrison[target] = int(round(AutoBattle.power(r["defender_left"]) / GameData.unit_power("knight")))
		else:
			(others[0] as Dictionary)["units"] = r["defender_left"]   # the survivors gather in one army
			for i in range(1, others.size()):
				armies.erase(others[i])
	_update_alive()
	return result


## Puts the army into `target` (an AI army merges with its faction's army there). Returns the army that is there.
func _enter(a: Dictionary, target: int) -> Dictionary:
	var there := army_of(a["faction"], target)
	# AI armies merge on arrival; the player's stay separate (they split and merge them by hand)
	if a["faction"] != 0 and not there.is_empty() and there["id"] != a["id"]:
		for k: String in a["units"]:
			there["units"][k] = int(there["units"].get(k, 0)) + int(a["units"][k])
		there["mp"] = mini(int(there["mp"]), int(a["mp"]))
		armies.erase(a)
		return there
	a["province"] = target
	return a


func _update_alive() -> void:
	var alive_count := 0
	var last := -1
	for fac in factions:
		var f: int = fac["id"]
		var has_land := owner.has(f)
		var has_army := armies.any(func(a: Dictionary) -> bool: return a["faction"] == f)
		fac["alive"] = has_land or has_army
		if fac["alive"]:
			alive_count += 1
			last = f
	if alive_count == 1:
		winner = last


# ------------------------------------------------------------------ turns

## Ends the turn in one go (AI, tests): AI attacks on the player are auto-resolved.
func end_turn() -> Array[Dictionary]:
	var events := begin_end_turn()
	while not pending_defenses.is_empty():
		var d: Dictionary = pending_defenses.pop_front()
		var r := attack(d["army"], d["province"])
		if not r.is_empty():
			events.append(r)
	for p in pending_proposals:
		diplomacy.refuse_offer(p)
	pending_proposals.clear()
	answer_events_automatically()
	events.append_array(finish_end_turn())
	return events


## First half of the turn end: the AI factions act. Their attacks on the player's provinces or armies are
## not resolved but queued in `pending_defenses` for the player (fight it or auto-resolve, then finish_end_turn).
func begin_end_turn() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	ending_turn = true
	events.append_array(diplomacy.ai_turn(pending_proposals))
	for fac in factions:
		if not fac["player"] and fac["alive"] and winner == -1:
			events.append_array(CampaignAI.play(self, fac["id"]))
	return events


## Does a battle in p involve the player (their province or an army of theirs there)?
func involves_player(p: int) -> bool:
	return owner[p] == 0 or armies_in(p).any(func(a: Dictionary) -> bool: return a["faction"] == 0)


func queue_defense(army_id: int, p: int) -> void:
	pending_defenses.append({"army": army_id, "province": p})
	var a := army_by_id(army_id)
	a["mp"] = 0   # the attack is its move this turn
	a["path"] = []
	a["queued_attack"] = p


## Is a queued attack still possible (the attacker alive and next to the province)?
func defense_valid(d: Dictionary) -> bool:
	var a := army_by_id(d["army"])
	return not a.is_empty() and map.are_neighbors(a["province"], d["province"]) and not is_friendly(a["faction"], d["province"])


## Second half: income, upkeep, new turn, the player's standing orders, victory.
func finish_end_turn() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	ending_turn = false
	pending_defenses.clear()
	for fac in factions:
		if not fac["alive"]:
			continue
		var inc := income(fac["id"])
		var res: Dictionary = fac["res"]
		for k: String in inc:
			res[k] = maxf(float(res.get(k, 0)) + inc[k], 0.0)
		if float(res["food"]) <= 0.0 and inc["food"] < 0.0:
			_desert(fac["id"])
			if fac["player"]:
				events.append({"type": "starving"})
	random_events.tick()
	for a in armies:
		a["mp"] = MOVE_POINTS
	turn += 1
	# the player's standing orders continue: march through own land, stop at the border to ask
	for a in armies.duplicate():
		if a["faction"] == 0 and armies.has(a) and not (a["path"] as Array).is_empty():
			var r := advance(a["id"])
			if r["battle"] >= 0:
				events.append({"type": "army_waiting", "army": r["army"], "province": r["battle"]})
	_update_alive()
	if winner == -1:
		random_events.roll()   # the player's wait in events.pending for an answer
	if winner != -1:
		events.append({"type": "victory" if winner == 0 else "defeat"})
	elif not factions[0]["alive"]:
		events.append({"type": "defeat"})
	return events


## The player's unanswered events get an answer (end_turn for tests and the AI-only flow): the first choice
## that can be paid.
func answer_events_automatically() -> void:
	for ev in random_events.pending:
		for i in random_events.choices(ev).size():
			if random_events.choose(ev, i):
				break
	random_events.pending.clear()


# ------------------------------------------------------------------ splitting and merging

## Moves `units` ({kind: n}) out of an army into a new army in the same province. Returns the new army's id
## (or -1 when nothing would be left behind or nothing moves).
func split_army(army_id: int, units: Dictionary) -> int:
	var a := army_by_id(army_id)
	if a.is_empty():
		return -1
	var moved := {}
	for k: String in units:
		var n := clampi(int(units[k]), 0, int(a["units"].get(k, 0)))
		if n > 0:
			moved[k] = n
	var total_moved := AutoBattle.count(moved)
	if total_moved == 0 or total_moved >= AutoBattle.count(a["units"]):
		return -1
	for k: String in moved:
		a["units"][k] = int(a["units"][k]) - int(moved[k])
		if int(a["units"][k]) == 0:
			a["units"].erase(k)
	var b := _add_army(a["faction"], a["province"], moved)
	b["mp"] = a["mp"]
	return b["id"]


## Joins army b into army a (same faction and province). The joined army keeps the lower movement points.
func merge_armies(a_id: int, b_id: int) -> bool:
	var a := army_by_id(a_id)
	var b := army_by_id(b_id)
	if a.is_empty() or b.is_empty() or a_id == b_id or a["faction"] != b["faction"] or a["province"] != b["province"]:
		return false
	for k: String in b["units"]:
		a["units"][k] = int(a["units"].get(k, 0)) + int(b["units"][k])
	a["mp"] = mini(int(a["mp"]), int(b["mp"]))
	armies.erase(b)
	return true


## No food: every army of the faction loses a tenth of its soldiers.
func _desert(f: int) -> void:
	for a in armies.duplicate():
		if a["faction"] != f:
			continue
		for k: String in a["units"]:
			a["units"][k] = int(floor(int(a["units"][k]) * 0.9))
		if AutoBattle.count(a["units"]) == 0:
			armies.erase(a)


## Provinces faction f can see: its own, those with its armies, and their neighbours.
func visible_to(f: int) -> PackedByteArray:
	var vis := PackedByteArray()
	vis.resize(map.province_count)
	var seen: Array[int] = []
	var friends := func(g: int) -> bool: return g == f or (g >= 0 and diplomacy != null and diplomacy.allied(f, g))
	for p in map.province_count:
		if friends.call(owner[p]):
			seen.append(p)
	for a in armies:
		if friends.call(a["faction"]):
			seen.append(a["province"])
	for p in seen:
		vis[p] = 1
		for q in map.neighbors[p]:
			vis[q] = 1
	return vis


# ------------------------------------------------------------------ save / load

func to_dict() -> Dictionary:
	return {"version": 2, "config": config, "turn": turn, "factions": factions, "owner": Array(owner),
			"level": Array(level), "buildings": buildings, "upgraded": upgraded, "garrison": Array(garrison), "armies": armies,
			"next_army_id": next_army_id, "rng_state": str(rng.state), "winner": winner,
			"pending_defenses": pending_defenses, "ending_turn": ending_turn,
			"diplomacy": diplomacy.to_dict(), "pending_proposals": pending_proposals, "events": random_events.to_dict()}


static func from_dict(d: Dictionary) -> Campaign:
	var c := Campaign.new()
	c.config = d["config"]
	c.map = MapGenerator.generate(c.config)
	c.turn = int(d["turn"])
	for fac: Dictionary in d["factions"]:
		fac["id"] = int(fac["id"])
		fac["capital"] = int(fac["capital"])
		c.factions.append(fac)
	c.owner = PackedInt32Array(d["owner"])
	c.level = PackedInt32Array(d["level"])
	c.buildings = d["buildings"]
	c.upgraded = d.get("upgraded", [])
	if c.upgraded.size() != c.buildings.size():   # saves from before building upgrades
		c.upgraded = []
		for p in c.buildings.size():
			c.upgraded.append([])
	c.garrison = PackedInt32Array(d["garrison"])
	for a: Dictionary in d["armies"]:
		a["id"] = int(a["id"])
		a["faction"] = int(a["faction"])
		a["province"] = int(a["province"])
		a["mp"] = int(a.get("mp", a.get("moves", 1) * MOVE_POINTS))
		a.erase("moves")
		var path: Array = []
		for p in a.get("path", []):
			path.append(int(p))
		a["path"] = path
		for k: String in a["units"]:
			a["units"][k] = int(a["units"][k])
		c.armies.append(a)
	c.next_army_id = int(d["next_army_id"])
	c.rng.state = int(d["rng_state"])
	c.winner = int(d.get("winner", -1))
	c.ending_turn = bool(d.get("ending_turn", false))
	c.diplomacy = Diplomacy.new(c)
	if d.has("diplomacy"):
		c.diplomacy.from_dict(d["diplomacy"])
	else:
		c.diplomacy.setup(Diplomacy.WAR)   # saves from before diplomacy: everybody was at war
	for pp: Dictionary in d.get("pending_proposals", []):
		c.pending_proposals.append({"from": int(pp["from"]), "kind": String(pp["kind"])})
	c.random_events = CampaignEvents.new(c)
	c.random_events.from_dict(d.get("events", {}))
	for pd: Dictionary in d.get("pending_defenses", []):
		c.pending_defenses.append({"army": int(pd["army"]), "province": int(pd["province"])})
	return c
