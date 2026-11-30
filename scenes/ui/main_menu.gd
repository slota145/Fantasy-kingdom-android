extends Control
## Main menu: continue the last game, load a saved one, new game, language switch, quit.

@onready var _language_button: Button = %LanguageButton


func _ready() -> void:
	%NewGameButton.pressed.connect(func() -> void: get_tree().change_scene_to_file(Scenes.NEW_GAME))
	%ContinueButton.visible = GameState.has_save()
	%ContinueButton.pressed.connect(_continue)
	%LoadButton.visible = %ContinueButton.visible
	%LoadButton.pressed.connect(func() -> void: get_tree().change_scene_to_file(Scenes.LOAD_GAME))
	_language_button.pressed.connect(_on_language_pressed)
	%BattleButton.pressed.connect(_open_battle.bind(&"play"))
	%BenchmarkButton.pressed.connect(_open_battle.bind(&"benchmark"))
	%NavalButton.pressed.connect(func() -> void:
		GameState.battle_mode = &"play"
		get_tree().change_scene_to_file(Scenes.NAVAL_BATTLE))
	%SoundButton.pressed.connect(func() -> void: SoundSettings.open(self))
	%UpdatesButton.pressed.connect(func() -> void: get_tree().change_scene_to_file(Scenes.UPDATES))
	UpdateService.state_changed.connect(_on_update_state)
	if UpdateService.state == UpdateService.State.IDLE:
		UpdateService.check()   # quiet check once per session; the button shows when something is new
	%QuitButton.pressed.connect(get_tree().quit)
	# Android apps are closed by the system, not by an in-game button.
	%QuitButton.visible = OS.get_name() != "Android"
	EventBus.locale_changed.connect(func(_l: String) -> void: _refresh())
	_refresh()
	(%ContinueButton if GameState.has_save() else %NewGameButton).grab_focus()


func _refresh() -> void:
	_language_button.text = tr("MENU_LANGUAGE") % tr("LANG_NAME")
	var fresh := UpdateService.state in [UpdateService.State.AVAILABLE, UpdateService.State.NEEDS_APK]
	%UpdatesButton.text = tr("MENU_UPDATES_NEW" if fresh else "MENU_UPDATES")


func _on_update_state(_state: int) -> void:
	_refresh()


func _on_language_pressed() -> void:
	Settings.set_locale(Settings.next_locale())


func _open_battle(mode: StringName) -> void:
	GameState.battle_mode = mode
	get_tree().change_scene_to_file(Scenes.BATTLE)


func _continue() -> void:
	if GameState.load_campaign():
		get_tree().change_scene_to_file(Scenes.GAME)
