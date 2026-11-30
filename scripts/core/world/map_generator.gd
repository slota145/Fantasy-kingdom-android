class_name MapGenerator
extends RefCounted
## Procedural province map: noise + continent blobs → land/sea at an exact land share, small islands and
## lakes cleaned up, provinces grown from seeds (Dial's shortest paths with noisy costs, so borders are
## organic), terrain from elevation / latitude / moisture, and sea routes linking every landmass.
## Deterministic: the same config (incl. "seed") always gives the same map.

const CELLS_PER_PROVINCE := 300
## Generator version stored in a new game's config. Saves made before a version keep their old maps:
## 1 = round continents; 2 = continents of several blobs (peninsulas), ragged coasts with bays;
## 3 = long arms and capes along random walks, offshore islets, twice-warped coasts (fjords, inlets);
## 4 = sea routes (armies crossing without ships) only over short straits; elsewhere fleets carry armies.
const VERSION := 4
const MAX_STRAIT := 5     # v4: water cells between two landmasses a sea route may cross
const LAND_FRACTION := {"continents": 0.42, "pangaea": 0.4, "islands": 0.3}
const MIN_ISLAND := 90    # cells; smaller islands sink
const MIN_LAKE := 60      # cells; smaller lakes are filled
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func default_config() -> Dictionary:
	return {"seed": 1, "provinces": 60, "map_type": "continents", "continents": 3}


static func generate(config: Dictionary) -> WorldMap:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(config.get("seed", 1))
	var map_type: String = config.get("map_type", "continents")
	var n_prov: int = maxi(int(config.get("provinces", 60)), 4)
	var land_frac: float = LAND_FRACTION.get(map_type, 0.42)
	var m := WorldMap.new()
	var dims := dimensions(n_prov, map_type)
	m.width = dims.x
	m.height = dims.y
	var gap := PackedFloat32Array()   # how close each cell is to the border between two continents
	var e := _elevation(m, rng, config, map_type, gap)
	var land := _land_mask(e, land_frac)
	if map_type != "pangaea":
		land = _cut_straits(land, gap)
	land = _cleanup(m, land)
	_store_elevation(m, e, land)
	var masses := _label(m, land, 1)
	_grow_provinces(m, rng, land, masses, n_prov)
	_province_stats(m)
	_sea_routes(m, int(config.get("gen", 1)))
	_terrain(m, rng)
	m.names = ProvinceNames.generate(rng, m.province_count)
	Rivers.generate(m)   # uses no rng: adding rivers kept older maps the same
	SeaZones.build(m, int(config.get("seed", 1)))   # own rng: old maps stay the same
	return m


## Map size in cells (16:9) for a province count and map type: less land share = more sea = a bigger map.
static func dimensions(n_prov: int, map_type: String) -> Vector2i:
	var total := float(n_prov * CELLS_PER_PROVINCE) / float(LAND_FRACTION.get(map_type, 0.42))
	var h := int(sqrt(total * 9.0 / 16.0))
	return Vector2i(int(h * 16.0 / 9.0), h)


# ------------------------------------------------------------------ land and sea

