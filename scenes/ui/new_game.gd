extends Control
## New game setup in three steps, each on one screen (Back / Next):
##   1. race (a row of capitals) and scenario (data/scenarios.json),
##   2. the world: map type, size (slider), continents, seed, "choose where to start", a live preview,
##   3. opponents (slider) and rules: aggression, difficulty, events, growth, fog, modifiers (data/modifiers.json).
## The world is generated on a worker thread while a "generating" overlay shows.

## Named stops of the size slider (the label shows the nearest name at or below the value). The biggest size is
## bounded by phone GPUs: the smooth province texture (map width x 4 px) must stay under 4096 px even on islands
## maps (most sea): 550 provinces on islands = 4044 px (tests/test_big_games.gd).
const SIZES := [["SETUP_SIZE_SMALL", 30], ["SETUP_SIZE_MEDIUM", 60], ["SETUP_SIZE_LARGE", 100], ["SETUP_SIZE_HUGE", 160],
		["SETUP_SIZE_GIANT", 250], ["SETUP_SIZE_COLOSSAL", 400], ["SETUP_SIZE_EPIC", 550]]
const SIZE_MIN := 30
const SIZE_MAX := 550
const SIZE_STEP := 10
const MAP_TYPES := [["SETUP_TYPE_CONTINENTS", "continents"], ["SETUP_TYPE_PANGAEA", "pangaea"], ["SETUP_TYPE_ISLANDS", "islands"]]
const LEVELS_AGGRESSION := ["SETUP_AGGRESSION_0", "SETUP_AGGRESSION_1", "SETUP_AGGRESSION_2"]
const LEVELS_DIFFICULTY := ["SETUP_DIFFICULTY_0", "SETUP_DIFFICULTY_1", "SETUP_DIFFICULTY_2"]
const LEVELS_EVENTS := ["SETUP_EVENTS_0", "SETUP_EVENTS_1", "SETUP_EVENTS_2", "SETUP_EVENTS_3"]
const STEP_KEYS := ["SETUP_STEP_RACE", "SETUP_STEP_WORLD", "SETUP_STEP_RULES"]
const MOD_GROUPS := ["economy", "military", "world", "diplomacy"]
const PROVINCES_PER_AI := 4   # the opponents slider never allows more kingdoms than the map can hold

var _step := 0
var _pages: Array[Control] = []
var _step_label: Label
var _back: Button
var _next: Button

var _race_idx := 0   # index into _races; picked by tapping a castle
var _race_tiles: Array[Button] = []
var _races: Array[String] = []
var _perks: VBoxContainer   # the chosen race's perks (data/perks.json)
var _scenario := "normal"
var _scen_tiles: Dictionary = {}   # key -> Button
var _scen_desc: Label

var _type := 0   # index into MAP_TYPES
var _type_tiles: Array[Button] = []
var _size: HSlider
var _size_label: Label
var _continents: HSlider
var _continents_label: Label
var _continents_row: Control
var _seed: LineEdit
var _pick_start: CheckButton
var _preview: TextureRect

var _ai: HSlider
var _ai_label: Label
var _aggression: OptionButton
var _difficulty: OptionButton
var _events: OptionButton
var _growth: OptionButton
var _fog: CheckButton
var _mods: Dictionary = {}   # key -> Button (toggle)
var _mod_desc: Label

var _overlay: Control
var _task: int = -1
var _result: Campaign
var _preview_task: int = -1
var _preview_img: Image
var _preview_dirty := 0.0   # seconds until a new preview starts (debounce); < 0 = nothing pending


