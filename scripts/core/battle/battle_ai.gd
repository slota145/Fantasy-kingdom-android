class_name BattleAI
extends RefCounted
## A commander for one team of a BattleSim: gives its squads orders every few ticks and casts its spells.
## Runs on the battle's worker thread right before sim.step(), so it is deterministic like the sim itself.
##
## Level 0 (easy): everybody charges, an attack spell now and then at a random enemy.
## Spells only with a hero (sim.spells): its book, its mana; the strongest circle first.
## Level 1 (normal) and 2 (hard: casts twice as often, heals with spare mana):
## - melee squads march in one line and charge when close; a weaker army (or a defender) waits on its ground;
## - archers keep shooting range behind the line and step back from melee closing in;
## - riders and flyers charge with the line, then strike the archers and healers behind the enemy's line;
## - spells go where they hit the most enemies (fireball, lightning) or heal the most (hard);
## - terrain: a waiting army takes a nearby hill, archers look for a hill or a wood near their post
##   (the river is crossed at its fords by the simulation's routing).
##
## Measured with tools/battle_ai_duel.gd (see docs/battle-prototype.md): in this simulation a concentrated
## charge is very strong, so the tactics keep the army together; holding troops back (a reserve) or sending
## riders round the line before the clash lost battles and were dropped.

const THINK_EVERY := [20, 10, 10]      # ticks between decisions, by level
const SPELL_EVERY := [120, 40, 20]     # ticks between spell checks, by level
const CHARGE_DIST := 330.0             # melee squads charge enemies closer than this
const CONTACT_DIST := 260.0            # squads this close count as in contact
const WAIT_LIMIT := 20.0               # seconds a waiting army stands before it attacks anyway
const FLANK_REACH := 450.0             # riders go for archers / healers this close once the lines meet
const FLANK_REACH_FLY := 800.0         # flyers reach further (over the melee)
const SPELL_MIN_HITS := 4.0            # a fireball / lightning needs at least this many enemies in reach
const HEAL_MIN := 200.0                # hard: heal when this much health is missing in the circle...
const HEAL_SPARE_MANA := 60.0          # ...and this much mana is left
const GROUND_SEARCH := 260.0           # how far a waiting squad looks for a hill

const ROLE_MELEE := 0
const ROLE_RANGED := 1
const ROLE_FLANK := 2
const ROLE_HEALER := 3

var sim: BattleSim
var team: int
var level: int
var defensive := false          # the weaker army (or a defender) waits for the enemy to come
var contact_time := -1.0        # sim time of the first clash
var role: Dictionary = {}       # squad id -> ROLE_*
var target_of: Dictionary = {}  # rider squad id -> the enemy squad it goes for
## Tuning switches (tools/battle_ai_duel.gd turns them off one by one to measure each tactic).
var tactics := {"line": true, "kite": true, "flank": true, "wait": true, "spells": true, "ground": true}

var _issued: Dictionary = {}    # squad id -> [order, point] last given (to avoid re-issuing the same order)
var _todo: Dictionary = {}      # squad id -> [order, point] decided this think
# per think: squad sizes and centres (indexed by squad id)
var _n: PackedInt32Array = []
var _c: PackedVector2Array = []


func _init(battle: BattleSim, ai_team: int, ai_level: int = 1, defender: bool = false) -> void:
	sim = battle
	team = ai_team
	level = clampi(ai_level, 0, 2)
	_scan()
	var mine := 0.0
	var theirs := 0.0
	for s in sim.squad_count:
		if _n[s] == 0:
			continue
		var pw := _n[s] * _unit_power(sim.sq_kind[s])
		if sim.sq_team[s] == team:
			mine += pw * sim.hp_mult[team]
		else:
			theirs += pw * sim.hp_mult[1 - team]
	defensive = level > 0 and (mine < theirs * 0.8 or (defender and mine < theirs * 1.3) or _behind_walls())


## Our gate stands and the wall is whole: we defend a castle (wait behind the walls while it holds).
func _behind_walls() -> bool:
	return sim.gate_standing() and sim.team[sim.gate] == team and sim.breaches == 0


## One soldier's fighting value (like the campaign's auto-resolve).
func _unit_power(k: int) -> float:
	var p := sqrt(sim.k_hp[k] * maxf(maxf(sim.k_dmg[k], sim.k_heal[k]), 14.0 if sim.k_raise[k] >= 0 or sim.k_charm_time[k] > 0.0 or sim.k_shield[k] > 0.0 else 0.0) / sim.k_cd[k])
	if sim.k_proj[k] == 1:
		p *= 1.3
	if sim.k_fly[k] == 1:
		p *= 1.2
	return p


