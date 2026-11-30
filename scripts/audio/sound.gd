class_name Sound
extends Node
## Music and sound effects. One instance lives under the Settings autoload (created there, so adding it needed no
## change to project.godot's autoload list). Use the static helpers from anywhere:
##   Sound.play(&"coins")            a sound effect from data/audio.json
##   Sound.music(&"battle")          switch music (cross-fade); scenes get theirs from `scene_music` on their own
##   Sound.level(&"battle_clamor", 0.6)   a looping ambience at a level 0..1 (0 = silent, stops it)
## Every button click plays `ui_click` (set meta "silent" on a button to skip it). Rules: AudioMix.

const CATALOG := "res://data/audio.json"
const BUS_MUSIC := &"Music"
const BUS_SFX := &"Sfx"
const POOL := 16
const FADE := 1.2

static var inst: Sound

var catalog: Dictionary = {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_id: String = ""
var _music_cur: AudioStreamPlayer   # the player of the current track (the other one fades out)
var _fade_out: Tween
var _fade_in: Tween
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _last_time: Dictionary = {}      # id -> seconds when it last played
var _last_variant: Dictionary = {}   # id -> variant index
var _loops: Dictionary = {}          # id -> AudioStreamPlayer
var _loop_target: Dictionary = {}    # id -> wanted linear level
var _cache: Dictionary = {}          # path -> AudioStream
var _mute := false                   # headless runs (tests, tools): nothing plays (a playback alive at quit leaks)


func _init() -> void:
	name = "Sound"
	process_mode = Node.PROCESS_MODE_ALWAYS
	inst = self


func _ready() -> void:
	_mute = DisplayServer.get_name() == "headless"
	_ensure_bus(BUS_MUSIC)
	_ensure_bus(BUS_SFX)
	var f := FileAccess.open(CATALOG, FileAccess.READ)
	if f != null:
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			catalog = parsed
	_music_a = _player(BUS_MUSIC)
	_music_b = _player(BUS_MUSIC)
	_music_cur = _music_b
	for i in POOL:
		_pool.append(_player(BUS_SFX))
	get_tree().node_added.connect(_on_node_added)
	get_tree().scene_changed.connect(_on_scene_changed)


func _exit_tree() -> void:
	# stop and drop every stream: a playback still running at quit is reported as leaked
	for p in get_children():
		if p is AudioStreamPlayer:
			(p as AudioStreamPlayer).stop()
			(p as AudioStreamPlayer).stream = null
	_cache.clear()
	if inst == self:
		inst = null


# --- static API -----------------------------------------------------------------------------------------------

static func play(id: StringName, db: float = 0.0) -> void:
	if inst != null:
		inst._play(String(id), db)


static func music(id: StringName) -> void:
	if inst != null:
		inst._music(String(id))


static func level(id: StringName, value: float) -> void:
	if inst != null:
		inst._level(String(id), value)


## Plays a set of cues {id: db} (AudioMix.battle_cues).
static func cues(set: Dictionary) -> void:
	if inst != null:
		for id: String in set:
			inst._play(id, float(set[id]))


## Silences every looping ambience (leaving a battle).
static func stop_loops() -> void:
	if inst != null:
		for id: String in inst._loop_target.keys():
			inst._loop_target[id] = 0.0


## Volumes 0..1 from the settings.
static func apply_volumes(music_volume: float, sfx_volume: float) -> void:
	_set_bus(BUS_MUSIC, music_volume)
	_set_bus(BUS_SFX, sfx_volume)


static func _set_bus(bus: StringName, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		i = _ensure_bus(bus)
	AudioServer.set_bus_volume_db(i, AudioMix.linear_to_db(v))
	AudioServer.set_bus_mute(i, v <= 0.001)


static func _ensure_bus(bus: StringName) -> int:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		return i
	AudioServer.add_bus()
	i = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus)
	AudioServer.set_bus_send(i, &"Master")
	return i


# --- playing --------------------------------------------------------------------------------------------------

func _player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _stream(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	_cache[path] = s
	return s


func _play(id: String, db: float) -> void:
	if _mute:
		return
	var e: Dictionary = catalog.get("sfx", {}).get(id, {})
	var files := AudioMix.sfx_files(catalog, id)
	if files.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if not AudioMix.ready_to_play(float(_last_time.get(id, -1.0)), now, float(e.get("cooldown", 0.05))):
		return
	var v := AudioMix.pick_variant(files.size(), int(_last_variant.get(id, -1)), randf())
	var s := _stream(files[v])
	if s == null:
		return
	_last_time[id] = now
	_last_variant[id] = v
	var p := _pool[_next]
	_next = (_next + 1) % POOL
	p.stream = s
	p.volume_db = float(e.get("volume_db", 0.0)) + db
	var jitter := float(e.get("pitch", 0.0))
	p.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	p.play()


func _music(id: String) -> void:
	if id == _music_id or _mute:
		return
	_music_id = id
	var e: Dictionary = catalog.get("music", {}).get(id, {})
	var old := _music_cur
	var nxt := _music_b if old == _music_a else _music_a
	_music_cur = nxt
	if _fade_out != null:
		_fade_out.kill()
	if _fade_in != null:
		_fade_in.kill()
	nxt.stop()
	if old.playing:
		_fade_out = create_tween()
		_fade_out.tween_property(old, "volume_db", AudioMix.SILENT_DB, FADE)
		_fade_out.tween_callback(old.stop)
	if e.is_empty():
		return
	var s := _stream(str(e.get("file", "")))
	if s == null:
		return
	var looped := bool(e.get("loop", true))
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = looped
		(s as AudioStreamOggVorbis).loop_offset = float(e.get("loop_start", 0.0))
	elif s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = looped
		(s as AudioStreamMP3).loop_offset = float(e.get("loop_start", 0.0))
	nxt.stream = s
	var target := float(e.get("volume_db", 0.0))
	nxt.volume_db = AudioMix.SILENT_DB if old.playing else target
	nxt.play()
	if old.playing:
		_fade_in = create_tween()
		_fade_in.tween_property(nxt, "volume_db", target, FADE)


func _level(id: String, value: float) -> void:
	if _mute:
		return
	_loop_target[id] = clampf(value, 0.0, 1.0)
	if value > 0.0 and not _loops.has(id):
		var files := AudioMix.sfx_files(catalog, id)
		if files.is_empty():
			return
		var s := _stream(files[0])
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		elif s is AudioStreamWAV:
			(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		if s == null:
			return
		var p := _player(BUS_SFX)
		p.stream = s
		p.volume_db = AudioMix.SILENT_DB
		p.set_meta("level", 0.0)
		p.play()
		_loops[id] = p


func _process(delta: float) -> void:
	for id: String in _loops.keys():
		var p: AudioStreamPlayer = _loops[id]
		var cur := float(p.get_meta("level"))
		cur = move_toward(cur, float(_loop_target.get(id, 0.0)), delta * 0.8)
		p.set_meta("level", cur)
		if cur <= 0.0:
			p.queue_free()
			_loops.erase(id)
			continue
		var e: Dictionary = catalog.get("sfx", {}).get(id, {})
		p.volume_db = float(e.get("volume_db", 0.0)) + AudioMix.linear_to_db(cur)


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).pressed.connect(_on_button.bind(node))


func _on_button(b: BaseButton) -> void:
	if is_instance_valid(b) and not b.has_meta("silent"):
		_play("ui_click", 0.0)


func _on_scene_changed() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	stop_loops()
	var id := AudioMix.music_for_scene(catalog, scene.scene_file_path)
	if id != "":
		_music(id)
