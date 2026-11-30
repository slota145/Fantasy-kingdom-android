extends Node2D
## A naval battle: a NavalSim stepped on the main thread (a few dozen ships), drawn by NavalView.
## The player picks the fleet's stance (Bombard / Board / Ram / Escort) and casts spells; Auto hands both to
## the NavalAI. Test battles (main menu) pit two random races; campaign battles come from the map through
## GameState.pending_battle ({type: "naval", ...}, see _start_campaign_battle) and go back with the outcome.

const SPELLS: Array[StringName] = [&"fireball", &"heal", &"lightning", &"wind"]
const SPELL_KEYS := {&"fireball": "SPELL_FIREBALL", &"heal": "SPELL_REPAIR", &"lightning": "SPELL_LIGHTNING",
		&"wind": "SPELL_WIND"}
const STANCE_KEYS: PackedStringArray = ["NAVAL_STANCE_RANGE", "NAVAL_STANCE_BOARD", "NAVAL_STANCE_RAM",
		"NAVAL_STANCE_ESCORT"]
const RACES: PackedStringArray = ["light", "orcs", "undead", "wood_elves", "demons", "dwarves"]
const TEST_COLORS: Array[Color] = [Color(0.35, 0.6, 1.0), Color(1.0, 0.32, 0.3)]
const MAX_STEPS_PER_FRAME := 4

var sim: NavalSim
var view: NavalView
var campaign_mode: bool = false
var waiting: bool = true      # before the fight: pick a stance, then press Fight
var setup_data: Dictionary = {}

var _enemy_ai: NavalAI
var _player_ai: NavalAI       # Auto
var _acc: float = 0.0
var _speed: float = 1.0
var _selected_spell: StringName = &""
var _start_ships: PackedInt32Array = [0, 0]

# camera / touch
var _camera: Camera2D
var _touches: Dictionary = {}
var _tap_start: Vector2
var _tap_time: int = 0
var _tap_valid: bool = false
var _pinch_dist: float = 0.0

# HUD
var _hud: CanvasLayer
var _ours_label: Label
var _theirs_label: Label
var _terrain_label: Label
var _mana_bar: ProgressBar
var _wind: Control
var _hint: Label
var _fight_button: Button
var _stance_buttons: Array[Button] = []
var _spell_buttons: Dictionary = {}
var _auto_button: Button
var _speed_button: Button
var _result_panel: PanelContainer
var _result_label: Label


func _ready() -> void:
	_camera = Camera2D.new()
	add_child(_camera)
	_camera.make_current()
	view = NavalView.new()
	add_child(view)
	var pb: Dictionary = GameState.pending_battle
	campaign_mode = GameState.battle_mode == &"campaign" and pb.get("type", "") == "naval"
	_build_hud()
	Sound.level(&"sea_waves", 1.0)
	Sound.play(&"battle_horn")
	if campaign_mode:
		_start_campaign_battle()
	else:
		start_battle(_test_setup())


## Two random races: ours with a transport full of soldiers, theirs a little stronger in warships.
func _test_setup() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var a := RACES[rng.randi_range(0, RACES.size() - 1)]
	var b := RACES[rng.randi_range(0, RACES.size() - 1)]
	while b == a:
		b = RACES[rng.randi_range(0, RACES.size() - 1)]
	var kinds: Array[String] = ["open", "coast", "lake"]
	return {
		"seed": rng.randi(),
		"ships0": {"%s_transport_ship" % a: 1, "%s_warship_ship" % a: 3, "%s_flagship_ship" % a: 1},
		"ships1": {"%s_transport_ship" % b: 1, "%s_warship_ship" % b: 4, "%s_flagship_ship" % b: 1},
		"cargo0": 1400.0,
		"cargo1": 500.0,
		"terrain": kinds[rng.randi_range(0, 2)],
		"ai_level": 1,
		"colors": TEST_COLORS,
	}


