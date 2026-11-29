class_name WorldMap
extends RefCounted
## The generated strategic map: a grid of cells (each a province id, or -1 for water) and per-province data.
## Generated deterministically from (config, seed) by MapGenerator, so saves store only those.

const WATER := -1

var width: int = 0
var height: int = 0
var cell: PackedInt32Array = []          # province id per cell, WATER for sea
var elevation: PackedFloat32Array = []   # 0..1 per cell (land > sea level), for shading

var province_count: int = 0
var center: PackedVector2Array = []      # label/marker position (cell coordinates, inside the province)
var area: PackedInt32Array = []          # cells
var terrain: PackedStringArray = []      # key of data/terrain.json
var landmass: PackedInt32Array = []      # island/continent index
var coastal: PackedByteArray = []
var names: PackedStringArray = []
var neighbors: Array[PackedInt32Array] = []
var sea_routes: Array[Vector2i] = []     # province pairs linked across water (ships), also in `neighbors`
var rivers: Array[PackedVector2Array] = []   # polylines along province borders (cell-corner coordinates), source → sea
var river_pairs: Dictionary = {}         # Vector2i(min, max) of neighbouring provinces a river separates -> true
# sea zones (SeaZones): fleets sail between them
var sea_zone: PackedInt32Array = []      # zone per cell, -1 on land
var sea_count: int = 0
var sea_center: PackedVector2Array = []  # marker position (a cell of the zone near its middle)
var sea_area: PackedInt32Array = []      # cells per zone
var sea_neighbors: Array[PackedInt32Array] = []
var sea_coasts: Array[PackedInt32Array] = []      # provinces touching the zone
var province_seas: Array[PackedInt32Array] = []   # zones touching the province


func cell_at(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= width or y >= height:
		return WATER
	return cell[y * width + x]


func are_neighbors(a: int, b: int) -> bool:
	return neighbors[a].has(b)


func is_sea_route(a: int, b: int) -> bool:
	return sea_routes.has(Vector2i(mini(a, b), maxi(a, b)))


func zone_at(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= width or y >= height:
		return -1
	return sea_zone[y * width + x]


## Does province p touch sea zone z?
func on_coast(p: int, z: int) -> bool:
	return z >= 0 and z < sea_count and province_seas[p].has(z)
