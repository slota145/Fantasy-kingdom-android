class_name CampaignEvents
extends RefCounted
## Random events (data/events.json): at the start of a turn a faction may get one. The player answers theirs
## (`pending`, shown by the map screen); the AI picks a choice at once. Effects are resources, units, opinion,
## province changes, and timed yield multipliers (`mods`) that the economy reads.

const CHANCE := [0.0, 0.12, 0.25, 0.4]   # per faction per turn, by the "events" setting (off, rare, normal, often)
const DEFAULT_FREQUENCY := 2

var c: Campaign
## The player's events waiting for an answer: [{key, faction, province, other, building, scale}]
var pending: Array[Dictionary] = []
## Timed yield multipliers: [{faction, province (-1 = whole faction), res ("all" or a key), mult, turns, key}]
var mods: Array[Dictionary] = []


func _init(campaign: Campaign) -> void:
	c = campaign


func frequency() -> int:
	return clampi(int(c.config.get("events", DEFAULT_FREQUENCY)), 0, CHANCE.size() - 1)


# ------------------------------------------------------------------ rolling

## Start of a turn: every living faction may get an event (the player's wait in `pending`).
func roll() -> Array[Dictionary]:
	var happened: Array[Dictionary] = []
	var chance: float = CHANCE[frequency()]
	if chance <= 0.0:
		return happened
	for fac in c.factions:
		if not fac["alive"] or c.rng.randf() >= chance:
			continue
		var ev := make_event(fac["id"])
		if ev.is_empty():
			continue
		if fac["player"]:
			pending.append(ev)
		else:
			var options: Array[int] = []
			for i in choices(ev).size():
				if can_choose(ev, i):
					options.append(i)
			if not options.is_empty():
				choose(ev, options[c.rng.randi() % options.size()])
		happened.append(ev)
	return happened


## A random event that fits faction f now ({} if none does). `key` forces one (tests).
func make_event(f: int, key: String = "") -> Dictionary:
	var table := GameData.table("events")
	var fitting: Array[Dictionary] = []
	var total := 0.0
	for k: String in table:
		if key != "" and k != key:
			continue
		var d: Dictionary = table[k]
		if key == "" and c.turn < int(d.get("min_turn", 1)):
			continue
		var ev := _fit(f, k, d.get("needs", []))
		if ev.is_empty():
			continue
		ev["weight"] = float(d.get("weight", 1))
		fitting.append(ev)
		total += ev["weight"]
	if fitting.is_empty():
		return {}
	var x := c.rng.randf() * total
	var pick: Dictionary = fitting[fitting.size() - 1]
	for ev in fitting:
		x -= ev["weight"]
		if x < 0.0:
			pick = ev
			break
	pick.erase("weight")
	return pick


## Fills the event's targets, or {} when a need cannot be met.
func _fit(f: int, key: String, needs: Array) -> Dictionary:
	var ev := {"key": key, "faction": f, "province": -1, "other": -1, "building": "",
			"scale": minf(1.0 + 0.06 * (c.turn - 1), 3.0)}
	var own: Array[int] = []
	for p in c.map.province_count:
		if c.owner[p] == f:
			own.append(p)
	if own.is_empty():
		return {}
	ev["province"] = own[c.rng.randi() % own.size()]
	for need: String in needs:
		var options: Array[int] = []
		if need == "army":
			for a in c.armies:
				if a["faction"] == f and AutoBattle.count(a["units"]) >= 20:
					options.append(a["id"])
			if options.is_empty():
				return {}
			ev["army"] = options[c.rng.randi() % options.size()]
			ev["province"] = c.army_by_id(ev["army"])["province"]
		elif need == "other" or need == "neighbor":
			for g in c.factions.size():
				if g != f and c.factions[g]["alive"] and (need == "other" or c.diplomacy._share_border(f, g)):
					options.append(g)
			if options.is_empty():
				return {}
			ev["other"] = options[c.rng.randi() % options.size()]
		elif need != "province":
			for p in own:
				var ok := false
				match need:
					"small_province":
						ok = not c.is_capital(p) and c.army_of(f, p).is_empty()
					"upgradable":
						ok = c.level[p] < Campaign.MAX_LEVEL
					"build_slot":
						ok = not c.build_options(p).is_empty()
				if ok:
					options.append(p)
			if options.is_empty():
				return {}
			ev["province"] = options[c.rng.randi() % options.size()]
	if needs.has("build_slot"):
		var b := c.build_options(ev["province"])
		ev["building"] = b[c.rng.randi() % b.size()]
	return ev


# ------------------------------------------------------------------ answering

func data(ev: Dictionary) -> Dictionary:
	return GameData.table("events").get(ev["key"], {})


func choices(ev: Dictionary) -> Array:
	return data(ev).get("choices", [])


## A choice's price, grown with the turn.
func cost(ev: Dictionary, i: int) -> Dictionary:
	var out := {}
	var raw: Dictionary = choices(ev)[i].get("cost", {})
	for k: String in raw:
		out[k] = round(float(raw[k]) * float(ev["scale"]))
	return out


func can_choose(ev: Dictionary, i: int) -> bool:
	return i >= 0 and i < choices(ev).size() and c.can_afford(ev["faction"], cost(ev, i))


