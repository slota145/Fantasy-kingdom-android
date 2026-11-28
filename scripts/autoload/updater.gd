extends Node
## Loads a downloaded content update (user://update.pck) before every other autoload and scene.
##
## KEEP THIS SCRIPT TINY AND STABLE: it is the first autoload, so it always runs from the installed APK,
## never from an update — a change here only reaches players with a new APK.
## Checking and downloading updates lives in UpdateService (which an update can change).

const PACK := "user://update.pck"
const META := "user://update.json"

## Content build of the loaded update, or 0 when the game runs on what the APK ships.
var loaded_build: int = 0


func _init() -> void:
	if not FileAccess.file_exists(PACK):
		return
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(META))
	var build := int(meta.get("build", 0)) if meta is Dictionary else 0
	var min_apk := int(meta.get("min_apk", 1 << 30)) if meta is Dictionary else 1 << 30
	var apk_build := int(ProjectSettings.get_setting("fantasy_kingdom/apk_build", 1))
	var shipped := int(ProjectSettings.get_setting("fantasy_kingdom/build", 0))
	# an update older than the installed APK (a newer APK was installed) or one that needs a newer APK: drop it
	if build <= shipped or min_apk > apk_build:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PACK))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(META))
		return
	if not ProjectSettings.load_resource_pack(PACK, true):
		push_error("Updater: could not load %s" % PACK)
		return
	loaded_build = build
	# translations were loaded from the APK before this ran: load them again from the update
	TranslationServer.clear()
	for path: String in ProjectSettings.get_setting("internationalization/locale/translations", PackedStringArray()):
		var t := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Translation
		if t != null:
			TranslationServer.add_translation(t)
