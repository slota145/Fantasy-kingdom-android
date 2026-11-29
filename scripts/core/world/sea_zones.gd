class_name SeaZones
extends RefCounted
## Splits all water of a map into sea zones (akweny) of about TARGET_CELLS cells: seeds spread over each body of
## water, zones grown from them along noisy shortest paths (so every zone is one connected piece), tiny zones
## merged into a neighbour. Lakes get their own zone(s). Uses its own rng (from the map seed), never the map's,
## so maps of old saves stay the same and get sea zones too.

const TARGET_CELLS := 2 * MapGenerator.CELLS_PER_PROVINCE
const MIN_CELLS := TARGET_CELLS / 4   # smaller zones join a neighbour (a whole small lake may stay smaller)
const SEED_SALT := 0x5EA20E5
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func build(m: WorldMap, map_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed ^ SEED_SALT
	var w := m.width
	var h := m.height
	var n := w * h
	var water := PackedByteArray()
	water.resize(n)
	for i in n:
		water[i] = 1 if m.cell[i] == WorldMap.WATER else 0
	var bodies := MapGenerator._label(m, water, 1)
	var cells_of := {}   # body -> PackedInt32Array
	for i in n:
		if bodies[i] >= 0:
			if not cells_of.has(bodies[i]):
				cells_of[bodies[i]] = PackedInt32Array()
			var arr: PackedInt32Array = cells_of[bodies[i]]
			arr.append(i)
			cells_of[bodies[i]] = arr
	# seeds: spread over each body, as many as its size asks for
	var seeds: PackedInt32Array = []
	var keys: Array = cells_of.keys()
	keys.sort()
	for k: int in keys:
		var cells: PackedInt32Array = cells_of[k]
		var want := maxi(1, int(round(float(cells.size()) / TARGET_CELLS)))
		var r := sqrt(float(cells.size()) / want) * 0.85
		var mine: Array[Vector2] = []
		var attempts := 0
		while mine.size() < want:
			attempts += 1
			if attempts % (want * 40) == 0:
				r *= 0.8
			var c := cells[rng.randi() % cells.size()]
			var p := Vector2(c % w, c / w)
			var ok := true
			for o in mine:
				if o.distance_squared_to(p) < r * r:
					ok = false
					break
			if ok:
				mine.append(p)
				seeds.append(c)
	# grow: Dial's algorithm with noisy costs 1..4 (organic borders); a shortest-path forest keeps zones connected
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 9.0 / w
	var step := PackedInt32Array()   # cost of entering each water cell
	step.resize(n)
	for i in n:
		if water[i] == 1:
			step[i] = 1 + int((noise.get_noise_2d(i % w, i / w) * 0.5 + 0.5) * 3.99)
	var zone := PackedInt32Array()
	zone.resize(n)
	zone.fill(-1)
	var dist := PackedInt32Array()
	dist.resize(n)
	dist.fill(1 << 30)
	var buckets: Array[Array] = [[], [], [], [], []]
	var pending := 0
	for i in seeds.size():
		dist[seeds[i]] = 0
		zone[seeds[i]] = i
		buckets[0].append(seeds[i])
		pending += 1
	var d := 0
	while pending > 0:
		var bucket: Array = buckets[d % 5]
		if bucket.is_empty():
			d += 1
			continue
		buckets[d % 5] = []
		for c: int in bucket:
			pending -= 1
			if dist[c] != d:
				continue
			var x := c % w
			var y := c / w
			for dir in DIRS:
				var nx := x + dir.x
				var ny := y + dir.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var nb := ny * w + nx
				if water[nb] == 0:
					continue
				var nd := d + step[nb]
				if nd < dist[nb]:
					dist[nb] = nd
					zone[nb] = zone[c]
					buckets[nd % 5].append(nb)
					pending += 1
		d += 1
	_merge_small(m, zone, seeds.size())
	_store(m, zone)


## Zones under MIN_CELLS join the neighbouring zone they share the longest border with (smallest first).
static func _merge_small(m: WorldMap, zone: PackedInt32Array, count: int) -> void:
	var w := m.width
	var h := m.height
	var keep := {}   # small zones with no water neighbour (small lakes): they stay as they are
	while true:
		var size := PackedInt32Array()
		size.resize(count)
		for z in zone:
			if z >= 0:
				size[z] += 1
		var small := -1
		for z in count:
			if size[z] > 0 and size[z] < MIN_CELLS and not keep.has(z) and (small < 0 or size[z] < size[small]):
				small = z
		if small < 0:
			return
		var border := {}
		for i in zone.size():
			if zone[i] != small:
				continue
			var x := i % w
			var y := i / w
			for dir in DIRS:
				var nx := x + dir.x
				var ny := y + dir.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var o := zone[ny * w + nx]
				if o >= 0 and o != small:
					border[o] = int(border.get(o, 0)) + 1
		var best := -1
		for o: int in border:
			if best < 0 or border[o] > border[best] or (border[o] == border[best] and o < best):
				best = o
		if best < 0:
			keep[small] = true
			continue
		for i in zone.size():
			if zone[i] == small:
				zone[i] = best


## Renumbers zones 0..k-1 (in order of first cell) and fills the WorldMap fields.
static func _store(m: WorldMap, zone: PackedInt32Array) -> void:
	var w := m.width
	var h := m.height
	var remap := {}
	for i in zone.size():
		if zone[i] >= 0:
			if not remap.has(zone[i]):
				remap[zone[i]] = remap.size()
			zone[i] = remap[zone[i]]
	var k := remap.size()
	m.sea_zone = zone
	m.sea_count = k
	m.sea_area = PackedInt32Array()
	m.sea_area.resize(k)
	var sx := PackedFloat32Array()
	var sy := PackedFloat32Array()
	sx.resize(k)
	sy.resize(k)
	var adj: Array[Dictionary] = []
	var coast: Array[Dictionary] = []
	for z in k:
		adj.append({})
		coast.append({})
	for y in h:
		for x in w:
			var z := zone[y * w + x]
			if z < 0:
				continue
			m.sea_area[z] += 1
			sx[z] += x
			sy[z] += y
			for dir in DIRS:
				var nx := x + dir.x
				var ny := y + dir.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var o := zone[ny * w + nx]
				if o >= 0:
					if o != z:
						adj[z][o] = true
				else:
					coast[z][m.cell[ny * w + nx]] = true
	m.sea_neighbors.clear()
	m.sea_coasts.clear()
	var seas: Array[Dictionary] = []
	for p in m.province_count:
		seas.append({})
	for z in k:
		var nb: PackedInt32Array = []
		for o: int in adj[z]:
			nb.append(o)
		nb.sort()
		m.sea_neighbors.append(nb)
		var cs: PackedInt32Array = []
		for p: int in coast[z]:
			cs.append(p)
			seas[p][z] = true
		cs.sort()
		m.sea_coasts.append(cs)
	m.province_seas.clear()
	for p in m.province_count:
		var list: PackedInt32Array = []
		for z: int in seas[p]:
			list.append(z)
		list.sort()
		m.province_seas.append(list)
	# marker: the zone cell closest to its centroid
	var best_d := PackedFloat32Array()
	best_d.resize(k)
	best_d.fill(INF)
	m.sea_center = PackedVector2Array()
	m.sea_center.resize(k)
	for y in h:
		for x in w:
			var z := zone[y * w + x]
			if z < 0:
				continue
			var c := Vector2(sx[z] / m.sea_area[z], sy[z] / m.sea_area[z])
			var dd := c.distance_squared_to(Vector2(x, y))
			if dd < best_d[z]:
				best_d[z] = dd
				m.sea_center[z] = Vector2(x, y)
