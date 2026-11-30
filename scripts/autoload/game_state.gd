extends Node
## Session state: the running campaign and its save file (autosaved every turn).

const SAVE_DIR := "user://saves/"
const LEGACY_SAVE_PATH := "user://campaign.json"

var battle_mode: StringName = &"play"   # &"play" or &"benchmark" (read by scenes/battle/battle.tscn)
var campaign: Campaign = null
## A battle the player chose to fight from the map: {army, province, attacker, defender, defense, defender_faction}
var pending_battle: Dictionary = {}
## Set by the battle scene when it ends: {attacker_won, attacker_left, defender_left, mana0, mana1}
var battle_outcome: Dictionary = {}
## Lines for the end-of-turn summary, collected while the player answers AI attacks (also across a battle).
var turn_report: PackedStringArray = []


## Every campaign autosaves into its own slot; copies are frozen snapshots of a campaign (SaveSlots).
var slots := SaveSlots.new(SAVE_DIR)
## The autosave slot of the running campaign ("" = a new one on the next save).
var slot: String = ""


func _ready() -> void:
	slots.migrate(LEGACY_SAVE_PATH)   # the single save file from before slots


func has_save() -> bool:
	return not slots.list().is_empty()


## Call when a new campaign starts: it gets its own slot.
func start_new() -> void:
	slot = slots.new_id()


func save_campaign() -> void:
	if campaign == null:
		return
	if slot == "":
		slot = slots.new_id()
	var data := campaign.to_dict()
	var meta := SaveSlots.summary(data)
	meta["game"] = slot
	slots.write(slot, data, meta)


## Keeps a snapshot of the running campaign in a new slot; play goes on in the autosave slot.
func save_copy() -> bool:
	if campaign == null:
		return false
	if slot == "":
		slot = slots.new_id()
	var data := campaign.to_dict()
	var meta := SaveSlots.summary(data)
	meta["game"] = slot
	meta["copy"] = true
	return slots.write(slots.new_id(), data, meta)


## Loads a slot (the newest when `id` is ""). Loading a copy continues in its campaign's autosave slot.
func load_campaign(id: String = "") -> bool:
	var all := slots.list()
	var meta: Dictionary = {}
	for m: Dictionary in all:
		if id == "" or m["id"] == id:
			meta = m
			break
	if meta.is_empty():
		return false
	var data := slots.read(meta["id"])
	if data.is_empty():
		return false
	campaign = Campaign.from_dict(data)
	slot = str(meta.get("game", meta["id"])) if bool(meta.get("copy", false)) else str(meta["id"])
	return true


## The campaign ended: its autosave goes (copies stay).
func delete_save() -> void:
	if slot != "":
		slots.delete(slot)
	slot = ""
