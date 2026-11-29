extends Node2D
## The strategic map screen.
## Tap a province: its panel (build, upgrade, recruit). Tap your army: it is selected and the provinces it
## reaches this turn light up. Tap any province: the route is drawn (numbers = turn of arrival); tap it again
## or press the button to march. Long routes continue by themselves next turns through your own land; at a
## foreign province the army stops and you choose: fight the battle yourself, auto-resolve, or hold back.

const PANEL_W := 420.0

var campaign: Campaign
var view: WorldMapView
var camera: TouchCamera
var selected: int = -1
var sel_army: int = -1
var plan_target: int = -1
var plan_path := PackedInt32Array()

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
var _diplo: DiplomacyScreen
var _split_panel: PanelContainer
var _split_box: VBoxContainer
var _split_sliders: Dictionary = {}
var _event_panel: PanelContainer
var _event_picture: TextureRect
var _event_title: Label
var _event_text: Label
var _event_choices: VBoxContainer
var _after_events: Callable   # what happens once every pending event is answered


func _ready() -> void:
	campaign = GameState.campaign
	if campaign == null:
		get_tree().change_scene_to_file.call_deferred(Scenes.MAIN_MENU)
		return
	RenderingServer.set_default_clear_color(Color("#2d5fae"))
	view = WorldMapView.new()
	add_child(view)
	view.setup(campaign)
	camera = TouchCamera.new()
	camera.bounds = Rect2(Vector2.ZERO, view.world_size())
	camera.position = view.province_pos(campaign.player()["capital"])
	camera.zoom = Vector2(0.9, 0.9)
	camera.min_zoom = 0.15   # the map is big: let the player see a whole continent
	add_child(camera)
	camera.tapped.connect(_on_tap)
	_build_hud()
	selected = campaign.player()["capital"]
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


# ------------------------------------------------------------------ input

func _on_tap(world_pos: Vector2) -> void:
	if _popup.visible or _busy or _city.visible or _split_panel.visible or _diplo.visible or _event_panel.visible:
		return
	var p := view.province_at(world_pos)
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
	plan_target = -1
	plan_path = PackedInt32Array()


## Cycles through your armies that can still move and centres the camera on the next one.
func _next_army() -> void:
	var ready: Array[Dictionary] = []
	for a in campaign.armies:
		if a["faction"] == 0 and int(a["mp"]) > 0:
			ready.append(a)
	if ready.is_empty():
		return
	var idx := 0
	for i in ready.size():
		if ready[i]["id"] == sel_army:
			idx = (i + 1) % ready.size()
	var a: Dictionary = ready[idx]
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


func _pre_battle(army_id: int, target: int) -> void:
	var a := campaign.army_by_id(army_id)
	var def := campaign.defenders(target, 0)
	var mine := AutoBattle.power(a["units"])
	var theirs := AutoBattle.power(def) * (1.0 + campaign.defense_bonus(target))
	var ratio := mine / maxf(theirs, 0.001)
	var odds := "ODDS_GOOD" if ratio > 1.4 else ("ODDS_EVEN" if ratio > 0.8 else "ODDS_BAD")
	var lines: PackedStringArray = [tr("PREBATTLE_TITLE") % campaign.map.names[target],
			tr("PREBATTLE_YOURS") % _units_text(a["units"]),
			tr("PREBATTLE_THEIRS") % [_faction_name(campaign.owner[target]), _units_text(def)]]
	if campaign.defense_bonus(target) > 0.0:
		lines.append(tr("PREBATTLE_WALLS"))
	lines.append(tr(odds))
	lines.append(tr("PREBATTLE_MANA") % int(campaign.player()["res"]["mana"]))
	_show_popup("\n".join(lines), [
		[tr("PREBATTLE_FIGHT"), func() -> void: _fight(army_id, target)],
		[tr("PREBATTLE_AUTO"), func() -> void: _auto_battle(army_id, target)],
		[tr("PREBATTLE_HOLD"), func() -> void:
			var held := campaign.army_by_id(army_id)
			if not held.is_empty():
				held["path"] = []
			_popup.visible = false
			_refresh()],
	])


func _fight(army_id: int, target: int) -> void:
	var a := campaign.army_by_id(army_id)
	GameState.pending_battle = {"army": army_id, "province": target, "attacker": a["units"].duplicate(),
			"defender": campaign.defenders(target, 0), "defense": campaign.defense_bonus(target),
			"defender_faction": campaign.owner[target]}
	GameState.battle_outcome = {}
	GameState.battle_mode = &"campaign"
	GameState.save_campaign()
	get_tree().change_scene_to_file(Scenes.BATTLE)