func _role_of_kind(k: int) -> int:
	if sim.k_heal[k] > 0.0 or sim.k_raise[k] >= 0 or sim.k_charm_time[k] > 0.0 or sim.k_shield[k] > 0.0:
		return ROLE_HEALER   # healers and necromancers follow the army by themselves
	if sim.k_proj[k] == 1 or sim.k_range[k] >= 100.0:   # archers, lightning mages
		return ROLE_RANGED
	if sim.k_speed[k] >= 70.0:   # riders and the fast flyers (slow flying infantry holds the line)
		return ROLE_FLANK
	return ROLE_MELEE


func _scan() -> void:
	var n := sim.squad_count
	_n = PackedInt32Array()
	_n.resize(n)
	_c = PackedVector2Array()
	_c.resize(n)
	for i in sim.count:
		var s := sim.squad[i]
		if s >= 0 and sim.alive[i] == 1:
			_n[s] += 1
			_c[s] += Vector2(sim.px[i], sim.py[i])
	for s in n:
		if _n[s] > 0:
			_c[s] /= _n[s]


# ------------------------------------------------------------------ thinking

## Called once per tick before sim.step().
func think() -> void:
	if sim.is_over():
		return
	if sim.ticks % SPELL_EVERY[level] == SPELL_EVERY[level] / 2:
		_cast_spells()
	if sim.ticks % THINK_EVERY[level] != 0:
		return
	_scan()
	var own: Array[int] = []
	var enemies: Array[int] = []
	for s in sim.squad_count:
		if _n[s] > 0:
			if sim.sq_team[s] == team:
				own.append(s)
				if not role.has(s):
					role[s] = _role_of_kind(sim.sq_kind[s])
			else:
				enemies.append(s)
	if own.is_empty() or enemies.is_empty():
		return
	if level == 0:
		for s in own:
			_order(s, BattleSim.ORDER_ADVANCE)
		_apply()
		return
	var forward := Vector2(signf(_mean(enemies).x - _mean(own).x), 0.0)
	if forward.x == 0.0:
		forward.x = 1.0 if team == 0 else -1.0
	var nearest := {}
	for s in own:
		nearest[s] = _nearest(s, enemies, false)
		if contact_time < 0.0 and _c[s].distance_to(_c[nearest[s]]) < CONTACT_DIST:
			contact_time = sim.time
	var fighting := contact_time >= 0.0
	var walls := _behind_walls()
	var waiting: bool = tactics["wait"] and defensive and ((not fighting and sim.time < WAIT_LIMIT) or walls)

	# the line moves at the pace of its rearmost melee squad
	var rear := INF
	for s in own:
		if role[s] == ROLE_MELEE:
			rear = minf(rear, _c[s].x * forward.x)
	for s in own:
		var d := _c[s].distance_to(_c[nearest[s]])
		match int(role[s]):
			ROLE_MELEE:
				if not tactics["line"] or d < CHARGE_DIST or (fighting and not defensive):
					_order(s, BattleSim.ORDER_ADVANCE)
				elif waiting:
					_take_ground(s, false)   # stand — on a hill, if there is one close by
				elif _c[s].x * forward.x > rear + 60.0:
					_hold(s)   # let the rest of the line catch up
				else:
					_order(s, BattleSim.ORDER_MOVE, _c[s] + forward * 160.0)
			ROLE_RANGED:
				if tactics["kite"]:
					_ranged(s, enemies, waiting)
				else:
					_order(s, BattleSim.ORDER_ADVANCE)
			ROLE_FLANK:
				if waiting:
					_hold(s)
				elif not tactics["flank"] or not fighting:
					_order(s, BattleSim.ORDER_ADVANCE)
				else:
					_flank(s, enemies)
			ROLE_HEALER:
				pass   # healers follow their army by themselves
	_apply()


## Archers: close in to shooting range, step back from melee that comes too close.
func _ranged(s: int, enemies: Array[int], waiting: bool) -> void:
	var reach := sim.k_range[sim.sq_kind[s]]
	var near := _nearest(s, enemies, false)
	var d := _c[s].distance_to(_c[near])
	var melee := _nearest(s, enemies, true)
	if melee >= 0 and _c[s].distance_to(_c[melee]) < reach * 0.45:
		var back := _c[s] - (_c[melee] - _c[s]).normalized() * 160.0
		if back.x > 60.0 and back.x < sim.width - 60.0 and back.y > 40.0 and back.y < sim.height - 40.0:
			_order(s, BattleSim.ORDER_MOVE, back)
			return
	if d > reach * 0.95 and not waiting:
		var post := _c[s] + (_c[near] - _c[s]).normalized() * minf(d - reach * 0.8, 180.0)
		_order(s, BattleSim.ORDER_HOLD, _better_ground(post, 140.0, true))
	elif waiting:
		_take_ground(s, true)
	else:
		_hold(s)


