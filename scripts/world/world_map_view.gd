class_name WorldMapView
extends Node2D
## Draws a Campaign: the map (one shader quad), sea routes, castles/villages, armies and names.
## refresh() after any change: it rewrites only the small per-province textures and the markers.

const CELL_PX := 8.0
const SHADER := preload("res://assets/shaders/world_map.gdshader")
const KNIGHT := "res://assets/spritekiln/knight_battle/knight_battle"

var campaign: Campaign
var _mat: ShaderMaterial
var _owners_img: Image
var _states_img: Image
var _owners_tex: ImageTexture
var _states_tex: ImageTexture
var _markers: Node2D
var _labels: Node2D
var _routes: Node2D
var _town_frames: Dictionary = {}     # "race/capital" -> [AtlasTexture, pivot] of the race's castle or village
var _team_materials: Dictionary = {}  # owner colour (html) -> flag-repainting material
var _marker_frames: Dictionary = {}   # race -> [AtlasTexture, pivot] of its map marker unit
var _label_settings := LabelSettings.new()
var _plan: Node2D
var _plan_points := PackedVector2Array()
var _plan_turns := PackedInt32Array()
var _plan_hostile := false
var _hidden_army: int = -1
var _selected_army: int = -1


func setup(c: Campaign) -> void:
	campaign = c
	var m := c.map
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = ImageTexture.create_from_image(_base_image(m))
	sprite.scale = Vector2(CELL_PX, CELL_PX)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("base", sprite.texture)
	_mat.set_shader_parameter("ids", ImageTexture.create_from_image(_id_image(m)))
	_mat.set_shader_parameter("map_size", Vector2(m.width, m.height))
	_owners_img = Image.create_empty(m.province_count, 1, false, Image.FORMAT_RGBA8)
	_states_img = Image.create_empty(m.province_count, 1, false, Image.FORMAT_RGBA8)
	_owners_tex = ImageTexture.create_from_image(_owners_img)
	_states_tex = ImageTexture.create_from_image(_states_img)
	_mat.set_shader_parameter("owners", _owners_tex)
	_mat.set_shader_parameter("states", _states_tex)
	sprite.material = _mat
	add_child(sprite)

	_routes = Node2D.new()
	_routes.draw.connect(_draw_routes)
	add_child(_routes)
	_markers = Node2D.new()
	_markers.y_sort_enabled = true
	add_child(_markers)
	_labels = Node2D.new()
	add_child(_labels)
	_plan = Node2D.new()
	_plan.z_index = 2
	_plan.draw.connect(_draw_plan)
	add_child(_plan)
	_label_settings.font_size = 15
	_label_settings.outline_size = 5
	_label_settings.outline_color = Color(0.1, 0.08, 0.16)

	for race: String in GameData.table("races"):
		if not race.begins_with("_"):
			_town_frames[race + "/1"] = _frame(KilnFrames.town_base(race, true))
			_town_frames[race + "/0"] = _frame(KilnFrames.town_base(race, false))
	_town_frames["/0"] = _frame(KilnFrames.VILLAGE)   # unowned province
	for race: String in GameData.table("races"):
		var unit: String = GameData.table("races")[race].get("marker_unit", "knight")
		var sheet: String = GameData.unit(unit).get("sheet", KNIGHT)
		_marker_frames[race] = _frame(sheet if FileAccess.file_exists(sheet + ".json") else KNIGHT)


func world_size() -> Vector2:
	return Vector2(campaign.map.width, campaign.map.height) * CELL_PX


func province_at(world_pos: Vector2) -> int:
	return campaign.map.cell_at(int(world_pos.x / CELL_PX), int(world_pos.y / CELL_PX))


func province_pos(p: int) -> Vector2:
	return (campaign.map.center[p] + Vector2(0.5, 0.5)) * CELL_PX


## selected: province or -1; targets: provinces highlighted (reachable this turn); vis: fog (1 = visible);
## selected_army: drawn with a ring; hidden_army: not drawn (it is being animated).
func refresh(selected: int, targets: PackedInt32Array, vis: PackedByteArray, selected_army: int = -1,
		hidden_army: int = -1) -> void:
	_selected_army = selected_army
	_hidden_army = hidden_army
	var c := campaign
	for p in c.map.province_count:
		var o := c.owner[p]
		if o >= 0:
			var col := Color(c.factions[o]["color"])
			_owners_img.set_pixel(p, 0, Color(col.r, col.g, col.b, 1.0))
		else:
			_owners_img.set_pixel(p, 0, Color(0, 0, 0, 0))
		_states_img.set_pixel(p, 0, Color(float(vis[p]), 1.0 if targets.has(p) else 0.0, 1.0 if p == selected else 0.0, 1.0))
	_owners_tex.update(_owners_img)
	_states_tex.update(_states_img)
	_rebuild_markers(vis)
	_routes.queue_redraw()


