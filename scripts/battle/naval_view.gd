class_name NavalView
extends Node2D
## Draws a NavalSim: the sea (one shader), the shore and rocks, one Sprite2D per ship (a few dozen at most:
## nodes are fine here) picking the direction nearest its heading, wakes, missiles, health and boarding bars,
## and the effects. Reads the sim on the main thread (the sim is stepped there too).

const WATER_SHADER := preload("res://assets/shaders/naval_water.gdshader")
const SHIP_SHADER := preload("res://assets/shaders/naval_ship.gdshader")
# screen angle of each export direction (0 = east, y down)
const DIR_ANGLE := {"e": 0.0, "se": 45.0, "s": 90.0, "sw": 135.0, "w": 180.0, "nw": -135.0, "n": -90.0, "ne": -45.0}
const WAKE_POINTS := 14
const WAKE_EVERY := 0.12
const MAX_FX := 120

var sim: NavalSim
var team_colors: Array[Color] = [Color(0.35, 0.6, 1.0), Color(1.0, 0.32, 0.3)]
var interp: float = 1.0

var _water: ColorRect
var _land: Node2D
var _sorted: Node2D
var _under: Node2D
var _overlay: Node2D
var _ships: Array[Sprite2D] = []
var _mats: Array[ShaderMaterial] = []
var _textures: Array[Texture2D] = []      # per ship kind
var _wakes: Array[PackedVector2Array] = []
var _wake_t: float = 0.0
var _fx: Array[Dictionary] = []
var _tex_cache: Dictionary = {}


func setup(naval: NavalSim, colors: Array[Color] = []) -> void:
	sim = naval
	if colors.size() == 2:
		team_colors = colors
	for c in get_children():
		c.queue_free()
	_ships.clear()
	_mats.clear()
	_wakes.clear()
	_fx.clear()
	_textures.clear()
	for k in sim.kind_names.size():
		var path := sim.sheets[k].base_path
		_textures.append(load(path + ".png") as Texture2D if path != "" else null)
	_water = ColorRect.new()
	_water.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_water.position = Vector2(-600, -600)
	_water.size = Vector2(sim.width + 1200, sim.height + 1200)
	var wm := ShaderMaterial.new()
	wm.shader = WATER_SHADER
	wm.set_shader_parameter("field", _water.size)
	var t := sim.terrain
	var shoals: Array[Vector3] = []
	for i in mini(t.shoal_x.size(), 8):
		shoals.append(Vector3(t.shoal_x[i] + 600.0, t.shoal_y[i] + 600.0, t.shoal_r[i]))
	wm.set_shader_parameter("shoals", shoals)
	wm.set_shader_parameter("shoal_count", shoals.size())
	_water.material = wm
	add_child(_water)
	_land = Node2D.new()
	_land.draw.connect(_draw_land)
	add_child(_land)
	_under = Node2D.new()   # team-coloured rings on the water under the hulls
	_under.draw.connect(_draw_under)
	add_child(_under)
	_sorted = Node2D.new()
	_sorted.y_sort_enabled = true
	add_child(_sorted)
	_add_props()
	for i in sim.count:
		_add_ship_sprite(i)
	_overlay = Node2D.new()
	_overlay.z_index = 5
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_update_wind()


func _add_ship_sprite(i: int) -> void:
	var s := Sprite2D.new()
	s.centered = false
	var k := sim.kind[i]
	var at := AtlasTexture.new()
	at.atlas = _textures[k]
	s.texture = at
	var mat := ShaderMaterial.new()
	mat.shader = SHIP_SHADER
	mat.set_shader_parameter("team_color", team_colors[sim.team[i]])
	s.material = mat
	_sorted.add_child(s)
	_ships.append(s)
	_mats.append(mat)
	var wake := PackedVector2Array()
	_wakes.append(wake)


