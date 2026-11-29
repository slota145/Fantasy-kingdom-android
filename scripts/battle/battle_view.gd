class_name BattleView
extends Node2D
## Draws a BattleSim: one MultiMesh for all units (combined atlas, y-sorted), one for arrows, and the
## spell effects. Fed with buffers from BattleRenderData; does no per-unit work itself.

const UNIT_SHADER := preload("res://assets/shaders/battle_unit.gdshader")
const ARROW_SHADER := preload("res://assets/shaders/battle_arrow.gdshader")

var _units: MultiMeshInstance2D
var _arrows: MultiMeshInstance2D
var _shadows: MultiMeshInstance2D
var _unit_mat: ShaderMaterial
var prop_blight := Vector2.ZERO   # set before setup(): withered / charred trees (BattleSim setup "blight")
var _arrow_mat: ShaderMaterial
var _fx: Array[Dictionary] = []


## Builds the combined atlas from the sim's sheets: every frame is copied into an equal cell so that all units'
## ground points (pivots) coincide — big (96 px) and normal (64 px) units then share one quad.
## `prop_sheets`: the terrain's decorations (trees, rocks...), drawn in the same y-sorted MultiMesh as the units.
func setup(sim: BattleSim, base_paths: PackedStringArray, render_data: BattleRenderData,
		prop_sheets: Array[BattleSheet] = []) -> void:
	var sheets: Array[BattleSheet] = sim.sheets.duplicate()
	sheets.append_array(prop_sheets)
	# only the kinds in this battle get atlas rows (all races' sprites together would exceed the 8192 px texture
	# limit of many phones): the units present, what necromancers raise, and every prop
	var used := PackedByteArray()
	used.resize(sheets.size())
	for i in sim.count:
		used[sim.kind[i]] = 1
	for k in sim.kind_names.size():
		if used[k] == 1 and sim.k_raise[k] >= 0:
			used[sim.k_raise[k]] = 1
	for k in range(sim.kind_names.size(), sheets.size()):
		used[k] = 1
	var ref := Vector2.ZERO
	for k in sheets.size():
		if used[k] == 1:
			ref.x = maxf(ref.x, sheets[k].pivot.x)
			ref.y = maxf(ref.y, sheets[k].pivot.y)
	var cell := Vector2i.ZERO
	var columns := 1
	for k in sheets.size():
		if used[k] == 1:
			var sh := sheets[k]
			cell.x = maxi(cell.x, int(ceil(ref.x - sh.pivot.x)) + sh.frame_size)
			cell.y = maxi(cell.y, int(ceil(ref.y - sh.pivot.y)) + sh.frame_size)
			columns = maxi(columns, sh.columns)
	# sheets packed into LANES side by side (each new sheet into the lowest lane): about 4096 px each way at most
	var lane_w := columns
	columns = lane_w * LANES
	var lane_rows := PackedInt32Array()
	lane_rows.resize(LANES)
	var row_offsets: PackedInt32Array = []
	var col_offsets: PackedInt32Array = []
	for k in sheets.size():
		var lane := 0
		for l in LANES:
			if lane_rows[l] < lane_rows[lane]:
				lane = l
		row_offsets.append(lane_rows[lane])   # an unused kind takes no rows: it is never drawn
		col_offsets.append(lane * lane_w)
		if used[k] == 1:
			lane_rows[lane] += sheets[k].rows
	var total_rows := 0
	for l in LANES:
		total_rows = maxi(total_rows, lane_rows[l])
	var atlas := Image.create_empty(columns * cell.x, total_rows * cell.y, false, Image.FORMAT_RGBA8)
	var fly := PackedByteArray()
	for k in sheets.size():
		var sh := sheets[k]
		if used[k] == 0:
			fly.append(sim.k_fly[k] if k < sim.k_fly.size() else 0)
			continue
		var path := sh.base_path if sh.base_path != "" or k >= base_paths.size() else base_paths[k]
		var img := (load(path + ".png") as Texture2D).get_image()
		img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		var off := Vector2i(int(round(ref.x - sh.pivot.x)), int(round(ref.y - sh.pivot.y)))
		for r in sh.rows:
			for c in sh.columns:
				var src := Rect2i(c * sh.frame_size, r * sh.frame_size, sh.frame_size, sh.frame_size)
				var dst := Vector2i((col_offsets[k] + c) * cell.x, (row_offsets[k] + r) * cell.y) + off
				atlas.blit_rect(img, src, dst)
		fly.append(sim.k_fly[k] if k < sim.k_fly.size() else 0)
	render_data.setup(sheets, row_offsets, columns, ref, col_offsets)
	render_data.set_flyers(fly)
	if sim.terrain != null:
		render_data.set_props(sim.terrain, sim.sheets.size())
	var recolor := PackedByteArray()
	for k in sim.kind_names:
		recolor.append(1 if GameData.unit(k).get("race", "") == "light" else 0)
	render_data.set_recolor(recolor)
	var axes := PackedByteArray()
	for k in sim.kind_names:
		axes.append({"axe": 1, "orb": 3, "breath": 4, "fireball": 5, "bullet": 6, "bomb": 7, "shell": 8}.get(
				GameData.unit(k).get("missile", "arrow"), 0))   # missile look
	render_data.set_axes(axes)

	_unit_mat = ShaderMaterial.new()
	_unit_mat.shader = UNIT_SHADER
	_unit_mat.set_shader_parameter("atlas", ImageTexture.create_from_image(atlas))
	_unit_mat.set_shader_parameter("cell_uv", Vector2(1.0 / columns, 1.0 / total_rows))
	_unit_mat.set_shader_parameter("columns", float(columns))
	_unit_mat.set_shader_parameter("prop_blight", prop_blight)
	_unit_mat.set_shader_parameter("texel", Vector2(1.0 / atlas.get_width(), 1.0 / atlas.get_height()))
	_units = _make_multimesh(_quad(-ref, Vector2(cell)), _unit_mat)

	_arrow_mat = ShaderMaterial.new()
	_arrow_mat.shader = ARROW_SHADER
	_shadows = _make_multimesh(_quad(Vector2(-6, -3), Vector2(12, 6)), _arrow_mat)
	move_child(_shadows, 0)   # under the units
	_arrows = _make_multimesh(_quad(Vector2(-12, -6), Vector2(24, 12)), _arrow_mat)
	_arrows.z_index = 1
	# the buffers are uploaded raw (multimesh_set_buffer), so the bounds Godot culls with would stay those of the
	# first upload: missiles fired elsewhere later were culled as off-screen. Bounds = the whole field.
	var bounds := AABB(Vector3(-200, -200, 0), Vector3(sim.width + 400, sim.height + 400, 0))
	for node: MultiMeshInstance2D in [_units, _arrows, _shadows]:
		node.multimesh.custom_aabb = bounds


