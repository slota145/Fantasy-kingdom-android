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
var _top: Node2D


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
	for k in sim.spells.summon_kinds():   # what the heroes' spells may bring onto the field
		used[k] = 1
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
		recolor.append(1 if ["light", "any"].has(GameData.unit(k).get("race", "")) else 0)   # blue banners
	render_data.set_recolor(recolor)
	var axes := PackedByteArray()
	for k in sim.kind_names:
		axes.append({"axe": 1, "orb": 3, "breath": 4, "fireball": 5, "bullet": 6, "bomb": 7, "shell": 8, "stone": 8}.get(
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
	# spell animations above the soldiers (their ground rings stay under them, drawn by this node)
	_top = Node2D.new()
	_top.z_index = 2
	_top.draw.connect(_draw_top)
	add_child(_top)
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
		if e["spell"] == &"hero_spell":   # a hero's spell: lasting ones (zones, walls) live as long as they work
			fx["life"] = maxf(float(e.get("time", 0.0)), 0.9 if e.get("fx", "") != "rain" else 1.3)
			_fx.append(fx)
			continue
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
	if _top != null:
		_top.queue_redraw()


## Above the units: the hero spells' PixelLab animations and the chain lightning.
func _draw_top() -> void:
	for fx in _fx:
		if fx["spell"] != &"hero_spell":
			continue
		var k: float = fx["age"] / fx["life"]
		var col: Color = fx["color"]
		if String(fx["fx"]) == "chain":
			var pts: Array = fx.get("points", [])
			for i in range(1, pts.size()):
				var a: Vector2 = pts[i - 1] - Vector2(0, 18)
				var b: Vector2 = pts[i] - Vector2(0, 18)
				var mid := (a + b) * 0.5 + Vector2(randf_range(-12, 12), randf_range(-12, 12))
				_top.draw_polyline(PackedVector2Array([a, mid, b]), Color(col.r, col.g, col.b, 1.0 - k), 6.0)
				_top.draw_polyline(PackedVector2Array([a, mid, b]), Color(1, 1, 1, 1.0 - k), 2.0)
			for q: Vector2 in pts:   # a strike on every one it jumps to
				_draw_vfx(_top, "pillar", q, 70.0, k, col)
			continue
		var sv: Array = SPELL_VFX.get(String(fx["fx"]), [])
		if sv.is_empty() or sv[2]:   # lasting circles stay on the ground (they would hide the soldiers for seconds)
			continue
		var r0: float = maxf(float(fx.get("radius", 60.0)), 20.0)
		_draw_vfx(_top, sv[0], fx["pos"], r0 * float(sv[1]), k, col)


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
					else (Color(1.0, 0.45, 0.8) if fx["kind"] == "charm" else (Color(0.6, 0.9, 1.0) if fx["kind"] == "wind" \
					else Color(0.5, 1.0, 0.45))))
				if fx["kind"] == "prism":   # a rainbow ray: three thin coloured lines side by side
					var dir: Vector2 = (fx["to"] - fx["from"]).normalized().orthogonal() * 2.5
					var a := 0.8 * (1.0 - k)
					draw_line(fx["from"] - dir, fx["to"] - dir, Color(1.0, 0.4, 0.7, a), 2.0)
					draw_line(fx["from"], fx["to"], Color(1.0, 0.95, 0.5, a), 2.0)
					draw_line(fx["from"] + dir, fx["to"] + dir, Color(0.45, 0.8, 1.0, a), 2.0)
					draw_circle(fx["to"], 5.0 * (1.0 - k) + 2.0, Color(0.95, 0.7, 1.0, 0.6 * (1.0 - k)))
					continue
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
			&"hero_spell":
				_draw_hero_spell(fx, k)
			&"fireball":
				var r: float = fx["radius"] * (0.4 + 0.6 * k)
				draw_circle(fx["pos"], r, Color(1.0, 0.55, 0.15, 0.55 * (1.0 - k)))
				draw_circle(fx["pos"], r * 0.55, Color(1.0, 0.9, 0.5, 0.7 * (1.0 - k)))
			&"heal":
				draw_arc(fx["pos"], fx["radius"] * (0.6 + 0.4 * k), 0, TAU, 48, Color(0.5, 1.0, 0.55, 1.0 - k), 4.0)
				draw_circle(fx["pos"], fx["radius"], Color(0.5, 1.0, 0.6, 0.18 * (1.0 - k)))
			&"gust":   # the wind shaman: pale swirls blowing outwards
				var p: Vector2 = fx["pos"]
				var r: float = fx["radius"] * (0.35 + 0.65 * k)
				for n in 3:
					var a0 := float(n) * TAU / 3.0 + k * 3.0
					draw_arc(p, r, a0, a0 + 1.6, 10, Color(0.85, 0.95, 1.0, 0.8 * (1.0 - k)), 3.0)
				draw_circle(p, r, Color(0.7, 0.9, 1.0, 0.15 * (1.0 - k)))
			&"lightning":
				var pts: Array = fx["points"]
				for i in range(1, pts.size()):
					var a: Vector2 = pts[i - 1] - Vector2(0, 18)
					var b: Vector2 = pts[i] - Vector2(0, 18)
					var mid := (a + b) * 0.5 + Vector2(randf_range(-10, 10), randf_range(-10, 10))
					var col := Color(0.75, 0.85, 1.0, 1.0 - k)
					draw_polyline(PackedVector2Array([a, mid, b]), col, 3.0)
					draw_polyline(PackedVector2Array([a, mid, b]), Color(1, 1, 1, 1.0 - k), 1.0)


# PixelLab VFX for the hero spells (tools/pixellab_spellbook.py -> assets/vfx/spell_<key>.png + .json):
# the spell's "fx" -> [sprite key, width on the field in spell radii, loops while the spell lasts]
const SPELL_VFX := {"burst": ["burst", 2.6, false], "ring": ["ring", 2.4, false], "aura": ["zone", 2.2, true],
		"zone": ["zone", 2.2, true], "pillar": ["pillar", 2.2, false], "shock": ["shock", 2.3, false],
		"quake": ["shock", 2.3, false], "cloud": ["cloud", 2.4, false], "roots": ["roots", 2.6, false]}
static var _vfx: Dictionary = {}


## A loaded effect strip: {tex, frames, w, h, origin, tint}; {} when it is missing.
static func vfx(key: String) -> Dictionary:
	if not _vfx.has(key):
		var base := "res://assets/vfx/spell_%s" % key
		var d := {}
		if ResourceLoader.exists(base + ".png") and FileAccess.file_exists(base + ".json"):
			d = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
			d["tex"] = load(base + ".png")
		_vfx[key] = d
	return _vfx[key]


## Draws frame `t` (0..1 through the strip) of an effect: its origin at `p`, `width` px wide.
func _draw_vfx(canvas: CanvasItem, key: String, p: Vector2, width: float, t: float, c: Color) -> void:
	var v := vfx(key)
	if v.is_empty():
		return
	var n := int(v["frames"])
	var f := clampi(int(t * n), 0, n - 1)
	var w := float(v["w"])
	var h := float(v["h"])
	var sc := minf(width / w, 1.5)   # pixel art: never blown up much (the faint ring shows the whole area)
	var o: Array = v["origin"]
	var mod := Color(c.r, c.g, c.b, 1.0).lightened(0.25) if bool(v["tint"]) else Color.WHITE
	canvas.draw_texture_rect_region(v["tex"], Rect2(p - Vector2(float(o[0]), float(o[1])) * sc, Vector2(w, h) * sc),
			Rect2(f * w, 0, w, h), mod)


## The look of a hero's spell (data/spells.json "fx" and "color"); k = 0..1 over its life.
func _draw_hero_spell(fx: Dictionary, k: float) -> void:
	var sv: Array = SPELL_VFX.get(String(fx["fx"]), [])
	if not sv.is_empty():
		var r0: float = maxf(float(fx.get("radius", 60.0)), 20.0)
		var col: Color = fx["color"]
		var fade0 := 1.0 - k
		if sv[2]:   # a lasting spell: fades only at its end
			fade0 = clampf((fx["life"] - float(fx["age"])) / 0.6, 0.0, 1.0)
		# a faint ring shows the area it works on; the PixelLab effect does the rest
		draw_circle(fx["pos"], r0, Color(col.r, col.g, col.b, 0.1 * fade0))
		draw_arc(fx["pos"], r0, 0, TAU, 48, Color(col.r, col.g, col.b, 0.45 * fade0), 2.0)
		if sv[2]:   # a lasting circle: under the units; a strike / burst: _draw_top, above them
			_draw_vfx(self, sv[0], fx["pos"], r0 * float(sv[1]), fmod(float(fx["age"]) * 1.2, 1.0), col)
		return
	var p: Vector2 = fx["pos"]
	var r: float = maxf(float(fx.get("radius", 60.0)), 20.0)
	var c: Color = fx["color"]
	var fade := 1.0 - k
	var age: float = fx["age"]
	match String(fx["fx"]):
		"burst":   # a blast: a bright core, a ring rushing out
			draw_circle(p, r * (0.4 + 0.6 * k), Color(c.r, c.g, c.b, 0.5 * fade))
			draw_circle(p, r * 0.5 * (1.0 - 0.5 * k), Color(1, 1, 0.85, 0.6 * fade))
			draw_arc(p, r * (0.6 + 0.5 * k), 0, TAU, 40, Color(c.r, c.g, c.b, fade), 4.0)
		"ring":   # healing / raising: a ring that settles, motes rising
			draw_arc(p, r * (0.6 + 0.4 * k), 0, TAU, 48, Color(c.r, c.g, c.b, fade), 4.0)
			draw_circle(p, r, Color(c.r, c.g, c.b, 0.16 * fade))
			for n in 10:
				var a := float(n) * TAU / 10.0
				var q := p + Vector2(cos(a), sin(a) * 0.55) * r * 0.7 - Vector2(0, 40.0 * k)
				draw_circle(q, 3.0 * fade + 1.0, Color(c.r, c.g, c.b, fade))
		"aura":   # a blessing on the troops: sparkles rising inside the circle
			draw_circle(p, r, Color(c.r, c.g, c.b, 0.12 * fade))
			draw_arc(p, r, 0, TAU, 48, Color(c.r, c.g, c.b, 0.8 * fade), 2.0)
			for n in 14:
				var a := float(n) * 2.4
				var q := p + Vector2(cos(a), sin(a) * 0.55) * r * fmod(float(n) * 0.37, 1.0) - Vector2(0, 50.0 * k + n % 3 * 6.0)
				draw_line(q - Vector2(0, 4), q + Vector2(0, 4), Color(c.r, c.g, c.b, fade), 2.0)
				draw_line(q - Vector2(4, 0), q + Vector2(4, 0), Color(c.r, c.g, c.b, fade), 2.0)
		"chain":
			pass   # drawn above the units (_draw_top)
		"pillar":   # a column of light from the sky
			var w := r * (1.0 - 0.6 * k)
			draw_rect(Rect2(p.x - w * 0.5, p.y - 400.0, w, 400.0), Color(c.r, c.g, c.b, 0.45 * fade))
			draw_rect(Rect2(p.x - w * 0.2, p.y - 400.0, w * 0.4, 400.0), Color(1, 1, 1, 0.6 * fade))
			draw_circle(p, r, Color(c.r, c.g, c.b, 0.35 * fade))
		"shock":   # a war cry: rings of sound
			for n in 3:
				var rr := r * (0.3 + 0.7 * fmod(k + float(n) / 3.0, 1.0))
				draw_arc(p, rr, 0, TAU, 40, Color(c.r, c.g, c.b, fade), 3.0)
		"quake":   # cracks running out, dust
			for n in 8:
				var a := float(n) * TAU / 8.0 + 0.3
				var e := p + Vector2(cos(a), sin(a) * 0.6) * r * minf(k * 2.0, 1.0)
				draw_line(p, (p + e) * 0.5 + Vector2(6, -4), Color(0.3, 0.2, 0.15, fade), 3.0)
				draw_line((p + e) * 0.5 + Vector2(6, -4), e, Color(0.3, 0.2, 0.15, fade), 3.0)
			draw_circle(p, r * (0.5 + 0.5 * k), Color(c.r, c.g, c.b, 0.3 * fade))
		"cloud":   # a sickly cloud
			for n in 7:
				var a := float(n) * 0.9
				draw_circle(p + Vector2(cos(a), sin(a) * 0.6) * r * 0.5 * (0.5 + k), r * 0.4,
						Color(c.r, c.g, c.b, 0.28 * fade))
		"roots":   # roots out of the ground
			for n in 12:
				var a := float(n) * 0.52
				var q := p + Vector2(cos(a), sin(a) * 0.6) * r * fmod(float(n) * 0.43, 1.0)
				var h := 14.0 * minf(k * 4.0, 1.0)
				draw_line(q, q + Vector2(-4, -h), Color(c.r, c.g, c.b, fade), 3.0)
				draw_line(q, q + Vector2(5, -h * 0.8), Color(c.r * 0.7, c.g * 0.7, c.b * 0.5, fade), 3.0)
		"zone":   # a lasting circle: it pulses while it works
			var pulse := 0.5 + 0.5 * sin(age * 4.0)
			var end_fade := clampf((fx["life"] - age) / 0.6, 0.0, 1.0)
			draw_circle(p, r, Color(c.r, c.g, c.b, (0.1 + 0.08 * pulse) * end_fade))
			draw_arc(p, r, 0, TAU, 48, Color(c.r, c.g, c.b, 0.8 * end_fade), 3.0)
			for n in 6:
				var a := age * 0.8 + float(n) * TAU / 6.0
				draw_circle(p + Vector2(cos(a), sin(a) * 0.55) * r * 0.8, 3.0, Color(c.r, c.g, c.b, end_fade))
		"wall":   # a line of fire or stone for as long as it stands
			var a: Vector2 = fx.get("a", p - Vector2(0, r))
			var b: Vector2 = fx.get("b", p + Vector2(0, r))
			var end_fade := clampf((fx["life"] - age) / 0.6, 0.0, 1.0)
			draw_line(a, b, Color(c.r, c.g, c.b, 0.55 * end_fade), 26.0)
			draw_line(a, b, Color(1, 1, 0.9, 0.35 * end_fade * (0.6 + 0.4 * sin(age * 9.0))), 8.0)
		"rain":   # burning stones falling all over the area
			for n in 18:
				var a := float(n) * 2.3
				var q := p + Vector2(cos(a), sin(a) * 0.6) * r * fmod(float(n) * 0.29, 1.0)
				var t := clampf(k * 1.6 - fmod(float(n) * 0.13, 0.6), 0.0, 1.0)
				if t > 0.0 and t < 1.0:
					draw_line(q - Vector2(30, 120) * (1.0 - t), q - Vector2(22, 90) * (1.0 - t), Color(c.r, c.g, c.b, 1.0), 4.0)
				elif t >= 1.0:
					draw_circle(q, 8.0 * fade, Color(c.r, c.g, c.b, 0.6 * fade))
			draw_circle(p, r, Color(c.r, c.g, c.b, 0.12 * fade))
		_:
			draw_circle(p, r * (0.4 + 0.6 * k), Color(c.r, c.g, c.b, 0.4 * fade))
