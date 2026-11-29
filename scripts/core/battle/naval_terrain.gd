class_name NavalTerrain
extends RefCounted
## The water of a naval battle: an optional coast along the top and/or bottom edge (land: ships cannot go
## there), rocks (circles: block ships and missiles) and shallows (circles: ships slow down). Deterministic
## from its seed. Kinds: "open" (open sea, a few rocks), "coast" (a zone by the land: coast, shallows, more
## rocks), "lake" (a narrow field between two shores).

const STEP := 40.0   # coastline sample spacing (px)

var kind: String = "open"
var width: float = 2400.0
var height: float = 1300.0
var coast_top: PackedFloat32Array = []      # land above this y (per STEP of x); empty = no coast there
var coast_bottom: PackedFloat32Array = []   # land below this y
var rock_x: PackedFloat32Array = []
var rock_y: PackedFloat32Array = []
var rock_r: PackedFloat32Array = []
var shoal_x: PackedFloat32Array = []
var shoal_y: PackedFloat32Array = []
var shoal_r: PackedFloat32Array = []


## `margin` = width of the deployment strips on the left and right kept free of rocks.
static func generate(seed_value: int, field_w: float, field_h: float, terrain_kind: String, margin: float) -> NavalTerrain:
	var t := NavalTerrain.new()
	t.kind = terrain_kind
	t.width = field_w
	t.height = field_h
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var top := terrain_kind == "lake" or (terrain_kind == "coast" and rng.randf() < 0.5)
	var bottom := terrain_kind == "lake" or (terrain_kind == "coast" and not top)
	var depth := field_h * (0.1 if terrain_kind == "lake" else 0.16)
	if top:
		t.coast_top = _coastline(rng, field_w, depth)
	if bottom:
		t.coast_bottom = _coastline(rng, field_w, depth)
		for i in t.coast_bottom.size():
			t.coast_bottom[i] = field_h - t.coast_bottom[i]
	var rocks := {"open": 3, "coast": 5, "lake": 3}.get(terrain_kind, 3) as int
	var shoals := 0 if terrain_kind == "open" else 3
	var tries := 0
	while t.rock_x.size() < rocks and tries < 200:
		tries += 1
		var r := rng.randf_range(26.0, 60.0)
		var p := Vector2(rng.randf_range(margin + 80.0, field_w - margin - 80.0), rng.randf_range(r + 60.0, field_h - r - 60.0))
		if not t.water_at(p.x, p.y, r + 50.0) or t._near_rock(p, r + 140.0):
			continue
		t.rock_x.append(p.x)
		t.rock_y.append(p.y)
		t.rock_r.append(r)
	tries = 0
	while t.shoal_x.size() < shoals and tries < 200:
		tries += 1
		var r := rng.randf_range(80.0, 150.0)
		# shallows lie by the shore
		var x := rng.randf_range(margin, field_w - margin)
		var y: float
		if not t.coast_top.is_empty() and (t.coast_bottom.is_empty() or rng.randf() < 0.5):
			y = t.coast_y_top(x) + r * 0.6
		elif not t.coast_bottom.is_empty():
			y = t.coast_y_bottom(x) - r * 0.6
		else:
			y = rng.randf_range(r, field_h - r)
		t.shoal_x.append(x)
		t.shoal_y.append(y)
		t.shoal_r.append(r)
	return t


static func _coastline(rng: RandomNumberGenerator, field_w: float, depth: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	var n := int(ceil(field_w / STEP)) + 1
	var p1 := rng.randf() * TAU
	var p2 := rng.randf() * TAU
	var f1 := rng.randf_range(1.0, 2.2)
	var f2 := rng.randf_range(3.0, 5.5)
	for i in n:
		var u := float(i) / float(n - 1)
		out.append(depth * (1.0 + 0.45 * sin(u * TAU * f1 + p1) + 0.2 * sin(u * TAU * f2 + p2)))
	return out


func coast_y_top(x: float) -> float:
	return _sample(coast_top, x) if not coast_top.is_empty() else -1.0e9


func coast_y_bottom(x: float) -> float:
	return _sample(coast_bottom, x) if not coast_bottom.is_empty() else 1.0e9


func _sample(line: PackedFloat32Array, x: float) -> float:
	var f := clampf(x / STEP, 0.0, float(line.size() - 1))
	var i := mini(int(f), line.size() - 2)
	return lerpf(line[i], line[i + 1], f - float(i))


func _near_rock(p: Vector2, dist: float) -> bool:
	for i in rock_x.size():
		if p.distance_to(Vector2(rock_x[i], rock_y[i])) < dist + rock_r[i]:
			return true
	return false


## Open water for a hull of radius `r` at (x, y): not on land, not on a rock.
func water_at(x: float, y: float, r: float = 0.0) -> bool:
	if y - r < coast_y_top(x) or y + r > coast_y_bottom(x):
		return false
	for i in rock_x.size():
		var dx := x - rock_x[i]
		var dy := y - rock_y[i]
		var lim := r + rock_r[i]
		if dx * dx + dy * dy < lim * lim:
			return false
	return true


## Speed factor at (x, y): 1 in deep water, less in the shallows.
func speed_at(x: float, y: float, shallows_speed: float) -> float:
	for i in shoal_x.size():
		var dx := x - shoal_x[i]
		var dy := y - shoal_y[i]
		if dx * dx + dy * dy < shoal_r[i] * shoal_r[i]:
			return shallows_speed
	return 1.0


## Does a rock stand between a and b (a missile hits it instead)?
func rock_between(a: Vector2, b: Vector2) -> bool:
	var ab := b - a
	var len2 := maxf(ab.length_squared(), 0.001)
	for i in rock_x.size():
		var c := Vector2(rock_x[i], rock_y[i])
		var t := clampf((c - a).dot(ab) / len2, 0.0, 1.0)
		if (a + ab * t).distance_squared_to(c) < rock_r[i] * rock_r[i]:
			return true
	return false


## Where a hull of radius r pushed onto land or a rock is put back: the nearest open water.
func push_out(p: Vector2, r: float) -> Vector2:
	var q := p
	for i in rock_x.size():
		var c := Vector2(rock_x[i], rock_y[i])
		var d := q - c
		var lim := r + rock_r[i]
		if d.length_squared() < lim * lim:
			q = c + (d.normalized() if d.length_squared() > 0.01 else Vector2.RIGHT) * lim
	q.y = maxf(q.y, coast_y_top(q.x) + r)
	q.y = minf(q.y, coast_y_bottom(q.x) - r)
	return q
