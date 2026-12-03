class_name CityScreen
extends Control
## Full-screen city menu over the map, with three tabs:
##   overview — the city picture (for now the castle/village sprite), level and upgrade, income, buildings, army;
##   build    — building cards with their pictures, effect, cost and state;
##   recruit  — the race's units: list on the left, an animated preview with stats on the right and the amount
##              (×1 / ×5 / ×10 or a slider) with the total cost;
##   ships    — only on a coast: the race's three ships (docs/naval.md) built in the port, ×1 / ×5.
## Emits `changed` after any purchase (the map refreshes) and `closed`.

signal changed
signal closed

const TABS := ["overview", "build", "recruit", "ships"]
const TAB_ICONS := {"overview": "city", "build": "build", "recruit": "recruit", "ships": "ships"}
const TAB_KEYS := {"overview": "CITY_TAB_OVERVIEW", "build": "CITY_TAB_BUILD", "recruit": "CITY_TAB_RECRUIT",
		"ships": "CITY_TAB_SHIPS"}

var campaign: Campaign
var province: int = -1
var tab: String = "overview"

var _tab_buttons: Dictionary = {}
var _content: Control
var _title: Label
var _res_box: HBoxContainer
# recruit tab state
var _unit: String = ""
var _amount: int = 1
var _preview: UnitPreview
var _slider: HSlider
var _amount_label: Label
var _total_box: HBoxContainer
var _recruit_button: Button
var _stats_box: VBoxContainer
var _ship: String = ""


func open(c: Campaign, p: int, start_tab: String) -> void:
	campaign = c
	province = p
	tab = start_tab
	if tab == "ships" and not c.is_coastal(p):
		tab = "overview"
	_unit = ""
	_ship = ""
	visible = true
	_rebuild()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := Panel.new()   # the whole screen in the big wood-and-gold frame
	bg.add_theme_stylebox_override("panel", UiTheme.panel())
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	root.add_child(top)
	_title = _label("", 30)
	top.add_child(_title)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	for t: String in TABS:
		var b := _button(tr(TAB_KEYS[t]), _switch.bind(t))
		b.icon = UiKit.icon(TAB_ICONS[t])
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 36)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(160, 56)
		_tab_buttons[t] = b
		top.add_child(b)
	var close := _button("✕", func() -> void:
		visible = false
		closed.emit())
	close.custom_minimum_size = Vector2(64, 56)
	top.add_child(close)
	_res_box = HBoxContainer.new()
	_res_box.add_theme_constant_override("separation", 12)
	root.add_child(_res_box)
	_content = MarginContainer.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_content)
	visible = false


func _switch(t: String) -> void:
	tab = t
	_rebuild()


func _rebuild() -> void:
	if campaign == null:
		return
	_title.text = campaign.map.names[province]
	for t: String in _tab_buttons:
		(_tab_buttons[t] as Button).set_pressed_no_signal(t == tab)
		(_tab_buttons[t] as Button).visible = t != "ships" or campaign.is_coastal(province)
	for n in _res_box.get_children():
		n.queue_free()
	_res_box.add_child(UiKit.label(tr("ACT_TREASURY"), 17, Color(0.85, 0.85, 0.95)))
	_res_box.add_child(UiKit.treasury(campaign.player()["res"]))
	for n in _content.get_children():
		_content.remove_child(n)
		n.queue_free()
	match tab:
		"build":
			_content.add_child(_build_tab())
		"recruit":
			_content.add_child(_recruit_tab())
		"ships":
			_content.add_child(_ships_tab())
		_:
			_content.add_child(_overview_tab())


func _after_purchase() -> void:
	GameState.save_campaign()
	changed.emit()
	_rebuild()


func _race() -> String:
	return campaign.factions[maxi(campaign.owner[province], 0)]["race"]


# ------------------------------------------------------------------ overview

