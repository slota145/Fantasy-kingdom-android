class_name NavalSim
extends RefCounted
## A real-time naval battle: a few dozen ships at most, so plain arrays and pairwise checks (no grid).
## Fixed 20 Hz step, deterministic from its seed (like BattleSim); the same simulation resolves unwatched
## naval battles. Ships have a heading, a turn rate and inertia; they shoot (missiles of their race), ram
## (bow first, damage by speed and size) and board (grappled ships fight with the soldiers aboard: the
## loser is taken over by the winner). Sails go faster with the wind, steam ships do not care.
## Each team has a stance (the player's only order besides spells): RANGE, BOARD, RAM, ESCORT.
## Tuning: data/naval.json. Opis: docs/naval.md.

const TICK := 1.0 / 20.0
const RETARGET_EVERY := 10
const SINK_TIME := 3.0          # seconds a sunk ship stays visible (going down)

const STANCE_RANGE := 0    # keep at the edge of the guns' range, never close in
const STANCE_BOARD := 1    # ships strong enough close in and grapple; the rest shoot
const STANCE_RAM := 2      # full speed at the enemy, bow first
const STANCE_ESCORT := 3   # transports flee to our edge (and leave the battle); warships cover them
const STANCES := [&"range", &"board", &"ram", &"escort"]

const STATE_SAIL := 0
const STATE_ATTACK := 1

const MANA_MAX := 100.0
const MANA_REGEN := 4.0

var cfg: Dictionary = {}

# ship types
var kind_names: PackedStringArray = []
var k_hp: PackedFloat32Array = []
var k_dmg: PackedFloat32Array = []
var k_armor: PackedFloat32Array = []
var k_range: PackedFloat32Array = []
var k_radius: PackedFloat32Array = []
var k_speed: PackedFloat32Array = []
var k_turn: PackedFloat32Array = []      # rad/s at full speed
var k_cd: PackedFloat32Array = []
var k_proj_speed: PackedFloat32Array = []
var k_hit_time: PackedFloat32Array = []
var k_attack_len: PackedFloat32Array = []
var k_crew: PackedFloat32Array = []      # boarding strength of its own sailors
var k_capacity: PackedFloat32Array = []
var k_role: PackedStringArray = []
var k_steam: PackedByteArray = []
var k_charge: PackedFloat32Array = []    # ram multiplier
var k_regen: PackedFloat32Array = []
var k_splash: PackedFloat32Array = []
var k_splash_dmg: PackedFloat32Array = []
var k_burn: PackedFloat32Array = []
var k_burn_time: PackedFloat32Array = []
var k_missile: PackedStringArray = []
var k_smoke: PackedByteArray = []
var sheets: Array[BattleSheet] = []

# ships
var count: int = 0
var px: PackedFloat32Array = []
var py: PackedFloat32Array = []
var prev_x: PackedFloat32Array = []
var prev_y: PackedFloat32Array = []
var heading: PackedFloat32Array = []     # radians, screen space (0 = east, y down)
var prev_heading: PackedFloat32Array = []
var speed: PackedFloat32Array = []
var hp: PackedFloat32Array = []
var team: PackedByteArray = []
var orig_team: PackedByteArray = []
var kind: PackedByteArray = []
var alive: PackedByteArray = []
var escaped: PackedByteArray = []        # left the battle over its own edge (survives)
var captured: PackedByteArray = []       # taken by boarding (fights for `team` now)
var sink_t: PackedFloat32Array = []
var flash_t: PackedFloat32Array = []
var cooldown: PackedFloat32Array = []
var ram_cd: PackedFloat32Array = []
var state: PackedByteArray = []
var anim_t: PackedFloat32Array = []
var hit_done: PackedByteArray = []
var target: PackedInt32Array = []        # who it sails at / keeps its distance from
var fire_target: PackedInt32Array = []   # who the current volley is for
var grapple: PackedInt32Array = []       # the enemy it has grappled (-1 = none)
var strength: PackedFloat32Array = []    # crew + soldiers aboard (boarding)
var strength0: PackedFloat32Array = []
var cargo_share: PackedFloat32Array = [] # its share of its team's soldiers aboard
var burn_t: PackedFloat32Array = []
var burn_dps: PackedFloat32Array = []

# missiles
var proj_count: int = 0
var pr_sx: PackedFloat32Array = []
var pr_sy: PackedFloat32Array = []
var pr_ex: PackedFloat32Array = []
var pr_ey: PackedFloat32Array = []
var pr_t: PackedFloat32Array = []
var pr_dur: PackedFloat32Array = []
var pr_dmg: PackedFloat32Array = []
var pr_target: PackedInt32Array = []
var pr_kind: PackedByteArray = []
var pr_team: PackedByteArray = []
var pr_blocked: PackedByteArray = []     # a rock is in the way

