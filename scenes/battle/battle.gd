extends Node2D
## Battle prototype: a BattleSim stepped on a worker thread, drawn by BattleView, with spells cast by
## tapping, camera drag/pinch, and a benchmark mode that raises the unit count until the frame rate drops.
## GameState.battle_mode: &"play" (test battle), &"benchmark", or &"campaign" (GameState.pending_battle from
## the map: the armies' real units, their heroes' spells and mana; the outcome goes back to the map).
## Spells: only a side with a hero casts. The hero's portrait opens the spellbook (the battle pauses), its
## spells go onto the bar, and a spell is dragged from the bar onto the field (its reach is shown) or tapped,
## then the field tapped.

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
const TEST_ARMY_ORCS := {"goblin": 0.28, "orc_warrior": 0.27, "axe_thrower": 0.2, "shaman": 0.05, "wolf_rider": 0.1, "wyvern_rider": 0.05,
		"troll": 0.05}
const TEST_ARMY_UNDEAD := {"skeleton": 0.3, "skeleton_archer": 0.2, "zombie": 0.22, "death_knight": 0.1, "necromancer": 0.05,
		"lich": 0.07, "bone_dragon": 0.06}
const TEST_ARMY_ELVES := {"dryad": 0.28, "elf_archer": 0.22, "blade_dancer": 0.24, "stag_rider": 0.1, "druid": 0.05,
		"ent": 0.05, "forest_dragon": 0.06}
const TEST_ARMY_DEMONS := {"imp": 0.3, "fire_hurler": 0.2, "horned_warrior": 0.25, "hellhound": 0.1, "succubus": 0.04,
		"gargoyle": 0.06, "abyss_lord": 0.05}
const TEST_ARMY_DWARVES := {"miner": 0.28, "rifleman": 0.2, "ironshield": 0.26, "ram_rider": 0.1, "runesmith": 0.05,
		"gyrocopter": 0.06, "steam_tank": 0.05}
const TEST_ARMY_STORMWINGS := {"swallow_scout": 0.28, "storm_archer": 0.22, "thunderer": 0.16, "shrike_rider": 0.12,
		"wind_shaman": 0.06, "great_eagle": 0.1, "air_phoenix": 0.06}
const TEST_ARMY_TIDEFOLK := {"tide_warrior": 0.28, "frog_javelin": 0.2, "crab_guard": 0.24, "shark_rider": 0.1,
		"tide_priestess": 0.05, "sea_hydra": 0.07, "leviathan": 0.06}
const TEST_ARMY_PRISMBORN := {"prism_blade": 0.28, "shard_thrower": 0.22, "quartz_halberdier": 0.22, "crystal_rhino_rider": 0.1,
		"prismatic": 0.08, "geode_crawler": 0.06, "crystal_colossus": 0.04}
const TEST_ARMIES := [TEST_ARMY_LIGHT, TEST_ARMY_ORCS, TEST_ARMY_UNDEAD, TEST_ARMY_ELVES, TEST_ARMY_DEMONS, TEST_ARMY_DWARVES,
		TEST_ARMY_STORMWINGS, TEST_ARMY_TIDEFOLK, TEST_ARMY_PRISMBORN]
const BAR_SLOTS := 4          # spells on the bar (picked in the spellbook)
const DRAG_START := 18.0       # px a finger moves off a bar slot before it drags the spell

var sim: BattleSim
var data: BattleRenderData
var view: BattleView
var _blight := Vector2.ZERO   # the province's wasteland / scorched earth (amount, kind) for the ground and the trees
var benchmark: bool = false
var campaign_mode: bool = false
## Before the fight: the player drags squads around their zone, splits and merges them, then presses Fight.
var deploying: bool = false
var zones: Array[Rect2] = []

# squads (deployment and orders)
var _sel_squad: int = -1
var _drag_squad: int = -1
var _drag_offset := Vector2.ZERO
var _goto_armed: bool = false
var _pending_orders: Array[Dictionary] = []
## Commanders: the enemy's always; the player's own while "Auto" is on (created on the worker when needed).
var _enemy_ai: BattleAI
var _player_ai: BattleAI
var _auto0: bool = false
var _auto_button: Button
var _overlay: Node2D
var _bottom: HBoxContainer
var _deploy_bar: HBoxContainer
var _deploy_label: Label
var _squad_bar: HBoxContainer
var _squad_label: Label

