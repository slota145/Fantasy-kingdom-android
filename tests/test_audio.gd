extends RefCounted

const SettingsScript := preload("res://scripts/autoload/settings.gd")
const TMP := "user://test_settings_audio.cfg"


func _catalog() -> Dictionary:
	var f := FileAccess.open(Sound.CATALOG, FileAccess.READ)
	return JSON.parse_string(f.get_as_text())


func test_volume_curve() -> String:
	if AudioMix.linear_to_db(0.0) != AudioMix.SILENT_DB:
		return "0 must be silence"
	if absf(AudioMix.linear_to_db(1.0)) > 0.001:
		return "full volume must be 0 dB"
	if not (AudioMix.linear_to_db(0.5) < AudioMix.linear_to_db(0.8)):
		return "the curve must rise"
	return ""


func test_every_catalog_file_exists() -> String:
	var cat := _catalog()
	for id: String in cat["sfx"]:
		for path in AudioMix.sfx_files(cat, id):
			if not ResourceLoader.exists(path):
				return "missing sfx file %s (%s)" % [path, id]
	for id: String in cat["music"]:
		var path := str(cat["music"][id]["file"])
		if not ResourceLoader.exists(path):
			return "missing music file %s (%s)" % [path, id]
	return ""


func test_scenes_have_music() -> String:
	var cat := _catalog()
	for path in [Scenes.MAIN_MENU, Scenes.GAME, Scenes.BATTLE, Scenes.NAVAL_BATTLE]:
		var id := AudioMix.music_for_scene(cat, path)
		if id == "" or not cat["music"].has(id):
			return "no music for " + path
	return ""


func test_every_cue_is_in_catalog() -> String:
	var cat := _catalog()
	var events: Array = [{"spell": &"gate_down"}, {"spell": &"impact", "burst": 40.0, "fire": true},
		{"spell": &"impact", "burst": 40.0}, {"spell": &"hero_spell", "fx": "burst"}, {"spell": &"raise"},
		{"spell": &"beam", "kind": "heal"}, {"spell": &"ram"}, {"spell": &"sunk"}, {"spell": &"grapple"}]
	var cues := AudioMix.battle_cues(events, 5, 5, 1)
	for id: String in cues:
		if not cat["sfx"].has(id):
			return "cue %s has no sound" % id
	for id in ["battle_horn", "battle_clamor", "sea_waves", "ui_click", "end_turn", "build", "recruit", "coins",
			"army_move", "event", "research_done", "ui_error", "ui_open"]:
		if not cat["sfx"].has(id):
			return "game code plays %s, missing in data/audio.json" % id
	return ""


func test_arrow_landings_are_quiet() -> String:
	var many: Array = []
	for i in 300:
		many.append({"spell": &"impact", "burst": 0.0, "hit": true})
	return "" if AudioMix.battle_cues(many).is_empty() else "plain arrow hits must not each make a sound"


func test_crowd_grows_slowly() -> String:
	var one := AudioMix.crowd_db(1)
	var hundred := AudioMix.crowd_db(100)
	var huge := AudioMix.crowd_db(5000)
	if not (one < hundred and hundred <= 0.0 and huge == hundred):
		return "crowd loudness must rise and cap at 0 dB: %s %s %s" % [one, hundred, huge]
	return ""


func test_variants_do_not_repeat() -> String:
	for last in 3:
		for r in [0.0, 0.3, 0.6, 0.99]:
			var v := AudioMix.pick_variant(3, last, r)
			if v == last or v < 0 or v > 2:
				return "variant %d after %d" % [v, last]
	return "" if AudioMix.pick_variant(1, 0, 0.5) == 0 else "single variant"


func test_cooldown() -> String:
	if not AudioMix.ready_to_play(-1.0, 0.0, 0.5):
		return "never played = ready"
	if AudioMix.ready_to_play(1.0, 1.2, 0.5) or not AudioMix.ready_to_play(1.0, 1.5, 0.5):
		return "cooldown"
	return ""


func test_volume_settings_roundtrip() -> String:
	var s: Node = SettingsScript.new()
	s.path = TMP
	s.music_volume = 0.25
	s.sfx_volume = 0.0
	s.save_settings()
	var s2: Node = SettingsScript.new()
	s2.path = TMP
	s2.load_settings()
	var ok: bool = is_equal_approx(s2.music_volume, 0.25) and s2.sfx_volume == 0.0
	s.free()
	s2.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	return "" if ok else "volumes must survive a restart"
