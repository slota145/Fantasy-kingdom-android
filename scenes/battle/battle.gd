extends Node2D
## Battle prototype: a BattleSim stepped on a worker thread, drawn by BattleView, with spells cast by
## tapping, camera drag/pinch, and a benchmark mode that raises the unit count until the frame rate drops.
## GameState.battle_mode: &"play" (test battle), &"benchmark", or &"campaign" (GameState.pending_battle from
## the map: the armies' real units, the kingdom's mana for spells; the outcome goes back to the map).

const UNITS_JSON := "res://data/units.json"
const BENCH_SIZES: PackedInt32Array = [200, 400, 800, 1200, 1600, 2000, 2400, 3200, 4000, 5000]
const BENCH_WARMUP := 4.0   # armies 260 px apart need ~3 s to clash: measure the fight, not the march
const BENCH_MEASURE := 4.0
const PLAY_SIZES: PackedInt32Array = [100, 300, 600, 1000, 2000]
const SMOOTH_FPS := 50.0
const PLAYABLE_FPS := 30.0
# test battles and the benchmark: Kingdom of Light vs Orcs in these proportions
const TEST_ARMY_LIGHT := {"peasant": 0.25, "archer": 0.2, "knight": 0.25, "cavalry": 0.1, "priest": 0.05,
		"griffin_rider": 0.08, "angel": 0.07}
const TEST_ARMY_ORCS := {"goblin": 0.3, "orc_warrior": 0.3, "axe_thrower": 0.2, "shaman": 0.05, "wolf_rider": 0.1,
		"troll": 0.05}
const SPELL_KEYS := {&"fireball": "SPELL_FIREBALL", &"heal": "SPELL_HEAL", &"lightning": "SPELL_LIGHTNING"}

var sim: BattleSim
var data: BattleRenderData
var view: BattleView
var benchmark: bool = false
var campaign_mode: bool = false

var _task: int = -1
var _acc: float = 0.0
var _speed: float = 1.0
var _mutex := Mutex.new()
var _pending_casts: Array[Dictionary] = []
var _fx_out: Array[Dictionary] = []
var _work_ms: float = 0.0
var _selected_spell: StringName = &""
var _play_size_index: int = 2

# camera / touch
var _camera: Camera2D
var _touches: Dictionary = {}
var _tap_start: Vector2
var _tap_time: int = 0
var _tap_valid: bool = false
var _pinch_dist: float = 0.0

# HUD
var _hud: CanvasLayer
var _allies_label: Label
var _enemies_label: Label
var _mana_bar: ProgressBar
var _perf_label: Label
var _spell_buttons: Dictionary = {}
var _speed_button: Button
var _size_button: Button
var _result_panel: PanelContainer
var _result_label: Label
var _bench_panel: PanelContainer
var _bench_grid: GridContainer
var _bench_device: Label
var _bench_status: Label
var _bench_buttons: HBoxContainer
var _bench_loading: bool = false
var _ground: ColorRect

# benchmark state
var _bench_stage: int = -1
var _bench_t: float = 0.0
var _bench_frames: int = 0
var _bench_time: float = 0.0
var _bench_worst: float = 0.0
var _bench_work_sum: float = 0.0
var _bench_work_max: float = 0.0
var _bench_ticks: int = 0
var _bench_rows: Array[Dictionary] = []


func _ready() -> void:
	benchmark = GameState.battle_mode == &"benchmark" or OS.get_cmdline_user_args().has("--benchmark")
	campaign_mode = GameState.battle_mode == &"campaign" and not GameState.pending_battle.is_empty()
	_ground = ColorRect.new()
	_ground.color = Color(0.45, 0.68, 0.36)
	_ground.material = _ground_material()
	add_child(_ground)
	_camera = Camera2D.new()
	add_child(_camera)
	_build_hud()
	if benchmark:
		_next_bench_stage()
	elif campaign_mode:
		_start_campaign_battle()
	else:
		start_battle(PLAY_SIZES[_play_size_index], 420.0)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# ------------------------------------------------------------------ battle lifecycle

