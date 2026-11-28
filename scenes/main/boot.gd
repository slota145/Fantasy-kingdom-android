extends Node
## Entry point: first launch → language picker, otherwise → main menu.


func _ready() -> void:
	var target := Scenes.MAIN_MENU if Settings.has_locale() else Scenes.LANGUAGE_SELECT
	get_tree().change_scene_to_file.call_deferred(target)