## `gap` (out; packed arrays are shared by reference): best − second-best continent blob value per cell.
static func _elevation(m: WorldMap, rng: RandomNumberGenerator, config: Dictionary, map_type: String,
		gap: PackedFloat32Array) -> PackedFloat32Array:
	var w := m.width
	var h := m.height
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 4.0 / w
	noise.fractal_octaves = 5
	var warp := FastNoiseLite.new()   # bends the continent blobs: organic coasts and curved straits
	warp.seed = rng.randi()
	warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	warp.frequency = 2.2 / w
	warp.fractal_octaves = 3
	var k := 1
	var radius := 0.0
	match map_type:
		"pangaea":
			k = 1
			radius = sqrt(w * h * (0.42 if int(config.get("gen", 1)) >= 3 else 0.75) / PI)
		"islands":
			k = maxi(6, int(config.get("provinces", 60)) / 6)
			radius = sqrt(w * h * 0.35 / k / PI)
		_:
			k = clampi(int(config.get("continents", 3)), 2, 6)
			radius = sqrt(w * h * 0.5 / k / PI)
	var centers: Array[Vector2] = []
	var min_sep := radius * (2.0 if map_type == "islands" else 1.8)
	var noise_amp := 0.3 if map_type == "islands" else 0.45
	var tries := 0
	while centers.size() < k and tries < 2000:
		tries += 1
		var spread := 0.36 if map_type == "islands" else 0.28   # keep land off the map edges
		var c := Vector2(rng.randf_range(0.5 - spread, 0.5 + spread) * w, rng.randf_range(0.5 - spread, 0.5 + spread) * h)
		if map_type == "pangaea":
			c = Vector2(w * 0.5, h * 0.5) + Vector2(rng.randf_range(-0.05, 0.05) * w, rng.randf_range(-0.05, 0.05) * h)
		var ok := true
		for o in centers:
			if o.distance_to(c) < min_sep * (1.0 - tries / 2500.0):
				ok = false
				break
		if ok:
			centers.append(c)
	var radii: PackedFloat32Array = []
	for c in centers:
		radii.append(radius * rng.randf_range(0.8, 1.2))
	var gen := int(config.get("gen", 1))
	# v2: every landmass is its core blob plus a few smaller ones around it (peninsulas, lobes)
	var blob_pos: Array[Vector2] = []
	var blob_r: PackedFloat32Array = []
	var blob_of: PackedInt32Array = []
	for i in centers.size():
		blob_pos.append(centers[i])
		blob_r.append(radii[i])
		blob_of.append(i)
		if gen >= 3:
			blob_r[blob_r.size() - 1] *= 0.8   # a smaller core: the arms shape the landmass
			# arms: chains of shrinking blobs walking out from the core in a bending direction
			var arms := rng.randi_range(1, 2) if map_type == "islands" else rng.randi_range(2, 4)
			for a in arms:
				var ang := rng.randf() * TAU
				var at := centers[i]
				var r := radii[i] * rng.randf_range(0.42, 0.55)
				for step in rng.randi_range(3, 6):
					ang += rng.randf_range(-0.7, 0.7)
					at += Vector2(cos(ang), sin(ang)) * r * 1.05
					r *= rng.randf_range(0.72, 0.9)
					blob_pos.append(at)
					blob_r.append(r)
					blob_of.append(i)
			# islets off the coast
			for j in (rng.randi_range(0, 1) if map_type == "islands" else rng.randi_range(1, 3)):
				var ang2 := rng.randf() * TAU
				blob_pos.append(centers[i] + Vector2(cos(ang2), sin(ang2)) * radii[i] * rng.randf_range(1.25, 1.6))
				blob_r.append(radii[i] * rng.randf_range(0.16, 0.26))
				blob_of.append(i)
		elif gen >= 2:
			var extra := rng.randi_range(1, 2) if map_type == "islands" else rng.randi_range(2, 4)
			for j in extra:
				var ang := rng.randf() * TAU
				blob_pos.append(centers[i] + Vector2(cos(ang), sin(ang)) * radii[i] * rng.randf_range(0.55, 0.95))
				blob_r.append(radii[i] * rng.randf_range(0.3, 0.55))
				blob_of.append(i)
	var detail := FastNoiseLite.new()   # v2: small bays and capes along the coasts
	detail.seed = rng.randi() if gen >= 2 else 0
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	detail.frequency = 11.0 / w
	detail.fractal_octaves = 3
	var mass := PackedFloat32Array()
	mass.resize(centers.size())
	var e := PackedFloat32Array()
	e.resize(w * h)
	var g := PackedFloat32Array()
	g.resize(w * h)
	var edge := minf(w, h) * 0.16
	var warp_amp := (0.19 if int(config.get("gen", 1)) >= 2 else 0.14) * minf(w, h)
	for y in h:
		for x in w:
			var best := -10.0
			var second := -10.0
			var wp := Vector2(x + warp.get_noise_2d(x, y) * warp_amp, y + warp.get_noise_2d(x + 1000.0, y) * warp_amp)
			if gen >= 3:   # warp the warp: coasts fold into inlets and fjord-like bays
				wp += Vector2(detail.get_noise_2d(wp.x * 0.5 + 77.0, wp.y * 0.5), detail.get_noise_2d(wp.x * 0.5, wp.y * 0.5 + 191.0)) * warp_amp * 0.45
			mass.fill(-10.0)
			for j in blob_pos.size():   # a landmass = the best of its blobs
				mass[blob_of[j]] = maxf(mass[blob_of[j]], 1.0 - wp.distance_to(blob_pos[j]) / blob_r[j])
			for i in centers.size():
				var b := mass[i]
				if b > best:
					second = best
					best = b
				elif b > second:
					second = b
			g[y * w + x] = best - second + noise.get_noise_2d(x * 2.5 + 500.0, y * 2.5) * 0.08   # wavy straits
			var v := best + noise.get_noise_2d(x, y) * noise_amp
			if gen >= 2:
				v += detail.get_noise_2d(x, y) * (0.3 if gen >= 3 else 0.22)
			var d_edge := float(mini(mini(x, w - 1 - x), mini(y, h - 1 - y)))
			if d_edge < edge:
				v -= (1.0 - d_edge / edge) * 1.2
			e[y * w + x] = v
	gap.append_array(g)
	return e


