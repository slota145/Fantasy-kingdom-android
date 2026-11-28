extends Node
## Session state: the running campaign and its save file (autosaved every turn).

const SAVE_PATH := "user://campaign.json"

var battle_mode: StringName = &"play"   # &"play" or &"benchmark" (read by scenes/battle/battle.tscn)
var campaign: Campaign = null
## A battle the player chose to fight from the map: {army, province, attacker, defender, defense, defender_faction}
var pending_battle: Dictionary = {}
## Set by the battle scene when it ends: {attacker_won, attacker_left, defender_left, mana0, mana1}
var battle_outcome: Dictionary = {}
## Lines for the end-of-turn summary, collected while the player answers AI attacks (also across a battle).
var turn_report: PackedStringArray = []


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_campaign() -> void:
	if campaign == null:
		return
	var f := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		push_error("Cannot write save")
		return
	f.store_string(JSON.stringify(campaign.to_dict()))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".tmp"), ProjectSettings.globalize_path(SAVE_PATH))


func load_campaign() -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not (data is Dictionary):
		return false
	campaign = Campaign.from_dict(data)
	return true


func delete_save() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
