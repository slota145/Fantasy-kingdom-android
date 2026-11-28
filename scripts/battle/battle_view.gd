class_name BattleView
extends Node2D
## Draws a BattleSim: one MultiMesh for all units (combined atlas, y-sorted), one for arrows, and the
## spell effects. Fed with buffers from BattleRenderData; does no per-unit work itself.

const UNIT_SHADER := preload("res://assets/shaders/battle_unit.gdshader")
const ARROW_SHADER := preload("res://assets/shaders/battle_arrow.gdshader")

var _units: MultiMeshInstance2D
var _arrows: MultiMeshInstance2D
var _unit_mat: ShaderMaterial
var _arrow_mat: ShaderMaterial
var _fx: Array[Dictionary] = []


## Builds the combined atlas from the sim's sheets (`base_paths[k]` + ".png") and the render data layout.
func setup(sim: BattleSim, base_paths: PackedStringArray, render_data: BattleRenderData) -> void:
	var images: Array[Image] = []
	var columns := 1
	var frame := sim.sheets[0].frame_size
	for k in base_paths.size():
		var img := (load(base_paths[k] + ".png") as Texture2D).get_image()
		img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		images.append(img)
		columns = maxi(columns, sim.sheets[k].columns)
	var row_offsets: PackedInt32Array = []
	var total_rows := 0
	for k in images.size():
		row_offsets.append(total_rows)
		total_rows += sim.sheets[k].rows
	var atlas := Image.create_empty(columns * frame, total_rows * frame, false, Image.FORMAT_RGBA8)
	for k in images.size():
		atlas.blit_rect(images[k], Rect2i(Vector2i.ZERO, images[k].get_size()), Vector2i(0, row_offsets[k] * frame))
	var ref_pivot := sim.sheets[0].pivot
	render_data.setup(sim.sheets, row_offsets, columns, ref_pivot)

	_unit_mat = ShaderMaterial.new()
	_unit_mat.shader = UNIT_SHADER
	_unit_mat.set_shader_parameter("atlas", ImageTexture.create_from_image(atlas))
	_unit_mat.set_shader_parameter("cell_uv", Vector2(1.0 / columns, 1.0 / total_rows))
	_unit_mat.set_shader_parameter("columns", float(columns))
	_units = _make_multimesh(_quad(Vector2(-ref_pivot.x, -ref_pivot.y), Vector2(frame, frame)), _unit_mat)

	_arrow_mat = ShaderMaterial.new()
	_arrow_mat.shader = ARROW_SHADER
	_arrows = _make_multimesh(_quad(Vector2(-7, -1), Vector2(14, 2)), _arrow_mat)
	_arrows.z_index = 1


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


func add_effects(events: Array[Dictionary]) -> void:
	for e in events:
		var fx := e.duplicate()
		fx["age"] = 0.0
		_fx.append(fx)


func _process(delta: float) -> void:
	if _fx.is_empty():
		return
	for fx in _fx:
		fx["age"] += delta
	_fx = _fx.filter(func(fx: Dictionary) -> bool: return fx["age"] < 0.6)
	queue_redraw()


func _draw() -> void:
	for fx in _fx:
		var k: float = fx["age"] / 0.6
		match fx["spell"]:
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