func _make_multimesh(mesh: Mesh, mat: ShaderMaterial) -> MultiMeshInstance2D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	var node := MultiMeshInstance2D.new()
	node.multimesh = mm
	node.material = mat
	add_child(node)
	return node


static func _quad(origin: Vector2, size: Vector2) -> ArrayMesh:
	var verts := PackedVector2Array([origin, origin + Vector2(size.x, 0), origin + size, origin + Vector2(0, size.y)])
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Uploads one tick's buffers (main thread).
func upload(data: BattleRenderData) -> void:
	_upload(_units.multimesh, data.unit_buffer, data.unit_visible)
	_upload(_arrows.multimesh, data.arrow_buffer, data.arrow_visible)
	_upload(_shadows.multimesh, data.shadow_buffer, data.arrow_visible)


static func _upload(mm: MultiMesh, buffer: PackedFloat32Array, visible: int) -> void:
	# the buffer only grows (capacity = 2x the need), so the MultiMesh is reallocated rarely
	var capacity := buffer.size() / BattleRenderData.FLOATS
	if capacity == 0:
		mm.visible_instance_count = 0
		return
	if mm.instance_count != capacity:
		mm.instance_count = capacity
	RenderingServer.multimesh_set_buffer(mm.get_rid(), buffer)
	mm.visible_instance_count = visible


func set_interp(alpha: float) -> void:
	_unit_mat.set_shader_parameter("interp", alpha)
	_arrow_mat.set_shader_parameter("interp", alpha)


const MAX_FX := 160   # big battles throw hundreds of arrows: older small effects are dropped
const LANES := 3   # atlas lanes side by side