var _task: int = -1
var _acc: float = 0.0
var _speed: float = 1.0
var _mutex := Mutex.new()
var _pending_casts: Array[Dictionary] = []
var _fx_out: Array[Dictionary] = []
var _snd_out := Vector3i.ZERO   # blows, arrows, machine shots of the last step (sound)
var _clamor := 0.0              # smoothed blows per tick → the battle roar loop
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
var _terrain_label: Label
var terrain_key: String = ""   # the province's terrain ("" = an open field: the benchmark)
var siege_team: int = -1       # the team behind the castle wall, -1 = no siege
const GATE_HP := 2000.0        # the gate at city level N has GATE_HP x (0.6 + 0.4 x N)
const TEST_SIEGE_CHANCE := 0.3
var _spell_buttons: Dictionary = {}   # spell -> its bar button
var _bar: Array[String] = []          # spells on the bar
var _spell_bar: HBoxContainer
var _book_button: Button
var _book_panel: PanelContainer
var _book_box: VBoxContainer
var _book_open: bool = false
var _hero_race: String = ""           # the player's hero ("" = none: no spells)
var _drag_spell: String = ""          # a spell being dragged from the bar
var _drag_screen := Vector2.ZERO
var _drag_from := Vector2.ZERO
var _drag_moved: bool = false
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
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE   # a Control: it would swallow every touch of the battle
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://assets/shaders/battle_ground.gdshader")
	_ground.material = gm
	add_child(_ground)
	_camera = Camera2D.new()
	add_child(_camera)
	_overlay = Node2D.new()
	_overlay.z_index = 3
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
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