func _auto_battle(army_id: int, target: int) -> void:
	_popup.visible = false
	var r := campaign.attack(army_id, target)
	_after_battle(r)


## Back from a battle the player fought: apply its outcome (or nothing, if the app was closed mid-battle).
func _return_from_battle() -> void:
	var pb := GameState.pending_battle
	var out := GameState.battle_outcome
	GameState.pending_battle = {}
	GameState.battle_outcome = {}
	GameState.battle_mode = &"play"
	if out.is_empty():
		return
	campaign.player()["res"]["mana"] = float(out["mana0"])
	var enemy_f: int = pb["attacker_faction"] if pb.get("player_defends", false) else pb["defender_faction"]
	if enemy_f >= 0:
		campaign.factions[enemy_f]["res"]["mana"] = float(out["mana1"])
	var r := campaign.attack(pb["army"], pb["province"], out)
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
	if r["won"]:
		selected = r["province"]
	GameState.save_campaign()
	_refresh()
	_show_battle(r)


# ------------------------------------------------------------------ refresh

func _visibility() -> PackedByteArray:
	if campaign.config.get("fog", true):
		return campaign.visible_to(0)
	var all := PackedByteArray()
	all.resize(campaign.map.province_count)
	all.fill(1)
	return all


func _refresh() -> void:
	var reach: PackedInt32Array = []
	var a := campaign.army_by_id(sel_army) if sel_army >= 0 else {}
	if not a.is_empty():
		for p: int in campaign.reachable(a):
			reach.append(p)
		if plan_target >= 0:
			var pts := PackedVector2Array([view.province_pos(a["province"])])
			for p in plan_path:
				pts.append(view.province_pos(p))
			view.set_plan(pts, campaign.path_turns(a, plan_path), not campaign.is_friendly(0, plan_target))
		else:
			view.clear_plan()
	else:
		sel_army = -1
		view.clear_plan()
	view.refresh(selected, reach, _visibility(), sel_army)
	_refresh_top()
	_refresh_panel()


func _refresh_top() -> void:
	var inc := campaign.income(0)
	var res: Dictionary = campaign.player()["res"]
	for k in Campaign.RESOURCES:
		var d := int(round(inc[k]))
		(_res_labels[k] as Label).text = "%s %d %s%d" % [tr("RES_" + k.to_upper()), int(res[k]), "+" if d >= 0 else "", d]
		(_res_labels[k] as Label).add_theme_color_override("font_color", Color(1, 0.6, 0.55) if d < 0 else Color.WHITE)
	_turn_label.text = tr("HUD_TURN") % campaign.turn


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
	_panel.visible = selected >= 0
	if selected < 0:
		return
	var c := campaign
	var p := selected
	var vis := _visibility()
	var o := c.owner[p]
	_add_text(c.map.names[p], 28, Color.WHITE)
	_add_text(_faction_name(o), 20, Color(c.factions[o]["color"]).lightened(0.3) if o >= 0 else Color(0.8, 0.8, 0.85))
	_add_text(tr("PROV_TERRAIN_LEVEL") % [tr(GameData.terrain(c.map.terrain[p])["name_key"]), c.level[p]], 18)
	var a := c.army_by_id(sel_army) if sel_army >= 0 else {}
	if not a.is_empty() and p != a["province"]:
		_route_panel(a, p)
		return
	if vis[p] == 0:
		_add_text(tr("PROV_UNKNOWN"), 18, Color(0.75, 0.75, 0.8))
		return
	var mine := _player_armies(p)
	for i in mine.size():
		var army: Dictionary = mine[i]
		var label := tr("PROV_YOUR_ARMY") % _units_text(army["units"]) if mine.size() == 1 \
				else tr("PROV_ARMY_N") % [i + 1, _units_text(army["units"])]
		_add_text(label, 19, Color(1.0, 0.95, 0.6) if army["id"] == sel_army else Color(0.7, 0.85, 1.0))
		_add_text(tr("PROV_MOVE_POINTS") % [int(army["mp"]), Campaign.MOVE_POINTS], 16, Color(0.8, 0.85, 0.95))
		var id: int = army["id"]
		if army["id"] == sel_army and int(army["mp"]) > 0:
			_add_text(tr("PROV_PICK_TARGET"), 16, Color(1, 0.92, 0.5))
		elif int(army["mp"]) > 0:
			_add_button(tr("PROV_SELECT_ARMY"), func() -> void:
				sel_army = id
				_refresh())
		if AutoBattle.count(army["units"]) > 1:
			_add_button(tr("PROV_SPLIT"), func() -> void: _open_split(id))
		if not (army["path"] as Array).is_empty():
			var dest: int = army["path"][army["path"].size() - 1]
			_add_text(tr("PROV_ORDER") % c.map.names[dest], 16, Color(0.8, 0.85, 0.95))
			_add_button(tr("PROV_CANCEL_ORDER"), func() -> void:
				c.army_by_id(id)["path"] = []
				_refresh())
	if mine.size() > 1:
		_add_button(tr("PROV_MERGE_ALL"), func() -> void:
			var into: int = sel_army if mine.any(func(x: Dictionary) -> bool: return x["id"] == sel_army) else mine[0]["id"]
			for other in mine:
				if other["id"] != into:
					c.merge_armies(into, other["id"])
			sel_army = into
			GameState.save_campaign()
			_refresh())
	for army in c.armies_in(p):
		if army["faction"] != 0 and o != army["faction"]:
			_add_text(tr("PROV_ENEMY_ARMY") % [_faction_name(army["faction"]), _units_text(army["units"])], 18, Color(1, 0.65, 0.6))
	if o > 0:
		var st := campaign.diplomacy.state(0, o)
		_add_text(tr("PROV_RELATION") % tr("DIPLO_STATE_" + st.to_upper()), 17,
				{"war": Color(1, 0.6, 0.55), "peace": Color(0.85, 0.9, 1), "alliance": Color(0.6, 1, 0.65)}[st])
		_add_button(tr("HUD_DIPLOMACY"), func() -> void: _diplo.open(campaign, o))
	if o == 0:
		_owned_panel(p)
	else:
		_add_text(tr("PROV_DEFENDERS") % _units_text(c.defenders(p, 0)), 18)