func _ready() -> void:
	UiTheme.add_backdrop(self, 0.72)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)
	var head := HBoxContainer.new()
	root.add_child(head)
	var title := _label("SETUP_TITLE", 32)
	head.add_child(title)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	_step_label = UiKit.label("", 22, Color(1.0, 0.88, 0.55))
	_step_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_step_label)

	var pages := MarginContainer.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(pages)
	for build: Callable in [_race_page, _world_page, _rules_page]:
		var page: Control = build.call()
		pages.add_child(page)
		_pages.append(page)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	root.add_child(buttons)
	_back = _button("SETUP_BACK", _go_back)
	buttons.add_child(_back)
	_next = _button("SETUP_NEXT", _go_next)
	_next.custom_minimum_size = Vector2(300, 60)
	buttons.add_child(_next)

	_overlay = ColorRect.new()
	(_overlay as ColorRect).color = Color(0.08, 0.06, 0.14, 0.9)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gen := _label("SETUP_GENERATING", 32)
	gen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gen.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gen.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_overlay.add_child(gen)
	_overlay.visible = false
	add_child(_overlay)
	_size_changed()   # the opponents slider follows the map size
	_show_step(0)
	_map_changed()


# ------------------------------------------------------------------ steps

func _show_step(i: int) -> void:
	_step = i
	for k in _pages.size():
		_pages[k].visible = k == i
	_step_label.text = tr("SETUP_STEP") % [i + 1, tr(STEP_KEYS[i])]
	_back.text = tr("MENU_BACK") if i == 0 else tr("SETUP_BACK")
	_next.text = tr("SETUP_START") if i == _pages.size() - 1 else tr("SETUP_NEXT")


func _go_back() -> void:
	if _step == 0:
		get_tree().change_scene_to_file(Scenes.MAIN_MENU)
	else:
		_show_step(_step - 1)


func _go_next() -> void:
	if _step == _pages.size() - 1:
		_start()
	else:
		_show_step(_step + 1)


# ------------------------------------------------------------------ 1. race and scenario

func _race_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	page.add_child(_race_row())
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 28)
	page.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(470, 0)
	cols.add_child(left)
	left.add_child(_title("SETUP_PERKS"))
	_perks = VBoxContainer.new()
	left.add_child(_perks)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	right.add_child(_title("SETUP_SCENARIO"))
	var grid := UiKit.flow(6)
	right.add_child(grid)
	for key: String in GameData.table("scenarios"):
		var d := Scenarios.data(key)
		var b := UiKit.action_button(String(d.get("icon", "city")), tr(d["name_key"]), func() -> void:
			_scenario = key
			_mark_scenario(), Vector2(172, 84))
		(b.get_child(0).get_child(1) as Label).add_theme_font_size_override("font_size", 15)
		b.toggle_mode = true
		_scen_tiles[key] = b
		grid.add_child(b)
	_scen_desc = UiKit.label("", 17, Color(0.85, 0.85, 0.95))
	_scen_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scen_desc.custom_minimum_size = Vector2(500, 0)
	right.add_child(_scen_desc)
	_show_perks()
	_mark_scenario()
	return page


## The races as two rows of their capitals (castle art in the race's colour) with the name under each;
## tapping a castle picks the race. Races not playable yet (enabled false) show greyed out as "coming soon".
func _race_row() -> Control:
	var row := GridContainer.new()
	row.columns = 6
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 6)
	var races := GameData.table("races")
	for key: String in races:
		var r: Dictionary = races[key]
		var i := _races.size()
		_races.append(key)
		var name := tr(r["name_key"]) if r["enabled"] else tr("SETUP_COMING_SOON") % tr(r["name_key"])
		var b := UiKit.action_button("", name, func() -> void:
			_race_idx = i
			_mark_race()
			_show_perks()
			_mark_scenario(), Vector2(190, 122), KilnFrames.first_frame(KilnFrames.town_base(key, true))[0])
		(b.get_child(0).get_child(0) as TextureRect).material = KilnFrames.team_material(Color(String(r.get("color", "#3f6fe0"))))
		(b.get_child(0).get_child(1) as Label).add_theme_font_size_override("font_size", 15)
		b.disabled = not r["enabled"]
		if b.disabled:   # coming soon: dimmed less than other disabled buttons, so the new capitals show
			var col := b.get_child(0) as Control
			b.draw.connect(func() -> void: col.modulate = Color(1, 1, 1, 0.7))
		b.toggle_mode = true
		row.add_child(b)
		_race_tiles.append(b)
	_mark_race()
	return row


