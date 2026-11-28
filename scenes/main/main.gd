extends Node2D
## Entry scene. For now: a placeholder HUD showing turn + resources.

@onready var _label: Label = %InfoLabel


func _ready() -> void:
	EventBus.turn_started.connect(func(_t: int) -> void: _refresh())
	EventBus.resources_changed.connect(func(_r: Dictionary) -> void: _refresh())
	%EndTurnButton.pressed.connect(GameState.end_turn)
	_refresh()


func _refresh() -> void:
	var parts: PackedStringArray = ["Tura %d" % GameState.turn]
	for key in GameState.RESOURCE_KEYS:
		parts.append("%s: %d" % [key, GameState.resources.get(key, 0)])
	_label.text = "  |  ".join(parts)