## setup: seed, ships0/ships1 {kind name: n}, cargo0/cargo1 (power of the soldiers aboard), terrain
## (open/coast/lake), ai_level, colors [ours, theirs], mana0/mana1/regen (campaign: the kingdoms' mana),
## defender (the team that holds the sea on a draw).
func start_battle(setup: Dictionary) -> void:
	setup_data = setup
	var n := AutoBattle.count(setup["ships0"]) + AutoBattle.count(setup["ships1"])
	var terrain_kind := String(setup.get("terrain", "open"))
	var size := NavalSim.field_size(n, terrain_kind)
	sim = NavalSim.new(int(setup.get("seed", 1)), size.x, size.y, terrain_kind)
	sim.load_ship_types()
	sim.defender = int(setup.get("defender", 1))
	for t in 2:
		var ships := {}
		var given: Dictionary = setup["ships%d" % t]
		for k: String in given:
			var idx := sim.kind_index(k)
			if idx >= 0 and int(given[k]) > 0:
				ships[idx] = int(given[k])
		sim.setup_fleet(t, ships, float(setup.get("cargo%d" % t, 0.0)) * float(setup.get("boarding%d" % t, 1.0)),
				float(setup.get("hp_mult%d" % t, 1.0)))
		_start_ships[t] = sim.active_count(t)
	if setup.has("mana0"):
		sim.mana = PackedFloat32Array([float(setup["mana0"]), float(setup["mana1"])])
		sim.mana_max = maxf(float(setup["mana0"]), 1.0)
		sim.mana_regen = float(setup.get("regen", 0.0))
	sim.set_stance(0, NavalSim.STANCE_RANGE)
	_enemy_ai = NavalAI.new(1, int(setup.get("ai_level", 1)))
	_enemy_ai.think(sim)   # its stance shows from the start
	_player_ai = null
	var colors: Array[Color] = []
	for c: Variant in setup.get("colors", TEST_COLORS):
		colors.append(c as Color)
	view.setup(sim, colors)
	view.interp = 1.0
	_acc = 0.0
	waiting = true
	_selected_spell = &""
	_result_panel.visible = false
	_fit_camera()
	_terrain_label.text = tr("NAVAL_TERRAIN_" + terrain_kind.to_upper())
	_update_stance_buttons()
	_set_waiting(true)
	_refresh_hud()


## A naval battle sent from the campaign map. pending_battle: {type: "naval", attacker_ships, defender_ships,
## attacker_cargo, defender_cargo (soldier power), attacker_faction, defender_faction, player_defends,
## terrain, seed}. The player is team 0.
func _start_campaign_battle() -> void:
	var pb: Dictionary = GameState.pending_battle
	var c: Campaign = GameState.campaign
	var defends: bool = pb.get("player_defends", false)
	var me := "defender" if defends else "attacker"
	var them := "attacker" if defends else "defender"
	var enemy_f: int = pb[them + "_faction"]
	start_battle({
		"seed": int(pb.get("seed", 1)),
		"ships0": pb[me + "_ships"],
		"ships1": pb[them + "_ships"],
		"cargo0": float(pb.get(me + "_cargo", 0.0)),
		"cargo1": float(pb.get(them + "_cargo", 0.0)),
		"boarding0": c.research.boarding(0),
		"boarding1": c.research.boarding(enemy_f),
		"hp_mult0": c.research.naval_hp(0),
		"hp_mult1": c.research.naval_hp(enemy_f),
		"terrain": String(pb.get("terrain", "open")),
		"ai_level": int(c.config.get("difficulty", 1)),
		"colors": [Color(c.factions[0]["color"]), Color(c.factions[enemy_f]["color"])],
		"mana0": float(c.player()["res"]["mana"]),
		"mana1": float(c.factions[enemy_f]["res"]["mana"]),
		"regen": 0.0,
		"defender": 0 if defends else 1,
	})


## Back to the map with the outcome (GameState.battle_outcome, read by the map): retreating = a lost battle
## for the attacker (the fleet escapes with what is left) or the defender.
func _back_to_map(retreat: bool) -> void:
	var defends: bool = GameState.pending_battle.get("player_defends", false)
	var we_won := sim.winner == 0 and not retreat
	GameState.battle_outcome = {
		"type": "naval",
		"attacker_won": we_won != defends,
		"retreat": retreat,
		"ours_left": sim.ships_left(0),
		"theirs_left": sim.ships_left(1),
		"ours_taken": sim.ships_taken(0),
		"theirs_taken": sim.ships_taken(1),
		"ours_cargo": sim.cargo_left(0),
		"theirs_cargo": sim.cargo_left(1),
		"mana0": sim.mana[0],
		"mana1": sim.mana[1],
	}
	get_tree().change_scene_to_file(Scenes.GAME)