func _mark_race() -> void:
	for i in _race_tiles.size():
		_mark(_race_tiles[i], i == _race_idx)


## A selected tile: pressed, with a gold frame and a lighter background.
func _mark(b: Button, sel: bool) -> void:
	b.set_pressed_no_signal(sel)
	var style := UiKit.tile_style(UiKit.GOLD_BORDER if sel else UiKit.TILE_BORDER,
			UiKit.TILE_BG.lightened(0.18) if sel else UiKit.TILE_BG)
	b.add_theme_stylebox_override("normal", style)
	b.add_theme_stylebox_override("pressed", style)
	b.add_theme_stylebox_override("hover_pressed", style)
	b.queue_redraw()


func _mark_scenario() -> void:
	for k: String in _scen_tiles:
		_mark(_scen_tiles[k], k == _scenario)
	var d := Scenarios.data(_scenario)
	var text := tr(d["desc_key"])
	match _scenario:
		"king_of_hill":
			text = text % int(d["hold_turns"])
		"invasion":
			text = text % int(d["every_weeks"])
		"good_vs_evil":
			var side := Scenarios.side_of(_races[_race_idx])
			if side != "":
				text += "\n" + tr("SETUP_YOUR_SIDE") % tr("SCEN_SIDE_" + side.to_upper())
	_scen_desc.text = text
	_apply_excludes()


## Each perk of the chosen race: its name (with "map" / "battle") and what it does.
func _show_perks() -> void:
	for ch in _perks.get_children():
		ch.queue_free()
	for k: String in GameData.table("races")[_races[_race_idx]].get("perks", []):
		var p := GameData.perk(k)
		var head := _label(tr("PERK_LINE") % [tr(p["name_key"]), tr("PERK_TYPE_" + String(p["type"]).to_upper())], 19)
		head.add_theme_color_override("font_color", Color(1.0, 0.86, 0.5))
		_perks.add_child(head)
		var desc := _label(p["desc_key"], 16)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(460, 0)
		desc.add_theme_color_override("font_color", Color(0.78, 0.78, 0.88))
		_perks.add_child(desc)


# ------------------------------------------------------------------ 2. the world

