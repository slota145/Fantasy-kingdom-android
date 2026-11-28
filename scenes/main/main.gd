extends Node2D
## Game scene placeholder: HUD with turn + resources. All player-facing text goes through tr().

@onready var _label: Label = %InfoLabel


func _ready() -> void:
	EventBus.turn_started.connect(func(_t: int) -> void: _refresh())
	EventBus.resources_changed.connect(func(_r: Dictionary) -> void: _refresh())
	%EndTurnButton.pressed.connect(GameState.end_turn)
	%BackButton.pressed.connect(func() -> void: get_tree().change_scene_to_file(Scenes.MAIN_MENU))
	_refresh()


func _refresh() -> void:
	var parts: PackedStringArray = [tr("HUD_TURN") % GameState.turn]
	for key in GameState.RESOURCE_KEYS:
		parts.append("%s: %d" % [tr("RES_" + String(key).to_upper()), GameState.resources.get(key, 0)])
	_label.text = "  |  ".join(parts)
