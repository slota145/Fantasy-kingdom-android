class_name WorldMapView
extends Node2D

signal smoothed   # the GPU border smoothing has run and the decorations are placed
## Draws a Campaign: the map (one shader quad), sea routes, castles/villages, armies, fleets and names.
## refresh() after any change: it rewrites only the small per-province textures and the markers.
## Sea zones: set_sea() before refresh() sets their fog, highlights and the selected fleet.

const CELL_PX := 16.0   # one map cell; borders are smoothed by a vote of samples (see world_map.gdshader)
const SHADER := preload("res://assets/shaders/world_map.gdshader")
const RIVER_SHADER := preload("res://assets/shaders/world_river.gdshader")
const DECOR_SHADER := preload("res://assets/shaders/world_decor.gdshader")
const DECOR_DIR := "res://assets/spritekiln/deco_%s/deco_%s"
const SMOOTH_SHADER := preload("res://assets/shaders/province_smooth.gdshader")
const SMOOTH_SUB := 4   # smooth province map texels per cell (4 px each)
const KNIGHT := "res://assets/pixellab/knight_battle/knight_battle"
const SPY := "res://assets/spritekiln/spy_map/spy_map"

var campaign: Campaign
var _mat: ShaderMaterial
var _owners_img: Image
var _states_img: Image
var _owners_tex: ImageTexture
var _states_tex: ImageTexture
var _blight_img: Image                  # per province: r = blight amount, g = kind (undead wasteland / demons' scorch)
var _blight_tex: ImageTexture
var _markers: Node2D
var _labels: Node2D
var _routes: Node2D
var _wagons: Node2D   # tiny wagons driving along built roads (drawn every frame while there are any)
var _road_curves: Dictionary = {}   # p * 65536 + q (p < q) -> PackedVector2Array: the winding road between them
var _road_paths: Array[PackedVector2Array] = []   # built, visible roads (for the wagons)
var _caravan_trails: Array[PackedVector2Array] = []
var _wagon_list: Array[Dictionary] = []
var _decor_mm: MultiMesh   # decorations: trees standing on a road are hidden (scaled to nothing)
var _decor_pos := PackedVector2Array()   # ground point of each decoration
var _decor_xf: Array[Transform2D] = []
var _decor_hidden := PackedInt32Array()
var _track_curves: Array[PackedVector2Array] = []   # every road drawn (built or being built)
var _wagon_rng := RandomNumberGenerator.new()   # looks only: never the campaign's rng
const WAGON_TEX := preload("res://assets/ui/icons/wagon.png")
var _rivers: MeshInstance2D
var _river_lines: Array[PackedVector2Array] = []   # smoothed, in world px
var _river_mouth: Array[bool] = []                 # per river: it ends in the sea (not in another river)
var _river_flank: Array[PackedInt32Array] = []    # per river point: the 4 provinces around it (fog)
var _vis := PackedByteArray()
var _smooth_img: Image
var decor_count := 0   # decorations on the map (for benchmarks / tests)
var _town_frames: Dictionary = {}     # "race/capital" -> [AtlasTexture, pivot] of the race's castle or village
var _team_materials: Dictionary = {}  # owner colour (html) -> flag-repainting material
var _marker_frames: Dictionary = {}   # race -> [AtlasTexture, pivot] of its map marker unit
const HERO_GOLD := Color(1.0, 0.82, 0.3)
var _hero_frames: Dictionary = {}     # race -> [AtlasTexture, pivot] of its hero (an army led by a hero shows it)
var _label_settings := LabelSettings.new()
var _plan: Node2D
var _plan_points := PackedVector2Array()
var _plan_turns := PackedInt32Array()
var _plan_hostile := false
var _hidden_army: int = -1
var _selected_army: int = -1
# sea zones and fleets
var _sea_img: Image
var _sea_tex: ImageTexture
var _sea_vis := PackedByteArray()
var _selected_fleet: int = -1
var _hidden_fleet: int = -1
var _ship_frames: Dictionary = {}   # ship kind -> [AtlasTexture, pivot]
var _fleet_hits: Array = []         # [fleet id, marker position] of the fleets drawn (for taps)
var selected_spy: int = -1          # the player's spy shown with a ring
var _spy_frame: Array = []          # [AtlasTexture, pivot] of the spy figure
var _spy_hits: Array = []           # [spy id, marker position] (for taps)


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
	_mat.set_shader_parameter("land", ImageTexture.create_from_image(_land_image(m, sprite.texture.get_image())))
	var rp := Image.create_empty(maxi(m.province_count, 1), maxi(m.province_count, 1), false, Image.FORMAT_R8)
	for pair: Vector2i in m.river_pairs:
		rp.set_pixel(pair.x, pair.y, Color.WHITE)
		rp.set_pixel(pair.y, pair.x, Color.WHITE)
	_mat.set_shader_parameter("river_pairs", ImageTexture.create_from_image(rp))
	var pat := Image.create_empty(maxi(m.province_count, 1), 1, false, Image.FORMAT_R8)
	for p in m.province_count:
		pat.set_pixel(p, 0, Color(GROUND.get(m.terrain[p], 1) / 255.0, 0, 0))
	_mat.set_shader_parameter("patterns", ImageTexture.create_from_image(pat))
	_set_smooth(_blocky_smooth(m))   # until the GPU pass below has run (and for good without a GPU)
	_owners_img = Image.create_empty(m.province_count, 1, false, Image.FORMAT_RGBA8)
	_states_img = Image.create_empty(m.province_count, 1, false, Image.FORMAT_RGBA8)
	_states_img.fill(Color(0, 0, 0, 1))   # a = 1: no elven woods until refresh()
	_owners_tex = ImageTexture.create_from_image(_owners_img)
	_states_tex = ImageTexture.create_from_image(_states_img)
	_mat.set_shader_parameter("owners", _owners_tex)
	_mat.set_shader_parameter("states", _states_tex)
	_blight_img = Image.create_empty(m.province_count, 1, false, Image.FORMAT_RGBA8)
	_blight_tex = ImageTexture.create_from_image(_blight_img)
	_mat.set_shader_parameter("blight", _blight_tex)
	_mat.set_shader_parameter("zones", ImageTexture.create_from_image(_zone_image(m)))
	_sea_img = Image.create_empty(maxi(m.sea_count, 1), 1, false, Image.FORMAT_RGBA8)
	_sea_img.fill(Color(1, 0, 0, 1))
	_sea_tex = ImageTexture.create_from_image(_sea_img)
	_mat.set_shader_parameter("sea_states", _sea_tex)
	sprite.material = _mat
	add_child(sprite)

	_rivers = MeshInstance2D.new()   # one mesh (rebuilt only when the fog changes): cheap to draw every frame
	_rivers.material = ShaderMaterial.new()
	(_rivers.material as ShaderMaterial).shader = RIVER_SHADER
	add_child(_rivers)
	_build_rivers()
	if DisplayServer.get_name() == "headless":
		_build_decor()
	else:
		_smooth_on_gpu.call_deferred()
	_routes = Node2D.new()
	_routes.draw.connect(_draw_routes)
	add_child(_routes)
	_wagons = Node2D.new()
	_wagons.draw.connect(_draw_wagons)
	add_child(_wagons)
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
		_hero_frames[race] = _frame(HeroArt.base(race))
	_spy_frame = _frame(SPY if FileAccess.file_exists(SPY + ".json") else KNIGHT)