## Rocks (the battle's rock sprite, sized to the rock), and trees and bushes along the shore.
func _add_props() -> void:
	var t := sim.terrain
	var rock := _tex("res://assets/spritekiln/rock/rock")
	for i in t.rock_x.size():
		var s := Sprite2D.new()
		s.texture = rock
		var sc := clampf(round(t.rock_r[i] * 2.2 / 44.0 * 2.0) / 2.0, 1.0, 2.0)
		s.scale = Vector2(sc, sc)
		s.offset = Vector2(0, -12)
		s.position = Vector2(t.rock_x[i], t.rock_y[i] + t.rock_r[i] * 0.3)
		_sorted.add_child(s)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(sim.width) * 7 + t.rock_x.size()
	var trees: Array[Texture2D] = [_tex("res://assets/spritekiln/tree_oak/tree_oak"),
			_tex("res://assets/spritekiln/tree_pine/tree_pine"), _tex("res://assets/spritekiln/bush/bush")]
	for side in 2:
		var line := t.coast_top if side == 0 else t.coast_bottom
		if line.is_empty():
			continue
		var x := 30.0
		while x < sim.width:
			var edge := t.coast_y_top(x) if side == 0 else t.coast_y_bottom(x)
			var y := edge - rng.randf_range(40.0, 150.0) if side == 0 else edge + rng.randf_range(50.0, 140.0)
			if y > -40.0 and y < sim.height + 40.0:
				var s := Sprite2D.new()
				s.texture = trees[rng.randi_range(0, 2)]
				s.offset = Vector2(0, -24)
				s.position = Vector2(x + rng.randf_range(-20, 20), y)
				_sorted.add_child(s)
			x += rng.randf_range(70.0, 150.0)


func _tex(base: String) -> AtlasTexture:
	if _tex_cache.has(base):
		return _tex_cache[base]
	var f := KilnFrames.first_frame(base) if KilnFrames.exists(base) else [null, Vector2.ZERO]
	_tex_cache[base] = f[0]
	return f[0]


func add_effects(events: Array[Dictionary]) -> void:
	for e in events:
		var fx := e.duplicate()
		fx["age"] = 0.0
		fx["life"] = {&"impact": 0.6, &"smoke": 1.0, &"ram": 0.7, &"sunk": 2.4, &"captured": 1.6, &"grapple": 0.6,
				&"wind": 2.0, &"escaped": 1.0}.get(e["spell"], 0.7)
		_fx.append(fx)
	if _fx.size() > MAX_FX:
		_fx = _fx.slice(_fx.size() - MAX_FX)


func _process(delta: float) -> void:
	if sim == null:
		return
	while _ships.size() < sim.count:   # ships added later (none yet, but keep in step)
		_add_ship_sprite(_ships.size())
	_wake_t += delta
	var sample := _wake_t >= WAKE_EVERY
	if sample:
		_wake_t = 0.0
	for i in sim.count:
		_place_ship(i)
		if sample:
			var w := _wakes[i]
			if sim.active(i) and sim.speed[i] > 4.0:
				w.append(Vector2(sim.px[i], sim.py[i]))
			elif w.size() > 0:
				w.remove_at(0)
			if w.size() > WAKE_POINTS:
				w.remove_at(0)
			_wakes[i] = w
	for fx in _fx:
		fx["age"] += delta
	_fx = _fx.filter(func(fx: Dictionary) -> bool: return fx["age"] < fx["life"])
	_update_wind()
	_overlay.queue_redraw()
	_under.queue_redraw()


func _draw_under() -> void:
	for i in sim.count:
		if not sim.active(i):
			continue
		var p := Vector2(lerpf(sim.prev_x[i], sim.px[i], interp), lerpf(sim.prev_y[i], sim.py[i], interp))
		var r := sim.k_radius[sim.kind[i]]
		var col := team_colors[sim.team[i]]
		_under.draw_set_transform(p, 0.0, Vector2(1.0, 0.5))
		_under.draw_circle(Vector2.ZERO, r * 1.1, Color(col.r, col.g, col.b, 0.28))
		_under.draw_arc(Vector2.ZERO, r * 1.1, 0, TAU, 28, Color(col.r, col.g, col.b, 0.8), 3.0)
	_under.draw_set_transform(Vector2.ZERO)


