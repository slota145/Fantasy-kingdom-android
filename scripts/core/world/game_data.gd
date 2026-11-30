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


## Combat value of one soldier for auto-resolve: sqrt(hp × damage (or healing) per second), with bonuses
## for ranged units, flyers and chargers, and the unit's own `power` factor (healers).
static func unit_power(key: String) -> float:
	var u := unit(key)
	if u.is_empty():
		return 0.0
	var output := maxf(maxf(float(u["damage"]), float(u.get("heal", 0))), float(u.get("raise_value", u.get("charm_value", u.get("shield_value", 0)))))
	var p := sqrt(float(u["hp"]) * output / float(u["cooldown"]))
	if u.get("projectile", false):
		p *= 1.3 + (0.3 if float(u.get("splash", 0)) > 0.0 else 0.0)
	if u.get("fly", false):
		p *= 1.2
	if float(u.get("charge", 1.0)) > 1.0:
		p *= 1.15
	return p * float(u.get("power", 1.0))


## Units every race can raise (units.json race "any": the siege machines), in file order.
static func common_units() -> Array[String]:
	var out: Array[String] = []
	for k: String in table("units"):
		if String(table("units")[k].get("race", "")) == "any":
			out.append(k)
	return out


static func perk(key: String) -> Dictionary:
	return table("perks").get(key, {})


## The race's perk of a type ("map" / "battle"), "" if none (data/perks.json, races.json -> perks).
static func race_perk(race: String, type: String) -> String:
	for k: String in table("races").get(race, {}).get("perks", []):
		if String(perk(k).get("type", "")) == type:
			return k
	return ""


static func has_perk(race: String, key: String) -> bool:
	return (table("races").get(race, {}).get("perks", []) as Array).has(key)