func _rebuild_markers(vis: PackedByteArray) -> void:
	for n in _markers.get_children():
		n.queue_free()
	for n in _labels.get_children():
		n.queue_free()
	var c := campaign
	var capitals := {}
	for fac in c.factions:
		if c.owner[fac["capital"]] == fac["id"]:
			capitals[fac["capital"]] = true
	for p in c.map.province_count:
		var pos := province_pos(p)
		var s := Sprite2D.new()
		s.centered = false
		var o := c.owner[p]
		var race: String = c.factions[o]["race"] if o >= 0 else ""
		var frame: Array = _town_frames.get("%s/%d" % [race, 1 if capitals.has(p) else 0], _town_frames["/0"])
		s.texture = frame[0]
		s.offset = -frame[1]
		s.scale = Vector2(0.85, 0.85) if capitals.has(p) else Vector2(0.95, 0.95)
		s.material = _team_material(Color(c.factions[o]["color"]) if o >= 0 else KilnFrames.NEUTRAL_FLAG)
		s.position = pos
		if vis[p] == 0:
			s.modulate = Color(0.5, 0.48, 0.6)
		_markers.add_child(s)
		var l := Label.new()
		l.text = c.map.names[p]
		l.label_settings = _label_settings
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.position = pos + Vector2(-60, 10)
		l.size = Vector2(120, 20)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_labels.add_child(l)
	var per_province := {}
	for a in c.armies:
		var p: int = a["province"]
		if vis[p] == 0 or a["id"] == _hidden_army:
			continue
		var i: int = per_province.get(p, 0)   # several armies in one province fan out
		per_province[p] = i + 1
		_markers.add_child(_army_marker(a, province_pos(p) + Vector2(36 + 26 * i, 24 + 10 * i)))


func _team_material(col: Color) -> ShaderMaterial:
	var key := col.to_html()
	if not _team_materials.has(key):
		_team_materials[key] = KilnFrames.team_material(col)
	return _team_materials[key]


func _army_marker(a: Dictionary, pos: Vector2) -> Node2D:
	var root := Node2D.new()
	root.position = pos
	root.z_index = 1   # armies always above castles and villages
	var col := Color(campaign.factions[a["faction"]]["color"])
	if a["id"] == _selected_army:
		var ring := Polygon2D.new()   # selection ring
		ring.polygon = _ellipse(22, 10)
		ring.color = Color(1.0, 0.95, 0.55, 0.9)
		root.add_child(ring)
	var base := Polygon2D.new()   # faction-coloured disc under the soldier
	base.polygon = _ellipse(14, 6)
	base.color = col
	root.add_child(base)
	var s := Sprite2D.new()
	s.centered = false
	var frame: Array = _marker_frames.get(campaign.factions[a["faction"]]["race"], _marker_frames["light"])
	s.texture = frame[0]
	s.offset = -frame[1]
	s.scale = Vector2(0.75, 0.75)
	s.flip_h = a["faction"] != 0
	root.add_child(s)
	var l := Label.new()
	l.text = str(AutoBattle.count(a["units"]))
	l.label_settings = _label_settings
	l.position = Vector2(8, -30)
	l.add_theme_color_override("font_color", col.lightened(0.5))
	root.add_child(l)
	if int(a["mp"]) > 0 and a["faction"] == 0:
		var dot := Polygon2D.new()   # "can still move" marker
		dot.polygon = PackedVector2Array([Vector2(-4, -44), Vector2(4, -44), Vector2(0, -38)])
		dot.color = Color(1.0, 0.92, 0.4)
		root.add_child(dot)
	return root


