class_name Caravans
extends RefCounted
## Trade routes (tech "Trade routes" -> unlock "caravans", docs/game-design.md "Etap 4"): a city with a market
## sends one caravan to another own or allied city. Gold per turn grows with the distance, both cities' levels and
## the roads on the way. An enemy (at war) army or land on the way stops the trade while it is there.
## Rules: data/campaign.json -> caravan.

var c: Campaign
var routes: Array[Dictionary] = []   # {faction, from, to}


func _init(campaign: Campaign) -> void:
	c = campaign


func rules() -> Dictionary:
	return GameData.table("campaign")["caravan"]


func unlocked(f: int) -> bool:
	return c.research != null and c.research.unlocked(f, "caravans")


func route_from(p: int) -> Dictionary:
	for r in routes:
		if int(r["from"]) == p:
			return r
	return {}


func of_faction(f: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in routes:
		if int(r["faction"]) == f:
			out.append(r)
	return out


func cost(f: int) -> Dictionary:
	var out: Dictionary = (rules()["cost"] as Dictionary).duplicate()
	var cut := c._tech_cut(f, "build_cost")
	for k: String in out:
		out[k] = roundi(float(out[k]) * cut)
	return out


## Province p can send a caravan of f: f's city with a market, no caravan from it yet.
func can_send(f: int, p: int) -> bool:
	return unlocked(f) and c.owner[p] == f and (c.buildings[p] as Array).has("market") and route_from(p).is_empty()


## A trade city: a capital or a province of level >= min_level.
func is_city(p: int) -> bool:
	return c.is_capital(p) or c.level[p] >= int(rules()["min_level"])


func _partner(f: int, g: int) -> bool:
	return g == f or (g >= 0 and c.diplomacy != null and c.diplomacy.allied(f, g))


func _hostile(f: int, g: int) -> bool:
	return g >= 0 and g != f and c.diplomacy != null and c.diplomacy.at_war(f, g)


## Shortest land way (in steps) from `from` to `to` that avoids land of f's enemies. Provinces after `from`.
func way(f: int, from: int, to: int) -> PackedInt32Array:
	var prev := {from: -1}
	var queue: Array[int] = [from]
	var head := 0
	while head < queue.size():
		var u: int = queue[head]
		head += 1
		if u == to:
			break
		for v in c.map.neighbors[u]:
			if prev.has(v) or _hostile(f, c.owner[v]):
				continue
			prev[v] = u
			queue.append(v)
	if not prev.has(to) or from == to:
		return PackedInt32Array()
	var out := PackedInt32Array()
	var p := to
	while p != from:
		out.insert(0, p)
		p = int(prev[p])
	return out


## Where a caravan from p (of f) may go: other own / allied cities within max_steps.
func targets(f: int, p: int) -> Array[int]:
	var out: Array[int] = []
	for q in c.map.province_count:
		if q == p or not _partner(f, c.owner[q]) or not is_city(q):
			continue
		var w := way(f, p, q)
		if not w.is_empty() and w.size() <= int(rules()["max_steps"]):
			out.append(q)
	return out


## Gold per turn a route would bring now (0 when blocked).
func value(f: int, from: int, to: int) -> float:
	var w := way(f, from, to)
	if w.is_empty() or blocked_way(f, from, w):
		return 0.0
	var r := rules()
	var roads := 0
	for p in w:
		if c.has_road(p):
			roads += 1
	var v := float(r["base"]) + float(r["per_step"]) * w.size() + float(r["per_level"]) * (c.level[from] + c.level[to]) \
			+ float(r["road_bonus"]) * roads
	if c.owner[to] != f:
		v *= float(r["ally_mult"])
	return v


## An army of f's enemies, or invaders, on the way.
func blocked_way(f: int, from: int, w: PackedInt32Array) -> bool:
	var all := Array(w)
	all.append(from)
	for p: int in all:
		if c.invaders.has(p):
			return true
		for a in c.armies_in(p):
			if _hostile(f, int(a["faction"])):
				return true
	return false


func blocked(r: Dictionary) -> bool:
	return value(int(r["faction"]), int(r["from"]), int(r["to"])) <= 0.0


func open(f: int, from: int, to: int) -> bool:
	var price := cost(f)
	if not can_send(f, from) or not targets(f, from).has(to) or not c.can_afford(f, price):
		return false
	c._pay(f, price)
	routes.append({"faction": f, "from": from, "to": to})
	return true


func close(from: int) -> void:
	var r := route_from(from)
	if not r.is_empty():
		routes.erase(r)


## Gold per turn from all of f's caravans.
func income(f: int) -> float:
	var g := 0.0
	for r in routes:
		if int(r["faction"]) == f:
			g += value(f, int(r["from"]), int(r["to"]))
	return g


## Routes whose cities changed hands, lost the market or fell out of alliance end.
func tick() -> void:
	for r in routes.duplicate():
		var f := int(r["faction"])
		if c.owner[int(r["from"])] != f or not (c.buildings[int(r["from"])] as Array).has("market") \
				or not _partner(f, c.owner[int(r["to"])]):
			routes.erase(r)


func to_dict() -> Dictionary:
	return {"routes": routes}


func from_dict(d: Dictionary) -> void:
	routes.clear()
	for r: Dictionary in d.get("routes", []):
		routes.append({"faction": int(r["faction"]), "from": int(r["from"]), "to": int(r["to"])})