var width: float = 2400.0
var height: float = 1300.0
var terrain: NavalTerrain
var rng := RandomNumberGenerator.new()
var time: float = 0.0
var ticks: int = 0
var winner: int = -1
var defender: int = 1                    # holds the sea on a draw (time limit)
var stance: PackedByteArray = [STANCE_RANGE, STANCE_RANGE]
var mana: PackedFloat32Array = [60.0, 60.0]
var mana_max: float = MANA_MAX
var mana_regen: float = MANA_REGEN
var wind_dir: float = 0.0
var wind_strength: float = 0.3
var wind_spell_t: float = 0.0
var wind_spell_dir: float = 0.0
var wind_spell_strength: float = 0.0
var fx_events: Array[Dictionary] = []


func _init(seed_value: int = 1, field_w: float = 2400.0, field_h: float = 1300.0, terrain_kind: String = "open") -> void:
	rng.seed = seed_value
	width = field_w
	height = field_h
	cfg = GameData.table("naval")
	terrain = NavalTerrain.generate(seed_value ^ 0x5EA, field_w, field_h, terrain_kind, field_w * 0.2)
	wind_dir = rng.randf() * TAU
	wind_strength = float(cfg.get("wind_strength", 0.3))


## Field size for a battle of `ships` ships in all.
static func field_size(ships: int, terrain_kind: String = "open") -> Vector2:
	var w := clampf(1400.0 + 60.0 * ships, 1700.0, 3000.0)
	return Vector2(w, w * (0.44 if terrain_kind == "lake" else 0.56))


## Registers every ship ("naval") of a JSON file like data/units.json.
func load_ship_types(path: String = "res://data/units.json") -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for key: String in data:
		if key.begins_with("_") or not data[key].get("naval", false):
			continue
		add_ship_type(key, data[key], BattleSheet.load_from(data[key]["sheet"]))


func add_ship_type(type_name: String, d: Dictionary, sheet: BattleSheet) -> int:
	var role := String(d.get("role", "warship"))
	var rd: Dictionary = (cfg.get("roles", {}) as Dictionary).get(role, {})
	kind_names.append(type_name)
	k_role.append(role)
	k_hp.append(float(d["hp"]))
	k_dmg.append(float(d["damage"]))
	k_armor.append(float(d.get("armor", 0)))
	k_range.append(float(d["range"]))
	k_radius.append(float(d["radius"]))
	k_speed.append(float(d["speed"]))
	k_turn.append(deg_to_rad(float(d.get("turn", rd.get("turn", 45)))))
	k_cd.append(float(d["cooldown"]))
	k_proj_speed.append(float(d.get("projectile_speed", 400)))
	k_hit_time.append(float(sheet.event_time.get(d.get("hit_event", "release"), sheet.attack_length * 0.5)))
	k_attack_len.append(sheet.attack_length)
	k_crew.append(float(d.get("crew", rd.get("crew", 200))))
	k_capacity.append(float(d.get("capacity", 0)))
	k_steam.append(1 if d.get("steam", false) else 0)
	k_charge.append(float(d.get("charge", 1.0)))
	k_regen.append(float(d.get("regen", 0)))
	k_splash.append(float(d.get("splash", 0)))
	k_splash_dmg.append(float(d.get("splash_damage", 0.4)))
	k_burn.append(float(d.get("burn", 0)))
	k_burn_time.append(float(d.get("burn_time", 0)))
	k_missile.append(String(d.get("missile", "arrow")))
	k_smoke.append(1 if d.get("smoke", false) else 0)
	sheets.append(sheet)
	return kind_names.size() - 1


func kind_index(type_name: String) -> int:
	return kind_names.find(type_name)


func add_ship(ship_kind: int, ship_team: int, x: float, y: float, head: float) -> int:
	var i := count
	count += 1
	px.append(x)
	py.append(y)
	prev_x.append(x)
	prev_y.append(y)
	heading.append(head)
	prev_heading.append(head)
	speed.append(0.0)
	hp.append(k_hp[ship_kind])
	team.append(ship_team)
	orig_team.append(ship_team)
	kind.append(ship_kind)
	alive.append(1)
	escaped.append(0)
	captured.append(0)
	sink_t.append(0.0)
	flash_t.append(0.0)
	cooldown.append(rng.randf() * k_cd[ship_kind])
	ram_cd.append(0.0)
	state.append(STATE_SAIL)
	anim_t.append(0.0)
	hit_done.append(0)
	target.append(-1)
	fire_target.append(-1)
	grapple.append(-1)
	strength.append(k_crew[ship_kind])
	strength0.append(k_crew[ship_kind])
	cargo_share.append(0.0)
	burn_t.append(0.0)
	burn_dps.append(0.0)
	return i


