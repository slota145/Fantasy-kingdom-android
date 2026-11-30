extends Control
## Language picker shown on first launch (and reachable from the main menu).
## Button labels are native language names, so they are NOT translated.

@onready var _pl: Button = %PolishButton
@onready var _en: Button = %EnglishButton


func _ready() -> void:
	$Background.visible = false
	UiTheme.add_backdrop(self, 0.45)
	_pl.pressed.connect(_choose.bind("pl"))
	_en.pressed.connect(_choose.bind("en"))
	var suggested := Settings.locale if Settings.has_locale() else Settings.suggested_locale()
	TranslationServer.set_locale(suggested)
	(_pl if suggested == "pl" else _en).grab_focus()


func _choose(locale: String) -> void:
	Settings.set_locale(locale)
	get_tree().change_scene_to_file(Scenes.MAIN_MENU)
