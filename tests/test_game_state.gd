extends RefCounted

const GameStateScript := preload("res://scripts/autoload/game_state.gd")


func test_reset_sets_turn_one() -> String:
	var gs: Node = GameStateScript.new()
	gs.reset()
	var ok: bool = gs.turn == 1 and gs.resources[&"gold"] == 100
	gs.free()
	return "" if ok else "reset() should set turn=1 and gold=100"
