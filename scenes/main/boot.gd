extends Node
## Entry point: first launch → language picker, otherwise → main menu.
## `-- --benchmark` on the command line jumps straight into the battle benchmark (exported builds too).


func _ready() -> void:
	var target := Scenes.MAIN_MENU if Settings.has_locale() else Scenes.LANGUAGE_SELECT
	if OS.get_cmdline_user_args().has("--benchmark"):
		GameState.battle_mode = &"benchmark"
		target = Scenes.BATTLE
	get_tree().change_scene_to_file.call_deferred(target)