func world_size() -> Vector2:
	return Vector2(campaign.map.width, campaign.map.height) * CELL_PX


func province_at(world_pos: Vector2) -> int:
	return smooth_province(_smooth_img, world_pos)


## The province (-1 = sea) at a world position in a smooth province map (see province_smooth.gdshader).
static func smooth_province(img: Image, world_pos: Vector2) -> int:
	var x := floori(world_pos.x / (CELL_PX / SMOOTH_SUB))
	var y := floori(world_pos.y / (CELL_PX / SMOOTH_SUB))
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return -1
	var c := img.get_pixel(x, y)
	return c.r8 + c.g8 * 256 - 1


## The smooth province map without smoothing: every cell as SMOOTH_SUB x SMOOTH_SUB texels.
static func _blocky_smooth(m: WorldMap) -> Image:
	var img := _id_image(m)
	img.resize(m.width * SMOOTH_SUB, m.height * SMOOTH_SUB, Image.INTERPOLATE_NEAREST)
	return img


func _set_smooth(img: Image) -> void:
	_smooth_img = img
	_mat.set_shader_parameter("smooth_ids", ImageTexture.create_from_image(img))
	_road_curves.clear()   # roads bend to stay inside their provinces: recompute against the final shapes
	if _routes != null:
		_routes.queue_redraw()


## Renders province_smooth.gdshader once into a viewport, reads it back for the map, taps and decorations.
func _smooth_on_gpu() -> void:
	var m := campaign.map
	var vp := SubViewport.new()
	vp.size = Vector2i(m.width * SMOOTH_SUB, m.height * SMOOTH_SUB)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new()
	rect.size = Vector2(vp.size)
	var mat := ShaderMaterial.new()
	mat.shader = SMOOTH_SHADER
	mat.set_shader_parameter("ids", ImageTexture.create_from_image(_id_image(m)))
	mat.set_shader_parameter("map_size", Vector2(m.width, m.height))
	rect.material = mat
	vp.add_child(rect)
	add_child(vp)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img and img.get_width() == vp.size.x and _valid_smooth(img, m.province_count):
		img.convert(Image.FORMAT_RGB8)
		_set_smooth(img)
		_build_rivers()   # mouths end at the smoothed coast
	_build_decor()
	smoothed.emit()


## A read-back must hold only province ids (guards against colour conversion on some GPUs).
static func _valid_smooth(img: Image, count: int) -> bool:
	for i in 200:
		var c := img.get_pixel((i * 7919) % img.get_width(), (i * 104729) % img.get_height())
		if c.b8 != 0 or c.r8 + c.g8 * 256 > count:
			return false
	return true


func province_pos(p: int) -> Vector2:
	return (campaign.map.center[p] + Vector2(0.5, 0.5)) * CELL_PX


## The marker position of sea zone z.
func zone_pos(z: int) -> Vector2:
	return (campaign.map.sea_center[z] + Vector2(0.5, 0.5)) * CELL_PX


## The sea zone under a world position (-1 on land): the zone of the cell, or of a neighbouring cell where the
## smoothed coast has turned a land cell into sea.
func zone_at(world_pos: Vector2) -> int:
	if campaign.map.sea_count == 0 or province_at(world_pos) >= 0:
		return -1
	var x := floori(world_pos.x / CELL_PX)
	var y := floori(world_pos.y / CELL_PX)
	var z := campaign.map.zone_at(x, y)
	if z >= 0:
		return z
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1),
			Vector2i(1, -1), Vector2i(-1, 1)]:
		z = campaign.map.zone_at(x + d.x, y + d.y)
		if z >= 0:
			return z
	return -1


## The fleet whose marker is under a world position (a finger-sized area around the ship), or -1.
func fleet_at(world_pos: Vector2) -> int:
	var best := -1
	var best_d := 34.0
	for h: Array in _fleet_hits:
		var d := world_pos.distance_to(h[1] + Vector2(0, -14))
		if d < best_d:
			best_d = d
			best = h[0]
	return best


