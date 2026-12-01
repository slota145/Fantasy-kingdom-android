class_name BattleTerrain
extends RefCounted
## The battlefield's ground: a coarse grid of terrain types plus the decorations standing on it (trees, rocks,
## bushes). Generated from a seed and the province's terrain ("battle" block of data/terrain.json).
##
## Effects (ground units only — flyers ignore the ground):
## forest: slow (riders slower still), 35% of missiles stop in the branches; hill: +20% damage, archers +20%
## range; ford: slow; water and rock: impassable. A river crosses the field top to bottom; ground units
## cross it only at its fords (see `route`).

const CELL := 16.0
const OPEN := 0
const FOREST := 1
const HILL := 2
const WATER := 3
const FORD := 4
const ROCK := 5
const RAMPART := 6   # the walkway right behind a castle wall: like a hill for archers, and cover
const WALL := 7      # castle wall (and the gate while it stands)

const SPEED := [1.0, 0.65, 0.85, 0.0, 0.5, 0.0, 1.0, 0.0]   # by type (ground units)
const BLOCKS: PackedByteArray = [0, 0, 0, 1, 0, 1, 0, 1]   # impassable types
const SPEED_RIDER_FOREST := 0.45                  # fast riders in a forest
const FOREST_COVER := 0.35                        # chance a missile at a unit in a forest is stopped
const RAMPART_COVER := 0.5                        # ... at a unit on the ramparts
const WALL_HALF := 12.0                           # half thickness of a castle wall
const RAMPART_DEPTH := 80.0                       # the walkway behind it
const GATE_HALF := 34.0                           # half height of the gate opening
const WALL_SEG_STEP := 32.0                       # screen px between wall segment sprites
const HILL_DAMAGE := 1.2
const HILL_RANGE := 1.2

const PROP_OAK := 0
const PROP_PINE := 1
const PROP_ROCK := 2
const PROP_BUSH := 3
const PROP_WALL := 4
const PROP_TOWER := 5
const PROP_BREACH := 6
const PROP_NAMES: PackedStringArray = ["tree_oak", "tree_pine", "rock", "bush", "wall_segment", "wall_tower", "wall_breach"]
const SECTIONS_PER_SIDE := 2   # wall sections (breakable by siege machines) on each side of the gate

var width: float
var height: float
var gw: int
var gh: int
var cells := PackedByteArray()
## River: centre x for every grid row (empty = no river), half width in px, fords as [y_from, y_to] in px.
var river_x := PackedFloat32Array()
var river_half: float = 0.0
var fords: Array[Vector2] = []
## A castle wall instead of a river: the same routing (river_x = the wall line, the gate = the only "ford").
var wall := false
var wall_side: float = 1.0      # +1: the defenders are right of the wall, -1: left
var gate_y: float = 0.0
var gate_open := false
var section_ys := PackedFloat32Array()   # wall sections' centres (BattleSim.add_walls)
var props_version := 0                    # bumped when a prop changes (a breach): the view refreshes them
## Decorations: position (ground point) and PROP_* kind.
var prop_x := PackedFloat32Array()
var prop_y := PackedFloat32Array()
var prop_kind := PackedByteArray()
const WET_CELLS := 3                     # "by the water": this many grid cells (16 px) from it
var _wet := PackedByteArray()


func _init(field_w: float = 2400.0, field_h: float = 1300.0) -> void:
	width = field_w
	height = field_h
	gw = int(ceil(width / CELL))
	gh = int(ceil(height / CELL))
	cells.resize(gw * gh)


# ------------------------------------------------------------------ queries (hot: called per unit per tick)

func at(x: float, y: float) -> int:
	return cells[clampi(int(y / CELL), 0, gh - 1) * gw + clampi(int(x / CELL), 0, gw - 1)]


func passable(x: float, y: float) -> bool:
	return BLOCKS[at(x, y)] == 0


## In or next to water (a river, a ford, a pond): within WET_CELLS grid cells of it. Built on first use.
func wet_at(x: float, y: float) -> bool:
	if _wet.is_empty():
		_build_wet()
	return _wet[clampi(int(y / CELL), 0, gh - 1) * gw + clampi(int(x / CELL), 0, gw - 1)] == 1