## Panel while an army is selected and another province is tapped: the route and the march button.
func _route_panel(a: Dictionary, p: int) -> void:
	if plan_target != p or plan_path.is_empty():
		var o := campaign.owner[p]
		var blocked_by_peace := o > 0 and not campaign.diplomacy.at_war(0, o)
		_add_text(tr("ROUTE_PEACE") % _faction_name(o) if blocked_by_peace else tr("ROUTE_NONE"), 18, Color(1, 0.7, 0.6))
		_add_button(tr("PROV_CANCEL"), func() -> void:
			_deselect_army()
			_refresh())
		return
	var turns := campaign.path_turns(a, plan_path)
	var last_turn: int = turns[turns.size() - 1]
	var hostile := not campaign.is_friendly(0, p)
	if hostile and _visibility()[p] == 1:
		_add_text(tr("PROV_DEFENDERS") % _units_text(campaign.defenders(p, 0)), 18)
	_add_text(tr("ROUTE_NOW") if last_turn == 0 else tr("ROUTE_TURNS") % (last_turn + 1), 18, Color(0.75, 1.0, 0.7))
	_add_button(tr("ROUTE_ATTACK") if hostile else tr("ROUTE_MARCH"), _march)
	_add_text(tr("ROUTE_HINT"), 15, Color(0.75, 0.75, 0.82))
	_add_button(tr("PROV_CANCEL"), func() -> void:
		_clear_plan()
		_refresh())


func _owned_panel(p: int) -> void:
	var c := campaign
	var y := c.province_yield(p)
	var parts: PackedStringArray = []
	for k in Campaign.RESOURCES:
		if y.get(k, 0.0) > 0.0:
			parts.append("+%d %s" % [int(round(y[k])), tr("RES_" + k.to_upper())])
	_add_text(tr("PROV_YIELD") % ", ".join(parts), 17, Color(0.8, 0.95, 0.75))
	_add_text(tr("CITY_SLOTS") % [(c.buildings[p] as Array).size(), c.slots(p)], 17)
	for line in _event_mods_text(p):
		_add_text(line, 17, Color(1.0, 0.85, 0.5))
	for t: String in ["overview", "build", "recruit"]:
		var b := _add_button(tr({"overview": "CITY_TAB_OVERVIEW", "build": "CITY_TAB_BUILD", "recruit": "CITY_TAB_RECRUIT"}[t]),
				func() -> void: _city.open(campaign, p, t))
		b.custom_minimum_size = Vector2(PANEL_W - 40, 60)
		b.add_theme_font_size_override("font_size", 22)


func _act(ok: bool) -> void:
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

