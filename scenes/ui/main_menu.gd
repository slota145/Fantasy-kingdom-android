extends Control
## Main menu: new game, language switch, quit.

@onready var _language_button: Button = %LanguageButton


func _ready() -> void:
	%NewGameButton.pressed.connect(func() -> void: get_tree().change_scene_to_file(Scenes.GAME))
	_language_button.pressed.connect(_on_language_pressed)
	%BattleButton.pressed.connect(_open_battle.bind(&"play"))
	%BenchmarkButton.pressed.connect(_open_battle.bind(&"benchmark"))
	%QuitButton.pressed.connect(get_tree().quit)
	# Android apps are closed by the system, not by an in-game button.
	%QuitButton.visible = OS.get_name() != "Android"
	EventBus.locale_changed.connect(func(_l: String) -> void: _refresh())
	_refresh()
	%NewGameButton.grab_focus()


func _refresh() -> void:
	_language_button.text = tr("MENU_LANGUAGE") % tr("LANG_NAME")


func _on_language_pressed() -> void:
	Settings.set_locale(Settings.next_locale())


func _open_battle(mode: StringName) -> void:
	GameState.battle_mode = mode
	get_tree().change_scene_to_file(Scenes.BATTLE)
