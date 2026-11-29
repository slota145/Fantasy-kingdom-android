class_name BattleSheet
extends RefCounted
## Reads a SpriteKiln battle-variant export (one direction, clips `idle` + `attack`) into what the
## battle needs: atlas grid, pivot, the attack clip's frames/durations and the time of a gameplay event.
## Pure data (no textures) so the simulation can use the timings in headless tests.

var frame_size: int = 64
var pivot: Vector2 = Vector2(32, 52)
var columns: int = 1
var rows: int = 1
var idle_frame: int = 0
var idle_frames: PackedInt32Array = []     # the idle clip (flyers loop it: wing flaps)
var idle_ends: PackedFloat32Array = []
var idle_length: float = 1.0
var attack_frames: PackedInt32Array = []   # atlas cell index (row * columns + col) per attack frame
var attack_ends: PackedFloat32Array = []   # cumulative end time (s) of each attack frame
var attack_length: float = 0.8
var event_time: Dictionary = {}            # event name -> seconds from attack start
# 8-direction exports (ships): direction name -> atlas cells of its idle / attack clip (same timings as se)
var directions: PackedStringArray = []
var dir_idle: Dictionary = {}
var dir_attack: Dictionary = {}


## The sprite a unit uses when its own export is missing (art not made yet).
const FALLBACK := "res://assets/spritekiln/knight_battle/knight_battle"

var base_path: String = ""


static func load_from(path: String) -> BattleSheet:
	var sheet := BattleSheet.new()
	var base_path := path if FileAccess.file_exists(path + ".json") else FALLBACK
	if base_path != path:
		push_warning("BattleSheet: %s.json missing, using the knight" % path)
	sheet.base_path = base_path
	var f := FileAccess.open(base_path + ".json", FileAccess.READ)
	if f == null:
		push_error("BattleSheet: cannot open %s.json" % base_path)
		return sheet
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	sheet.parse(data)
	return sheet


func parse(data: Dictionary) -> void:
	var sk: Dictionary = data["spritekiln"]
	frame_size = int(sk["frame_size"])
	pivot = Vector2(float(sk["pivot"]["x"]), float(sk["pivot"]["y"]))
	var size: Dictionary = data["meta"]["size"]
	columns = int(size["w"]) / frame_size
	rows = int(size["h"]) / frame_size
	directions = PackedStringArray(sk["directions"] as Array)
	var dir: String = "se" if directions.has("se") else directions[0]
	var anims: Dictionary = sk["animations"]
	for d in directions:
		for clip: String in ["idle", "attack"]:
			if anims.has(clip) and (anims[clip]["directions"] as Dictionary).has(d):
				var c: Dictionary = anims[clip]["directions"][d]
				var cells: PackedInt32Array = []
				for i in (c["durations"] as Array).size():
					cells.append(int(c["row"]) * columns + i)
				(dir_idle if clip == "idle" else dir_attack)[d] = cells
	if anims.has("idle"):
		var idle: Dictionary = anims["idle"]["directions"][dir]
		idle_frame = int(idle["row"]) * columns
		var it := 0.0
		var idurs: Array = idle["durations"]
		for i in idurs.size():
			idle_frames.append(idle_frame + i)
			it += float(idurs[i]) / 1000.0
			idle_ends.append(it)
		idle_length = maxf(it, 0.001)
	if not anims.has("attack"):   # a static prop (tree, rock): idle only
		attack_frames = [idle_frame]
		attack_ends = [idle_length]
		attack_length = idle_length
		return
	var atk: Dictionary = anims["attack"]["directions"][dir]
	var row := int(atk["row"])
	var t := 0.0
	var durations: Array = atk["durations"]
	for i in durations.size():
		attack_frames.append(row * columns + i)
		t += float(durations[i]) / 1000.0
		attack_ends.append(t)
	attack_length = t
	var events: Dictionary = atk.get("events", {})
	for key: String in events:
		var idx := int(key)
		var start := 0.0 if idx == 0 else attack_ends[idx - 1]
		for ev: String in events[key]:
			event_time[ev] = start


## Atlas cell of the attack clip at `t` seconds from its start.
func attack_frame_at(t: float) -> int:
	for i in attack_ends.size():
		if t < attack_ends[i]:
			return attack_frames[i]
	return attack_frames[attack_frames.size() - 1]