func add_effects(events: Array[Dictionary]) -> void:
	for e in events:
		var fx := e.duplicate()
		fx["age"] = 0.0
		fx["life"] = 0.8 if e["spell"] == &"raise" or e["spell"] == &"charm" or e["spell"] == &"runes" \
				else 0.9 if e["spell"] == &"smoke" else 0.35 if e["spell"] == &"impact" else (0.45 if e["spell"] == &"beam" else (1.4 if e["spell"] == &"gate_down" else 0.6))
		_fx.append(fx)
	if _fx.size() > MAX_FX:
		_fx = _fx.slice(_fx.size() - MAX_FX)


func _process(delta: float) -> void:
	if _fx.is_empty():
		return
	for fx in _fx:
		fx["age"] += delta
	_fx = _fx.filter(func(fx: Dictionary) -> bool: return fx["age"] < fx["life"])
	queue_redraw()


func _draw() -> void:
	for fx in _fx:
		var k: float = fx["age"] / fx["life"]
		match fx["spell"]:
			&"impact":
				var p: Vector2 = fx["pos"]
				if float(fx.get("burst", 0.0)) > 0.0 and fx.get("poison", false):   # a poison cloud / a burst of flames
					var cloud := Color(1.0, 0.5, 0.12) if fx.get("fire", false) else Color(0.5, 0.85, 0.3)
					for n in 5:
						var a := float(n) * 1.25
						draw_circle(p + Vector2(cos(a), sin(a) * 0.6) * fx["burst"] * 0.5 * (0.4 + k),
								fx["burst"] * 0.45 * (0.6 + 0.4 * k), Color(cloud.r, cloud.g, cloud.b, 0.32 * (1.0 - k)))
				elif float(fx.get("burst", 0.0)) > 0.0:   # a bursting bolt: a violet-green ring of its reach
					draw_circle(p, fx["burst"] * (0.5 + 0.5 * k), Color(0.55, 0.3, 0.8, 0.35 * (1.0 - k)))
					draw_arc(p, fx["burst"] * (0.5 + 0.5 * k), 0, TAU, 24, Color(0.5, 1.0, 0.6, 0.9 * (1.0 - k)), 2.0)
				elif fx["hit"]:   # a spark: a small star that flashes and fades
					var r := 3.0 + 6.0 * k
					var col := Color(1.0, 0.95, 0.7, 1.0 - k) if not fx["axe"] else Color(1.0, 0.85, 0.6, 1.0 - k)
					draw_line(p - Vector2(r, 0), p + Vector2(r, 0), col, 2.0)
					draw_line(p - Vector2(0, r), p + Vector2(0, r), col, 2.0)
					draw_circle(p, 2.5 * (1.0 - k), Color(1, 1, 1, 1.0 - k))
				else:   # a miss: a little puff of dust where it lands
					draw_circle(p + Vector2(-3, -2 - 4 * k), 3.0 + 3.0 * k, Color(0.85, 0.8, 0.65, 0.5 * (1.0 - k)))
					draw_circle(p + Vector2(3, -1 - 3 * k), 2.5 + 2.5 * k, Color(0.85, 0.8, 0.65, 0.4 * (1.0 - k)))
			&"beam":
				var col := Color(1.0, 0.9, 0.45) if fx["kind"] == "light" else (Color(0.55, 1.0, 0.6) if fx["kind"] == "death" \
					else (Color(1.0, 0.45, 0.8) if fx["kind"] == "charm" else Color(0.5, 1.0, 0.45)))
				if fx["kind"] == "death":   # necromancy: a violet beam with a green core
					draw_line(fx["from"], fx["to"], Color(0.6, 0.3, 0.85, 0.4 * (1.0 - k)), 9.0)
				draw_line(fx["from"], fx["to"], Color(col.r, col.g, col.b, 0.35 * (1.0 - k)), 7.0)
				draw_line(fx["from"], fx["to"], Color(1, 1, 1, 0.85 * (1.0 - k)), 2.0)
				draw_circle(fx["to"], 7.0 * (1.0 - k) + 3.0, Color(col.r, col.g, col.b, 0.5 * (1.0 - k)))
			&"smoke":   # black powder: grey puffs drifting up from the muzzle
				var p: Vector2 = fx["pos"]
				for n in 3:
					draw_circle(p + Vector2(float(n - 1) * 5.0, -10.0 * k - float(n) * 3.0), 4.0 + 5.0 * k,
							Color(0.82, 0.8, 0.84, 0.55 * (1.0 - k)))
			&"runes":   # golden runes rising in a ring: the runic shield
				var p: Vector2 = fx["pos"]
				var r: float = fx["radius"]
				draw_arc(p, r, 0, TAU, 32, Color(1.0, 0.82, 0.35, 0.7 * (1.0 - k)), 2.0)
				for n in 6:
					var a := float(n) * TAU / 6.0
					var q := p + Vector2(cos(a) * r, sin(a) * r * 0.55 - 14.0 * k)
					draw_line(q - Vector2(0, 4), q + Vector2(0, 4), Color(1.0, 0.9, 0.5, 1.0 - k), 2.0)
					draw_line(q - Vector2(3, 0), q + Vector2(2, -3), Color(1.0, 0.9, 0.5, 1.0 - k), 2.0)
			&"charm":   # a little rising heart of pink light
				var p: Vector2 = fx["pos"] - Vector2(0, 16.0 * k)
				var col := Color(1.0, 0.45, 0.8, 1.0 - k)
				draw_circle(p + Vector2(-2.5, 0), 3.0, col)
				draw_circle(p + Vector2(2.5, 0), 3.0, col)
				draw_colored_polygon(PackedVector2Array([p + Vector2(-5.2, 1), p + Vector2(5.2, 1), p + Vector2(0, 7)]), col)
			&"raise":   # the dead rise: green motes swirling up from the ground
				var p: Vector2 = fx["pos"]
				for n in 6:
					var a := float(n) * 1.05 + k * 4.0
					draw_circle(p + Vector2(cos(a) * 12.0, -k * 34.0 + sin(a) * 5.0), 2.5 * (1.0 - k) + 1.0,
							Color(0.5, 1.0, 0.6, 0.9 * (1.0 - k)))
				draw_arc(p, 8.0 + 10.0 * k, 0, TAU, 20, Color(0.6, 0.3, 0.85, 0.7 * (1.0 - k)), 2.0)
			&"gate_down":   # a cloud of dust and splinters where the gate stood
				var p: Vector2 = fx["pos"]
				for n in 9:
					var a := float(n) * 0.7
					var d := 10.0 + 50.0 * k
					draw_circle(p + Vector2(cos(a) * d, sin(a) * d * 0.6 - 20.0 * k), 14.0 * (1.0 - k * 0.5),
							Color(0.78, 0.7, 0.58, 0.6 * (1.0 - k)))
				draw_circle(p, 30.0 * (1.0 - k), Color(0.55, 0.4, 0.28, 0.5 * (1.0 - k)))
			&"fireball":
				var r: float = fx["radius"] * (0.4 + 0.6 * k)
				draw_circle(fx["pos"], r, Color(1.0, 0.55, 0.15, 0.55 * (1.0 - k)))
				draw_circle(fx["pos"], r * 0.55, Color(1.0, 0.9, 0.5, 0.7 * (1.0 - k)))
			&"heal":
				draw_arc(fx["pos"], fx["radius"] * (0.6 + 0.4 * k), 0, TAU, 48, Color(0.5, 1.0, 0.55, 1.0 - k), 4.0)
				draw_circle(fx["pos"], fx["radius"], Color(0.5, 1.0, 0.6, 0.18 * (1.0 - k)))
			&"lightning":
				var pts: Array = fx["points"]
				for i in range(1, pts.size()):
					var a: Vector2 = pts[i - 1] - Vector2(0, 18)
					var b: Vector2 = pts[i] - Vector2(0, 18)
					var mid := (a + b) * 0.5 + Vector2(randf_range(-10, 10), randf_range(-10, 10))
					var col := Color(0.75, 0.85, 1.0, 1.0 - k)
					draw_polyline(PackedVector2Array([a, mid, b]), col, 3.0)
					draw_polyline(PackedVector2Array([a, mid, b]), Color(1, 1, 1, 1.0 - k), 1.0)
