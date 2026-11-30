class_name SoundSettings
extends RefCounted
## Music / sound-effect volume sliders (Settings.set_volumes). `rows()` for an existing panel (game menu),
## `open(parent)` for a small window of its own (main menu).


static func rows() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.add_child(_row("SET_MUSIC", Settings.music_volume, func(v: float) -> void:
		Settings.set_volumes(v, Settings.sfx_volume)))
	box.add_child(_row("SET_SFX", Settings.sfx_volume, func(v: float) -> void:
		Settings.set_volumes(Settings.music_volume, v)
		Sound.play(&"coins")))
	return box


## A centred window with the sliders and an OK button, over `parent` (dims what is behind).
static func open(parent: Control) -> Control:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel())
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	col.custom_minimum_size = Vector2(560, 0)
	panel.add_child(col)
	var title := Label.new()
	title.text = "MENU_SOUND"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	col.add_child(title)
	col.add_child(rows())
	var ok := Button.new()
	ok.text = "OK"
	ok.custom_minimum_size = Vector2(220, 64)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(shade.queue_free)
	col.add_child(ok)
	Sound.play(&"ui_open")
	return shade


static func _row(key: String, value: float, changed: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := Label.new()
	l.text = key
	l.custom_minimum_size = Vector2(220, 0)
	l.add_theme_font_size_override("font_size", 24)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(300, 48)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# apply on release (a touch drag would otherwise save the settings file on every step)
	s.drag_ended.connect(func(_changed: bool) -> void: changed.call(s.value))
	s.value_changed.connect(func(v: float) -> void:
		if not s.has_meta("dragging"):
			changed.call(v))
	s.drag_started.connect(func() -> void: s.set_meta("dragging", true))
	s.drag_ended.connect(func(_c: bool) -> void: s.remove_meta("dragging"), CONNECT_DEFERRED)
	row.add_child(s)
	var pct := Label.new()
	pct.custom_minimum_size = Vector2(70, 0)
	pct.text = "%d%%" % roundi(value * 100.0)
	pct.add_theme_font_size_override("font_size", 22)
	s.value_changed.connect(func(v: float) -> void: pct.text = "%d%%" % roundi(v * 100.0))
	row.add_child(pct)
	return row