func _overview_tab() -> Control:
	var c := campaign
	var p := province
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	var fac: Dictionary = c.factions[maxi(c.owner[p], 0)]
	var is_capital: bool = fac["capital"] == p
	var pic := TextureRect.new()
	pic.texture = KilnFrames.first_frame(KilnFrames.town_base(fac["race"], is_capital))[0]
	pic.material = KilnFrames.team_material(Color(fac["color"]))
	pic.custom_minimum_size = Vector2(380, 380)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(pic)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 10)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	info.add_child(_label(tr("PROV_TERRAIN_LEVEL") % [tr(GameData.terrain(c.map.terrain[p])["name_key"]), c.level[p]], 22))
	if is_capital:
		info.add_child(_label(tr("CITY_CAPITAL") + " " + tr("CITY_CAPITAL_ALL_BUILDINGS"), 19, Color(1, 0.88, 0.5)))
	if c.traits[p] != "":
		var tl := _label("%s — %s" % [tr("TRAIT_" + c.traits[p].to_upper()), tr("TRAIT_" + c.traits[p].to_upper() + "_DESC")],
				18, Color(1.0, 0.86, 0.55))
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(tl)
	var y := c.province_yield(p)
	var gain := {}
	for k in Campaign.RESOURCES + PackedStringArray(["science"]):
		if y.get(k, 0.0) > 0.0:
			gain[k] = y[k]
	var yrow := HBoxContainer.new()
	yrow.add_theme_constant_override("separation", 12)
	yrow.add_child(UiKit.label(tr("ACT_PER_TURN"), 20, Color(0.8, 0.95, 0.75)))
	yrow.add_child(UiKit.cost_row(gain, {}, 28, 20, true))
	info.add_child(yrow)
	var names: PackedStringArray = []
	for b: String in c.buildings[p]:
		names.append(tr(GameData.building(b)["name_key"]))
	info.add_child(_label(tr("PROV_BUILDINGS") % [c.used_slots(p), c.slots(p), ", ".join(names) if not names.is_empty() else "—"], 20))
	info.add_child(_label(tr("CITY_TOWN_HALL_LEVEL") % [c.level[p], Campaign.MAX_LEVEL], 18, Color(1, 0.88, 0.5)))
	var army := c.army_of(0, p)
	if not army.get("units", {}).is_empty():
		info.add_child(_label(tr("ACT_YOUR_ARMY"), 20, Color(0.7, 0.85, 1.0)))
		info.add_child(UiKit.units_grid(army["units"], 60))
	return row


# ------------------------------------------------------------------ build

func _build_tab() -> Control:
	var c := campaign
	var p := province
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	var built: Array = c.buildings[p]
	box.add_child(_label(tr("CITY_SLOTS") % [c.used_slots(p), c.slots(p)], 20))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	box.add_child(grid)
	var options := c.build_options(p)
	var team := KilnFrames.team_material(Color(c.factions[maxi(c.owner[p], 0)]["color"]))
	grid.add_child(_town_hall_card(team))
	for b: String in GameData.table("buildings"):
		var bd := GameData.building(b)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style(Color(0.15, 0.12, 0.24) if not built.has(b) else Color(0.14, 0.24, 0.16)))
		card.custom_minimum_size = Vector2(600, 190)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)
		var pic := TextureRect.new()
		var art := KilnFrames.building_base(b, _race())
		if art == KilnFrames.VILLAGE and bd.get("ships", false) and not c.ship_roster(0).is_empty():
			art = KilnFrames.unit_base(c.ship_roster(0)[0])   # no port art yet: the race's transport ship
		pic.texture = KilnFrames.first_frame(art)[0]
		pic.material = team
		pic.custom_minimum_size = Vector2(160, 160)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(pic)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(_label(tr(bd["name_key"]), 22))
		var eff := _label(_building_effect(b), 16, Color(0.8, 0.92, 0.78))
		eff.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		eff.custom_minimum_size = Vector2(390, 0)
		col.add_child(eff)
		if built.has(b):
			col.add_child(_label(tr("CITY_BUILT"), 18, Color(0.6, 1.0, 0.6)))
			if c.is_upgraded(p, b):
				col.add_child(_label(tr(String(bd.get("upgraded_key", "CITY_UPGRADED_PORT" if bd.get("ships", false) else "CITY_UPGRADED"))), 18,
						Color(1.0, 0.85, 0.45)))
			elif c.can_upgrade_building(p, b):
				var ucost: Dictionary = bd["upgrade_cost"]
				var ub := UiKit.text_cost_button(tr("CITY_UPGRADE_BUILDING"), ucost, c.player()["res"], func() -> void:
					if c.upgrade_building(0, p, b):
						_after_purchase())
				ub.disabled = not c.can_afford(0, ucost)
				col.add_child(ub)
			elif not bd.get("upgrade_cost", {}).is_empty() and not c.upgrade_tech_ok(0, b):   # e.g. the academy needs Writing
				col.add_child(_label(tr("CITY_UPGRADE_NEEDS_TECH") % tr("TECH_" + String(bd["upgrade_tech"]).to_upper()), 16,
						Color(0.75, 0.8, 1.0)))
		else:
			var cost := c.building_cost(0, b, p)
			var why := ""
			if bd.get("coastal", false) and not c.is_coastal(p):
				why = "CITY_NEEDS_COAST"   # a port needs the sea
			elif not c.building_terrain_ok(p, b):
				why = "CITY_NEEDS_TERRAIN"   # a mine needs hills or mountains
			elif not options.has(b):
				why = "CITY_NO_SLOT"
			var btn := UiKit.text_cost_button(tr(why) if why != "" else tr("CITY_BUILD"), cost, c.player()["res"], func() -> void:
				if c.build(0, p, b):
					Sound.play(&"build")
					_after_purchase())
			btn.disabled = not options.has(b) or not c.can_afford(0, cost)
			col.add_child(btn)
		grid.add_child(card)
	return scroll


