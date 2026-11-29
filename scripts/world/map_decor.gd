class_name MapDecor
extends RefCounted
## Where terrain decorations (trees, peaks, dunes...) stand on the world map: a jittered grid per terrain,
## kinds picked by weight, deterministic from the map (a hash, no rng state), kept off borders, coasts and the
## space of each province's castle/village, label and armies. Pure placement; WorldMapView draws it.

const SPACING := {"plains": 34.0, "forest": 12.0, "hills": 30.0, "mountains": 26.0, "snow": 22.0, "desert": 30.0,
		"swamp": 22.0}
const KINDS := {   # kind -> weight; "" = leave the spot empty
	"plains": {"": 50, "oak": 16, "oak2": 8, "bush": 18, "rock": 6},
	"forest": {"oak": 42, "oak2": 26, "pine": 28, "bush": 4},
	"hills": {"hill": 50, "oak": 12, "bush": 14, "rock": 12, "": 12},
	"mountains": {"mountain": 64, "rock": 14, "pine": 14, "": 8},
	"snow": {"pine_snow": 52, "rock": 14, "mountain_snow": 8, "": 26},
	"desert": {"dune": 44, "cactus": 22, "rock": 10, "": 24},
	"swamp": {"reeds": 46, "dead_tree": 18, "bush": 14, "oak": 6, "": 16},
}
const SWAY := ["oak", "oak2", "pine", "pine_snow", "bush", "reeds", "dead_tree", "cactus"]
const CLEAR_RX := 70.0     # around a province centre: castle / village, its name and armies stay clear
const CLEAR_TOP := 80.0
const CLEAR_BOTTOM := 44.0
const BORDER_MARGIN := 9.0


## [{kind, pos (ground point, world px), province}] sorted by y (draw order).
static func plan(m: WorldMap, cell_px: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sub_px := cell_px / 2.0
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
			if gx % every != 0 or gy % every != 0:
				continue
			var p := _province(m, pos, sub_px)
			if p != p0:
				continue
			var t: String = m.terrain[p]
			var c := (m.center[p] + Vector2(0.5, 0.5)) * cell_px
			var d := pos - c
			if absf(d.x) < CLEAR_RX and d.y > -CLEAR_TOP and d.y < CLEAR_BOTTOM:
				continue
			var inside := true
			for o in [Vector2(BORDER_MARGIN, 0), Vector2(-BORDER_MARGIN, 0), Vector2(0, BORDER_MARGIN), Vector2(0, -BORDER_MARGIN * 2.0)]:
				if _province(m, pos + o, sub_px) != p:
					inside = false
					break
			if not inside:
				continue
			var kind := _pick(KINDS.get(t, {}), fmod(h * 31.0, 1.0))
			if kind == "mountain" and m.elevation[int(pos.y / cell_px) * m.width + int(pos.x / cell_px)] > 0.86:
				kind = "mountain_snow"
			if kind != "":
				out.append({"kind": kind, "pos": pos, "province": p})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].y < b["pos"].y)
	return out


static func _province(m: WorldMap, pos: Vector2, sub_px: float) -> int:
	var src := WorldMapView.sub_source(m, Vector2i(floori(pos.x / sub_px), floori(pos.y / sub_px)))
	return m.cell_at(src.x, src.y)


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
