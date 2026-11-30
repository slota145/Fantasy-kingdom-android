class_name Diplomacy
extends RefCounted
## Relations between factions: war / peace / alliance per pair, trade agreements, and every AI's opinion of
## the others (base by race + shared border + a decaying memory of gifts, betrayals and treaties).
## Owned by Campaign; armies may only attack provinces of factions they are at war with (and free lands).

const WAR := "war"
const PEACE := "peace"
const ALLIANCE := "alliance"
const TRADE_GOLD := 6.0        # gold per turn to both sides of a trade agreement
const NO_WAR_BEFORE := 6       # the AI does not start wars before this turn
const TREATY_TRUST := 10       # breaking a treaty younger than this many turns is a betrayal

var c: Campaign
var relations: Dictionary = {}   # "a_b" (a < b) -> {state, since, trade}
var memory: Dictionary = {}      # "from_to" -> float (decays each turn)


func _init(campaign: Campaign) -> void:
	c = campaign


func setup(start_state: String = PEACE) -> void:
	relations.clear()
	memory.clear()
	for a in c.factions.size():
		for b in range(a + 1, c.factions.size()):
			relations[_key(a, b)] = {"state": start_state, "since": c.turn, "trade": false}


static func _key(a: int, b: int) -> String:
	return "%d_%d" % [mini(a, b), maxi(a, b)]


func state(a: int, b: int) -> String:
	if a == b or a < 0 or b < 0:
		return ALLIANCE if a == b else WAR   # free lands are always fair game
	return relations.get(_key(a, b), {}).get("state", WAR)


func at_war(a: int, b: int) -> bool:
	return state(a, b) == WAR


func allied(a: int, b: int) -> bool:
	return a != b and state(a, b) == ALLIANCE


func trading(a: int, b: int) -> bool:
	return a != b and relations.get(_key(a, b), {}).get("trade", false)


## A relation the scenario fixed (good vs evil, no diplomacy): nobody can change it.
func lock(a: int, b: int) -> void:
	relations[_key(a, b)]["locked"] = true


func locked(a: int, b: int) -> bool:
	return a != b and a >= 0 and b >= 0 and relations.get(_key(a, b), {}).get("locked", false)


func _set_state(a: int, b: int, s: String) -> void:
	if locked(a, b):
		return
	var r: Dictionary = relations[_key(a, b)]
	r["state"] = s
	r["since"] = c.turn
	if s == WAR:
		r["trade"] = false


func trade_income(f: int) -> float:
	var n := 0
	for g in c.factions.size():
		if trading(f, g):
			n += 1
	var goods := 1.0 + float(GameData.table("traits")["trade_bonus"]) * c.rare_goods(f)   # rare goods sell well
	return n * TRADE_GOLD * goods * (float(GameData.perk("diplomats").get("trade_mult", 1.0)) if c.has_perk(f, "diplomats") else 1.0)


# ------------------------------------------------------------------ opinion

## How much faction `from` likes `to`, with the reasons ([[translation key, value], ...]).
func opinion(from: int, to: int) -> Dictionary:
	var reasons: Array = []
	var ra: String = c.factions[from]["race"]
	var rb: String = c.factions[to]["race"]
	if ra == rb:
		reasons.append(["OPINION_SAME_RACE", 10])
	elif (ra == "orcs") != (rb == "orcs"):
		reasons.append(["OPINION_RACE_HATRED", -15])
	if _share_border(from, to):
		reasons.append(["OPINION_BORDER", -10])
	match state(from, to):
		WAR:
			reasons.append(["OPINION_AT_WAR", -30])
		ALLIANCE:
			reasons.append(["OPINION_ALLIES", 25])
	if trading(from, to):
		reasons.append(["OPINION_TRADE", 10])
	if c.has_modifier("alliance_ai") and not c.factions[from]["player"] and not c.factions[to]["player"]:
		reasons.append(["OPINION_KINDRED_RULERS", int(GameData.table("modifiers")["alliance_ai"].get("opinion", 25))])
	if c.has_perk(to, "diplomats"):   # race perk of the Kingdom of Light: everyone likes its envoys
		reasons.append(["OPINION_DIPLOMATS", int(GameData.perk("diplomats").get("opinion", 0))])
	if c.heroes != null and c.heroes.best(to, "opinion") > 0.0:   # a hero with the envoy perk
		reasons.append(["OPINION_HERO_ENVOY", int(c.heroes.best(to, "opinion"))])
	var holy := 0
	for p in c.map.province_count:
		if c.owner[p] == to:
			holy += int(c.trait_data(p).get("opinion", 0))
	if holy > 0:   # holy sites: pilgrims of every land speak well of their keeper
		reasons.append(["OPINION_HOLY_SITES", holy])
	var mem := float(memory.get("%d_%d" % [from, to], 0.0))
	if absf(mem) >= 1.0:
		reasons.append(["OPINION_MEMORY_GOOD" if mem > 0 else "OPINION_MEMORY_BAD", int(round(mem))])
	var total := 0
	for r: Array in reasons:
		total += int(r[1])
	return {"value": clampi(total, -100, 100), "reasons": reasons}


