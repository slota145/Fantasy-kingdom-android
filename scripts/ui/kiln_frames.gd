class_name KilnFrames
extends RefCounted
## Small helpers for SpriteKiln exports (png + json + SpriteFrames .tres) used by menus and map markers.


static func exists(base_path: String) -> bool:
	return FileAccess.file_exists(base_path + ".json")


## First frame of an export as [AtlasTexture, pivot (ground point, px from the frame's top-left)].
static func first_frame(base_path: String) -> Array:
	var tex := load(base_path + ".png") as Texture2D
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base_path + ".json"))
	var fs := int(d["spritekiln"]["frame_size"])
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(0, 0, fs, fs)
	var pv: Dictionary = d["spritekiln"]["pivot"]
	return [at, Vector2(float(pv["x"]), float(pv["y"]))]


## Battle sprite of a unit type (falls back to the knight while its art is missing).
static func unit_base(kind: String) -> String:
	var base: String = GameData.unit(kind).get("sheet", BattleSheet.FALLBACK)
	return base if exists(base) else BattleSheet.FALLBACK


static func building_base(key: String) -> String:
	var base := "res://assets/spritekiln/building_%s/building_%s" % [key, key]
	return base if exists(base) else "res://assets/spritekiln/village_map/village_map"
