class_name GameData
extends RefCounted
## Read-only balance data from data/*.json, loaded once and shared.

static var _cache: Dictionary = {}


static func table(name: String) -> Dictionary:
	if not _cache.has(name):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % name))
		var clean := {}
		if d is Dictionary:
			for k: String in d:
				if not k.begins_with("_"):
					clean[k] = d[k]
		_cache[name] = clean
	return _cache[name]


static func terrain(key: String) -> Dictionary:
	return table("terrain").get(key, {})


static func building(key: String) -> Dictionary:
	return table("buildings").get(key, {})


static func unit(key: String) -> Dictionary:
	return table("units").get(key, {})


## Combat value of one soldier for auto-resolve: sqrt(hp × damage per second), ranged units a bit more.
static func unit_power(key: String) -> float:
	var u := unit(key)
	if u.is_empty():
		return 0.0
	var p := sqrt(float(u["hp"]) * float(u["damage"]) / float(u["cooldown"]))
	return p * (1.3 if u.get("projectile", false) else 1.0)
