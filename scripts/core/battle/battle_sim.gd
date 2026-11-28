class_name BattleSim
extends RefCounted
## Real-time mass battle as plain data (no nodes): units live in packed arrays, neighbours are found
## through a uniform grid rebuilt every tick, the step is fixed (TICK) and the result depends only on
## the seed and the casts, so the same code renders a battle, auto-resolves one and runs in tests.
##
## Hot loops read and write packed arrays through locals (faster than member access). In Godot 4.7 packed
## arrays are shared by reference (assignment and arguments do not copy), so a write through a local is a
## write to the member; the trailing `px = x` style assignments are harmless no-ops kept for clarity.

const TICK := 1.0 / 20.0
const CELL := 32.0
const RETARGET_EVERY := 8           # ticks between target searches of one unit (staggered by index)
const SEARCH_RINGS := 6             # how far (in cells) a unit looks for an enemy before marching blind
const MAX_PUSH_CHECKS := 10         # neighbours checked per unit for separation
const DEATH_FADE := 1.2             # seconds a dead unit stays visible

const NO_EXCLUDE := {}

const STATE_MOVE := 0
const STATE_ATTACK := 1

# --- unit types (index = kind) ---
var kind_names: PackedStringArray = []
var k_hp: PackedFloat32Array = []
var k_dmg: PackedFloat32Array = []
var k_armor: PackedFloat32Array = []
var k_range: PackedFloat32Array = []
var k_radius: PackedFloat32Array = []
var k_speed: PackedFloat32Array = []
var k_cd: PackedFloat32Array = []
var k_proj: PackedByteArray = []
var k_proj_speed: PackedFloat32Array = []
var k_hit_time: PackedFloat32Array = []
var k_attack_len: PackedFloat32Array = []
var k_heal: PackedFloat32Array = []      # healers restore this much to an ally instead of attacking
var k_charge: PackedFloat32Array = []    # damage multiplier of the first blow after a run (1 = none)
var k_fly: PackedByteArray = []          # flyers pass over ground units (no pushing between the two)
var k_regen: PackedFloat32Array = []     # hp per second
var sheets: Array[BattleSheet] = []

# --- units ---
var count: int = 0
var px: PackedFloat32Array = []
var py: PackedFloat32Array = []
var prev_x: PackedFloat32Array = []
var prev_y: PackedFloat32Array = []
var hp: PackedFloat32Array = []
var cooldown: PackedFloat32Array = []
var anim_t: PackedFloat32Array = []
var death_t: PackedFloat32Array = []
var flash_t: PackedFloat32Array = []
var team: PackedByteArray = []
var kind: PackedByteArray = []
var alive: PackedByteArray = []
var state: PackedByteArray = []
var hit_done: PackedByteArray = []
var facing_left: PackedByteArray = []
var moving: PackedByteArray = []
var target: PackedInt32Array = []
var run_t: PackedFloat32Array = []       # seconds of uninterrupted movement (charge)
var charged: PackedByteArray = []        # this attack started from a run

# --- projectiles (arrows): straight line from start to end over `dur`, drawn with an arc ---
var proj_count: int = 0
var pr_sx: PackedFloat32Array = []
var pr_sy: PackedFloat32Array = []
var pr_ex: PackedFloat32Array = []
var pr_ey: PackedFloat32Array = []
var pr_t: PackedFloat32Array = []
var pr_dur: PackedFloat32Array = []
var pr_dmg: PackedFloat32Array = []
var pr_target: PackedInt32Array = []
var pr_kind: PackedByteArray = []        # unit kind that threw it (arrow, axe...)

# --- world ---
var width: float = 2400.0
var height: float = 1300.0
var grid_w: int = 1
var grid_h: int = 1
var cell_head: PackedInt32Array = []
var cell_next: PackedInt32Array = []
var rng := RandomNumberGenerator.new()
var time: float = 0.0
var ticks: int = 0
var alive_count: PackedInt32Array = [0, 0]
var mana: PackedFloat32Array = [60.0, 60.0]
var winner: int = -1
var mana_max: float = MANA_MAX         # campaign battles: the kingdom's mana, no regeneration
var mana_regen: float = MANA_REGEN
var hp_mult: PackedFloat32Array = [1.0, 1.0]   # per team (walls: defenders +30 %)
var fx_events: Array[Dictionary] = []   # spells cast this tick, for the view (cleared by the view)

