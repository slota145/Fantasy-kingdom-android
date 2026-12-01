extends Node2D
## The strategic map screen.
## Tap a province: its panel (build, upgrade, recruit). Tap your army: it is selected and the provinces it
## reaches this turn light up. Tap any province: the route is drawn (numbers = turn of arrival); tap it again
## or press the button to march. Long routes continue by themselves next turns through your own land; at a
## foreign province the army stops and you choose: fight the battle yourself, auto-resolve, or hold back.
## At sea (docs/naval.md): tap a sea zone or a fleet: your fleet there is selected, the zones it reaches and
## the coasts it can land on light up; tap a zone to plan the voyage, again to sail; tap a lit coast twice to
## land. The panel embarks armies from the coasts beside the fleet, lands them, splits and merges fleets.

const PANEL_W := 420.0

var campaign: Campaign
var view: WorldMapView
var camera: TouchCamera
var selected: int = -1
var sel_army: int = -1
var plan_target: int = -1
var plan_path := PackedInt32Array()
var sel_zone: int = -1      # sea zone shown in the panel (-1 = a province is)
var sel_fleet: int = -1
var fleet_target: int = -1  # planned voyage
var fleet_path := PackedInt32Array()
var land_target: int = -1   # coast tapped once to land the selected fleet's soldiers
var dive_target: int = -1   # sea zone tapped once to walk the selected Tidefolk army into the sea
var sel_spy: int = -1       # the player's selected spy (taps on provinces in reach move it)

var _busy: bool = false
var _top: HBoxContainer
var _res_labels: Dictionary = {}
var _turn_label: Label
var _panel: PanelContainer
var _panel_box: VBoxContainer
var _popup: PanelContainer
var _popup_label: Label
var _popup_buttons: HBoxContainer
var _city: CityScreen
var _heroes_screen: HeroScreen
var _research_screen: ResearchScreen
var _tech_button: Button
var _tech_prompt := false   # a technology was learned this turn and nothing new is chosen: offer the tree
var _diplo: DiplomacyScreen
var _split_panel: PanelContainer
var _split_box: VBoxContainer
var _split_sliders: Dictionary = {}
var _popup_list: VBoxContainer
var _event_panel: PanelContainer
var _event_picture: TextureRect
var _event_title: Label
var _event_text: Label
var _event_choices: VBoxContainer
var _after_events: Callable   # what happens once every pending event is answered
var _picking := false   # "choose where to start": the bare world, a tap picks the player's capital
var _pick_banner: Control
var _hud_parts: Array[Control] = []   # hidden while picking


func _ready() -> void:
	campaign = GameState.campaign
	if campaign == null:
		get_tree().change_scene_to_file.call_deferred(Scenes.MAIN_MENU)
		return
	RenderingServer.set_default_clear_color(Color("#2d5fae"))
	_picking = bool(campaign.config.get("pick_start", false)) and not campaign.config.has("start")
	if _picking:
		_clear_for_pick()
	view = WorldMapView.new()
	add_child(view)
	view.setup(campaign)
	camera = TouchCamera.new()
	camera.bounds = Rect2(Vector2.ZERO, view.world_size())
	camera.position = view.province_pos(campaign.player()["capital"])
	camera.zoom = Vector2(0.9, 0.9)
	# the map is big: let the player see a whole continent (on the biggest maps, the whole world's height)
	camera.min_zoom = minf(0.15, 720.0 / view.world_size().y)
	add_child(camera)
	camera.tapped.connect(_on_tap)
	_build_hud()
	selected = campaign.player()["capital"]
	if _picking:
		_start_pick()
		return
	if not GameState.pending_battle.is_empty():
		_return_from_battle()
	elif campaign.ending_turn:
		_continue_turn.call_deferred()   # the app was closed while the AI's attacks were being answered
	elif not campaign.random_events.pending.is_empty():
		_run_events.call_deferred(Callable())   # the app was closed before the events were answered
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		GameState.save_campaign()


# ------------------------------------------------------------------ choosing where to start

## The world as it is before anybody rules it: no kingdoms, armies or ships (this campaign is only a
## preview; the real one is made again from the same world once the player has picked).
func _clear_for_pick() -> void:
	var c := campaign
	c.owner.fill(-1)
	c.armies.clear()
	c.fleets.clear()
	c.invaders.clear()
	c.blight.fill(0.0)
	for p in c.map.province_count:
		c.level[p] = 1
		c.buildings[p] = []
	c.heroes.heroes.clear()
	c.spies.spies.clear()


func _start_pick() -> void:
	for n in _hud_parts:
		n.visible = false
	_panel.visible = false
	selected = -1
	camera.position = view.world_size() * 0.5
	var fit := minf(1280.0 / view.world_size().x, 720.0 / view.world_size().y) * 0.95
	camera.zoom = Vector2.ONE * clampf(fit, camera.min_zoom, 0.9)
	_pick_banner = PanelContainer.new()
	_pick_banner.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.17, 0.9)))
	_pick_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_pick_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pick_banner.offset_top = 10
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_pick_banner.add_child(row)
	row.add_child(UiKit.icon_rect("city", 40))
	var l := UiKit.label(tr("PICK_TAP"), 22, Color(1.0, 0.92, 0.6))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	row.add_child(_make_button(tr("PICK_RANDOM"), func() -> void:
		var cands := campaign.start_candidates()
		_pick_tapped(cands[randi() % cands.size()])))
	_popup.get_parent().add_child(_pick_banner)
	_refresh()


func _pick_tapped(p: int) -> void:
	if p < 0:
		return
	selected = p
	_refresh()
	if not campaign.start_candidates().has(p):
		_show_popup(tr("PICK_BAD"), [["OK", _close_popup]])
		return
	var terrain := tr(GameData.terrain(campaign.map.terrain[p])["name_key"])
	_show_popup(tr("PICK_CONFIRM") % [campaign.map.names[p], terrain], [
		[tr("PROV_CANCEL"), func() -> void:
			_close_popup()
			selected = -1
			_refresh()],
		[tr("PICK_YES"), func() -> void: _begin_at(p)]])


## The real campaign: the same settings and world, the player's capital where they tapped.
func _begin_at(p: int) -> void:
	var cfg := campaign.config.duplicate(true)
	cfg["start"] = p
	GameState.campaign = Campaign.new_game(cfg, campaign.map)
	GameState.save_campaign()
	get_tree().change_scene_to_file(Scenes.GAME)


# ------------------------------------------------------------------ input

func _on_tap(world_pos: Vector2) -> void:
	if _picking:
		if not _popup.visible:
			_pick_tapped(view.province_at(world_pos))
		return
	if _popup.visible or _busy or _city.visible or _heroes_screen.visible or _research_screen.visible or _split_panel.visible or _diplo.visible or _event_panel.visible:
		return
	var p := view.province_at(world_pos)
	var hit := view.fleet_at(world_pos)
	var z := view.zone_at(world_pos)
	var spy_hit := view.spy_at(world_pos)
	if spy_hit >= 0 and spy_hit != sel_spy:   # a spy marker: select it
		sel_spy = spy_hit
		sel_fleet = -1
		sel_zone = -1
		_deselect_army()
		selected = int(campaign.spies.by_id(spy_hit)["province"])
		_refresh()
		return
	if sel_spy >= 0:
		var sp := campaign.spies.by_id(sel_spy)
		if not sp.is_empty() and p >= 0 and p != int(sp["province"]) and campaign.spies.reachable(sp).has(p):
			campaign.spies.move(sel_spy, p)
			selected = p
			GameState.save_campaign()
			_refresh()
			return
		sel_spy = -1
		if not sp.is_empty() and p == int(sp["province"]):
			selected = p
			_refresh()
			return
	if hit >= 0:   # a fleet marker (it may hang over the coast)
		z = campaign.fleet_by_id(hit)["zone"]
		p = -1
	if sel_fleet >= 0 and _fleet_tap(p, z, hit):
		return
	if z >= 0 and sel_army >= 0 and hit < 0 and campaign.can_dive(campaign.army_by_id(sel_army), z):
		if z == dive_target:
			_dive()   # second tap on the same zone confirms
		else:
			_clear_plan()
			dive_target = z
			selected = campaign.army_by_id(sel_army)["province"]
			_refresh()
		return
	if z >= 0:
		_select_zone(z, hit)
		return
	sel_fleet = -1
	sel_zone = -1
	land_target = -1
	if sel_army >= 0:
		var a := campaign.army_by_id(sel_army)
		if a.is_empty():
			_deselect_army()
		elif p >= 0 and p == plan_target:
			_march()   # second tap on the same target confirms
			return
		elif p == a["province"]:
			# tap the army's province again: the next of your armies there, after the last one put them down
			var here := _player_armies(p)
			var idx := here.find(a)
			_deselect_army()
			if idx >= 0 and idx < here.size() - 1:
				sel_army = here[idx + 1]["id"]
			selected = p
			_refresh()
			return
		elif p >= 0:
			var path := campaign.find_path(0, a["province"], p)
			selected = p
			if path.is_empty():
				plan_target = -1
				plan_path = PackedInt32Array()
			else:
				plan_target = p
				plan_path = path
			_refresh()
			return
	selected = p
	sel_army = -1
	if p >= 0:
		var here := _player_armies(p)
		for a in here:   # the first one that can still move, else the first
			if int(a["mp"]) > 0:
				sel_army = a["id"]
				break
		if sel_army < 0 and not here.is_empty():
			sel_army = here[0]["id"]
	_clear_plan()
	_refresh()


## A tap while a fleet is selected: plan / confirm a voyage, pick another fleet in its zone, or a coast to land
## on. Returns false when the tap is not for the fleet (the fleet is then put down).
func _fleet_tap(p: int, z: int, hit: int) -> bool:
	var fl := campaign.fleet_by_id(sel_fleet)
	if fl.is_empty():
		sel_fleet = -1
		return false
	if z >= 0:
		land_target = -1
		if z == fleet_target:
			_sail()   # second tap on the same zone confirms
			return true
		if z == fl["zone"]:
			var here := _player_fleets(z)
			var hit_fleet := campaign.fleet_by_id(hit)
			if not hit_fleet.is_empty() and hit_fleet["faction"] == 0 and hit != sel_fleet:
				sel_fleet = hit
			else:   # the next of your fleets here, after the last one put them down
				var idx := here.find(fl)
				sel_fleet = here[idx + 1]["id"] if idx >= 0 and idx < here.size() - 1 else -1
			sel_zone = z
			_clear_fleet_plan()
			_refresh()
			return true
		sel_zone = z
		var path := campaign.find_fleet_path(0, fl["zone"], z)
		fleet_target = z if not path.is_empty() else -1
		fleet_path = path
		_refresh()
		return true
	if p >= 0 and campaign.landing_sites(fl).has(p):
		_clear_fleet_plan()
		if p == land_target:
			_land(sel_fleet, p)
		else:
			land_target = p
			selected = p
			_refresh()
		return true
	return false


func _select_zone(z: int, hit: int = -1) -> void:
	sel_army = -1
	selected = -1
	_clear_plan()
	_clear_fleet_plan()
	land_target = -1
	sel_zone = z
	sel_fleet = -1
	var here := _player_fleets(z)
	var hit_fleet := campaign.fleet_by_id(hit)
	if not hit_fleet.is_empty() and hit_fleet["faction"] == 0:
		sel_fleet = hit
	else:
		for fl in here:   # the first one that can still sail, else the first
			if int(fl["mp"]) > 0:
				sel_fleet = fl["id"]
				break
		if sel_fleet < 0 and not here.is_empty():
			sel_fleet = here[0]["id"]
	_refresh()