func _fit_camera() -> void:
	var screen := get_viewport_rect().size
	_camera.position = Vector2(sim.width, sim.height) * 0.5
	var z := minf(screen.x / sim.width, screen.y / sim.height) * 1.25
	_camera.zoom = Vector2.ONE * z


func _process(delta: float) -> void:
	if sim == null:
		return
	if waiting or sim.is_over():
		view.interp = 1.0
		if sim.is_over() and not _result_panel.visible:
			_show_result()
		return
	_acc += delta * _speed
	var steps := 0
	while _acc >= NavalSim.TICK and steps < MAX_STEPS_PER_FRAME and not sim.is_over():
		_enemy_ai.think(sim)
		if _player_ai != null:
			_player_ai.think(sim)
		sim.step()
		view.add_effects(sim.fx_events)
		_naval_sounds()
		sim.fx_events.clear()
		_acc -= NavalSim.TICK
		steps += 1
	if steps == MAX_STEPS_PER_FRAME:
		_acc = minf(_acc, NavalSim.TICK)
	view.interp = clampf(_acc / NavalSim.TICK, 0.0, 1.0)
	_refresh_hud()
	if _player_ai != null:
		_update_stance_buttons()


## Sounds of one step: rams, sinkings, boardings; shots hitting count as volleys.
func _naval_sounds() -> void:
	var hits := 0
	for e: Dictionary in sim.fx_events:
		if e.get("spell", &"") == &"impact":
			hits += 1
	Sound.cues(AudioMix.battle_cues(sim.fx_events, 0, hits))


func _cast(spell: StringName, world: Vector2) -> void:
	if sim.cast(spell, world, 0):
		view.add_effects(sim.fx_events)
		Sound.play(&"spell_cast")
		sim.fx_events.clear()
	_refresh_hud()


# ------------------------------------------------------------------ input (touch first, mouse emulates touch)

func _unhandled_input(event: InputEvent) -> void:
	if sim == null:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
			if _touches.size() == 1:
				_tap_start = t.position
				_tap_time = Time.get_ticks_msec()
				_tap_valid = true
			else:
				_tap_valid = false
				_pinch_dist = _touch_distance()
		else:
			_touches.erase(t.index)
			if _tap_valid and _touches.is_empty() and t.position.distance_to(_tap_start) < 14.0 \
					and Time.get_ticks_msec() - _tap_time < 400:
				_on_tap(t.position)
			_tap_valid = false
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() == 1:
			if d.position.distance_to(_tap_start) >= 14.0:
				_tap_valid = false
			_camera.position -= d.relative / _camera.zoom
		elif _touches.size() == 2:
			var dist := _touch_distance()
			if _pinch_dist > 0.0:
				_zoom_by(dist / _pinch_dist)
			_pinch_dist = dist
		_clamp_camera()
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1.1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(1.0 / 1.1)
	elif event is InputEventMagnifyGesture:
		_zoom_by((event as InputEventMagnifyGesture).factor)
	elif event is InputEventPanGesture:
		_camera.position += (event as InputEventPanGesture).delta * 8.0 / _camera.zoom
		_clamp_camera()


func _touch_distance() -> float:
	var pts := _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1]) if pts.size() >= 2 else 0.0


func _zoom_by(factor: float) -> void:
	var z := clampf(_camera.zoom.x * factor, 0.2, 2.5)
	_camera.zoom = Vector2(z, z)
	_clamp_camera()


func _clamp_camera() -> void:
	_camera.position = _camera.position.clamp(Vector2.ZERO, Vector2(sim.width, sim.height))