const MANA_MAX := 100.0
const MANA_REGEN := 4.0
const SPELLS := {
	&"fireball": {"cost": 30.0, "radius": 70.0, "damage": 70.0},
	&"heal": {"cost": 25.0, "radius": 90.0, "amount": 45.0},
	&"lightning": {"cost": 35.0, "radius": 130.0, "damage": 55.0, "chain": 6, "jump": 110.0},
}


func _init(seed_value: int = 1, field_w: float = 2400.0, field_h: float = 1300.0) -> void:
	rng.seed = seed_value
	width = field_w
	height = field_h
	grid_w = int(ceil(width / CELL))
	grid_h = int(ceil(height / CELL))
	cell_head.resize(grid_w * grid_h)


## Registers unit types from a JSON file like data/units.json. Sheets give the attack timings.
func load_unit_types(path: String) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for key: String in data:
		if key.begins_with("_"):
			continue
		var d: Dictionary = data[key]
		var sheet := BattleSheet.load_from(d["sheet"])
		add_unit_type(key, d, sheet)


func add_unit_type(type_name: String, d: Dictionary, sheet: BattleSheet) -> int:
	kind_names.append(type_name)
	k_hp.append(float(d["hp"]))
	k_dmg.append(float(d["damage"]))
	k_armor.append(float(d.get("armor", 0)))
	k_range.append(float(d["range"]))
	k_radius.append(float(d["radius"]))
	k_speed.append(float(d["speed"]))
	k_cd.append(float(d["cooldown"]))
	k_proj.append(1 if d.get("projectile", false) else 0)
	k_proj_speed.append(float(d.get("projectile_speed", 300)))
	k_hit_time.append(float(sheet.event_time.get(d.get("hit_event", "hit"), sheet.attack_length * 0.5)))
	k_attack_len.append(sheet.attack_length)
	k_heal.append(float(d.get("heal", 0)))
	k_charge.append(float(d.get("charge", 1.0)))
	k_fly.append(1 if d.get("fly", false) else 0)
	k_regen.append(float(d.get("regen", 0)))
	sheets.append(sheet)
	return kind_names.size() - 1


func kind_index(type_name: String) -> int:
	return kind_names.find(type_name)


func add_unit(unit_kind: int, unit_team: int, x: float, y: float) -> int:
	var i := count
	count += 1
	px.append(x)
	py.append(y)
	prev_x.append(x)
	prev_y.append(y)
	hp.append(k_hp[unit_kind] * hp_mult[unit_team])
	cooldown.append(rng.randf() * k_cd[unit_kind])
	anim_t.append(0.0)
	death_t.append(0.0)
	flash_t.append(0.0)
	team.append(unit_team)
	kind.append(unit_kind)
	alive.append(1)
	state.append(STATE_MOVE)
	hit_done.append(0)
	facing_left.append(1 if unit_team == 1 else 0)
	moving.append(0)
	target.append(-1)
	run_t.append(0.0)
	charged.append(0)
	cell_next.append(-1)
	alive_count[unit_team] += 1
	return i


## Places an army in a block: melee in front, ranged behind. composition = {kind_index: count}.
func spawn_army(unit_team: int, composition: Dictionary, center: Vector2, spacing: float = 26.0) -> void:
	var front_dir := 1.0 if unit_team == 0 else -1.0   # team 0 faces right
	var melee: Array[int] = []
	var ranged: Array[int] = []
	for k: int in composition:
		for n in int(composition[k]):
			(ranged if k_proj[k] == 1 else melee).append(k)
	var col := 0
	for group: Array[int] in [melee, ranged]:
		var rows_per_col := int(clamp(ceil(sqrt(group.size() * 2.0)), 1, floor(height * 0.8 / spacing)))
		for n in group.size():
			var c := col + n / rows_per_col
			var r := n % rows_per_col
			var x := center.x - front_dir * c * spacing + rng.randf_range(-3, 3)
			var y := center.y + (r - rows_per_col * 0.5) * spacing + rng.randf_range(-3, 3)
			add_unit(group[n], unit_team, clampf(x, 8, width - 8), clampf(y, 8, height - 8))
		if group.size() > 0:
			col += int(ceil(group.size() / float(rows_per_col))) + 1