func _world_page() -> Control:
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(520, 0)
	left.add_theme_constant_override("separation", 10)
	cols.add_child(left)
	left.add_child(_title("SETUP_TYPE"))
	var types := HBoxContainer.new()
	types.add_theme_constant_override("separation", 8)
	left.add_child(types)
	for i in MAP_TYPES.size():
		var b := _button(MAP_TYPES[i][0], func() -> void:
			_type = i
			_mark_types()
			_map_changed())
		b.custom_minimum_size = Vector2(166, 56)
		b.add_theme_font_size_override("font_size", 18)
		b.toggle_mode = true
		types.add_child(b)
		_type_tiles.append(b)
	_mark_types()
	_size_label = _title("")
	_size_label.clip_text = true   # a long size name must not widen the column (the preview would shrink)
	_size_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_size_label.custom_minimum_size = Vector2(520, 0)
	left.add_child(_size_label)
	_size = _slider(left, SIZE_MIN, SIZE_MAX, SIZE_STEP, 160, func(_v: float) -> void:
		_size_changed()
		_map_changed())
	_continents_row = VBoxContainer.new()
	left.add_child(_continents_row)
	_continents_label = _title("")
	_continents_row.add_child(_continents_label)
	_continents = _slider(_continents_row, 2, 5, 1, 3, func(_v: float) -> void:
		_continents_label.text = "%s: %d" % [tr("SETUP_CONTINENTS"), int(_continents.value)]
		_map_changed())
	_continents_label.text = "%s: %d" % [tr("SETUP_CONTINENTS"), int(_continents.value)]
	left.add_child(_title("SETUP_SEED"))
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	_seed = LineEdit.new()
	_seed.custom_minimum_size = Vector2(200, 52)
	_seed.add_theme_font_size_override("font_size", 22)
	_seed.text = str(randi() % 1000000)
	_seed.text_changed.connect(func(_t: String) -> void: _map_changed())
	seed_row.add_child(_seed)
	var dice := _button("SETUP_RANDOM", func() -> void:
		_seed.text = str(randi() % 1000000)
		_map_changed())
	dice.custom_minimum_size = Vector2(140, 52)
	seed_row.add_child(dice)
	left.add_child(seed_row)
	_pick_start = CheckButton.new()
	_pick_start.text = "SETUP_PICK_START"
	_pick_start.add_theme_font_size_override("font_size", 21)
	left.add_child(_pick_start)
	var hint := _label("SETUP_PICK_START_DESC", 15)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(500, 0)
	hint.add_theme_color_override("font_color", Color(0.78, 0.78, 0.88))
	left.add_child(hint)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(_title("SETUP_PREVIEW"))
	_preview = TextureRect.new()   # the map these settings make, regenerated live
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.custom_minimum_size = Vector2(600, 338)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_preview)
	_size_changed()
	return cols


func _mark_types() -> void:
	for i in _type_tiles.size():
		_mark(_type_tiles[i], i == _type)
	if _continents_row:
		_continents_row.visible = MAP_TYPES[_type][1] == "continents"


## "Huge · 160 provinces": the name of the nearest named size at or below the value.
func _size_changed() -> void:
	var n := int(_size.value)
	var key: String = SIZES[0][0]
	for s: Array in SIZES:
		if n >= int(s[1]):
			key = s[0]
	_size_label.text = "%s: %s" % [tr("SETUP_SIZE"), tr(key) % n]
	if _ai:   # fewer provinces: fewer kingdoms fit
		_ai.max_value = clampi(n / PROVINCES_PER_AI, 1, Campaign.MAX_AI)
		_ai_changed()


# ------------------------------------------------------------------ 3. opponents and rules

func _rules_page() -> Control:
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(470, 0)
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)
	_ai_label = _title("")
	left.add_child(_ai_label)
	_ai = _slider(left, 1, Campaign.MAX_AI, 1, 3, func(_v: float) -> void: _ai_changed())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	left.add_child(grid)
	_aggression = _option(grid, "SETUP_AGGRESSION", LEVELS_AGGRESSION.map(func(k: String) -> String: return tr(k)))
	_aggression.select(1)
	_difficulty = _option(grid, "SETUP_DIFFICULTY", LEVELS_DIFFICULTY.map(func(k: String) -> String: return tr(k)))
	_difficulty.select(1)
	_events = _option(grid, "SETUP_EVENTS", LEVELS_EVENTS.map(func(k: String) -> String: return tr(k)))
	_events.select(CampaignEvents.DEFAULT_FREQUENCY)
	_growth = _option(grid, "NG_GROWTH", (GameData.table("campaign")["growth"] as Array).map(
			func(g: Dictionary) -> String: return tr(g["name_key"])))
	_growth.select(int(GameData.table("campaign")["growth_default"]))
	grid.add_child(_label("SETUP_FOG", 20))
	_fog = CheckButton.new()
	_fog.button_pressed = true
	grid.add_child(_fog)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 4)
	cols.add_child(right)
	right.add_child(_title("SETUP_MODIFIERS"))
	var mods := GameData.table("modifiers")
	for g: String in MOD_GROUPS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		right.add_child(row)
		var gl := _label("SETUP_GROUP_" + g.to_upper(), 14)
		gl.custom_minimum_size = Vector2(96, 0)
		gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		gl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.5))
		row.add_child(gl)
		for key: String in mods:
			if String(mods[key].get("group", "world")) != g:
				continue
			var b := UiKit.action_button(String(mods[key].get("icon", "city")), tr(mods[key]["name_key"]),
					func() -> void: _toggle_mod(key), Vector2(122, 76))
			b.toggle_mode = true
			_mods[key] = b
			row.add_child(b)
	_mod_desc = _label("SETUP_MODS_HINT", 16)
	_mod_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mod_desc.custom_minimum_size = Vector2(560, 0)
	_mod_desc.add_theme_color_override("font_color", Color(0.85, 0.85, 0.95))
	right.add_child(_mod_desc)
	_ai_changed()
	_apply_excludes()
	return cols