## setup (optional, campaign): comp0/comp1 = {unit name: count}, hp_mult1, mana0, mana1, regen, ground (Color).
func start_battle(total: int, gap: float, setup: Dictionary = {}) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	var w := clampf(sqrt(float(total)) * 70.0 + 900.0, 1600.0, 5200.0)
	var h := w * 0.55
	sim = BattleSim.new(randi(), w, h)
	sim.load_unit_types(UNITS_JSON)
	var per_side := total / 2
	var comp0 := _mix(per_side, TEST_ARMY_LIGHT)
	var comp1 := _mix(per_side, TEST_ARMY_ORCS)
	if setup.has("comp0"):
		comp0 = _by_index(setup["comp0"])
		comp1 = _by_index(setup["comp1"])
		sim.hp_mult[0] = float(setup.get("hp_mult0", 1.0))
		sim.hp_mult[1] = float(setup.get("hp_mult1", 1.0))
		sim.mana[0] = float(setup.get("mana0", 0.0))
		sim.mana[1] = float(setup.get("mana1", 0.0))
		sim.mana_regen = float(setup.get("regen", 0.0))
		sim.mana_max = maxf(maxf(sim.mana[0], sim.mana[1]), 1.0)
	_ground.material.set_shader_parameter("ground", setup.get("ground", Color(0.45, 0.68, 0.36)))
	sim.spawn_army(0, comp0, Vector2(w * 0.5 - gap * 0.5, h * 0.5))
	sim.spawn_army(1, comp1, Vector2(w * 0.5 + gap * 0.5, h * 0.5))
	data = BattleRenderData.new()
	if view != null:
		view.queue_free()
	view = BattleView.new()
	add_child(view)
	var paths: PackedStringArray = []
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(UNITS_JSON))
	for k in sim.kind_names:
		paths.append(d[k]["sheet"])
	view.setup(sim, paths, data)
	data.build(sim)
	view.upload(data)
	_ground.position = Vector2.ZERO
	_ground.size = Vector2(w, h)
	_pending_casts.clear()
	_acc = 0.0
	_result_panel.visible = false
	_fit_camera(benchmark)
	_refresh_hud()


func _mix(total: int, shares: Dictionary) -> Dictionary:
	var units := {}
	var left := total
	var keys := shares.keys()
	for i in keys.size():
		var n: int = left if i == keys.size() - 1 else int(round(total * float(shares[keys[i]])))
		n = mini(n, left)
		units[keys[i]] = n
		left -= n
	return _by_index(units)


func _by_index(units: Dictionary) -> Dictionary:
	var out := {}
	for k: String in units:
		var i := sim.kind_index(k)
		if i >= 0 and int(units[k]) > 0:
			out[i] = int(units[k])
	return out


## A battle sent from the campaign map (GameState.pending_battle).
func _start_campaign_battle() -> void:
	var pb: Dictionary = GameState.pending_battle
	var c: Campaign = GameState.campaign
	var total := AutoBattle.count(pb["attacker"]) + AutoBattle.count(pb["defender"])
	var def_f: int = pb["defender_faction"]
	var defends: bool = pb.get("player_defends", false)
	# the player is always team 0 (left, blue); defending, they hold the walls and face the attacker's mana
	var enemy_f: int = pb["attacker_faction"] if defends else def_f
	start_battle(total, 360.0, {
		"comp0": pb["defender"] if defends else pb["attacker"],
		"comp1": pb["attacker"] if defends else pb["defender"],
		"hp_mult0": 1.0 + float(pb.get("defense", 0.0)) if defends else 1.0,
		"hp_mult1": 1.0 if defends else 1.0 + float(pb.get("defense", 0.0)),
		"mana0": float(c.player()["res"]["mana"]),
		"mana1": float(c.factions[enemy_f]["res"]["mana"]) if enemy_f >= 0 else 0.0,
		"regen": 0.0,
		"ground": Color(GameData.terrain(c.map.terrain[pb["province"]]).get("color", "#8cc65a")),
	})


