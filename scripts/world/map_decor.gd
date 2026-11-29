class_name MapDecor
extends RefCounted
## Where terrain decorations (trees, peaks, dunes...) stand on the world map: a jittered grid per terrain,
## kinds picked by weight, deterministic from the map (a hash, no rng state), kept off borders, coasts and the
## space of each province's castle/village, label and armies. Pure placement; WorldMapView draws it.

const SPACING := {"plains": 34.0, "forest": 12.0, "hills": 30.0, "mountains": 26.0, "snow": 22.0, "desert": 44.0,
		"swamp": 22.0}
const KINDS := {   # kind -> weight; "" = leave the spot empty
	"plains": {"": 46, "oak": 10, "oak2": 6, "oak_autumn": 4, "birch": 5, "bush": 10, "flowers": 9, "grass_tall": 6,
			"rock": 3, "stump": 2, "lily_pond": 1},
	"forest": {"oak": 30, "oak2": 20, "pine": 18, "pine_tall": 10, "birch": 8, "oak_autumn": 3, "mushrooms": 3,
			"fallen_log": 3, "boulder_moss": 2, "bush": 3},
	"hills": {"hill": 10, "hill2": 5, "oak": 10, "oak_autumn": 8, "pine": 4, "bush": 12, "rock": 10, "grass_tall": 10,
			"flowers": 5, "stump": 2, "": 24},
	"mountains": {"mountain": 30, "mountain2": 22, "mountain3": 16, "rock": 10, "pine_tall": 8, "pine": 6, "": 8},
	"snow": {"pine_snow": 40, "rock_snow": 14, "snowdrift": 12, "mountain2_snow": 4, "mountain_snow": 4, "": 26},
	"desert": {"cactus": 16, "rock_sand": 14, "mesa": 6, "palm": 5, "bones": 3, "": 56},
	"swamp": {"reeds": 32, "willow": 14, "dead_tree": 12, "lily_pond": 10, "grass_tall": 8, "boulder_moss": 4, "": 20},
}
const SWAY := ["oak", "oak2", "oak_autumn", "birch", "pine", "pine_tall", "pine_snow", "bush", "reeds", "dead_tree",
		"willow", "palm", "grass_tall", "flowers"]
const FLAT := ["flowers", "lily_pond", "grass_tall", "mushrooms", "fallen_log", "stump", "snowdrift", "bones", "hill", "hill2",
		"dune"]   # no contact shadow (low, or landforms that grow out of the ground)
## Space an object takes above / beside its ground point (half width, height) in px — kept clear of rivers.
const FOOTPRINT := {"mountain": Vector2(32, 48), "mountain_snow": Vector2(32, 48), "mountain2": Vector2(32, 48),
		"mountain2_snow": Vector2(32, 48), "mountain3": Vector2(32, 40), "hill": Vector2(24, 22), "hill2": Vector2(24, 26),
		"dune": Vector2(24, 20), "mesa": Vector2(24, 24), "snowdrift": Vector2(24, 18), "lily_pond": Vector2(24, 14)}
const FOOTPRINT_TREE := Vector2(12, 30)
## Elven woods (race perk "forest_grows"): extra trees planted in every non-forest province, shown by the shader
## only while the wood elves own it (item "woods": true). Spacing in px and the trees per terrain.
const WOODS_SPACING := 24.0
const WOODS_KINDS := {
	"default": {"oak": 30, "oak2": 22, "pine": 14, "birch": 10, "bush": 8, "mushrooms": 3, "": 30},
	"snow": {"pine_snow": 50, "": 50},
	"mountains": {"pine": 30, "pine_tall": 30, "": 40},
	"desert": {"palm": 25, "oak": 15, "bush": 15, "": 45},
	"swamp": {"willow": 30, "oak": 20, "dead_tree": 10, "": 40},
}
const CLEAR_RX := 70.0     # around a province centre: castle / village, its name and armies stay clear
const CLEAR_TOP := 80.0
const CLEAR_BOTTOM := 44.0
const BORDER_MARGIN := 10.0