func is_over() -> bool:
	return winner != -1


## Queues nothing: spells resolve at once (deterministic as long as casts come between ticks).
func cast(spell: StringName, at: Vector2, caster_team: int = 0) -> bool:
	var s: Dictionary = SPELLS[spell]
	if mana[caster_team] < s["cost"] or is_over():
		return false
	mana[caster_team] -= s["cost"]
	_rebuild_grid()
	match spell:
		&"fireball":
			for i in _units_in_radius(at, s["radius"]):
				if team[i] != caster_team:
					_damage(i, s["damage"])
			fx_events.append({"spell": spell, "pos": at, "radius": s["radius"]})
		&"heal":
			for i in _units_in_radius(at, s["radius"]):
				if team[i] == caster_team:
					hp[i] = minf(hp[i] + s["amount"], k_hp[kind[i]] * hp_mult[team[i]])
			fx_events.append({"spell": spell, "pos": at, "radius": s["radius"]})
		&"lightning":
			var points: Array[Vector2] = [at]
			var from := at
			var hit := {}
			var reach: float = s["radius"]
			for n in int(s["chain"]):
				var j := _nearest_enemy_of(caster_team, from, reach, hit)
				if j < 0:
					break
				hit[j] = true
				_damage(j, s["damage"])
				from = Vector2(px[j], py[j])
				points.append(from)
				reach = s["jump"]
			fx_events.append({"spell": spell, "pos": at, "points": points})
	_update_winner()
	return true


func step() -> void:
	if is_over():
		return
	time += TICK
	ticks += 1
	for t in 2:
		mana[t] = minf(mana[t] + mana_regen * TICK, maxf(mana_max, mana[t]))
	prev_x = px.duplicate()
	prev_y = py.duplicate()
	_rebuild_grid()
	_update_units()
	_separate()
	_update_projectiles()
	_update_winner()


# ---------------------------------------------------------------- internals

func _rebuild_grid() -> void:
	cell_head.fill(-1)
	var head := cell_head
	var nxt := cell_next
	for i in count:
		if alive[i] == 0:
			continue
		var c := _cell_of(px[i], py[i])
		nxt[i] = head[c]
		head[c] = i
	cell_head = head
	cell_next = nxt


func _cell_of(x: float, y: float) -> int:
	var cx := clampi(int(x / CELL), 0, grid_w - 1)
	var cy := clampi(int(y / CELL), 0, grid_h - 1)
	return cy * grid_w + cx