func _build_wet() -> void:
	_wet.resize(gw * gh)
	for cy in gh:
		for cx in gw:
			var t := cells[cy * gw + cx]
			if t != WATER and t != FORD:
				continue
			for yy in range(maxi(cy - WET_CELLS, 0), mini(cy + WET_CELLS, gh - 1) + 1):
				for xx in range(maxi(cx - WET_CELLS, 0), mini(cx + WET_CELLS, gw - 1) + 1):
					_wet[yy * gw + xx] = 1


func has_river() -> bool:
	return not river_x.is_empty()


func river_at(y: float) -> float:
	return river_x[clampi(int(y / CELL), 0, gh - 1)]


## Where a ground unit at `from` should head to reach `goal`: the goal itself, or — when the river is
## between them — the near bank of the best ford, then straight across it.
func route(from: Vector2, goal: Vector2) -> Vector2:
	if river_x.is_empty() or fords.is_empty():
		return goal
	var rf := river_at(from.y)
	var rg := river_at(goal.y)
	var side_from := signf(from.x - rf)
	var side_goal := signf(goal.x - rg)
	var in_river := absf(from.x - rf) <= river_half + 6.0
	if side_from == side_goal and not in_river:
		return goal
	if wall and absf(goal.x - rg) <= river_half + 2.0 and not _in_ford(goal.y):
		return goal   # a wall section itself: walk straight up to it
	var best := fords[0]
	var best_cost := INF
	for fi in fords.size():
		if wall and fi == 0 and not gate_open and fords.size() > 1:
			continue   # the gate still stands: through a breach
		var f := fords[fi]
		var fy := (f.x + f.y) * 0.5
		var fx := river_at(fy)
		var cost := from.distance_to(Vector2(fx, fy)) + goal.distance_to(Vector2(fx, fy))
		if cost < best_cost:
			best_cost = cost
			best = f
	var margin := 10.0
	var fy := clampf(from.y, best.x + margin, best.y - margin)
	if in_river:
		# in the water or on the ford: across to the goal's bank, staying within the ford
		var fx := river_at(fy)
		var out_side := side_goal if side_goal != 0.0 else 1.0
		if absf(from.y - fy) < 4.0 or at(from.x, from.y) == FORD or BLOCKS[at(from.x, from.y)] == 0:
			return Vector2(fx + out_side * (river_half + 30.0), fy)
		return Vector2(from.x, fy)
	var ey := clampf(from.y, best.x + margin, best.y - margin)
	var entry := Vector2(river_at(ey) + side_from * (river_half + 24.0), ey)
	if from.distance_to(entry) > 26.0:
		return entry
	return Vector2(river_at(entry.y) - side_from * (river_half + 30.0), entry.y)


## The point of type `kind` (HILL, FOREST) nearest to `p` within `radius`, or Vector2.INF.
func nearest_of(p: Vector2, kind: int, radius: float) -> Vector2:
	var r := int(ceil(radius / CELL))
	var cx := int(p.x / CELL)
	var cy := int(p.y / CELL)
	var best := Vector2.INF
	var best_d := radius * radius
	for gy in range(maxi(cy - r, 0), mini(cy + r, gh - 1) + 1, 2):
		for gx in range(maxi(cx - r, 0), mini(cx + r, gw - 1) + 1, 2):
			if cells[gy * gw + gx] == kind:
				var q := Vector2((gx + 0.5) * CELL, (gy + 0.5) * CELL)
				var d := q.distance_squared_to(p)
				if d < best_d:
					best_d = d
					best = q
	return best


# ------------------------------------------------------------------ generation

## `cfg` = the "battle" block of a terrain type: forest (share of the field), groves (count), hills (count),
## rocks (count), river (chance), ponds (count of shallow, slow pools), trees ("oak", "pine" or "mixed"),
## bushes (count). `zones` = deployment rects: no rocks or water there.
## `wall_x` >= 0: a siege — a castle wall along x = wall_x with a gate in the middle; `wall_side` = +1 when
## the defenders stand right of it. No river then.
static func generate(seed_value: int, field_w: float, field_h: float, cfg: Dictionary, zones: Array[Rect2],
		wall_x: float = -1.0, side: float = 1.0) -> BattleTerrain:
	var t := BattleTerrain.new(field_w, field_h)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	t._forests(rng, float(cfg.get("forest", 0.0)), int(cfg.get("groves", 0)))
	t._hills(rng, int(cfg.get("hills", 0)))
	if wall_x >= 0.0:
		t._wall(wall_x, side)
	elif rng.randf() < float(cfg.get("river", 0.0)):
		t._river(rng, zones)
	t._ponds(rng, int(cfg.get("ponds", 0)), zones)
	t._rocks(rng, int(cfg.get("rocks", 0)), zones)
	t._trees(rng, String(cfg.get("trees", "oak")))
	t._bushes(rng, int(cfg.get("bushes", 0)))
	return t