func _ai_changed() -> void:
	if _ai_label:
		_ai_label.text = "%s: %d" % [tr("SETUP_AI_COUNT"), int(_ai.value)]


## A modifier tile was tapped: on/off, its description below; the ones it excludes switch off.
func _toggle_mod(key: String) -> void:
	var b: Button = _mods[key]
	var d: Dictionary = GameData.table("modifiers")[key]
	_mod_desc.text = "%s — %s" % [tr(d["name_key"]), tr(d["desc_key"])]
	if b.button_pressed:
		for other: String in d.get("excludes", []):
			if _mods.has(other):
				(_mods[other] as Button).set_pressed_no_signal(false)
	_apply_excludes()


## Modifiers the scenario rules out are switched off and greyed; pressed tiles get the gold frame.
func _apply_excludes() -> void:
	if _mods.is_empty():
		return
	var out: Array = Scenarios.data(_scenario).get("excludes", [])
	for k: String in _mods:
		var b: Button = _mods[k]
		b.disabled = out.has(k)
		if b.disabled:
			b.set_pressed_no_signal(false)
		_mark(b, b.button_pressed)


# ------------------------------------------------------------------ widgets

## A touch-friendly slider: − [ slider ] + (the buttons step by one notch).
func _slider(parent: Control, lo: float, hi: float, step: float, value: float, changed: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(300, 44)
	s.add_theme_icon_override("grabber", _knob(false))
	s.add_theme_icon_override("grabber_highlight", _knob(true))
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.3, 0.26, 0.42)
	track.set_corner_radius_all(6)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	s.add_theme_stylebox_override("slider", track)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = UiKit.GOLD_BORDER.darkened(0.2)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	var minus := _button("", func() -> void: s.value -= step)
	minus.text = "−"
	minus.custom_minimum_size = Vector2(56, 50)
	var plus := _button("", func() -> void: s.value += step)
	plus.text = "+"
	plus.custom_minimum_size = Vector2(56, 50)
	row.add_child(minus)
	row.add_child(s)
	row.add_child(plus)
	s.value_changed.connect(changed)
	return s


static var _knobs: Dictionary = {}


## A round gold grabber big enough for a thumb.
static func _knob(lit: bool) -> Texture2D:
	if _knobs.has(lit):
		return _knobs[lit]
	var size := 34
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5 - Vector2(0.5, 0.5)
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(c)
			if d <= size * 0.5 - 1.0:
				img.set_pixel(x, y, Color(0.16, 0.12, 0.3) if d > size * 0.5 - 4.0 else
						(Color(1.0, 0.88, 0.5) if lit else Color(0.95, 0.76, 0.32)))
	_knobs[lit] = ImageTexture.create_from_image(img)
	return _knobs[lit]


func _option(grid: GridContainer, key: String, items: Array) -> OptionButton:
	grid.add_child(_label(key, 20))
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(230, 50)
	o.add_theme_font_size_override("font_size", 20)
	o.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for it: String in items:
		o.add_item(it)
	grid.add_child(o)
	return o