## Water where two continents meet (their blobs are nearly equal), so continents stay apart.
static func _cut_straits(land: PackedByteArray, gap: PackedFloat32Array) -> PackedByteArray:
	for i in land.size():
		if land[i] == 1 and gap[i] < 0.07:
			land[i] = 0
	return land


static func _land_mask(e: PackedFloat32Array, land_frac: float) -> PackedByteArray:
	var sorted := e.duplicate()
	sorted.sort()
	var threshold := sorted[clampi(int(sorted.size() * (1.0 - land_frac)), 0, sorted.size() - 1)]
	var land := PackedByteArray()
	land.resize(e.size())
	for i in e.size():
		land[i] = 1 if e[i] > threshold else 0
	return land


## Sinks islands under MIN_ISLAND cells and fills lakes under MIN_LAKE cells (edits `land` in place —
## packed arrays are shared by reference — and returns it).
static func _cleanup(m: WorldMap, land: PackedByteArray) -> PackedByteArray:
	for pass_value in [1, 0]:
		var labels := _label(m, land, pass_value)
		var sizes := {}
		for i in labels.size():
			if labels[i] >= 0:
				sizes[labels[i]] = sizes.get(labels[i], 0) + 1
		var limit := MIN_ISLAND if pass_value == 1 else MIN_LAKE
		for i in labels.size():
			if labels[i] >= 0 and sizes[labels[i]] < limit:
				land[i] = 1 - pass_value
	return land


## Connected components (4-neighbourhood) of cells where land == value; -1 elsewhere.
static func _label(m: WorldMap, land: PackedByteArray, value: int) -> PackedInt32Array:
	var w := m.width
	var h := m.height
	var labels := PackedInt32Array()
	labels.resize(w * h)
	labels.fill(-1)
	var next_label := 0
	var stack := PackedInt32Array()
	for start in w * h:
		if land[start] != value or labels[start] != -1:
			continue
		labels[start] = next_label
		stack.append(start)
		while not stack.is_empty():
			var c := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			var x := c % w
			var y := c / w
			for d in DIRS:
				var nx := x + d.x
				var ny := y + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var n := ny * w + nx
				if land[n] == value and labels[n] == -1:
					labels[n] = next_label
					stack.append(n)
		next_label += 1
	return labels


