class_name BattleRenderData
extends RefCounted
## Turns a BattleSim state into MultiMesh buffers (built on the worker thread, uploaded by the view).
## One MultiMesh draws every unit of every kind (one combined atlas), sorted by y so units overlap
## correctly; a second one draws the arrows. Interpolation between ticks and the hop happen in the
## shaders, so the CPU touches the buffers only once per tick.
##
## Unit instance (16 floats): transform 2D (8) | color: team, hop phase, hit flash, alpha |
## custom: prev_x - x, prev_y - y, atlas cell, flags (1 = flip, 2 = moving, 4 = flying,
## 8 × armour upgrade tier 0..3, 32 × damage upgrade tier 0..3 — technologies and the Forge: the shader's glint)
## All frames sit in equal atlas cells with every unit's ground point (pivot) at the same spot, so 64 px and
## 96 px units share one quad; flyers are sorted after (above) ground units and loop their idle (wing flaps).

const FLOATS := 16

var columns: int = 1
var kind_idle: PackedInt32Array = []          # global atlas cell of each kind's idle frame
var kind_attack: Array[PackedInt32Array] = [] # global atlas cells of each kind's attack frames
var kind_attack_ends: Array[PackedFloat32Array] = []
var kind_offset_x: PackedFloat32Array = []    # pivot correction relative to the shared quad
var kind_offset_y: PackedFloat32Array = []
var kind_fly: PackedByteArray = []
var kind_axe: PackedByteArray = []   # spinning axe instead of an arrow
var kind_recolor: PackedByteArray = []   # wears the royal blue that turns crimson on the enemy (Kingdom of Light)
var kind_idle_cells: Array[PackedInt32Array] = []
var kind_idle_ends: Array[PackedFloat32Array] = []
var kind_idle_len: PackedFloat32Array = []

var unit_buffer: PackedFloat32Array = []
var unit_visible: int = 0
var arrow_buffer: PackedFloat32Array = []
var arrow_visible: int = 0
var shadow_buffer: PackedFloat32Array = []   # one soft ellipse on the ground under every missile

# the terrain's decorations: static instances sorted together with the units (index >= sim.count in _order)
var prop_x := PackedFloat32Array()
var prop_y := PackedFloat32Array()
var prop_cell := PackedInt32Array()

var _order: PackedInt32Array = []
var _bucket: PackedInt32Array = []


## `row_offsets[k]` / `col_offsets[k]` = where kind k's sheet starts in the combined atlas (in cells);
## `ref_pivot` = the quad's pivot.
func setup(sheets: Array[BattleSheet], row_offsets: PackedInt32Array, atlas_columns: int, ref_pivot: Vector2,
		col_offsets: PackedInt32Array = PackedInt32Array()) -> void:
	columns = atlas_columns
	_col_offsets = col_offsets
	for k in sheets.size():
		var s := sheets[k]
		_k = k
		kind_idle.append(_global(s, s.idle_frame, row_offsets[k]))
		var cells: PackedInt32Array = []
		for c in s.attack_frames:
			cells.append(_global(s, c, row_offsets[k]))
		kind_attack.append(cells)
		kind_attack_ends.append(s.attack_ends)
		kind_offset_x.append(0.0)   # the atlas already aligns every frame on the shared pivot
		kind_offset_y.append(0.0)
		var idle_cells: PackedInt32Array = []
		for c in s.idle_frames:
			idle_cells.append(_global(s, c, row_offsets[k]))
		kind_idle_cells.append(idle_cells)
		kind_idle_ends.append(s.idle_ends)
		kind_idle_len.append(s.idle_length)
	kind_fly.resize(sheets.size())


func set_flyers(fly: PackedByteArray) -> void:
	kind_fly = fly


## Trees, rocks, bushes: `first_kind` = index of the first prop sheet (after the unit kinds) in setup().
func set_props(terrain: BattleTerrain, first_kind: int) -> void:
	_prop_terrain = terrain
	_prop_first = first_kind
	_prop_version = terrain.props_version
	prop_x = terrain.prop_x.duplicate()
	prop_y = terrain.prop_y.duplicate()
	prop_cell.resize(prop_x.size())
	for p in prop_x.size():
		prop_cell[p] = kind_idle[first_kind + terrain.prop_kind[p]]


func set_recolor(recolor: PackedByteArray) -> void:
	kind_recolor = recolor


func set_axes(axe: PackedByteArray) -> void:
	kind_axe = axe


var _prop_terrain: BattleTerrain = null   # set_props(): refreshed when a prop changes (a wall breach)
var _prop_first := 0
var _prop_version := 0
var _col_offsets := PackedInt32Array()
var _k := 0   # the kind setup() is converting (for its column offset)


func _global(s: BattleSheet, cell: int, row_offset: int) -> int:
	var col := _col_offsets[_k] if _k < _col_offsets.size() else 0
	return (cell / s.columns + row_offset) * columns + cell % s.columns + col