## Sea zone state for the next refresh(): vis = fog per zone (1 = visible), targets = zones highlighted,
## selected = zone or -1, selected_fleet: drawn with a ring, hidden_fleet: not drawn (it is being animated).
func set_sea(vis: PackedByteArray, targets: PackedInt32Array, selected: int, selected_fleet: int = -1,
		hidden_fleet: int = -1) -> void:
	_sea_vis = vis
	_selected_fleet = selected_fleet
	_hidden_fleet = hidden_fleet
	for z in campaign.map.sea_count:
		_sea_img.set_pixel(z, 0, Color(float(vis[z]) if z < vis.size() else 1.0, 1.0 if targets.has(z) else 0.0,
				1.0 if z == selected else 0.0, 1.0))
	_sea_tex.update(_sea_img)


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
		# a = 0: the elven woods grow here (race perk; the decor shader shows those trees)
		_states_img.set_pixel(p, 0, Color(float(vis[p]), 1.0 if targets.has(p) else 0.0, 1.0 if p == selected else 0.0,
				0.0 if c.has_woods(p) else 1.0))
	for p in c.map.province_count:
		_blight_img.set_pixel(p, 0, Color(c.blight[p], 1.0 if c.blight_kind[p] == "scorched" else 0.5, 0, 1))
	_owners_tex.update(_owners_img)
	_states_tex.update(_states_img)
	_blight_tex.update(_blight_img)
	_rebuild_markers(vis)
	if vis != _vis:
		_vis = vis.duplicate()
		_mesh_rivers()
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
		if p == int(c.scenario_state.get("hill", -1)):   # king of the hill: a crown over the Holy City
			var crown := Sprite2D.new()
			crown.texture = UiKit.icon("elite")
			crown.scale = Vector2(2.5, 2.5)
			crown.position = pos + Vector2(0, -78)
			crown.z_index = 2
			_labels.add_child(crown)
		if c.traits.size() > p and c.traits[p] != "":
			var icon := Sprite2D.new()   # the province trait (data/traits.json)
			icon.texture = trait_icon(c.traits[p])
			icon.scale = Vector2(2, 2)
			icon.position = pos + Vector2(-40, -6)
			icon.z_index = 1
			if vis[p] == 0:
				icon.modulate = Color(0.5, 0.48, 0.6)
			_labels.add_child(icon)
		var l := Label.new()
		l.text = c.map.names[p]
		l.label_settings = _label_settings
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.position = pos + Vector2(-60, 10)
		l.size = Vector2(120, 20)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_labels.add_child(l)
	var per_province := {}
	for p: int in c.invaders:   # free-land warriors holding a kingdom's province (week event)
		if vis[p] == 1:
			per_province[p] = 1
			_markers.add_child(_army_marker({"id": -1, "faction": -1, "race": c.invaders[p]["race"],
					"units": c.invaders[p]["units"], "mp": 0}, province_pos(p) + Vector2(36, 24)))
	for a in c.armies:
		var p: int = a["province"]
		if vis[p] == 0 or a["id"] == _hidden_army or (a["faction"] != 0 and c.heroes.hidden(a)):
			continue   # an elven warden's army in the woods is not seen
		var i: int = per_province.get(p, 0)   # several armies in one province fan out
		per_province[p] = i + 1
		_markers.add_child(_army_marker(a, province_pos(p) + Vector2(36 + 26 * i, 24 + 10 * i)))
	for h in c.heroes.heroes:   # heroes standing alone (waiting for an army, or healing their wounds)
		var hp: int = h["province"]
		if h["army"] >= 0 or h["fleet"] >= 0 or vis[hp] == 0:
			continue
		var i: int = per_province.get(hp, 0)
		per_province[hp] = i + 1
		_markers.add_child(_hero_marker(h, province_pos(hp) + Vector2(36 + 26 * i, 24 + 10 * i)))
	_spy_hits.clear()
	for sp in c.spies.of_faction(0):   # only the player's own spies: the others are hidden
		var spp: int = sp["province"]
		var i: int = per_province.get(spp, 0)
		per_province[spp] = i + 1
		var pos := province_pos(spp) + Vector2(-48 - 22 * i, 2 + 8 * i)
		_markers.add_child(_spy_marker(sp, pos))
		_spy_hits.append([sp["id"], pos])
	_fleet_hits.clear()
	var per_zone := {}
	for fl in c.fleets:
		per_zone[fl["zone"]] = int(per_zone.get(fl["zone"], 0)) + 1
	var placed := {}
	for fl in c.fleets:
		var z: int = fl["zone"]
		var seen: bool = fl["faction"] == 0 or _sea_vis.is_empty() or (z < _sea_vis.size() and _sea_vis[z] == 1)
		if not seen or fl["id"] == _hidden_fleet:
			continue
		var i: int = placed.get(z, 0)   # several fleets in one zone fan out around its centre
		placed[z] = i + 1
		var pos := zone_pos(z) + fleet_offset(i, per_zone[z])
		_markers.add_child(_fleet_marker(fl, pos))
		_fleet_hits.append([fl["id"], pos])


## The player's spy nearest to world_pos (within reach of a finger), or -1.
func spy_at(world_pos: Vector2) -> int:
	for h: Array in _spy_hits:
		if (h[1] as Vector2 + Vector2(0, -16)).distance_to(world_pos) < 22.0:
			return h[0]
	return -1


func _spy_marker(sp: Dictionary, pos: Vector2) -> Node2D:
	var root := Node2D.new()
	root.position = pos
	root.z_index = 1
	if int(sp["id"]) == selected_spy:
		var ring := Polygon2D.new()
		ring.polygon = _ellipse(18, 8)
		ring.color = Color(1.0, 0.95, 0.55, 0.9)
		root.add_child(ring)
	var base := Polygon2D.new()
	base.polygon = _ellipse(12, 5)
	base.color = Color(0.45, 0.3, 0.6, 0.85)
	root.add_child(base)
	var s := Sprite2D.new()
	s.centered = false
	s.texture = _spy_frame[0]
	s.offset = -_spy_frame[1]
	s.scale = Vector2(0.9, 0.9)
	if int(sp["rest"]) > 0:
		s.modulate = Color(0.7, 0.7, 0.8)
	root.add_child(s)
	if int(sp["mp"]) > 0 and int(sp["rest"]) == 0:
		var dot := Polygon2D.new()   # "can still act" marker
		dot.polygon = PackedVector2Array([Vector2(-4, -40), Vector2(4, -40), Vector2(0, -34)])
		dot.color = Color(1.0, 0.92, 0.4)
		root.add_child(dot)
	return root