## The choice's effects with their final numbers (also used by the UI to describe them).
func effects(ev: Dictionary, i: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in choices(ev)[i].get("effects", []):
		var x := e.duplicate(true)
		match String(e["type"]):
			"res":
				for k: String in x["res"]:
					x["res"][k] = round(float(x["res"][k]) * float(ev["scale"]))
			"units":
				x["kind"] = _unit_kind(ev["faction"], e.get("slot", 0))
				x["count"] = int(round(float(e["count"]) * float(ev["scale"])))
		out.append(x)
	return out


func _unit_kind(f: int, slot: Variant) -> String:
	var roster := c.roster(f)
	var i := int((slot as Dictionary).get(c.factions[f]["race"], 0)) if slot is Dictionary else int(slot)
	return roster[clampi(i, 0, roster.size() - 1)] if not roster.is_empty() else "peasant"


## Pays the choice and applies its effects. False if it cannot be paid.
func choose(ev: Dictionary, i: int) -> bool:
	if not can_choose(ev, i):
		return false
	var f: int = ev["faction"]
	c._pay(f, cost(ev, i))
	var p: int = ev["province"]
	var own_p := p >= 0 and c.owner[p] == f
	for e in effects(ev, i):
		match String(e["type"]):
			"res":
				var res: Dictionary = c.factions[f]["res"]
				for k: String in e["res"]:
					res[k] = maxf(float(res.get(k, 0)) + float(e["res"][k]), 0.0)
			"yield":
				if e["scope"] == "province" and not own_p:
					continue
				mods.append({"faction": f, "province": p if e["scope"] == "province" else -1, "res": e["res"],
						"mult": float(e["mult"]), "turns": int(e["turns"]), "key": ev["key"]})
			"units":
				var where := p if own_p else int(c.factions[f]["capital"])
				if c.owner[where] != f:
					continue
				var a := c.army_of(f, where)
				if a.is_empty():
					a = c._add_army(f, where, {})
					a["mp"] = 0
				a["units"][e["kind"]] = int(a["units"].get(e["kind"], 0)) + int(e["count"])
			"lose_units":
				var a := c.army_by_id(ev.get("army", -1))
				if a.is_empty():
					continue
				for k: String in a["units"]:
					a["units"][k] = int(a["units"][k]) - int(floor(int(a["units"][k]) * float(e["fraction"])))
			"opinion":
				if ev["other"] >= 0:
					c.diplomacy.remember(ev["other"], f, float(e["amount"]))
			"revolt":
				if own_p and not c.is_capital(p):
					c.owner[p] = -1
					c.garrison[p] = 6 * c.level[p]
					c.garrison_race[p] = String(c.factions[f]["race"])   # the rebels are the province's own people
					c.invaders.erase(p)
					c.garrison_base[p] = maxi(c.garrison_base[p], c.garrison[p])
					for a in c.armies_in(p):
						if a["faction"] == f:
							a["province"] = int(c.factions[f]["capital"])   # a lone army walks home
			"level":
				if own_p and c.level[p] < Campaign.MAX_LEVEL:
					c.level[p] += 1
			"building":
				if own_p and c.build_options(p).has(ev["building"]):
					(c.buildings[p] as Array).append(ev["building"])
	c._update_alive()
	return true


# ------------------------------------------------------------------ economy

## Multiplier of resource `res` in province p of faction f from province-wide mods.
func province_mult(p: int, res: String) -> float:
	var m := 1.0
	for mod in mods:
		if mod["province"] == p and mod["faction"] == c.owner[p] and (mod["res"] == "all" or mod["res"] == res):
			m *= float(mod["mult"])
	return m


## Multiplier of resource `res` for all of faction f's yields.
func faction_mult(f: int, res: String) -> float:
	var m := 1.0
	for mod in mods:
		if mod["province"] == -1 and mod["faction"] == f and (mod["res"] == "all" or mod["res"] == res):
			m *= float(mod["mult"])
	return m


## Called after the income of a turn: mods count down and expire.
func tick() -> void:
	for mod in mods:
		mod["turns"] = int(mod["turns"]) - 1
	mods = mods.filter(func(m: Dictionary) -> bool: return int(m["turns"]) > 0)


func province_mods(p: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mod in mods:
		if mod["province"] == p and mod["faction"] == c.owner[p]:
			out.append(mod)
	return out


func faction_mods(f: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mod in mods:
		if mod["province"] == -1 and mod["faction"] == f:
			out.append(mod)
	return out


# ------------------------------------------------------------------ save / load

func to_dict() -> Dictionary:
	return {"pending": pending, "mods": mods}


func from_dict(d: Dictionary) -> void:
	for ev: Dictionary in d.get("pending", []):
		for k: String in ["faction", "province", "other", "army"]:
			if ev.has(k):
				ev[k] = int(ev[k])
		ev["scale"] = float(ev.get("scale", 1.0))
		pending.append(ev)
	for m: Dictionary in d.get("mods", []):
		for k: String in ["faction", "province", "turns"]:
			m[k] = int(m[k])
		m["mult"] = float(m["mult"])
		mods.append(m)