## Ends a campaign battle (won, lost or retreated) and returns to the map with the outcome.
func _back_to_map(retreat: bool) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	var defends: bool = GameState.pending_battle.get("player_defends", false)
	if defends:   # the player held team 0 as the defender; retreating saves the survivors
		GameState.battle_outcome = {
			"attacker_won": sim.winner == 1 or retreat,
			"attacker_left": sim.survivors(1),
			"defender_left": sim.survivors(0),
			"defender_escape": retreat,
			"mana0": sim.mana[0],
			"mana1": sim.mana[1],
		}
	else:
		GameState.battle_outcome = {
			"attacker_won": sim.winner == 0 and not retreat,
			"attacker_left": sim.survivors(0),
			"defender_left": sim.survivors(1),
			"mana0": sim.mana[0],
			"mana1": sim.mana[1],
		}
	get_tree().change_scene_to_file(Scenes.GAME)


func _fit_camera(whole_field: bool) -> void:
	var screen := get_viewport_rect().size
	_camera.position = Vector2(sim.width, sim.height) * 0.5
	if whole_field:
		var z := minf(screen.x / sim.width, screen.y / sim.height)
		_camera.zoom = Vector2.ONE * z
	else:
		_camera.zoom = Vector2.ONE


func _process(delta: float) -> void:
	if sim == null:
		return
	_acc += delta * _speed
	if _acc >= BattleSim.TICK and not _bench_loading:
		if _task >= 0 and not WorkerThreadPool.is_task_completed(_task):
			# the worker is late: never block the main thread — screen, camera and buttons stay smooth,
			# only the battle runs in slow motion until the step is ready
			_acc = BattleSim.TICK
		else:
			if _task >= 0:
				WorkerThreadPool.wait_for_task_completion(_task)   # already finished: returns at once
				_task = -1
				view.upload(data)
				view.add_effects(_fx_out)
				_fx_out = []
				_refresh_hud()
				if benchmark and _bench_t >= BENCH_WARMUP:
					_bench_ticks += 1
					_bench_work_sum += _work_ms
					_bench_work_max = maxf(_bench_work_max, _work_ms)
			_acc = minf(_acc - BattleSim.TICK, BattleSim.TICK)
			if not sim.is_over():
				_task = WorkerThreadPool.add_task(_work, false, "battle step")
			elif not benchmark and not _result_panel.visible:
				_show_result()
	view.set_interp(clampf(_acc / BattleSim.TICK, 0.0, 1.0))
	if benchmark:
		_bench_process(delta)


## Worker thread: casts, one step, render buffers. Touches only sim/data (the main thread never reads them while it runs).
func _work() -> void:
	var t0 := Time.get_ticks_usec()
	_mutex.lock()
	var casts := _pending_casts
	_pending_casts = []
	_mutex.unlock()
	for c in casts:
		sim.cast(c["spell"], c["pos"], c["team"])
	if sim.ticks % 120 == 60:
		_enemy_cast()
	sim.step()
	data.build(sim)
	_fx_out = sim.fx_events
	sim.fx_events = []
	_work_ms = (Time.get_ticks_usec() - t0) / 1000.0


## The enemy casts a fireball on a random player unit when it has the mana (simple AI for the prototype).
func _enemy_cast() -> void:
	if sim.mana[1] < BattleSim.SPELLS[&"fireball"]["cost"] or sim.alive_count[0] == 0:
		return
	for tries in 8:
		var i := sim.rng.randi_range(0, sim.count - 1)
		if sim.alive[i] == 1 and sim.team[i] == 0:
			sim.cast(&"fireball", Vector2(sim.px[i], sim.py[i]), 1)
			return


func _queue_cast(spell: StringName, world_pos: Vector2) -> void:
	_mutex.lock()
	_pending_casts.append({"spell": spell, "pos": world_pos, "team": 0})
	_mutex.unlock()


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
	var z := clampf(_camera.zoom.x * factor, 0.25, 3.0)
	_camera.zoom = Vector2(z, z)
	_clamp_camera()


func _clamp_camera() -> void:
	_camera.position = _camera.position.clamp(Vector2.ZERO, Vector2(sim.width, sim.height))