## Upgrade tiers from technologies (0..3) for the shader: armour per team, damage per team * 4 + class.
static func upgrade_tiers(sim: BattleSim) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(10)
	for t in 2:
		out[8 + t] = clampi(roundi(sim.tech_armor[t]), 0, 3)
		for c in 4:
			var d := sim.tech_dmg[t * 4 + c] + (sim.tech_v(t, "hp_cavalry") if c == Research.CLASS_CAVALRY else 0.0)
			out[t * 4 + c] = clampi(ceili(d * 10.0 - 0.01), 0, 3)
	return out


func build(sim: BattleSim) -> void:
	_tiers = upgrade_tiers(sim)
	if _prop_terrain != null and _prop_terrain.props_version != _prop_version:
		set_props(_prop_terrain, _prop_first)
	_build_units(sim)
	_build_arrows(sim)


var _tiers := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0])


func _build_units(sim: BattleSim) -> void:
	var n := sim.count
	# counting sort by y (integer rows), dead and fading units included, fully faded ones skipped
	var h := int(sim.height) + 2
	var span := h * 2   # flyers use keys h..2h-1: drawn after every ground unit
	if _bucket.size() != span + 1:
		_bucket.resize(span + 1)
	_bucket.fill(0)
	var bucket := _bucket
	var visible := 0
	for i in n:
		if sim.alive[i] == 0 and sim.death_t[i] >= BattleSim.DEATH_FADE:
			continue
		bucket[_key(sim, i, h) + 1] += 1
		visible += 1
	var props := prop_x.size()
	for p in props:
		bucket[clampi(int(prop_y[p]), 0, h - 1) + 1] += 1
	visible += props
	for y in span:
		bucket[y + 1] += bucket[y]
	if _order.size() < visible:
		_order.resize(visible)
	var order := _order
	for i in n:
		if sim.alive[i] == 0 and sim.death_t[i] >= BattleSim.DEATH_FADE:
			continue
		var y := _key(sim, i, h)
		order[bucket[y]] = i
		bucket[y] += 1
	for p in props:
		var y := clampi(int(prop_y[p]), 0, h - 1)
		order[bucket[y]] = n + p
		bucket[y] += 1
	_order = order
	_bucket = bucket

	if unit_buffer.size() < visible * FLOATS:
		unit_buffer.resize(maxi(visible, 64) * FLOATS * 2)
	var b := unit_buffer
	var px := sim.px
	var py := sim.py
	var ox := sim.prev_x
	var oy := sim.prev_y
	for o in visible:
		var i := order[o]
		var p := o * FLOATS
		if i >= n:   # a tree / rock: still, no team colour
			_write_prop(b, p, i - n)
			continue
		var k := sim.kind[i]
		var cell := kind_idle[k]
		var fly := kind_fly[k] == 1
		if fly and not kind_idle_cells[k].is_empty():
			var ends := kind_idle_ends[k]
			var t := fmod(sim.time + float((i * 37) % 100) / 100.0 * kind_idle_len[k], kind_idle_len[k])
			var f := 0
			while f < ends.size() - 1 and t >= ends[f]:
				f += 1
			cell = kind_idle_cells[k][f]
		if sim.state[i] == BattleSim.STATE_ATTACK and sim.alive[i] == 1:
			var ends := kind_attack_ends[k]
			var t := sim.anim_t[i]
			var f := 0
			while f < ends.size() - 1 and t >= ends[f]:
				f += 1
			cell = kind_attack[k][f]
		var alpha := 1.0
		if sim.alive[i] == 0:
			alpha = 1.0 - sim.death_t[i] / BattleSim.DEATH_FADE
		b[p] = 1.0
		b[p + 1] = 0.0
		b[p + 2] = 0.0
		b[p + 3] = px[i] + kind_offset_x[k]
		b[p + 4] = 0.0
		b[p + 5] = 1.0
		b[p + 6] = 0.0
		b[p + 7] = py[i] + kind_offset_y[k]
		# 0 = team 0; 1 = team 1, its blue cloth turns crimson; 2 = team 1, nothing to recolour
		var t := float(sim.team[i])
		if t > 0.5 and (kind_recolor.size() <= k or kind_recolor[k] == 0):
			t = 2.0
		b[p + 8] = t
		b[p + 9] = float((i * 37) % 100) / 100.0 if sim.k_structure[k] == 0 else -1.0
		# hit flash (white); negative = a tint: -1 poisoned (green), -2 burning (orange), -3 charmed (pink)
		var tint := clampf(sim.flash_t[i] * 8.0, 0.0, 1.0)
		if sim.flash_t[i] <= 0.0:
			if sim.charm_t[i] > 0.0:
				tint = -3.0
			elif sim.poison_t[i] > 0.0:
				tint = -2.0 if sim.on_fire[i] == 1 else -1.0
			elif sim.shield_t[i] > 0.0:
				tint = -4.0   # runic shield (gold)
		b[p + 10] = tint
		b[p + 11] = alpha
		b[p + 12] = ox[i] - px[i]
		b[p + 13] = oy[i] - py[i]
		b[p + 14] = float(cell)
		var tm := sim.team[i]
		b[p + 15] = float(sim.facing_left[i] + 2 * sim.moving[i] + (4 if fly else 0)
				+ 8 * _tiers[8 + tm] + 32 * _tiers[tm * 4 + sim.k_class[k]])
	unit_buffer = b
	unit_visible = visible