func _update_units() -> void:
	# team centroids: where units with no enemy in sight march to
	var sum := [Vector2.ZERO, Vector2.ZERO]
	var n := [0, 0]
	for i in count:
		if alive[i] == 1:
			sum[team[i]] += Vector2(px[i], py[i])
			n[team[i]] += 1
	var centroid := [sum[0] / maxi(n[0], 1), sum[1] / maxi(n[1], 1)]

	var x := px
	var y := py
	var cd := cooldown
	var at := anim_t
	var tg := target
	var st := state
	var hd := hit_done
	var fl := facing_left
	var mv := moving
	var phase := ticks % RETARGET_EVERY
	for i in count:
		if alive[i] == 0:
			death_t[i] += TICK
			continue
		if flash_t[i] > 0.0:
			flash_t[i] -= TICK
		var k := kind[i]
		if k_regen[k] > 0.0:
			hp[i] = minf(hp[i] + k_regen[k] * TICK, k_hp[k] * hp_mult[team[i]])
		cd[i] -= TICK
		if k_heal[k] > 0.0 and st[i] != STATE_ATTACK:
			_update_healer(i, centroid[team[i]], phase)
			continue
		if st[i] == STATE_ATTACK:
			at[i] += TICK
			if hd[i] == 0 and at[i] >= k_hit_time[k]:
				hd[i] = 1
				var j := tg[i]
				if j >= 0 and alive[j] == 1:
					if k_heal[k] > 0.0:
						if team[j] == team[i]:
							hp[j] = minf(hp[j] + k_heal[k], k_hp[kind[j]] * hp_mult[team[j]])
							fx_events.append({"spell": &"heal", "pos": Vector2(x[j], y[j] - 16.0), "radius": 14.0})
					elif k_proj[k] == 1:
						_spawn_arrow(i, j)
					else:
						var reach := k_range[k] + k_radius[k] + k_radius[kind[j]] + 8.0
						if Vector2(x[j] - x[i], y[j] - y[i]).length_squared() <= reach * reach:
							_damage(j, k_dmg[k] * (k_charge[k] if charged[i] == 1 else 1.0))
			if at[i] >= k_attack_len[k]:
				st[i] = STATE_MOVE
			mv[i] = 0
			continue
		# search only on this unit's turn, or right after its target died; a failed search waits for
		# the next turn (tg = -2) instead of scanning the whole neighbourhood again every tick
		var j := tg[i]
		var lost := j >= 0 and alive[j] == 0
		if (i % RETARGET_EVERY) == phase or lost or j == -1:
			j = _nearest_enemy_of(team[i], Vector2(x[i], y[i]), CELL * SEARCH_RINGS, NO_EXCLUDE)
			tg[i] = j if j >= 0 else -2
		var goal: Vector2
		var dist := 0.0
		if j >= 0:
			goal = Vector2(x[j], y[j])
			var reach := k_range[k] + k_radius[k] + k_radius[kind[j]]
			var d := goal - Vector2(x[i], y[i])
			dist = d.length()
			fl[i] = 1 if d.x < 0.0 else 0
			if dist <= reach:
				mv[i] = 0
				if cd[i] <= 0.0:
					st[i] = STATE_ATTACK
					at[i] = 0.0
					hd[i] = 0
					cd[i] = k_cd[k] * rng.randf_range(0.9, 1.15)
					charged[i] = 1 if run_t[i] >= 0.8 else 0
				run_t[i] = 0.0
				continue
		elif n[1 - team[i]] == 0:
			mv[i] = 0
			continue
		else:
			goal = centroid[1 - team[i]]
			dist = goal.distance_to(Vector2(x[i], y[i]))
			if dist < 1.0:
				mv[i] = 0
				continue
		var stepv := (goal - Vector2(x[i], y[i])) / maxf(dist, 0.001) * minf(k_speed[k] * TICK, dist)
		x[i] += stepv.x
		y[i] += stepv.y
		if absf(stepv.x) > 0.05:
			fl[i] = 1 if stepv.x < 0.0 else 0
		mv[i] = 1
		run_t[i] += TICK
	px = x
	py = y
	cooldown = cd
	anim_t = at
	target = tg
	state = st
	hit_done = hd
	facing_left = fl
	moving = mv


## Healers walk to the most wounded ally in reach and heal it (the "attack" clip, event `cast`);
## with nobody to heal they stay with their army.
func _update_healer(i: int, home: Vector2, phase: int) -> void:
	var k := kind[i]
	var j := target[i]
	if j < 0 or alive[j] == 0 or team[j] != team[i] or hp[j] >= k_hp[kind[j]] * hp_mult[team[j]] * 0.95 \
			or (i % RETARGET_EVERY) == phase:
		j = _most_wounded_ally(i, k_range[k] * 2.5)
		target[i] = j
	var here := Vector2(px[i], py[i])
	var goal := home
	if j >= 0:
		goal = Vector2(px[j], py[j])
		var dist := here.distance_to(goal)
		facing_left[i] = 1 if goal.x < here.x else 0
		if dist <= k_range[k]:
			moving[i] = 0
			if cooldown[i] <= 0.0:
				state[i] = STATE_ATTACK
				anim_t[i] = 0.0
				hit_done[i] = 0
				cooldown[i] = k_cd[k] * rng.randf_range(0.9, 1.15)
			return
	var d := goal.distance_to(here)
	if d < 40.0:
		moving[i] = 0
		return
	var stepv := (goal - here) / d * minf(k_speed[k] * TICK, d)
	px[i] += stepv.x
	py[i] += stepv.y
	facing_left[i] = 1 if stepv.x < 0.0 else 0
	moving[i] = 1


