extends SceneTree
## Drives the naval UI headless: build a port and a ship in the city screen, select the fleet with a tap,
## embark the army, sail (plan + confirm taps), land on a free coast (tap twice → pre-battle → auto-resolve),
## then save, load and check the map shows the fleet again.
## godot --headless --path . -s res://tests/e2e_naval_ui.gd   (prints "E2E naval: OK")

var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("E2E naval ", what, ": ", "ok" if cond else "FAILED")
	_ok = _ok and cond


## The first Button under `n` whose text starts with `prefix` (and, if `near` is set, that shares a parent
## with a Label saying `near`).
func _find_button(n: Node, prefix: String, near: String = "") -> Button:
	var caption := (n as Button).text if n is Button else ""
	if n is Button and caption == "":
		caption = String(n.get_meta("caption", ""))   # icon buttons (UiKit) keep their caption in a label
	if n is Button and caption.begins_with(prefix) and not (n as Button).disabled:
		if near == "" or n.get_parent().get_children().any(func(x: Node) -> bool: return x is Label and (x as Label).text == near):
			return n
	for ch in n.get_children():
		var b := _find_button(ch, prefix, near)
		if b != null:
			return b
	return null


func _run() -> void:
	TranslationServer.set_locale("en")
	var gs: Node = root.get_node("GameState")
	gs.campaign = Campaign.new_game({"seed": 42, "provinces": 60, "map_type": "continents", "continents": 3, "ai_count": 3})
	var c: Campaign = gs.campaign
	for k in c.player()["res"]:
		c.player()["res"][k] = 2000.0
	var coast: int = c.player()["capital"]
	if not c.is_coastal(coast):
		for q in c.map.neighbors[coast]:
			if c.is_coastal(q):
				coast = q
				c.owner[q] = 0
				break
	var scene: Node = (load("res://scenes/world/world_map.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame

	# 1. the port (build tab), then a transport (ships tab)
	scene._city.open(c, coast, "build")
	var b := _find_button(scene._city, tr("CITY_BUILD"), tr("BUILD_PORT"))
	_check(b != null, "port button")
	if b:
		b.pressed.emit()
	_check((c.buildings[coast] as Array).has("port"), "port built")
	scene._city.open(c, coast, "ships")
	var transport: String = c.ship_roster(0)[0]
	b = _find_button(scene._city, tr("CITY_BUILD_SHIPS") % 5)
	_check(b != null, "build ships button")
	if b:
		b.pressed.emit()
	scene._city.visible = false
	var z := c.port_zone(coast)
	var fl := c.fleet_at(0, z)
	_check(not fl.is_empty() and int(fl["ships"].get(transport, 0)) == 5, "5 transports in the harbour")
	if fl.is_empty():
		quit(1)
		return
	fl["mp"] = Campaign.FLEET_MOVE_POINTS   # as next turn
	var army: Dictionary = c.army_of(0, c.player()["capital"])
	army["province"] = coast
	army["units"] = {"knight": 120, "archer": 40}
	army["mp"] = Campaign.MOVE_POINTS

	# 2. tap the fleet: selected, zones light up; embark from the fleet panel
	scene._refresh()
	scene._on_tap(scene.view.zone_pos(z))
	_check(scene.sel_fleet == fl["id"], "fleet selected by tap")
	scene._embark_from_fleet(fl["id"])
	if scene._popup.visible and scene._popup_list.get_child_count() > 0:
		(scene._popup_list.get_child(0) as Button).pressed.emit()
	_check(AutoBattle.count(fl["cargo"]) == 160 and c.army_by_id(army["id"]).is_empty(), "army embarked")

	# 3. sail to a reachable zone with a free coast (plan tap + confirm tap)
	var dest := -1
	var site := -1
	var reach := c.fleet_reachable(fl)
	for zz: int in reach:
		if zz == z or not c.hostile_fleets(0, zz).is_empty():
			continue
		for p in c.map.sea_coasts[zz]:
			if c.owner[p] == -1 and c.garrison[p] < 30:
				dest = zz
				site = p
				break
		if dest >= 0:
			break
	_check(dest >= 0, "a zone with a free coast in reach")
	if dest < 0:
		quit(1)
		return
	scene._on_tap(scene.view.zone_pos(dest))
	_check(scene.fleet_target == dest and not scene.fleet_path.is_empty(), "voyage planned")
	scene._on_tap(scene.view.zone_pos(dest))
	for i in 60:
		await process_frame
	_check(int(fl["zone"]) == dest, "fleet sailed")

	# 4. land: tap the lit coast twice → pre-battle dialog → auto-resolve
	scene._on_tap(scene.view.province_pos(site))
	_check(scene.land_target == site, "landing site picked")
	scene._on_tap(scene.view.province_pos(site))
	_check(scene._popup.visible, "pre-battle dialog")
	var landing := -1
	for a in c.armies:
		if a["faction"] == 0 and a.has("landing"):
			landing = a["id"]
	_check(landing >= 0, "landing army ashore")
	scene._auto_battle(landing, site)
	await process_frame
	print("E2E naval result: ", scene._popup_label.text.replace("\n", " | "))
	_check(c.owner[site] == 0, "coast conquered from the sea")
	scene._popup.visible = false

	# 5. a sea battle: an enemy fleet next door, at war → tap it twice → the naval pre-battle dialog → auto-resolve
	var foe_zone: int = c.map.sea_neighbors[dest][0]
	c.diplomacy.declare_war(0, 1)
	var foe := c._add_fleet(1, foe_zone, {c.ship_roster(1)[0]: 1})
	fl["mp"] = Campaign.FLEET_MOVE_POINTS
	fl["ships"][c.ship_roster(0)[1]] = 3
	scene._select_zone(dest, fl["id"])
	scene._on_tap(scene.view.zone_pos(foe_zone) + Vector2(0, 40))
	scene._on_tap(scene.view.zone_pos(foe_zone) + Vector2(0, 40))
	for i in 10:
		await process_frame
	_check(scene._popup.visible and scene._popup_label.text.begins_with(tr("NAVAL_TITLE")), "naval pre-battle dialog")
	scene._naval_auto(fl["id"], foe_zone)
	print("E2E naval sea battle: ", scene._popup_label.text.replace("\n", " | "))
	_check(not c.fleets.has(foe) and int(fl["zone"]) == foe_zone, "enemy fleet sunk")
	scene._popup.visible = false
	dest = foe_zone

	# 6. save, load: the fleet is back on the map
	gs.save_campaign()
	var n_fleets := c.fleets.size()
	scene.queue_free()
	await process_frame
	gs.campaign = null
	_check(gs.load_campaign() and gs.campaign.fleets.size() == n_fleets, "fleets saved and loaded")
	var scene2: Node = (load("res://scenes/world/world_map.tscn") as PackedScene).instantiate()
	root.add_child(scene2)
	await process_frame
	_check(scene2.view.fleet_at(scene2.view.zone_pos(dest)) == fl["id"], "fleet drawn after loading")
	print("E2E naval: ", "OK" if _ok else "FAILED")
	quit(0 if _ok else 1)
