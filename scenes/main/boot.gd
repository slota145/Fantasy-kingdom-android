extends Node
## Entry point: first launch → language picker, otherwise → main menu.
## `-- --benchmark` on the command line jumps straight into the battle benchmark (exported builds too);
## `-- --print-build` prints the running content build and quits.


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--print-build"):   # used by tests and release checks
		print("BUILD %d APK %d" % [UpdateService.current_build(), UpdateService.apk_build()])
		get_tree().quit()
		return
	var target := Scenes.MAIN_MENU if Settings.has_locale() else Scenes.LANGUAGE_SELECT
	if OS.get_cmdline_user_args().has("--benchmark"):
		GameState.battle_mode = &"benchmark"
		target = Scenes.BATTLE
	get_tree().change_scene_to_file.call_deferred(target)
