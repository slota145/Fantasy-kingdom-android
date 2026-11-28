extends RefCounted

const GameStateScript := preload("res://scripts/autoload/game_state.gd")


func test_save_and_load_campaign() -> String:
	var gs: Node = GameStateScript.new()
	var path: String = GameStateScript.SAVE_PATH
	var had_save := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_string(path) if had_save else ""
	gs.campaign = Campaign.new_game({"seed": 3, "provinces": 30, "map_type": "pangaea", "ai_count": 2})
	gs.save_campaign()
	var turn: int = gs.campaign.turn
	gs.campaign = null
	var ok: bool = gs.load_campaign() and gs.campaign.turn == turn
	if had_save:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(backup)
	else:
		gs.delete_save()
	gs.free()
	return "" if ok else "campaign did not survive save + load"