func _on_tap(screen_pos: Vector2) -> void:
	if _selected_spell == &"" or benchmark or sim.is_over():
		return
	var world := get_canvas_transform().affine_inverse() * screen_pos
	_queue_cast(_selected_spell, world)
	_select_spell(&"")


# ------------------------------------------------------------------ HUD

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	# layout: full-screen margin → top bar, flexible gap, bottom bar; containers let touches through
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
	top.add_theme_constant_override("separation", 24)
	column.add_child(top)
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)
	var back := _button("BATTLE_RETREAT" if campaign_mode else "MENU_BACK", func() -> void:
		if campaign_mode:
			_back_to_map(true)
		else:
			get_tree().change_scene_to_file(Scenes.MAIN_MENU))
	top.add_child(back)
	_allies_label = _label(24)
	_allies_label.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
	top.add_child(_allies_label)
	_enemies_label = _label(24)
	_enemies_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	top.add_child(_enemies_label)
	_mana_bar = ProgressBar.new()
	_mana_bar.custom_minimum_size = Vector2(220, 28)
	_mana_bar.max_value = BattleSim.MANA_MAX   # campaign battles: set to the kingdom's mana in _refresh_hud
	_mana_bar.show_percentage = false
	_mana_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var mana_fill := StyleBoxFlat.new()
	mana_fill.bg_color = Color(0.35, 0.55, 1.0)
	_mana_bar.add_theme_stylebox_override("fill", mana_fill)
	top.add_child(_mana_bar)
	_perf_label = _label(18)
	top.add_child(_perf_label)

	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 16)
	column.add_child(bottom)
	for spell: StringName in SPELL_KEYS:
		var b := _button(SPELL_KEYS[spell], _select_spell.bind(spell))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(180, 72)
		_spell_buttons[spell] = b
		bottom.add_child(b)
	_speed_button = _button("", _cycle_speed)
	_speed_button.custom_minimum_size = Vector2(150, 72)
	bottom.add_child(_speed_button)
	_size_button = _button("", _cycle_size)
	_size_button.custom_minimum_size = Vector2(230, 72)
	_size_button.visible = not campaign_mode
	_speed_button.visible = true
	bottom.add_child(_size_button)
	bottom.visible = not benchmark

	_result_panel = PanelContainer.new()
	_result_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	_result_panel.add_child(vb)
	_result_label = _label(44)
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_result_label)
	if campaign_mode:
		vb.add_child(_button("BATTLE_TO_MAP", func() -> void: _back_to_map(false)))
	else:
		vb.add_child(_button("BATTLE_RESTART", func() -> void: start_battle(PLAY_SIZES[_play_size_index], 420.0)))
	_result_panel.visible = false
	_hud.add_child(_result_panel)

	_build_bench_panel()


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


func _select_spell(spell: StringName) -> void:
	_selected_spell = &"" if _selected_spell == spell else spell
	for s: StringName in _spell_buttons:
		(_spell_buttons[s] as Button).set_pressed_no_signal(s == _selected_spell)


func _cycle_speed() -> void:
	_speed = {1.0: 2.0, 2.0: 4.0, 4.0: 1.0}[_speed]
	_refresh_hud()


func _cycle_size() -> void:
	_play_size_index = (_play_size_index + 1) % PLAY_SIZES.size()
	start_battle(PLAY_SIZES[_play_size_index], 420.0)


func _refresh_hud() -> void:
	_allies_label.text = tr("BATTLE_ALLIES") % sim.alive_count[0]
	_enemies_label.text = tr("BATTLE_ENEMIES") % sim.alive_count[1]
	_mana_bar.max_value = sim.mana_max if campaign_mode else BattleSim.MANA_MAX
	_mana_bar.value = sim.mana[0]
	_perf_label.text = "%d FPS · sim %.1f ms" % [Engine.get_frames_per_second(), _work_ms]
	_speed_button.text = tr("BATTLE_SPEED") % ("%dx" % int(_speed))
	_size_button.text = tr("BATTLE_SIZE") % PLAY_SIZES[_play_size_index]
	for s: StringName in _spell_buttons:
		(_spell_buttons[s] as Button).disabled = sim.mana[0] < BattleSim.SPELLS[s]["cost"]


