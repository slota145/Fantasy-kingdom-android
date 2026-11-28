extends Node
## Global game state (current turn, resources). Pure data + small helpers.
## Gameplay rules live in scripts/core/, not here.

const RESOURCE_KEYS: Array[StringName] = [&"gold", &"wood", &"stone", &"food", &"mana"]

var turn: int = 1
var battle_mode: StringName = &"play"   # &"play" or &"benchmark" (read by scenes/battle/battle.tscn)
var resources: Dictionary = {}


func _ready() -> void:
	reset()


func reset() -> void:
	turn = 1
	resources = {&"gold": 100, &"wood": 50, &"stone": 30, &"food": 50, &"mana": 0}


func add_resource(key: StringName, amount: int) -> void:
	assert(key in RESOURCE_KEYS, "Unknown resource: %s" % key)
	resources[key] = resources.get(key, 0) + amount
	EventBus.resources_changed.emit(resources)


func end_turn() -> void:
	EventBus.turn_ended.emit(turn)
	turn += 1
	EventBus.turn_started.emit(turn)