## setup (optional, campaign): comp0/comp1 = {unit name: count}, hp_mult1, mana0, mana1, regen, ground (Color),
## terrain (the province's terrain key: the battlefield is generated from it; test battles pick one at random),
## walls (the city's level: a siege with a castle wall and a gate; 0 = none), wall_team (the defenders' team),
## home_team (the team defending its own province: race perks; -1 = none).
func start_battle(total: int, gap: float, setup: Dictionary = {}) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	# a bigger field than the armies need, with a deployment zone on each side
	var w := clampf(sqrt(float(total)) * 90.0 + 1500.0, 2300.0, 6000.0)
	var h := w * 0.48
	sim = BattleSim.new(randi(), w, h)
	sim.home_team = int(setup.get("home_team", -1))   # before the units: perks of a home defence
	for t in 2:   # the kingdoms' technologies, before the units (cavalry health)
		sim.set_tech(t, setup.get("tech%d" % t, {}))
	sim.load_unit_types(UNITS_JSON)
	var per_side := total / 2
	# the benchmark: always Light vs Orcs (comparable numbers); test battles: two different races at random
	var a := 0 if benchmark else randi() % TEST_ARMIES.size()
	var b := 1 if benchmark else (a + 1 + randi() % (TEST_ARMIES.size() - 1)) % TEST_ARMIES.size()
	var comp0 := _mix(per_side, TEST_ARMIES[a])
	var comp1 := _mix(per_side, TEST_ARMIES[b])
	if setup.has("comp0"):
		comp0 = _by_index(setup["comp0"])
		comp1 = _by_index(setup["comp1"])
		sim.hp_mult[0] = float(setup.get("hp_mult0", 1.0))
		sim.hp_mult[1] = float(setup.get("hp_mult1", 1.0))
		sim.mana_regen = float(setup.get("regen", 0.0))
	_ground.material.set_shader_parameter("ground", setup.get("ground", Color(0.45, 0.68, 0.36)))
	zones = [Rect2(w * 0.08, h * 0.06, w * 0.3, h * 0.88), Rect2(w * 0.62, h * 0.06, w * 0.3, h * 0.88)]
	if benchmark:   # the benchmark wants the armies to clash fast
		zones = [Rect2(w * 0.5 - gap * 0.5 - w * 0.2, h * 0.06, w * 0.2, h * 0.88), Rect2(w * 0.5 + gap * 0.5, h * 0.06, w * 0.2, h * 0.88)]
	terrain_key = ""
	siege_team = -1
	if not benchmark:   # the benchmark stays on an open field (comparable numbers)
		var keys := GameData.table("terrain").keys()
		terrain_key = setup.get("terrain", keys[randi() % keys.size()])
		var walls := int(setup.get("walls", 0))
		if not setup.has("comp0") and randf() < TEST_SIEGE_CHANCE:
			walls = 2   # test battles: sometimes the enemy holds a castle
		var wall_x := -1.0
		if walls > 0:
			siege_team = int(setup.get("wall_team", 1))
			wall_x = zones[1].position.x - 60.0 if siege_team == 1 else zones[0].end.x + 60.0
		var field: Dictionary = (GameData.terrain(terrain_key).get("battle", {}) as Dictionary).duplicate()
		if setup.has("forest"):   # the elven woods (race perk): more forest on the field
			field["forest"] = maxf(float(field.get("forest", 0.0)), float(setup["forest"]))
			field["groves"] = maxi(int(field.get("groves", 0)), 3)
		sim.terrain = BattleTerrain.generate(randi(), w, h, field, zones,
				wall_x, 1.0 if siege_team == 1 else -1.0)
		if walls > 0:
			sim.add_walls(siege_team, wall_x, GATE_HP * (0.6 + 0.4 * walls))
		if not setup.has("ground"):
			_ground.material.set_shader_parameter("ground", Color(GameData.terrain(terrain_key).get("color", "#8cc65a")))
	var gm := _ground.material as ShaderMaterial
	_blight = setup.get("blight", Vector2.ZERO)
	gm.set_shader_parameter("blight", _blight)
	gm.set_shader_parameter("has_terrain", sim.terrain != null)
	gm.set_shader_parameter("field", Vector2(w, h))
	gm.set_shader_parameter("has_walls", sim.terrain != null and sim.terrain.wall)
	if sim.terrain != null:
		gm.set_shader_parameter("masks", ImageTexture.create_from_image(sim.terrain.to_mask_image()))
		gm.set_shader_parameter("masks2", ImageTexture.create_from_image(sim.terrain.to_mask2_image()))
	if _terrain_label != null:
		_terrain_label.text = tr(GameData.terrain(terrain_key).get("name_key", "")).capitalize() if terrain_key != "" else ""
		if siege_team >= 0:
			_terrain_label.text += "  ·  " + tr("BATTLE_SIEGE_DEFEND" if siege_team == 0 else "BATTLE_SIEGE")
	sim.spawn_layout(0, comp0, zones[0])
	sim.spawn_layout(1, comp1, zones[1])
	_setup_heroes(setup, a, b)
	# the benchmark keeps the simple charge (comparable numbers); campaign battles follow the game's difficulty
	_enemy_ai = BattleAI.new(sim, 1, 0 if benchmark else int(setup.get("ai_level", 1)), bool(setup.get("ai_defends", false)))
	_player_ai = null
	_set_auto(false)
	deploying = not benchmark
	_sel_squad = -1
	_drag_squad = -1
	_goto_armed = false
	_pending_orders.clear()
	data = BattleRenderData.new()
	if view != null:
		view.queue_free()
	view = BattleView.new()
	view.prop_blight = _blight
	add_child(view)
	var paths: PackedStringArray = []
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(UNITS_JSON))
	for k in sim.kind_names:
		paths.append(d[k]["sheet"])
	var props: Array[BattleSheet] = []
	for name in BattleTerrain.PROP_NAMES:
		props.append(BattleSheet.load_from("res://assets/spritekiln/%s/%s" % [name, name]))
	view.setup(sim, paths, data, props)
	data.build(sim)
	view.upload(data)
	_ground.position = Vector2.ZERO
	_ground.size = Vector2(w, h)
	_pending_casts.clear()
	_acc = 0.0
	_result_panel.visible = false
	_fit_camera(benchmark)
	if deploying:   # start looking at your own army
		var sum := Vector2.ZERO
		var n := 0
		for id in sim.squad_count:
			if sim.sq_team[id] == 0:
				sum += sim.squad_center(id)
				n += 1
		_camera.position = sum / maxi(n, 1) + Vector2(120, 0)
		_camera.zoom = Vector2.ONE * 0.75
	_update_phase_ui()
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


## Heroes: from the campaign (setup "hero0" / "hero1" = {race, spells, mana, mana_max, perks}, missing = none),
## or in a test battle a hero of each army's race with its whole book (the mana comes back over time).
func _setup_heroes(setup: Dictionary, a: int, b: int) -> void:
	var races := ["light", "orcs", "undead", "wood_elves", "demons", "dwarves", "stormwings", "tidefolk", "prismborn"]
	_hero_race = ""
	for t in 2:
		var h: Dictionary = setup.get("hero%d" % t, {})
		if not setup.has("comp0") and not benchmark:   # a test battle: both sides get a hero
			var race: String = races[a if t == 0 else b]
			var book: Array = []
			for s: String in GameData.table("spells")["spells"]:
				var school := String(BattleSpells.data(s)["school"])
				if school == "common" or school == race:
					book.append(s)
			h = {"race": race, "spells": book, "mana": BattleSim.MANA_MAX, "mana_max": BattleSim.MANA_MAX, "perks": {}}
		if h.is_empty():
			continue
		sim.spells.set_hero(t, h["spells"], float(h["mana"]), float(h["mana_max"]), h.get("perks", {}))
		if t == 0:
			_hero_race = String(h["race"])
	_bar.clear()
	var start: Array[String] = []   # to start with: the race's own spells first (the strongest), then the common
	for s in sim.spells.known[0]:
		start.append(s)
	start.sort_custom(func(x: String, y: String) -> bool:
		var cx := int(BattleSpells.data(x)["circle"]) + (0 if BattleSpells.data(x)["school"] == "common" else 10)
		var cy := int(BattleSpells.data(y)["circle"]) + (0 if BattleSpells.data(y)["school"] == "common" else 10)
		return cx > cy)
	for s in start:
		if _bar.size() < BAR_SLOTS - 1:   # one slot left free for a pick from the book
			_bar.append(s)
	_rebuild_spell_bar()