## Places a fleet on its side of the field: warships in front, transports behind, facing the enemy.
## ships = {kind_index: n}; `cargo_power` = the power of every soldier aboard, spread by capacity.
## hp_mult: the ships' health (technologies: strong hulls, admiralty).
func setup_fleet(fleet_team: int, ships: Dictionary, cargo_power: float = 0.0, hp_mult: float = 1.0) -> PackedInt32Array:
	var front: Array[int] = []
	var back: Array[int] = []
	var kinds := ships.keys()
	kinds.sort()
	for k: int in kinds:
		for n in int(ships[k]):
			(back if k_role[k] == "transport" else front).append(k)
	var dir := 1.0 if fleet_team == 0 else -1.0
	var edge := width * 0.12 if fleet_team == 0 else width * 0.88
	var ids: PackedInt32Array = []
	for line in 2:
		var list: Array[int] = front if line == 0 else back
		if list.is_empty():
			continue
		var x := edge + dir * (110.0 if line == 0 else -30.0)
		if front.is_empty():
			x = edge + dir * 60.0
		var top := maxf(80.0, terrain.coast_y_top(x) + 90.0)
		var bottom := minf(height - 80.0, terrain.coast_y_bottom(x) - 90.0)
		var per_col := maxi(1, int((bottom - top) / 130.0) + 1)
		for n in list.size():
			var col := n / per_col
			var row := n % per_col
			var in_col := mini(per_col, list.size() - col * per_col)
			var y := (top + bottom) * 0.5 + (row - (in_col - 1) * 0.5) * minf(130.0, (bottom - top) / maxf(in_col - 1, 1))
			var p := terrain.push_out(Vector2(x - dir * col * 120.0, y), k_radius[list[n]] + 6.0)
			ids.append(add_ship(list[n], fleet_team, p.x, p.y, 0.0 if fleet_team == 0 else PI))
	var cap := 0.0
	for i in ids:
		cap += k_capacity[kind[i]]
		hp[i] *= hp_mult
	for i in ids:
		cargo_share[i] = k_capacity[kind[i]] / maxf(cap, 0.001)
		strength[i] += cargo_power * cargo_share[i]
		strength0[i] = strength[i]
	return ids


func set_stance(of_team: int, s: int) -> void:
	stance[of_team] = s


func is_over() -> bool:
	return winner != -1


## On the field: afloat and not gone.
func active(i: int) -> bool:
	return alive[i] == 1 and escaped[i] == 0


func active_count(of_team: int) -> int:
	var n := 0
	for i in count:
		if active(i) and team[i] == of_team:
			n += 1
	return n


## Current wind (direction, strength): the spell's while it lasts.
func wind() -> Vector2:
	if wind_spell_t > 0.0:
		return Vector2(wind_spell_dir, wind_spell_strength)
	return Vector2(wind_dir, wind_strength)


## Speed factor of ship i from the wind on its heading.
func wind_factor(i: int) -> float:
	if k_steam[kind[i]] == 1:
		return 1.0
	var w := wind()
	return maxf(float(cfg.get("wind_min_factor", 0.55)), 1.0 + w.y * cos(heading[i] - w.x))


func cast(spell: StringName, at: Vector2, caster_team: int = 0) -> bool:
	var spells: Dictionary = cfg.get("spells", {})
	if not spells.has(String(spell)) or is_over():
		return false
	var s: Dictionary = spells[String(spell)]
	if mana[caster_team] < float(s["cost"]):
		return false
	mana[caster_team] -= float(s["cost"])
	match spell:
		&"fireball":
			for i in _ships_in_radius(at, float(s["radius"])):
				if team[i] != caster_team:
					_damage(i, float(s["damage"]))
					_burn(i, 8.0, 4.0)
		&"heal":   # repair: hulls patched
			for i in _ships_in_radius(at, float(s["radius"])):
				if team[i] == caster_team:
					hp[i] = minf(hp[i] + float(s["amount"]), k_hp[kind[i]])
					burn_t[i] = 0.0
		&"lightning":
			var points: Array[Vector2] = [at]
			var from := at
			var hit := {}
			var reach := float(s["radius"])
			for n in int(s["chain"]):
				var j := _nearest_enemy(caster_team, from, reach, hit)
				if j < 0:
					break
				hit[j] = true
				_damage(j, float(s["damage"]))
				from = Vector2(px[j], py[j])
				points.append(from)
				reach = float(s["jump"])
			fx_events.append({"spell": spell, "pos": at, "points": points})
			_update_winner()
			return true
		&"wind":   # a fair wind: blows towards the enemy's side for a while
			wind_spell_t = float(s["time"])
			wind_spell_dir = 0.0 if caster_team == 0 else PI
			wind_spell_strength = float(s["strength"])
	fx_events.append({"spell": spell, "pos": at, "radius": float(s.get("radius", 0))})
	_update_winner()
	return true