## A waiting squad moves onto a hill (archers: or into a wood) close by, else stands where it is.
func _take_ground(s: int, ranged: bool) -> void:
	var spot := _better_ground(_c[s], GROUND_SEARCH, ranged)
	if spot.distance_to(_c[s]) > 30.0:
		_order(s, BattleSim.ORDER_MOVE, spot)
	else:
		_hold(s)


## The nearest hill to `p` within `radius` (archers: else a wood), or `p` itself.
func _better_ground(p: Vector2, radius: float, ranged: bool) -> Vector2:
	if sim.terrain == null or not tactics["ground"]:
		return p
	var here := sim.terrain.at(p.x, p.y)
	if here == BattleTerrain.HILL or here == BattleTerrain.RAMPART:
		return p
	if ranged and sim.terrain.wall and _behind_walls():   # archers of a castle: up on the ramparts
		var rampart := sim.terrain.nearest_of(p, BattleTerrain.RAMPART, 700.0)
		if rampart != Vector2.INF:
			return rampart
	var hill := sim.terrain.nearest_of(p, BattleTerrain.HILL, radius)
	if hill != Vector2.INF:
		return hill
	if ranged and sim.terrain.at(p.x, p.y) != BattleTerrain.FOREST:
		var wood := sim.terrain.nearest_of(p, BattleTerrain.FOREST, radius * 0.6)
		if wood != Vector2.INF:
			return wood
	return p


## Riders and flyers, once the lines meet: strike the enemy's archers and healers when they are near enough
## (flyers reach further — they pass over the fight), otherwise fight in the melee.
func _flank(s: int, enemies: Array[int]) -> void:
	var reach := FLANK_REACH_FLY if sim.k_fly[sim.sq_kind[s]] == 1 else FLANK_REACH
	var tgt: int = target_of.get(s, -1)
	if tgt < 0 or _n[tgt] == 0 or _c[s].distance_to(_c[tgt]) > reach * 1.4:
		tgt = -1
		var best := INF
		for e in enemies:
			var k := sim.sq_kind[e]
			if sim.k_proj[k] == 0 and sim.k_heal[k] <= 0.0 and sim.k_raise[k] < 0 and sim.k_charm_time[k] <= 0.0:
				continue
			var d := _c[s].distance_to(_c[e])
			if d < reach and d < best:
				best = d
				tgt = e
		target_of[s] = tgt
	if tgt < 0:
		_order(s, BattleSim.ORDER_ADVANCE)
	else:
		_order(s, BattleSim.ORDER_HOLD, _c[tgt])


func _nearest(s: int, others: Array[int], melee_only: bool) -> int:
	var best := -1
	var best_d := INF
	for e in others:
		if melee_only:
			var r := _role_of_kind(sim.sq_kind[e])
			if r != ROLE_MELEE and r != ROLE_FLANK:
				continue
		var d := _c[s].distance_squared_to(_c[e])
		if d < best_d:
			best_d = d
			best = e
	return best


func _mean(squads: Array[int]) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for s in squads:
		sum += _c[s] * _n[s]
		n += _n[s]
	return sum / maxi(n, 1)


# ------------------------------------------------------------------ orders

func _hold(s: int) -> void:
	var last: Array = _issued.get(s, [])
	if not last.is_empty() and int(last[0]) == BattleSim.ORDER_HOLD:
		return   # already holding: keep the post
	_order(s, BattleSim.ORDER_HOLD, _c[s])


func _order(s: int, order: int, point: Vector2 = Vector2.INF) -> void:
	var last: Array = _issued.get(s, [])
	if not last.is_empty() and int(last[0]) == order:
		if order == BattleSim.ORDER_ADVANCE or (last[1] as Vector2).distance_to(point) < 40.0:
			return   # the same order (nearly the same post)
	if point != Vector2.INF:
		point = Vector2(clampf(point.x, 20.0, sim.width - 20.0), clampf(point.y, 20.0, sim.height - 20.0))
	_todo[s] = [order, point]
	_issued[s] = [order, point]


## Gives the decided orders: the posts of all re-ordered squads are set in one pass over the units.
func _apply() -> void:
	if _todo.is_empty():
		return
	for s: int in _todo:
		sim.sq_order[s] = int(_todo[s][0])
	for i in sim.count:
		var s := sim.squad[i]
		if s < 0 or sim.alive[i] == 0 or not _todo.has(s) or int(_todo[s][0]) == BattleSim.ORDER_ADVANCE:
			continue
		var p: Vector2 = _todo[s][1]
		sim.home_x[i] = clampf(p.x + sim.off_x[i], 8.0, sim.width - 8.0)
		sim.home_y[i] = clampf(p.y + sim.off_y[i], 8.0, sim.height - 8.0)
	_todo.clear()


