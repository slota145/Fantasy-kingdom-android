class_name BattleSpells
extends RefCounted
## The heroes' spells and battle perks in a BattleSim (docs/game-design.md, "Bohaterowie i księga czarów").
## Each team may have a hero: its known spells (data/spells.json), its mana (no regeneration in a campaign battle)
## and its perks ({key: rank}, summed by Heroes.perk_values). A team without a hero casts nothing.
## Spells resolve at once (cast between ticks, deterministic); lasting ones become zones ticked by the sim.

const ZONE_TICK := 0.5   # seconds between a zone's effects

var sim: BattleSim
var known: Array[PackedStringArray] = [PackedStringArray(), PackedStringArray()]
var perks: Array[Dictionary] = [{}, {}]   # field -> value (Heroes.perk_values)
var has_hero: PackedByteArray = [0, 0]
var casts: PackedInt32Array = [0, 0]       # spells cast so far (the opening perk discounts the first)
var zones: Array[Dictionary] = []          # {spell, team, pos, radius, t, acc, [a, b] (a line)}
static var tally: Dictionary = {}          # tools: "team:spell" -> casts (balance measurements)


func _init(battle: BattleSim) -> void:
	sim = battle


static func data(spell: StringName) -> Dictionary:
	return GameData.table("spells")["spells"].get(String(spell), {})


## Gives team t a hero: its spells, mana (and maximum) and perks ({key: rank}).
func set_hero(t: int, spells: Array, mana: float, mana_max: float, hero_perks: Dictionary = {}) -> void:
	has_hero[t] = 1
	known[t] = PackedStringArray(spells)
	perks[t] = Heroes.perk_values(hero_perks)
	sim.hero_armor[t] = value(t, "armor")
	sim.hero_range[t] = value(t, "range")
	sim.hero_frenzy[t] = value(t, "frenzy_below")
	sim.hero_death_mana[t] = value(t, "mana_per_death")
	sim.mana[t] = mana
	sim.mana_cap[t] = maxf(mana_max, 1.0)


func value(t: int, field: String) -> float:
	return float(perks[t].get(field, 0.0))


## Unit kinds the spells of the battle may bring onto the field (they need atlas rows in the view).
func summon_kinds() -> PackedInt32Array:
	var out := PackedInt32Array()
	for t in 2:
		for s in known[t]:
			var u := String(data(s).get("unit", ""))
			if u != "" and sim.kind_index(u) >= 0 and not out.has(sim.kind_index(u)):
				out.append(sim.kind_index(u))
	return out


func cost(t: int, spell: StringName) -> float:
	var d := data(spell)
	if d.is_empty():
		return INF
	var c := float(d["mana"]) * (1.0 - value(t, "spell_cost")) * (1.0 - sim.tech_v(t, "spell_cost"))
	if d.get("healing", false):
		c *= 1.0 - value(t, "heal_cost")
	if d.get("fire", false):
		c *= 1.0 - value(t, "fire_cost")
	if casts[t] == 0:
		c *= 1.0 - value(t, "first_spell_discount")
	return maxf(c, 0.0)


func can_cast(t: int, spell: StringName) -> bool:
	return has_hero[t] == 1 and known[t].has(String(spell)) and sim.mana[t] >= cost(t, spell) and not sim.is_over()


func power(t: int) -> float:
	return 1.0 + value(t, "spell_power")