static var _trait_icons: Dictionary = {}


static func trait_icon(key: String) -> Texture2D:
	if not _trait_icons.has(key):
		_trait_icons[key] = load("res://assets/ui/traits/%s.png" % key)
	return _trait_icons[key]


## Where the i-th of n fleets in a zone stands, from the zone's centre.
static func fleet_offset(i: int, n: int) -> Vector2:
	return Vector2((i - (n - 1) * 0.5) * 64.0, (i % 2) * 16.0)


## The kind of the fleet's strongest ship (its marker).
static func flagship_of(fl: Dictionary) -> String:
	var best := ""
	var units: Dictionary = fl["cargo"] if Campaign.is_deep(fl) else fl["ships"]   # an army on the sea floor
	for k: String in units:
		if int(units[k]) > 0 and (best == "" or GameData.unit_power(k) > GameData.unit_power(best)):
			best = k
	return best


func _fleet_marker(fl: Dictionary, pos: Vector2) -> Node2D:
	var root := Node2D.new()
	root.position = pos
	root.z_index = 1
	var col := Color(campaign.factions[fl["faction"]]["color"])
	if fl["id"] == _selected_fleet:
		var ring := Polygon2D.new()
		ring.polygon = _ellipse(30, 12)
		ring.color = Color(1.0, 0.95, 0.55, 0.9)
		root.add_child(ring)
	var deep := Campaign.is_deep(fl)
	if deep:   # an army on the sea floor: rings of bubbles around it
		for r: int in [26, 18]:
			var ring2 := Polygon2D.new()
			ring2.polygon = _ellipse(r, r * 0.4)
			ring2.color = Color(0.75, 0.95, 1.0, 0.35)
			root.add_child(ring2)
	var wake := Polygon2D.new()   # faction-coloured wake under the hull
	wake.polygon = _ellipse(20, 7)
	wake.color = Color(col.r, col.g, col.b, 0.75)
	root.add_child(wake)
	var kind := flagship_of(fl)
	if not _ship_frames.has(kind):
		var sheet := KilnFrames.unit_base(kind)
		_ship_frames[kind] = _frame(sheet)
	var frame: Array = _ship_frames[kind]
	var s := Sprite2D.new()
	s.centered = false
	s.texture = frame[0]
	s.scale = Vector2(0.6, 0.6)
	s.flip_h = fl["faction"] != 0
	# a mirrored sprite keeps its pivot: offset from the frame's right edge
	var w: float = (frame[0] as AtlasTexture).region.size.x
	s.offset = -Vector2(w - frame[1].x if s.flip_h else frame[1].x, frame[1].y)
	s.material = _team_material(col)
	if deep:
		s.modulate = Color(0.8, 0.95, 1.0, 0.8)   # under the water
	root.add_child(s)
	var l := Label.new()
	l.text = str(AutoBattle.count(fl["cargo"] if deep else fl["ships"]))
	l.label_settings = _label_settings
	l.position = Vector2(14, -44)
	l.add_theme_color_override("font_color", col.lightened(0.5))
	root.add_child(l)
	var aboard := 0 if deep else AutoBattle.count(fl["cargo"])
	if aboard > 0:   # soldiers aboard: a small soldier and their number
		var badge := Polygon2D.new()
		badge.polygon = PackedVector2Array([Vector2(-44, -6), Vector2(-8, -6), Vector2(-8, 12), Vector2(-44, 12)])
		badge.color = Color(0.1, 0.08, 0.16, 0.75)
		root.add_child(badge)
		var mf: Array = _marker_frames.get(campaign.factions[fl["faction"]]["race"], _marker_frames["light"])
		var man := Sprite2D.new()
		man.centered = false
		man.texture = mf[0]
		man.offset = -mf[1]
		man.scale = Vector2(0.32, 0.32)
		man.position = Vector2(-37, 10)
		root.add_child(man)
		var cl := Label.new()
		cl.text = str(aboard)
		cl.label_settings = _small_label_settings()
		cl.position = Vector2(-30, -8)
		root.add_child(cl)
	if int(fl["mp"]) > 0 and fl["faction"] == 0:
		var dot := Polygon2D.new()   # "can still move" marker
		dot.polygon = PackedVector2Array([Vector2(-4, -52), Vector2(4, -52), Vector2(0, -46)])
		dot.color = Color(1.0, 0.92, 0.4)
		root.add_child(dot)
	return root


var _small_labels: LabelSettings


func _small_label_settings() -> LabelSettings:
	if _small_labels == null:
		_small_labels = LabelSettings.new()
		_small_labels.font_size = 12
		_small_labels.outline_size = 4
		_small_labels.outline_color = Color(0.1, 0.08, 0.16)
		_small_labels.font_color = Color(1.0, 0.95, 0.7)
	return _small_labels


## Sails a temporary fleet marker through `points` (one zone per 0.25 s); await the returned signal.
func animate_fleet(fl: Dictionary, points: PackedVector2Array) -> Signal:
	var marker := _fleet_marker(fl, points[0])
	_markers.add_child(marker)
	var tw := create_tween()
	for i in range(1, points.size()):
		tw.tween_property(marker, "position", points[i], 0.25)
	tw.tween_callback(marker.queue_free)
	return tw.finished


func _team_material(col: Color) -> ShaderMaterial:
	var key := col.to_html()
	if not _team_materials.has(key):
		_team_materials[key] = KilnFrames.team_material(col)
	return _team_materials[key]


