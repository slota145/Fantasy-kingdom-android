class_name DiplomacyScreen
extends Control
## Full-screen diplomacy: the other factions on the left; on the right the selected one's relation, opinion
## of you (with reasons), strength, and the actions: war, peace, alliance, trade, gifts.

signal changed
signal closed

var campaign: Campaign
var faction: int = 1
var _list: VBoxContainer
var _detail: VBoxContainer
var _answer: String = ""
var _confirm_war: bool = false


func open(c: Campaign, f: int = -1) -> void:
	campaign = c
	if f < 1:
		for fac in c.factions:
			if not fac["player"] and fac["alive"]:
				f = fac["id"]
				break
	faction = maxi(f, 0)
	_answer = ""
	_confirm_war = false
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
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)
	var top := HBoxContainer.new()
	root.add_child(top)
	var title := _label(tr("DIPLO_TITLE"), 32)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(_button("✕", func() -> void:
		visible = false
		closed.emit(), Vector2(64, 56)))
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 20)
	root.add_child(row)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(420, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	var dscroll := ScrollContainer.new()
	dscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(dscroll)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 8)
	dscroll.add_child(_detail)
	visible = false


func _rebuild() -> void:
	for n in _list.get_children():
		n.queue_free()
	for n in _detail.get_children():
		n.queue_free()
	var d := campaign.diplomacy
	for fac in campaign.factions:   # the player's own kingdom first (its card: race perks), then the others
		var f: int = fac["id"]
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = f == faction
		b.custom_minimum_size = Vector2(400, 72)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.add_theme_font_size_override("font_size", 19)
		var status := tr("DIPLO_STATE_" + d.state(0, f).to_upper()) if fac["alive"] else tr("DIPLO_DEFEATED")
		if fac["player"]:
			status = tr("DIPLO_YOUR_KINGDOM")
		b.text = "■ %s\n     %s" % [_name(f), status]
		b.add_theme_color_override("font_color", Color(fac["color"]).lightened(0.35))
		b.add_theme_color_override("font_pressed_color", Color(fac["color"]).lightened(0.5))
		b.pressed.connect(func() -> void:
			faction = f
			_answer = ""
			_confirm_war = false
			_rebuild())
		_list.add_child(b)
	_fill_detail()