func _title(key: String) -> Label:
	var l := _label(key, 21)
	l.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	return l


func _label(key: String, size: int) -> Label:
	var l := Label.new()
	l.text = key
	l.add_theme_font_size_override("font_size", size)
	return l


func _button(key: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = key
	b.custom_minimum_size = Vector2(220, 60)
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(cb)
	return b


# ------------------------------------------------------------------ starting

func config() -> Dictionary:
	var mods: Array = []
	for k: String in _mods:
		if (_mods[k] as Button).button_pressed and not (_mods[k] as Button).disabled:
			mods.append(k)
	return {
		"seed": int(_seed.text) if _seed.text.is_valid_int() else hash(_seed.text),
		"race": _races[_race_idx],
		"provinces": int(_size.value),
		"map_type": MAP_TYPES[_type][1],
		"continents": int(_continents.value),
		"ai_count": int(_ai.value),
		"ai_aggression": _aggression.selected,
		"difficulty": _difficulty.selected,
		"events": _events.selected,
		"neutral_growth": _growth.selected,
		"fog": _fog.button_pressed,
		"modifiers": mods,
		"scenario": _scenario,
		"pick_start": _pick_start.button_pressed,
		"gen": MapGenerator.VERSION,
	}


func _start() -> void:
	if _task >= 0:
		return
	_overlay.visible = true
	if _preview_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_preview_task)
		_preview_task = -1
	var cfg := config()
	_task = WorkerThreadPool.add_task(func() -> void: _result = Campaign.new_game(cfg), false, "generate world")


func _map_changed() -> void:
	_preview_dirty = 0.4


## Map preview: the generator on a worker thread, one pixel per cell (terrain colour, sea by depth, rivers).
static func preview_image(cfg: Dictionary) -> Image:
	var m := MapGenerator.generate(cfg)
	var img := Image.create_empty(m.width, m.height, false, Image.FORMAT_RGB8)
	var colors := {}
	for t: String in GameData.table("terrain"):
		if not t.begins_with("_"):
			colors[t] = Color(GameData.terrain(t)["color"])
	for y in m.height:
		for x in m.width:
			var i := y * m.width + x
			var p := m.cell[i]
			if p < 0:
				img.set_pixel(x, y, Color("#7cc8ea").lerp(Color("#2d5fae"), clampf(-m.elevation[i] * 2.2, 0.0, 1.0)))
			else:
				var c: Color = colors.get(m.terrain[p], Color.GREEN)
				var edge := m.cell_at(x + 1, y) != p or m.cell_at(x, y + 1) != p
				img.set_pixel(x, y, c.darkened(0.25) if edge and m.cell_at(x + 1, y) >= 0 and m.cell_at(x, y + 1) >= 0 else c)
	for r in m.rivers:
		for q in r:
			img.set_pixel(clampi(int(q.x), 0, m.width - 1), clampi(int(q.y), 0, m.height - 1), Color("#4f9be0"))
	return img


func _process(delta: float) -> void:
	if _preview_task >= 0 and WorkerThreadPool.is_task_completed(_preview_task):
		WorkerThreadPool.wait_for_task_completion(_preview_task)
		_preview_task = -1
		if _preview_img:
			_preview.texture = ImageTexture.create_from_image(_preview_img)
	if _preview_dirty >= 0.0:
		_preview_dirty -= delta
		if _preview_dirty < 0.0 and _preview_task < 0 and _task < 0:
			var cfg := config()
			_preview_task = WorkerThreadPool.add_task(func() -> void: _preview_img = preview_image(cfg), false, "map preview")
		elif _preview_dirty < 0.0:
			_preview_dirty = 0.1   # a preview is still being made: try again in a moment
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		GameState.campaign = _result
		GameState.start_new()
		GameState.save_campaign()
		get_tree().change_scene_to_file(Scenes.GAME)


func _exit_tree() -> void:
	if _preview_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_preview_task)