func _update_wind() -> void:
	var w := sim.wind()
	(_water.material as ShaderMaterial).set_shader_parameter("wind", Vector2.from_angle(w.x))


## The frame of ship i now: the direction nearest its heading, its idle loop or its volley.
func _place_ship(i: int) -> void:
	var s := _ships[i]
	var k := sim.kind[i]
	var sh := sim.sheets[k]
	var pos := Vector2(lerpf(sim.prev_x[i], sim.px[i], interp), lerpf(sim.prev_y[i], sim.py[i], interp))
	var dir := _dir_for(sh, sim.heading[i])
	var cells: PackedInt32Array
	var cell := 0
	if sim.state[i] == NavalSim.STATE_ATTACK and sim.alive[i] == 1 and sh.dir_attack.has(dir):
		cells = sh.dir_attack[dir]
		cell = cells[_frame_at(sh.attack_ends, sim.anim_t[i], cells.size())]
	elif sh.dir_idle.has(dir):
		cells = sh.dir_idle[dir]
		var t := fmod(Time.get_ticks_msec() / 1000.0 + float(i) * 0.37, sh.idle_length)
		cell = cells[_frame_at(sh.idle_ends, t, cells.size())]
	else:
		cell = sh.idle_frame
	var fs := float(sh.frame_size)
	var at := s.texture as AtlasTexture
	at.region = Rect2((cell % sh.columns) * fs, (cell / sh.columns) * fs, fs, fs)
	var mat := _mats[i]
	var sink := 0.0
	var down := 0.0
	if sim.alive[i] == 0:
		sink = clampf(sim.sink_t[i] / NavalSim.SINK_TIME, 0.0, 1.0)
		down = sink * sh.pivot.y * 0.7
	s.visible = sink < 1.0
	s.position = pos + Vector2(0, down)
	s.offset = -sh.pivot
	s.rotation = sink * 0.35 * (1.0 if i % 2 == 0 else -1.0)
	s.modulate.a = 0.0 if sim.escaped[i] == 1 else 1.0
	mat.set_shader_parameter("team_color", team_colors[sim.team[i]])
	mat.set_shader_parameter("flash", clampf(sim.flash_t[i] / 0.12, 0.0, 1.0))
	mat.set_shader_parameter("sink", sink)
	mat.set_shader_parameter("cut", (sh.pivot.y + 3.0 - down) / fs if sink > 0.0 else 1.0)
	var tw := float(_textures[k].get_width())
	var th := float(_textures[k].get_height())
	mat.set_shader_parameter("region", Vector4(at.region.position.x / tw, at.region.position.y / th, fs / tw, fs / th))


static func _frame_at(ends: PackedFloat32Array, t: float, n: int) -> int:
	for f in mini(ends.size(), n):
		if t < ends[f]:
			return f
	return n - 1


static func _dir_for(sh: BattleSheet, head: float) -> String:
	var best := "se"
	var best_d := 999.0
	var deg := rad_to_deg(head)
	for d: String in sh.dir_idle:
		var diff := absf(wrapf(deg - float(DIR_ANGLE.get(d, 45.0)), -180.0, 180.0))
		if diff < best_d:
			best_d = diff
			best = d
	return best


# ------------------------------------------------------------------ drawing