func step() -> void:
	if is_over():
		return
	time += TICK
	ticks += 1
	for t in 2:
		mana[t] = minf(mana[t] + mana_regen * TICK, maxf(mana_max, mana[t]))
	if wind_spell_t > 0.0:
		wind_spell_t -= TICK
	prev_x = px.duplicate()
	prev_y = py.duplicate()
	prev_heading = heading.duplicate()
	_update_ships()
	_collide()
	_board()
	_update_projectiles()
	if time >= float(cfg.get("time_limit", 300)):
		_time_out()
	_update_winner()


# ---------------------------------------------------------------- ships

func _update_ships() -> void:
	var phase := ticks % RETARGET_EVERY
	var centroid := [_centroid(0, false), _centroid(1, false)]
	var transports := [_centroid(0, true), _centroid(1, true)]
	for i in count:
		if alive[i] == 0:
			sink_t[i] += TICK
			continue
		if escaped[i] == 1:
			continue
		var k := kind[i]
		if flash_t[i] > 0.0:
			flash_t[i] -= TICK
		if ram_cd[i] > 0.0:
			ram_cd[i] -= TICK
		if k_regen[k] > 0.0:
			hp[i] = minf(hp[i] + k_regen[k] * TICK, k_hp[k])
		if burn_t[i] > 0.0:
			burn_t[i] -= TICK
			_damage(i, burn_dps[i] * TICK, true)
			if alive[i] == 0:
				continue
		cooldown[i] -= TICK
		_fire(i)
		if grapple[i] >= 0 or _grappled_by(i) >= 0:
			speed[i] = move_toward(speed[i], 0.0, k_speed[k] * 1.5 * TICK)
			_advance(i)
			continue
		var t := target[i]
		if (i % RETARGET_EVERY) == phase or t < 0 or not active(t) or team[t] == team[i]:
			t = _nearest_enemy(team[i], Vector2(px[i], py[i]), 1.0e9, {})
			target[i] = t
		var me := Vector2(px[i], py[i])
		var goal := me
		var want := 0.0   # desired speed (share of top speed)
		var s := stance[team[i]]
		var enemy_side := width + 400.0 if team[i] == 0 else -400.0
		if s == STANCE_ESCORT and k_role[k] == "transport":
			goal = Vector2(-300.0 if team[i] == 0 else width + 300.0, py[i])   # run for our own edge
			want = 1.0
		elif t < 0:
			goal = Vector2(enemy_side, py[i]) if s == STANCE_RAM else me
			want = 0.0
		else:
			var them := Vector2(px[t], py[t])
			var d := me.distance_to(them)
			var reach := k_range[k] + k_radius[kind[t]]
			if s == STANCE_RAM:
				goal = them
				want = 1.0
			elif s == STANCE_BOARD and _can_board(i, t):
				goal = them
				want = clampf((d - k_radius[k] - k_radius[kind[t]]) / 140.0, 0.35, 1.0)
			elif s == STANCE_ESCORT and transports[team[i]] != Vector2.INF:
				# between our transports and the enemy; engage what comes close to them
				var tr_c: Vector2 = transports[team[i]]
				var near := _nearest_enemy(team[i], tr_c, 520.0, {})
				if near >= 0:
					t = near
					target[i] = t
					them = Vector2(px[t], py[t])
					d = me.distance_to(them)
					goal = _keep_distance(me, them, reach)
				else:
					goal = tr_c + (Vector2(centroid[1 - team[i]]) - tr_c).limit_length(260.0)
				want = clampf(me.distance_to(goal) / 160.0, 0.0, 1.0)
			else:   # range (and escort without transports, and ships too weak to board)
				goal = _keep_distance(me, them, reach)
				want = clampf(me.distance_to(goal) / 160.0, 0.0, 1.0)
		_steer(i, goal, want)
		_advance(i)