func _write_prop(b: PackedFloat32Array, p: int, q: int) -> void:
	b[p] = 1.0
	b[p + 1] = 0.0
	b[p + 2] = 0.0
	b[p + 3] = prop_x[q]
	b[p + 4] = 0.0
	b[p + 5] = 1.0
	b[p + 6] = 0.0
	b[p + 7] = prop_y[q]
	b[p + 8] = 0.0
	b[p + 9] = -1.0   # no team outline
	b[p + 10] = 0.0
	b[p + 11] = 1.0
	b[p + 12] = 0.0
	b[p + 13] = 0.0
	b[p + 14] = float(prop_cell[q])
	b[p + 15] = float(q % 2)   # every other one mirrored: less repetition


func _key(sim: BattleSim, i: int, h: int) -> int:
	return clampi(int(sim.py[i]), 0, h - 1) + (h if kind_fly[sim.kind[i]] == 1 else 0)


## Arrow instance: rotated transform at the current point of its arc, custom = offset to the previous point.
func _build_arrows(sim: BattleSim) -> void:
	var n := sim.proj_count
	if arrow_buffer.size() < n * FLOATS:
		arrow_buffer.resize(maxi(n, 64) * FLOATS * 2)
		shadow_buffer.resize(arrow_buffer.size())
	var b := arrow_buffer
	var sb := shadow_buffer
	for i in n:
		var cur := _arrow_point(sim, i, sim.pr_t[i])
		var prv := _arrow_point(sim, i, maxf(sim.pr_t[i] - BattleSim.TICK, 0.0))
		var ahead := _arrow_point(sim, i, minf(sim.pr_t[i] + 0.02, sim.pr_dur[i]))
		var dir := (ahead - cur).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		var look := kind_axe[sim.pr_kind[i]] if kind_axe.size() > sim.pr_kind[i] else 0   # 0 arrow, 1 axe, 3 orb
		var axe := look == 1
		if axe:
			dir = dir.rotated(sim.pr_t[i] * 18.0)   # it spins
		var p := i * FLOATS
		b[p] = dir.x
		b[p + 1] = -dir.y
		b[p + 2] = 0.0
		b[p + 3] = cur.x
		b[p + 4] = dir.y
		b[p + 5] = dir.x
		b[p + 6] = 0.0
		b[p + 7] = cur.y
		b[p + 8] = 1.0
		b[p + 9] = 1.0
		b[p + 10] = 1.0
		b[p + 11] = 1.0
		b[p + 12] = prv.x - cur.x
		b[p + 13] = prv.y - cur.y
		b[p + 14] = float(look)
		b[p + 15] = float(_tiers[sim.pr_team[i] * 4 + Research.CLASS_RANGED]) if sim.pr_team.size() > i else 0.0   # fire arrows
		# its shadow: where it is above the ground (no arc), smaller and fainter the higher it flies
		var u := clampf(sim.pr_t[i] / sim.pr_dur[i], 0.0, 1.0)
		var ground := Vector2(sim.pr_sx[i], sim.pr_sy[i] + 20.0).lerp(Vector2(sim.pr_ex[i], sim.pr_ey[i]), u)
		var ground_prev := Vector2(sim.pr_sx[i], sim.pr_sy[i] + 20.0).lerp(Vector2(sim.pr_ex[i], sim.pr_ey[i]),
				clampf((sim.pr_t[i] - BattleSim.TICK) / sim.pr_dur[i], 0.0, 1.0))
		var lift := 1.0 - sin(u * PI) * 0.45
		sb[p] = lift
		sb[p + 1] = 0.0
		sb[p + 2] = 0.0
		sb[p + 3] = ground.x
		sb[p + 4] = 0.0
		sb[p + 5] = lift
		sb[p + 6] = 0.0
		sb[p + 7] = ground.y
		sb[p + 8] = 0.0
		sb[p + 9] = 0.0
		sb[p + 10] = 0.0
		sb[p + 11] = 0.35 * lift
		sb[p + 12] = ground_prev.x - ground.x
		sb[p + 13] = ground_prev.y - ground.y
		sb[p + 14] = 2.0
		sb[p + 15] = 0.0
	arrow_buffer = b
	shadow_buffer = sb
	arrow_visible = n


static func _arrow_point(sim: BattleSim, i: int, t: float) -> Vector2:
	var u := clampf(t / sim.pr_dur[i], 0.0, 1.0)
	var s := Vector2(sim.pr_sx[i], sim.pr_sy[i])
	var e := Vector2(sim.pr_ex[i], sim.pr_ey[i])
	var arc := sin(u * PI) * s.distance_to(e) * 0.18
	return s.lerp(e, u) - Vector2(0, arc)