func _draw_land() -> void:
	var t := sim.terrain
	var grass := Color(0.45, 0.68, 0.36)
	var sand := Color(0.93, 0.84, 0.6)
	for side in 2:
		var line := t.coast_top if side == 0 else t.coast_bottom
		if line.is_empty():
			continue
		var pts := PackedVector2Array()
		var shore := PackedVector2Array()
		for i in line.size():
			shore.append(Vector2(i * NavalTerrain.STEP, line[i]))
		var far := -600.0 if side == 0 else sim.height + 600.0
		pts.append(Vector2(-600, far))
		pts.append(Vector2(-600, line[0]))
		pts.append_array(shore)
		pts.append(Vector2(sim.width + 600, line[line.size() - 1]))
		pts.append(Vector2(sim.width + 600, far))
		_land.draw_colored_polygon(pts, sand)
		# grass a little inland, the sand stays as a beach
		var inland := PackedVector2Array()
		var off := -26.0 if side == 0 else 26.0
		inland.append(Vector2(-600, far))
		inland.append(Vector2(-600, line[0] + off))
		for p in shore:
			inland.append(p + Vector2(0, off))
		inland.append(Vector2(sim.width + 600, line[line.size() - 1] + off))
		inland.append(Vector2(sim.width + 600, far))
		_land.draw_colored_polygon(inland, grass)
		_land.draw_polyline(shore, Color(1, 1, 1, 0.75), 5.0)   # surf
	for i in t.rock_x.size():
		_land.draw_set_transform(Vector2(t.rock_x[i], t.rock_y[i] + t.rock_r[i] * 0.25), 0.0, Vector2(1.0, 0.55))
		_land.draw_arc(Vector2.ZERO, t.rock_r[i] * 1.05, 0, TAU, 32, Color(1, 1, 1, 0.45), 4.0)
		_land.draw_set_transform(Vector2.ZERO)


func _draw_overlay() -> void:
	# wakes: a fading line of foam behind moving ships
	for i in sim.count:
		var w := _wakes[i]
		for n in w.size():
			var a := float(n + 1) / float(w.size() + 1)
			var r := sim.k_radius[sim.kind[i]] * (0.08 + 0.12 * (1.0 - a))
			_overlay.draw_circle(w[n], r, Color(1, 1, 1, 0.3 * a))
	# grapples: ropes between the hulls
	for i in sim.count:
		var j := sim.grapple[i]
		if j >= 0 and sim.active(i) and sim.active(j):
			var a := Vector2(sim.px[i], sim.py[i] - 14)
			var b := Vector2(sim.px[j], sim.py[j] - 14)
			for n in 3:
				var o := Vector2(0, (n - 1) * 8)
				_overlay.draw_line(a + o, b + o, Color(0.45, 0.32, 0.2), 2.0)
	# missiles
	for p in sim.proj_count:
		var f := sim.pr_t[p] / sim.pr_dur[p]
		var s := Vector2(sim.pr_sx[p], sim.pr_sy[p])
		var e := Vector2(sim.pr_ex[p], sim.pr_ey[p])
		var arc := sin(f * PI) * minf(s.distance_to(e) * 0.18, 70.0)
		var pos := s.lerp(e, f) - Vector2(0, arc)
		var next := s.lerp(e, minf(f + 0.05, 1.0)) - Vector2(0, sin(minf(f + 0.05, 1.0) * PI) * minf(s.distance_to(e) * 0.18, 70.0))
		_draw_missile(sim.k_missile[sim.pr_kind[p]], pos, (next - pos).normalized())
	# health and boarding bars
	for i in sim.count:
		if not sim.active(i):
			continue
		var k := sim.kind[i]
		var top := Vector2(sim.px[i], sim.py[i]) - Vector2(0, sim.sheets[k].pivot.y * 0.95)
		var wbar := sim.k_radius[k] * 1.4
		var frac := clampf(sim.hp[i] / sim.k_hp[k], 0.0, 1.0)
		_overlay.draw_rect(Rect2(top - Vector2(wbar * 0.5, 0), Vector2(wbar, 6)), Color(0, 0, 0, 0.55))
		_overlay.draw_rect(Rect2(top - Vector2(wbar * 0.5, 0) + Vector2(1, 1), Vector2((wbar - 2) * frac, 4)),
				team_colors[sim.team[i]].lerp(Color.WHITE, 0.2))
		var j := sim.grapple[i]
		if j >= 0 and sim.active(j):   # tug of war: our crew against theirs
			var mid := (Vector2(sim.px[i], sim.py[i]) + Vector2(sim.px[j], sim.py[j])) * 0.5 - Vector2(0, 70)
			var share := sim.strength[i] / maxf(sim.strength[i] + sim.strength[j], 0.001)
			_overlay.draw_rect(Rect2(mid - Vector2(50, 0), Vector2(100, 10)), Color(0, 0, 0, 0.6))
			_overlay.draw_rect(Rect2(mid - Vector2(49, -1), Vector2(98 * share, 8)), team_colors[sim.team[i]])
			_overlay.draw_rect(Rect2(mid - Vector2(49, -1) + Vector2(98 * share, 0), Vector2(98 * (1.0 - share), 8)),
					team_colors[sim.team[j]])
			_draw_swords(mid - Vector2(0, 16))
	for fx in _fx:
		_draw_fx(fx)