## [{kind, pos (ground point, world px), province, woods (only with the elven woods)}] sorted by y (draw order).
## smooth: the smooth province map (WorldMapView); null = plain cells.
## with_woods: plant the elven woods too (a game with the wood elves).
static func plan(m: WorldMap, cell_px: float, smooth: Image = null, with_woods: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var river := {}   # river corners (cell-corner coordinates) -> true
	for r in m.rivers:
		for q in r:
			river[Vector2i(int(q.x), int(q.y))] = true
	var size := Vector2(m.width, m.height) * cell_px
	var step := 12.0   # the finest grid; coarser terrains skip points
	var ny := int(size.y / step)
	var nx := int(size.x / step)
	for gy in ny:
		for gx in nx:
			var h := _hash(gx, gy)
			var pos := Vector2((gx + 0.5 + (fmod(h * 7.0, 1.0) - 0.5) * 0.9) * step,
					(gy + 0.5 + (fmod(h * 13.0, 1.0) - 0.5) * 0.9) * step)
			var p0 := m.cell_at(int(pos.x / cell_px), int(pos.y / cell_px))   # cheap test first
			if p0 < 0:
				continue
			var every := maxi(1, roundi(float(SPACING.get(m.terrain[p0], 30.0)) / step))
			var woods := false
			if gx % every != 0 or gy % every != 0:
				var we := roundi(WOODS_SPACING / step)
				if not with_woods or m.terrain[p0] == "forest" or gx % we != 0 or gy % we != 0:
					continue
				woods = true   # a spot of the elven woods only
				every = we
			# jitter over the whole coarse cell, so sparse terrains show no rows or columns
			pos = Vector2((gx + every * (0.5 + (fmod(h * 7.0, 1.0) - 0.5) * 0.95)) * step,
					(gy + every * (0.5 + (fmod(h * 13.0, 1.0) - 0.5) * 0.95)) * step)
			var p := _province(m, pos, cell_px, smooth)
			if p != p0:
				continue
			var t: String = m.terrain[p]
			var c := (m.center[p] + Vector2(0.5, 0.5)) * cell_px
			var d := pos - c
			if absf(d.x) < CLEAR_RX and d.y > -CLEAR_TOP and d.y < CLEAR_BOTTOM:
				continue
			var inside := true
			for o in [Vector2(BORDER_MARGIN, 0), Vector2(-BORDER_MARGIN, 0), Vector2(0, BORDER_MARGIN), Vector2(0, -BORDER_MARGIN * 2.0)]:
				if _province(m, pos + o, cell_px, smooth) != p:
					inside = false
					break
			if not inside:
				continue
			var kind := _pick(WOODS_KINDS.get(t, WOODS_KINDS["default"]) if woods else KINDS.get(t, {}), fmod(h * 31.0, 1.0))
			if kind.begins_with("mountain") and not kind.ends_with("_snow") and kind != "mountain3" and m.elevation[int(pos.y / cell_px) * m.width + int(pos.x / cell_px)] > 0.86:
				kind += "_snow"
			if kind != "" and _on_river(river, pos, FOOTPRINT.get(kind, FOOTPRINT_TREE), cell_px):
				kind = ""
			if kind != "":
				out.append({"kind": kind, "pos": pos, "province": p, "woods": woods})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].y < b["pos"].y)
	return out


static func _on_river(river: Dictionary, pos: Vector2, fp: Vector2, cell_px: float) -> bool:
	if river.is_empty():
		return false
	var x0 := floori((pos.x - fp.x) / cell_px)
	var x1 := ceili((pos.x + fp.x) / cell_px)
	var y0 := floori((pos.y - fp.y) / cell_px)
	var y1 := ceili((pos.y + 6.0) / cell_px)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if river.has(Vector2i(x, y)):
				return true
	return false


static func _province(m: WorldMap, pos: Vector2, cell_px: float, smooth: Image) -> int:
	if smooth:
		return WorldMapView.smooth_province(smooth, pos)
	return m.cell_at(floori(pos.x / cell_px), floori(pos.y / cell_px))


static func _pick(weights: Dictionary, r: float) -> String:
	var total := 0
	for k: String in weights:
		total += int(weights[k])
	var x := r * total
	for k: String in weights:
		x -= int(weights[k])
		if x < 0.0:
			return k
	return ""


static func _hash(x: int, y: int) -> float:
	var v := (x * 73856093) ^ (y * 19349663) ^ 0x5bd1e995
	v = (v ^ (v >> 13)) * 1274126177
	return float((v ^ (v >> 16)) & 0xFFFFFF) / float(0x1000000)