static func hero_setup(c: Campaign, hero_id: int) -> Dictionary:
	var h := c.heroes.by_id(hero_id)
	if h.is_empty():
		return {}
	return {"race": h["race"], "spells": (h["spells"] as Array).duplicate(), "mana": float(h["mana"]),
			"mana_max": c.heroes.mana_max(h), "perks": (h["perks"] as Dictionary).duplicate()}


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
		# walls stand on the battlefield (a wall and a gate) instead of the auto-resolve's health bonus
		"walls": c.level[pb["province"]] if float(pb.get("defense", 0.0)) > 0.0 else 0,
		"wall_team": 0 if defends else 1,
		"hero0": hero_setup(c, int(pb.get("hero0", -1))),
		"hero1": hero_setup(c, int(pb.get("hero1", -1))),
		"tech0": c.research.battle_values(0),
		"tech1": c.research.battle_values(enemy_f),
		"regen": 0.0,
		"ground": Color(GameData.terrain(c.map.terrain[pb["province"]]).get("color", "#8cc65a")),
		"terrain": c.map.terrain[pb["province"]],
		"blight": Vector2(c.blight[pb["province"]], 1.0 if c.blight_kind[pb["province"]] == "scorched" else 0.5),
		"ai_level": int(c.config.get("difficulty", 1)),
		"ai_defends": not defends,
		# race perks of a home defence (holy ground, stubborn): the defender owns the province
		"home_team": (0 if defends else 1) if c.owner[pb["province"]] >= 0 and c.owner[pb["province"]] == def_f else -1,
	}.merged({"forest": float(GameData.perk("forest_grows").get("battle_forest", 0.0))} if c.has_woods(pb["province"]) else {}))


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
	if deploying or _book_open:   # deployment and the open spellbook: the battle waits
		view.set_interp(1.0)
		_overlay.queue_redraw()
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
				_battle_sounds()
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
	if _sel_squad >= 0:
		_overlay.queue_redraw()
	if benchmark:
		_bench_process(delta)


## Sounds of the step just shown: blows, volleys, spells, bursts; the roar loop follows how hard they fight.
func _battle_sounds() -> void:
	if benchmark:
		return
	Sound.cues(AudioMix.battle_cues(_fx_out, _snd_out.x, _snd_out.y, _snd_out.z))
	_clamor = lerpf(_clamor, float(_snd_out.x), 0.1)
	Sound.level(&"battle_clamor", AudioMix.clamor_level(int(_clamor * 6.0)) if _clamor > 0.3 else 0.0)


## Worker thread: casts, one step, render buffers. Touches only sim/data (the main thread never reads them while it runs).
func _work() -> void:
	var t0 := Time.get_ticks_usec()
	_mutex.lock()
	var casts := _pending_casts
	_pending_casts = []
	var orders := _pending_orders
	_pending_orders = []
	_mutex.unlock()
	for c in casts:
		sim.cast(c["spell"], c["pos"], c["team"])
	for o in orders:
		sim.order_squad(o["squad"], o["order"], o["point"])
	_enemy_ai.think()
	if _auto0:
		if _player_ai == null:
			_player_ai = BattleAI.new(sim, 0, 2)
		_player_ai.think()
	else:
		_player_ai = null
	sim.step()
	data.build(sim)
	_fx_out = sim.fx_events
	sim.fx_events = []
	_snd_out = Vector3i(sim.snd_melee, sim.snd_shots, sim.snd_machines)
	sim.snd_melee = 0
	sim.snd_shots = 0
	sim.snd_machines = 0
	_work_ms = (Time.get_ticks_usec() - t0) / 1000.0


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
				if deploying:   # grab a squad to drag it
					var world := get_canvas_transform().affine_inverse() * t.position
					var sq := _squad_at(world)
					if sq >= 0:
						_drag_squad = sq
						_drag_offset = sim.squad_center(sq) - world
						_select_squad(sq)
			else:
				_tap_valid = false
				_pinch_dist = _touch_distance()
		else:
			_touches.erase(t.index)
			_drag_squad = -1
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
			if _drag_squad >= 0:
				var world := get_canvas_transform().affine_inverse() * d.position
				_place_squad(_drag_squad, world + _drag_offset)
				return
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
	if benchmark or sim.is_over():
		return
	var world := get_canvas_transform().affine_inverse() * screen_pos
	if not deploying and _selected_spell != &"":
		_queue_cast(_selected_spell, world)
		_select_spell(&"")
		return
	if not deploying and _goto_armed and _sel_squad >= 0:
		_queue_order(_sel_squad, BattleSim.ORDER_HOLD, world)
		_goto_armed = false
		_update_squad_bar()
		return
	if deploying:
		return   # deployment selects on press (see the drag)
	_select_squad(_squad_at(world))