func cast(t: int, spell: StringName, at: Vector2) -> bool:
	if not can_cast(t, spell):
		return false
	var d := data(spell)
	sim.mana[t] -= cost(t, spell)
	casts[t] += 1
	tally["%d:%s" % [t, spell]] = int(tally.get("%d:%s" % [t, spell], 0)) + 1
	sim._rebuild_grid()
	var r := float(d.get("radius", 0.0))
	var col := Color(String(d.get("color", "#ffffff")))
	var ev := {"spell": &"hero_spell", "key": spell, "pos": at, "radius": r, "fx": String(d.get("fx", "burst")),
			"color": col}
	match String(d["kind"]):
		"heal":
			var amount := float(d["amount"]) * power(t) * (1.0 + value(t, "heal_power"))
			for i in _allies(t, at, r):
				sim.hp[i] = minf(sim.hp[i] + amount, sim.max_hp[i])
		"buff":
			var time := float(d.get("time", 8.0)) * _time_mult(t, spell)
			for i in _allies(t, at, r):
				_buff(i, d, time, 1.0)
			if d.has("hp_cost") and value(t, "free_pact") <= 0.0:
				for i in _allies(t, at, r):
					sim.hp[i] = maxf(sim.hp[i] - sim.max_hp[i] * float(d["hp_cost"]), 1.0)
		"debuff":
			for i in _enemies(t, at, r):
				_buff(i, d, float(d.get("time", 8.0)), 1.0)
		"damage":
			var dmg := float(d["damage"]) * power(t)
			for i in _enemies(t, at, r):
				var evil := sim.k_perk[sim.kind[i]] == BattleSim.PERK_UNFEELING or sim.k_perk[sim.kind[i]] == BattleSim.PERK_HELLFIRE
				var fire_mult := sim._p_fire_taken if d.get("fire", false) and sim.k_perk[sim.kind[i]] == BattleSim.PERK_HELLFIRE else 1.0
				sim._damage(i, dmg * (float(d.get("vs_evil", 1.0)) if evil else 1.0) * fire_mult)
				if d.has("stun") and sim.alive[i] == 1:
					sim.stun_t[i] = maxf(sim.stun_t[i], float(d["stun"]))
				if d.has("burn") and sim.alive[i] == 1:
					sim._afflict(i, float(d["burn"]) * (1.0 + value(t, "burn")), 5.0, true)
		"chain":
			var points: Array[Vector2] = [at]
			var from := at
			var hit := {}
			var reach := r
			for n in int(d["chain"]):
				var j := sim._nearest_enemy_of(t, from, reach, hit)
				if j < 0:
					break
				hit[j] = true
				sim._damage(j, float(d["damage"]) * power(t))
				from = Vector2(sim.px[j], sim.py[j])
				points.append(from)
				reach = float(d["jump"])
			ev["points"] = points
		"fear":
			for i in _enemies(t, at, r):
				var resist := clampf(value(1 - t, "fear_resist"), 0.0, 1.0)
				if resist >= 1.0:
					continue
				sim.stun_t[i] = maxf(sim.stun_t[i], float(d["time"]) * (1.0 - resist))
				var away := Vector2(sim.px[i], sim.py[i]) - at
				away = away.normalized() * 28.0 if away.length() > 0.1 else Vector2(28.0 if t == 0 else -28.0, 0.0)
				sim.px[i] = clampf(sim.px[i] + away.x, 8.0, sim.width - 8.0)
				sim.py[i] = clampf(sim.py[i] + away.y, 8.0, sim.height - 8.0)
		"drain":
			var dealt := 0.0
			for i in _enemies(t, at, r):
				var before := sim.hp[i]
				sim._damage(i, float(d["damage"]) * power(t))
				dealt += before - maxf(sim.hp[i], 0.0)
			var friends := _allies(t, at, r * 1.6)
			if not friends.is_empty():
				var each := dealt * float(d.get("heal_share", 1.0)) / friends.size()
				for i in friends:
					sim.hp[i] = minf(sim.hp[i] + each, sim.max_hp[i])
		"dot":
			for i in _enemies(t, at, r):
				sim._afflict(i, float(d["dps"]) * power(t), float(d["time"]), false)
			for i in _enemies(t, at, r + float(d.get("spread", 0.0))):
				if sim.poison_t[i] <= 0.0:
					sim._afflict(i, float(d["dps"]) * power(t) * 0.5, float(d["time"]) * 0.6, false)
		"root":
			for i in _enemies(t, at, r):
				if sim.k_fly[sim.kind[i]] == 0:
					sim.root_t[i] = maxf(sim.root_t[i], float(d["time"]) * power(t))
		"revive":
			_revive(t, at, r, float(d["share"]) * power(t))
		"raise":
			var n := int(round(float(d["max"]) * (1.0 + value(t, "raise"))))
			_raise(t, at, r, n, sim.kind_index(String(d["unit"])), 0.0)
		"raise_all":
			_raise(t, at, r if r > 0.0 else 99999.0, 9999, -1, float(d["time"]) * power(t))
		"summon":
			var k := sim.kind_index(String(d["unit"]))
			if k >= 0:
				for n in int(d.get("count", 1)):
					var u := sim.add_unit(k, t, clampf(at.x + (n % 3 - 1) * 26.0, 8.0, sim.width - 8.0),
							clampf(at.y + (n / 3 - 0.5) * 26.0, 8.0, sim.height - 8.0))
					sim.life_t[u] = float(d.get("time", 30.0)) * _time_mult(t, spell)
					sim.facing_left[u] = 1 if t == 1 else 0
		"brand":
			for i in _enemies(t, at, r):
				sim.brand[i] = 1
				sim.brand_team[i] = t
				sim._afflict(i, float(d["burn"]) * (1.0 + value(t, "burn")), 6.0, true)
		"zone", "zone_damage", "forest", "trap":
			zones.append({"spell": spell, "team": t, "pos": at, "radius": r,
					"t": float(d.get("time", 8.0)) * _time_mult(t, spell), "acc": 0.0})
			if String(d["kind"]) == "forest":
				zones[zones.size() - 1]["cells"] = _grow_forest(at, r)
			ev["time"] = float(d.get("time", 8.0)) * _time_mult(t, spell)
		"wall":
			var half := float(d["length"]) * 0.5
			var a := Vector2(at.x, at.y - half)
			var b := Vector2(at.x, at.y + half)
			zones.append({"spell": spell, "team": t, "pos": at, "radius": 24.0, "a": a, "b": b,
					"t": float(d.get("time", 8.0)) * _time_mult(t, spell), "acc": 0.0})
			ev["a"] = a
			ev["b"] = b
			ev["time"] = float(d.get("time", 8.0)) * _time_mult(t, spell)
	sim.fx_events.append(ev)
	sim._update_winner()
	return true