## Elevation 0..1 on land, -1..0 under the sea (for map shading).
static func _store_elevation(m: WorldMap, e: PackedFloat32Array, land: PackedByteArray) -> void:
	var lo := INF
	var hi := -INF
	var sea_level := INF
	for i in e.size():
		lo = minf(lo, e[i])
		hi = maxf(hi, e[i])
		if land[i] == 1:
			sea_level = minf(sea_level, e[i])
	m.elevation.resize(e.size())
	for i in e.size():
		if land[i] == 1:
			m.elevation[i] = clampf((e[i] - sea_level) / maxf(hi - sea_level, 0.001), 0.0, 1.0)
		else:
			m.elevation[i] = -clampf((sea_level - e[i]) / maxf(sea_level - lo, 0.001), 0.0, 1.0)


# ------------------------------------------------------------------ provinces

static func _grow_provinces(m: WorldMap, rng: RandomNumberGenerator, land: PackedByteArray,
		masses: PackedInt32Array, n_prov: int) -> void:
	var w := m.width
	var cells_of := {}   # landmass -> PackedInt32Array of its cells
	for i in masses.size():
		if masses[i] >= 0:
			if not cells_of.has(masses[i]):
				cells_of[masses[i]] = PackedInt32Array()
			var arr: PackedInt32Array = cells_of[masses[i]]
			arr.append(i)
			cells_of[masses[i]] = arr
	var total_land := 0
	for k: int in cells_of:
		total_land += (cells_of[k] as PackedInt32Array).size()
	# seeds per landmass, proportional to area, at least one each
	var quota := {}
	var sum := 0
	var largest := -1
	for k: int in cells_of:
		var a := (cells_of[k] as PackedInt32Array).size()
		quota[k] = maxi(1, int(round(float(n_prov) * a / total_land)))
		sum += quota[k]
		if largest < 0 or a > (cells_of[largest] as PackedInt32Array).size():
			largest = k
	quota[largest] = maxi(1, quota[largest] + n_prov - sum)

	var seeds: PackedInt32Array = []
	var seed_mass: PackedInt32Array = []
	for k: int in cells_of:
		var cells: PackedInt32Array = cells_of[k]
		var want: int = quota[k]
		var r := sqrt(float(cells.size()) / want) * 0.8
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
				seed_mass.append(k)

	# Dial's algorithm (edge costs 1..4 from noise): every land cell joins the closest seed
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 12.0 / w
	m.province_count = seeds.size()
	m.cell.resize(w * m.height)
	m.cell.fill(WorldMap.WATER)
	var dist := PackedInt32Array()
	dist.resize(w * m.height)
	dist.fill(1 << 30)
	var buckets: Array[Array] = [[], [], [], [], []]
	var pending := 0
	for i in seeds.size():
		dist[seeds[i]] = 0
		m.cell[seeds[i]] = i
		buckets[0].append(seeds[i])
		pending += 1
	var cell := m.cell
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
				if nx < 0 or ny < 0 or nx >= w or ny >= m.height:
					continue
				var n := ny * w + nx
				if land[n] == 0:
					continue
				var nd := d + 1 + int((noise.get_noise_2d(nx, ny) * 0.5 + 0.5) * 3.99)
				if nd < dist[n]:
					dist[n] = nd
					cell[n] = cell[c]
					buckets[nd % 5].append(n)
					pending += 1
		d += 1   # costs are 1..4, so nothing new lands in the bucket just emptied
	m.cell = cell
	m.landmass.resize(m.province_count)
	for i in seeds.size():
		m.landmass[i] = seed_mass[i]