# ------------------------------------------------------------------ squads: deployment and orders

## The player's squad under a world point (the smallest box wins), or -1.
func _squad_at(world: Vector2) -> int:
	var best := -1
	var best_area := INF
	for id in sim.squad_count:
		if sim.sq_team[id] != 0:
			continue
		var r := sim.squad_rect(id)
		if r.size != Vector2.ZERO and r.grow(10.0).has_point(world) and r.get_area() < best_area:
			best = id
			best_area = r.get_area()
	return best


## Moves a squad during deployment, keeping it inside the player's zone.
func _place_squad(id: int, center: Vector2) -> void:
	var r := sim.squad_rect(id)
	var half := r.size * 0.5
	var z: Rect2 = zones[0]
	var c := Vector2(clampf(center.x, z.position.x + half.x, z.end.x - half.x),
			clampf(center.y, z.position.y + half.y, z.end.y - half.y))
	sim.reform(id, c)
	_redeploy()


func _redeploy() -> void:
	data.build(sim)
	view.upload(data)
	_overlay.queue_redraw()


func _select_squad(id: int) -> void:
	_sel_squad = id
	_goto_armed = false
	_update_squad_bar()
	_overlay.queue_redraw()


func _split_selected() -> void:
	if _sel_squad < 0:
		return
	var nid := sim.split_squad(_sel_squad)
	if nid >= 0:
		_place_squad(nid, sim.squad_center(nid))
		_place_squad(_sel_squad, sim.squad_center(_sel_squad))
	_update_squad_bar()


## Merges the selected squad with the nearest other squad of the same unit type.
func _merge_selected() -> void:
	if _sel_squad < 0:
		return
	var here := sim.squad_center(_sel_squad)
	var best := -1
	var best_d := INF
	for id in sim.squad_count:
		if id != _sel_squad and sim.sq_team[id] == 0 and sim.sq_kind[id] == sim.sq_kind[_sel_squad] \
				and not sim.squad_units(id).is_empty():
			var d := sim.squad_center(id).distance_to(here)
			if d < best_d:
				best_d = d
				best = id
	if best >= 0 and sim.merge_squads(_sel_squad, best):
		_place_squad(_sel_squad, sim.squad_center(_sel_squad))
	_update_squad_bar()


## "Auto": the player's squads are led by the same commander as the enemy's (the player can still cast).
## Any order given by hand takes the command back.
func _set_auto(on: bool) -> void:
	_auto0 = on   # the worker creates / drops the player's commander (it owns _player_ai)
	if _auto_button != null:
		_auto_button.text = tr("BATTLE_AUTO_ON" if on else "BATTLE_AUTO_OFF")
		_auto_button.button_pressed = on


func _queue_order(id: int, order: int, point: Vector2 = Vector2.INF) -> void:
	_set_auto(false)
	_mutex.lock()
	_pending_orders.append({"squad": id, "order": order, "point": point})
	_mutex.unlock()


func _start_fight() -> void:
	deploying = false
	Sound.play(&"battle_horn")
	_sel_squad = -1
	_acc = 0.0
	_update_phase_ui()
	_overlay.queue_redraw()


func _update_phase_ui() -> void:
	if _bottom == null:
		return
	_bottom.visible = not benchmark and not deploying
	_deploy_bar.visible = deploying
	_update_squad_bar()