func _time_mult(t: int, spell: StringName) -> float:
	var m := 1.0
	if data(spell).get("rune", false):
		m += value(t, "rune_time")
	if spell == &"bloodlust":
		m += value(t, "bloodlust_time")
	return m


func _allies(t: int, at: Vector2, r: float) -> Array[int]:
	var out: Array[int] = []
	for i in sim._units_in_radius(at, r):
		if sim.team[i] == t and sim.k_structure[sim.kind[i]] == 0:
			out.append(i)
	return out


func _enemies(t: int, at: Vector2, r: float) -> Array[int]:
	var out: Array[int] = []
	for i in sim._units_in_radius(at, r):
		if sim.team[i] != t and sim.k_structure[sim.kind[i]] == 0:
			out.append(i)
	return out


## A timed change on unit i: speed, damage, armour, missile damage taken (fields of the spell).
func _buff(i: int, d: Dictionary, time: float, scale: float) -> void:
	if d.has("speed"):
		sim.spd_t[i] = time
		sim.spd_v[i] = float(d["speed"]) * scale
	if d.has("damage_mult"):
		sim.dmg_t[i] = time
		sim.dmg_v[i] = float(d["damage_mult"]) * scale
	if d.has("armor"):
		sim.arm_t[i] = time
		sim.arm_v[i] = float(d["armor"]) * scale + (value(sim.team[i], "rune_armor") if d.get("rune", false) else 0.0)
	if d.has("missile_taken"):
		sim.msl_t[i] = time
		sim.msl_v[i] = float(d["missile_taken"]) * scale


## Fallen soldiers of team t near `at` stand up again (a share of them, at half health).
func _revive(t: int, at: Vector2, r: float, share: float) -> void:
	var mine: Array[int] = []
	for c in sim.corpses:
		if sim.team[c] == t and Vector2(sim.px[c], sim.py[c]).distance_to(at) <= r:
			mine.append(c)
	var n := mini(int(ceil(mine.size() * clampf(share, 0.0, 1.0))), mine.size())
	for idx in n:
		var c: int = mine[idx]
		sim.corpses.erase(c)
		sim.alive[c] = 1
		sim.hp[c] = sim.max_hp[c] * 0.5
		sim.death_t[c] = 0.0
		sim.state[c] = BattleSim.STATE_MOVE
		sim.target[c] = -1
		sim.alive_count[t] += 1
		sim.fx_events.append({"spell": &"raise", "pos": Vector2(sim.px[c], sim.py[c])})


