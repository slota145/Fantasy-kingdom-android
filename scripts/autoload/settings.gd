extends Node
## Player settings persisted in user://settings.cfg (language, music and sound volumes).

const SUPPORTED_LOCALES: PackedStringArray = ["pl", "en"]
const DEFAULT_LOCALE := "en"
const DEFAULT_PATH := "user://settings.cfg"

var path: String = DEFAULT_PATH
var locale: String = ""
var music_volume: float = 0.7
var sfx_volume: float = 0.8


func _ready() -> void:
	load_settings()
	add_child(Sound.new())   # music and sound effects (scripts/audio/sound.gd)
	Sound.apply_volumes(music_volume, sfx_volume)
	# The wood-and-gold look (scripts/ui/ui_theme.gd), merged into the engine default theme so that it also
	# reaches controls under CanvasLayers and popups (a theme set on the root window stops at a CanvasLayer).
	ThemeDB.get_default_theme().merge_with(UiTheme.build())
	if has_locale():
		TranslationServer.set_locale(locale)


## True once the player has picked a language (first launch shows the picker).
func has_locale() -> bool:
	return locale in SUPPORTED_LOCALES


## Best guess from the device language; used to highlight a button in the picker.
func suggested_locale() -> String:
	var device := OS.get_locale_language()
	return device if device in SUPPORTED_LOCALES else DEFAULT_LOCALE


func set_locale(new_locale: String) -> void:
	assert(new_locale in SUPPORTED_LOCALES, "Unsupported locale: %s" % new_locale)
	locale = new_locale
	TranslationServer.set_locale(locale)
	save_settings()
	EventBus.locale_changed.emit(locale)


## Volumes 0..1 (sliders in the menu); saved at once.
func set_volumes(music: float, sfx: float) -> void:
	music_volume = clampf(music, 0.0, 1.0)
	sfx_volume = clampf(sfx, 0.0, 1.0)
	Sound.apply_volumes(music_volume, sfx_volume)
	save_settings()


## Cycles to the next supported language (menu button).
func next_locale() -> String:
	var i := SUPPORTED_LOCALES.find(locale)
	return SUPPORTED_LOCALES[(i + 1) % SUPPORTED_LOCALES.size()]


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		locale = ""
		return
	locale = str(cfg.get_value("general", "locale", ""))
	music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("general", "locale", locale)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	var err := cfg.save(path)
	if err != OK:
		push_error("Could not save settings to %s (error %d)" % [path, err])