func _fill_detail() -> void:
	var d := campaign.diplomacy
	var f := faction
	var fac: Dictionary = campaign.factions[f]
	var head := _label(_name(f), 28, Color(fac["color"]).lightened(0.35))
	_detail.add_child(head)
	_detail.add_child(_label(tr(GameData.table("races")[fac["race"]]["name_key"]), 18, Color(0.8, 0.8, 0.88)))
	for k: String in GameData.table("races")[fac["race"]].get("perks", []):   # the race's perks
		var p := GameData.perk(k)
		var pl := _label(tr("PERK_LINE") % [tr(p["name_key"]), tr("PERK_TYPE_" + String(p["type"]).to_upper())] \
				+ " — " + tr(p["desc_key"]), 16, Color(1.0, 0.86, 0.5))
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pl.custom_minimum_size = Vector2(420, 0)
		_detail.add_child(pl)
	if fac["player"]:
		return   # your own kingdom: no relations with itself
	if not fac["alive"]:
		_detail.add_child(_label(tr("DIPLO_DEFEATED"), 20))
		return
	var st := d.state(0, f)
	var since := campaign.turn - int(d.relations[Diplomacy._key(0, f)]["since"])
	var state_text := tr("DIPLO_STATE_" + st.to_upper()) + ("  ·  " + tr("DIPLO_TRADING") if d.trading(0, f) else "")
	_detail.add_child(_label(tr("DIPLO_RELATION") % [state_text, since], 22,
			{"war": Color(1, 0.55, 0.5), "peace": Color(0.85, 0.9, 1), "alliance": Color(0.6, 1, 0.65)}[st]))
	var op := d.opinion(f, 0)
	var bar := ProgressBar.new()
	bar.min_value = -100
	bar.max_value = 100
	bar.value = op["value"]
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(420, 22)
	bar.add_theme_stylebox_override("fill", UiTheme.bar_fill("white",
			Color(0.4, 0.85, 0.45) if op["value"] >= 0 else Color(0.9, 0.4, 0.35)))
	_detail.add_child(_label(tr("DIPLO_OPINION") % op["value"], 20))
	_detail.add_child(bar)
	for r: Array in op["reasons"]:
		var v := int(r[1])
		_detail.add_child(_label("%s%d  %s" % ["+" if v > 0 else "", v, tr(r[0])], 16,
				Color(0.7, 0.95, 0.7) if v > 0 else Color(1, 0.7, 0.65)))
	var provinces := Array(campaign.owner).count(f)
	var ratio := d.strength(f) / maxf(d.strength(0), 1.0)
	var power_key := "DIPLO_POWER_WEAKER" if ratio < 0.75 else ("DIPLO_POWER_STRONGER" if ratio > 1.33 else "DIPLO_POWER_EQUAL")
	_detail.add_child(_label(tr("DIPLO_STATS") % [provinces, tr(power_key)], 18))
	if _answer != "":
		_detail.add_child(_label(_answer, 20, Color(1, 0.92, 0.55)))
	var actions := GridContainer.new()
	actions.columns = 2
	actions.add_theme_constant_override("h_separation", 12)
	actions.add_theme_constant_override("v_separation", 10)
	_detail.add_child(actions)
	var fixed := d.locked(0, f)   # the scenario fixed this relation (good vs evil, no diplomacy)
	if fixed:
		_detail.add_child(_label(tr("DIPLO_LOCKED"), 18, Color(0.85, 0.8, 1.0)))
	match st if not fixed else "":
		Diplomacy.WAR:
			actions.add_child(_button(tr("DIPLO_PROPOSE_PEACE"), func() -> void: _propose("peace")))
		Diplomacy.PEACE:
			actions.add_child(_button(tr("DIPLO_PROPOSE_ALLIANCE"), func() -> void: _propose("alliance")))
		Diplomacy.ALLIANCE:
			actions.add_child(_button(tr("DIPLO_BREAK_ALLIANCE"), func() -> void:
				d.break_alliance(0, f)
				_answer = tr("DIPLO_ALLIANCE_BROKEN")
				_done()))
	if st != Diplomacy.WAR:
		if d.trading(0, f):
			actions.add_child(_button(tr("DIPLO_END_TRADE"), func() -> void:
				d.set_trade(0, f, false)
				d.remember(f, 0, -5.0)
				_answer = tr("DIPLO_TRADE_ENDED")
				_done()))
		else:
			actions.add_child(_button(tr("DIPLO_PROPOSE_TRADE"), func() -> void: _propose("trade")))
		var war := _button(tr("DIPLO_CONFIRM_WAR") if _confirm_war else tr("DIPLO_DECLARE_WAR"), func() -> void:
			if fixed:
				return
			if not _confirm_war:
				_confirm_war = true   # a second press confirms: no wars by a slip of the thumb
				_rebuild()
				return
			d.declare_war(0, f)
			_answer = tr("DIPLO_WAR_DECLARED")
			_done())
		war.add_theme_color_override("font_color", Color(1, 0.6, 0.55))
		war.disabled = fixed
		actions.add_child(war)
	for amount in [100, 300]:
		var g := _button(tr("DIPLO_GIFT") % amount, func() -> void:
			if d.gift(0, f, amount):
				_answer = tr("DIPLO_GIFT_THANKS")
				_done())
		g.disabled = not campaign.can_afford(0, {"gold": amount})
		actions.add_child(g)


func _propose(kind: String) -> void:
	var r := campaign.diplomacy.propose(0, faction, kind)
	_answer = ("✔ " if r["accepted"] else "✘ ") + tr(r["reason"])
	_done()


func _done() -> void:
	_confirm_war = false
	GameState.save_campaign()
	changed.emit()
	_rebuild()


func _name(f: int) -> String:
	var race: Dictionary = GameData.table("races").get(campaign.factions[f]["race"], {})
	return tr(race.get("faction_key", "FACTION_NAME")) % campaign.map.names[campaign.factions[f]["capital"]]


func _label(text: String, size: int, color: Color = Color(0.94, 0.94, 0.98)) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, cb: Callable, min_size := Vector2(300, 60)) -> Button:
	var b := Button.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", 19)
	b.pressed.connect(cb)
	return b
