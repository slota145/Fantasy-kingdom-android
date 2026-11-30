extends RefCounted
## Save slots: write / list / read / delete, newest first, summaries, migration of the old single save.

const DIR := "user://test_saves/"


func _fresh() -> SaveSlots:
	var s := SaveSlots.new(DIR)
	var d := DirAccess.open(DIR)
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + f))
	return s


func _campaign_dict(turn: int, race: String) -> Dictionary:
	return {"config": {"race": race, "difficulty": 2}, "turn": turn, "owner": [0, 0, 1, -1, 0],
			"factions": [{"id": 0, "alive": true}, {"id": 1, "alive": true}, {"id": 2, "alive": false}]}


func test_write_list_read_delete() -> String:
	var s := _fresh()
	var a := s.new_id()
	s.write(a, _campaign_dict(3, "orcs"), SaveSlots.summary(_campaign_dict(3, "orcs")))
	var b := s.new_id()
	if a == b:
		return "ids must differ"
	s.write(b, _campaign_dict(9, "undead"), {"copy": true})
	var all := s.list()
	if all.size() != 2:
		return "expected 2 slots, got %d" % all.size()
	if int(s.read(a)["turn"]) != 3:
		return "read back the wrong campaign"
	s.delete(a)
	if s.exists(a) or s.list().size() != 1:
		return "delete left the slot"
	s.delete(b)
	return "" if s.list().is_empty() else "slots left"


func test_newest_first() -> String:
	var s := _fresh()
	for i in 3:
		var id := s.new_id()
		s.write(id, _campaign_dict(i + 1, "light"), {})
	var all := s.list()
	for i in all.size() - 1:
		if int(all[i]["time"]) < int(all[i + 1]["time"]):
			return "not sorted newest first"
	# same second: the later id (higher suffix) comes first
	return "" if int(s.read(all[0]["id"])["turn"]) == 3 else "newest slot is not first"


func test_summary() -> String:
	var m := SaveSlots.summary(_campaign_dict(15, "dwarves"))
	if m["race"] != "dwarves" or int(m["provinces"]) != 3 or int(m["rivals"]) != 1:
		return "wrong summary %s" % m
	return "" if int(m["week"]) == 3 and int(m["difficulty"]) == 2 else "wrong week/difficulty %s" % m


func test_migrate_old_save() -> String:
	var s := _fresh()
	var old := "user://test_old_campaign.json"
	var f := FileAccess.open(old, FileAccess.WRITE)
	f.store_string(JSON.stringify(_campaign_dict(8, "demons")))
	f.close()
	var id := s.migrate(old)
	if id == "" or FileAccess.file_exists(old):
		return "old save not moved"
	var all := s.list()
	if all.size() != 1 or all[0]["race"] != "demons" or int(all[0]["turn"]) != 8:
		return "migrated slot has no summary: %s" % [all]
	s.delete(id)
	return "" if s.migrate(old) == "" else "migrating a missing file must do nothing"
