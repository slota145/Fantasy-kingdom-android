class_name KilnFrames
extends RefCounted
## Small helpers for SpriteKiln exports (png + json + SpriteFrames .tres) used by menus and map markers.


static func exists(base_path: String) -> bool:
	return FileAccess.file_exists(base_path + ".json")


## First (se idle) frame of an export as [AtlasTexture, pivot (ground point, px from the frame's top-left)].
static func first_frame(base_path: String) -> Array:
	var tex := load(base_path + ".png") as Texture2D
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base_path + ".json"))
	var fs := int(d["spritekiln"]["frame_size"])
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(0, 0, fs, fs)
	var frames: Dictionary = d.get("frames", {})
	if frames.has("idle_se_0"):   # 8-direction exports (ships): the se view, as in the battle variants
		var r: Dictionary = frames["idle_se_0"]["frame"]
		at.region = Rect2(float(r["x"]), float(r["y"]), fs, fs)
	var pv: Dictionary = d["spritekiln"]["pivot"]
	return [at, Vector2(float(pv["x"]), float(pv["y"]))]


## Battle sprite of a unit type (falls back to the knight while its art is missing).
static func unit_base(kind: String) -> String:
	var base: String = GameData.unit(kind).get("sheet", BattleSheet.FALLBACK)
	return base if exists(base) else BattleSheet.FALLBACK


const TEAM_SHADER := preload("res://assets/shaders/team_key.gdshader")
const CASTLE := "res://assets/spritekiln/castle_map/castle_map"
const VILLAGE := "res://assets/spritekiln/village_map/village_map"
const NEUTRAL_FLAG := Color(0.78, 0.78, 0.82)


## A city-menu building of a race: building_<key>_<race> when that race has its own art, else the shared
## (Kingdom of Light) building_<key>.
static func building_base(key: String, race: String = "") -> String:
	if race != "":
		for dir in ["pixellab", "spritekiln"]:   # the new races' buildings come from PixelLab
			var own := "res://assets/%s/building_%s_%s/building_%s_%s" % [dir, key, race, key, race]
			if exists(own):
				return own
	var base := "res://assets/spritekiln/building_%s/building_%s" % [key, key]
	return base if exists(base) else VILLAGE


## The map marker of a race's capital (capital = true) or ordinary province: races.json "castle" / "village",
## falling back to the Kingdom of Light's markers.
static func town_base(race: String, capital: bool) -> String:
	var base: String = GameData.table("races").get(race, {}).get("castle" if capital else "village", "")
	if base != "" and exists(base):
		return base
	return CASTLE if capital else VILLAGE


## Material that repaints a town's flag (the `team` key colour) to the owner's colour.
static func team_material(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TEAM_SHADER
	m.set_shader_parameter("team_color", color)
	return m