func _draw_missile(kind: String, p: Vector2, d: Vector2) -> void:
	match kind:
		"bullet":   # a cannonball
			_overlay.draw_circle(p, 4.0, Color(0.2, 0.18, 0.25))
			_overlay.draw_circle(p - Vector2(1, 1), 1.5, Color(0.6, 0.6, 0.7))
		"fireball":
			_overlay.draw_line(p, p - d * 16.0, Color(1.0, 0.5, 0.1, 0.6), 5.0)
			_overlay.draw_circle(p, 5.0, Color(1.0, 0.75, 0.25))
		"orb":
			_overlay.draw_circle(p, 6.0, Color(0.45, 1.0, 0.55, 0.45))
			_overlay.draw_circle(p, 3.5, Color(0.8, 1.0, 0.8))
		"axe":
			var r := Vector2.from_angle(Time.get_ticks_msec() / 60.0) * 6.0
			_overlay.draw_line(p - r, p + r, Color(0.55, 0.38, 0.22), 3.0)
			_overlay.draw_circle(p + r, 3.0, Color(0.8, 0.82, 0.88))
		_:   # a volley of arrows
			for n in 3:
				var o := Vector2(-d.y, d.x) * float(n - 1) * 6.0
				_overlay.draw_line(p + o, p + o - d * 14.0, Color(0.95, 0.9, 0.8), 2.0)


func _draw_swords(p: Vector2) -> void:
	var c := Color(0.95, 0.95, 1.0)
	_overlay.draw_line(p + Vector2(-8, -8), p + Vector2(8, 8), c, 3.0)
	_overlay.draw_line(p + Vector2(8, -8), p + Vector2(-8, 8), c, 3.0)