## A point at ~85 % of the guns' reach from `them`, on our side; too close = back off.
func _keep_distance(me: Vector2, them: Vector2, reach: float) -> Vector2:
	var away := (me - them)
	var d := away.length()
	if d < 0.01:
		away = Vector2.RIGHT
	return them + away / maxf(d, 0.01) * reach * 0.85


func _centroid(of_team: int, transports_only: bool) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for i in count:
		if active(i) and team[i] == of_team and (not transports_only or k_role[kind[i]] == "transport"):
			sum += Vector2(px[i], py[i])
			n += 1
	return sum / n if n > 0 else (Vector2.INF if transports_only else Vector2(width * 0.5, height * 0.5))


## Ship i is strong enough to board t (or t is weakly manned).
func _can_board(i: int, t: int) -> bool:
	return strength[i] >= strength[t] * 0.8


## Turns towards `goal` (avoiding rocks and land) and sets the speed it wants (share of top speed).
func _steer(i: int, goal: Vector2, want: float) -> void:
	var k := kind[i]
	var me := Vector2(px[i], py[i])
	var to := goal - me
	var desired := heading[i] if to.length_squared() < 4.0 else to.angle()
	var probe := k_radius[k] * 1.6 + speed[i] * 1.6
	var side := 1.0 if (i % 2) == 0 else -1.0
	var best := desired + 2.4 * side   # boxed in: turn hard, slowly
	var clear := false
	for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.4, -2.4]:
		var h := desired + a * side
		var p := me + Vector2.from_angle(h) * probe
		var mid := me + Vector2.from_angle(h) * probe * 0.5
		if (terrain.water_at(p.x, p.y, k_radius[k] * 0.7) or _leaving(i, p)) and terrain.water_at(mid.x, mid.y, k_radius[k] * 0.6):
			best = h
			clear = true
			if a != 0.0:
				want = minf(want, 0.7)
			break
	if not clear:
		want = minf(want, 0.3)
	var rest := float(cfg.get("turn_at_rest", 0.35))
	var turn := k_turn[k] * (rest + (1.0 - rest) * clampf(speed[i] / k_speed[k], 0.0, 1.0)) * TICK
	var diff := wrapf(best - heading[i], -PI, PI)
	heading[i] = wrapf(heading[i] + clampf(diff, -turn, turn), -PI, PI)
	if absf(diff) > 1.6:
		want = minf(want, 0.5)   # a hard turn slows the ship
	var top := k_speed[k] * wind_factor(i) * terrain.speed_at(px[i], py[i], float(cfg.get("shallows_speed", 0.55)))
	var accel := float(cfg.get("accel", 0.35)) * k_speed[k] * TICK
	var v := want * top
	speed[i] = move_toward(speed[i], v, accel if v > speed[i] else accel * 2.0)


## A point beyond the ship's own edge (a fleeing transport heading out).
func _leaving(i: int, p: Vector2) -> bool:
	return (team[i] == 0 and p.x < 0.0) or (team[i] == 1 and p.x > width)


func _advance(i: int) -> void:
	var k := kind[i]
	px[i] += cos(heading[i]) * speed[i] * TICK
	py[i] += sin(heading[i]) * speed[i] * TICK
	var r := k_radius[k]
	var fleeing := stance[team[i]] == STANCE_ESCORT and k_role[k] == "transport"
	if fleeing and ((team[i] == 0 and px[i] < -r) or (team[i] == 1 and px[i] > width + r)):
		escaped[i] = 1
		grapple[i] = -1
		fx_events.append({"spell": &"escaped", "pos": Vector2(px[i], py[i])})
		return
	if not fleeing:
		px[i] = clampf(px[i], r, width - r)
	py[i] = clampf(py[i], r, height - r)
	if not terrain.water_at(px[i], py[i], r * 0.8):
		var q := terrain.push_out(Vector2(px[i], py[i]), r * 0.8)
		px[i] = q.x
		py[i] = q.y
		speed[i] *= 0.5


