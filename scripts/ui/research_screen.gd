class_name ResearchScreen
extends Control
## Full-screen technology tree over the map (touch first): one row per branch, its 5 levels left to right, two
## technologies per level, the race's own two in a last row. Tap = the description on the right + "Research".
## Emits `changed` after a choice (the map refreshes its bar) and `closed`.

signal changed
signal closed

const CELL := Vector2(160, 58)

var campaign: Campaign
var selected: String = ""

var _grid: GridContainer
var _info: VBoxContainer
var _status: Label


func open(c: Campaign) -> void:
	campaign = c
	selected = c.research.current(0)
	if selected == "":
		var opts := c.research.options(0)
		selected = opts[0] if not opts.is_empty() else ""
	visible = true
	_rebuild()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.06, 0.14, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)
	var top := HBoxContainer.new()
	root.add_child(top)
	var title := _label(tr("TECH_TITLE"), 28)
	top.add_child(title)
	_status = _label("", 18, Color(0.75, 0.85, 1.0))
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_status)
	var close := _button("✕", func() -> void:
		visible = false
		closed.emit())
	close.custom_minimum_size = Vector2(64, 56)
	top.add_child(close)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_grid)
	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(270, 0)
	side.add_theme_stylebox_override("panel", _style(Color(0.14, 0.11, 0.22)))
	body.add_child(side)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 10)
	side.add_child(_info)
	visible = false


func _rebuild() -> void:
	var r := campaign.research
	for n in _grid.get_children():
		n.queue_free()
	var cur := r.current(0)
	if cur == "":
		_status.text = tr("TECH_NONE_CHOSEN")
	else:
		var left := r.turns_left(0)
		_status.text = tr("TECH_CURRENT") % [tr(_name_key(cur)), int(r.points(0)), int(Research.cost(cur)),
				tr("TECH_TURNS") % left if left > 0 else tr("TECH_NO_SCIENCE")]
	_grid.add_child(_label("", 16))
	for lvl in range(1, 6):
		var h := _label(tr("TECH_LEVEL") % lvl, 17, Color(0.8, 0.78, 0.9))
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.custom_minimum_size = Vector2(CELL.x, 0)
		_grid.add_child(h)
	for branch in Research.branches():
		_grid.add_child(_branch_label(tr("TECH_BRANCH_" + branch.to_upper())))
		for lvl in range(1, 6):
			var cell := VBoxContainer.new()
			cell.add_theme_constant_override("separation", 4)
			for k in Research.at(branch, lvl):
				cell.add_child(_tech_button(k))
			_grid.add_child(cell)
	var own := Research.race_techs(String(campaign.player()["race"]))
	if not own.is_empty():
		_grid.add_child(_branch_label(tr("TECH_BRANCH_RACE")))
		for lvl in range(1, 6):
			var cell := VBoxContainer.new()
			for k in own:
				if int(Research.data(k)["needs"]) + (1 if int(Research.data(k)["needs"]) < 5 else 0) == lvl:
					cell.add_child(_tech_button(k))
			_grid.add_child(cell)
	_rebuild_info()


func _branch_label(text: String) -> Label:
	var l := _label(text, 17, Color(1.0, 0.88, 0.55))
	l.custom_minimum_size = Vector2(108, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _tech_button(k: String) -> Button:
	var r := campaign.research
	var b := Button.new()
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.text = tr(_name_key(k)) + (" *" if Research.data(k).get("soon", false) else "")
	b.custom_minimum_size = CELL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 15)
	var col := Color(0.22, 0.2, 0.3)   # locked
	if r.known(0, k):
		col = Color(0.16, 0.42, 0.22)
	elif r.current(0) == k:
		col = Color(0.62, 0.46, 0.12)
	elif r.available(0, k):
		col = Color(0.2, 0.3, 0.6)
	var st := _style(col)
	if k == selected:
		st.border_color = Color(1.0, 0.9, 0.5)
		st.set_border_width_all(3)
	for s in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(s, st)
	b.add_theme_color_override("font_color", Color.WHITE if r.known(0, k) or r.available(0, k) or r.current(0) == k
			else Color(0.62, 0.6, 0.7))
	b.pressed.connect(func() -> void:
		selected = k
		_rebuild())
	return b


func _rebuild_info() -> void:
	var r := campaign.research
	for n in _info.get_children():
		n.queue_free()
	_info.add_child(_wrap(_label(tr("TECH_PER_TURN") % [int(round(r.science(0))), int(r.points(0))], 17, Color(0.75, 0.85, 1.0))))
	if selected == "":
		_info.add_child(_wrap(_label(tr("TECH_HINT"), 16, Color(0.8, 0.8, 0.88))))
		return
	var d := Research.data(selected)
	_info.add_child(_wrap(_label(tr(_name_key(selected)), 24, Color(1.0, 0.9, 0.6))))
	_info.add_child(_wrap(_label(tr("TECH_" + selected.to_upper() + "_DESC"), 18)))
	if d.get("soon", false):
		_info.add_child(_wrap(_label(tr("TECH_SOON"), 15, Color(1.0, 0.75, 0.5))))
	_info.add_child(_label(tr("TECH_COST") % int(Research.cost(selected)), 17, Color(0.9, 0.86, 0.7)))
	if r.known(0, selected):
		_info.add_child(_label(tr("TECH_KNOWN"), 20, Color(0.6, 1.0, 0.6)))
	elif r.current(0) == selected:
		_info.add_child(_label(tr("TECH_RESEARCHING"), 20, Color(1.0, 0.85, 0.4)))
	elif r.available(0, selected):
		var b := _button(tr("TECH_RESEARCH"), func() -> void:
			if campaign.research.choose(0, selected):
				GameState.save_campaign()
				changed.emit()
				_rebuild())
		b.custom_minimum_size = Vector2(260, 64)
		_info.add_child(b)
	else:
		var need := int(d.get("needs", int(d.get("level", 1)) - 1))
		_info.add_child(_wrap(_label(tr("TECH_LOCKED") % need, 16, Color(0.75, 0.72, 0.85))))
	_info.add_child(_wrap(_label(tr("TECH_HINT"), 14, Color(0.65, 0.65, 0.75))))
	_info.add_child(_wrap(_label(tr("TECH_SOON_MARK"), 14, Color(1.0, 0.75, 0.5))))


static func _name_key(k: String) -> String:
	return "TECH_" + k.to_upper()


func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(250, 0)
	return l


func _label(text: String, size: int, color: Color = Color(0.94, 0.94, 0.98)) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = Vector2(90, 56)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	return b


func _style(c: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(8)
	s.set_content_margin_all(6)
	return s