## The ally (not `i`) with the lowest share of health under 90 % within `max_dist`, or -1.
func _most_wounded_ally(i: int, max_dist: float) -> int:
	var t := team[i]
	var from := Vector2(px[i], py[i])
	var r := int(ceil(max_dist / CELL))
	var cx := clampi(int(from.x / CELL), 0, grid_w - 1)
	var cy := clampi(int(from.y / CELL), 0, grid_h - 1)
	var best := -1
	var best_share := 0.9
	var max2 := max_dist * max_dist
	for gy in range(maxi(cy - r, 0), mini(cy + r, grid_h - 1) + 1):
		for gx in range(maxi(cx - r, 0), mini(cx + r, grid_w - 1) + 1):
			var j := cell_head[gy * grid_w + gx]
			while j >= 0:
				if j != i and team[j] == t:
					var share := hp[j] / (k_hp[kind[j]] * hp_mult[t])
					if share < best_share:
						var dx := px[j] - from.x
						var dy := py[j] - from.y
						if dx * dx + dy * dy <= max2:
							best_share = share
							best = j
				j = cell_next[j]
	return best


## Pushes overlapping units apart (each unit moves itself by half the overlap).
func _separate() -> void:
	var x := px
	var y := py
	var head := cell_head
	var nxt := cell_next
	for i in count:
		if alive[i] == 0:
			continue
		var ri := k_radius[kind[i]]
		var cx := clampi(int(x[i] / CELL), 0, grid_w - 1)
		var cy := clampi(int(y[i] / CELL), 0, grid_h - 1)
		var checks := 0
		var push_x := 0.0
		var push_y := 0.0
		for oy in range(-1, 2):
			var gy := cy + oy
			if gy < 0 or gy >= grid_h:
				continue
			for ox in range(-1, 2):
				var gx := cx + ox
				if gx < 0 or gx >= grid_w:
					continue
				var j := head[gy * grid_w + gx]
				while j >= 0 and checks < MAX_PUSH_CHECKS:
					if j != i and k_fly[kind[j]] == k_fly[kind[i]]:
						checks += 1
						var dx := x[i] - x[j]
						var dy := y[i] - y[j]
						var min_d := ri + k_radius[kind[j]]
						var d2 := dx * dx + dy * dy
						if d2 < min_d * min_d:
							var d := sqrt(d2)
							if d < 0.01:
								# same spot: a direction from the pair, opposite for the two units
								var a := mini(i, j)
								var ang := float(((a * 73856093) ^ (maxi(i, j) * 19349663)) % 6283) / 1000.0
								var sgn := 1.0 if i == a else -1.0
								dx = cos(ang) * sgn
								dy = sin(ang) * sgn
								d = 1.0
							var overlap := (min_d - d) * 0.5
							push_x += dx / d * overlap
							push_y += dy / d * overlap
					j = nxt[j]
		x[i] = clampf(x[i] + push_x, 4.0, width - 4.0)
		y[i] = clampf(y[i] + push_y, 4.0, height - 4.0)
	px = x
	py = y