func _army_marker(a: Dictionary, pos: Vector2) -> Node2D:
	var root := Node2D.new()
	root.position = pos
	root.z_index = 1   # armies always above castles and villages
	var neutral: bool = a["faction"] < 0   # invaders from the free lands
	var col := KilnFrames.NEUTRAL_FLAG if neutral else Color(campaign.factions[a["faction"]]["color"])
	if a["id"] == _selected_army:
		var ring := Polygon2D.new()   # selection ring
		ring.polygon = _ellipse(22, 10)
		ring.color = Color(1.0, 0.95, 0.55, 0.9)
		root.add_child(ring)
	var led := not neutral and not campaign.heroes.of_army(a["id"]).is_empty()
	if led:   # gold rim: a hero leads this army
		var rim := Polygon2D.new()
		rim.polygon = _ellipse(18, 8)
		rim.color = HERO_GOLD
		root.add_child(rim)
	var base := Polygon2D.new()   # faction-coloured disc under the soldier
	base.polygon = _ellipse(14, 6)
	base.color = col
	root.add_child(base)
	var s := Sprite2D.new()
	s.centered = false
	var race: String = a.get("race", "light") if neutral else campaign.factions[a["faction"]]["race"]
	var frame: Array = _marker_frames.get(race, _marker_frames["light"])
	if led:   # a hero at the head of the army stands for it on the map
		frame = _hero_frames.get(race, frame)
	s.texture = frame[0]
	s.offset = -frame[1]
	s.scale = Vector2(0.75, 0.75) if not led else Vector2(1.0, 1.0)
	s.flip_h = a["faction"] != 0
	root.add_child(s)
	var l := Label.new()
	l.text = str(AutoBattle.count(a["units"]))
	l.label_settings = _label_settings
	l.position = Vector2(14 if led else 8, -30)
	l.add_theme_color_override("font_color", col.lightened(0.5))
	root.add_child(l)
	if int(a["mp"]) > 0 and a["faction"] == 0:
		var dot := Polygon2D.new()   # "can still move" marker
		dot.polygon = PackedVector2Array([Vector2(-4, -44), Vector2(4, -44), Vector2(0, -38)])
		dot.color = Color(1.0, 0.92, 0.4)
		root.add_child(dot)
	return root


## A hero without an army: its figure on a small disc of its kingdom's colour (greyed while wounded).
func _hero_marker(h: Dictionary, pos: Vector2) -> Node2D:
	var root := Node2D.new()
	root.position = pos
	root.z_index = 1
	var col := Color(campaign.factions[h["faction"]]["color"])
	var rim := Polygon2D.new()   # gold rim: a hero
	rim.polygon = _ellipse(17, 7.5)
	rim.color = HERO_GOLD
	root.add_child(rim)
	var base := Polygon2D.new()
	base.polygon = _ellipse(13, 5.5)
	base.color = col
	root.add_child(base)
	var s := Sprite2D.new()
	s.centered = false
	var frame: Array = _hero_frames.get(String(h["race"]), _hero_frames.get("light"))
	s.texture = frame[0]
	s.offset = -frame[1]
	s.scale = Vector2(1.0, 1.0)
	s.flip_h = h["faction"] != 0
	if int(h["wounded"]) > 0:
		s.modulate = Color(0.65, 0.6, 0.7, 0.85)
	root.add_child(s)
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


## Terrain decorations (MapDecor.plan) as one MultiMesh over an atlas stitched from the deco_<kind> exports.
## Kinds whose art is missing are skipped.
func _build_decor() -> void:
	var kinds := {}   # kind -> [region (px), pivot, frame size]
	var x := 0
	var images: Array[Image] = []
	for t: String in MapDecor.KINDS:
		for k: String in MapDecor.KINDS[t].keys() + MapDecor.WOODS_KINDS.get(t, MapDecor.WOODS_KINDS["default"]).keys():
			if k == "" or kinds.has(k) or not KilnFrames.exists(DECOR_DIR % [k, k]):
				continue
			var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string((DECOR_DIR % [k, k]) + ".json"))
			var fs := int(d["spritekiln"]["frame_size"])
			var pv: Dictionary = d["spritekiln"]["pivot"]
			var img := (load((DECOR_DIR % [k, k]) + ".png") as Texture2D).get_image()
			img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			images.append(img.get_region(Rect2i(0, 0, fs, fs)))
			kinds[k] = [Rect2i(x, 0, fs, fs), Vector2(float(pv["x"]), float(pv["y"])), fs]
			x += fs + 2
	if kinds.is_empty():
		return
	var atlas := Image.create_empty(x, 64, false, Image.FORMAT_RGBA8)
	var i := 0
	for k: String in kinds:
		atlas.blit_rect(images[i], Rect2i(0, 0, kinds[k][2], kinds[k][2]), kinds[k][0].position)
		i += 1
	var elves := campaign.factions.any(func(fa: Dictionary) -> bool: return GameData.has_perk(fa["race"], "forest_grows"))
	var items := MapDecor.plan(campaign.map, CELL_PX, _smooth_img, elves).filter(func(it: Dictionary) -> bool: return kinds.has(it["kind"]))
	var quad := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = items.size()
	var ws := world_size()
	mm.custom_aabb = AABB(Vector3(-64, -64, 0), Vector3(ws.x + 128, ws.y + 128, 1))   # never culled by a stale box
	var aw := float(atlas.get_width())
	for n in items.size():
		var it: Dictionary = items[n]
		var info: Array = kinds[it["kind"]]
		var fs := float(info[2])
		var origin: Vector2 = it["pos"] - info[1]
		mm.set_instance_transform_2d(n, Transform2D(Vector2(fs, 0), Vector2(0, fs), origin.round()))
		_decor_pos.append(it["pos"])
		_decor_xf.append(Transform2D(Vector2(fs, 0), Vector2(0, fs), origin.round()))
		var r: Rect2i = info[0]
		mm.set_instance_color(n, Color(r.position.x / aw, 0.0, fs / aw, fs / 64.0))
		var k: String = it["kind"]
		var flags := (1.0 if MapDecor.SWAY.has(k) else 0.0) + (0.0 if MapDecor.FLAT.has(k) else 2.0) \
				+ (4.0 if it.get("woods", false) else 0.0)
		var h := MapDecor._hash(n, 7)
		var mirror := 2.0 if MapDecor.SWAY.has(k) and h > 0.5 else 0.0   # plants only: big landforms keep their light
		mm.set_instance_custom_data(n, Color(float(it["province"]), flags, h, info[1].y / fs + mirror))
	var layer := MultiMeshInstance2D.new()
	layer.multimesh = mm
	layer.texture = ImageTexture.create_from_image(atlas)
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var mat := ShaderMaterial.new()
	mat.shader = DECOR_SHADER
	mat.set_shader_parameter("states", _states_tex)
	mat.set_shader_parameter("blight", _blight_tex)
	layer.material = mat
	add_child(layer)
	if _routes != null:   # built late (GPU smoothing): still under the roads, wagons and markers
		move_child(layer, _routes.get_index())
	decor_count = items.size()
	_decor_mm = mm
	_decor_hidden = PackedInt32Array()
	_clear_decor_on_roads()


