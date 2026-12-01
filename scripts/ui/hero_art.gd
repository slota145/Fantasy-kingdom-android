class_name HeroArt
extends RefCounted
## Looks and words of heroes for the UI: the race's hero sprite (PixelLab assets/pixellab/hero_<race>_battle, else the old
## SpriteKiln hero_<race>), a portrait cut from its first idle frame (head and shoulders), names, perk and spell texts.

static var _portraits: Dictionary = {}   # race -> Texture2D


static func base(race: String) -> String:
	var p := "res://assets/pixellab/hero_%s_battle/hero_%s_battle" % [race, race]   # tools/pixellab_regen.sh
	if KilnFrames.exists(p):
		return p
	var b := "res://assets/spritekiln/hero_%s/hero_%s" % [race, race]
	return b if KilnFrames.exists(b) else BattleSheet.FALLBACK


## Head and shoulders of the race's hero: the top of the sprite's opaque area, a square.
static func portrait(race: String) -> Texture2D:
	if _portraits.has(race):
		return _portraits[race]
	var ff := KilnFrames.first_frame(base(race))
	var at: AtlasTexture = ff[0]
	var img := at.atlas.get_image()
	if img == null:
		return at
	if img.is_compressed():
		img.decompress()
	var frame := img.get_region(Rect2i(at.region))
	var used := frame.get_used_rect()
	if used.size.x <= 0:
		return at
	var side := clampi(int(used.size.y * 0.5), 16, used.size.x + 8)
	var cx := used.position.x + used.size.x / 2
	var rect := Rect2i(clampi(cx - side / 2, 0, frame.get_width() - side), used.position.y, side, side)
	var crop := frame.get_region(rect)
	var tex := ImageTexture.create_from_image(crop)
	_portraits[race] = tex
	return tex


static func name_of(h: Dictionary) -> String:
	return TranslationServer.translate("HERO_%s_%d" % [String(h["race"]).to_upper(), int(h["name"])])


static func candidate_name(race: String, n: int) -> String:
	return TranslationServer.translate("HERO_%s_%d" % [race.to_upper(), n])


static func title(race: String) -> String:
	return TranslationServer.translate("HERO_TITLE_" + race.to_upper())


static func perk_name(key: String) -> String:
	return TranslationServer.translate("HPERK_" + key.to_upper())


const ROMAN := ["", "I", "II", "III"]


## "Weapon master II — Damage of the army +4/7/10%." with the values of every rank (the current one marked).
static func perk_text(key: String, rank: int = 0) -> String:
	var fx: Dictionary = Heroes.perk_data(key).get("effects", {})
	var vals: Array = []
	for field: String in fx:
		var parts: PackedStringArray = []
		for r in (fx[field] as Array).size():
			var v := float(fx[field][r])
			var s := _fmt(field, v)
			parts.append("[%s]" % s if r + 1 == rank else s)
		vals.append("/".join(parts))
	var desc := TranslationServer.translate("HPERK_" + key.to_upper() + "_DESC")
	desc = desc % vals if desc.count("%s") == vals.size() else desc
	var head: String = perk_name(key) + (" " + ROMAN[clampi(rank, 0, 3)] if rank > 0 else "")
	return "%s — %s" % [head, desc]


static func _fmt(field: String, v: float) -> String:
	if field in ["armor", "move", "sight", "opinion", "mana_per_death", "devastation", "forest_hidden", "forest_move",
			"free_pact", "rune_armor", "gate_breaker"]:
		return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v
	return "%d%%" % int(round(v * 100.0))


static func spell_name(key: String) -> String:
	return TranslationServer.translate("SPELL_" + key.to_upper())


static func spell_desc(key: String) -> String:
	return TranslationServer.translate("SPELL_" + key.to_upper() + "_DESC")


static func spell_color(key: String) -> Color:
	return Color(String(Heroes.spell_data(key).get("color", "#ffffff")))