func remember(from: int, to: int, amount: float) -> void:
	var k := "%d_%d" % [from, to]
	memory[k] = clampf(float(memory.get(k, 0.0)) + amount, -80.0, 80.0)


## Neighbours by land, or across the sea: their coasts on the same or neighbouring sea zones.
func _share_border(a: int, b: int) -> bool:
	var seas := {}
	for p in c.map.province_count:
		if c.owner[p] == a:
			for q in c.map.neighbors[p]:
				if c.owner[q] == b:
					return true
			if not c.map.province_seas.is_empty():
				for z in c.map.province_seas[p]:
					seas[z] = true
					for z2 in c.map.sea_neighbors[z]:
						seas[z2] = true
	for p in c.map.province_count:
		if c.owner[p] == b and not c.map.province_seas.is_empty():
			for z in c.map.province_seas[p]:
				if seas.has(z):
					return true
	return false


## Army power plus a little for land: who is winning a war.
func strength(f: int) -> float:
	var p := 0.0
	for a in c.armies:
		if a["faction"] == f:
			p += AutoBattle.power(a["units"])
	for fl in c.fleets:
		if fl["faction"] == f:
			p += c.fleet_strength(fl) + AutoBattle.power(fl["cargo"]) * (1.0 - Campaign.BOARDING_SHARE)
	for q in c.map.province_count:
		if c.owner[q] == f:
			p += 150.0
	return p


# ------------------------------------------------------------------ actions (the player, or an AI)

## Declares war. Breaking a young treaty is a betrayal that everybody remembers.
func declare_war(a: int, b: int) -> void:
	if at_war(a, b) or locked(a, b):
		return
	var r: Dictionary = relations[_key(a, b)]
	if r["state"] != WAR and c.turn - int(r["since"]) < TREATY_TRUST:
		for g in c.factions.size():
			if g != a:
				remember(g, a, -15.0)
		remember(b, a, -25.0)
	else:
		remember(b, a, -15.0)
	_set_state(a, b, WAR)
	# allies of the attacked side join the war (unless they are allied with the attacker too)
	for g in c.factions.size():
		if g != a and g != b and allied(g, b) and not allied(g, a) and c.factions[g]["alive"]:
			_set_state(g, a, WAR)


func make_peace(a: int, b: int) -> void:
	_set_state(a, b, PEACE)


func make_alliance(a: int, b: int) -> void:
	_set_state(a, b, ALLIANCE)
	remember(a, b, 10.0)
	remember(b, a, 10.0)


func break_alliance(a: int, b: int) -> void:
	if allied(a, b):
		_set_state(a, b, PEACE)
		remember(b, a, -20.0)


func set_trade(a: int, b: int, on: bool) -> void:
	relations[_key(a, b)]["trade"] = on


func gift(from: int, to: int, gold: float) -> bool:
	if not c.can_afford(from, {"gold": gold}):
		return false
	c.factions[from]["res"]["gold"] = float(c.factions[from]["res"]["gold"]) - gold
	c.factions[to]["res"]["gold"] = float(c.factions[to]["res"]["gold"]) + gold
	remember(to, from, gold / 12.0)
	return true