## The town hall: its level is the province level (more building slots, income, higher units).
func _town_hall_card(team: Material) -> Control:
	var c := campaign
	var p := province
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _style(Color(0.24, 0.2, 0.12)))
	card.custom_minimum_size = Vector2(600, 190)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var pic := TextureRect.new()
	pic.texture = KilnFrames.first_frame(KilnFrames.town_base(_race(), false))[0]
	pic.material = team
	pic.custom_minimum_size = Vector2(160, 160)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(pic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(_label(tr("BUILD_TOWN_HALL") + " · " + tr("CITY_TOWN_HALL_LVL") % [c.level[p], Campaign.MAX_LEVEL], 22))
	var eff := _label(tr("CITY_TOWN_HALL_EFFECT") % int(GameData.table("campaign")["town_hall_gold"]), 16, Color(0.8, 0.92, 0.78))
	eff.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	eff.custom_minimum_size = Vector2(390, 0)
	col.add_child(eff)
	if c.level[p] < Campaign.MAX_LEVEL:
		var cost := c.upgrade_cost(p)
		var up := UiKit.text_cost_button(tr("CITY_TOWN_HALL_UP") % (c.level[p] + 1), cost, c.player()["res"], func() -> void:
			if c.upgrade(0, p):
				_after_purchase())
		up.disabled = not c.can_afford(0, cost)
		col.add_child(up)
	else:
		col.add_child(_label(tr("CITY_MAX_LEVEL"), 18, Color(1.0, 0.85, 0.45)))
	return card


func _building_effect(b: String) -> String:
	var bd := GameData.building(b)
	var parts: PackedStringArray = []
	var y: Dictionary = bd.get("yield", {})
	for k: String in y:
		parts.append(tr("CITY_EFFECT_YIELD") % [int(y[k]), tr("RES_" + k.to_upper())])
	var bonus: Array = bd.get("terrain_bonus", [])
	if not bonus.is_empty():
		var t: PackedStringArray = []
		for key: String in bonus:
			t.append(tr(GameData.terrain(key)["name_key"]))
		parts.append(tr("CITY_EFFECT_BONUS") % ", ".join(t))
	if bd.has("defense"):
		parts.append(tr("CITY_EFFECT_DEFENSE") % int(float(bd["defense"]) * 100))
	var unlocks: PackedStringArray = []
	for kind in campaign.roster(0):
		if (GameData.unit(kind).get("requires", {}).get("buildings", []) as Array).has(b):
			unlocks.append(tr(GameData.unit(kind)["plural_key"]))
	if not unlocks.is_empty():
		parts.append(tr("CITY_EFFECT_UNLOCKS") % ", ".join(unlocks))
	if bd.get("ships", false):
		var ships: PackedStringArray = []
		for kind in campaign.ship_roster(0):
			ships.append(tr(GameData.unit(kind)["plural_key"]))
		parts.append(tr("CITY_EFFECT_SHIPS") % ", ".join(ships))
	if bd.has("effect_key"):
		parts.append(tr(String(bd["effect_key"])))
	return "\n".join(parts)


# ------------------------------------------------------------------ recruit

func _recruit_tab() -> Control:
	var c := campaign
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(400, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	var roster := c.roster(0)
	if _unit == "" or not roster.has(_unit):
		_unit = roster[0]
	# one row per unit type: its button (icon + name) and, beside it, a square button for its elite version
	for kind in roster:
		if String(GameData.unit(kind).get("upgrade_of", "")) != "":
			continue
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		list.add_child(line)
		var b := _unit_button(kind)
		b.custom_minimum_size = Vector2(296, 72)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.text = tr(GameData.unit(kind)["plural_key"])
		line.add_child(b)
		for elite in roster:
			if String(GameData.unit(elite).get("upgrade_of", "")) == kind:
				var e := _unit_button(elite)
				e.custom_minimum_size = Vector2(80, 72)
				e.alignment = HORIZONTAL_ALIGNMENT_CENTER
				e.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
				UiTheme.style_button(e, true, Color(1.15, 1.0, 0.7))   # elite: a warmer, golden tile
				line.add_child(e)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	right.add_child(top)
	var preview_frame := PanelContainer.new()   # the wood-and-gold frame around the preview window
	preview_frame.add_theme_stylebox_override("panel", UiTheme.frame())
	preview_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(preview_frame)
	_preview = UnitPreview.new()
	_preview.custom_minimum_size = Vector2(340, 290)
	preview_frame.add_child(_preview)
	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_stats_box)
	_fill_stats()
	_preview.ready.connect(func() -> void: _preview.set_unit(_unit), CONNECT_ONE_SHOT)
	if _preview.is_node_ready():
		_preview.set_unit(_unit)

	var missing := c.recruit_missing(province, _unit)
	if not missing.is_empty():
		var needs: PackedStringArray = []
		for m in missing:
			if m.begins_with("level:"):
				needs.append(tr("REQ_LEVEL") % int(m.split(":")[1]))
			elif m.begins_with("upgraded:"):
				needs.append(tr("REQ_UPGRADED") % tr(GameData.building(m.trim_prefix("upgraded:"))["name_key"]))
			else:
				needs.append(tr(GameData.building(m)["name_key"]))
		right.add_child(_label(tr("CITY_RECRUIT_NEEDS") % ", ".join(needs), 20, Color(1, 0.7, 0.6)))
		return row
	var max_n := _max_affordable(_unit)
	var amounts := HBoxContainer.new()
	amounts.add_theme_constant_override("separation", 10)
	right.add_child(amounts)
	for n in [1, 5, 10]:
		amounts.add_child(_button("×%d" % n, func() -> void: _set_amount(n)))
	_slider = HSlider.new()
	_slider.min_value = 1
	_slider.max_value = maxi(max_n, 1)
	_slider.step = 1
	_slider.custom_minimum_size = Vector2(260, 48)
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.value_changed.connect(func(v: float) -> void: _set_amount(int(v)))
	amounts.add_child(_slider)
	_amount_label = _label("", 22)
	amounts.add_child(_amount_label)
	_total_box = HBoxContainer.new()
	_total_box.add_theme_constant_override("separation", 12)
	right.add_child(_total_box)
	_recruit_button = _button("", func() -> void:
		if c.recruit(0, province, _unit, _amount):
			Sound.play(&"recruit")
			_amount = 1
			_after_purchase())
	_recruit_button.custom_minimum_size = Vector2(360, 64)
	right.add_child(_recruit_button)
	# an elite: upgrade the base soldiers of the army standing here for the difference in price
	var base := String(GameData.unit(_unit).get("upgrade_of", ""))
	var army := c.army_of(0, province)
	var have := int(army.get("units", {}).get(base, 0)) if base != "" else 0
	if have > 0:
		right.add_child(_label(tr("CITY_UPGRADE_HINT"), 16, Color(0.78, 0.78, 0.86)))
		var ups := HBoxContainer.new()
		ups.add_theme_constant_override("separation", 10)
		right.add_child(ups)
		for n in [mini(have, 10), have]:
			var cost := c.unit_upgrade_cost(base, n, province)
			var ub := UiKit.text_cost_button(tr("CITY_UPGRADE_UNITS") % [n, tr(GameData.unit(base)["plural_key"]),
					tr(GameData.unit(_unit)["plural_key"])], cost, c.player()["res"], func() -> void:
				if c.upgrade_units(army["id"], base, n):
					_after_purchase(), Vector2(300, 84), 16)
			ub.disabled = not c.can_afford(0, cost)
			ups.add_child(ub)
			if have <= 10:
				break
	_set_amount(clampi(_amount, 1, maxi(max_n, 1)))
	return row


# ------------------------------------------------------------------ ships (coastal provinces)

func _ships_tab() -> Control:
	var c := campaign
	var p := province
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.custom_minimum_size = Vector2(400, 0)
	row.add_child(list)
	var roster := c.ship_roster(0)
	if roster.is_empty():
		return row
	if _ship == "" or not roster.has(_ship):
		_ship = roster[0]
	for kind in roster:
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = kind == _ship
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.icon = KilnFrames.first_frame(KilnFrames.unit_base(kind))[0]
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 64)
		b.add_theme_font_size_override("font_size", 19)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.clip_text = true
		b.text = tr(GameData.unit(kind)["plural_key"])
		b.custom_minimum_size = Vector2(400, 76)
		if not c.ship_missing(p, kind).is_empty():
			b.modulate = Color(0.6, 0.6, 0.66)
		b.pressed.connect(func() -> void:
			_ship = kind
			_rebuild())
		list.add_child(b)
	var harbour := c.fleet_at(0, c.port_zone(p))
	var hl := _label(tr("CITY_HARBOUR") % _units_text(harbour.get("ships", {})), 17, Color(0.7, 0.85, 1.0))
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hl.custom_minimum_size = Vector2(400, 0)
	list.add_child(hl)
	var info := _label(tr("CITY_SHIPS_INFO"), 15, Color(0.78, 0.78, 0.86))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(400, 0)
	list.add_child(info)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	right.add_child(top)
	var water := PanelContainer.new()   # the ship on a patch of sea
	water.add_theme_stylebox_override("panel", _style(Color(0.24, 0.5, 0.78)))
	water.custom_minimum_size = Vector2(340, 250)
	top.add_child(water)
	var pic := TextureRect.new()
	pic.texture = KilnFrames.first_frame(KilnFrames.unit_base(_ship))[0]
	pic.material = KilnFrames.team_material(Color(c.player()["color"]))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	water.add_child(pic)
	var stats := VBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(stats)
	var u := GameData.unit(_ship)
	stats.add_child(_label(tr(u["plural_key"]), 26))
	var desc := _label(tr(String(u["name_key"]) + "_DESC"), 16, Color(0.82, 0.82, 0.9))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(300, 0)
	stats.add_child(desc)
	for l in [tr("STAT_HP") % int(u["hp"]), tr("STAT_DAMAGE") % int(u["damage"]), tr("STAT_CAPACITY") % int(u.get("capacity", 0)),
			tr("STAT_SPEED") % int(u["speed"]), tr("STAT_COST") % _cost_text(u.get("cost", {})),
			tr("STAT_UPKEEP") % _cost_text(u.get("upkeep", {}), true)]:
		var sl := _label(l, 17)
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sl.custom_minimum_size = Vector2(300, 0)
		stats.add_child(sl)
	var missing := c.ship_missing(p, _ship)
	if not missing.is_empty():
		var needs: PackedStringArray = []
		for m in missing:
			if m.begins_with("level:"):
				needs.append(tr("REQ_LEVEL") % int(m.split(":")[1]))
			elif m.begins_with("upgraded:"):
				needs.append(tr("REQ_UPGRADED") % tr(GameData.building(m.trim_prefix("upgraded:"))["name_key"]))
			elif m == "coast":
				needs.append(tr("REQ_COAST"))
			elif m == "blockade":
				needs.append(tr("REQ_BLOCKADE"))
			else:
				needs.append(tr(GameData.building(m)["name_key"]))
		var nl := _label(tr("CITY_SHIP_NEEDS") % ", ".join(needs), 20, Color(1, 0.7, 0.6))
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.custom_minimum_size = Vector2(600, 0)
		right.add_child(nl)
		return row
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	right.add_child(buttons)
	for n in [1, 5]:
		var cost := c.recruit_cost(_ship, n)
		var b := UiKit.text_cost_button(tr("CITY_BUILD_SHIPS") % n, cost, c.player()["res"], func() -> void:
			if c.build_ships(0, p, _ship, n):
				Sound.play(&"build")
				_after_purchase(), Vector2(330, 80))
		b.disabled = not c.can_afford(0, cost)
		buttons.add_child(b)
	return row


