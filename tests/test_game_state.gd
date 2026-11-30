extends RefCounted

const GameStateScript := preload("res://scripts/autoload/game_state.gd")


func test_save_and_load_campaign() -> String:
	var gs: Node = GameStateScript.new()
	gs.slots = SaveSlots.new("user://test_gs_saves/")   # never touch the player's saves
	for m: Dictionary in gs.slots.list():
		gs.slots.delete(m["id"])
	gs.campaign = Campaign.new_game({"seed": 3, "provinces": 30, "map_type": "pangaea", "ai_count": 2})
	gs.start_new()
	gs.save_campaign()
	var slot: String = gs.slot
	var turn: int = gs.campaign.turn
	if not gs.save_copy():
		return "copy not saved"
	gs.campaign = null
	gs.slot = ""
	var err := ""
	if not (gs.load_campaign(slot) and gs.campaign.turn == turn):
		err = "campaign did not survive save + load"
	var copy := ""
	for m: Dictionary in gs.slots.list():
		if bool(m.get("copy", false)):
			copy = m["id"]
	if err == "" and copy == "":
		err = "the copy is not listed"
	gs.slot = ""
	if err == "" and not (gs.load_campaign(copy) and gs.slot == slot):
		err = "loading a copy must continue in its campaign's slot"
	gs.delete_save()
	if err == "" and (gs.slots.list().size() != 1):
		err = "ending a campaign must delete only its autosave"
	gs.slots.delete(copy)
	gs.free()
	return err