## An AI's answer to a proposal from `from`: {accepted, reason (translation key)}.
func answer(ai: int, from: int, kind: String) -> Dictionary:
	var op: int = opinion(ai, from)["value"]
	if locked(ai, from):
		return {"accepted": false, "reason": "DIPLO_LOCKED"}
	match kind:
		"peace":
			if not at_war(ai, from):
				return {"accepted": false, "reason": "DIPLO_NOT_AT_WAR"}
			if c.has_modifier("eternal_wars"):
				return {"accepted": false, "reason": "DIPLO_REFUSE_ETERNAL"}
			var ratio := strength(ai) / maxf(strength(from), 1.0)
			var losing := ratio < 0.8
			var weary := c.turn - int(relations[_key(ai, from)]["since"])
			# the worse the war goes for it, the more it wants peace (up to +70 when crushed)
			var pressure := clampf((1.0 - ratio) * 80.0, -30.0, 70.0)
			var score := op + 30 + int(pressure) + weary * 2 - int(c.config.get("ai_aggression", 1)) * 10
			if score > 0:
				return {"accepted": true, "reason": "DIPLO_ACCEPT_PEACE"}
			return {"accepted": false, "reason": "DIPLO_REFUSE_WINNING" if not losing else "DIPLO_REFUSE_HATE"}
		"alliance":
			if at_war(ai, from):
				return {"accepted": false, "reason": "DIPLO_AT_WAR"}
			if op >= 35:
				return {"accepted": true, "reason": "DIPLO_ACCEPT_ALLIANCE"}
			return {"accepted": false, "reason": "DIPLO_REFUSE_TRUST"}
		"trade":
			if at_war(ai, from):
				return {"accepted": false, "reason": "DIPLO_AT_WAR"}
			if op >= 0:
				return {"accepted": true, "reason": "DIPLO_ACCEPT_TRADE"}
			return {"accepted": false, "reason": "DIPLO_REFUSE_TRUST"}
	return {"accepted": false, "reason": ""}


## The player proposes; applies the result when accepted.
func propose(from: int, to: int, kind: String) -> Dictionary:
	var r := answer(to, from, kind)
	if r["accepted"]:
		match kind:
			"peace":
				make_peace(from, to)
			"alliance":
				make_alliance(from, to)
			"trade":
				set_trade(from, to, true)
	return r


# ------------------------------------------------------------------ the AI's diplomacy (once per turn)

## Memory fades, AIs start and end wars, and make offers. Offers to the player are returned (the player
## answers them); between AIs they are settled at once. Returns events: war declared on the player, etc.
func ai_turn(proposals: Array[Dictionary]) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for k: String in memory.keys():
		memory[k] = float(memory[k]) * 0.92
	var aggression: float = [0.08, 0.2, 0.4][clampi(int(c.config.get("ai_aggression", 1)), 0, 2)]
	for f in c.factions.size():
		var fac: Dictionary = c.factions[f]
		if fac["player"] or not fac["alive"]:
			continue
		for g in c.factions.size():
			if g == f or not c.factions[g]["alive"]:
				continue
			var st := state(f, g)
			var op: int = opinion(f, g)["value"]
			var mine := strength(f)
			var theirs := strength(g)
			var since := c.turn - int(relations[_key(f, g)]["since"])
			if st == WAR:
				var wants_peace := ((mine < theirs * 0.7 and since >= 4) or (since > 15 and c.rng.randf() < 0.15)) \
						and not c.has_modifier("eternal_wars")
				if wants_peace:
					if c.factions[g]["player"]:
						_offer(proposals, f, "peace")
					elif c.rng.randf() < 0.5:
						make_peace(f, g)
			elif c.turn >= NO_WAR_BEFORE and not allied(f, g) and op < 0 and mine > theirs * 1.2 \
					and _share_border(f, g) and c.rng.randf() < aggression:
				declare_war(f, g)
				if c.factions[g]["player"]:
					events.append({"type": "war_declared", "by": f})
			elif st == PEACE and op >= 35 and c.rng.randf() < (0.25 if c.has_modifier("alliance_ai") else 0.1):
				if c.factions[g]["player"]:
					_offer(proposals, f, "alliance")
				elif opinion(g, f)["value"] >= 35:
					make_alliance(f, g)
			elif st != WAR and not trading(f, g) and op >= 10 and c.rng.randf() < 0.12:
				if c.factions[g]["player"]:
					_offer(proposals, f, "trade")
				elif opinion(g, f)["value"] >= 0:
					set_trade(f, g, true)
	return events


func _offer(proposals: Array[Dictionary], from: int, kind: String) -> void:
	for p in proposals:
		if p["from"] == from and p["kind"] == kind:
			return
	proposals.append({"from": from, "kind": kind})


## The player's answer to an AI offer.
func accept_offer(p: Dictionary) -> void:
	match p["kind"]:
		"peace":
			make_peace(0, p["from"])
		"alliance":
			make_alliance(0, p["from"])
		"trade":
			set_trade(0, p["from"], true)


func refuse_offer(p: Dictionary) -> void:
	remember(p["from"], 0, -5.0)


# ------------------------------------------------------------------ save / load

func to_dict() -> Dictionary:
	return {"relations": relations, "memory": memory}


func from_dict(d: Dictionary) -> void:
	relations = d.get("relations", {})
	for k: String in relations:
		relations[k]["since"] = int(relations[k]["since"])
	memory = d.get("memory", {})
