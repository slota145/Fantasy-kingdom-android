extends SceneTree
## Screenshot a scene (needs a display: xvfb-run on servers).
## xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tools/screenshot.gd -- <scene.tscn> <out.png> [locale] [frames]
## tools/ has .gdignore, so run it via an absolute path: -s "$PWD/tools/screenshot.gd".

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var scene_path := args[0]
	var out := args[1]
	if args.size() > 2:
		TranslationServer.set_locale(args[2])
	if args.has("--campaign"):   # scenes that need a running campaign (the world map)
		root.get_node("GameState").campaign = Campaign.new_game({"seed": 42,
				"provinces": int(args[args.find("--provinces") + 1]) if args.has("--provinces") else 60, "map_type": "continents",
				"continents": 3, "fog": not args.has("--no-fog"),
				"ai_count": int(args[args.find("--ai") + 1]) if args.has("--ai") else 3,
				"race": args[args.find("--race") + 1] if args.has("--race") else "light",
				"pick_start": args.has("--pick"),   # world map: "choose where to start" (the bare world)
				"scenario": args[args.find("--scenario") + 1] if args.has("--scenario") else "normal"})
	if args.has("--blight"):   # world map: the capital's neighbours turned too (undead / demon player)
		var camp = root.get_node("GameState").campaign
		var cap: int = camp.player()["capital"]
		var amount := 0.25
		for q in camp.map.neighbors[cap]:
			camp.owner[q] = 0
			camp.blight[q] = amount
			camp.blight_kind[q] = camp.blight_kind[cap]
			amount = minf(amount + 0.25, 1.0)
	if args.has("--event"):   # world map: a pending random event (key after the flag) shows its popup
		var camp = root.get_node("GameState").campaign
		camp.turn = 10
		camp.random_events.pending.append(camp.random_events.make_event(0, args[args.find("--event") + 1]))
	var fleet_zone := -1
	var fleet_id := -1
	var enemy_zone := -1
	if args.has("--fleet"):   # world map: a fleet with soldiers aboard (and a second one, and an AI fleet) off the coast near the capital
		var camp = root.get_node("GameState").campaign
		var cap: int = camp.player()["capital"]
		var coast := cap if camp.is_coastal(cap) else -1
		var queue: Array = [cap]
		var seen := {cap: true}
		while coast < 0 and not queue.is_empty():
			var u: int = queue.pop_front()
			if camp.is_coastal(u):
				coast = u
				break
			for q in camp.map.neighbors[u]:
				if not seen.has(q):
					seen[q] = true
					queue.append(q)
		fleet_zone = camp.port_zone(coast)
		var ships: Array = camp.ship_roster(0)
		var fl: Dictionary = camp._add_fleet(0, fleet_zone, {ships[0]: 3, ships[1]: 2}, {"knight": 60, "archer": 20})
		fleet_id = fl["id"]
		camp._add_fleet(0, fleet_zone, {ships[2]: 1})
		enemy_zone = camp.map.sea_neighbors[fleet_zone][0]
		camp._add_fleet(1, enemy_zone, {camp.ship_roster(1)[1]: 4})
	var scene := (load(scene_path) as PackedScene).instantiate()
	root.add_child(scene)
	var frames := int(args[3]) if args.size() > 3 else 10
	if args.has("--turns"):   # world map: let the AI play a few turns first
		var camp = root.get_node("GameState").campaign
		for t in 8:
			camp.end_turn()
	for i in frames:
		await process_frame
	if args.has("--stage4"):   # world map: roads, a caravan, a watchtower and a selected spy around the capital
		var camp = root.get_node("GameState").campaign
		for k in ["roads", "trade_routes", "mage_eyes", "espionage"]:
			camp.research.state[0]["done"].append(k)
		camp.research._cache.clear()
		var cap: int = camp.player()["capital"]
		for k in Campaign.RESOURCES:
			camp.factions[0]["res"][k] = 3000.0
		camp.buildings[cap].append("market")
		camp.buildings[cap].append("watchtower")
		var chain: Array[int] = [cap]
		var cur := cap
		for i in 3:
			var nxt := -1
			for q in camp.map.neighbors[cur]:
				if not chain.has(q) and not camp.map.is_sea_route(cur, q):
					nxt = q
			if nxt < 0:
				break
			chain.append(nxt)
			cur = nxt
		for q in chain:
			camp.owner[q] = 0
			camp.roads[q] = 2
		camp.level[cur] = 2
		camp.caravans.routes.append({"faction": 0, "from": cap, "to": cur})
		var sp: Dictionary = camp.spies.recruit(0, cap)
		sp["province"] = camp.map.neighbors[cur][0]
		sp["mp"] = 2
		scene.sel_spy = int(sp["id"])
		scene.selected = int(sp["province"])
		scene._refresh()
		scene.camera.position = scene.view.province_pos(int(sp["province"])) + Vector2(200, 0)
		for i in 4:
			await process_frame
	if args.has("--step") and scene.has_method("_show_step"):   # new game: show step N (1..3)
		scene._show_step(int(args[args.find("--step") + 1]) - 1)
		for i in 20:
			await process_frame
	if args.has("--roads"):   # world map: N provinces around the capital yours, with built roads (no panel)
		var camp = root.get_node("GameState").campaign
		var cap: int = camp.player()["capital"]
		var todo: Array[int] = [cap]
		var done: Array[int] = []
		while not todo.is_empty() and done.size() < int(args[args.find("--roads") + 1]):
			var p: int = todo.pop_front()
			if done.has(p):
				continue
			done.append(p)
			camp.owner[p] = 0
			camp.roads[p] = 2
			for q in camp.map.neighbors[p]:
				if not camp.map.is_sea_route(p, q):
					todo.append(q)
		scene.selected = -1
		scene.sel_spy = -1
		scene._refresh()
		scene.camera.position = scene.view.province_pos(cap)
		for i in 90:
			await process_frame
	if args.has("--capital"):   # world map: centre on faction N's capital (e.g. to see another race's castle)
		var camp = root.get_node("GameState").campaign
		scene.camera.position = scene.view.province_pos(camp.factions[int(args[args.find("--capital") + 1])]["capital"])
		for i in 3:
			await process_frame
	if args.has("--terrain"):   # world map: centre on the first province of that terrain (e.g. desert)
		var camp = root.get_node("GameState").campaign
		var t: String = args[args.find("--terrain") + 1]
		for p in camp.map.province_count:
			if camp.map.terrain[p] == t:
				scene.camera.position = scene.view.province_pos(p)
				break
		for i in 3:
			await process_frame
	if args.has("--river"):   # world map: centre on the mouth of river N
		var camp = root.get_node("GameState").campaign
		var r: PackedVector2Array = camp.map.rivers[int(args[args.find("--river") + 1]) % camp.map.rivers.size()]
		scene.camera.position = r[r.size() - 1] * WorldMapView.CELL_PX
		for i in 3:
			await process_frame
	if fleet_zone >= 0:   # select the fleet (and with --fleet-plan, plan a voyage to the AI fleet's zone)
		scene._select_zone(fleet_zone, fleet_id)
		if args.has("--fleet-battle"):   # at war with the AI fleet: confirm the voyage → the naval pre-battle dialog
			scene.campaign.diplomacy.declare_war(0, 1)
			scene._on_tap(scene.view.zone_pos(enemy_zone) + Vector2(0, 40))
			scene._on_tap(scene.view.zone_pos(enemy_zone) + Vector2(0, 40))
			for i in 30:
				await process_frame
		if args.has("--fleet-plan"):
			scene._on_tap(scene.view.zone_pos(enemy_zone) + Vector2(0, 30))
		if args.has("--fleet-land"):   # tap the first lit coast once: the landing panel
			var sites: Array = scene.campaign.landing_sites(scene.campaign.fleet_by_id(fleet_id))
			sites.sort_custom(func(a: int, b: int) -> bool: return scene.campaign.owner[a] > scene.campaign.owner[b])
			scene._on_tap(scene.view.province_pos(sites[sites.size() - 1]))
		scene.camera.position = scene.view.zone_pos(fleet_zone)
		for i in 3:
			await process_frame
	if args.has("--zoom"):   # world map: camera zoom (e.g. 0.3 to see a whole continent)
		var z := float(args[args.find("--zoom") + 1])
		scene.camera.zoom = Vector2(z, z)
		for i in 3:
			await process_frame
	if args.has("--invade"):   # world map: week of invasion, invaders in a province next to the capital (selected)
		var camp = root.get_node("GameState").campaign
		var cap: int = camp.player()["capital"]
		for q in camp.map.neighbors[cap]:
			if camp.owner[q] == -1:
				camp.owner[q] = 0
				break
		camp.turn = 15
		camp.week_event = "invasion"
		var p: int = camp._invade(0, 10)
		scene.selected = p
		scene._refresh()
		scene.camera.position = scene.view.province_pos(p)
		for i in 3:
			await process_frame
	if args.has("--raid"):   # world map: the pre-battle dialog of a raid on a free neighbour of the capital
		var camp = root.get_node("GameState").campaign
		var cap: int = camp.player()["capital"]
		for q in camp.map.neighbors[cap]:
			if camp.owner[q] == -1:
				scene._pre_battle(camp.army_of(0, cap)["id"], q, true)
				break
		for i in 3:
			await process_frame
	if args.has("--hero") or args.has("--tavern") or args.has("--hero-panel"):   # world map: heroes (a level to choose)
		for i in 3:
			await process_frame
		var camp = root.get_node("GameState").campaign
		var cap: int = camp.player()["capital"]
		var h: Dictionary = camp.heroes.of_faction(0)[0]
		camp.heroes.gain_xp(h, 30.0)
		camp.heroes.choose_perk(h["id"], h["offer"][0])
		camp.factions[0]["res"]["mana"] = 200.0
		camp.buildings[cap].append("mage_tower")
		camp.buildings[cap].append("tavern")
		if args.has("--hero"):
			scene._heroes_screen.open_hero(camp, h["id"], h["army"])
			if args.has("--book"):   # the hero's spellbook opened
				scene._heroes_screen._open_book(false)
		elif args.has("--tavern"):
			scene._heroes_screen.open_tavern(camp, cap)
		else:
			scene.selected = cap
			scene._refresh()
			scene.camera.position = scene.view.province_pos(cap)
		for i in 3:
			await process_frame
	if args.has("--research") or args.has("--research-bar"):   # world map: technologies (a few known, one being researched)
		for i in 3:
			await process_frame
		var camp = root.get_node("GameState").campaign
		for k in ["iron_plough", "drill", "chainmail", "mana_crystals"]:
			camp.research.state[0]["done"].append(k)
		camp.research._cache.clear()
		camp.research.choose(0, "coinage")
		camp.research.state[0]["points"] = 9.0
		if args.has("--research"):
			scene._research_screen.open(camp)
		else:
			scene._refresh()
		for i in 3:
			await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