func _update_squad_bar() -> void:
	if _squad_bar == null:
		return
	var live := _sel_squad >= 0 and not sim.squad_units(_sel_squad).is_empty()
	_squad_bar.visible = live
	if not live:
		return
	for n in _squad_bar.get_children():
		if n != _squad_label:
			n.queue_free()
	var kind := sim.kind_names[sim.sq_kind[_sel_squad]]
	_squad_label.text = "%s: %d" % [tr(GameData.unit(kind).get("plural_key", kind)), sim.squad_units(_sel_squad).size()]
	var upg := UpgradeIcons.row(Research.unit_upgrades(sim.tech[sim.sq_team[_sel_squad]], kind), 30, 18)
	if upg != null:
		_squad_bar.add_child(upg)
	if deploying:
		_squad_bar.add_child(_button("SQUAD_SPLIT", _split_selected))
		_squad_bar.add_child(_button("SQUAD_MERGE", _merge_selected))
	else:
		var hold := sim.sq_order[_sel_squad] != BattleSim.ORDER_ADVANCE
		var adv := _button("ORDER_ADVANCE", func() -> void:
			_queue_order(_sel_squad, BattleSim.ORDER_ADVANCE)
			_goto_armed = false
			_update_squad_bar.call_deferred())
		_squad_bar.add_child(adv)
		_squad_bar.add_child(_button("ORDER_HOLD", func() -> void:
			_queue_order(_sel_squad, BattleSim.ORDER_HOLD)
			_goto_armed = false
			_update_squad_bar.call_deferred()))
		var go := _button("ORDER_GOTO_ARMED" if _goto_armed else "ORDER_GOTO", func() -> void:
			_goto_armed = not _goto_armed
			_update_squad_bar())
		_squad_bar.add_child(go)
		_squad_label.text += "  ·  " + tr("ORDER_STATE_HOLD" if hold else "ORDER_STATE_ADVANCE")
	_squad_bar.add_child(_button("✕", func() -> void: _select_squad(-1)))


## Deployment zones, squad boxes with names, the selected squad and its post.
func _draw_overlay() -> void:
	if sim == null or benchmark:
		return
	if _drag_spell != "" and _drag_moved:
		_draw_spell_marker(_drag_spell, get_canvas_transform().affine_inverse() * _drag_screen)
	var font := ThemeDB.fallback_font
	if deploying:
		_overlay.draw_rect(zones[0], Color(0.4, 0.6, 1.0, 0.12))
		_overlay.draw_rect(zones[0], Color(0.5, 0.7, 1.0, 0.6), false, 4.0)
		_overlay.draw_rect(zones[1], Color(1.0, 0.4, 0.35, 0.08))
		_overlay.draw_rect(zones[1], Color(1.0, 0.5, 0.45, 0.4), false, 4.0)
	for id in sim.squad_count:
		if sim.sq_team[id] != 0 or (not deploying and id != _sel_squad):
			continue
		var r := sim.squad_rect(id)
		if r.size == Vector2.ZERO:
			continue
		var sel := id == _sel_squad
		_overlay.draw_rect(r, Color(1.0, 0.92, 0.4, 0.95) if sel else Color(1, 1, 1, 0.45), false, 4.0 if sel else 2.0)
		var kind := sim.kind_names[sim.sq_kind[id]]
		var txt := "%s %d" % [tr(GameData.unit(kind).get("plural_key", kind)), sim.squad_units(id).size()]
		_overlay.draw_string_outline(font, r.position + Vector2(2, -8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0.1, 0.08, 0.16))
		_overlay.draw_string(font, r.position + Vector2(2, -8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
				Color(1.0, 0.95, 0.6) if sel else Color.WHITE)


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
	_mana_bar.add_theme_stylebox_override("fill", UiTheme.bar_fill("blue"))
	top.add_child(_mana_bar)
	_terrain_label = _label(20)
	_terrain_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_terrain_label.add_theme_color_override("font_color", Color(0.85, 0.95, 0.75))
	top.add_child(_terrain_label)
	_perf_label = _label(18)
	top.add_child(_perf_label)

	# the selected squad's bar (split/merge while deploying, orders during the fight)
	_squad_bar = HBoxContainer.new()
	_squad_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_squad_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_squad_bar.add_theme_constant_override("separation", 12)
	_squad_label = _label(22)
	_squad_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_squad_bar.add_child(_squad_label)
	_squad_bar.visible = false
	column.add_child(_squad_bar)
	# deployment: a hint and the Fight button
	_deploy_bar = HBoxContainer.new()
	_deploy_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deploy_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_deploy_bar.add_theme_constant_override("separation", 20)
	_deploy_label = _label(20)
	_deploy_label.text = "DEPLOY_HINT"
	_deploy_bar.add_child(_deploy_label)
	var fight := _button("DEPLOY_FIGHT", _start_fight)
	fight.custom_minimum_size = Vector2(260, 72)
	fight.add_theme_font_size_override("font_size", 28)
	_deploy_bar.add_child(fight)
	_deploy_bar.visible = false
	column.add_child(_deploy_bar)
	var bottom := HBoxContainer.new()
	_bottom = bottom
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 16)
	column.add_child(bottom)
	_book_button = _button("BATTLE_BOOK", _toggle_book)
	_book_button.custom_minimum_size = Vector2(150, 72)
	_book_button.expand_icon = true
	_book_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	bottom.add_child(_book_button)
	_spell_bar = HBoxContainer.new()
	_spell_bar.add_theme_constant_override("separation", 8)
	bottom.add_child(_spell_bar)
	_auto_button = _button("", func() -> void: _set_auto(not _auto0))
	_auto_button.toggle_mode = true
	UiTheme.style_button(_auto_button, false, Color.WHITE, true)
	_auto_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_auto_button.custom_minimum_size = Vector2(170, 72)
	bottom.add_child(_auto_button)
	_set_auto(_auto0)
	_speed_button = _button("", _cycle_speed)
	_speed_button.custom_minimum_size = Vector2(150, 72)
	bottom.add_child(_speed_button)
	_size_button = _button("", _cycle_size)
	_size_button.custom_minimum_size = Vector2(230, 72)
	_size_button.visible = not campaign_mode
	_speed_button.visible = true
	bottom.add_child(_size_button)
	bottom.visible = not benchmark

	_build_book()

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
	for s: String in _spell_buttons:
		(_spell_buttons[s] as Button).set_pressed_no_signal(StringName(s) == _selected_spell)