## Opens fire at the nearest enemy in reach (not one it is grappled with); the volley leaves at the event.
func _fire(i: int) -> void:
	var k := kind[i]
	if state[i] == STATE_ATTACK:
		anim_t[i] += TICK
		if hit_done[i] == 0 and anim_t[i] >= k_hit_time[k]:
			hit_done[i] = 1
			var j := fire_target[i]
			if j >= 0 and active(j) and team[j] != team[i]:
				_spawn_missile(i, j)
		if anim_t[i] >= k_attack_len[k]:
			state[i] = STATE_SAIL
		return
	if cooldown[i] > 0.0:
		return
	var exclude := {}
	if grapple[i] >= 0:
		exclude[grapple[i]] = true
	var by := _grappled_by(i)
	if by >= 0:
		exclude[by] = true
	var j := _nearest_enemy(team[i], Vector2(px[i], py[i]), k_range[k] + 40.0, exclude)
	if j < 0 or Vector2(px[j], py[j]).distance_to(Vector2(px[i], py[i])) > k_range[k] + k_radius[kind[j]]:
		return
	state[i] = STATE_ATTACK
	anim_t[i] = 0.0
	hit_done[i] = 0
	fire_target[i] = j
	cooldown[i] = k_cd[k] * rng.randf_range(0.9, 1.15)


func _spawn_missile(from: int, to: int) -> void:
	var k := kind[from]
	var s := Vector2(px[from], py[from] - k_radius[k] * 0.5)
	var dist := s.distance_to(Vector2(px[to], py[to]))
	var dur := maxf(dist / k_proj_speed[k], 0.2)
	# aim where the target will be; scatter grows with distance (a moving ship is harder to hit)
	var lead := Vector2.from_angle(heading[to]) * speed[to] * dur * 0.8
	var spread := dist * float(cfg.get("scatter", 0.06))
	var e := Vector2(px[to], py[to]) + lead + Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread) * 0.7)
	pr_sx.append(s.x)
	pr_sy.append(s.y)
	pr_ex.append(e.x)
	pr_ey.append(e.y)
	pr_t.append(0.0)
	pr_dur.append(dur)
	pr_dmg.append(k_dmg[k])
	pr_target.append(to)
	pr_kind.append(k)
	pr_team.append(team[from])
	pr_blocked.append(1 if terrain.rock_between(s, e) else 0)
	proj_count += 1
	if k_smoke[k] == 1:
		fx_events.append({"spell": &"smoke", "pos": s})


func _update_projectiles() -> void:
	var i := 0
	while i < proj_count:
		pr_t[i] += TICK
		if pr_t[i] < pr_dur[i]:
			i += 1
			continue
		var at := Vector2(pr_ex[i], pr_ey[i])
		var k := pr_kind[i]
		var hit := false
		if pr_blocked[i] == 0:
			# the ship it lands on (the target, or any enemy hull at that spot)
			for j in count:
				if active(j) and team[j] != pr_team[i] and at.distance_squared_to(Vector2(px[j], py[j])) <= pow(k_radius[kind[j]] + 8.0, 2):
					_damage(j, pr_dmg[i])
					_burn(j, k_burn[k], k_burn_time[k])
					hit = true
					break
			if k_splash[k] > 0.0:
				for u in _ships_in_radius(at, k_splash[k] + 30.0):
					if team[u] != pr_team[i]:
						_damage(u, pr_dmg[i] * k_splash_dmg[k])
		fx_events.append({"spell": &"impact", "pos": at, "hit": hit, "missile": k_missile[k],
				"burst": k_splash[k], "fire": k_burn[k] > 0.0, "rock": pr_blocked[i] == 1})
		_remove_projectile(i)


func _remove_projectile(i: int) -> void:
	var last := proj_count - 1
	pr_sx[i] = pr_sx[last]
	pr_sx.resize(last)
	pr_sy[i] = pr_sy[last]
	pr_sy.resize(last)
	pr_ex[i] = pr_ex[last]
	pr_ex.resize(last)
	pr_ey[i] = pr_ey[last]
	pr_ey.resize(last)
	pr_t[i] = pr_t[last]
	pr_t.resize(last)
	pr_dur[i] = pr_dur[last]
	pr_dur.resize(last)
	pr_dmg[i] = pr_dmg[last]
	pr_dmg.resize(last)
	pr_target[i] = pr_target[last]
	pr_target.resize(last)
	pr_kind[i] = pr_kind[last]
	pr_kind.resize(last)
	pr_team[i] = pr_team[last]
	pr_team.resize(last)
	pr_blocked[i] = pr_blocked[last]
	pr_blocked.resize(last)
	proj_count = last


# ---------------------------------------------------------------- collisions, rams, boarding