## A toggle button with a unit's battle sprite as its icon (dimmed while it cannot be recruited here).
func _unit_button(kind: String) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = kind == _unit
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.icon = KilnFrames.first_frame(KilnFrames.unit_base(kind))[0]
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 60)
	b.add_theme_font_size_override("font_size", 19)
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.clip_text = true
	b.tooltip_text = tr(GameData.unit(kind)["plural_key"])
	if not campaign.recruit_missing(province, kind).is_empty():
		b.modulate = Color(0.6, 0.6, 0.66)
	b.pressed.connect(func() -> void:
		_unit = kind
		_amount = 1
		_rebuild())
	return b


func _fill_stats() -> void:
	var u := GameData.unit(_unit)
	_stats_box.add_child(_label(tr(u["plural_key"]), 26))
	var desc := _label(tr(String(u["name_key"]) + "_DESC"), 16, Color(0.82, 0.82, 0.9))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(300, 0)
	_stats_box.add_child(desc)
	var stats := HFlowContainer.new()   # icon + number per stat; the full text in the tooltip
	stats.add_theme_constant_override("h_separation", 16)
	_stats_box.add_child(stats)
	var stat := func(tex: Texture2D, value: String, tip: String) -> void:
		var box := HBoxContainer.new()
		box.tooltip_text = tip
		box.add_child(UiKit.tex_rect(tex, 30))
		box.add_child(UiKit.label(value, 20))
		stats.add_child(box)
	stat.call(UpgradeIcons.texture("health"), str(int(u["hp"])), tr("STAT_HP") % int(u["hp"]))
	if float(u.get("heal", 0)) > 0.0:
		stat.call(UpgradeIcons.texture("heal"), str(int(u["heal"])), tr("STAT_HEAL") % int(u["heal"]))
	elif String(u.get("raise", "")) != "" or float(u.get("charm_time", 0)) > 0.0 or float(u.get("shield", 0)) > 0.0:
		pass   # necromancers and succubi do not fight: their ability says what they do
	else:
		var ranged := float(u["range"]) > 40.0
		stat.call(UpgradeIcons.texture("ranged" if ranged else "melee"), str(int(u["damage"])),
				tr("STAT_DAMAGE") % int(u["damage"]) + "\n" + (tr("STAT_RANGE_RANGED") % int(u["range"]) if ranged else tr("STAT_RANGE_MELEE")))
	stat.call(UiKit.icon("move"), str(int(u["speed"])), tr("STAT_SPEED") % int(u["speed"]))
	stat.call(UpgradeIcons.texture("armor"), str(int(u.get("armor", 0))), tr("STAT_ARMOR") % int(u.get("armor", 0)))
	var lines: PackedStringArray = []
	var ab: PackedStringArray = []
	if float(u.get("charge", 1.0)) > 1.0:
		ab.append(tr("ABILITY_CHARGE") % float(u["charge"]))
	if u.get("fly", false):
		ab.append(tr("ABILITY_FLY"))
	if float(u.get("regen", 0)) > 0.0:
		ab.append(tr("ABILITY_REGEN") % float(u["regen"]))
	if float(u.get("heal", 0)) > 0.0:
		ab.append(tr("ABILITY_HEAL"))
	if String(u.get("raise", "")) != "":
		ab.append(tr("ABILITY_RAISE"))
	if float(u.get("siege", 1.0)) > 1.0:
		ab.append(tr("ABILITY_SIEGE") % float(u["siege"]))
	if float(u.get("splash", 0)) > 0.0:
		ab.append(tr("ABILITY_SPLASH" if u.get("projectile", false) else "ABILITY_CLEAVE") % int(u["splash"]))
	if float(u.get("burn", 0)) > 0.0:
		ab.append(tr("ABILITY_BURN") % [float(u["burn"]), float(u["burn_time"])])
	if float(u.get("charm_time", 0)) > 0.0:
		ab.append(tr("ABILITY_CHARM") % float(u["charm_time"]))
	if float(u.get("shield", 0)) > 0.0:
		ab.append(tr("ABILITY_SHIELD") % [int(u["shield"]), float(u["shield_time"])])
	if float(u.get("regen_forest", 0)) > 0.0:
		ab.append(tr("ABILITY_REGEN_FOREST") % float(u["regen_forest"]))
	if float(u.get("poison", 0)) > 0.0:
		ab.append(tr("ABILITY_POISON") % [float(u["poison"]), float(u["poison_time"])])
	if not ab.is_empty():
		lines.append(tr("STAT_ABILITIES") % ", ".join(ab))
	for l in lines:
		var ll := _label(l, 16)
		ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ll.custom_minimum_size = Vector2(300, 0)
		_stats_box.add_child(ll)
	for pair in [["STAT_COST", u.get("cost", {}), false], ["STAT_UPKEEP", u.get("upkeep", {}), true]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.add_child(_label((tr(pair[0]) % "").strip_edges(), 17, Color(0.85, 0.85, 0.95)))
		row.add_child(UiKit.cost_row(pair[1], {}, 22, 17, false, pair[2]))
		_stats_box.add_child(row)
	var upg := Research.unit_upgrades(campaign.research.battle_values(0), _unit)
	if not upg.is_empty():
		_stats_box.add_child(_label(tr("UPG_TITLE"), 17, Color(1.0, 0.9, 0.55)))
		_stats_box.add_child(UpgradeIcons.list(upg))


func _max_affordable(kind: String) -> int:
	var res: Dictionary = campaign.player()["res"]
	var cost: Dictionary = campaign.recruit_cost(kind, 1, province)
	var n := 200
	for k: String in cost:
		if float(cost[k]) > 0.0:
			n = mini(n, int(floor(float(res.get(k, 0)) / float(cost[k]))))
	return maxi(n, 0)


func _set_amount(n: int) -> void:
	var max_n := _max_affordable(_unit)
	_amount = clampi(n, 1, maxi(max_n, 1))
	if _slider and int(_slider.value) != _amount:
		_slider.set_value_no_signal(_amount)
	if _amount_label:
		_amount_label.text = "%d" % _amount
	if _total_box:
		for old in _total_box.get_children():
			old.queue_free()
		_total_box.add_child(_label(tr("CITY_TOTAL"), 18, Color(0.9, 0.86, 0.7)))
		_total_box.add_child(UiKit.cost_row(campaign.recruit_cost(_unit, _amount, province), campaign.player()["res"], 26, 19))
	if _recruit_button:
		_recruit_button.text = tr("CITY_RECRUIT_N") % [_amount, tr(GameData.unit(_unit)["plural_key"])]
		_recruit_button.disabled = max_n < 1 or not campaign.can_afford(0, campaign.recruit_cost(_unit, _amount, province))


# ------------------------------------------------------------------ helpers

func _units_text(units: Dictionary) -> String:
	if units.is_empty():
		return tr("PROV_NOBODY")
	var parts: PackedStringArray = []
	for k: String in units:
		parts.append("%s: %d" % [tr(GameData.unit(k).get("plural_key", k)), int(units[k])])
	return ", ".join(parts)


func _cost_text(cost: Dictionary, decimals: bool = false) -> String:
	var parts: PackedStringArray = []
	for k: String in cost:
		var v := float(cost[k])
		var num := str(snappedf(v, 0.01)) if decimals else str(int(round(v)))
		parts.append("%s %s" % [num, tr("RES_" + k.to_upper())])
	return ", ".join(parts) if not parts.is_empty() else "—"


func _label(text: String, size: int, color: Color = Color(0.94, 0.94, 0.98)) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = Vector2(90, 56)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	return b


func _style(color: Color) -> StyleBox:
	return UiTheme.frame_for(color, 10)