# ------------------------------------------------------------------ spells

func _cast_spells() -> void:
	var sp := sim.spells
	if sp.has_hero[team] == 0 or sp.known[team].is_empty():
		return   # no hero: no spells
	if level == 0 or not tactics["spells"]:
		for s in sp.known[team]:   # easy: an attack spell now and then at a random enemy
			if _offensive(s) and sp.can_cast(team, StringName(s)):
				for tries in 8:
					var i := sim.rng.randi_range(0, sim.count - 1)
					if sim.alive[i] == 1 and sim.team[i] != team:
						sim.cast(StringName(s), Vector2(sim.px[i], sim.py[i]), team)
						return
		return
	sim._rebuild_grid()
	# the strongest circle first; each spell needs its own kind of good spot
	var order: Array[String] = []
	for s in sp.known[team]:
		order.append(s)
	order.sort_custom(func(a: String, b: String) -> bool:   # the race's own school first, the strongest circle first
		var ca := int(BattleSpells.data(a)["circle"]) + (0 if BattleSpells.data(a)["school"] == "common" else 10)
		var cb := int(BattleSpells.data(b)["circle"]) + (0 if BattleSpells.data(b)["school"] == "common" else 10)
		return ca > cb)
	for s in order:
		var spell := StringName(s)
		if not sp.can_cast(team, spell):
			continue
		var kind := String(BattleSpells.data(spell)["kind"])
		if (kind == "heal" or kind == "zone" and BattleSpells.data(spell).has("heal_per_s")) and level < 2 \
				and sim.mana[team] < HEAL_SPARE_MANA:
			continue   # normal: healing only with mana to spare
		var spot := _best_spot(spell)
		if spot[1] >= _needed(kind):
			sim.cast(spell, spot[0], team)
			return


static func _offensive(s: String) -> bool:
	return ["damage", "chain", "fear", "drain", "dot", "root", "brand", "zone_damage", "trap", "wall", "debuff"].has(
			String(BattleSpells.data(s)["kind"]))


## The score a spell's spot needs before the AI casts it (see _best_spot).
static func _needed(kind: String) -> float:
	match kind:
		"heal", "zone":
			return HEAL_MIN
		"revive", "raise":
			return 4.0
		"raise_all":
			return 10.0
		"buff", "forest", "summon":
			return 8.0
	return SPELL_MIN_HITS


## The best place for a spell among a sample of positions: [point, score].
## Attack spells: enemies in reach (spells never hurt friends); healing: missing health of friends; buffs and
## summons: friends near the enemy; raising and reviving: fresh corpses.
func _best_spot(spell: StringName) -> Array:
	var d := BattleSpells.data(spell)
	var kind := String(d["kind"])
	var r := float(d.get("radius", 80.0)) * (0.6 if kind == "chain" else 1.0)
	if kind == "wall":
		r = float(d.get("length", 200.0)) * 0.4
	elif kind == "summon":
		r = 140.0
	elif kind == "raise_all":
		r = 300.0
	var on_enemy := _offensive(spell)
	var healing := kind == "heal" or (kind == "zone" and d.has("heal_per_s"))
	var corpses := kind == "revive" or kind == "raise" or kind == "raise_all"
	var best := [Vector2.ZERO, -INF]
	if corpses:
		for tries in mini(sim.corpses.size(), 12):
			var c: int = sim.corpses[sim.rng.randi_range(0, sim.corpses.size() - 1)]
			var at := Vector2(sim.px[c], sim.py[c])
			var score := 0.0
			for o in sim.corpses:
				if (kind != "revive" or sim.team[o] == team) and Vector2(sim.px[o], sim.py[o]).distance_to(at) <= r:
					score += 1.0
			if score > best[1]:
				best = [at, score]
		return best
	var samples := 0
	var tries := 0
	while samples < 24 and tries < 200:
		tries += 1
		var i := sim.rng.randi_range(0, sim.count - 1)
		if sim.alive[i] == 0 or (sim.team[i] == team) == on_enemy:
			continue
		samples += 1
		var at := Vector2(sim.px[i], sim.py[i])
		var score := 0.0
		var foes := 0
		for j in sim._units_in_radius(at, r):
			if sim.k_structure[sim.kind[j]] == 1:
				continue
			if healing and sim.team[j] == team:
				score += sim.max_hp[j] - sim.hp[j]
			elif on_enemy and sim.team[j] != team:
				score += 1.0
			elif not on_enemy and not healing and sim.team[j] == team:
				score += 1.0
			if sim.team[j] != team:
				foes += 1
		if not on_enemy and not healing and foes == 0:
			score *= 0.3   # buffs and summons belong where the fighting is
		if score > best[1]:
			best = [at, score]
	return best