## Forest: noise patches covering about `share` of the field, plus `groves` small round woods.
func _forests(rng: RandomNumberGenerator, share: float, groves: int) -> void:
	if share > 0.0:
		var noise := FastNoiseLite.new()
		noise.seed = rng.randi()
		noise.frequency = 0.035
		var values := PackedFloat32Array()
		values.resize(gw * gh)
		for i in gw * gh:
			values[i] = noise.get_noise_2d(i % gw, i / gw)
		var sorted := values.duplicate()
		sorted.sort()
		var cut := sorted[clampi(int((1.0 - share) * sorted.size()), 0, sorted.size() - 1)]
		for i in gw * gh:
			if values[i] >= cut:
				cells[i] = FOREST
	for g in groves:
		_blob(Vector2(rng.randf_range(0.1, 0.9) * width, rng.randf_range(0.1, 0.9) * height),
				rng.randf_range(60.0, 130.0), FOREST, rng)


func _hills(rng: RandomNumberGenerator, count: int) -> void:
	for h in count:
		_blob(Vector2(rng.randf_range(0.12, 0.88) * width, rng.randf_range(0.12, 0.88) * height),
				rng.randf_range(110.0, 220.0), HILL, rng)


## A noisy round patch of `kind` (rounder edges for hills, ragged for woods).
func _blob(c: Vector2, r: float, kind: int, rng: RandomNumberGenerator) -> void:
	var phase := rng.randf() * TAU
	var stretch := rng.randf_range(0.7, 1.4)
	var gr := int(ceil(r * 1.5 / CELL))
	var cx := int(c.x / CELL)
	var cy := int(c.y / CELL)
	for gy in range(maxi(cy - gr, 0), mini(cy + gr, gh - 1) + 1):
		for gx in range(maxi(cx - gr, 0), mini(cx + gr, gw - 1) + 1):
			var d := Vector2((gx + 0.5) * CELL - c.x, ((gy + 0.5) * CELL - c.y) * stretch)
			var wobble := 1.0 + 0.18 * sin(d.angle() * 3.0 + phase) + 0.08 * sin(d.angle() * 7.0 + phase * 2.0)
			if d.length() <= r * wobble and cells[gy * gw + gx] != WATER:
				cells[gy * gw + gx] = kind


## A river from top to bottom through the middle third, meandering, with 2–3 fords.
func _river(rng: RandomNumberGenerator, zones: Array[Rect2]) -> void:
	river_half = rng.randf_range(32.0, 46.0)
	var lo := 0.42 * width
	var hi := 0.58 * width
	if zones.size() == 2:
		lo = zones[0].end.x + river_half + 60.0
		hi = zones[1].position.x - river_half - 60.0
	var base := rng.randf_range(lo, hi) if hi > lo else width * 0.5
	var amp := minf(rng.randf_range(60.0, 140.0), maxf((hi - lo) * 0.5, 0.0))
	var freq := rng.randf_range(1.2, 2.4) * TAU / height
	var phase := rng.randf() * TAU
	river_x.resize(gh)
	for gy in gh:
		var y := (gy + 0.5) * CELL
		river_x[gy] = clampf(base + amp * sin(y * freq + phase) + 25.0 * sin(y * freq * 2.7 + phase * 1.7), lo, hi)
	var n := 2 if height < 1600.0 else 3
	fords.clear()
	for f in n:
		var cy := height * (f + 0.5) / n + rng.randf_range(-0.08, 0.08) * height
		var half := rng.randf_range(55.0, 85.0)
		fords.append(Vector2(clampf(cy - half, 30.0, height - 30.0), clampf(cy + half, 30.0, height - 30.0)))
	for gy in gh:
		var y := (gy + 0.5) * CELL
		var ford := false
		for f in fords:
			if y >= f.x and y <= f.y:
				ford = true
		for gx in gw:
			if absf((gx + 0.5) * CELL - river_x[gy]) <= river_half:
				cells[gy * gw + gx] = FORD if ford else WATER


