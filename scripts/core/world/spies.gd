class_name Spies
extends RefCounted
## Spies (tech "Espionage" -> unlock "spies", docs/game-design.md "Etap 4"): agents recruited in a city, hidden
## from other kingdoms. A spy sees the province it stands in and around it; in a foreign (not allied) province it
## can sabotage (burn a building or the road), steal gold or steal science. Each action may fail and may get the
## spy caught (a watchtower there makes that likelier). Rules: data/campaign.json -> spy.

const ACTIONS: PackedStringArray = ["sabotage", "steal_gold", "steal_science"]

var c: Campaign
var spies: Array[Dictionary] = []   # {id, faction, province, mp, rest}
var next_id: int = 1


func _init(campaign: Campaign) -> void:
	c = campaign


func rules() -> Dictionary:
	return GameData.table("campaign")["spy"]


func unlocked(f: int) -> bool:
	return c.research != null and c.research.unlocked(f, "spies")


func of_faction(f: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in spies:
		if int(s["faction"]) == f:
			out.append(s)
	return out


func by_id(id: int) -> Dictionary:
	for s in spies:
		if int(s["id"]) == id:
			return s
	return {}


func in_province(f: int, p: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in spies:
		if int(s["faction"]) == f and int(s["province"]) == p:
			out.append(s)
	return out


func cost(f: int) -> Dictionary:
	var out: Dictionary = (rules()["cost"] as Dictionary).duplicate()
	var cut := c._tech_cut(f, "recruit_gold")
	for k: String in out:
		out[k] = roundi(float(out[k]) * cut)
	return out


func can_recruit(f: int, p: int) -> bool:
	return unlocked(f) and c.owner[p] == f and (c.is_capital(p) or c.level[p] >= 2) \
			and of_faction(f).size() < int(rules()["max"])


## A new spy in p; it sets out next turn.
func recruit(f: int, p: int) -> Dictionary:
	var price := cost(f)
	if not can_recruit(f, p) or not c.can_afford(f, price):
		return {}
	c._pay(f, price)
	var s := {"id": next_id, "faction": f, "province": p, "mp": 0, "rest": 0}
	next_id += 1
	spies.append(s)
	return s


## Provinces the spy reaches this turn -> steps (any land, any owner: spies slip through).
func reachable(s: Dictionary) -> Dictionary:
	var dist := {int(s["province"]): 0}
	var frontier: Array[int] = [int(s["province"])]
	for step in int(s["mp"]):
		var nxt: Array[int] = []
		for u in frontier:
			for v in c.map.neighbors[u]:
				if not dist.has(v):
					dist[v] = step + 1
					nxt.append(v)
		frontier = nxt
	dist.erase(int(s["province"]))
	return dist


func move(id: int, target: int) -> bool:
	var s := by_id(id)
	if s.is_empty():
		return false
	var r := reachable(s)
	if not r.has(target):
		return false
	s["mp"] = int(s["mp"]) - int(r[target])
	s["province"] = target
	return true


## Province p's owner the spy of f may act against: a kingdom, not f, not an ally.
func victim(f: int, p: int) -> int:
	var g := c.owner[p]
	if g < 0 or g == f or (c.diplomacy != null and c.diplomacy.allied(f, g)):
		return -1
	return g


## Actions the spy can do now (ready, has moves left, in a target's province).
func actions(s: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var p := int(s["province"])
	if int(s["rest"]) > 0 or int(s["mp"]) <= 0 or victim(int(s["faction"]), p) < 0:
		return out
	if not (c.buildings[p] as Array).is_empty() or c.roads[p] != 0:
		out.append("sabotage")
	out.append("steal_gold")
	out.append("steal_science")
	return out


## Chance that the spy is caught doing `action` in p.
func detect_chance(action: String, p: int) -> float:
	var d := float(rules()["actions"][action]["detect"])
	if (c.buildings[p] as Array).has("watchtower"):
		d += float(rules()["tower_detect"])
	return clampf(d, 0.0, 0.95)


func success_chance(action: String) -> float:
	return float(rules()["actions"][action]["success"])


## Does it. Result: {type: "spy", faction, victim, province, action, success, caught, building, gold, science,
## techs: [learned keys]} or {} when not possible.
func act(id: int, action: String) -> Dictionary:
	var s := by_id(id)
	if s.is_empty() or not actions(s).has(action):
		return {}
	var f := int(s["faction"])
	var p := int(s["province"])
	var g := victim(f, p)
	var out := {"type": "spy", "faction": f, "victim": g, "province": p, "action": action, "success": false,
			"caught": false, "building": "", "gold": 0, "science": 0, "techs": []}
	if c.rng.randf() < success_chance(action):
		out["success"] = true
		match action:
			"sabotage":
				var bs: Array = c.buildings[p]
				if not bs.is_empty():
					var b: String = bs[c.rng.randi_range(0, bs.size() - 1)]
					bs.erase(b)
					(c.upgraded[p] as Array).erase(b)
					out["building"] = b
				else:
					c.roads[p] = 0
					out["building"] = "road"
			"steal_gold":
				var a: Dictionary = rules()["actions"]["steal_gold"]
				var stock := float(c.factions[g]["res"].get("gold", 0.0))
				var take := minf(clampf(stock * float(a["share"]), float(a["min"]), float(a["max"])), stock)
				c.factions[g]["res"]["gold"] = stock - take
				c.factions[f]["res"]["gold"] = float(c.factions[f]["res"].get("gold", 0.0)) + take
				out["gold"] = int(take)
			"steal_science":
				var pts := maxf(c.research.science(g), 1.0) * float(rules()["actions"]["steal_science"]["turns"])
				out["science"] = int(pts)
				out["techs"] = c.research.add_points(f, pts)
	if c.rng.randf() < detect_chance(action, p):
		out["caught"] = true
		spies.erase(s)
		if c.diplomacy != null:
			c.diplomacy.remember(g, f, float(rules()["caught_memory"]))
	else:
		s["mp"] = 0
		s["rest"] = int(rules()["cooldown"])
	return out


## Start of a turn: moves back, rest counts down.
func tick() -> void:
	for s in spies:
		s["mp"] = int(rules()["moves"])
		s["rest"] = maxi(int(s["rest"]) - 1, 0)


## Provinces f's spies see (with their rings).
func reveal(f: int, vis: PackedByteArray) -> void:
	for s in spies:
		if int(s["faction"]) == f:
			c.reveal_rings(vis, int(s["province"]), int(rules()["sight"]))


func to_dict() -> Dictionary:
	return {"spies": spies, "next_id": next_id}


func from_dict(d: Dictionary) -> void:
	spies.clear()
	for s: Dictionary in d.get("spies", []):
		spies.append({"id": int(s["id"]), "faction": int(s["faction"]), "province": int(s["province"]),
				"mp": int(s["mp"]), "rest": int(s["rest"])})
	next_id = int(d.get("next_id", 1))