func _player_fleets(z: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for fl in campaign.fleets_in(z):
		if fl["faction"] == 0:
			out.append(fl)
	return out


func _clear_fleet_plan() -> void:
	fleet_target = -1
	fleet_path = PackedInt32Array()


func _deselect_fleet() -> void:
	sel_fleet = -1
	sel_zone = -1
	land_target = -1
	_clear_fleet_plan()


func _player_armies(p: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for a in campaign.armies_in(p):
		if a["faction"] == 0:
			out.append(a)
	return out


func _deselect_army() -> void:
	sel_army = -1
	_clear_plan()


func _clear_plan() -> void:
	dive_target = -1
	plan_target = -1
	plan_path = PackedInt32Array()


## Cycles through your armies and fleets that can still move and centres the camera on the next one.
func _next_army() -> void:
	var ready: Array[Dictionary] = []   # {army} or {fleet}
	for a in campaign.armies:
		if a["faction"] == 0 and int(a["mp"]) > 0 and not a.has("landing"):
			ready.append({"army": a})
	for fl in campaign.fleets:
		if fl["faction"] == 0 and int(fl["mp"]) > 0:
			ready.append({"fleet": fl})
	if ready.is_empty():
		return
	var idx := 0
	for i in ready.size():
		if (ready[i].has("army") and ready[i]["army"]["id"] == sel_army and sel_fleet < 0) \
				or (ready[i].has("fleet") and ready[i]["fleet"]["id"] == sel_fleet):
			idx = (i + 1) % ready.size()
	var pick: Dictionary = ready[idx]
	if pick.has("fleet"):
		var fl: Dictionary = pick["fleet"]
		_select_zone(fl["zone"], fl["id"])
		camera.position = view.zone_pos(fl["zone"])
		return
	var a: Dictionary = pick["army"]
	_deselect_fleet()
	sel_army = a["id"]
	selected = a["province"]
	_clear_plan()
	camera.position = view.province_pos(selected)
	_refresh()


# ------------------------------------------------------------------ marching and battles

func _march() -> void:
	if sel_army < 0 or plan_path.is_empty():
		return
	var a := campaign.army_by_id(sel_army)
	var start: int = a["province"]
	var snapshot := a.duplicate(true)
	var r := campaign.order(sel_army, plan_path)
	sel_army = r.get("army", sel_army)
	_clear_plan()
	var walked: Array = r.get("moved", [])
	if not walked.is_empty():
		Sound.play(&"army_move")
		_busy = true
		var pts := PackedVector2Array([view.province_pos(start)])
		for p: int in walked:
			pts.append(view.province_pos(p))
		view.refresh(selected, PackedInt32Array(), _visibility(), -1, sel_army)
		await view.animate_army(snapshot, pts)
		_busy = false
		selected = walked[walked.size() - 1]
	GameState.save_campaign()
	_refresh()
	if r.get("battle", -1) >= 0:
		_pre_battle(sel_army, r["battle"])


func _pre_battle(army_id: int, target: int, raid: bool = false) -> void:
	var a := campaign.army_by_id(army_id)
	raid = raid and not a.has("landing")
	var def := campaign.defenders(target, 0)
	var mine := AutoBattle.power(a["units"]) * campaign.heroes.auto_factor(campaign.heroes.of_army(army_id))
	var theirs := AutoBattle.power(def, campaign.owner[target] >= 0) * (1.0 + campaign.defense_bonus(target, a["units"])) \
			* campaign.heroes.auto_factor(campaign.heroes.defending_hero(target, 0))
	var ratio := mine / maxf(theirs, 0.001)
	var odds := "ODDS_GOOD" if ratio > 1.4 else ("ODDS_EVEN" if ratio > 0.8 else "ODDS_BAD")
	var lines: PackedStringArray = [tr("PREBATTLE_RAID_TITLE" if raid else "PREBATTLE_TITLE") % campaign.map.names[target],
			tr("PREBATTLE_YOURS") % _units_text(a["units"]),
			tr("PREBATTLE_THEIRS") % [_faction_name(campaign.defender_faction(target, 0)), _units_text(def)]]
	if campaign.defense_bonus(target) > 0.0:
		lines.append(tr("PREBATTLE_WALLS"))
	if a.has("landing"):
		lines.append(tr("PREBATTLE_LANDING"))
	if raid:
		lines.append(tr("PREBATTLE_RAID_LOOT") % _res_text(campaign.raid_loot(target)))
	lines.append(tr(odds))
	lines.append(_hero_line(campaign.heroes.of_army(army_id)))
	var buttons: Array = [
		[tr("PREBATTLE_FIGHT"), func() -> void: _fight(army_id, target, raid)],
		[tr("PREBATTLE_AUTO"), func() -> void: _auto_battle(army_id, target, raid)]]
	if not a.has("landing"):   # switch between conquest and a raid for loot
		buttons.append([tr("PREBATTLE_TO_CONQUEST" if raid else "PREBATTLE_TO_RAID"), func() -> void:
			_pre_battle(army_id, target, not raid)])
	buttons.append(
		[tr("PREBATTLE_HOLD"), func() -> void:
			var held := campaign.army_by_id(army_id)
			if held.has("landing"):
				var fid: int = held["landing"]
				campaign.cancel_landing(army_id)   # back aboard
				sel_army = -1
				var fl := campaign.fleet_by_id(fid)
				if not fl.is_empty():
					_select_zone(fl["zone"], fid)
				GameState.save_campaign()
			elif not held.is_empty():
				held["path"] = []
			_popup.visible = false
			_refresh()])
	_show_popup("\n".join(lines), buttons)


func _fight(army_id: int, target: int, raid: bool = false) -> void:
	var a := campaign.army_by_id(army_id)
	GameState.pending_battle = {"army": army_id, "province": target, "attacker": a["units"].duplicate(),
			"defender": campaign.defenders(target, 0), "defense": campaign.defense_bonus(target),
			"defender_faction": campaign.defender_faction(target, 0), "raid": raid,
			"hero0": int(campaign.heroes.of_army(army_id).get("id", -1)),
			"hero1": int(campaign.heroes.defending_hero(target, 0).get("id", -1))}
	GameState.battle_outcome = {}
	GameState.battle_mode = &"campaign"
	GameState.save_campaign()
	get_tree().change_scene_to_file(Scenes.BATTLE)


func _auto_battle(army_id: int, target: int, raid: bool = false) -> void:
	_popup.visible = false
	var r := campaign.attack(army_id, target, {}, raid)
	_after_battle(r)


## Back from a battle the player fought: apply its outcome (or nothing, if the app was closed mid-battle).
func _return_from_battle() -> void:
	var pb := GameState.pending_battle
	var out := GameState.battle_outcome
	GameState.pending_battle = {}
	GameState.battle_outcome = {}
	GameState.battle_mode = &"play"
	if out.is_empty():
		if pb.get("player_defends", false) and campaign.ending_turn:
			_continue_turn.call_deferred()
		return
	if pb.get("type", "") == "naval":
		_return_from_naval(pb, out)
		return
	for t in 2:   # the heroes' mana after their spells
		var h := campaign.heroes.by_id(int(pb.get("hero%d" % t, -1)))
		if not h.is_empty():
			h["mana"] = clampf(float(out["mana%d" % t]), 0.0, campaign.heroes.mana_max(h))
	var r := campaign.attack(pb["army"], pb["province"], out, bool(pb.get("raid", false)))
	selected = pb["province"]
	if pb.get("player_defends", false):
		_report_defense(r)
		GameState.save_campaign()
		_show_defense_result.call_deferred(r)
	else:
		_after_battle.call_deferred(r)


func _after_battle(r: Dictionary) -> void:
	if r.is_empty():
		return
	sel_army = -1
	if r["won"] and not r.get("raid", false):
		selected = r["province"]
	GameState.save_campaign()
	_refresh()
	_show_battle(r)


# ------------------------------------------------------------------ fleets: voyages, naval battles

func _sail() -> void:
	if sel_fleet < 0 or fleet_path.is_empty():
		return
	var fl := campaign.fleet_by_id(sel_fleet)
	var target := fleet_target
	var hostile := not campaign.hostile_fleets(0, target).is_empty()
	# sail up to an enemy fleet, then ask before the battle
	var go := fleet_path.slice(0, fleet_path.size() - 1) if hostile else fleet_path
	_clear_fleet_plan()
	var r := {}
	if not go.is_empty():
		var snapshot := fl.duplicate(true)
		var start: int = fl["zone"]
		r = campaign.order_fleet(sel_fleet, go)
		sel_fleet = r.get("fleet", sel_fleet)
		var moved: Array = r.get("moved", [])
		if not moved.is_empty():
			Sound.play(&"army_move")
			_busy = true
			var pts := PackedVector2Array([view.zone_pos(start)])
			for z: int in moved:
				pts.append(view.zone_pos(z))
			view.set_sea(_sea_visibility(), PackedInt32Array(), -1, -1, sel_fleet)
			view.refresh(-1, PackedInt32Array(), _visibility(), -1)
			await view.animate_fleet(snapshot, pts)
			_busy = false
	fl = campaign.fleet_by_id(sel_fleet)
	if fl.is_empty():
		_deselect_fleet()   # sunk on the way
	else:
		sel_zone = fl["zone"]
	GameState.save_campaign()
	_refresh()
	if not (r.get("battle", {}) as Dictionary).is_empty():
		_show_naval(r["battle"])
		return
	if hostile and not fl.is_empty():
		if campaign.map.sea_neighbors[fl["zone"]].has(target):
			if int(fl["mp"]) >= 1:
				_naval_prebattle(fl["id"], target)
			else:
				fl["path"] = [target]   # attacks next turn (auto-resolved, in the turn report)
		elif not (fl["path"] as Array).is_empty():
			(fl["path"] as Array).append(target)


## Before a naval battle: both fleets' strength; for now it can only be auto-resolved (or called off).
func _naval_prebattle(fleet_id: int, zone: int) -> void:
	var fl := campaign.fleet_by_id(fleet_id)
	var enemies := campaign.hostile_fleets(0, zone)
	if fl.is_empty() or enemies.is_empty():
		return
	var theirs := 0.0
	var their_ships := {}
	for e in enemies:
		theirs += campaign.fleet_strength(e)
		for k: String in e["ships"]:
			their_ships[k] = int(their_ships.get(k, 0)) + int(e["ships"][k])
	var mine := campaign.fleet_strength(fl)
	var ratio := mine / maxf(theirs, 0.001)
	var odds := "ODDS_GOOD" if ratio > 1.4 else ("ODDS_EVEN" if ratio > 0.8 else "ODDS_BAD")
	var deep := Campaign.is_deep(fl)
	var lines: PackedStringArray = [tr("NAVAL_TITLE"), tr("NAVAL_YOURS") % [_units_text(fl["cargo" if deep else "ships"]), int(round(mine))]]
	if not deep and not (fl["cargo"] as Dictionary).is_empty():
		lines.append(tr("NAVAL_ABOARD") % _units_text(fl["cargo"]))
	lines.append(tr("NAVAL_THEIRS") % [_faction_name(enemies[0]["faction"]), _units_text(their_ships), int(round(theirs))])
	lines.append(tr(odds))
	if deep:   # an army on the sea floor against ships: auto-resolved only
		lines.append(tr("DEEP_PREBATTLE_NOTE"))
		_show_popup("\n".join(lines), [
			[tr("PREBATTLE_AUTO"), func() -> void: _naval_auto(fleet_id, zone)],
			[tr("PREBATTLE_HOLD"), _close_popup],
		])
		return
	lines.append(tr("NAVAL_PREBATTLE_NOTE"))
	lines.append(tr("PREBATTLE_MANA") % int(campaign.player()["res"]["mana"]))
	_show_popup("\n".join(lines), [
		[tr("PREBATTLE_FIGHT"), func() -> void: _naval_fight(fleet_id, zone, false)],
		[tr("PREBATTLE_AUTO"), func() -> void: _naval_auto(fleet_id, zone)],
		[tr("PREBATTLE_HOLD"), _close_popup],
	])


## Watch the naval battle: `fleet_id` attacks the zone (defends = an AI fleet attacking the player's).
func _naval_fight(fleet_id: int, zone: int, defends: bool) -> void:
	var fl := campaign.fleet_by_id(fleet_id)
	var enemies := campaign.hostile_fleets(fl["faction"], zone) if not fl.is_empty() else ([] as Array[Dictionary])
	if enemies.is_empty():
		_close_popup()
		return
	var ships := {}
	var cargo := {}
	for e in enemies:
		for k: String in e["ships"]:
			ships[k] = int(ships.get(k, 0)) + int(e["ships"][k])
		for k: String in e["cargo"]:
			cargo[k] = int(cargo.get(k, 0)) + int(e["cargo"][k])
	GameState.pending_battle = {"type": "naval", "fleet": fleet_id, "zone": zone, "player_defends": defends,
			"attacker_faction": fl["faction"], "defender_faction": enemies[0]["faction"],
			"attacker_ships": (fl["ships"] as Dictionary).duplicate(), "defender_ships": ships,
			"attacker_cargo": AutoBattle.power(fl["cargo"]), "defender_cargo": AutoBattle.power(cargo),
			"terrain": campaign.naval_terrain(zone), "seed": campaign.rng.randi()}
	GameState.battle_outcome = {}
	GameState.battle_mode = &"campaign"
	GameState.save_campaign()
	get_tree().change_scene_to_file(Scenes.NAVAL_BATTLE)


## Back from a watched naval battle: the outcome (in the player's terms) becomes the campaign's.
func _return_from_naval(pb: Dictionary, out: Dictionary) -> void:
	var defends: bool = pb.get("player_defends", false)
	campaign.player()["res"]["mana"] = float(out["mana0"])
	var enemy_f: int = pb["attacker_faction"] if defends else pb["defender_faction"]
	campaign.factions[enemy_f]["res"]["mana"] = float(out["mana1"])
	var r := campaign.naval_battle(pb["fleet"], pb["zone"], {
		"attacker_won": out["attacker_won"],
		"attacker_left": out["theirs_left"] if defends else out["ours_left"],
		"defender_left": out["ours_left"] if defends else out["theirs_left"],
		"attacker_cargo": out["theirs_cargo"] if defends else out["ours_cargo"],
		"defender_cargo": out["ours_cargo"] if defends else out["theirs_cargo"],
	})
	GameState.save_campaign()
	if defends:
		var line := _naval_report(r) if not r.is_empty() else ""
		if line != "":
			GameState.turn_report.append(line)
		_show_naval_then.call_deferred(r, _continue_turn)
		return
	if not r.is_empty() and r["won"]:
		_select_zone.call_deferred(int(pb["zone"]), int(pb["fleet"]))
	_show_naval_then.call_deferred(r, Callable())


## An AI fleet attacks the player's fleet: fight it or auto-resolve it, then the turn goes on.
func _naval_defense_prompt(d: Dictionary) -> void:
	var fl := campaign.fleet_by_id(d["fleet"])
	var zone: int = d["zone"]
	camera.position = view.zone_pos(zone)
	_refresh()
	var ours := {}
	var mine := 0.0
	for e in campaign.hostile_fleets(fl["faction"], zone):
		mine += campaign.fleet_strength(e)
		for k: String in e["ships"]:
			ours[k] = int(ours.get(k, 0)) + int(e["ships"][k])
	var theirs := campaign.fleet_strength(fl)
	var ratio := mine / maxf(theirs, 0.001)
	var odds := "ODDS_GOOD" if ratio > 1.4 else ("ODDS_EVEN" if ratio > 0.8 else "ODDS_BAD")
	var lines: PackedStringArray = [tr("NAVAL_ATTACKED") % _faction_name(fl["faction"]),
			tr("DEFENSE_ATTACKERS") % _units_text(fl["ships"]), tr("NAVAL_YOURS") % [_units_text(ours), int(round(mine))],
			tr(odds), tr("PREBATTLE_MANA") % int(campaign.player()["res"]["mana"])]
	_show_popup("\n".join(lines), [
		[tr("DEFENSE_FIGHT"), func() -> void:
			campaign.pending_defenses.pop_front()
			_naval_fight(d["fleet"], zone, true)],
		[tr("PREBATTLE_AUTO"), func() -> void:
			_popup.visible = false
			campaign.pending_defenses.pop_front()
			var r := campaign.naval_battle(d["fleet"], zone)
			var line := _naval_report(r) if not r.is_empty() else ""
			if line != "":
				GameState.turn_report.append(line)
			GameState.save_campaign()
			_refresh()
			_show_naval_then(r, _continue_turn)],
	])


func _naval_auto(fleet_id: int, zone: int) -> void:
	_popup.visible = false
	var r := campaign.naval_battle(fleet_id, zone)
	if r.is_empty():
		_refresh()
		return
	if r["won"]:
		_select_zone(zone, fleet_id)
	else:
		_deselect_fleet()
	GameState.save_campaign()
	_refresh()
	_show_naval(r)


## The result of a naval battle from the player's side.
func _show_naval(r: Dictionary) -> void:
	_show_naval_then(r, Callable())


## ...and `then` after OK (the turn goes on after a defence).
func _show_naval_then(r: Dictionary, then: Callable) -> void:
	_refresh()
	if r.is_empty():
		if then.is_valid():
			then.call()
		return
	var ours: bool = r["attacker"] == 0
	var we_won: bool = r["won"] == ours
	var text := tr("NAVAL_WON") if we_won else tr("NAVAL_LOST")
	text += "\n" + tr("NAVAL_LOSSES") % [r["attacker_lost"] if ours else r["defender_lost"],
			r["defender_lost"] if ours else r["attacker_lost"]]
	var taken: int = int(r.get("attacker_taken" if ours else "defender_taken", 0))
	if taken > 0:
		text += "\n" + tr("NAVAL_TAKEN") % taken
	if campaign.winner == 0:
		GameState.delete_save()
		_show_popup(text + "\n\n" + tr("GAME_VICTORY"), [[tr("MENU_BACK"), _to_menu]])
	else:
		_show_popup(text, [["OK", func() -> void:
			_close_popup()
			if then.is_valid():
				then.call()]])


## A turn-report line for a naval battle the player took part in ("" otherwise).
func _naval_report(e: Dictionary) -> String:
	var ours: bool = e["attacker"] == 0
	if not ours and e["defender"] != 0:
		return ""
	var other: String = _faction_name(e["defender"] if ours else e["attacker"])
	var our_lost: int = e["attacker_lost"] if ours else e["defender_lost"]
	var their_lost: int = e["defender_lost"] if ours else e["attacker_lost"]
	var we_won: bool = e["won"] == ours
	if we_won:
		return tr("EVENT_NAVAL_WON" if ours else "EVENT_NAVAL_REPELLED") % [other, our_lost, their_lost]
	return tr("EVENT_NAVAL_LOST" if ours else "EVENT_NAVAL_SUNK") % [other, our_lost]


# ------------------------------------------------------------------ fleets: embarking and landing

## Your fleets off the army's coast with room aboard.
func _fleets_for_army(a: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for fl in campaign.fleets:
		if fl["faction"] == 0 and campaign.map.on_coast(a["province"], fl["zone"]) and campaign.fleet_space(fl) > 0:
			out.append(fl)
	return out


## Your armies on the fleet's coasts that can still move (they may board).
func _armies_for_fleet(fl: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for a in campaign.armies:
		if a["faction"] == 0 and not a.has("landing") and int(a["mp"]) > 0 \
				and campaign.map.on_coast(a["province"], fl["zone"]):
			out.append(a)
	return out


## The part of `units` that fits into `space` places (each kind in proportion).
static func _fitting_part(units: Dictionary, space: int) -> Dictionary:
	var total := AutoBattle.count(units)
	if total <= space:
		return units.duplicate()
	var out := {}
	var n := 0
	for k: String in units:
		var m := int(floor(float(units[k]) * space / total))
		if m > 0:
			out[k] = m
			n += m
	for k: String in units:   # fill what rounding left over
		while n < space and int(out.get(k, 0)) < int(units[k]):
			out[k] = int(out.get(k, 0)) + 1
			n += 1
	return out


func _embark_army(army_id: int) -> void:
	var a := campaign.army_by_id(army_id)
	var boats := _fleets_for_army(a)
	if boats.size() == 1:
		_do_embark(army_id, boats[0]["id"])
		return
	var items: Array = []
	for fl in boats:
		var fid: int = fl["id"]
		items.append([tr("FLEET_CHOICE") % [_units_text(fl["ships"]), campaign.fleet_space(fl)],
				func() -> void: _do_embark(army_id, fid)])
	_show_list(tr("FLEET_PICK_FLEET"), items)


func _embark_from_fleet(fleet_id: int) -> void:
	var fl := campaign.fleet_by_id(fleet_id)
	var armies := _armies_for_fleet(fl)
	if armies.size() == 1:
		_do_embark(armies[0]["id"], fleet_id)
		return
	var items: Array = []
	for a in armies:
		var aid: int = a["id"]
		items.append(["%s: %s" % [campaign.map.names[a["province"]], _units_text(a["units"])],
				func() -> void: _do_embark(aid, fleet_id)])
	_show_list(tr("FLEET_PICK_ARMY"), items)


## Boards the army (as much of it as there is room for) and selects the fleet.
func _do_embark(army_id: int, fleet_id: int) -> void:
	_popup.visible = false
	var a := campaign.army_by_id(army_id)
	var fl := campaign.fleet_by_id(fleet_id)
	if a.is_empty() or fl.is_empty():
		return
	var ok := campaign.embark(army_id, fleet_id) if campaign.can_embark(a, fl) \
			else campaign.embark(army_id, fleet_id, _fitting_part(a["units"], campaign.fleet_space(fl)))
	if not ok:
		return
	GameState.save_campaign()
	_select_zone(fl["zone"], fleet_id)


## The fleet's Land button: straight ashore when there is one coast, else a list of them.
func _land_menu(fleet_id: int) -> void:
	var fl := campaign.fleet_by_id(fleet_id)
	var sites := campaign.landing_sites(fl)
	if sites.size() == 1:
		_land_prompt(fleet_id, sites[0])
		return
	var items: Array = []
	for p in sites:
		var key := "FLEET_SITE_OWN" if campaign.is_friendly(0, p) else "FLEET_SITE_ATTACK"
		items.append([tr(key) % campaign.map.names[p], func() -> void:
			_popup.visible = false
			_land_prompt(fleet_id, p)])
	_show_list(tr("FLEET_PICK_COAST"), items)


## Shows the landing panel for coast p (its Land button lands).
func _land_prompt(fleet_id: int, p: int) -> void:
	sel_fleet = fleet_id
	_clear_fleet_plan()
	land_target = p
	selected = p
	_refresh()


func _land(fleet_id: int, p: int) -> void:
	land_target = -1
	var r := campaign.disembark(fleet_id, p)
	if r.is_empty():
		_refresh()
		return
	_deselect_fleet()
	selected = p
	GameState.save_campaign()
	if r["type"] == "landed":
		sel_army = r["army"]
		_refresh()
		return
	sel_army = -1
	_refresh()
	_pre_battle(r["army"], p)


# ------------------------------------------------------------------ fleet panels

func _coast_names(z: int) -> String:
	var names: PackedStringArray = []
	for p in campaign.map.sea_coasts[z]:
		if names.size() == 3:
			names.append("…")
			break
		names.append(campaign.map.names[p])
	return ", ".join(names) if not names.is_empty() else "—"


func _zone_panel(z: int) -> void:
	var c := campaign
	var fl := c.fleet_by_id(sel_fleet) if sel_fleet >= 0 else {}
	_add_text(tr("SEA_ZONE_TITLE"), 28, Color.WHITE)
	_add_text(tr("SEA_ZONE_COASTS") % _coast_names(z), 17, Color(0.75, 0.85, 1.0))
	if not fl.is_empty() and z != fl["zone"]:
		_fleet_route_panel(fl, z)
		return
	if _sea_visibility()[z] == 0:
		_add_text(tr("PROV_UNKNOWN"), 18, Color(0.75, 0.75, 0.8))
		return
	var mine := _player_fleets(z)
	for i in mine.size():
		var f: Dictionary = mine[i]
		var id: int = f["id"]
		var is_sel: bool = id == sel_fleet
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		var deep := Campaign.is_deep(f)
		head.add_child(UiKit.icon_rect("march" if deep else "ships", 28))
		var name_l := UiKit.label(tr("ACT_DEEP_ARMY") if deep else (tr("ACT_YOUR_FLEET") if mine.size() == 1 else tr("ACT_FLEET_N") % (i + 1)), 20,
				Color(1.0, 0.95, 0.6) if is_sel else Color(0.7, 0.85, 1.0))
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_l)
		var full_mp := campaign.fleet_move_points(0, deep)
		head.add_child(UiKit.amount("move", "%d / %d" % [int(f["mp"]), full_mp], 26, 18,
				Color(0.85, 0.9, 1.0), tr("PROV_MOVE_POINTS") % [int(f["mp"]), full_mp]))
		_panel_box.add_child(head)
		if deep:
			_add_units(f["cargo"], 56)
		else:
			_add_units(f["ships"], 56)
			_add_text(tr("ACT_CARGO") % [AutoBattle.count(f["cargo"]), c.fleet_capacity(f)], 16, Color(0.85, 0.9, 0.8))
			_add_units(f["cargo"], 46)
		var acts := _flow()
		if is_sel and int(f["mp"]) > 0:
			_add_text(tr("FLEET_PICK_TARGET"), 16, Color(1, 0.92, 0.5))
		elif not is_sel:
			_act_button(acts, "ships", tr("ACT_SELECT"), func() -> void:
				sel_fleet = id
				_refresh())
		if is_sel:
			if not deep and not _armies_for_fleet(f).is_empty():
				var eb := _act_button(acts, "embark", tr("ACT_EMBARK"), func() -> void: _embark_from_fleet(id))
				if c.fleet_space(f) <= 0:
					eb.disabled = true
					eb.tooltip_text = tr("FLEET_FULL")
			if not (f["cargo"] as Dictionary).is_empty():
				if c.landing_sites(f).is_empty():
					_add_text(tr("FLEET_NO_COAST"), 16, Color(0.78, 0.78, 0.86))
				else:
					_act_button(acts, "march", tr("ACT_LAND"), func() -> void: _land_menu(id))
			if AutoBattle.count(f["ships"]) > 1:
				_act_button(acts, "split", tr("ACT_SPLIT"), func() -> void: _open_split(id, true))
			if deep and int(f["mp"]) > 0 and not c.hostile_fleets(0, z).is_empty():   # ships right above them
				_act_button(acts, "attack", tr("ROUTE_ATTACK"), func() -> void: _naval_prebattle(id, z))
		if not (f["path"] as Array).is_empty():
			_add_text(tr("FLEET_ORDER") % (f["path"] as Array).size(), 16, Color(0.8, 0.85, 0.95))
			_act_button(acts, "cancel", tr("ACT_STOP_MARCH"), func() -> void:
				c.fleet_by_id(id)["path"] = []
				_refresh())
		_panel_box.move_child(acts, -1)
	if mine.size() > 1:
		_act_button(_flow(), "merge", tr("ACT_MERGE"), func() -> void:
			var into: int = sel_fleet if mine.any(func(x: Dictionary) -> bool: return x["id"] == sel_fleet) else mine[0]["id"]
			for other in mine:
				if other["id"] != into:
					c.merge_fleets(into, other["id"])
			sel_fleet = into
			GameState.save_campaign()
			_refresh())
	var others := 0
	for f in c.fleets_in(z):
		if f["faction"] != 0:
			others += 1
			var hostile: bool = c.diplomacy.at_war(0, f["faction"])
			_add_text(tr("ACT_FLEET_OF") % [_faction_name(f["faction"]), int(round(c.fleet_strength(f)))],
					18, Color(1, 0.65, 0.6) if hostile else Color(0.85, 0.9, 1))
			_add_units(f["ships"], 46)
	if mine.is_empty() and others == 0:
		_add_text(tr("SEA_EMPTY"), 17, Color(0.78, 0.78, 0.86))


## Panel while a fleet is selected and another zone is tapped: the voyage and the sail button.
func _fleet_route_panel(fl: Dictionary, z: int) -> void:
	if fleet_target != z or fleet_path.is_empty():
		_add_text(tr("FLEET_ROUTE_NONE"), 18, Color(1, 0.7, 0.6))
	else:
		var turns := campaign.fleet_path_turns(fl, fleet_path)
		var last_turn: int = turns[turns.size() - 1]
		var enemies := campaign.hostile_fleets(0, z)
		if _sea_visibility()[z] == 1:
			for e in enemies:
				_add_text(tr("ACT_FLEET_OF") % [_faction_name(e["faction"]), int(round(campaign.fleet_strength(e)))],
						18, Color(1, 0.65, 0.6))
				_add_units(e["ships"], 46)
		_add_text(tr("ROUTE_NOW") if last_turn == 0 else tr("ROUTE_TURNS") % (last_turn + 1), 18, Color(0.75, 1.0, 0.7))
	var acts := _flow()
	if fleet_target == z and not fleet_path.is_empty():
		var hostile := not campaign.hostile_fleets(0, z).is_empty()
		_act_button(acts, "attack" if hostile else "ships", tr("ROUTE_ATTACK") if hostile else tr("FLEET_SAIL"), _sail)
	_act_button(acts, "cancel", tr("PROV_CANCEL"), func() -> void:
		_clear_fleet_plan()
		sel_zone = campaign.fleet_by_id(sel_fleet).get("zone", -1)
		_refresh())
	if fleet_target == z and not fleet_path.is_empty():
		_add_text(tr("ROUTE_HINT"), 15, Color(0.75, 0.75, 0.82))


## Panel after a lit coast was tapped with a fleet selected: who is there and the land button.
func _landing_panel(fl: Dictionary, p: int) -> void:
	var c := campaign
	var o := c.owner[p]
	_add_text(c.map.names[p], 28, Color.WHITE)
	_add_text(_faction_name(o), 20, Color(c.factions[o]["color"]).lightened(0.3) if o >= 0 else Color(0.8, 0.8, 0.85))
	var friendly := c.is_friendly(0, p)
	if not friendly:
		_defenders_rows(c.defenders(p, 0))
	_add_text(tr("ACT_ABOARD"), 18, Color(0.85, 0.9, 0.8))
	_add_units(fl["cargo"], 50)
	var acts := _flow()
	_act_button(acts, "march" if friendly else "attack", tr("FLEET_LAND_MARCH") if friendly else tr("FLEET_LAND_ATTACK"),
			func() -> void: _land(fl["id"], p))
	_act_button(acts, "cancel", tr("PROV_CANCEL"), func() -> void:
		land_target = -1
		selected = -1
		_refresh())
	_add_text(tr("ROUTE_HINT"), 15, Color(0.75, 0.75, 0.82))


## Panel after a lit sea zone was tapped with a Tidefolk army selected: walk into the sea.
func _dive_panel(z: int) -> void:
	_panel.visible = true
	_add_text(tr("DIVE_TITLE"), 24, Color.WHITE)
	_add_text(tr("SEA_ZONE_COASTS") % _coast_names(z), 16, Color(0.75, 0.85, 1.0))
	var enemies := campaign.hostile_fleets(0, z)
	for e in enemies:
		_add_text(tr("ACT_FLEET_OF") % [_faction_name(e["faction"]), int(round(campaign.fleet_strength(e)))],
				18, Color(1, 0.65, 0.6))
		_add_units(e["ships"], 46)
	_add_text(tr("DIVE_HINT"), 16, Color(0.8, 0.9, 1.0))
	var acts := _flow()
	_act_button(acts, "attack" if not enemies.is_empty() else "march", tr("ACT_DIVE"), _dive)
	_act_button(acts, "cancel", tr("PROV_CANCEL"), func() -> void:
		dive_target = -1
		_refresh())
	_add_text(tr("ROUTE_HINT"), 15, Color(0.75, 0.75, 0.82))


## The selected Tidefolk army walks into the sea zone dive_target (a deep army there; fights enemy ships at once).
func _dive() -> void:
	var z := dive_target
	dive_target = -1
	if sel_army < 0 or z < 0:
		return
	var r := campaign.dive(sel_army, z)
	if r.is_empty():
		_refresh()
		return
	Sound.play(&"army_move")
	sel_army = -1
	selected = -1
	var fl := campaign.fleet_by_id(r["fleet"])
	if fl.is_empty():
		_deselect_fleet()
	else:
		_select_zone(int(fl["zone"]), int(fl["id"]))
	GameState.save_campaign()
	_refresh()
	if not (r["battle"] as Dictionary).is_empty():
		_show_naval(r["battle"])


# ------------------------------------------------------------------ refresh

func _visibility() -> PackedByteArray:
	if campaign.config.get("fog", true) and not _picking:
		return campaign.visible_to(0)
	var all := PackedByteArray()
	all.resize(campaign.map.province_count)
	all.fill(1)
	return all


func _sea_visibility() -> PackedByteArray:
	if campaign.config.get("fog", true):
		return campaign.sea_visible_to(0)
	var all := PackedByteArray()
	all.resize(campaign.map.sea_count)
	all.fill(1)
	return all


func _refresh() -> void:
	if _picking:
		view.refresh(selected, PackedInt32Array(), _visibility())
		return
	var reach: PackedInt32Array = []
	var zone_reach: PackedInt32Array = []
	var a := campaign.army_by_id(sel_army) if sel_army >= 0 else {}
	var fl := campaign.fleet_by_id(sel_fleet) if sel_fleet >= 0 else {}
	view.clear_plan()
	if not a.is_empty():
		for p: int in campaign.reachable(a):
			reach.append(p)
		for z: int in campaign.dive_zones(a):   # the Tidefolk can walk into the sea
			zone_reach.append(z)
		if dive_target >= 0:
			view.set_plan(PackedVector2Array([view.province_pos(a["province"]), view.zone_pos(dive_target)]),
					PackedInt32Array([0]), not campaign.hostile_fleets(0, dive_target).is_empty())
		if plan_target >= 0:
			var pts := PackedVector2Array([view.province_pos(a["province"])])
			for p in plan_path:
				pts.append(view.province_pos(p))
			view.set_plan(pts, campaign.path_turns(a, plan_path), not campaign.is_friendly(0, plan_target))
	else:
		sel_army = -1
	if fl.is_empty():
		sel_fleet = -1
		land_target = -1
		_clear_fleet_plan()
	else:
		for z: int in campaign.fleet_reachable(fl):
			zone_reach.append(z)
		for p in campaign.landing_sites(fl):
			reach.append(p)
		if fleet_target >= 0:
			var pts := PackedVector2Array([view.zone_pos(fl["zone"])])
			for z in fleet_path:
				pts.append(view.zone_pos(z))
			view.set_plan(pts, campaign.fleet_path_turns(fl, fleet_path), not campaign.hostile_fleets(0, fleet_target).is_empty())
		elif land_target >= 0:
			view.set_plan(PackedVector2Array([view.zone_pos(fl["zone"]), view.province_pos(land_target)]),
					PackedInt32Array([0]), not campaign.is_friendly(0, land_target))
	var sp := campaign.spies.by_id(sel_spy) if sel_spy >= 0 else {}
	if sp.is_empty():
		sel_spy = -1
	else:
		for p: int in campaign.spies.reachable(sp):
			reach.append(p)
	view.selected_spy = sel_spy
	view.set_sea(_sea_visibility(), zone_reach, sel_zone, sel_fleet)
	view.refresh(selected, reach, _visibility(), sel_army)
	_refresh_top()
	_refresh_panel()


func _refresh_top() -> void:
	var inc := campaign.income(0)
	var res: Dictionary = campaign.player()["res"]
	for k in Campaign.RESOURCES:
		var d := int(round(inc[k]))
		(_res_labels[k][0] as Label).text = str(int(res[k]))
		(_res_labels[k][1] as Label).text = "%s%d" % ["+" if d >= 0 else "", d]
		(_res_labels[k][1] as Label).add_theme_color_override("font_color", Color(1, 0.6, 0.55) if d < 0 else Color(0.65, 1.0, 0.6))
	_turn_label.text = tr("HUD_WEEK") % [campaign.week(), campaign.day(), campaign.turn]
	var cur := campaign.research.current(0)   # science: the tech being researched and how far
	if cur == "":
		_tech_button.text = tr("TECH_BUTTON") + "\n" + tr("TECH_CHOOSE") \
				if not campaign.research.options(0).is_empty() else tr("TECH_BUTTON")
		_tech_button.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	else:
		var pct := int(100.0 * campaign.research.points(0) / Research.cost(cur))
		_tech_button.text = tr("TECH_BAR") % [tr("TECH_BUTTON"), mini(pct, 99)] + "\n" + tr("TECH_" + cur.to_upper())
		_tech_button.remove_theme_color_override("font_color")
	if campaign.week_event != "" and campaign.week_event != "calm":
		_turn_label.text += "\n" + tr("WEEK_" + campaign.week_event.to_upper())   # second line: the week's rule
	var hill := int(campaign.scenario_state.get("hill", -1))
	if hill >= 0:   # king of the hill: who holds the Holy City and for how long
		var holder := campaign.owner[hill]
		_turn_label.text += "\n" + (tr("SCEN_HILL_HOLD") % [_faction_name(holder), int(campaign.scenario_state.get("turns", 0)),
				int(Scenarios.data("king_of_hill")["hold_turns"])] if holder >= 0 else tr("SCEN_HILL_FREE"))


func _faction_name(f: int) -> String:
	if f < 0:
		return tr("FACTION_NEUTRAL")
	if f == 0:
		return tr("FACTION_YOU")
	var race: Dictionary = GameData.table("races").get(campaign.factions[f]["race"], {})
	return tr(race.get("faction_key", "FACTION_NAME")) % campaign.map.names[campaign.factions[f]["capital"]]


func _refresh_panel() -> void:
	for n in _panel_box.get_children():
		n.queue_free()
	_panel.visible = selected >= 0 or sel_zone >= 0
	var fl := campaign.fleet_by_id(sel_fleet) if sel_fleet >= 0 else {}
	if land_target >= 0 and not fl.is_empty():
		_landing_panel(fl, land_target)
		return
	if dive_target >= 0 and sel_army >= 0:
		_dive_panel(dive_target)
		return
	if sel_zone >= 0:
		_zone_panel(sel_zone)
		return
	if selected < 0:
		return
	var c := campaign
	var p := selected
	var vis := _visibility()
	var o := c.owner[p]
	_add_text(c.map.names[p], 28, Color.WHITE)
	_add_text(_faction_name(o), 20, Color(c.factions[o]["color"]).lightened(0.3) if o >= 0 else Color(0.8, 0.8, 0.85))
	_add_text(tr("PROV_TERRAIN_LEVEL") % [tr(GameData.terrain(c.map.terrain[p])["name_key"]), c.level[p]], 18)
	if p == int(c.scenario_state.get("hill", -1)):
		var hl := HBoxContainer.new()
		hl.add_child(UiKit.icon_rect("elite", 28))
		hl.add_child(UiKit.label(tr("SCEN_HOLY_CITY"), 19, Color(1.0, 0.86, 0.4)))
		_panel_box.add_child(hl)
		_panel_box.add_child(UiKit.cost_row(Scenarios.data("king_of_hill")["yield"], {}, 22, 16, true))
	if c.traits[p] != "":
		_add_text(trait_text(c.traits[p]), 16, Color(1.0, 0.86, 0.55))
	if c.blight[p] > 0.0:
		_add_text(tr("PROV_BLIGHT_" + c.blight_kind[p].to_upper()) % int(round(c.blight[p] * 100.0)), 16, Color(0.85, 0.75, 0.9))
	if c.invaders.has(p):
		_add_text(tr("ACT_INVADERS"), 18, Color(1.0, 0.55, 0.45))
		_add_units(c.invaders[p]["units"], 46)
		_add_text(tr("PROV_INVADED_HINT"), 15, Color(1.0, 0.7, 0.6))
	if c.devastated[p] > 0:
		_add_text(tr("PROV_DEVASTATED") % c.devastated[p], 16, Color(1.0, 0.6, 0.5))
	var a := c.army_by_id(sel_army) if sel_army >= 0 else {}
	if not a.is_empty() and p != a["province"]:
		_route_panel(a, p)
		return
	if sel_spy >= 0 and not c.spies.by_id(sel_spy).is_empty():
		_spy_panel(c.spies.by_id(sel_spy))
	elif o != 0 and not c.spies.in_province(0, p).is_empty():   # your spies standing here
		var sf := _flow()
		for sp in c.spies.in_province(0, p):
			var sid: int = sp["id"]
			_act_button(sf, "spy", tr("ACT_SPY_HERE"), func() -> void:
				sel_spy = sid
				_refresh())
	if vis[p] == 0:
		_add_text(tr("PROV_UNKNOWN"), 18, Color(0.75, 0.75, 0.8))
		return
	var mine := _player_armies(p)
	for i in mine.size():
		var army: Dictionary = mine[i]
		var id: int = army["id"]
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		head.add_child(UiKit.icon_rect("army", 28))
		var name_l := UiKit.label(tr("ACT_YOUR_ARMY") if mine.size() == 1 else tr("ACT_ARMY_N") % (i + 1), 20,
				Color(1.0, 0.95, 0.6) if id == sel_army else Color(0.7, 0.85, 1.0))
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_l)
		head.add_child(UiKit.amount("move", "%s / %s" % [_steps(int(army["mp"])), _steps(c.heroes.move_points(army))],
				26, 18, Color(0.85, 0.9, 1.0), tr("PROV_MOVE_STEPS") % [_steps(int(army["mp"])), _steps(c.heroes.move_points(army))]))
		_panel_box.add_child(head)
		_add_units(army["units"], 56)
		var upg := UpgradeIcons.row(Research.army_upgrades(c.research.battle_values(0), army["units"]), 26, 16)
		if upg != null:
			_panel_box.add_child(upg)
		var acts := _flow()
		_hero_rows(army, acts)
		if id == sel_army and int(army["mp"]) > 0:
			_add_text(tr("PROV_PICK_TARGET"), 16, Color(1, 0.92, 0.5))
		elif int(army["mp"]) > 0:
			_act_button(acts, "army", tr("ACT_SELECT"), func() -> void:
				sel_army = id
				_refresh())
		if AutoBattle.count(army["units"]) > 1 and not army.has("landing"):
			_act_button(acts, "split", tr("ACT_SPLIT"), func() -> void: _open_split(id))
		if c.has_perk(0, "blood_sacrifice") and not army.has("landing"):
			_act_button(acts, "sacrifice", tr("ACT_SACRIFICE"), func() -> void: _show_sacrifice(id))
		if army.has("landing"):   # came ashore from a fleet: fight for the land, or back to the ships
			_add_text(tr("PROV_LANDING_ARMY"), 16, Color(1, 0.8, 0.55))
			_act_button(acts, "attack", tr("ROUTE_ATTACK"), func() -> void: _pre_battle(id, c.army_by_id(id)["province"]))
		elif int(army["mp"]) > 0 and not _fleets_for_army(army).is_empty():
			_act_button(acts, "embark", tr("ACT_EMBARK"), func() -> void: _embark_army(id))
		if not (army["path"] as Array).is_empty():
			var dest: int = army["path"][army["path"].size() - 1]
			_add_text(tr("PROV_ORDER") % c.map.names[dest], 16, Color(0.8, 0.85, 0.95))
			_act_button(acts, "cancel", tr("ACT_STOP_MARCH"), func() -> void:
				c.army_by_id(id)["path"] = []
				_refresh())
		_panel_box.move_child(acts, -1)
	var idle := _flow()
	for h in c.heroes.of_faction(0):   # heroes standing here without an army
		if h["army"] < 0 and h["fleet"] < 0 and int(h["province"]) == p:
			var hid: int = h["id"]
			if int(h["wounded"]) > 0:
				_add_text(HeroArt.name_of(h) + ": " + tr("HERO_WOUNDED") % int(h["wounded"]), 16, Color(1.0, 0.9, 0.6))
			idle.add_child(UiKit.hero_tile(h, func() -> void:
				_heroes_screen.open_hero(campaign, hid, sel_army if sel_army >= 0 else (mine[0]["id"] if not mine.is_empty() else -1))))
	if mine.size() > 1:
		_act_button(idle, "merge", tr("ACT_MERGE"), func() -> void:
			var into: int = sel_army if mine.any(func(x: Dictionary) -> bool: return x["id"] == sel_army) else mine[0]["id"]
			for other in mine:
				if other["id"] != into:
					c.merge_armies(into, other["id"])
			sel_army = into
			GameState.save_campaign()
			_refresh())
	_panel_box.move_child(idle, -1)
	if idle.get_child_count() == 0:
		idle.queue_free()
	for army in c.armies_in(p):
		if army["faction"] != 0 and o != army["faction"]:
			_add_text(tr("ACT_ENEMY_ARMY") % _faction_name(army["faction"]), 18, Color(1, 0.65, 0.6))
			_add_units(army["units"], 46)
	if o > 0:
		var st := campaign.diplomacy.state(0, o)
		_add_text(tr("PROV_RELATION") % tr("DIPLO_STATE_" + st.to_upper()), 17,
				{"war": Color(1, 0.6, 0.55), "peace": Color(0.85, 0.9, 1), "alliance": Color(0.6, 1, 0.65)}[st])
		_act_button(_flow(), "diplomacy", tr("ACT_DIPLOMACY"), func() -> void: _diplo.open(campaign, o))
	if o == 0:
		_owned_panel(p)
	else:
		_defenders_rows(campaign.defenders(p, 0))


## "Defenders" with a shield and their unit tiles (or "nobody").
func _defenders_rows(units: Dictionary) -> void:
	var head := HBoxContainer.new()
	head.add_child(UiKit.icon_rect("defenders", 26))
	head.add_child(UiKit.label(tr("ACT_DEFENDERS") + ("" if not units.is_empty() else ": " + tr("PROV_NOBODY")), 18))
	_panel_box.add_child(head)
	_add_units(units, 46)


func _add_units(units: Dictionary, size: float) -> void:
	if not units.is_empty():
		_panel_box.add_child(UiKit.units_grid(units, size))


## A wrapping row of square buttons in the panel.
func _flow() -> HFlowContainer:
	var f := UiKit.flow(8)
	_panel_box.add_child(f)
	return f


const ACT_SIZE := Vector2(122, 96)


func _act_button(f: Control, icon: String, caption: String, cb: Callable) -> Button:
	var b := UiKit.action_button(icon, caption, cb, ACT_SIZE)
	f.add_child(b)
	return b


func _cost_button(f: Control, icon: String, caption: String, cost: Dictionary, cb: Callable) -> Button:
	var b := UiKit.cost_button(icon, caption, cost, campaign.player()["res"], cb, Vector2(ACT_SIZE.x, 118))
	f.add_child(b)
	return b


## Panel while an army is selected and another province is tapped: the route and the march button.
func _route_panel(a: Dictionary, p: int) -> void:
	if plan_target != p or plan_path.is_empty():
		var o := campaign.owner[p]
		var blocked_by_peace := o > 0 and not campaign.diplomacy.at_war(0, o)
		_add_text(tr("ROUTE_PEACE") % _faction_name(o) if blocked_by_peace else tr("ROUTE_NONE"), 18, Color(1, 0.7, 0.6))
		_act_button(_flow(), "cancel", tr("PROV_CANCEL"), func() -> void:
			_deselect_army()
			_refresh())
		return
	var turns := campaign.path_turns(a, plan_path)
	var last_turn: int = turns[turns.size() - 1]
	var hostile := not campaign.is_friendly(0, p)
	if hostile and _visibility()[p] == 1:
		_defenders_rows(campaign.defenders(p, 0))
	_add_text(tr("ROUTE_NOW") if last_turn == 0 else tr("ROUTE_TURNS") % (last_turn + 1), 18, Color(0.75, 1.0, 0.7))
	var f := _flow()
	_act_button(f, "attack" if hostile else "march", tr("ROUTE_ATTACK") if hostile else tr("ROUTE_MARCH"), _march)
	_act_button(f, "cancel", tr("PROV_CANCEL"), func() -> void:
		_clear_plan()
		_refresh())
	_add_text(tr("ROUTE_HINT"), 15, Color(0.75, 0.75, 0.82))


## The hero leading the army: a portrait tile (gold border while a level waits) and mana.
func _hero_rows(army: Dictionary, f: Control) -> void:
	var h := campaign.heroes.of_army(army["id"])
	var aid: int = army["id"]
	if h.is_empty():
		return
	var hid: int = h["id"]
	var t := UiKit.hero_tile(h, func() -> void: _heroes_screen.open_hero(campaign, hid, aid), 66)
	t.custom_minimum_size = ACT_SIZE
	t.tooltip_text = tr("HERO_OF_ARMY") % [HeroArt.name_of(h), int(h["level"]), int(h["mana"])]
	var mana := UiKit.amount("mana", str(int(h["mana"])), 18, 14, Color(0.75, 0.85, 1.0))
	mana.position = Vector2(ACT_SIZE.x - 50, 2)
	t.add_child(mana)
	f.add_child(t)
	if not (h["offer"] as Array).is_empty():
		_add_text(tr("HERO_LEVELS_WAITING") % HeroArt.name_of(h), 16, Color(1.0, 0.75, 0.4))


## "Hero: Name (level 3), mana 40" for a battle prompt, or "no hero — no spells".
func _hero_line(h: Dictionary) -> String:
	if h.is_empty():
		return tr("HERO_NONE")
	return tr("HERO_OF_ARMY") % [HeroArt.name_of(h), int(h["level"]), int(h["mana"])]


## "Name: what it does" of a province trait.
static func trait_text(key: String) -> String:
	return "%s — %s" % [TranslationServer.translate("TRAIT_" + key.to_upper()),
			TranslationServer.translate("TRAIT_" + key.to_upper() + "_DESC")]


func _owned_panel(p: int) -> void:
	var c := campaign
	var y := c.province_yield(p)
	var gain := {}
	for k in Campaign.RESOURCES + PackedStringArray(["science"]):
		if y.get(k, 0.0) > 0.0:
			gain[k] = y[k]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(UiKit.label(tr("ACT_PER_TURN"), 16, Color(0.8, 0.95, 0.75)))
	var cr := UiKit.cost_row(gain, {}, 20, 16, true)
	cr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cr)
	_panel_box.add_child(row)
	_panel_box.add_child(UiKit.amount("slots", "%d / %d" % [c.used_slots(p), c.slots(p)], 26, 17, Color.WHITE,
			tr("CITY_SLOTS") % [c.used_slots(p), c.slots(p)]))
	for line in _event_mods_text(p):
		_add_text(line, 17, Color(1.0, 0.85, 0.5))
	var acts := _flow()
	const TAB_ICONS := {"overview": "city", "build": "build", "recruit": "recruit", "ships": "ships"}
	for t: String in CityScreen.TABS:
		if t == "ships" and not c.is_coastal(p):
			continue
		_act_button(acts, TAB_ICONS[t], tr(CityScreen.TAB_KEYS[t]), func() -> void: _city.open(campaign, p, t))
	if c.heroes.has_tavern(p):
		_act_button(acts, "tavern", tr("ACT_TAVERN"), func() -> void: _heroes_screen.open_tavern(campaign, p))
	_stage4_rows(p, acts)


## Movement points as plain steps ("2", "1.5": a road step costs half).
static func _steps(mp: int) -> String:
	return str(mp / Campaign.MP_UNIT) if mp % Campaign.MP_UNIT == 0 else "%.1f" % (float(mp) / Campaign.MP_UNIT)


## Roads, caravans and spies of an own province (technology stage 4).
func _stage4_rows(p: int, acts: Control) -> void:
	var c := campaign
	if c.roads[p] == 2:
		_add_text(tr("ROAD_BUILT"), 15, Color(0.9, 0.8, 0.6))
	elif c.roads[p] == 1:
		_add_text(tr("ROAD_BUILDING"), 15, Color(0.9, 0.8, 0.6))
	elif c.research.unlocked(0, "roads"):
		var cost := c.road_cost(0)
		var b := _cost_button(acts, "road", tr("ACT_ROAD"), cost, func() -> void: _act(c.build_road(0, p)))
		b.tooltip_text = tr("ROAD_BUILD") % _cost_text(cost)
		b.disabled = not c.can_build_road(0, p) or not c.can_afford(0, cost)
	var r := c.caravans.route_from(p)
	if not r.is_empty():
		var to := int(r["to"])
		if c.caravans.blocked(r):
			_add_text(tr("CARAVAN_BLOCKED") % c.map.names[to], 15, Color(1, 0.65, 0.55))
		else:
			_add_text(tr("CARAVAN_ROUTE") % [c.map.names[to], c.caravans.value(0, p, to)], 15, Color(1, 0.88, 0.45))
		_act_button(acts, "cancel", tr("ACT_CARAVAN_END"), func() -> void:
			c.caravans.close(p)
			_act(true))
	elif c.caravans.can_send(0, p):
		_cost_button(acts, "caravan", tr("ACT_CARAVAN"), c.caravans.cost(0), func() -> void: _caravan_menu(p))
	elif c.caravans.unlocked(0) and not (c.buildings[p] as Array).has("market"):
		_add_text(tr("CARAVAN_NEEDS_MARKET"), 15, Color(0.75, 0.75, 0.82))
	for sp in c.spies.in_province(0, p):
		var sid: int = sp["id"]
		_act_button(acts, "spy", tr("ACT_SPY_HERE"), func() -> void:
			sel_spy = sid
			_refresh())
	if c.spies.unlocked(0) and (c.is_capital(p) or c.level[p] >= 2):
		var cost := c.spies.cost(0)
		var sb := _cost_button(acts, "spy", tr("ACT_SPY") % [c.spies.of_faction(0).size(), int(c.spies.rules()["max"])], cost,
				func() -> void: _act(not c.spies.recruit(0, p).is_empty()))
		sb.tooltip_text = tr("SPY_RECRUIT") % [_cost_text(cost), c.spies.of_faction(0).size(), int(c.spies.rules()["max"])]
		sb.disabled = not c.spies.can_recruit(0, p) or not c.can_afford(0, cost)


func _caravan_menu(from: int) -> void:
	var c := campaign
	var items: Array = []
	var ts := c.caravans.targets(0, from)
	ts.sort_custom(func(x: int, y: int) -> bool: return c.caravans.value(0, from, x) > c.caravans.value(0, from, y))
	for q in ts:
		var to := q
		var ally := "" if c.owner[q] == 0 else " (%s)" % _faction_name(c.owner[q])
		items.append([tr("CARAVAN_TARGET") % [c.map.names[q] + ally, c.caravans.value(0, from, q)], func() -> void:
			_close_popup()
			_act(c.caravans.open(0, from, to))])
	if items.is_empty():
		_show_popup(tr("CARAVAN_NO_TARGETS"), [["OK", _close_popup]])
		return
	_show_list(tr("CARAVAN_PICK"), items)


## The selected spy: where it is, what it can do there.
func _spy_panel(sp: Dictionary) -> void:
	var c := campaign
	var sid: int = sp["id"]
	_add_text(tr("SPY_TITLE"), 20, Color(0.85, 0.75, 1.0))
	if int(sp["rest"]) > 0:
		_add_text(tr("SPY_RESTING") % int(sp["rest"]), 16, Color(0.8, 0.8, 0.85))
	else:
		_add_text(tr("SPY_MOVES") % int(sp["mp"]), 16, Color(0.8, 0.85, 0.95))
	if int(sp["mp"]) > 0:
		_add_text(tr("SPY_HINT"), 15, Color(1, 0.92, 0.5))
	var acts := _flow()
	for act in c.spies.actions(sp):
		var key: String = act
		var chance := int(round(c.spies.success_chance(key) * 100.0))
		var risk := int(round(c.spies.detect_chance(key, int(sp["province"])) * 100.0))
		var ab := UiKit.action_button({"sabotage": "sabotage", "steal_gold": "gold", "steal_science": "science"}.get(key, "spy"),
				tr("SPY_ACT_" + key.to_upper()), func() -> void:
			var r := c.spies.act(sid, key)
			if r.is_empty():
				return
			if r["caught"]:
				sel_spy = -1
			GameState.save_campaign()
			_refresh()
			_show_popup(_spy_text(r), [["OK", _close_popup]]), Vector2(ACT_SIZE.x, 128))
		var odds := UiKit.label(tr("SPY_CHANCES") % [chance, risk], 13, Color(1, 0.9, 0.6))
		odds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		odds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ab.get_child(0).add_child(odds)
		acts.add_child(ab)
	if c.spies.actions(sp).is_empty() and c.spies.victim(0, int(sp["province"])) < 0 and int(sp["rest"]) == 0:
		_add_text(tr("SPY_NO_TARGET"), 15, Color(0.75, 0.75, 0.82))
	_act_button(acts, "cancel", tr("PROV_CANCEL"), func() -> void:
		sel_spy = -1
		_refresh())


## A line about a spy's action (yours, or an enemy's against you).
func _spy_text(r: Dictionary) -> String:
	var where: String = campaign.map.names[int(r["province"])]
	var mine := int(r["faction"]) == 0
	var lines: PackedStringArray = []
	var what := ""
	if r["success"]:
		match String(r["action"]):
			"sabotage":
				what = tr("ROAD_NAME") if r["building"] == "road" else tr(GameData.building(String(r["building"]))["name_key"])
				lines.append((tr("SPY_DONE_SABOTAGE") if mine else tr("SPY_HIT_SABOTAGE")) % [what, where])
			"steal_gold":
				lines.append((tr("SPY_DONE_GOLD") if mine else tr("SPY_HIT_GOLD")) % [int(r["gold"]), where])
			"steal_science":
				lines.append((tr("SPY_DONE_SCIENCE") if mine else tr("SPY_HIT_SCIENCE")) % [int(r["science"]), where])
	elif mine:
		lines.append(tr("SPY_FAILED"))
	if r["caught"]:
		lines.append(tr("SPY_CAUGHT_MINE") % where if mine else tr("SPY_CAUGHT_THEIRS") % [_faction_name(int(r["faction"])), where])
	elif not mine and r["success"]:
		lines[lines.size() - 1] = lines[lines.size() - 1] + " " + tr("SPY_UNKNOWN_CULPRIT")
	for k: String in r.get("techs", []):
		lines.append(tr("REPORT_TECH_DONE") % tr("TECH_" + k.to_upper()))
	return "\n".join(lines)


func _act(ok: bool) -> void:
	Sound.play(&"coins" if ok else &"ui_error")
	if ok:
		GameState.save_campaign()
	_refresh()


func _units_text(units: Dictionary) -> String:
	if units.is_empty():
		return tr("PROV_NOBODY")
	var parts: PackedStringArray = []
	for k: String in units:
		parts.append("%s: %d" % [tr(GameData.unit(k).get("plural_key", k)), int(units[k])])
	return ", ".join(parts)


func _cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k: String in cost:
		parts.append("%d %s" % [int(round(float(cost[k]))), tr("RES_" + k.to_upper())])
	return ", ".join(parts)


# ------------------------------------------------------------------ splitting armies

## The split dialog: for each unit (or ship) type a slider "how many leave"; Halve, Split, Cancel.
func _open_split(army_id: int, fleet: bool = false) -> void:
	var a := {"units": campaign.fleet_by_id(army_id)["ships"]} if fleet else campaign.army_by_id(army_id)
	for n in _split_box.get_children():
		n.queue_free()
	_split_sliders.clear()
	var title := Label.new()
	title.text = tr("FLEET_SPLIT_TITLE" if fleet else "SPLIT_TITLE")
	title.add_theme_font_size_override("font_size", 26)
	_split_box.add_child(title)
	for k: String in a["units"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var name_l := Label.new()
		name_l.text = tr(GameData.unit(k)["plural_key"])
		name_l.custom_minimum_size = Vector2(200, 0)
		name_l.add_theme_font_size_override("font_size", 20)
		row.add_child(name_l)
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = int(a["units"][k])
		slider.step = 1
		slider.custom_minimum_size = Vector2(300, 48)
		row.add_child(slider)
		var val := Label.new()
		val.custom_minimum_size = Vector2(120, 0)
		val.add_theme_font_size_override("font_size", 20)
		val.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var total: int = int(a["units"][k])
		slider.value_changed.connect(func(v: float) -> void: val.text = "%d / %d" % [int(v), total])
		val.text = "0 / %d" % total
		row.add_child(val)
		_split_sliders[k] = slider
		_split_box.add_child(row)
	var hint := Label.new()
	hint.text = tr("SPLIT_HINT")
	hint.add_theme_font_size_override("font_size", 16)
	_split_box.add_child(hint)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	buttons.add_child(_make_button(tr("SPLIT_HALF"), func() -> void:
		for k: String in _split_sliders:
			(_split_sliders[k] as HSlider).value = floor((_split_sliders[k] as HSlider).max_value / 2.0)))
	buttons.add_child(_make_button(tr("SPLIT_DO"), func() -> void: _do_split(army_id, fleet)))
	buttons.add_child(_make_button(tr("PROV_CANCEL"), func() -> void: _split_panel.visible = false))
	_split_box.add_child(buttons)
	_split_panel.visible = true


func _do_split(army_id: int, fleet: bool = false) -> void:
	var units := {}
	for k: String in _split_sliders:
		units[k] = int((_split_sliders[k] as HSlider).value)
	var new_id := campaign.split_fleet(army_id, units) if fleet else campaign.split_army(army_id, units)
	if new_id < 0:
		return   # nothing chosen, everyone would leave, or the soldiers aboard would not fit: keep the dialog open
	_split_panel.visible = false
	if fleet:
		sel_fleet = new_id
	else:
		sel_army = new_id
	GameState.save_campaign()
	_refresh()


# ------------------------------------------------------------------ turn, popups

func _end_turn() -> void:
	if _busy or _event_panel.visible:
		return
	if not campaign.random_events.pending.is_empty():
		_run_events(Callable())   # this turn's events need an answer first
		return
	_deselect_army()
	_deselect_fleet()
	Sound.play(&"end_turn")
	GameState.turn_report = PackedStringArray()
	for e in campaign.begin_end_turn():
		if e["type"] == "war_declared":
			GameState.turn_report.append(tr("EVENT_WAR_DECLARED") % _faction_name(e["by"]))
		elif e["type"] == "tower_alert":
			GameState.turn_report.append(tr("EVENT_TOWER_ALERT") % [_faction_name(e["faction"]), int(e["power"]),
					campaign.map.names[e["province"]]])
		elif e["type"] == "spy":
			var line := _spy_text(e)
			if line != "":
				GameState.turn_report.append(line)
		elif e["type"] == "naval_battle":
			var line := _naval_report(e)
			if line != "":
				GameState.turn_report.append(line)
		elif e["type"] == "battle" and e.get("landing", false) and e["attacker"] != 0 and _visibility()[e["province"]] == 1:
			# another faction's landing that you can see
			GameState.turn_report.append(tr("EVENT_AI_LANDING_WON" if e["won"] else "EVENT_AI_LANDING_LOST")
					% [_faction_name(e["attacker"]), campaign.map.names[e["province"]]])
	GameState.save_campaign()
	_continue_turn()


## Answers the AI's attacks on the player one by one (fight or auto-resolve), then finishes the turn.
func _continue_turn() -> void:
	while not campaign.pending_defenses.is_empty():
		var d: Dictionary = campaign.pending_defenses[0]
		if not campaign.defense_valid(d):
			campaign.pending_defenses.pop_front()
			continue
		_defense_prompt(d)
		return
	if not campaign.pending_proposals.is_empty():
		_proposal_prompt(campaign.pending_proposals[0])
		return
	_finish_turn()


## An AI faction's offer (peace / alliance / trade): accept or refuse, then the turn goes on.
func _proposal_prompt(p: Dictionary) -> void:
	var text := tr("OFFER_" + String(p["kind"]).to_upper()) % _faction_name(p["from"])
	text += "\n" + tr("DIPLO_OPINION") % campaign.diplomacy.opinion(p["from"], 0)["value"]
	_show_popup(text, [
		[tr("OFFER_ACCEPT"), func() -> void:
			campaign.pending_proposals.pop_front()
			campaign.diplomacy.accept_offer(p)
			GameState.turn_report.append(tr("OFFER_ACCEPTED_" + String(p["kind"]).to_upper()) % _faction_name(p["from"]))
			_popup.visible = false
			GameState.save_campaign()
			_continue_turn()],
		[tr("OFFER_REFUSE"), func() -> void:
			campaign.pending_proposals.pop_front()
			campaign.diplomacy.refuse_offer(p)
			_popup.visible = false
			GameState.save_campaign()
			_continue_turn()],
	])


func _defense_prompt(d: Dictionary) -> void:
	if d.has("fleet"):
		_naval_defense_prompt(d)
		return
	var a := campaign.army_by_id(d["army"])
	var target: int = d["province"]
	selected = target
	camera.position = view.province_pos(target)
	_refresh()
	var ours := campaign.defenders(target, a["faction"])
	var mine := AutoBattle.power(ours, true) * (1.0 + campaign.defense_bonus(target, a["units"])) \
			* campaign.heroes.auto_factor(campaign.heroes.defending_hero(target, a["faction"]))
	var theirs := AutoBattle.power(a["units"]) * campaign.heroes.auto_factor(campaign.heroes.of_army(d["army"]))
	var ratio := mine / maxf(theirs, 0.001)
	var odds := "ODDS_GOOD" if ratio > 1.4 else ("ODDS_EVEN" if ratio > 0.8 else "ODDS_BAD")
	var lines: PackedStringArray = [tr("DEFENSE_TITLE") % [_faction_name(a["faction"]), campaign.map.names[target]],
			tr("DEFENSE_ATTACKERS") % _units_text(a["units"]), tr("DEFENSE_OURS") % _units_text(ours)]
	if a.has("landing"):
		lines.insert(1, tr("DEFENSE_LANDING"))
	elif d.get("raid", false):
		lines.insert(1, tr("DEFENSE_RAID") % _res_text(campaign.raid_loot(target)))
	if campaign.defense_bonus(target) > 0.0:
		lines.append(tr("DEFENSE_WALLS"))
	lines.append(tr(odds))
	lines.append(_hero_line(campaign.heroes.defending_hero(target, a["faction"])))
	_show_popup("\n".join(lines), [
		[tr("DEFENSE_FIGHT"), func() -> void: _defend_fight(d)],
		[tr("PREBATTLE_AUTO"), func() -> void: _defend_auto(d)],
	])


func _defend_auto(d: Dictionary) -> void:
	_popup.visible = false
	campaign.pending_defenses.pop_front()
	var r := campaign.attack(d["army"], d["province"], {}, bool(d.get("raid", false)))
	_report_defense(r)
	GameState.save_campaign()
	_refresh()
	_show_defense_result(r)


func _defend_fight(d: Dictionary) -> void:
	campaign.pending_defenses.pop_front()
	var a := campaign.army_by_id(d["army"])
	GameState.pending_battle = {"army": d["army"], "province": d["province"], "attacker": a["units"].duplicate(),
			"defender": campaign.defenders(d["province"], a["faction"]), "defense": campaign.defense_bonus(d["province"]),
			"defender_faction": campaign.owner[d["province"]], "attacker_faction": a["faction"], "player_defends": true,
			"raid": bool(d.get("raid", false)),
			"hero0": int(campaign.heroes.defending_hero(d["province"], a["faction"]).get("id", -1)),
			"hero1": int(campaign.heroes.of_army(d["army"]).get("id", -1))}
	GameState.battle_outcome = {}
	GameState.battle_mode = &"campaign"
	GameState.save_campaign()
	get_tree().change_scene_to_file(Scenes.BATTLE)


func _report_defense(r: Dictionary) -> void:
	if r.is_empty():
		return
	var where: String = campaign.map.names[r["province"]]
	var key := "EVENT_LOST_PROVINCE" if r["won"] else "EVENT_REPELLED"
	if r.get("raid", false) and r["won"]:
		GameState.turn_report.append(tr("EVENT_RAIDED") % [_faction_name(r["attacker"]), where, _res_text(r.get("loot", {}))])
		return
	if r.get("landing", false):
		key = "EVENT_LANDING_TOOK" if r["won"] else "EVENT_LANDING_REPELLED"
	GameState.turn_report.append(tr(key) % [_faction_name(r["attacker"]), where])


## The result of a defence (the player's point of view); OK carries on with the turn.
func _show_defense_result(r: Dictionary) -> void:
	if r.is_empty():
		_continue_turn()
		return
	var where: String = campaign.map.names[r["province"]]
	var text := (tr("DEFENSE_LOST") if r["won"] else tr("DEFENSE_HELD")) % where
	if r["won"] and r.get("raid", false):
		text = tr("DEFENSE_RAIDED") % [where, _res_text(r.get("loot", {}))]
	text += "\n" + tr("BATTLE_LOSSES") % [r["defender_lost"], r["attacker_lost"]]
	if r.has("escaped_to"):
		text += "\n" + tr("DEFENSE_ESCAPED") % campaign.map.names[r["escaped_to"]]
	text += _plunder_text(r, false) + _hero_report(r)
	_show_popup(text, [["OK", func() -> void:
		_harvest_then(func() -> void:
			_popup.visible = false
			_continue_turn())]])


func _finish_turn() -> void:
	var events := campaign.finish_end_turn()
	GameState.save_campaign()
	_refresh()
	var lines: PackedStringArray = [tr("TURN_BEGINS") % campaign.turn]
	lines.append_array(GameState.turn_report)
	for h in campaign.heroes.of_faction(0):   # a level waiting for a perk choice
		if not (h["offer"] as Array).is_empty():
			lines.append(tr("HERO_LEVELS_WAITING") % HeroArt.name_of(h))
	GameState.turn_report = PackedStringArray()
	var game_over := ""
	var game_text := ""
	var waiting: Array[Dictionary] = []
	for e in events:
		match e["type"]:
			"starving":
				lines.append(tr("EVENT_STARVING"))
			"famine_held":
				lines.append(tr("EVENT_FAMINE_HELD") % int(e["turns"]))
			"tech_done":
				Sound.play(&"research_done")
				lines.append(tr("REPORT_TECH_DONE") % tr("TECH_" + String(e["tech"]).to_upper()))
				_tech_prompt = campaign.research.current(0) == "" and not campaign.research.options(0).is_empty()
			"new_week":
				lines.append(tr("TURN_NEW_WEEK") % int(e["week"]))
				var wk := String(e.get("event", ""))
				if wk != "":
					lines.append(tr("WEEK_EVENT_LINE") % [tr("WEEK_" + wk.to_upper()), tr("WEEK_" + wk.to_upper() + "_DESC")])
				for p: int in e.get("invaded", []):
					lines.append(tr("WEEK_INVADED_YOU") % campaign.map.names[p])
			"army_waiting":
				lines.append(tr("EVENT_ARMY_WAITING") % campaign.map.names[e["province"]])
				waiting.append(e)
			"naval_battle":   # your fleets sailing on into an enemy fleet
				var line := _naval_report(e)
				if line != "":
					lines.append(line)
			"fleet_waiting":   # your fleet sailed up to an enemy fleet and awaits orders
				lines.append(tr("EVENT_FLEET_WAITING"))
				waiting.append(e)
			"horde_wave":
				lines.append(tr("REPORT_HORDE_WAVE") % int(e["wave"]))
			"horde":
				lines.append(tr("REPORT_HORDE") % campaign.map.names[int(e["province"])])
			"rebellion":
				lines.append(tr("REPORT_REBELLION") % campaign.map.names[int(e["province"])])
			"winter":
				lines.append(tr("REPORT_WINTER"))
			"victory", "defeat":
				game_over = e["type"]
				if String(e.get("reason", "")) == "hill":
					game_text = tr("GAME_VICTORY_HILL") if game_over == "victory" else tr("GAME_DEFEAT_HILL") % _faction_name(int(e["by"]))
	if game_over != "":
		GameState.delete_save()
		if game_text == "":
			game_text = tr("GAME_VICTORY" if game_over == "victory" else "GAME_DEFEAT")
		_show_popup(game_text, [[tr("MENU_BACK"), _to_menu]])
	else:
		_run_events(func() -> void: _show_summary(lines, waiting))


func _show_summary(lines: PackedStringArray, waiting: Array[Dictionary]) -> void:
	if lines.size() > 1:
		var buttons: Array = [["OK", _close_popup]]
		if _tech_prompt:   # a technology was learned: choose the next one
			_tech_prompt = false
			buttons.push_front([tr("TECH_OPEN"), func() -> void:
				_popup.visible = false
				_research_screen.open(campaign)])
		if not waiting.is_empty():
			var w: Dictionary = waiting[0]
			buttons.push_front([tr("EVENT_DECIDE"), func() -> void:
				_popup.visible = false
				if w.has("fleet"):
					camera.position = view.zone_pos(w["zone"])
					_naval_prebattle(w["fleet"], w["zone"])
					return
				selected = campaign.army_by_id(w["army"]).get("province", selected)
				camera.position = view.province_pos(selected)
				_pre_battle(w["army"], w["province"])])
		_show_popup("\n".join(lines), buttons)


# ------------------------------------------------------------------ random events

## Shows the pending events one by one; `then` runs after the last answer.
func _run_events(then: Callable) -> void:
	_after_events = then
	_next_event()


func _next_event() -> void:
	var evs := campaign.random_events
	if evs.pending.is_empty():
		_event_panel.visible = false
		_refresh()
		if _after_events.is_valid():
			var cb := _after_events
			_after_events = Callable()
			cb.call()
		return
	var ev: Dictionary = evs.pending[0]
	var key := "EVT_" + String(ev["key"]).to_upper()
	var tex := _event_texture(ev)
	_event_picture.texture = tex
	_event_picture.material = KilnFrames.team_material(Color(campaign.factions[ev["faction"]]["color"]))
	_event_picture.visible = tex != null
	_event_title.text = tr(key + "_TITLE")
	_event_text.text = tr(key + "_TEXT").format(_event_words(ev))
	if ev["province"] >= 0:
		selected = ev["province"]
		camera.position = view.province_pos(selected)
	for n in _event_choices.get_children():
		n.queue_free()
	for i in evs.choices(ev).size():
		var choice: Dictionary = evs.choices(ev)[i]
		var lines: PackedStringArray = [tr(choice["key"])]
		var details: PackedStringArray = []
		var cost := evs.cost(ev, i)
		if not cost.is_empty():
			details.append(tr("EVT_COST") % _cost_text(cost))
		for e in evs.effects(ev, i):
			details.append(_effect_text(ev, e))
		if details.is_empty():
			details.append(tr("EVT_NOTHING"))
		lines.append(" · ".join(details))
		var ok := evs.can_choose(ev, i)
		if not ok:
			lines.append(tr("EVT_CANT_AFFORD"))
		var b := _make_button("\n".join(lines), func() -> void: _answer_event(ev, i))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(620, 74)
		b.add_theme_font_size_override("font_size", 19)
		b.disabled = not ok
		_event_choices.add_child(b)
	_event_panel.visible = true
	Sound.play(&"event")
	_refresh()


func _answer_event(ev: Dictionary, i: int) -> void:
	if not campaign.random_events.choose(ev, i):
		return
	campaign.random_events.pending.erase(ev)
	GameState.save_campaign()
	_next_event()


## The words an event's texts may use: {province}, {faction}, {building}.
func _event_words(ev: Dictionary) -> Dictionary:
	var words := {"province": "", "faction": "", "building": ""}
	if ev["province"] >= 0:
		words["province"] = campaign.map.names[ev["province"]]
	if ev["other"] >= 0:
		words["faction"] = _faction_name(ev["other"])
	if ev["building"] != "":
		words["building"] = tr(GameData.building(ev["building"]).get("name_key", ev["building"]))
	return words


func _effect_text(ev: Dictionary, e: Dictionary) -> String:
	var words := _event_words(ev)
	match String(e["type"]):
		"res":
			var parts: PackedStringArray = []
			for k: String in e["res"]:
				parts.append(tr("EVT_FX_RES").format({"res": tr("RES_" + k.to_upper()), "amount": "%+d" % int(e["res"][k])}))
			return ", ".join(parts)
		"yield":
			words["res"] = tr("EVT_ALL_INCOME") if e["res"] == "all" else tr("RES_" + String(e["res"]).to_upper())
			words["pct"] = "%+d" % int(round((float(e["mult"]) - 1.0) * 100.0))
			words["turns"] = int(e["turns"])
			return tr("EVT_FX_YIELD_PROVINCE" if e["scope"] == "province" else "EVT_FX_YIELD_FACTION").format(words)
		"units":
			return tr("EVT_FX_UNITS").format({"count": int(e["count"]),
					"unit": tr(GameData.unit(e["kind"]).get("plural_key", e["kind"]))})
		"lose_units":
			return tr("EVT_FX_LOSE_UNITS").format({"pct": int(round(float(e["fraction"]) * 100.0))})
		"opinion":
			words["amount"] = "%+d" % int(e["amount"])
			return tr("EVT_FX_OPINION").format(words)
		"revolt":
			return tr("EVT_FX_REVOLT").format(words)
		"level":
			return tr("EVT_FX_LEVEL").format(words)
		"building":
			return tr("EVT_FX_BUILDING").format(words)
	return ""


func _event_texture(ev: Dictionary) -> Texture2D:
	var pic := String(campaign.random_events.data(ev).get("picture", ""))
	var base := ""
	if pic.begins_with("building:"):
		base = KilnFrames.building_base(pic.trim_prefix("building:"), campaign.factions[ev["faction"]]["race"])
	elif pic.begins_with("unit:"):
		var roster := campaign.roster(ev["faction"])
		if not roster.is_empty():
			base = KilnFrames.unit_base(roster[clampi(int(pic.trim_prefix("unit:")), 0, roster.size() - 1)])
	elif pic == "castle":
		base = KilnFrames.town_base(campaign.factions[ev["faction"]]["race"], true)
	if base == "" or not KilnFrames.exists(base):
		return null
	return KilnFrames.first_frame(base)[0]


## Active event effects (plague, harvest...) shown in a province's panel.
func _event_mods_text(p: int) -> PackedStringArray:
	var out: PackedStringArray = []
	var mods := campaign.random_events.province_mods(p)
	mods.append_array(campaign.random_events.faction_mods(0))
	for m in mods:
		out.append(tr("EVT_ACTIVE").format({"name": tr("EVT_" + String(m["key"]).to_upper() + "_TITLE"), "turns": m["turns"]}))
	return out


func _show_battle(r: Dictionary) -> void:
	var where: String = campaign.map.names[r["province"]]
	var head := tr("BATTLE_WON_AT") % where if r["won"] else tr("BATTLE_LOST_AT") % where
	var text := head + "\n" + tr("BATTLE_LOSSES") % [r["attacker_lost"], r["defender_lost"]] + _plunder_text(r, true) \
			+ _hero_report(r)
	if r.has("loot"):
		text += "\n" + tr("RAID_LOOT_GOT") % [where, _res_text(r["loot"])]
	if campaign.winner == 0:
		GameState.delete_save()
		_show_popup(text + "\n\n" + tr("GAME_VICTORY"), [[tr("MENU_BACK"), _to_menu]])
	else:
		_show_popup(text, [["OK", func() -> void: _harvest_then(_close_popup)]])


## What the player's heroes got out of a battle: experience, or a flight home.
func _hero_report(r: Dictionary) -> String:
	var out := ""
	for pre in ["hero", "defender_hero"]:
		var h := campaign.heroes.by_id(int(r.get(pre, -1)))
		if h.is_empty() or h["faction"] != 0:
			continue
		if int(r.get(pre + "_xp", 0)) > 0:
			out += "\n" + tr("HERO_XP_GAINED") % [HeroArt.name_of(h), int(r[pre + "_xp"])]
		if r.get(pre + "_fled", false):
			out += "\n" + tr("HERO_FLED") % HeroArt.name_of(h)
		if not (h["offer"] as Array).is_empty():
			out += "\n" + tr("HERO_LEVELS_WAITING") % HeroArt.name_of(h)
	return out


## Plunder (orc race perk) taken by the player in this battle, as a line for the result ("" if none).
func _plunder_text(r: Dictionary, player_attacked: bool) -> String:
	var gold := int(r.get("plunder", 0))
	var ours: bool = (r["won"] and player_attacked) or (not r["won"] and not player_attacked)
	var out := ""
	if r.has("treasure") and int(r.get("attacker", -1)) == 0:   # ancient ruins taken
		out += "\n" + tr("TRAIT_TREASURE_GOT") % _res_text(r["treasure"])
	if gold <= 0 or not ours or not campaign.has_perk(0, "plunder"):
		return out
	return out + "\n" + tr("PERK_PLUNDER_GOT") % gold


## "120 Gold, 20 Mana".
func _res_text(res: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k: String in res:
		if int(round(float(res[k]))) != 0:
			parts.append("%d %s" % [int(round(float(res[k]))), tr("RES_" + k.to_upper())])
	return ", ".join(parts)


## Soul harvest (undead race perk) waiting for the player after a battle: the chooser, then `then`.
func _harvest_then(then: Callable) -> void:
	var h := campaign.pending_harvest
	if h.is_empty() or int(h["faction"]) != 0 or (h["pool"] as Dictionary).is_empty() \
			or campaign.army_by_id(h["army"]).is_empty():
		campaign.pending_harvest = {}
		then.call()
		return
	var mana := int(campaign.player()["res"]["mana"])
	_show_popup(tr("PERK_HARVEST_TITLE") % mana, [[tr("PERK_HARVEST_DONE"), func() -> void:
		campaign.pending_harvest = {}
		GameState.save_campaign()
		_refresh()
		then.call()]])
	for k: String in h["pool"]:
		var cost := campaign.harvest_cost(k)
		var n := mini(int(h["pool"][k]), mana / cost)
		var b := _make_button(tr("PERK_HARVEST_ITEM") % [int(h["pool"][k]), _unit_name(k), cost], func() -> void:
			campaign.harvest(k, n)
			_harvest_then(then))
		b.disabled = n <= 0
		if n > 0 and n < int(h["pool"][k]):
			b.text += "  " + tr("PERK_HARVEST_AFFORD") % n
		b.custom_minimum_size = Vector2(560, 60)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_popup_list.add_child(b)
	_popup_list.visible = true


## Blood sacrifice (demon race perk): give up soldiers of an army (a batch of a kind) for gold or mana.
func _show_sacrifice(army_id: int) -> void:
	var a := campaign.army_by_id(army_id)
	if a.is_empty():
		_close_popup()
		_refresh()
		return
	_show_popup(tr("PERK_SACRIFICE_TITLE"), [[tr("PERK_HARVEST_DONE"), func() -> void:
		_close_popup()
		GameState.save_campaign()
		_refresh()]])
	for k: String in a["units"]:
		var n := mini(int(a["units"][k]), Campaign.RECRUIT_BATCH)
		for into in ["gold", "mana"]:
			var gain: int = campaign.sacrifice_value(k, n, into)[into]
			var b := _make_button(tr("PERK_SACRIFICE_" + into.to_upper()) % [n, _unit_name(k), gain], func() -> void:
				campaign.sacrifice(army_id, k, n, into)
				_show_sacrifice(army_id))
			b.disabled = gain <= 0
			b.custom_minimum_size = Vector2(560, 56)
			_popup_list.add_child(b)
	_popup_list.visible = true


func _unit_name(kind: String) -> String:
	return tr(String(GameData.unit(kind).get("plural_key", GameData.unit(kind).get("name_key", kind))))


## buttons: [[text, callable], ...]
func _show_popup(text: String, buttons: Array) -> void:
	_popup_label.text = text
	for n in _popup_list.get_children():
		n.queue_free()
	_popup_list.visible = false
	for n in _popup_buttons.get_children():
		n.queue_free()
	for b: Array in buttons:
		_popup_buttons.add_child(_make_button(b[0], b[1]))
	_popup.visible = true


## A chooser: one wide button per item ([text, callable]) under `text`, and Cancel.
func _show_list(text: String, items: Array) -> void:
	_show_popup(text, [[tr("PROV_CANCEL"), _close_popup]])
	for it: Array in items:
		var b := _make_button(it[0], it[1])
		b.custom_minimum_size = Vector2(560, 60)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_popup_list.add_child(b)
	_popup_list.visible = true


func _close_popup() -> void:
	_popup.visible = false


## The Menu button: keep a copy of the game, or go back to the main menu (the game autosaves).
func _game_menu() -> void:
	_show_popup(tr("GAME_MENU_TITLE"), [[tr("PROV_CANCEL"), _close_popup]])
	_popup_list.add_child(_list_button(tr("GAME_SAVE_COPY"), func() -> void:
		var ok := GameState.save_copy()
		_show_popup(tr("GAME_COPY_SAVED") if ok else tr("GAME_SAVE_FAILED"), [["OK", _close_popup]])))
	_popup_list.add_child(_list_button(tr("GAME_TO_MAIN_MENU"), _to_menu))
	_popup_list.add_child(SoundSettings.rows())
	_popup_list.visible = true


func _list_button(text: String, cb: Callable) -> Button:
	var b := _make_button(text, cb)
	b.custom_minimum_size = Vector2(560, 60)
	return b


func _to_menu() -> void:
	GameState.save_campaign()
	get_tree().change_scene_to_file(Scenes.MAIN_MENU)


# ------------------------------------------------------------------ HUD building

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.add_theme_stylebox_override("panel", UiTheme.box("strip"))
	hud.add_child(bar)
	_hud_parts.append(bar)
	_top = HBoxContainer.new()
	_top.add_theme_constant_override("separation", 8)
	bar.add_child(_top)
	var menu := _make_button("", _game_menu)
	menu.icon = UiKit.icon("menu")
	menu.expand_icon = true
	menu.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.custom_minimum_size = Vector2(60, 56)
	menu.tooltip_text = tr("MENU_MENU")
	_top.add_child(menu)
	for k in Campaign.RESOURCES:   # resources: icon, amount and the change per turn under it
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 2)
		chip.tooltip_text = tr("RES_" + k.to_upper())
		chip.add_child(UiKit.icon_rect(k, 34))
		var nums := VBoxContainer.new()
		nums.add_theme_constant_override("separation", -6)
		nums.alignment = BoxContainer.ALIGNMENT_CENTER
		nums.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var val := UiKit.label("", 19)
		var delta := UiKit.label("", 13)
		nums.add_child(val)
		nums.add_child(delta)
		chip.add_child(nums)
		chip.custom_minimum_size = Vector2(86, 0)
		_res_labels[k] = [val, delta]
		_top.add_child(chip)
	_tech_button = _make_button("", func() -> void: _research_screen.open(campaign))
	_tech_button.icon = UiKit.icon("research")
	_tech_button.expand_icon = true
	_tech_button.add_theme_constant_override("icon_max_width", 34)
	_tech_button.add_theme_font_size_override("font_size", 14)
	_tech_button.custom_minimum_size = Vector2(150, 56)
	_tech_button.clip_text = true
	_top.add_child(_tech_button)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top.add_child(gap)
	_turn_label = Label.new()
	_turn_label.add_theme_font_size_override("font_size", 16)
	_turn_label.add_theme_constant_override("line_spacing", -4)
	_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_turn_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_turn_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_top.add_child(_turn_label)
	var end := _make_button(tr("HUD_END_TURN"), _end_turn)
	end.icon = UiKit.icon("end_turn")
	end.expand_icon = true
	end.add_theme_constant_override("icon_max_width", 34)
	end.add_theme_font_size_override("font_size", 18)
	end.custom_minimum_size = Vector2(170, 56)
	_top.add_child(end)

	_panel = PanelContainer.new()
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -PANEL_W - 8
	_panel.offset_right = -8
	_panel.offset_top = 76
	_panel.offset_bottom = -8
	_panel.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.17, 0.9)))
	hud.add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	_panel_box = VBoxContainer.new()
	_panel_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_panel_box)

	# "next army" and diplomacy: square icon buttons bottom-left, under the thumb
	var corner := HBoxContainer.new()
	corner.add_theme_constant_override("separation", 10)
	corner.anchor_top = 1.0
	corner.anchor_bottom = 1.0
	corner.offset_left = 12
	corner.offset_top = -108
	corner.offset_bottom = -12
	hud.add_child(corner)
	_hud_parts.append(corner)
	corner.add_child(UiKit.action_button("next", tr("ACT_NEXT_ARMY"), _next_army))
	corner.add_child(UiKit.action_button("diplomacy", tr("ACT_DIPLOMACY"), func() -> void: _diplo.open(campaign)))

	_popup = PanelContainer.new()
	_popup.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_popup.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_popup.grow_vertical = Control.GROW_DIRECTION_BOTH
	_popup.add_theme_stylebox_override("panel", UiTheme.panel())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	_popup.add_child(vb)
	_popup_label = Label.new()
	_popup_label.add_theme_font_size_override("font_size", 22)
	_popup_label.custom_minimum_size = Vector2(520, 0)
	_popup_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_popup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_popup_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	vb.add_child(_popup_label)
	_popup_list = VBoxContainer.new()
	_popup_list.add_theme_constant_override("separation", 10)
	vb.add_child(_popup_list)
	_popup_buttons = HBoxContainer.new()
	_popup_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_popup_buttons.add_theme_constant_override("separation", 14)
	vb.add_child(_popup_buttons)
	_popup.visible = false
	hud.add_child(_popup)
	_split_panel = PanelContainer.new()
	_split_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_split_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_split_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_split_panel.add_theme_stylebox_override("panel", UiTheme.panel())
	_split_box = VBoxContainer.new()
	_split_box.add_theme_constant_override("separation", 10)
	_split_panel.add_child(_split_box)
	_split_panel.visible = false
	hud.add_child(_split_panel)
	_build_event_panel(hud)
	_city = CityScreen.new()
	hud.add_child(_city)
	_diplo = DiplomacyScreen.new()
	hud.add_child(_diplo)
	_diplo.changed.connect(_refresh)
	_city.changed.connect(_refresh)
	_heroes_screen = HeroScreen.new()
	hud.add_child(_heroes_screen)
	_heroes_screen.changed.connect(_refresh)
	_research_screen = ResearchScreen.new()
	hud.add_child(_research_screen)
	_research_screen.changed.connect(_refresh)


