class_name AudioMix
extends RefCounted
## Pure audio rules (no nodes, testable): volume curves, sound catalogue lookups, variant picking,
## rate limits and how loud the battle sounds should be for how much is going on.
## The node that actually plays sounds is `Sound` (scripts/audio/sound.gd).

const SILENT_DB := -80.0


## Slider value 0..1 → decibels. Squared curve: the slider feels even to the ear, 0 is silence.
static func linear_to_db(v: float) -> float:
	v = clampf(v, 0.0, 1.0)
	if v <= 0.001:
		return SILENT_DB
	return 20.0 * log(v * v) / log(10.0)


## The music id for a scene path (`scene_music` in data/audio.json), "" = keep what plays.
static func music_for_scene(catalog: Dictionary, scene_path: String) -> String:
	return str(catalog.get("scene_music", {}).get(scene_path, ""))


## The files of a sound effect (one or several variants).
static func sfx_files(catalog: Dictionary, id: String) -> PackedStringArray:
	var e: Dictionary = catalog.get("sfx", {}).get(id, {})
	if e.has("files"):
		return PackedStringArray(e["files"])
	if e.has("file"):
		return PackedStringArray([e["file"]])
	return PackedStringArray()


## A variant index different from `last` when there is a choice (`roll` in 0..1).
static func pick_variant(count: int, last: int, roll: float) -> int:
	if count <= 1:
		return 0
	var i := mini(int(roll * (count - 1)), count - 2)   # one of the others
	return i + 1 if i >= last else i


## True when a sound played at `last_time` may play again at `now` (per-sound cooldown in seconds).
static func ready_to_play(last_time: float, now: float, cooldown: float) -> bool:
	return last_time < 0.0 or now - last_time >= cooldown


## Battle: decibels for `count` simultaneous events of a kind (hits, shots) — more is louder, but slowly
## (thousands of soldiers must not deafen): 1 → -9 dB, 10 → -4.5 dB, 100+ → 0 dB.
static func crowd_db(count: int) -> float:
	if count <= 0:
		return SILENT_DB
	return -9.0 + 4.5 * minf(log(float(count)) / log(10.0), 2.0)


## Battle: the clamour loop's level 0..1 for how many soldiers are fighting right now.
static func clamor_level(fighting: int) -> float:
	if fighting <= 0:
		return 0.0
	return clampf(log(1.0 + float(fighting)) / log(301.0), 0.15, 1.0)


## Battle: which sounds one tick asks for. `events` = the sim's fx events (land or sea), `melee` / `shots` /
## `machines` = blows, arrows and war-machine shots of the tick. One cue per sound id (the loudest);
## arrows landing make no sound of their own (hundreds per second), only bursts, gates and spells do.
static func battle_cues(events: Array, melee: int = 0, shots: int = 0, machines: int = 0) -> Dictionary:
	var cues := {}   # id -> db
	if melee > 0:
		_cue(cues, "clash", crowd_db(melee))
	if shots > 0:
		_cue(cues, "arrow_volley", crowd_db(shots) - 2.0)
	if machines > 0:
		_cue(cues, "siege_launch", crowd_db(machines))
	for e: Dictionary in events:
		match String(e.get("spell", "")):
			"gate_down":
				_cue(cues, "gate_break", 0.0)
			"impact":
				if float(e.get("burst", 0.0)) > 0.0:
					_cue(cues, "fire_burst" if e.get("fire", false) else "boulder_impact", -2.0)
			"hero_spell":
				_cue(cues, "spell_cast", 0.0)
				if String(e.get("fx", "")) in ["burst", "rain", "pillar", "quake", "shock"]:
					_cue(cues, "fire_burst", -3.0)
			"raise", "charm", "runes":
				_cue(cues, "spell_cast", -6.0)
			"beam":
				_cue(cues, "spell_cast" if String(e.get("kind", "")) == "charm" else "holy_heal", -8.0)
			"ram":
				_cue(cues, "ship_ram", 0.0)
			"sunk":
				_cue(cues, "ship_sink", 0.0)
			"grapple", "captured":
				_cue(cues, "clash", -3.0)
	return cues


static func _cue(cues: Dictionary, id: String, db: float) -> void:
	cues[id] = maxf(float(cues.get(id, SILENT_DB)), db)
