extends Node2D
## The strategic map screen: tap a province to see it in the side panel; build, upgrade, recruit there;
## march an army to a neighbouring province (battles auto-resolve); end the turn. Autosaves after actions.

const PANEL_W := 420.0

var campaign: Campaign
var view: WorldMapView
var camera: TouchCamera
var selected: int = -1
var moving_army: int = -1

var _top: HBoxContainer
var _res_labels: Dictionary = {}
var _turn_label: Label
var _panel: PanelContainer
var _panel_box: VBoxContainer
var _popup: PanelContainer
var _popup_label: Label
var _popup_buttons: HBoxContainer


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
	add_child(camera)
	camera.tapped.connect(_on_tap)
	_build_hud()
	selected = campaign.player()["capital"]
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		GameState.save_campaign()


# ------------------------------------------------------------------ input

func _on_tap(world_pos: Vector2) -> void:
	if _popup.visible:
		return
	var p := view.province_at(world_pos)
	if moving_army >= 0:
		var a := campaign.army_by_id(moving_army)
		if p >= 0 and campaign.can_move(a, p):
			var r := campaign.move_army(moving_army, p)
			moving_army = -1
			selected = p
			GameState.save_campaign()
			_refresh()
			if r.get("type", "") == "battle":
				_show_battle(r)
			return
		moving_army = -1
	selected = p
	_refresh()


# ------------------------------------------------------------------ refresh

func _visibility() -> PackedByteArray:
	if campaign.config.get("fog", true):
		return campaign.visible_to(0)
	var all := PackedByteArray()
	all.resize(campaign.map.province_count)
	all.fill(1)
	return all


func _refresh() -> void:
	var targets: PackedInt32Array = []
	if moving_army >= 0:
		var a := campaign.army_by_id(moving_army)
		for q in campaign.map.neighbors[a["province"]]:
			targets.append(q)
	view.refresh(selected, targets, _visibility())
	_refresh_top()
	_refresh_panel()


func _refresh_top() -> void:
	var inc := campaign.income(0)
	var res: Dictionary = campaign.player()["res"]
	for k in Campaign.RESOURCES:
		var d := int(round(inc[k]))
		(_res_labels[k] as Label).text = "%s %d (%s%d)" % [tr("RES_" + k.to_upper()), int(res[k]), "+" if d >= 0 else "", d]
		(_res_labels[k] as Label).add_theme_color_override("font_color", Color(1, 0.6, 0.55) if d < 0 else Color.WHITE)
	_turn_label.text = tr("HUD_TURN") % campaign.turn


func _faction_name(f: int) -> String:
	if f < 0:
		return tr("FACTION_NEUTRAL")
	if f == 0:
		return tr("FACTION_YOU")
	return tr("FACTION_NAME") % campaign.map.names[campaign.factions[f]["capital"]]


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
	_add_text(c.map.names[p], 28, Color.WHITE, false)
	var owner_label := _add_text(_faction_name(o), 20, Color(c.factions[o]["color"]).lightened(0.3) if o >= 0 else Color(0.8, 0.8, 0.85), false)
	owner_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_add_text(tr("PROV_TERRAIN_LEVEL") % [tr(GameData.terrain(c.map.terrain[p])["name_key"]), c.level[p]], 18)
	if moving_army >= 0:
		_add_text(tr("PROV_CHOOSE_TARGET"), 20, Color(1, 0.92, 0.5))
		_add_button(tr("PROV_CANCEL"), func() -> void: moving_army = -1; _refresh())
		return
	if vis[p] == 0:
		_add_text(tr("PROV_UNKNOWN"), 18, Color(0.75, 0.75, 0.8))
		return
	if o == 0:
		_owned_panel(p)
	else:
		var def := c.defenders(p, 0)
		_add_text(tr("PROV_DEFENDERS") % _units_text(def), 18)
	for a in c.armies_in(p):
		if a["faction"] == 0:
			_add_text(tr("PROV_YOUR_ARMY") % _units_text(a["units"]), 20, Color(0.7, 0.85, 1.0))
			if int(a["moves"]) > 0:
				var id: int = a["id"]
				_add_button(tr("PROV_MARCH"), func() -> void: moving_army = id; _refresh())
			else:
				_add_text(tr("PROV_NO_MOVES"), 16, Color(0.75, 0.75, 0.8))
		elif o != a["faction"]:
			_add_text(tr("PROV_ENEMY_ARMY") % [_faction_name(a["faction"]), _units_text(a["units"])], 18, Color(1, 0.65, 0.6))


