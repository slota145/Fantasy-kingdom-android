extends RefCounted
## Big games: map sizes offered in the new game setup fit phone GPUs; many opponents get distinct colours.

const MAX_TEXTURE := 4096   # common mobile GPU limit (the smooth province map is map width x 4 px)


func test_setup_sizes_fit_phone_textures() -> String:
	var consts := (load("res://scenes/ui/new_game.gd") as GDScript).get_script_constant_map()
	var biggest := int(consts["SIZE_MAX"])
	for s: Array in consts["SIZES"]:
		biggest = maxi(biggest, int(s[1]))
	for t: String in MapGenerator.LAND_FRACTION:
		var d := MapGenerator.dimensions(biggest, t)
		if d.x * 4 > MAX_TEXTURE or d.y * 4 > MAX_TEXTURE:
			return "%d provinces on %s: %dx%d cells is too big for the smooth texture" % [biggest, t, d.x, d.y]
	return ""


func test_many_opponents_have_distinct_colours() -> String:
	for race: String in ["light", "wood_elves", "demons"]:
		var c := Campaign.new_game({"seed": 3, "provinces": 120, "map_type": "pangaea", "ai_count": Campaign.MAX_AI,
				"race": race, "fog": true})
		if c.factions.size() != Campaign.MAX_AI + 1:
			return "%d factions instead of %d" % [c.factions.size(), Campaign.MAX_AI + 1]
		var seen := {}
		for f in c.factions:
			var col: String = f["color"]
			if seen.has(col):
				return "%s: colour %s used twice" % [race, col]
			seen[col] = true
		var caps := {}
		for f in c.factions:
			caps[f["capital"]] = true
		if caps.size() != c.factions.size():
			return "two factions share a capital"
	return ""


func test_ai_palette_skips_the_player_colour() -> String:
	if Campaign.ai_palette("#2f9b4f").has("#2f9b4f"):
		return "the wood elves' green should not go to an AI"
	if Campaign.ai_palette("#3f6fe0").size() < Campaign.MAX_AI:
		return "not enough colours left for %d opponents" % Campaign.MAX_AI
	return ""


func test_many_opponents_play_turns() -> String:
	var c := Campaign.new_game({"seed": 11, "provinces": 160, "map_type": "continents", "continents": 4,
			"ai_count": Campaign.MAX_AI, "race": "orcs", "fog": true})
	for i in 4:
		c.end_turn()
	if c.turn < 2:
		return "turns did not advance"
	return ""