## The castle wall: a band of WALL from top to bottom, the gate (WALL until it falls) in the middle,
## ramparts behind it, the ground in front cleared; segments and towers as decorations.
func _wall(x0: float, side: float) -> void:
	wall = true
	wall_side = side
	river_half = WALL_HALF
	river_x.resize(gh)
	river_x.fill(x0)
	gate_y = height * 0.5
	fords = [Vector2(gate_y - GATE_HALF, gate_y + GATE_HALF)]
	for gy in gh:
		for gx in gw:
			var dx := ((gx + 0.5) * CELL - x0) * side   # > 0: inside (the defenders' side)
			var i := gy * gw + gx
			if absf(dx) <= WALL_HALF:
				cells[i] = WALL
			elif dx > 0.0 and dx <= WALL_HALF + RAMPART_DEPTH:
				cells[i] = RAMPART
			elif dx < 0.0 and dx > -90.0 and cells[i] == FOREST:
				cells[i] = OPEN   # a cleared field in front of the wall
	# segments every WALL_SEG_STEP from the gate outwards (the gate sprite spans ±28 px, a tower drum ±12 px)
	var top := 30.0
	var bottom := height - 20.0
	for dir: float in [-1.0, 1.0]:
		var y := gate_y + dir * 44.0
		var end := top + 26.0 if dir < 0.0 else bottom - 26.0
		while (y - end) * dir <= WALL_SEG_STEP * 0.5:
			_add_prop(x0, y, PROP_WALL)
			y += dir * WALL_SEG_STEP
		if (y - dir * WALL_SEG_STEP - end) * dir < -4.0:
			_add_prop(x0, end, PROP_WALL)   # close the last gap at the tower
	_add_prop(x0, top, PROP_TOWER)
	_add_prop(x0, bottom, PROP_TOWER)
	_pick_sections()


func _in_ford(y: float) -> bool:
	for f in fords:
		if y >= f.x and y <= f.y:
			return true
	return false


## Wall sections: SECTIONS_PER_SIDE segments on each side of the gate, evenly between the gate and the towers.
func _pick_sections() -> void:
	section_ys.clear()
	var segs: Array[float] = []
	for p in prop_x.size():
		if prop_kind[p] == PROP_WALL:
			segs.append(prop_y[p])
	for dir: float in [-1.0, 1.0]:
		var side: Array[float] = []
		for y in segs:
			if (y - gate_y) * dir > GATE_HALF + 40.0:
				side.append(y)
		side.sort_custom(func(a: float, b: float) -> bool: return absf(a - gate_y) < absf(b - gate_y))
		for n in SECTIONS_PER_SIDE:
			if side.size() >= 2:
				section_ys.append(side[int(float(side.size()) * (n + 0.5) / (SECTIONS_PER_SIDE + 0.5))])


## A wall section at y has fallen: a breach as wide as the gate, rubble instead of its segments.
func open_breach(y: float) -> void:
	fords.append(Vector2(y - GATE_HALF, y + GATE_HALF))
	for gy in gh:
		var cy := (gy + 0.5) * CELL
		if cy < y - GATE_HALF or cy > y + GATE_HALF:
			continue
		for gx in gw:
			if absf((gx + 0.5) * CELL - river_x[gy]) <= WALL_HALF:
				cells[gy * gw + gx] = OPEN
	for p in prop_x.size():
		if prop_kind[p] == PROP_WALL and absf(prop_y[p] - y) <= GATE_HALF:
			prop_kind[p] = PROP_BREACH
	props_version += 1


## The gate has fallen: its opening can be walked through.
func open_gate() -> void:
	gate_open = true
	for gy in gh:
		var y := (gy + 0.5) * CELL
		if y < gate_y - GATE_HALF or y > gate_y + GATE_HALF:
			continue
		for gx in gw:
			if absf((gx + 0.5) * CELL - river_x[gy]) <= WALL_HALF:
				cells[gy * gw + gx] = OPEN