## Hulls push each other apart; a fast bow into an enemy is a ram; ships set on boarding grapple.
func _collide() -> void:
	var gap := float(cfg.get("board_gap", 16))
	for i in count:
		if not active(i):
			continue
		for j in range(i + 1, count):
			if not active(j):
				continue
			var d := Vector2(px[j] - px[i], py[j] - py[i])
			var ri := k_radius[kind[i]]
			var rj := k_radius[kind[j]]
			var lim := ri + rj
			var d2 := d.length_squared()
			if d2 >= (lim + gap) * (lim + gap):
				continue
			var dist := sqrt(d2)
			var n := d / dist if dist > 0.01 else Vector2.RIGHT
			if team[i] != team[j]:
				_try_grapple(i, j)
				_try_grapple(j, i)
				if dist < lim + 4.0:
					_try_ram(i, j, n)
					_try_ram(j, i, -n)
			if dist >= lim:
				continue
			# heavier hulls move less
			var push := (lim - dist)
			var wi := k_hp[kind[j]] / (k_hp[kind[i]] + k_hp[kind[j]])
			px[i] -= n.x * push * wi
			py[i] -= n.y * push * wi
			px[j] += n.x * push * (1.0 - wi)
			py[j] += n.y * push * (1.0 - wi)


func _try_grapple(i: int, j: int) -> void:
	if grapple[i] >= 0 or stance[team[i]] != STANCE_BOARD or not _can_board(i, j):
		return
	if speed[i] > k_speed[kind[i]] * float(cfg.get("board_max_speed", 0.6)) * 1.6:
		return
	grapple[i] = j
	fx_events.append({"spell": &"grapple", "pos": (Vector2(px[i], py[i]) + Vector2(px[j], py[j])) * 0.5})


func _try_ram(i: int, j: int, n: Vector2) -> void:
	if ram_cd[i] > 0.0 or grapple[i] >= 0:
		return
	var k := kind[i]
	var bow := Vector2.from_angle(heading[i])
	if bow.dot(n) < 0.7 or speed[i] < k_speed[k] * float(cfg.get("ram_min_speed", 0.55)):
		return
	var blow := float(cfg.get("ram_hp_share", 0.1)) * k_hp[k] * k_charge[k] * speed[i] / k_speed[k]
	_damage(j, blow)
	_damage(i, blow * float(cfg.get("ram_recoil", 0.3)), true)
	speed[i] *= 0.3
	speed[j] *= 0.5
	ram_cd[i] = float(cfg.get("ram_cooldown", 3.0))
	fx_events.append({"spell": &"ram", "pos": Vector2(px[i], py[i]) + n * k_radius[k], "damage": blow})


## The enemy that has grappled ship i (-1 = none).
func _grappled_by(i: int) -> int:
	for j in count:
		if grapple[j] == i and alive[j] == 1:
			return j
	return -1


## Grappled ships fight: each side loses strength by the other's (split among its grapples); a ship with
## no strength left is taken by the strongest enemy grappled to it, which sends a prize crew across.
func _board() -> void:
	var rate := float(cfg.get("board_rate", 0.1))
	var floor_loss := float(cfg.get("board_floor", 10))
	var links: PackedInt32Array = []
	links.resize(count)
	links.fill(0)
	for i in count:
		var j := grapple[i]
		if j < 0:
			continue
		if not active(i) or not active(j) or team[i] == team[j]:
			grapple[i] = -1
			continue
		links[i] += 1
		links[j] += 1
	var loss := PackedFloat32Array()
	loss.resize(count)
	loss.fill(0.0)
	for i in count:
		var j := grapple[i]
		if j < 0:
			continue
		# both crews fight across the gangways (and the hulls are pulled together)
		loss[j] += (rate * strength[i] / links[i] + floor_loss) * rng.randf_range(0.8, 1.2) * TICK
		loss[i] += (rate * strength[j] / links[j] + floor_loss) * rng.randf_range(0.8, 1.2) * TICK
		var d := Vector2(px[j] - px[i], py[j] - py[i])
		var want := k_radius[kind[i]] + k_radius[kind[j]] + 2.0
		var dist := d.length()
		if dist > want and dist > 0.01:
			var pull := minf((dist - want) * 0.5, 2.0)
			px[i] += d.x / dist * pull
			py[i] += d.y / dist * pull
			px[j] -= d.x / dist * pull
			py[j] -= d.y / dist * pull
	for i in count:
		if loss[i] <= 0.0:
			continue
		strength[i] = maxf(strength[i] - loss[i], 0.0)
	for i in count:
		if loss[i] > 0.0 and strength[i] <= 0.0 and active(i):
			_take(i)