static func _province_stats(m: WorldMap) -> void:
	var w := m.width
	var h := m.height
	var p_count := m.province_count
	m.area.resize(p_count)
	m.area.fill(0)
	m.coastal.resize(p_count)
	m.coastal.fill(0)
	var sx := PackedFloat32Array()
	var sy := PackedFloat32Array()
	sx.resize(p_count)
	sy.resize(p_count)
	var adj: Array[Dictionary] = []
	for i in p_count:
		adj.append({})
	for y in h:
		for x in w:
			var p := m.cell[y * w + x]
			if p < 0:
				continue
			m.area[p] += 1
			sx[p] += x
			sy[p] += y
			for dir in DIRS:
				var q := m.cell_at(x + dir.x, y + dir.y)
				if q == WorldMap.WATER:
					m.coastal[p] = 1
				elif q != p:
					adj[p][q] = true
	m.neighbors.clear()
	for p in p_count:
		var list: PackedInt32Array = []
		for q: int in adj[p]:
			list.append(q)
		list.sort()
		m.neighbors.append(list)
	# marker position: the province cell closest to its centroid (centroids of odd shapes can fall outside)
	var best_d := PackedFloat32Array()
	best_d.resize(p_count)
	best_d.fill(INF)
	m.center.resize(p_count)
	for y in h:
		for x in w:
			var p := m.cell[y * w + x]
			if p < 0:
				continue
			var c := Vector2(sx[p] / m.area[p], sy[p] / m.area[p])
			var dd := c.distance_squared_to(Vector2(x, y))
			if dd < best_d[p]:
				best_d[p] = dd
				m.center[p] = Vector2(x, y)


## Links every landmass with the closest coastal provinces (minimum spanning tree + a few extra routes).
## v4: only across short straits (at most MAX_STRAIT water cells); other landmasses need ships.
static func _sea_routes(m: WorldMap, gen: int = 1) -> void:
	if gen >= 4:
		_strait_routes(m)
		return
	var coastal: Array[int] = []
	for p in m.province_count:
		if m.coastal[p] == 1:
			coastal.append(p)
	var edges: Array = []   # [dist, a, b] between different landmasses
	var best_pair := {}     # Vector2i(massA, massB) -> [dist, a, b]
	for i in coastal.size():
		for j in range(i + 1, coastal.size()):
			var a := coastal[i]
			var b := coastal[j]
			var ma := m.landmass[a]
			var mb := m.landmass[b]
			if ma == mb:
				continue
			var key := Vector2i(mini(ma, mb), maxi(ma, mb))
			var dd := m.center[a].distance_to(m.center[b])
			if not best_pair.has(key) or dd < best_pair[key][0]:
				best_pair[key] = [dd, a, b]
	for key: Vector2i in best_pair:
		edges.append(best_pair[key])
	edges.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var parent := {}
	for p in m.province_count:
		parent[m.landmass[p]] = m.landmass[p]
	var find := func(find_ref: Callable, v: int) -> int:
		while parent[v] != v:
			v = parent[v]
		return v
	var extra_budget := maxi(1, parent.size() / 3)
	for e: Array in edges:
		var ra: int = find.call(find, m.landmass[e[1]])
		var rb: int = find.call(find, m.landmass[e[2]])
		if ra != rb:
			parent[ra] = rb
			_add_route(m, e[1], e[2])
		elif extra_budget > 0:
			extra_budget -= 1
			_add_route(m, e[1], e[2])


