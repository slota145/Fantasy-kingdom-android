extends Control
## New game setup: race, map size and type, opponents, random events, fog of war, modifiers, seed.
## The world is generated on a worker thread while a "generating" overlay shows.

## The biggest size is bounded by phone GPUs: the smooth province texture (map width x 4 px) must stay under 4096 px
## even on islands maps (most sea). 550 provinces on islands = 4044 px.
const SIZES := [["SETUP_SIZE_SMALL", 30], ["SETUP_SIZE_MEDIUM", 60], ["SETUP_SIZE_LARGE", 100], ["SETUP_SIZE_HUGE", 160],
		["SETUP_SIZE_GIANT", 250], ["SETUP_SIZE_COLOSSAL", 400], ["SETUP_SIZE_EPIC", 550]]
const MAP_TYPES := [["SETUP_TYPE_CONTINENTS", "continents"], ["SETUP_TYPE_PANGAEA", "pangaea"], ["SETUP_TYPE_ISLANDS", "islands"]]
const LEVELS_AGGRESSION := ["SETUP_AGGRESSION_0", "SETUP_AGGRESSION_1", "SETUP_AGGRESSION_2"]
const LEVELS_DIFFICULTY := ["SETUP_DIFFICULTY_0", "SETUP_DIFFICULTY_1", "SETUP_DIFFICULTY_2"]
const LEVELS_EVENTS := ["SETUP_EVENTS_0", "SETUP_EVENTS_1", "SETUP_EVENTS_2", "SETUP_EVENTS_3"]

var _race_idx := 0   # index into _races; picked by tapping a castle
var _race_tiles: Array[Button] = []
var _perks: VBoxContainer   # the chosen race's perks (data/perks.json)
var _size: OptionButton
var _type: OptionButton
var _continents: OptionButton
var _continents_row: Control
var _ai: OptionButton
var _aggression: OptionButton
var _difficulty: OptionButton
var _events: OptionButton
var _growth: OptionButton
var _fog: CheckButton
var _seed: LineEdit
var _mods: Dictionary = {}
var _races: Array[String] = []
var _overlay: Control
var _task: int = -1
var _result: Campaign
var _preview: TextureRect
var _preview_task: int = -1
var _preview_img: Image
var _preview_dirty := 0.0   # seconds until a new preview starts (debounce); < 0 = nothing pending


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.168627, 0.129412, 0.25098)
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
	var title := _label("SETUP_TITLE", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	scroll.add_child(body)
	body.add_child(_race_row())
	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 40)
	body.add_child(columns)

	var left := GridContainer.new()
	left.columns = 2
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("h_separation", 16)
	left.add_theme_constant_override("v_separation", 8)
	columns.add_child(left)
	_size = _option(left, "SETUP_SIZE", SIZES.map(func(s: Array) -> String: return tr(s[0]) % s[1]))
	_size.select(1)
	_type = _option(left, "SETUP_TYPE", MAP_TYPES.map(func(t: Array) -> String: return tr(t[0])))
	_type.item_selected.connect(func(_i: int) -> void: _refresh())
	_size.item_selected.connect(func(_i: int) -> void: _map_changed())
	_type.item_selected.connect(func(_i: int) -> void: _map_changed())
	_continents = _option(left, "SETUP_CONTINENTS", ["2", "3", "4", "5"])
	_continents.select(1)
	_continents.item_selected.connect(func(_i: int) -> void: _map_changed())
	_continents_row = left.get_child(left.get_child_count() - 2)
	_ai = _option(left, "SETUP_AI_COUNT", range(1, Campaign.MAX_AI + 1).map(func(i: int) -> String: return str(i)))
	_ai.select(2)
	_aggression = _option(left, "SETUP_AGGRESSION", LEVELS_AGGRESSION.map(func(k: String) -> String: return tr(k)))
	_aggression.select(1)
	_difficulty = _option(left, "SETUP_DIFFICULTY", LEVELS_DIFFICULTY.map(func(k: String) -> String: return tr(k)))
	_difficulty.select(1)
	_events = _option(left, "SETUP_EVENTS", LEVELS_EVENTS.map(func(k: String) -> String: return tr(k)))
	_events.select(CampaignEvents.DEFAULT_FREQUENCY)
	_growth = _option(left, "NG_GROWTH", (GameData.table("campaign")["growth"] as Array).map(
			func(g: Dictionary) -> String: return tr(g["name_key"])))
	_growth.select(int(GameData.table("campaign")["growth_default"]))
	left.add_child(_label("SETUP_FOG", 22))
	_fog = CheckButton.new()
	_fog.button_pressed = true
	left.add_child(_fog)
	left.add_child(_label("SETUP_SEED", 22))
	var seed_row := HBoxContainer.new()
	_seed = LineEdit.new()
	_seed.custom_minimum_size = Vector2(170, 52)
	_seed.add_theme_font_size_override("font_size", 22)
	_seed.text = str(randi() % 1000000)
	_seed.text_changed.connect(func(_t: String) -> void: _map_changed())
	seed_row.add_child(_seed)
	var dice := _button("SETUP_RANDOM", func() -> void:
		_seed.text = str(randi() % 1000000)
		_map_changed())
	dice.custom_minimum_size = Vector2(120, 52)
	seed_row.add_child(dice)
	left.add_child(seed_row)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	columns.add_child(right)
	right.add_child(_label("SETUP_PERKS", 24))
	_perks = VBoxContainer.new()
	right.add_child(_perks)
	_show_perks()
	right.add_child(_label("SETUP_PREVIEW", 24))
	_preview = TextureRect.new()   # the map these settings make, regenerated live
	_preview.custom_minimum_size = Vector2(480, 270)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_preview)
	right.add_child(_label("SETUP_MODIFIERS", 24))
	var mods := GameData.table("modifiers")
	for key: String in mods:
		var cb := CheckBox.new()
		cb.text = mods[key]["name_key"]
		cb.add_theme_font_size_override("font_size", 22)
		right.add_child(cb)
		var desc := _label(mods[key]["desc_key"], 17)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(420, 0)
		desc.add_theme_color_override("font_color", Color(0.78, 0.78, 0.88))
		right.add_child(desc)
		_mods[key] = cb

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	root.add_child(buttons)
	buttons.add_child(_button("MENU_BACK", func() -> void: get_tree().change_scene_to_file(Scenes.MAIN_MENU)))
	var start := _button("SETUP_START", _start)
	start.custom_minimum_size = Vector2(300, 64)
	buttons.add_child(start)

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
	_refresh()
	_map_changed()


