class_name SaveSlots
extends RefCounted
## Save slots on disk: every campaign autosaves into its own slot, and the player can keep copies
## (frozen snapshots). A slot is two files in `dir`: <id>.json (the campaign) and <id>.meta.json
## (a small summary for the load screen, so listing never parses whole campaigns).

const META_SUFFIX := ".meta.json"

var dir: String


func _init(save_dir: String) -> void:
	dir = save_dir if save_dir.ends_with("/") else save_dir + "/"


func _ensure_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))


## A fresh, unused slot id ("s<unix time>[_n]").
func new_id() -> String:
	_ensure_dir()
	var base := "s%d" % int(Time.get_unix_time_from_system())
	var id := base
	var n := 1
	while FileAccess.file_exists(dir + id + ".json"):
		n += 1
		id = "%s_%d" % [base, n]
	return id


## Writes the campaign dictionary and its summary (atomically: .tmp, then rename).
func write(id: String, data: Dictionary, meta: Dictionary) -> bool:
	_ensure_dir()
	meta = meta.duplicate()
	meta["id"] = id
	meta["time"] = int(Time.get_unix_time_from_system())
	return _write_file(dir + id + ".json", JSON.stringify(data)) \
			and _write_file(dir + id + META_SUFFIX, JSON.stringify(meta))


func _write_file(path: String, text: String) -> bool:
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		push_error("Cannot write " + path)
		return false
	f.store_string(text)
	f.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"),
			ProjectSettings.globalize_path(path)) == OK


## The campaign dictionary of a slot, or {} when missing / broken.
func read(id: String) -> Dictionary:
	if not FileAccess.file_exists(dir + id + ".json"):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + id + ".json"))
	return data if data is Dictionary else {}


func exists(id: String) -> bool:
	return id != "" and FileAccess.file_exists(dir + id + ".json")


func delete(id: String) -> void:
	for suffix: String in [".json", META_SUFFIX]:
		if FileAccess.file_exists(dir + id + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + id + suffix))


## Summaries of all slots, newest first. A slot without its summary still shows (id + file time).
func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for file in d.get_files():
		if not file.ends_with(".json") or file.ends_with(META_SUFFIX):
			continue
		var id := file.get_basename()
		var meta: Dictionary = {}
		if FileAccess.file_exists(dir + id + META_SUFFIX):
			var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + id + META_SUFFIX))
			if m is Dictionary:
				meta = m
		meta["id"] = id
		if not meta.has("time"):
			meta["time"] = int(FileAccess.get_modified_time(dir + file))
		out.append(meta)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["time"]) > int(b["time"]) or (int(a["time"]) == int(b["time"]) and str(a["id"]) > str(b["id"])))
	return out


## The load-screen summary of a campaign dictionary (Campaign.to_dict()).
static func summary(d: Dictionary) -> Dictionary:
	var config: Dictionary = d.get("config", {})
	var turn := int(d.get("turn", 1))
	var week_turns := int(GameData.table("campaign").get("week_turns", 7))
	var owned := 0
	for o: Variant in d.get("owner", []):
		if int(o) == 0:
			owned += 1
	var rivals := 0
	for fac: Dictionary in d.get("factions", []):
		if int(fac.get("id", 0)) != 0 and bool(fac.get("alive", true)):
			rivals += 1
	return {"race": str(config.get("race", "light")), "turn": turn, "week": (turn - 1) / week_turns + 1,
			"provinces": owned, "rivals": rivals, "difficulty": int(config.get("difficulty", 1))}


## Moves an old single save file (from before slots) into a slot. Returns the new id or "".
func migrate(old_path: String) -> String:
	if not FileAccess.file_exists(old_path):
		return ""
	_ensure_dir()
	var id := new_id()
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(old_path),
			ProjectSettings.globalize_path(dir + id + ".json")) != OK:
		return ""
	var data := read(id)
	if not data.is_empty():
		var meta := summary(data)
		meta["id"] = id
		meta["time"] = int(FileAccess.get_modified_time(dir + id + ".json"))
		_write_file(dir + id + META_SUFFIX, JSON.stringify(meta))
	return id