## Smooths each river (Chaikin) into world px; remembers which provinces flank every point (for fog).
func _build_rivers() -> void:
	var m := campaign.map
	_river_lines.clear()
	_river_flank.clear()
	_river_mouth.clear()
	for r in m.rivers:
		var pts := PackedVector2Array()
		for i in r.size():   # every other corner: the grid staircase becomes a curve after smoothing
			if i % 2 == 0 or i == r.size() - 1:
				pts.append(r[i] * CELL_PX)
		for k in 3:
			var sm := PackedVector2Array([pts[0]])
			for i in pts.size() - 1:
				sm.append(pts[i].lerp(pts[i + 1], 0.25))
				sm.append(pts[i].lerp(pts[i + 1], 0.75))
			sm.append(pts[pts.size() - 1])
			pts = sm
		var last := r[r.size() - 1]
		var mouth := Rivers._touches_sea(m, int(last.x), int(last.y))
		if mouth:
			pts = _to_coast(pts)
		_river_lines.append(pts)
		_river_mouth.append(mouth)
		var flank := PackedInt32Array()   # provinces beside each point: the four cells around the nearest corner
		for p in pts:
			var c := Vector2i(roundi(p.x / CELL_PX), roundi(p.y / CELL_PX))
			flank.append_array([m.cell_at(c.x - 1, c.y - 1), m.cell_at(c.x, c.y - 1), m.cell_at(c.x - 1, c.y), m.cell_at(c.x, c.y)])
		_river_flank.append(flank)
	_mesh_rivers()


## Ends a river exactly where the drawn (smoothed) coast is: cut at the first point in the sea, or run on along
## its last direction until it reaches the sea; then a few px out, where the mouth fades into the water.
func _to_coast(pts: PackedVector2Array) -> PackedVector2Array:
	for k in range(4, pts.size()):
		if smooth_province(_smooth_img, pts[k]) < 0:
			var cut := pts.slice(0, k)
			var d := (pts[k] - pts[k - 1]).normalized()
			cut.append(pts[k - 1] + d * 8.0)
			return cut
	var dir := (pts[pts.size() - 1] - pts[maxi(pts.size() - 6, 0)]).normalized()
	var at := pts[pts.size() - 1]
	for i in 40:
		at += dir * 2.0
		pts.append(at)
		if smooth_province(_smooth_img, at) < 0:
			break
	pts.append(at + dir * 6.0)
	return pts


## All rivers as one triangle mesh: a dark bank strip under a water strip, widening towards the mouth;
## points beside no visible province are dimmed like the fog.
func _mesh_rivers() -> void:
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var fog := Color(0.16, 0.14, 0.24)
	for pass_i in 2:   # dark bank first, then the water
		for ri in _river_lines.size():
			var pts := _river_lines[ri]
			var flank := _river_flank[ri]
			var n := pts.size()
			if n < 2:
				continue
			var total := 0.0
			for i in range(1, n):
				total += pts[i].distance_to(pts[i - 1])
			var mouth := _river_mouth[ri]
			var base := verts.size()
			var along := 0.0   # px from the source: a tributary is thinner than the river it joins
			for i in n:
				if i > 0:
					along += pts[i].distance_to(pts[i - 1])
				var to_end := total - along
				if mouth and pass_i == 0 and to_end < 14.0:
					break   # no dark bank where the river opens into the sea
				var dir := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
				var nrm := Vector2(-dir.y, dir.x)
				var half := clampf(3.0 + along / 45.0, 3.0, 10.0) * 0.5 + (1.5 if pass_i == 0 else 0.0)
				if mouth and to_end < 18.0:
					half += (1.0 - to_end / 18.0) * 3.0   # the mouth opens up
				var seen := false
				for k in 4:
					var p := flank[i * 4 + k]
					if p >= 0 and (_vis.is_empty() or _vis[p] == 1):
						seen = true
				var col := Color("#2c4f9a") if pass_i == 0 else Color("#6cc0ec")
				if not seen:
					col = col.lerp(fog, 0.72)
				if mouth and pass_i == 1:
					col.a = clampf(to_end / 12.0, 0.0, 1.0)   # and fades into the sea
				verts.append_array([pts[i] + nrm * half, pts[i] - nrm * half])
				cols.append_array([col, col])
				if i > 0:
					var a := base + (i - 1) * 2
					idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	if verts.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_rivers.mesh = mesh


