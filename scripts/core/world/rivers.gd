class_name Rivers
extends RefCounted
## Rivers along province borders: from high border corners next to mountains / hills, down the shortest way
## along borders to the sea (or into another river). Deterministic from the map alone (no rng), so maps of old
## saves stay the same. Decoration for now; WorldMap.river_pairs says which neighbours a river separates.

const MIN_LENGTH := 8      # border edges; shorter rivers are dropped
const PROVINCES_PER_RIVER := 7


static func generate(m: WorldMap) -> void:
	m.rivers.clear()
	m.river_pairs.clear()
	var w := m.width
	var h := m.height
	var vw := w + 1
	var n := vw * (h + 1)
	# distance (in border edges) from every border corner to the sea, walking along province borders only
	var dist := PackedInt32Array()
	dist.resize(n)
	dist.fill(-1)
	var queue := PackedInt32Array()
	for y in h + 1:
		for x in vw:
			if _touches_sea(m, x, y) and not _border_steps(m, x, y).is_empty():
				dist[y * vw + x] = 0
				queue.append(y * vw + x)
	var head := 0
	while head < queue.size():
		var v := queue[head]
		head += 1
		for u in _border_steps(m, v % vw, v / vw):
			if dist[u] < 0:
				dist[u] = dist[v] + 1
				queue.append(u)
	# sources: high corners on the borders of mountain / hill provinces, far enough from the sea
	var sources: Array[int] = []
	var elev := {}
	for v in n:
		if dist[v] >= MIN_LENGTH and _next_to_highlands(m, v % vw, v / vw):
			sources.append(v)
			elev[v] = _corner_elevation(m, v % vw, v / vw)
	sources.sort_custom(func(a: int, b: int) -> bool: return elev[a] > elev[b] if elev[a] != elev[b] else a < b)
	var on_river := {}
	var target := maxi(1, m.province_count / PROVINCES_PER_RIVER)
	for s in sources:
		if m.rivers.size() >= target:
			break
		if _near(on_river, s, vw, 6):
			continue
		var path: Array[int] = [s]
		var v := s
		var joined := false
		while dist[v] > 0:
			var best := -1
			for u in _border_steps(m, v % vw, v / vw):
				if dist[u] == dist[v] - 1 and (best < 0 or _corner_elevation(m, u % vw, u / vw) < _corner_elevation(m, best % vw, best / vw)):
					best = u
			v = best
			path.append(v)
			if on_river.has(v):
				joined = true
				break
		if path.size() - 1 < (MIN_LENGTH / 2 if joined else MIN_LENGTH):
			continue
		var pts := PackedVector2Array()
		for i in path.size():
			on_river[path[i]] = true
			pts.append(Vector2(path[i] % vw, path[i] / vw))
			if i > 0:
				var pair := _edge_pair(m, path[i - 1], path[i], vw)
				m.river_pairs[pair] = true
		m.rivers.append(pts)


## Corners reachable from corner (x, y) over one border edge (land on both sides, two different provinces).
static func _border_steps(m: WorldMap, x: int, y: int) -> PackedInt32Array:
	var vw := m.width + 1
	var out := PackedInt32Array()
	if x < m.width and _is_border(m.cell_at(x, y - 1), m.cell_at(x, y)):          # edge to (x+1, y)
		out.append(y * vw + x + 1)
	if x > 0 and _is_border(m.cell_at(x - 1, y - 1), m.cell_at(x - 1, y)):       # edge to (x-1, y)
		out.append(y * vw + x - 1)
	if y < m.height and _is_border(m.cell_at(x - 1, y), m.cell_at(x, y)):         # edge to (x, y+1)
		out.append((y + 1) * vw + x)
	if y > 0 and _is_border(m.cell_at(x - 1, y - 1), m.cell_at(x, y - 1)):       # edge to (x, y-1)
		out.append((y - 1) * vw + x)
	return out


static func _is_border(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and a != b


static func _touches_sea(m: WorldMap, x: int, y: int) -> bool:
	return m.cell_at(x - 1, y - 1) < 0 or m.cell_at(x, y - 1) < 0 or m.cell_at(x - 1, y) < 0 or m.cell_at(x, y) < 0


static func _next_to_highlands(m: WorldMap, x: int, y: int) -> bool:
	for c in [Vector2i(x - 1, y - 1), Vector2i(x, y - 1), Vector2i(x - 1, y), Vector2i(x, y)]:
		var p := m.cell_at(c.x, c.y)
		if p >= 0 and (m.terrain[p] == "mountains" or m.terrain[p] == "hills"):
			return true
	return false


static func _corner_elevation(m: WorldMap, x: int, y: int) -> float:
	var sum := 0.0
	var k := 0
	for c in [Vector2i(x - 1, y - 1), Vector2i(x, y - 1), Vector2i(x - 1, y), Vector2i(x, y)]:
		if m.cell_at(c.x, c.y) >= 0:
			sum += m.elevation[c.y * m.width + c.x]
			k += 1
	return sum / maxi(k, 1)


## The two provinces on either side of the border edge between corners a and b.
static func _edge_pair(m: WorldMap, a: int, b: int, vw: int) -> Vector2i:
	var ax := a % vw
	var ay := a / vw
	var bx := b % vw
	var by := b / vw
	var p: int
	var q: int
	if ay == by:   # horizontal edge: cells above and below
		var x := mini(ax, bx)
		p = m.cell_at(x, ay - 1)
		q = m.cell_at(x, ay)
	else:          # vertical edge: cells left and right
		var y := mini(ay, by)
		p = m.cell_at(ax - 1, y)
		q = m.cell_at(ax, y)
	return Vector2i(mini(p, q), maxi(p, q))


static func _near(on_river: Dictionary, v: int, vw: int, r: int) -> bool:
	var x := v % vw
	var y := v / vw
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if on_river.has((y + dy) * vw + x + dx):
				return true
	return false