## The races as a row of their capitals (castle art in the race's colour) with the name under each;
## tapping a castle picks the race.
func _race_row() -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	var races := GameData.table("races")
	for key: String in races:
		var r: Dictionary = races[key]
		var i := _races.size()
		_races.append(key)
		var name := tr(r["name_key"]) if r["enabled"] else tr("SETUP_COMING_SOON") % tr(r["name_key"])
		var art := TextureRect.new()
		art.texture = KilnFrames.first_frame(KilnFrames.town_base(key, true))[0]
		art.material = KilnFrames.team_material(Color(String(r.get("color", "#3f6fe0"))))
		var b := UiKit.action_button("", name, func() -> void:
			_race_idx = i
			_mark_race()
			_show_perks(), Vector2(188, 200), art.texture)
		(b.get_child(0).get_child(0) as TextureRect).material = art.material
		(b.get_child(0).get_child(1) as Label).add_theme_font_size_override("font_size", 17)
		art.free()
		b.disabled = not r["enabled"]
		b.toggle_mode = true
		row.add_child(b)
		_race_tiles.append(b)
	_mark_race()
	return row


func _mark_race() -> void:
	for i in _race_tiles.size():
		var b := _race_tiles[i]
		b.set_pressed_no_signal(i == _race_idx)
		var sel := i == _race_idx
		b.add_theme_stylebox_override("normal", UiKit.tile_style(UiKit.GOLD_BORDER if sel else UiKit.TILE_BORDER,
				UiKit.TILE_BG.lightened(0.18) if sel else UiKit.TILE_BG))
		b.queue_redraw()


func _option(grid: GridContainer, key: String, items: Array) -> OptionButton:
	grid.add_child(_label(key, 22))
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(300, 52)
	o.add_theme_font_size_override("font_size", 22)
	o.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for it: String in items:
		o.add_item(it)
	grid.add_child(o)
	return o


func _label(key: String, size: int) -> Label:
	var l := Label.new()
	l.text = key
	l.add_theme_font_size_override("font_size", size)
	return l


func _button(key: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = key
	b.custom_minimum_size = Vector2(220, 64)
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(cb)
	return b


## Each perk of the chosen race: its name (with "map" / "battle") and what it does.
func _show_perks() -> void:
	for ch in _perks.get_children():
		ch.queue_free()
	for k: String in GameData.table("races")[_races[_race_idx]].get("perks", []):
		var p := GameData.perk(k)
		var head := _label(tr("PERK_LINE") % [tr(p["name_key"]), tr("PERK_TYPE_" + String(p["type"]).to_upper())], 20)
		head.add_theme_color_override("font_color", Color(1.0, 0.86, 0.5))
		_perks.add_child(head)
		var desc := _label(p["desc_key"], 17)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(420, 0)
		desc.add_theme_color_override("font_color", Color(0.78, 0.78, 0.88))
		_perks.add_child(desc)


func _refresh() -> void:
	var is_cont: bool = MAP_TYPES[_type.selected][1] == "continents"
	_continents.visible = is_cont
	_continents_row.visible = is_cont


func config() -> Dictionary:
	var mods: Array = []
	for k: String in _mods:
		if (_mods[k] as CheckBox).button_pressed:
			mods.append(k)
	return {
		"seed": int(_seed.text) if _seed.text.is_valid_int() else hash(_seed.text),
		"race": _races[_race_idx],
		"provinces": SIZES[_size.selected][1],
		"map_type": MAP_TYPES[_type.selected][1],
		"continents": _continents.selected + 2,
		"ai_count": _ai.selected + 1,
		"ai_aggression": _aggression.selected,
		"difficulty": _difficulty.selected,
		"events": _events.selected,
		"neutral_growth": _growth.selected,
		"fog": _fog.button_pressed,
		"modifiers": mods,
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
	_preview_dirty = 0.25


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