func _draw_fx(fx: Dictionary) -> void:
	var k: float = fx["age"] / fx["life"]
	var p: Vector2 = fx.get("pos", Vector2.ZERO)
	match fx["spell"]:
		&"impact":
			if fx.get("rock", false):
				_overlay.draw_circle(p, 6.0 + 8.0 * k, Color(0.75, 0.7, 0.65, 0.6 * (1.0 - k)))
			elif fx["hit"]:
				var col := Color(1.0, 0.6, 0.2, 1.0 - k) if fx.get("fire", false) else Color(1.0, 0.95, 0.7, 1.0 - k)
				var r := 4.0 + 10.0 * k
				_overlay.draw_line(p - Vector2(r, 0), p + Vector2(r, 0), col, 3.0)
				_overlay.draw_line(p - Vector2(0, r), p + Vector2(0, r), col, 3.0)
				for n in 4:   # splinters
					var a := float(n) * 1.6 + 0.4
					_overlay.draw_rect(Rect2(p + Vector2(cos(a), sin(a) - 0.6) * 18.0 * k, Vector2(3, 3)), Color(0.6, 0.42, 0.25, 1.0 - k))
			else:   # a splash in the water
				_overlay.draw_arc(p, 4.0 + 16.0 * k, 0, TAU, 16, Color(1, 1, 1, 0.8 * (1.0 - k)), 2.0)
				_overlay.draw_rect(Rect2(p + Vector2(-2, -14.0 * sin(k * PI)), Vector2(4, 8)), Color(0.85, 0.95, 1.0, 1.0 - k))
			if float(fx.get("burst", 0.0)) > 0.0:
				_overlay.draw_circle(p, float(fx["burst"]) * (0.5 + 0.5 * k), Color(1.0, 0.7, 0.3, 0.3 * (1.0 - k)))
		&"smoke":
			for n in 3:
				_overlay.draw_circle(p + Vector2(float(n - 1) * 5.0, -12.0 * k - float(n) * 3.0), 3.5 + 5.0 * k,
						Color(0.85, 0.84, 0.88, 0.45 * (1.0 - k)))
		&"ram":
			for n in 7:
				var a := float(n) * 0.9
				_overlay.draw_rect(Rect2(p + Vector2(cos(a), sin(a) - 0.8) * 34.0 * k, Vector2(5, 3)), Color(0.62, 0.43, 0.26, 1.0 - k))
			_overlay.draw_arc(p, 10.0 + 30.0 * k, 0, TAU, 20, Color(1, 1, 1, 0.8 * (1.0 - k)), 3.0)
		&"sunk":   # rings and bubbles where it went down
			var r: float = fx.get("radius", 40.0)
			for n in 3:
				var kk := clampf(k * 1.4 - float(n) * 0.2, 0.0, 1.0)
				_overlay.draw_set_transform(p, 0.0, Vector2(1.0, 0.5))
				_overlay.draw_arc(Vector2.ZERO, r * (0.4 + kk), 0, TAU, 28, Color(1, 1, 1, 0.6 * (1.0 - kk)), 3.0)
				_overlay.draw_set_transform(Vector2.ZERO)
			for n in 6:
				var a := float(n) * 1.1
				_overlay.draw_circle(p + Vector2(cos(a) * r * 0.5, sin(a) * r * 0.3 - 20.0 * k), 3.0, Color(0.85, 0.95, 1.0, 1.0 - k))
		&"captured":   # the new owner's colour bursts over the ship
			var col: Color = team_colors[int(fx.get("team", 0))]
			_overlay.draw_arc(p - Vector2(0, 30), 20.0 + 50.0 * k, 0, TAU, 32, Color(col.r, col.g, col.b, 1.0 - k), 5.0)
			_draw_swords(p - Vector2(0, 60 + 20.0 * k))
		&"grapple":
			_overlay.draw_arc(p, 8.0 + 18.0 * k, 0, TAU, 16, Color(0.9, 0.8, 0.6, 1.0 - k), 2.0)
		&"escaped":
			_overlay.draw_arc(p, 20.0 + 40.0 * k, 0, TAU, 24, Color(1, 1, 1, 0.6 * (1.0 - k)), 2.0)
		&"fireball":
			var r: float = float(fx["radius"]) * (0.4 + 0.6 * k)
			_overlay.draw_circle(p, r, Color(1.0, 0.55, 0.15, 0.55 * (1.0 - k)))
			_overlay.draw_circle(p, r * 0.55, Color(1.0, 0.9, 0.5, 0.7 * (1.0 - k)))
		&"heal":
			_overlay.draw_arc(p, float(fx["radius"]) * (0.6 + 0.4 * k), 0, TAU, 48, Color(0.5, 1.0, 0.55, 1.0 - k), 4.0)
			_overlay.draw_circle(p, float(fx["radius"]), Color(0.5, 1.0, 0.6, 0.18 * (1.0 - k)))
		&"lightning":
			var pts: Array = fx["points"]
			for i in range(1, pts.size()):
				var a: Vector2 = pts[i - 1] - Vector2(0, 30)
				var b: Vector2 = pts[i] - Vector2(0, 30)
				var mid := (a + b) * 0.5 + Vector2(randf_range(-14, 14), randf_range(-14, 14))
				_overlay.draw_polyline(PackedVector2Array([a, mid, b]), Color(0.75, 0.85, 1.0, 1.0 - k), 4.0)
				_overlay.draw_polyline(PackedVector2Array([a, mid, b]), Color(1, 1, 1, 1.0 - k), 1.5)
		&"wind":   # gusts sweeping over the sea
			var w := sim.wind()
			var d := Vector2.from_angle(w.x)
			for n in 12:
				var base := Vector2(fmod(float(n) * 397.0, sim.width), fmod(float(n) * 251.0, sim.height))
				var q := base + d * 300.0 * k
				_overlay.draw_line(q, q + d * 60.0, Color(1, 1, 1, 0.5 * sin(k * PI)), 3.0)
