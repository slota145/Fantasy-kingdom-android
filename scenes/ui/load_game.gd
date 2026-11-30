extends Control
## Load game: every save slot (each campaign's autosave and the copies the player kept), newest first.
## Tap Load to continue a campaign; Delete asks once more before removing a slot.

const BG := Color(0.168627, 0.129412, 0.25098)

var _list: VBoxContainer
var _empty: Label
var _confirm: String = ""   # id of the slot whose Delete was tapped once


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	var title := Label.new()
	title.text = "LOAD_TITLE"
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	_empty = Label.new()
	_empty.text = "LOAD_EMPTY"
	_empty.add_theme_font_size_override("font_size", 22)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_empty)
	var back := Button.new()
	back.text = "MENU_BACK"
	back.custom_minimum_size = Vector2(380, 64)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.add_theme_font_size_override("font_size", 24)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(Scenes.MAIN_MENU))
	root.add_child(back)
	EventBus.locale_changed.connect(func(_l: String) -> void: _refresh())
	_refresh()


func _refresh() -> void:
	for n in _list.get_children():
		n.queue_free()
	var all := GameState.slots.list()
	_empty.visible = all.is_empty()
	for meta: Dictionary in all:
		_list.add_child(_row(meta))


func _row(meta: Dictionary) -> Control:
	var id: String = meta["id"]
	var race: String = str(meta.get("race", "light"))
	var rdata: Dictionary = GameData.table("races").get(race, {})
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.08, 0.17, 0.9)
	style.border_color = Color.html(str(rdata.get("color", "#3f6fe0")))
	style.border_width_left = 8
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var icon := TextureRect.new()
	icon.texture = HeroArt.portrait(race)
	icon.custom_minimum_size = Vector2(64, 64)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(text)
	var head := tr(str(rdata.get("name_key", race)))
	if bool(meta.get("copy", false)):
		head += "  —  " + tr("LOAD_COPY")
	elif id == _latest_id():
		head += "  —  " + tr("LOAD_LATEST")
	text.add_child(_label(head, 22))
	if meta.has("turn"):
		text.add_child(_label(tr("LOAD_INFO") % [int(meta["week"]), int(meta["turn"]), int(meta.get("provinces", 0)),
				int(meta.get("rivals", 0)), tr("SETUP_DIFFICULTY_%d" % clampi(int(meta.get("difficulty", 1)), 0, 2))], 17,
				Color(0.8, 0.8, 0.88)))
	text.add_child(_label(_date(int(meta["time"])), 15, Color(0.65, 0.65, 0.75)))
	var load_b := _button(tr("LOAD_LOAD"), func() -> void: _load(id))
	row.add_child(load_b)
	var del_b := _button(tr("LOAD_DELETE_SURE") if _confirm == id else tr("LOAD_DELETE"), func() -> void: _delete(id))
	if _confirm == id:
		del_b.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	row.add_child(del_b)
	return panel


func _latest_id() -> String:
	for m: Dictionary in GameState.slots.list():
		if not bool(m.get("copy", false)):
			return m["id"]
	return ""


func _load(id: String) -> void:
	if GameState.load_campaign(id):
		get_tree().change_scene_to_file(Scenes.GAME)


func _delete(id: String) -> void:
	if _confirm != id:   # first tap arms the button, the second deletes
		_confirm = id
	else:
		_confirm = ""
		GameState.slots.delete(id)
	_refresh()


## Local date and time of a unix timestamp: "2026-11-30 18:05".
static func _date(t: int) -> String:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_datetime_dict_from_unix_time(t + bias)
	return "%04d-%02d-%02d %02d:%02d" % [d["year"], d["month"], d["day"], d["hour"], d["minute"]]


func _label(s: String, size: int, color: Color = Color(0.95, 0.95, 0.98)) -> Label:
	var l := Label.new()
	l.text = s
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _button(s: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = s
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = Vector2(150, 60)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	return b