## Nearest living enemy of `of_team` within `max_dist`, ring by ring over the grid. -1 if none.
func _nearest_enemy_of(of_team: int, from: Vector2, max_dist: float, exclude: Dictionary) -> int:
	var cx := clampi(int(from.x / CELL), 0, grid_w - 1)
	var cy := clampi(int(from.y / CELL), 0, grid_h - 1)
	var rings := int(ceil(max_dist / CELL))
	var best := -1
	var best_d2 := max_dist * max_dist
	var found_ring := -1
	for r in rings + 1:
		if found_ring >= 0 and r > found_ring + 1:
			break
		for gy in range(cy - r, cy + r + 1):
			if gy < 0 or gy >= grid_h:
				continue
			var edge_row := gy == cy - r or gy == cy + r
			var gx := cx - r
			while gx <= cx + r:
				if gx >= 0 and gx < grid_w:
					var j := cell_head[gy * grid_w + gx]
					while j >= 0:
						if team[j] != of_team and not exclude.has(j):
							var dx := px[j] - from.x
							var dy := py[j] - from.y
							var d2 := dx * dx + dy * dy
							if d2 < best_d2:
								best_d2 = d2
								best = j
								if found_ring < 0:
									found_ring = r
						j = cell_next[j]
				# inner rows: only the two edge cells of the ring
				gx += 1 if edge_row or r == 0 else 2 * r
	return best


func _units_in_radius(at: Vector2, radius: float) -> PackedInt32Array:
	var out: PackedInt32Array = []
	var r2 := radius * radius
	var c0x := clampi(int((at.x - radius) / CELL), 0, grid_w - 1)
	var c1x := clampi(int((at.x + radius) / CELL), 0, grid_w - 1)
	var c0y := clampi(int((at.y - radius) / CELL), 0, grid_h - 1)
	var c1y := clampi(int((at.y + radius) / CELL), 0, grid_h - 1)
	for gy in range(c0y, c1y + 1):
		for gx in range(c0x, c1x + 1):
			var j := cell_head[gy * grid_w + gx]
			while j >= 0:
				var dx := px[j] - at.x
				var dy := py[j] - at.y
				if dx * dx + dy * dy <= r2:
					out.append(j)
				j = cell_next[j]
	return out


func _damage(i: int, amount: float) -> void:
	if alive[i] == 0:
		return
	hp[i] -= maxf(amount - k_armor[kind[i]], amount * 0.2)
	flash_t[i] = 0.12
	if hp[i] <= 0.0:
		alive[i] = 0
		death_t[i] = 0.0
		alive_count[team[i]] -= 1


func _spawn_arrow(from: int, to: int) -> void:
	var sx := px[from]
	var sy := py[from] - 20.0
	# lead the target a little and scatter: arrows can miss
	var ex := px[to] + rng.randf_range(-10, 10)
	var ey := py[to] + rng.randf_range(-8, 8)
	var dist := Vector2(ex - sx, ey - sy).length()
	pr_sx.append(sx)
	pr_sy.append(sy)
	pr_ex.append(ex)
	pr_ey.append(ey)
	pr_t.append(0.0)
	pr_dur.append(maxf(dist / k_proj_speed[kind[from]], 0.15))
	pr_dmg.append(k_dmg[kind[from]])
	pr_target.append(to)
	pr_kind.append(kind[from])
	proj_count += 1


func _update_projectiles() -> void:
	var i := 0
	while i < proj_count:
		pr_t[i] += TICK
		if pr_t[i] >= pr_dur[i]:
			var j := pr_target[i]
			if j >= 0 and alive[j] == 1:
				var dx := px[j] - pr_ex[i]
				var dy := py[j] - pr_ey[i]
				var r := k_radius[kind[j]] + 6.0
				if dx * dx + dy * dy <= r * r:
					_damage(j, pr_dmg[i])
			_remove_projectile(i)
			continue
		i += 1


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
	proj_count = last


func _update_winner() -> void:
	if alive_count[0] <= 0 and alive_count[1] <= 0:
		winner = 2
	elif alive_count[1] <= 0:
		winner = 0
	elif alive_count[0] <= 0:
		winner = 1


## Living soldiers of a team by unit type name ({"knight": 12, ...}).
func survivors(of_team: int) -> Dictionary:
	var out := {}
	for i in count:
		if alive[i] == 1 and team[i] == of_team:
			var k := kind_names[kind[i]]
			out[k] = int(out.get(k, 0)) + 1
	return out