# ------------------------------------------------------------------ the hero's spellbook and the spell bar

func _build_book() -> void:
	_book_panel = PanelContainer.new()
	_book_panel.add_theme_stylebox_override("panel", UiTheme.panel())
	_book_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_book_panel.offset_left = 60
	_book_panel.offset_right = -60
	_book_panel.offset_top = 40
	_book_panel.offset_bottom = -40
	_book_panel.visible = false
	_hud.add_child(_book_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_book_panel.add_child(col)
	var title := _label(28)
	title.text = "BATTLE_BOOK_TITLE"
	col.add_child(title)
	var hint := _label(18)
	hint.text = "BATTLE_BOOK_HINT"
	hint.add_theme_color_override("font_color", Color(0.8, 0.82, 0.95))
	col.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_book_box = VBoxContainer.new()
	_book_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_book_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_book_box)
	var resume := _button("BATTLE_BOOK_RESUME", _toggle_book)
	resume.custom_minimum_size = Vector2(300, 68)
	col.add_child(resume)


## Opening the book pauses the battle; its spells go onto the bar (or off it) with a tap.
func _toggle_book() -> void:
	if _hero_race == "":
		return
	_book_open = not _book_open
	_book_panel.visible = _book_open
	if _book_open:
		_fill_book()


func _fill_book() -> void:
	for n in _book_box.get_children():
		n.queue_free()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	_book_box.add_child(grid)
	for s in sim.spells.known[0]:
		var on := _bar.has(s)
		var d := BattleSpells.data(s)
		var b := Button.new()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.text = "%s  ·  %s\n%s" % [HeroArt.spell_name(s), tr("HERO_SPELL_COST") % int(round(sim.spells.cost(0, StringName(s)))),
				HeroArt.spell_desc(s)] + ("\n✓ " + tr("BATTLE_BOOK_ON_BAR") if on else "")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(540, 96)
		b.add_theme_font_size_override("font_size", 18)
		b.add_theme_color_override("font_color", HeroArt.spell_color(s).lightened(0.3) if on else Color(0.9, 0.9, 0.95))
		b.toggle_mode = true
		UiTheme.style_button(b, false, Color.WHITE, true)
		b.button_pressed = on
		b.pressed.connect(func() -> void:
			if _bar.has(s):
				_bar.erase(s)
			elif _bar.size() < BAR_SLOTS:
				_bar.append(s)
			else:
				_bar[BAR_SLOTS - 1] = s
			_rebuild_spell_bar()
			_fill_book.call_deferred())
		grid.add_child(b)
		if int(d.get("circle", 1)) < 0:
			b.disabled = true


func _rebuild_spell_bar() -> void:
	if _spell_bar == null:
		return
	for n in _spell_bar.get_children():
		n.queue_free()
	_spell_buttons.clear()
	_selected_spell = &""
	_book_button.visible = _hero_race != ""
	if _hero_race != "":
		_book_button.icon = HeroArt.portrait(_hero_race)
	_mana_bar.visible = _hero_race != "" and not benchmark
	if _hero_race == "":
		var none := _label(20)
		none.text = "BATTLE_NO_HERO"
		none.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))
		_spell_bar.add_child(none)
		return
	for s in _bar:
		var b := Button.new()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.text = "%s\n%d" % [HeroArt.spell_name(s), int(round(sim.spells.cost(0, StringName(s))))]
		b.custom_minimum_size = Vector2(132, 72)
		b.add_theme_font_size_override("font_size", 16)
		UiTheme.style_button(b, false, UiTheme.tint_for(HeroArt.spell_color(s)), true)   # plank tinted with the spell's colour
		b.toggle_mode = true
		b.gui_input.connect(_bar_input.bind(s, b))
		_spell_buttons[s] = b
		_spell_bar.add_child(b)