static func _ellipse(rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 16:
		pts.append(Vector2(cos(i * TAU / 16) * rx, sin(i * TAU / 16) * ry))
	return pts


## The planned march: points from the army through each step; turns[i] = turn of step i (0 = now).
func set_plan(points: PackedVector2Array, turns: PackedInt32Array, hostile_end: bool) -> void:
	_plan_points = points
	_plan_turns = turns
	_plan_hostile = hostile_end
	_plan.queue_redraw()


func clear_plan() -> void:
	set_plan(PackedVector2Array(), PackedInt32Array(), false)


func _draw_plan() -> void:
	if _plan_points.size() < 2:
		return
	for i in range(1, _plan_points.size()):
		var now := _plan_turns[i - 1] == 0
		var col := Color(0.55, 1.0, 0.5) if now else Color(1.0, 1.0, 1.0, 0.85)
		_plan.draw_line(_plan_points[i - 1], _plan_points[i], Color(0.1, 0.08, 0.16, 0.6), 9.0)
		_plan.draw_line(_plan_points[i - 1], _plan_points[i], col, 5.0)
		_plan.draw_circle(_plan_points[i], 8.0, col)
		if _plan_turns[i - 1] > 0 and (i == _plan_points.size() - 1 or _plan_turns[i] != _plan_turns[i - 1]):
			_plan.draw_string(ThemeDB.fallback_font, _plan_points[i] + Vector2(10, -10), str(_plan_turns[i - 1] + 1),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
	var end := _plan_points[_plan_points.size() - 1]
	if _plan_hostile:   # crossed swords: this step is a battle
		_plan.draw_line(end + Vector2(-12, -12), end + Vector2(12, 12), Color(1, 0.3, 0.25), 5.0)
		_plan.draw_line(end + Vector2(12, -12), end + Vector2(-12, 12), Color(1, 0.3, 0.25), 5.0)


## Walks a temporary army marker through `points` (one step per 0.2 s); await the returned signal.
func animate_army(a: Dictionary, points: PackedVector2Array) -> Signal:
	var marker := _army_marker(a, points[0] + Vector2(36, 24))
	_markers.add_child(marker)
	var tw := create_tween()
	for i in range(1, points.size()):
		tw.tween_property(marker, "position", points[i] + Vector2(36, 24), 0.2)
	tw.tween_callback(marker.queue_free)
	return tw.finished


func _draw_routes() -> void:
	var m := campaign.map
	for r in m.sea_routes:
		var a := province_pos(r.x)
		var b := province_pos(r.y)
		var steps := int(a.distance_to(b) / 14.0)
		for i in steps:
			if i % 2 == 0:
				_routes.draw_line(a.lerp(b, float(i) / steps), a.lerp(b, float(i + 1) / steps), Color(1, 1, 1, 0.55), 3.0)


## First frame of a SpriteKiln export as [AtlasTexture, pivot].
static func _frame(base_path: String) -> Array:
	var tex := load(base_path + ".png") as Texture2D
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base_path + ".json"))
	var fs := int(d["spritekiln"]["frame_size"])
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(0, 0, fs, fs)
	var pv: Dictionary = d["spritekiln"]["pivot"]
	return [at, Vector2(float(pv["x"]), float(pv["y"]))]


static func _id_image(m: WorldMap) -> Image:
	var img := Image.create_empty(m.width, m.height, false, Image.FORMAT_RGB8)
	var data := PackedByteArray()
	data.resize(m.width * m.height * 3)
	for i in m.cell.size():
		var v := m.cell[i] + 1
		data[i * 3] = v & 255
		data[i * 3 + 1] = (v >> 8) & 255
	img.set_data(m.width, m.height, false, Image.FORMAT_RGB8, data)
	return img


## Pixel-art terrain: terrain colour per province, per-cell noise and height shading, sand on coasts, sea by depth.
static func _base_image(m: WorldMap) -> Image:
	var w := m.width
	var h := m.height
	var colors := {}
	for t: String in GameData.table("terrain"):
		colors[t] = Color(GameData.terrain(t)["color"])
	var data := PackedByteArray()
	data.resize(w * h * 3)
	for y in h:
		for x in w:
			var i := y * w + x
			var p := m.cell[i]
			var e := m.elevation[i]
			var n := float((x * 73856093 ^ y * 19349663) & 1023) / 1023.0
			var c: Color
			if p < 0:
				var depth := clampf(-e, 0.0, 1.0)
				c = Color("#7cc8ea").lerp(Color("#2d5fae"), clampf(depth * 2.2, 0.0, 1.0))
				if n > 0.97:
					c = c.lightened(0.08)
			else:
				var t := m.terrain[p]
				c = colors.get(t, Color.GREEN)
				c = c.darkened(0.08 * n) if n < 0.5 else c.lightened(0.06 * (n - 0.5))
				if t == "mountains" and e > 0.75:
					c = c.lerp(Color("#eeeaf2"), 0.6)
				elif t == "forest" and n > 0.7:
					c = c.darkened(0.18)
				c = c.lightened(e * 0.12)
				var coast := m.cell_at(x + 1, y) < 0 or m.cell_at(x - 1, y) < 0 or m.cell_at(x, y + 1) < 0 or m.cell_at(x, y - 1) < 0
				if coast and t != "snow":
					c = c.lerp(Color("#ecdca2"), 0.55)
			data[i * 3] = int(c.r8)
			data[i * 3 + 1] = int(c.g8)
			data[i * 3 + 2] = int(c.b8)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGB8, data)