## Shallow pools (swamps): slow but passable, kept out of the deployment zones.
func _ponds(rng: RandomNumberGenerator, count: int, zones: Array[Rect2]) -> void:
	for p in count:
		var c := Vector2(rng.randf_range(0.1, 0.9) * width, rng.randf_range(0.1, 0.9) * height)
		if _in_zones(c, zones, 80.0) or (has_river() and absf(c.x - river_at(c.y)) < river_half + 160.0):
			continue
		_blob(c, rng.randf_range(50.0, 100.0), FORD, rng)


## Rock clusters (impassable), outside the deployment zones and away from the river.
func _rocks(rng: RandomNumberGenerator, count: int, zones: Array[Rect2]) -> void:
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 20:
		tries += 1
		var c := Vector2(rng.randf_range(0.06, 0.94) * width, rng.randf_range(0.06, 0.94) * height)
		if _in_zones(c, zones, 40.0) or (has_river() and absf(c.x - river_at(c.y)) < river_half + 90.0):
			continue
		var r := rng.randf_range(20.0, 28.0)
		var gr := int(ceil(r / CELL))
		for gy in range(maxi(int(c.y / CELL) - gr, 0), mini(int(c.y / CELL) + gr, gh - 1) + 1):
			for gx in range(maxi(int(c.x / CELL) - gr, 0), mini(int(c.x / CELL) + gr, gw - 1) + 1):
				var d := Vector2((gx + 0.5) * CELL - c.x, ((gy + 0.5) * CELL - c.y) * 1.6)
				if d.length() <= r:
					cells[gy * gw + gx] = ROCK
		_add_prop(c.x, c.y + r * 0.45, PROP_ROCK)
		placed += 1


## Trees on forest cells, spaced so that units stay visible between them.
func _trees(rng: RandomNumberGenerator, kind: String) -> void:
	var step := 3   # cells between candidate trees (48 px)
	for gy in range(0, gh, step):
		for gx in range(0, gw, step):
			var x := (gx + rng.randf_range(0.0, step)) * CELL
			var y := (gy + rng.randf_range(0.0, step)) * CELL
			if at(x, y) != FOREST or rng.randf() < 0.3 or (wall and absf(x - river_at(y)) < 110.0):
				continue
			var pine := kind == "pine" or (kind == "mixed" and rng.randf() < 0.45)
			_add_prop(x, y, PROP_PINE if pine else PROP_OAK)


func _bushes(rng: RandomNumberGenerator, count: int) -> void:
	for b in count:
		var x := rng.randf_range(0.03, 0.97) * width
		var y := rng.randf_range(0.03, 0.97) * height
		if (at(x, y) == OPEN or at(x, y) == HILL) and not (wall and absf(x - river_at(y)) < 110.0):
			_add_prop(x, y, PROP_BUSH)


func _add_prop(x: float, y: float, kind: int) -> void:
	prop_x.append(x)
	prop_y.append(y)
	prop_kind.append(kind)


static func _in_zones(p: Vector2, zones: Array[Rect2], margin: float) -> bool:
	for z in zones:
		if z.grow(margin).has_point(p):
			return true
	return false


## The grid as masks for the ground shader (one pixel per cell, sampled smoothly):
## R = forest, G = hill, B = water, A = ford.
func to_mask_image() -> Image:
	var bytes := PackedByteArray()
	bytes.resize(gw * gh * 4)
	for i in gw * gh:
		var t := cells[i]
		bytes[i * 4] = 255 if t == FOREST else 0
		bytes[i * 4 + 1] = 255 if t == HILL else 0
		bytes[i * 4 + 2] = 255 if t == WATER else 0
		bytes[i * 4 + 3] = 255 if t == FORD else 0
	return Image.create_from_data(gw, gh, false, Image.FORMAT_RGBA8, bytes)


## Second mask set: R = stone under the wall and the gate, G = ramparts.
func to_mask2_image() -> Image:
	var bytes := PackedByteArray()
	bytes.resize(gw * gh * 4)
	for i in gw * gh:
		var t := cells[i]
		bytes[i * 4] = 255 if t == WALL else 0
		bytes[i * 4 + 1] = 255 if t == RAMPART else 0
	return Image.create_from_data(gw, gh, false, Image.FORMAT_RGBA8, bytes)