## A bar slot: drag it onto the field (a circle shows the spell's reach) — or tap it, then tap the field.
func _bar_input(event: InputEvent, s: String, b: Button) -> void:
	if b.disabled:
		return
	var pressed_ev := (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed) \
			or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed)
	var released_ev := (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed) \
			or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed)
	var moved_ev := event is InputEventScreenDrag or event is InputEventMouseMotion
	var pos := _drag_screen   # the event's point on the screen (gui events are local to the button)
	if event is InputEventMouse:
		pos = b.get_global_transform_with_canvas() * (event as InputEventMouse).position
	elif event is InputEventScreenTouch:
		pos = b.get_global_transform_with_canvas() * (event as InputEventScreenTouch).position
	elif event is InputEventScreenDrag:
		pos = b.get_global_transform_with_canvas() * (event as InputEventScreenDrag).position
	if pressed_ev:
		_drag_spell = s
		_drag_from = pos
		_drag_screen = pos
		_drag_moved = false
	elif moved_ev and _drag_spell == s:
		_drag_screen = pos
		if pos.distance_to(_drag_from) > DRAG_START:
			_drag_moved = true
		_overlay.queue_redraw()
	elif released_ev and _drag_spell == s:
		_drag_spell = ""
		if _drag_moved and pos.y < b.get_global_rect().position.y - 10.0:
			var world := get_canvas_transform().affine_inverse() * pos
			if not deploying and not sim.is_over():
				_queue_cast(StringName(s), world)
			_select_spell(&"")
		elif not _drag_moved:
			_select_spell.call_deferred(StringName(s))   # tap: armed, the next tap on the field casts it
		_overlay.queue_redraw()


## The reach of a spell at a screen point (the drag marker), in world units.
func _draw_spell_marker(s: String, world: Vector2) -> void:
	var d := BattleSpells.data(s)
	var col := HeroArt.spell_color(s)
	if String(d["kind"]) == "wall":
		var half := float(d["length"]) * 0.5
		_overlay.draw_line(world - Vector2(0, half), world + Vector2(0, half), Color(col.r, col.g, col.b, 0.8), 10.0)
		return
	var r := float(d.get("radius", 60.0))
	if String(d["kind"]) == "summon":
		r = 50.0
	_overlay.draw_circle(world, r, Color(col.r, col.g, col.b, 0.18))
	_overlay.draw_arc(world, r, 0, TAU, 48, Color(col.r, col.g, col.b, 0.9), 3.0)


func _cycle_speed() -> void:
	_speed = {1.0: 2.0, 2.0: 4.0, 4.0: 1.0}[_speed]
	_refresh_hud()


func _cycle_size() -> void:
	_play_size_index = (_play_size_index + 1) % PLAY_SIZES.size()
	start_battle(PLAY_SIZES[_play_size_index], 420.0)


func _refresh_hud() -> void:
	_allies_label.text = tr("BATTLE_ALLIES") % sim.alive_count[0]
	_enemies_label.text = tr("BATTLE_ENEMIES") % sim.alive_count[1]
	_mana_bar.max_value = sim.mana_cap[0]
	_mana_bar.value = sim.mana[0]
	_perf_label.text = "%d FPS · sim %.1f ms" % [Engine.get_frames_per_second(), _work_ms]
	_speed_button.text = tr("BATTLE_SPEED") % ("%dx" % int(_speed))
	_size_button.text = tr("BATTLE_SIZE") % PLAY_SIZES[_play_size_index]
	for s: String in _spell_buttons:
		(_spell_buttons[s] as Button).disabled = not sim.spells.can_cast(0, StringName(s))


func _show_result() -> void:
	_result_label.text = tr(["BATTLE_VICTORY", "BATTLE_DEFEAT", "BATTLE_DRAW"][sim.winner])
	Sound.level(&"battle_clamor", 0.0)
	if not benchmark and sim.winner < 2:
		Sound.music(&"victory" if sim.winner == 0 else &"defeat")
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
	_bench_panel.add_theme_stylebox_override("panel", UiTheme.frame())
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