## Ship i is taken by the strongest enemy grappled with it.
func _take(i: int) -> void:
	var best := -1
	for j in count:
		if active(j) and team[j] != team[i] and (grapple[j] == i or grapple[i] == j):
			if best < 0 or strength[j] > strength[best]:
				best = j
	if best < 0:
		return
	var prize := strength[best] * float(cfg.get("prize_crew", 0.3))
	strength[best] -= prize
	strength[i] = prize
	strength0[i] = maxf(prize, 1.0)
	cargo_share[i] = 0.0   # the soldiers aboard fell or were thrown overboard
	team[i] = team[best]
	captured[i] = 1 if team[i] != orig_team[i] else 0
	state[i] = STATE_SAIL
	target[i] = -1
	for j in count:
		if grapple[j] == i or j == i:
			grapple[j] = -1
	fx_events.append({"spell": &"captured", "pos": Vector2(px[i], py[i]), "team": team[i]})


# ---------------------------------------------------------------- damage, queries

func _damage(i: int, amount: float, pierce: bool = false) -> void:
	if alive[i] == 0:
		return
	hp[i] -= amount if pierce else maxf(amount - k_armor[kind[i]], amount * 0.2)
	if not pierce:
		flash_t[i] = 0.12
	if hp[i] <= 0.0:
		alive[i] = 0
		sink_t[i] = 0.0
		grapple[i] = -1
		fx_events.append({"spell": &"sunk", "pos": Vector2(px[i], py[i]), "radius": k_radius[kind[i]]})


func _burn(i: int, dps: float, secs: float) -> void:
	if dps > 0.0 and alive[i] == 1:
		burn_t[i] = secs
		burn_dps[i] = dps


func _nearest_enemy(of_team: int, from: Vector2, max_dist: float, exclude: Dictionary) -> int:
	var best := -1
	var best_d := max_dist * max_dist
	for j in count:
		if active(j) and team[j] != of_team and not exclude.has(j):
			var d := from.distance_squared_to(Vector2(px[j], py[j]))
			if d < best_d:
				best_d = d
				best = j
	return best


func _ships_in_radius(at: Vector2, radius: float) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for j in count:
		if active(j) and at.distance_squared_to(Vector2(px[j], py[j])) <= pow(radius + k_radius[kind[j]] * 0.5, 2):
			out.append(j)
	return out


# ---------------------------------------------------------------- the end

## Fighting value left on the field (time limit): hull × guns.
func power_left(of_team: int) -> float:
	var p := 0.0
	for i in count:
		if active(i) and team[i] == of_team:
			p += sqrt(maxf(hp[i], 0.0) * k_dmg[kind[i]] / k_cd[kind[i]]) + strength[i] * 0.1
	return p


func _time_out() -> void:
	var a := power_left(0)
	var b := power_left(1)
	winner = defender if absf(a - b) < 0.05 * maxf(a, b) else (0 if a > b else 1)


func _update_winner() -> void:
	if winner != -1:
		return
	var a := active_count(0)
	var b := active_count(1)
	if a == 0 and b == 0:
		winner = defender
	elif b == 0:
		winner = 0
	elif a == 0:
		winner = 1


## Ships a team has after the battle (afloat on the field or escaped), its own and taken: {kind name: n}.
func ships_left(of_team: int) -> Dictionary:
	var out := {}
	for i in count:
		if alive[i] == 1 and team[i] == of_team:
			var k := kind_names[kind[i]]
			out[k] = int(out.get(k, 0)) + 1
	return out


## Enemy ships a team took by boarding (afloat): {kind name: n}.
func ships_taken(of_team: int) -> Dictionary:
	var out := {}
	for i in count:
		if alive[i] == 1 and team[i] == of_team and orig_team[i] != of_team:
			var k := kind_names[kind[i]]
			out[k] = int(out.get(k, 0)) + 1
	return out


## The share (0..1) of a team's soldiers aboard that are still alive and aboard its own ships.
func cargo_left(of_team: int) -> float:
	var f := 0.0
	for i in count:
		if alive[i] == 1 and orig_team[i] == of_team and team[i] == of_team and cargo_share[i] > 0.0:
			f += cargo_share[i] * clampf(strength[i] / maxf(strength0[i], 0.001), 0.0, 1.0)
	return clampf(f, 0.0, 1.0)


## Runs the battle to the end without drawing it (auto-resolve); `ai` = a commander per team or null.
func run_to_end(ai: Array = []) -> void:
	var limit := int(float(cfg.get("time_limit", 300)) / TICK) + 2
	while not is_over() and ticks < limit:
		for c: Variant in ai:
			if c != null:
				c.think(self)
		step()
		fx_events.clear()