func _build_event_panel(hud: CanvasLayer) -> void:
	_event_panel = PanelContainer.new()
	_event_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_event_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_event_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_event_panel.add_theme_stylebox_override("panel", UiTheme.panel())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_event_panel.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	vb.add_child(head)
	_event_picture = TextureRect.new()
	_event_picture.custom_minimum_size = Vector2(128, 128)
	_event_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_event_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(_event_picture)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(texts)
	_event_title = Label.new()
	_event_title.add_theme_font_size_override("font_size", 30)
	_event_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	_event_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	texts.add_child(_event_title)
	_event_text = Label.new()
	_event_text.add_theme_font_size_override("font_size", 20)
	_event_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event_text.custom_minimum_size = Vector2(476, 0)
	_event_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	texts.add_child(_event_text)
	_event_choices = VBoxContainer.new()
	_event_choices.add_theme_constant_override("separation", 10)
	vb.add_child(_event_choices)
	_event_panel.visible = false
	hud.add_child(_event_panel)


func _style(color: Color) -> StyleBox:
	return UiTheme.frame_for(color, 12)


func _add_text(text: String, size: int, color: Color = Color(0.92, 0.92, 0.96), translate: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(PANEL_W - 40, 0)
	if not translate:
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_panel_box.add_child(l)
	return l


func _add_button(text: String, cb: Callable) -> Button:
	var b := _make_button(text, cb)
	b.custom_minimum_size = Vector2(PANEL_W - 40, 52)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 17)
	_panel_box.add_child(b)
	return b


func _make_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(110, 56)
	b.add_theme_font_size_override("font_size", 20)
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.pressed.connect(cb)
	return b