func _draw_routes() -> void:
	var m := campaign.map
	var c := campaign
	var seen := func(p: int) -> bool: return _vis.is_empty() or _vis[p] == 1
	var paths: Array[PackedVector2Array] = []
	var tracks: Array[PackedVector2Array] = []
	for p in m.province_count:   # roads: a winding dirt track between two road provinces
		if c.roads[p] == 0 or not seen.call(p):
			continue
		for q in m.neighbors[p]:
			if q < p or c.roads[q] == 0 or m.is_sea_route(p, q):
				continue
			var pts := road_curve(p, q)
			tracks.append(pts)
			if c.roads[p] == 2 and c.roads[q] == 2:
				_draw_track(pts)
				paths.append(pts)
			else:   # under construction: pegged out, faint
				for i in range(0, pts.size() - 1, 2):
					_routes.draw_line(pts[i], pts[i + 1], Color(0.85, 0.7, 0.48, 0.55), 3.0)
	if tracks != _track_curves:
		_track_curves = tracks
		_clear_decor_on_roads()
	var trails: Array[PackedVector2Array] = []
	for r in c.caravans.of_faction(0):   # the player's caravans: a gold dotted trail along the winding way
		var trail := PackedVector2Array()
		var prev := int(r["from"])
		for q in c.caravans.way(0, prev, int(r["to"])):
			var seg := road_curve(prev, q)
			if prev > q:
				seg.reverse()
			trail.append_array(seg if trail.is_empty() else seg.slice(1))
			prev = q
		var blocked := c.caravans.blocked(r)
		var col := Color(0.6, 0.6, 0.6, 0.7) if blocked else Color(1.0, 0.84, 0.3, 0.95)
		for i in range(0, trail.size() - 1):
			if (i / 2) % 2 == 0:
				_routes.draw_line(trail[i] + Vector2(0, 7), trail[i + 1] + Vector2(0, 7), col, 3.0)
		if not blocked and trail.size() > 1:
			trails.append(trail)
	_set_road_paths(paths, trails)
	for r in m.sea_routes:
		var a := province_pos(r.x)
		var b := province_pos(r.y)
		var steps := int(a.distance_to(b) / 14.0)
		for i in steps:
			if i % 2 == 0:
				_routes.draw_line(a.lerp(b, float(i) / steps), a.lerp(b, float(i + 1) / steps), Color(1, 1, 1, 0.55), 3.0)


## The winding road between neighbours p and q: a bent curve with a gentle wiggle (the same every time),
## bending to the side that keeps it inside the two provinces.
func road_curve(p: int, q: int) -> PackedVector2Array:
	var lo := mini(p, q)
	var hi := maxi(p, q)
	var key := lo * 65536 + hi
	if _road_curves.has(key):
		return _road_curves[key]
	var a := province_pos(lo)
	var b := province_pos(hi)
	var d := b - a
	var length := d.length()
	var n := Vector2(-d.y, d.x) / maxf(length, 0.001)
	var h := absi(hash(key))
	var bend := 0.1 + float(h % 100) / 100.0 * 0.12
	var phase := float(h % 628) / 100.0
	var steps := maxi(10, int(length / 5.0))
	var best := PackedVector2Array()
	var best_score := -1
	for side: float in [1.0, -1.0, 0.3, -0.3]:
		var ctrl := (a + b) * 0.5 + n * length * bend * side
		var pts := PackedVector2Array()
		var score := 0
		for i in steps + 1:
			var t := float(i) / steps
			var pt := a.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t)   # quadratic bezier
			pt += n * sin(t * PI * 3.0 + phase) * sin(t * PI) * minf(length * 0.035, 5.0)   # the wiggle
			pts.append(pt.round())
			var pr := province_at(pt) if _smooth_img != null else lo
			if pr == lo or pr == hi:
				score += 1
		if score > best_score:
			best_score = score
			best = pts
	_road_curves[key] = best
	return best


## Hides the trees and rocks standing on a road (or just below it: their crowns would cover it); shows again
## the ones no road covers any more.
func _clear_decor_on_roads() -> void:
	if _decor_mm == null:
		return
	var hide := {}
	for pts in _track_curves:
		var box := Rect2(pts[0], Vector2.ZERO)
		for pt in pts:
			box = box.expand(pt)
		box = box.grow_individual(10, 6, 10, 30)
		for n in _decor_pos.size():
			var g := _decor_pos[n]
			if hide.has(n) or not box.has_point(g):
				continue
			for pt in pts:
				if absf(pt.x - g.x) < 10.0 and pt.y - g.y < 6.0 and g.y - pt.y < 30.0:
					hide[n] = true
					break
	for n in _decor_hidden:
		if not hide.has(n):
			_decor_mm.set_instance_transform_2d(n, _decor_xf[n])
	var now := PackedInt32Array()
	for n: int in hide:
		now.append(n)
		_decor_mm.set_instance_transform_2d(n, Transform2D(Vector2.ZERO, Vector2.ZERO, _decor_xf[n].origin))
	_decor_hidden = now


## A dirt track: a soft dark edge, the trodden earth and two pale wheel ruts.
func _draw_track(pts: PackedVector2Array) -> void:
	_routes.draw_polyline(pts, Color(0.32, 0.22, 0.2, 0.35), 11.0)
	_routes.draw_polyline(pts, Color(0.62, 0.45, 0.3, 0.9), 8.0)
	_routes.draw_polyline(pts, Color(0.8, 0.64, 0.44, 0.95), 6.0)
	for side: float in [-1.5, 1.5]:
		var rut := PackedVector2Array()
		for i in pts.size():
			var tng := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			rut.append(pts[i] + Vector2(-tng.y, tng.x) * side)
		_routes.draw_polyline(rut, Color(0.92, 0.8, 0.6, 0.7), 1.0)