## v4: water gaps between provinces of different landmasses (a breadth-first search over the water from every
## coast); the narrowest gap per pair of landmasses up to MAX_STRAIT becomes a candidate, then a spanning tree
## of those plus a few extras, as before.
static func _strait_routes(m: WorldMap) -> void:
	var w := m.width
	var h := m.height
	var dist := PackedInt32Array()
	dist.resize(w * h)
	dist.fill(-1)
	var src := PackedInt32Array()
	src.resize(w * h)
	src.fill(-1)
	var queue := PackedInt32Array()
	for i in w * h:
		if m.cell[i] != WorldMap.WATER:
			continue
		var x := i % w
		var y := i / w
		for dir in DIRS:
			var q := m.cell_at(x + dir.x, y + dir.y)
			if q >= 0 and x + dir.x >= 0 and y + dir.y >= 0 and x + dir.x < w and y + dir.y < h:
				if src[i] < 0 or q < src[i]:
					src[i] = q
		if src[i] >= 0:
			dist[i] = 1
			queue.append(i)
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		if dist[c] >= MAX_STRAIT:
			continue
		var x := c % w
		var y := c / w
		for dir in DIRS:
			var nx := x + dir.x
			var ny := y + dir.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var nb := ny * w + nx
			if m.cell[nb] == WorldMap.WATER and dist[nb] < 0:
				dist[nb] = dist[c] + 1
				src[nb] = src[c]
				queue.append(nb)
	var best_pair := {}   # Vector2i(massA, massB) -> [gap, distance between centres, a, b]
	for i in w * h:
		if dist[i] < 0:
			continue
		var x := i % w
		var y := i / w
		var a := src[i]
		for dir in DIRS:
			var nx := x + dir.x
			var ny := y + dir.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var nb := ny * w + nx
			var b := -1
			var gap := 0
			if m.cell[nb] != WorldMap.WATER:
				b = m.cell[nb]
				gap = dist[i]
			elif dist[nb] > 0:
				b = src[nb]
				gap = dist[i] + dist[nb]
			if b < 0 or m.landmass[a] == m.landmass[b] or gap > MAX_STRAIT:
				continue
			var key := Vector2i(mini(m.landmass[a], m.landmass[b]), maxi(m.landmass[a], m.landmass[b]))
			var dd := m.center[a].distance_to(m.center[b])
			var old: Array = best_pair.get(key, [])
			if old.is_empty() or gap < old[0] or (gap == old[0] and dd < old[1]):
				best_pair[key] = [gap, dd, mini(a, b), maxi(a, b)]
	var edges: Array = best_pair.values()
	edges.sort_custom(func(x: Array, y: Array) -> bool:
		return x[0] < y[0] or (x[0] == y[0] and (x[1] < y[1] or (x[1] == y[1] and x[2] < y[2]))))
	var parent := {}
	for p in m.province_count:
		parent[m.landmass[p]] = m.landmass[p]
	var extra_budget := maxi(1, parent.size() / 3)
	for e: Array in edges:
		var ra: int = m.landmass[e[2]]
		while parent[ra] != ra:
			ra = parent[ra]
		var rb: int = m.landmass[e[3]]
		while parent[rb] != rb:
			rb = parent[rb]
		if ra != rb:
			parent[ra] = rb
			_add_route(m, e[2], e[3])
		elif extra_budget > 0:
			extra_budget -= 1
			_add_route(m, e[2], e[3])


static func _add_route(m: WorldMap, a: int, b: int) -> void:
	m.sea_routes.append(Vector2i(mini(a, b), maxi(a, b)))
	var la := m.neighbors[a]
	la.append(b)
	m.neighbors[a] = la
	var lb := m.neighbors[b]
	lb.append(a)
	m.neighbors[b] = lb


static func _terrain(m: WorldMap, rng: RandomNumberGenerator) -> void:
	var moisture := FastNoiseLite.new()
	moisture.seed = rng.randi()
	moisture.frequency = 3.0 / m.width
	var elev_sum := PackedFloat32Array()
	elev_sum.resize(m.province_count)
	for i in m.cell.size():
		if m.cell[i] >= 0:
			elev_sum[m.cell[i]] += m.elevation[i]
	var order: Array[int] = []
	for p in m.province_count:
		order.append(p)
	order.sort_custom(func(a: int, b: int) -> bool: return elev_sum[a] / m.area[a] < elev_sum[b] / m.area[b])
	var pct := PackedFloat32Array()
	pct.resize(m.province_count)
	for i in order.size():
		pct[order[i]] = float(i) / maxf(order.size() - 1, 1)
	m.terrain.resize(m.province_count)
	for p in m.province_count:
		var lat := absf(m.center[p].y / m.height - 0.5) * 2.0
		var wet := moisture.get_noise_2d(m.center[p].x, m.center[p].y) * 0.5 + 0.5
		var t := "plains"
		if pct[p] > 0.9:
			t = "mountains"
		elif lat > 0.8:
			t = "snow"
		elif pct[p] > 0.74:
			t = "hills"
		elif wet > 0.66 and pct[p] < 0.35:
			t = "swamp"
		elif wet > 0.54:
			t = "forest"
		elif wet < 0.36 and lat < 0.55:
			t = "desert"
		m.terrain[p] = t