## The split dialog: for each unit type a slider "how many leave"; Halve, Split, Cancel.
func _open_split(army_id: int) -> void:
	var a := campaign.army_by_id(army_id)
	for n in _split_box.get_children():
		n.queue_free()
	_split_sliders.clear()
	var title := Label.new()
	title.text = tr("SPLIT_TITLE")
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
	buttons.add_child(_make_button(tr("SPLIT_DO"), func() -> void: _do_split(army_id)))
	buttons.add_child(_make_button(tr("PROV_CANCEL"), func() -> void: _split_panel.visible = false))
	_split_box.add_child(buttons)
	_split_panel.visible = true


func _do_split(army_id: int) -> void:
	var units := {}
	for k: String in _split_sliders:
		units[k] = int((_split_sliders[k] as HSlider).value)
	var new_id := campaign.split_army(army_id, units)
	if new_id < 0:
		return   # nothing chosen, or everyone would leave: keep the dialog open
	_split_panel.visible = false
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
	GameState.turn_report = PackedStringArray()
	for e in campaign.begin_end_turn():
		if e["type"] == "war_declared":
			GameState.turn_report.append(tr("EVENT_WAR_DECLARED") % _faction_name(e["by"]))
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
	var a := campaign.army_by_id(d["army"])
	var target: int = d["province"]
	selected = target
	camera.position = view.province_pos(target)
	_refresh()
	var ours := campaign.defenders(target, a["faction"])
	var mine := AutoBattle.power(ours) * (1.0 + campaign.defense_bonus(target))
	var theirs := AutoBattle.power(a["units"])
	var ratio := mine / maxf(theirs, 0.001)
	var odds := "ODDS_GOOD" if ratio > 1.4 else ("ODDS_EVEN" if ratio > 0.8 else "ODDS_BAD")
	var lines: PackedStringArray = [tr("DEFENSE_TITLE") % [_faction_name(a["faction"]), campaign.map.names[target]],
			tr("DEFENSE_ATTACKERS") % _units_text(a["units"]), tr("DEFENSE_OURS") % _units_text(ours)]
	if campaign.defense_bonus(target) > 0.0:
		lines.append(tr("DEFENSE_WALLS"))
	lines.append(tr(odds))
	lines.append(tr("PREBATTLE_MANA") % int(campaign.player()["res"]["mana"]))
	_show_popup("\n".join(lines), [
		[tr("DEFENSE_FIGHT"), func() -> void: _defend_fight(d)],
		[tr("PREBATTLE_AUTO"), func() -> void: _defend_auto(d)],
	])


func _defend_auto(d: Dictionary) -> void:
	_popup.visible = false
	campaign.pending_defenses.pop_front()
	var r := campaign.attack(d["army"], d["province"])
	_report_defense(r)
	GameState.save_campaign()
	_refresh()
	_show_defense_result(r)


func _defend_fight(d: Dictionary) -> void:
	campaign.pending_defenses.pop_front()
	var a := campaign.army_by_id(d["army"])
	GameState.pending_battle = {"army": d["army"], "province": d["province"], "attacker": a["units"].duplicate(),
			"defender": campaign.defenders(d["province"], a["faction"]), "defense": campaign.defense_bonus(d["province"]),
			"defender_faction": campaign.owner[d["province"]], "attacker_faction": a["faction"], "player_defends": true}
	GameState.battle_outcome = {}
	GameState.battle_mode = &"campaign"
	GameState.save_campaign()
	get_tree().change_scene_to_file(Scenes.BATTLE)


func _report_defense(r: Dictionary) -> void:
	if r.is_empty():
		return
	var where: String = campaign.map.names[r["province"]]
	var key := "EVENT_LOST_PROVINCE" if r["won"] else "EVENT_REPELLED"
	GameState.turn_report.append(tr(key) % [_faction_name(r["attacker"]), where])


## The result of a defence (the player's point of view); OK carries on with the turn.
func _show_defense_result(r: Dictionary) -> void:
	if r.is_empty():
		_continue_turn()
		return
	var where: String = campaign.map.names[r["province"]]
	var text := (tr("DEFENSE_LOST") if r["won"] else tr("DEFENSE_HELD")) % where
	text += "\n" + tr("BATTLE_LOSSES") % [r["defender_lost"], r["attacker_lost"]]
	if r.has("escaped_to"):
		text += "\n" + tr("DEFENSE_ESCAPED") % campaign.map.names[r["escaped_to"]]
	_show_popup(text, [["OK", func() -> void:
		_popup.visible = false
		_continue_turn()]])