## Built roads or caravan routes changed: about one wagon per two road stretches (at most 16) plus one
## gold-laden wagon per open caravan route.
func _set_road_paths(paths: Array[PackedVector2Array], trails: Array[PackedVector2Array]) -> void:
	if paths == _road_paths and trails == _caravan_trails:
		return
	_road_paths = paths
	_caravan_trails = trails
	_wagon_list.clear()
	_wagon_rng.seed = paths.size() * 7919 + trails.size() * 31 + 1
	var add := func(pts: PackedVector2Array, gold: bool) -> void:
		var total := 0.0
		for i in range(1, pts.size()):
			total += pts[i - 1].distance_to(pts[i])
		_wagon_list.append({"pts": pts, "len": total, "s": _wagon_rng.randf() * total, "gold": gold,
				"dir": 1.0 if _wagon_rng.randf() < 0.5 else -1.0, "speed": _wagon_rng.randf_range(9.0, 15.0),
				"wait": _wagon_rng.randf() * 3.0})
	for i in mini((paths.size() + 1) / 2, 16):
		add.call(paths[_wagon_rng.randi() % paths.size()], false)
	for t in trails:
		add.call(t, true)
	set_process(not _wagon_list.is_empty())
	_wagons.queue_redraw()


func _process(delta: float) -> void:
	if _wagon_list.is_empty():
		set_process(false)
		return
	for w in _wagon_list:
		if float(w["wait"]) > 0.0:
			w["wait"] = float(w["wait"]) - delta
			continue
		var length := float(w["len"])
		w["s"] = float(w["s"]) + float(w["dir"]) * float(w["speed"]) * delta
		if float(w["s"]) <= 0.0 or float(w["s"]) >= length:   # at a town: rest a while, then drive back
			w["s"] = clampf(float(w["s"]), 0.0, length)
			w["dir"] = -float(w["dir"])
			w["wait"] = _wagon_rng.randf_range(1.5, 5.0)
	_wagons.queue_redraw()


func _draw_wagons() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for w in _wagon_list:
		var pts: PackedVector2Array = w["pts"]
		var s := float(w["s"])
		var i := 1
		while i < pts.size() - 1 and s > pts[i - 1].distance_to(pts[i]):
			s -= pts[i - 1].distance_to(pts[i])
			i += 1
		var seg := pts[i] - pts[i - 1]
		var pos := pts[i - 1] + seg.normalized() * minf(s, seg.length())
		var facing := signf(seg.x * float(w["dir"]))
		if facing == 0.0:
			facing = 1.0
		var bob := 0.0 if float(w["wait"]) > 0.0 else roundf(sin(t * 14.0 + float(w["len"])) * 0.5)
		_wagons.draw_set_transform((pos + Vector2(0, bob - 6)).round(), 0.0, Vector2(facing * 2.0, 2.0))
		_wagons.draw_texture(WAGON_TEX, -WAGON_TEX.get_size() * 0.5,
				Color(1.0, 0.86, 0.45) if w["gold"] else Color.WHITE)
	_wagons.draw_set_transform(Vector2.ZERO)


## First frame of a SpriteKiln export as [AtlasTexture, pivot].
static func _frame(base_path: String) -> Array:
	return KilnFrames.first_frame(base_path)


## Sea zone id + 1 per cell (R + G*256), 0 on land.
static func _zone_image(m: WorldMap) -> Image:
	var img := Image.create_empty(m.width, m.height, false, Image.FORMAT_RGB8)
	if m.sea_zone.size() != m.width * m.height:
		return img
	var data := PackedByteArray()
	data.resize(m.width * m.height * 3)
	for i in m.sea_zone.size():
		var v := m.sea_zone[i] + 1
		data[i * 3] = v & 255
		data[i * 3 + 1] = (v >> 8) & 255
	img.set_data(m.width, m.height, false, Image.FORMAT_RGB8, data)
	return img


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


## The land colours spread one cell into the sea, so the shader's smooth (bilinear) read of them never pulls
## sea blue into a coast.
static func _land_image(m: WorldMap, base: Image) -> Image:
	var img := base.duplicate() as Image
	img.convert(Image.FORMAT_RGB8)
	for y in m.height:
		for x in m.width:
			if m.cell[y * m.width + x] >= 0:
				continue
			var sum := Color(0, 0, 0)
			var k := 0
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
				if m.cell_at(x + d.x, y + d.y) >= 0:
					sum += base.get_pixel(x + d.x, y + d.y)
					k += 1
			if k > 0:
				img.set_pixel(x, y, Color(sum.r / k, sum.g / k, sum.b / k))
	return img


## Terrain colour per cell (RGB) and its ground pattern for the shader (A = GROUND[terrain] / 255, 0 = sea):
## province colour, sand on coasts, sea by depth. The detail (grass, ripples, strata...) is drawn by the shader.
const GROUND := {"plains": 1, "forest": 2, "hills": 3, "mountains": 4, "snow": 5, "desert": 6, "swamp": 7}


static func _base_image(m: WorldMap) -> Image:
	var w := m.width
	var h := m.height
	var colors := {}
	for t: String in GameData.table("terrain"):
		if not t.begins_with("_"):
			colors[t] = Color(GameData.terrain(t)["color"])
	var data := PackedByteArray()
	data.resize(w * h * 4)
	for y in h:
		for x in w:
			var i := y * w + x
			var p := m.cell[i]
			var e := m.elevation[i]
			var c: Color
			var g := 0
			if p < 0:
				var depth := clampf(-e, 0.0, 1.0)
				c = Color("#7cc8ea").lerp(Color("#2d5fae"), clampf(depth * 2.2, 0.0, 1.0))
			else:
				var t := m.terrain[p]
				g = GROUND.get(t, 1)
				c = colors.get(t, Color.GREEN).lightened(e * 0.06)
				var coast := m.cell_at(x + 1, y) < 0 or m.cell_at(x - 1, y) < 0 or m.cell_at(x, y + 1) < 0 or m.cell_at(x, y - 1) < 0
				if coast and t != "snow":
					c = c.lerp(Color("#ecdca2"), 0.55)
			data[i * 4] = int(c.r8)
			data[i * 4 + 1] = int(c.g8)
			data[i * 4 + 2] = int(c.b8)
			data[i * 4 + 3] = g
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
