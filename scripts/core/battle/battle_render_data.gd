class_name BattleRenderData
extends RefCounted
## Turns a BattleSim state into MultiMesh buffers (built on the worker thread, uploaded by the view).
## One MultiMesh draws every unit of every kind (one combined atlas), sorted by y so units overlap
## correctly; a second one draws the arrows. Interpolation between ticks and the hop happen in the
## shaders, so the CPU touches the buffers only once per tick.
##
## Unit instance (16 floats): transform 2D (8) | color: team, hop phase, hit flash, alpha |
## custom: prev_x - x, prev_y - y, atlas cell, flags (1 = flip, 2 = moving)

const FLOATS := 16

var columns: int = 1
var kind_idle: PackedInt32Array = []          # global atlas cell of each kind's idle frame
var kind_attack: Array[PackedInt32Array] = [] # global atlas cells of each kind's attack frames
var kind_attack_ends: Array[PackedFloat32Array] = []
var kind_offset_x: PackedFloat32Array = []    # pivot correction relative to the shared quad
var kind_offset_y: PackedFloat32Array = []

var unit_buffer: PackedFloat32Array = []
var unit_visible: int = 0
var arrow_buffer: PackedFloat32Array = []
var arrow_visible: int = 0

var _order: PackedInt32Array = []
var _bucket: PackedInt32Array = []


## `row_offsets[k]` = first atlas row of kind k in the combined atlas; `ref_pivot` = the quad's pivot.
func setup(sheets: Array[BattleSheet], row_offsets: PackedInt32Array, atlas_columns: int, ref_pivot: Vector2) -> void:
	columns = atlas_columns
	for k in sheets.size():
		var s := sheets[k]
		kind_idle.append(_global(s, s.idle_frame, row_offsets[k]))
		var cells: PackedInt32Array = []
		for c in s.attack_frames:
			cells.append(_global(s, c, row_offsets[k]))
		kind_attack.append(cells)
		kind_attack_ends.append(s.attack_ends)
		kind_offset_x.append(ref_pivot.x - s.pivot.x)
		kind_offset_y.append(ref_pivot.y - s.pivot.y)


func _global(s: BattleSheet, cell: int, row_offset: int) -> int:
	return (cell / s.columns + row_offset) * columns + cell % s.columns


func build(sim: BattleSim) -> void:
	_build_units(sim)
	_build_arrows(sim)


func _build_units(sim: BattleSim) -> void:
	var n := sim.count
	# counting sort by y (integer rows), dead and fading units included, fully faded ones skipped
	var h := int(sim.height) + 2
	if _bucket.size() != h + 1:
		_bucket.resize(h + 1)
	_bucket.fill(0)
	var bucket := _bucket
	var visible := 0
	for i in n:
		if sim.alive[i] == 0 and sim.death_t[i] >= BattleSim.DEATH_FADE:
			continue
		bucket[clampi(int(sim.py[i]), 0, h - 1) + 1] += 1
		visible += 1
	for y in h:
		bucket[y + 1] += bucket[y]
	if _order.size() < visible:
		_order.resize(visible)
	var order := _order
	for i in n:
		if sim.alive[i] == 0 and sim.death_t[i] >= BattleSim.DEATH_FADE:
			continue
		var y := clampi(int(sim.py[i]), 0, h - 1)
		order[bucket[y]] = i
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
		var k := sim.kind[i]
		var p := o * FLOATS
		var cell := kind_idle[k]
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
		b[p + 8] = float(sim.team[i])
		b[p + 9] = float((i * 37) % 100) / 100.0
		b[p + 10] = clampf(sim.flash_t[i] * 8.0, 0.0, 1.0)
		b[p + 11] = alpha
		b[p + 12] = ox[i] - px[i]
		b[p + 13] = oy[i] - py[i]
		b[p + 14] = float(cell)
		b[p + 15] = float(sim.facing_left[i] + 2 * sim.moving[i])
	unit_buffer = b
	unit_visible = visible


## Arrow instance: rotated transform at the current point of its arc, custom = offset to the previous point.
func _build_arrows(sim: BattleSim) -> void:
	var n := sim.proj_count
	if arrow_buffer.size() < n * FLOATS:
		arrow_buffer.resize(maxi(n, 64) * FLOATS * 2)
	var b := arrow_buffer
	for i in n:
		var cur := _arrow_point(sim, i, sim.pr_t[i])
		var prv := _arrow_point(sim, i, maxf(sim.pr_t[i] - BattleSim.TICK, 0.0))
		var ahead := _arrow_point(sim, i, minf(sim.pr_t[i] + 0.02, sim.pr_dur[i]))
		var dir := (ahead - cur).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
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
		b[p + 14] = 0.0
		b[p + 15] = 0.0
	arrow_buffer = b
	arrow_visible = n


static func _arrow_point(sim: BattleSim, i: int, t: float) -> Vector2:
	var u := clampf(t / sim.pr_dur[i], 0.0, 1.0)
	var s := Vector2(sim.pr_sx[i], sim.pr_sy[i])
	var e := Vector2(sim.pr_ex[i], sim.pr_ey[i])
	var arc := sin(u * PI) * s.distance_to(e) * 0.18
	return s.lerp(e, u) - Vector2(0, arc)