## Corpses near `at` rise for team t: as `as_kind` (-1 = their own kind), at most n; life > 0: for that long.
func _raise(t: int, at: Vector2, r: float, n: int, as_kind: int, life: float) -> void:
	var picked: Array[int] = []
	for c in sim.corpses:
		if picked.size() >= n:
			break
		if Vector2(sim.px[c], sim.py[c]).distance_to(at) <= r:
			picked.append(c)
	for c in picked:
		sim.corpses.erase(c)
		var u := sim.add_unit(as_kind if as_kind >= 0 else sim.kind[c], t, sim.px[c], sim.py[c])
		sim.life_t[u] = life
		sim.raised += 1
		sim.fx_events.append({"spell": &"raise", "pos": Vector2(sim.px[c], sim.py[c])})


func _grow_forest(at: Vector2, r: float) -> PackedInt32Array:
	var changed := PackedInt32Array()
	if sim.terrain == null:
		sim.terrain = BattleTerrain.new(sim.width, sim.height)
	var tr := sim.terrain
	var c := BattleTerrain.CELL
	for gy in range(maxi(int((at.y - r) / c), 0), mini(int((at.y + r) / c) + 1, tr.gh)):
		for gx in range(maxi(int((at.x - r) / c), 0), mini(int((at.x + r) / c) + 1, tr.gw)):
			var idx := gy * tr.gw + gx
			if tr.cells[idx] == BattleTerrain.OPEN and Vector2((gx + 0.5) * c, (gy + 0.5) * c).distance_to(at) <= r:
				tr.cells[idx] = BattleTerrain.FOREST
				changed.append(idx)
	return changed


## Every tick: zones work every ZONE_TICK seconds and run out.
func tick(dt: float) -> void:
	if zones.is_empty():
		return
	var rebuilt := false
	for z in zones.duplicate():
		z["t"] = float(z["t"]) - dt
		z["acc"] = float(z["acc"]) + dt
		if float(z["acc"]) >= ZONE_TICK:
			z["acc"] = float(z["acc"]) - ZONE_TICK
			if not rebuilt:
				sim._rebuild_grid()
				rebuilt = true
			_zone_effect(z)
		if float(z["t"]) <= 0.0:
			if z.has("cells"):
				for idx in z["cells"]:
					sim.terrain.cells[idx] = BattleTerrain.OPEN
			zones.erase(z)


func _zone_effect(z: Dictionary) -> void:
	var d := data(z["spell"])
	var t: int = z["team"]
	var at: Vector2 = z["pos"]
	var r: float = z["radius"]
	match String(d["kind"]):
		"zone":
			if d.has("heal_per_s"):
				for i in _allies(t, at, r):
					sim.hp[i] = minf(sim.hp[i] + float(d["heal_per_s"]) * ZONE_TICK * power(t), sim.max_hp[i])
			if d.has("damage_mult"):
				for i in _allies(t, at, r):
					_buff(i, d, ZONE_TICK * 1.5, 1.0)
		"forest":   # the grove: the wood heals its friends a little
			for i in _allies(t, at, r):
				sim.hp[i] = minf(sim.hp[i] + float(d.get("heal_per_s", 0.0)) * ZONE_TICK * power(t), sim.max_hp[i])
		"zone_damage":
			for i in _enemies(t, at, r):
				sim._damage(i, float(d["dps"]) * ZONE_TICK * power(t), true)
		"trap":
			var hit := _enemies(t, at, r)
			if not hit.is_empty():
				for i in hit:
					sim._damage(i, float(d["damage"]) * power(t))
				sim.fx_events.append({"spell": &"hero_spell", "key": z["spell"], "pos": at, "radius": r, "fx": "burst",
						"color": Color(String(d.get("color", "#ffffff")))})
				z["t"] = 0.0
		"wall":
			var a: Vector2 = z["a"]
			var b: Vector2 = z["b"]
			for i in _enemies(t, (a + b) * 0.5, a.distance_to(b) * 0.5 + r):
				var p := Vector2(sim.px[i], sim.py[i])
				if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) > r:
					continue
				if d.has("dps"):
					sim._damage(i, float(d["dps"]) * ZONE_TICK * power(t), true)
					sim._afflict(i, 6.0 * (1.0 + value(t, "burn")), 3.0, true)
				else:   # a stone wall: hard to get through
					sim.spd_t[i] = ZONE_TICK * 1.5
					sim.spd_v[i] = -0.85
