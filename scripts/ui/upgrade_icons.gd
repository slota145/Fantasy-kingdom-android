class_name UpgradeIcons
extends RefCounted
## Rows of unit upgrade icons (technologies and the Forge, Research.unit_upgrades) for the unit card, the army
## panel on the map and the squad bar in battle. Icons: assets/ui/upgrades/<icon>.png (tools/make_upgrade_icons.py).


static func texture(icon: String) -> Texture2D:
	var path := "res://assets/ui/upgrades/%s.png" % icon
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## A compact row: icon + "+10%" per upgrade (null if there is none). size = icon side in px.
static func row(entries: Array[Dictionary], size: int = 30, font: int = 17) -> HBoxContainer:
	if entries.is_empty():
		return null
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	for e in entries:
		var icon := TextureRect.new()
		icon.texture = texture(String(e["icon"]))
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(size, size)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.tooltip_text = text(e)
		box.add_child(icon)
		var l := Label.new()
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.text = short(e)
		l.add_theme_font_size_override("font_size", font)
		l.add_theme_color_override("font_color", Color(1.0, 0.9, 0.55))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	return box


## A full list: one line per upgrade, icon + its whole text (the unit card).
static func list(entries: Array[Dictionary], size: int = 28, font: int = 16) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	for e in entries:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		var icon := TextureRect.new()
		icon.texture = texture(String(e["icon"]))
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(size, size)
		line.add_child(icon)
		var l := Label.new()
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.text = text(e)
		l.add_theme_font_size_override("font_size", font)
		l.add_theme_color_override("font_color", Color(1.0, 0.9, 0.55))
		line.add_child(l)
		box.add_child(line)
	return box


## "+10% damage".
static func text(e: Dictionary) -> String:
	return TranslationServer.translate(String(e["key"])) % int(e["value"])


## "+10%" / "+1" (the armour is a number, the rest are shares).
static func short(e: Dictionary) -> String:
	return ("+%d" if String(e["key"]) == "UPG_ARMOR" else "+%d%%") % int(e["value"])