func _show_result() -> void:
	_result_label.text = tr(["BATTLE_VICTORY", "BATTLE_DEFEAT", "BATTLE_DRAW"][sim.winner])
	_result_panel.visible = true


# ------------------------------------------------------------------ benchmark

func _next_bench_stage() -> void:
	_bench_stage += 1
	if _bench_stage >= BENCH_SIZES.size():
		_finish_benchmark()
		return
	# show "preparing N units" first: spawning thousands of units takes a moment
	_bench_loading = true
	_bench_status.text = tr("BENCH_PREPARING") % BENCH_SIZES[_bench_stage]
	await get_tree().process_frame
	await get_tree().process_frame
	start_battle(BENCH_SIZES[_bench_stage], 260.0)
	_bench_t = 0.0
	_bench_frames = 0
	_bench_time = 0.0
	_bench_worst = 0.0
	_bench_work_sum = 0.0
	_bench_work_max = 0.0
	_bench_ticks = 0
	_bench_loading = false
	_bench_status.text = tr("BENCH_RUNNING") % BENCH_SIZES[_bench_stage]


func _bench_process(delta: float) -> void:
	if _bench_loading or _bench_stage < 0 or _bench_stage >= BENCH_SIZES.size():
		return
	_bench_t += delta
	if _bench_t < BENCH_WARMUP:
		return
	_bench_frames += 1
	_bench_time += delta
	_bench_worst = maxf(_bench_worst, delta)
	if _bench_t >= BENCH_WARMUP + BENCH_MEASURE:
		var fps := _bench_frames / maxf(_bench_time, 0.001)
		var row := {
			"units": BENCH_SIZES[_bench_stage],
			"alive": sim.alive_count[0] + sim.alive_count[1],
			"fps": fps,
			"worst_ms": _bench_worst * 1000.0,
			"sim_ms": _bench_work_sum / maxi(_bench_ticks, 1),
			"sim_max_ms": _bench_work_max,
			# share of real time the battle keeps up with (1.0 = 20 ticks/s; lower = slow motion)
			"tempo": _bench_ticks * BattleSim.TICK / maxf(_bench_time, 0.001),
		}
		_bench_rows.append(row)
		_add_bench_row(row)
		print("BENCH ", row)
		# stop once it is no longer playable, or the battle cannot keep up with real time
		if fps < PLAYABLE_FPS * 0.8 or row["tempo"] < 0.85:
			_finish_benchmark()
		else:
			_next_bench_stage()


func _build_bench_panel() -> void:
	_bench_panel = PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.09, 0.07, 0.16, 0.85)
	bg.set_corner_radius_all(10)
	bg.set_content_margin_all(16)
	_bench_panel.add_theme_stylebox_override("panel", bg)
	_bench_panel.visible = benchmark
	_hud.add_child(_bench_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_bench_panel.add_child(vb)
	var title := _label(24)
	title.text = "BENCH_TITLE"
	vb.add_child(title)
	_bench_device = _label(16)
	_bench_device.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_bench_device.text = _device_line()
	vb.add_child(_bench_device)
	_bench_grid = GridContainer.new()
	_bench_grid.columns = 6
	_bench_grid.add_theme_constant_override("h_separation", 22)
	_bench_grid.add_theme_constant_override("v_separation", 2)
	vb.add_child(_bench_grid)
	for key in ["BENCH_COL_UNITS", "BENCH_COL_FPS", "BENCH_COL_WORST", "BENCH_COL_SIM", "BENCH_COL_SIM_MAX", "BENCH_COL_TEMPO"]:
		var h := _label(16)
		h.text = key
		h.add_theme_color_override("font_color", Color(0.75, 0.8, 1.0))
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_bench_grid.add_child(h)
	_bench_status = _label(18)
	_bench_status.custom_minimum_size = Vector2(560, 0)
	_bench_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_bench_status)
	_bench_buttons = HBoxContainer.new()
	_bench_buttons.add_theme_constant_override("separation", 16)
	_bench_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_bench_buttons.add_child(_button("BENCH_REPEAT", _restart_benchmark))
	_bench_buttons.add_child(_button("MENU_BACK", func() -> void: get_tree().change_scene_to_file(Scenes.MAIN_MENU)))
	_bench_buttons.visible = false
	vb.add_child(_bench_buttons)
	_place_bench_panel(false)