func _owned_panel(p: int) -> void:
	var c := campaign
	var y := c.province_yield(p)
	var parts: PackedStringArray = []
	for k in Campaign.RESOURCES:
		if y.get(k, 0.0) > 0.0:
			parts.append("+%d %s" % [int(round(y[k])), tr("RES_" + k.to_upper())])
	_add_text(tr("PROV_YIELD") % ", ".join(parts), 17, Color(0.8, 0.95, 0.75))
	var built: Array = c.buildings[p]
	var names: PackedStringArray = []
	for b: String in built:
		names.append(tr(GameData.building(b)["name_key"]))
	_add_text(tr("PROV_BUILDINGS") % [built.size(), c.slots(p), ", ".join(names) if not names.is_empty() else "—"], 18)
	for b in c.build_options(p):
		var cost: Dictionary = GameData.building(b)["cost"]
		var btn := _add_button(tr("PROV_BUILD") % [tr(GameData.building(b)["name_key"]), _cost_text(cost)],
				func() -> void: _act(c.build(0, p, b)))
		btn.disabled = not c.can_afford(0, cost)
	if c.level[p] < Campaign.MAX_LEVEL:
		var cost := c.upgrade_cost(p)
		var up := _add_button(tr("PROV_UPGRADE") % [c.level[p] + 1, _cost_text(cost)], func() -> void: _act(c.upgrade(0, p)))
		up.disabled = not c.can_afford(0, cost)
	if c.can_recruit(p):
		for kind in ["knight", "archer"]:
			var cost := c.recruit_cost(kind, Campaign.RECRUIT_BATCH)
			var r := _add_button(tr("PROV_RECRUIT") % [Campaign.RECRUIT_BATCH, tr(GameData.unit(kind)["name_key"]), _cost_text(cost)],
					func() -> void: _act(c.recruit(0, p, kind)))
			r.disabled = not c.can_afford(0, cost)
	else:
		_add_text(tr("PROV_NEED_BARRACKS"), 16, Color(0.75, 0.75, 0.8))


func _act(ok: bool) -> void:
	if ok:
		GameState.save_campaign()
	_refresh()


func _units_text(units: Dictionary) -> String:
	if units.is_empty():
		return tr("PROV_NOBODY")
	var parts: PackedStringArray = []
	for k: String in units:
		parts.append("%d %s" % [int(units[k]), tr(GameData.unit(k).get("name_key", k))])
	return ", ".join(parts)


func _cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k: String in cost:
		parts.append("%d %s" % [int(round(float(cost[k]))), tr("RES_" + k.to_upper())])
	return ", ".join(parts)


# ------------------------------------------------------------------ turn, popups

func _end_turn() -> void:
	moving_army = -1
	var events := campaign.end_turn()
	GameState.save_campaign()
	_refresh()
	var lines: PackedStringArray = [tr("TURN_BEGINS") % campaign.turn]
	var game_over := ""
	for e in events:
		match e["type"]:
			"battle":
				var where: String = campaign.map.names[e["province"]]
				if e["won"]:
					lines.append(tr("EVENT_LOST_PROVINCE") % [_faction_name(e["attacker"]), where])
				else:
					lines.append(tr("EVENT_REPELLED") % [_faction_name(e["attacker"]), where])
			"starving":
				lines.append(tr("EVENT_STARVING"))
			"victory", "defeat":
				game_over = e["type"]
	if game_over != "":
		GameState.delete_save()
		_show_popup(tr("GAME_VICTORY" if game_over == "victory" else "GAME_DEFEAT"), true)
	elif lines.size() > 1:
		_show_popup("\n".join(lines), false)


func _show_battle(r: Dictionary) -> void:
	var where: String = campaign.map.names[r["province"]]
	var head := tr("BATTLE_WON_AT") % where if r["won"] else tr("BATTLE_LOST_AT") % where
	var text := head + "\n" + tr("BATTLE_LOSSES") % [r["attacker_lost"], r["defender_lost"]]
	_show_popup(text, campaign.winner == 0)
	if campaign.winner == 0:
		GameState.delete_save()
		_popup_label.text += "\n\n" + tr("GAME_VICTORY")


func _show_popup(text: String, to_menu: bool) -> void:
	_popup_label.text = text
	for n in _popup_buttons.get_children():
		n.queue_free()
	if to_menu:
		_popup_buttons.add_child(_make_button(tr("MENU_BACK"), func() -> void: get_tree().change_scene_to_file(Scenes.MAIN_MENU)))
	else:
		_popup_buttons.add_child(_make_button("OK", func() -> void: _popup.visible = false))
	_popup.visible = true


# ------------------------------------------------------------------ HUD building

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.17, 0.88)))
	hud.add_child(bar)
	_top = HBoxContainer.new()
	_top.add_theme_constant_override("separation", 18)
	bar.add_child(_top)
	_top.add_child(_make_button(tr("MENU_MENU"), func() -> void:
		GameState.save_campaign()
		get_tree().change_scene_to_file(Scenes.MAIN_MENU)))
	for k in Campaign.RESOURCES:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 18)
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

	_popup = PanelContainer.new()
	_popup.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_popup.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.17, 0.96)))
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
	vb.add_child(_popup_buttons)
	_popup.visible = false
	hud.add_child(_popup)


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