func _on_tap(screen_pos: Vector2) -> void:
	if waiting or sim.is_over() or _selected_spell == &"":
		return
	var world := get_canvas_transform().affine_inverse() * screen_pos
	_cast(_selected_spell, world)
	_select_spell(&"")


# ------------------------------------------------------------------ HUD

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_hud.add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 20)
	column.add_child(top)
	top.add_child(_button("BATTLE_RETREAT" if campaign_mode else "MENU_BACK", func() -> void:
		if campaign_mode:
			_back_to_map(true)
		else:
			get_tree().change_scene_to_file(Scenes.MAIN_MENU)))
	_ours_label = _label(22)
	_ours_label.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
	top.add_child(_ours_label)
	_theirs_label = _label(22)
	_theirs_label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.55))
	top.add_child(_theirs_label)
	_mana_bar = ProgressBar.new()
	_mana_bar.custom_minimum_size = Vector2(180, 26)
	_mana_bar.show_percentage = false
	_mana_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mana_bar.add_theme_stylebox_override("fill", UiTheme.bar_fill("blue"))
	top.add_child(_mana_bar)
	_terrain_label = _label(20)
	_terrain_label.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	top.add_child(_terrain_label)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_wind = Control.new()   # the wind: an arrow in a ring, labelled
	_wind.custom_minimum_size = Vector2(64, 64)
	_wind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wind.draw.connect(_draw_wind)
	top.add_child(_wind)

	# the middle: spells on the right edge (thumb reach), the hint and Fight in the centre
	var middle := HBoxContainer.new()
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(middle)
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(centre)
	var mid_box := VBoxContainer.new()
	mid_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_box.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_box.add_theme_constant_override("separation", 14)
	centre.add_child(mid_box)
	_hint = _label(22)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(620, 0)
	_hint.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.2))
	_hint.add_theme_constant_override("outline_size", 6)
	mid_box.add_child(_hint)
	_fight_button = _button("DEPLOY_FIGHT", func() -> void: _set_waiting(false))
	_fight_button.custom_minimum_size = Vector2(260, 72)
	_fight_button.add_theme_font_size_override("font_size", 28)
	_fight_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mid_box.add_child(_fight_button)
	var spells := VBoxContainer.new()
	spells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spells.alignment = BoxContainer.ALIGNMENT_CENTER
	spells.add_theme_constant_override("separation", 10)
	middle.add_child(spells)
	for spell in SPELLS:
		var b := _button(SPELL_KEYS[spell], _on_spell.bind(spell))
		b.toggle_mode = spell != &"wind"
		b.custom_minimum_size = Vector2(200, 64)
		_spell_buttons[spell] = b
		spells.add_child(b)

	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 12)
	column.add_child(bottom)
	for s in STANCE_KEYS.size():
		var b := _button(STANCE_KEYS[s], _on_stance.bind(s))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(170, 72)
		_stance_buttons.append(b)
		bottom.add_child(b)
	_auto_button = _button("", func() -> void: _set_auto(_player_ai == null))
	_auto_button.toggle_mode = true
	_auto_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_auto_button.custom_minimum_size = Vector2(160, 72)
	bottom.add_child(_auto_button)
	_speed_button = _button("", _cycle_speed)
	_speed_button.custom_minimum_size = Vector2(140, 72)
	bottom.add_child(_speed_button)
	_set_auto(false)

	var result_box := CenterContainer.new()
	result_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(result_box)
	_result_panel = PanelContainer.new()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	_result_panel.add_child(vb)
	_result_label = _label(30)
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_label.custom_minimum_size = Vector2(560, 0)
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_result_label)
	if campaign_mode:
		vb.add_child(_button("BATTLE_TO_MAP", func() -> void: _back_to_map(false)))
	else:
		vb.add_child(_button("BATTLE_RESTART", func() -> void: start_battle(_test_setup())))
	_result_panel.visible = false
	result_box.add_child(_result_panel)


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _button(key: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = key
	b.custom_minimum_size = Vector2(140, 56)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(on_press)
	return b


func _set_waiting(on: bool) -> void:
	waiting = on
	_fight_button.visible = on
	_hint.visible = on
	_show_stance_hint()


func _show_stance_hint() -> void:
	_hint.text = tr("NAVAL_PICK_STANCE") + "\n" + tr(STANCE_KEYS[sim.stance[0]] + "_HINT") if sim != null else ""


func _on_stance(s: int) -> void:
	_set_auto(false)
	sim.set_stance(0, s)
	_update_stance_buttons()
	if waiting:
		_show_stance_hint()


func _update_stance_buttons() -> void:
	for s in _stance_buttons.size():
		_stance_buttons[s].set_pressed_no_signal(sim != null and sim.stance[0] == s)


func _set_auto(on: bool) -> void:
	_player_ai = NavalAI.new(0, 2) if on else null
	if on and sim != null:
		sim.set_stance(0, NavalAI.choose_stance(sim, 0, 2))
		_player_ai.stance = sim.stance[0]
		_update_stance_buttons()
	_auto_button.text = tr("BATTLE_AUTO_ON" if on else "BATTLE_AUTO_OFF")
	_auto_button.set_pressed_no_signal(on)


func _on_spell(spell: StringName) -> void:
	if spell == &"wind":   # no target: the wind turns at once
		if not waiting:
			_cast(spell, _camera.position)
		return
	_select_spell(spell)


func _select_spell(spell: StringName) -> void:
	_selected_spell = &"" if _selected_spell == spell else spell
	for s: StringName in _spell_buttons:
		(_spell_buttons[s] as Button).set_pressed_no_signal(s == _selected_spell)


func _cycle_speed() -> void:
	_speed = {1.0: 2.0, 2.0: 4.0, 4.0: 1.0}[_speed]
	_refresh_hud()


func _refresh_hud() -> void:
	_ours_label.text = tr("NAVAL_OURS") % sim.active_count(0)
	_theirs_label.text = tr("NAVAL_ENEMY") % sim.active_count(1)
	_mana_bar.max_value = sim.mana_max
	_mana_bar.value = sim.mana[0]
	_speed_button.text = tr("BATTLE_SPEED") % ("%dx" % int(_speed))
	var spells: Dictionary = sim.cfg.get("spells", {})
	for s: StringName in _spell_buttons:
		(_spell_buttons[s] as Button).disabled = waiting or sim.mana[0] < float(spells[String(s)]["cost"])
	_wind.queue_redraw()


func _draw_wind() -> void:
	if sim == null:
		return
	var c := _wind.size * 0.5
	var w := sim.wind()
	_wind.draw_circle(c, 28.0, Color(0.05, 0.1, 0.25, 0.55))
	_wind.draw_arc(c, 28.0, 0, TAU, 32, Color(1, 1, 1, 0.6), 2.0)
	var d := Vector2.from_angle(w.x)
	var len := 10.0 + 40.0 * w.y
	var tip := c + d * len * 0.5
	var col := Color(1.0, 0.95, 0.6) if sim.wind_spell_t > 0.0 else Color.WHITE
	_wind.draw_line(c - d * len * 0.5, tip, col, 4.0)
	_wind.draw_colored_polygon(PackedVector2Array([tip + d * 8.0, tip + d.orthogonal() * 7.0, tip - d.orthogonal() * 7.0]), col)
	var font := ThemeDB.fallback_font
	_wind.draw_string(font, Vector2(0, _wind.size.y + 14), tr("NAVAL_WIND"), HORIZONTAL_ALIGNMENT_CENTER, _wind.size.x, 16)


func _show_result() -> void:
	var lost := [0, 0]
	for i in sim.count:
		if sim.alive[i] == 0 or sim.team[i] != sim.orig_team[i]:
			lost[sim.orig_team[i]] += 1
	var head := tr(["BATTLE_VICTORY", "BATTLE_DEFEAT", "BATTLE_DRAW"][clampi(sim.winner, 0, 2)])
	if sim.winner == 0 or sim.winner == 1:
		Sound.music(&"victory" if sim.winner == 0 else &"defeat")
	_result_label.text = head + "\n" + tr("NAVAL_RESULT") % [lost[0], lost[1], AutoBattle.count(sim.ships_taken(0))]
	_result_panel.visible = true
	_refresh_hud()