## While running: compact, top-left under the top bar. Finished: centred.
func _place_bench_panel(centered: bool) -> void:
	if centered:
		_bench_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	else:
		_bench_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE)
		_bench_panel.position = Vector2(12, 92)


func _add_bench_row(r: Dictionary) -> void:
	var cells: PackedStringArray = ["%d" % r["units"], "%.0f" % r["fps"], "%.1f" % r["worst_ms"],
			"%.1f" % r["sim_ms"], "%.1f" % r["sim_max_ms"], "%.0f%%" % (r["tempo"] * 100.0)]
	var ok: bool = r["fps"] >= PLAYABLE_FPS and r["tempo"] >= 0.85
	for c in cells:
		var l := _label(18)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.text = c
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if not ok:
			l.add_theme_color_override("font_color", Color(1.0, 0.6, 0.5))
		_bench_grid.add_child(l)


func _finish_benchmark() -> void:
	_bench_stage = BENCH_SIZES.size()
	_bench_loading = false
	var smooth := 0
	var playable := 0
	for r in _bench_rows:
		if r["fps"] >= SMOOTH_FPS and r["tempo"] >= 0.97:
			smooth = r["units"]
		if r["fps"] >= PLAYABLE_FPS and r["tempo"] >= 0.85:
			playable = r["units"]
	# end the last battle instead of leaving thousands of units frozen on screen
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if view != null:
		view.queue_free()
		view = null
	sim = null
	_allies_label.text = ""
	_enemies_label.text = ""
	_perf_label.text = ""
	_mana_bar.visible = false
	_bench_status.text = tr("BENCH_DONE") % [smooth, playable]
	var report: PackedStringArray = [_device_line(), "units fps worst_ms sim_ms sim_max_ms tempo"]
	for r in _bench_rows:
		report.append("%d %.0f %.1f %.1f %.1f %.2f" % [r["units"], r["fps"], r["worst_ms"], r["sim_ms"], r["sim_max_ms"], r["tempo"]])
	report.append("smooth=%d playable=%d" % [smooth, playable])
	var f := FileAccess.open("user://benchmark.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(report) + "\n")
		f.close()
		_bench_status.text += "\n" + tr("BENCH_SAVED") % ProjectSettings.globalize_path("user://benchmark.txt")
	_bench_buttons.visible = true
	_place_bench_panel(true)
	print("BENCH_DONE smooth=%d playable=%d" % [smooth, playable])
	if OS.get_cmdline_user_args().has("--quit-after-bench"):
		get_tree().quit()


func _restart_benchmark() -> void:
	_bench_rows.clear()
	for i in range(_bench_grid.get_child_count() - 1, 5, -1):   # keep the 6 header cells
		var c := _bench_grid.get_child(i)
		_bench_grid.remove_child(c)
		c.queue_free()
	_bench_buttons.visible = false
	_mana_bar.visible = true
	_bench_status.text = ""
	_place_bench_panel(false)
	_bench_stage = -1
	_next_bench_stage()


func _device_line() -> String:
	return "%s · %s · %d CPU · %s" % [OS.get_name(), OS.get_model_name(), OS.get_processor_count(),
			RenderingServer.get_video_adapter_name()]


static func _ground_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
// cheap pixel-art ground: 4 px blocks of slightly varied `ground` colour (the province's terrain)
uniform vec3 ground : source_color = vec3(0.45, 0.68, 0.36);
varying vec2 world;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { world = VERTEX; }
void fragment() {
	vec2 cell = floor(world / 4.0);
	float n = h(cell);
	vec3 c = mix(ground * 0.93, ground * 1.06, step(0.55, n));
	c = mix(c, ground * 0.82, step(0.93, n));
	COLOR = vec4(c, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m