func _finish_turn() -> void:
	var events := campaign.finish_end_turn()
	GameState.save_campaign()
	_refresh()
	var lines: PackedStringArray = [tr("TURN_BEGINS") % campaign.turn]
	lines.append_array(GameState.turn_report)
	GameState.turn_report = PackedStringArray()
	var game_over := ""
	var waiting: Array[Dictionary] = []
	for e in events:
		match e["type"]:
			"starving":
				lines.append(tr("EVENT_STARVING"))
			"army_waiting":
				lines.append(tr("EVENT_ARMY_WAITING") % campaign.map.names[e["province"]])
				waiting.append(e)
			"victory", "defeat":
				game_over = e["type"]
	if game_over != "":
		GameState.delete_save()
		_show_popup(tr("GAME_VICTORY" if game_over == "victory" else "GAME_DEFEAT"), [[tr("MENU_BACK"), _to_menu]])
	else:
		_run_events(func() -> void: _show_summary(lines, waiting))


func _show_summary(lines: PackedStringArray, waiting: Array[Dictionary]) -> void:
	if lines.size() > 1:
		var buttons: Array = [["OK", _close_popup]]
		if not waiting.is_empty():
			var w: Dictionary = waiting[0]
			buttons.push_front([tr("EVENT_DECIDE"), func() -> void:
				_popup.visible = false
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
	var text := head + "\n" + tr("BATTLE_LOSSES") % [r["attacker_lost"], r["defender_lost"]]
	if campaign.winner == 0:
		GameState.delete_save()
		_show_popup(text + "\n\n" + tr("GAME_VICTORY"), [[tr("MENU_BACK"), _to_menu]])
	else:
		_show_popup(text, [["OK", _close_popup]])


## buttons: [[text, callable], ...]
func _show_popup(text: String, buttons: Array) -> void:
	_popup_label.text = text
	for n in _popup_buttons.get_children():
		n.queue_free()
	for b: Array in buttons:
		_popup_buttons.add_child(_make_button(b[0], b[1]))
	_popup.visible = true


func _close_popup() -> void:
	_popup.visible = false


func _to_menu() -> void:
	GameState.save_campaign()
	get_tree().change_scene_to_file(Scenes.MAIN_MENU)


# ------------------------------------------------------------------ HUD building

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.17, 0.88)))
	hud.add_child(bar)
	_top = HBoxContainer.new()
	_top.add_theme_constant_override("separation", 12)
	bar.add_child(_top)
	_top.add_child(_make_button(tr("MENU_MENU"), _to_menu))
	for k in Campaign.RESOURCES:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 17)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_res_labels[k] = l
		_top.add_child(l)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top.add_child(gap)
	_turn_label = Label.new()
	_turn_label.add_theme_font_size_override("font_size", 20)
	_turn_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_turn_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_top.add_child(_turn_label)
	var end := _make_button(tr("HUD_END_TURN"), _end_turn)
	end.custom_minimum_size = Vector2(190, 56)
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

	# "next army": bottom-left, under the thumb
	var next := _make_button(tr("HUD_NEXT_ARMY"), _next_army)
	next.custom_minimum_size = Vector2(210, 64)
	next.anchor_top = 1.0
	next.anchor_bottom = 1.0
	next.offset_left = 12
	next.offset_top = -76
	next.offset_bottom = -12
	next.offset_right = 222
	hud.add_child(next)
	var diplo := _make_button(tr("HUD_DIPLOMACY"), func() -> void: _diplo.open(campaign))
	diplo.anchor_top = 1.0
	diplo.anchor_bottom = 1.0
	diplo.offset_left = 12
	diplo.offset_top = -152
	diplo.offset_bottom = -88
	diplo.offset_right = 222
	hud.add_child(diplo)

	_popup = PanelContainer.new()
	_popup.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_popup.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_popup.grow_vertical = Control.GROW_DIRECTION_BOTH
	_popup.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.17, 1.0)))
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
	_split_panel.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.17, 1.0)))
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


func _build_event_panel(hud: CanvasLayer) -> void:
	_event_panel = PanelContainer.new()
	_event_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_event_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_event_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var st := _style(Color(0.1, 0.08, 0.17, 1.0))
	st.border_color = Color(0.85, 0.7, 0.35)
	st.set_border_width_all(3)
	st.set_content_margin_all(18)
	_event_panel.add_theme_stylebox_override("panel", st)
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


func _style(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(8)
	s.set_content_margin_all(12)
	return s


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
