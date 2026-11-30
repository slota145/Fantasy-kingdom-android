class_name HeroScreen
extends Control
## Full-screen hero menu over the map (touch first, like CityScreen):
##   hero card — portrait, level, experience, mana, wounds, the level-up choice (1 of 3 perks), perks with their
##               ranks, the spellbook (known / learnable here / where to learn), lead or leave an army;
##   tavern    — this week's candidates of a province's tavern, their price and the kingdom's hero limit.
## Emits `changed` after any action (the map refreshes) and `closed`.

signal changed
signal closed

var campaign: Campaign
var hero_id: int = -1
var province: int = -1        # tavern mode when hero_id < 0
var army_id: int = -1         # the army the card was opened from (lead / leave)

var _content: VBoxContainer
var _title: Label


func open_hero(c: Campaign, id: int, from_army: int = -1) -> void:
	campaign = c
	hero_id = id
	province = -1
	army_id = from_army
	visible = true
	_rebuild()


func open_tavern(c: Campaign, p: int) -> void:
	campaign = c
	hero_id = -1
	province = p
	visible = true
	_rebuild()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.06, 0.14, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	var top := HBoxContainer.new()
	root.add_child(top)
	_title = _label("", 30)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	var close := _button("✕", func() -> void:
		visible = false
		closed.emit())
	close.custom_minimum_size = Vector2(64, 56)
	top.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)
	visible = false


func _rebuild() -> void:
	for n in _content.get_children():
		n.queue_free()
	if hero_id >= 0:
		_hero_card()
	else:
		_tavern()


func _done() -> void:
	GameState.save_campaign()
	changed.emit()
	if hero_id >= 0 and campaign.heroes.by_id(hero_id).is_empty():
		visible = false
		closed.emit()
		return
	_rebuild()


# ------------------------------------------------------------------ hero card

func _hero_card() -> void:
	var hs := campaign.heroes
	var h := hs.by_id(hero_id)
	if h.is_empty():
		return
	_title.text = "%s — %s" % [HeroArt.name_of(h), HeroArt.title(h["race"])]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_content.add_child(row)
	row.add_child(_portrait(h["race"], 200))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var lvl := int(h["level"])
	info.add_child(_label(tr("HERO_LEVEL") % lvl, 24, Color(1.0, 0.9, 0.55)))
	var reached := lvl + int(h["pending"])   # levels waiting for a perk count as reached
	var next := hs.xp_for(reached + 1) if reached < hs.max_level() else float(h["xp"])
	info.add_child(_bar(float(h["xp"]), next, Color(0.95, 0.8, 0.3), tr("HERO_XP") % [int(h["xp"]), int(next)]))
	info.add_child(_bar(float(h["mana"]), hs.mana_max(h), Color(0.35, 0.55, 1.0),
			tr("HERO_MANA") % [int(h["mana"]), int(hs.mana_max(h))]))
	if int(h["wounded"]) > 0:
		info.add_child(_label(tr("HERO_WOUNDED") % int(h["wounded"]), 20, Color(1.0, 0.55, 0.5)))
	var p := hs.province_of(h)
	if p >= 0:
		info.add_child(_label(campaign.map.names[p], 18, Color(0.8, 0.85, 0.95)))
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 10)
	info.add_child(acts)
	if h["army"] >= 0:
		acts.add_child(_button(tr("HERO_LEAVE"), func() -> void:
			hs.unassign(hero_id)
			_done()))
	elif army_id >= 0 and hs.can_assign(hero_id, army_id):
		acts.add_child(_button(tr("HERO_LEAD"), func() -> void:
			hs.assign(hero_id, army_id)
			_done()))
	# the level-up choice
	if not (h["offer"] as Array).is_empty():
		var box := _panel(Color(0.28, 0.22, 0.1))
		_content.add_child(box)
		var col := VBoxContainer.new()
		box.add_child(col)
		col.add_child(_label(tr("HERO_LEVEL_UP"), 24, Color(1.0, 0.9, 0.5)))
		for key: String in h["offer"]:
			var r := hs.rank(h, key) + 1
			var b := _button(HeroArt.perk_text(key, r), func() -> void:
				hs.choose_perk(hero_id, key)
				_done())
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size = Vector2(0, 64)
			col.add_child(b)
	# perks
	_content.add_child(_label(tr("HERO_CARD_PERKS"), 24, Color(0.85, 0.9, 1.0)))
	if (h["perks"] as Dictionary).is_empty():
		_content.add_child(_label(tr("HERO_NO_PERKS"), 18, Color(0.7, 0.7, 0.78)))
	for key: String in h["perks"]:
		var l := _label(HeroArt.perk_text(key, int(h["perks"][key])), 18)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_content.add_child(l)
	# spellbook
	_content.add_child(_label(tr("HERO_CARD_SPELLS"), 24, Color(0.85, 0.9, 1.0)))
	var learnable := hs.learnable(h)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_content.add_child(grid)
	for s in hs.book(h):
		grid.add_child(_spell_card(h, s, learnable.has(s)))


func _spell_card(h: Dictionary, s: String, can_learn: bool) -> Control:
	var known := (h["spells"] as Array).has(s)
	var sd := Heroes.spell_data(s)
	var card := _panel(Color(0.15, 0.13, 0.26) if known else Color(0.11, 0.1, 0.16))
	card.custom_minimum_size = Vector2(590, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var dot := ColorRect.new()
	dot.color = HeroArt.spell_color(s) if known else HeroArt.spell_color(s).darkened(0.6)
	dot.custom_minimum_size = Vector2(14, 0)
	row.add_child(dot)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(_label("%s  ·  %s  ·  %s" % [HeroArt.spell_name(s), tr("HERO_CIRCLE") % int(sd["circle"]),
			tr("HERO_SPELL_COST") % int(sd["mana"])], 19, Color.WHITE if known else Color(0.7, 0.7, 0.78)))
	var d := _label(HeroArt.spell_desc(s), 15, Color(0.8, 0.82, 0.9))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(d)
	if known:
		col.add_child(_label(tr("HERO_KNOWN"), 15, Color(0.6, 1.0, 0.6)))
	elif can_learn:
		var cost := campaign.heroes.learn_cost(s, 0)
		var b := _button(tr("HERO_LEARN") % _cost_text(cost), func() -> void:
			campaign.heroes.learn(hero_id, s)
			_done())
		b.disabled = not campaign.can_afford(h["faction"], cost)
		col.add_child(b)
	else:
		col.add_child(_label(tr("HERO_NEEDS_TOWER") % int(sd["circle"]), 15, Color(0.75, 0.7, 0.6)))
	return card


# ------------------------------------------------------------------ tavern

func _tavern() -> void:
	var hs := campaign.heroes
	_title.text = tr("TAVERN_TITLE")
	_content.add_child(_label(tr("TAVERN_HEROES") % [hs.of_faction(0).size(), hs.limit(0)], 22, Color(1.0, 0.9, 0.55)))
	var hint := _label(tr("TAVERN_LIMIT_HINT"), 16, Color(0.75, 0.75, 0.85))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(hint)
	var full := hs.of_faction(0).size() >= hs.limit(0)
	if full:
		_content.add_child(_label(tr("TAVERN_FULL"), 20, Color(1.0, 0.6, 0.5)))
	var pool: Array = hs.candidates.get(0, [])
	if pool.is_empty():
		_content.add_child(_label(tr("TAVERN_EMPTY"), 20, Color(0.8, 0.8, 0.85)))
	var race: String = campaign.factions[0]["race"]
	var cost := hs.hire_cost(0)
	for i in pool.size():
		var cand: Dictionary = pool[i]
		var card := _panel(Color(0.15, 0.13, 0.26))
		_content.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		card.add_child(row)
		row.add_child(_portrait(race, 120))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(_label("%s — %s" % [HeroArt.candidate_name(race, int(cand["name"])), HeroArt.title(race)], 22))
		if String(cand["perk"]) != "":
			var pl := _label(tr("TAVERN_STARTS_WITH") % HeroArt.perk_text(String(cand["perk"]), 1), 16, Color(0.85, 0.9, 0.8))
			pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(pl)
		var idx := i
		var b := _button(tr("TAVERN_HIRE") % _cost_text(cost), func() -> void:
			var h := hs.hire(0, province, idx)
			if not h.is_empty():
				GameState.save_campaign()
				changed.emit()
				open_hero(campaign, h["id"]))
		b.disabled = full or not hs.can_hire(0, province)
		col.add_child(b)


# ------------------------------------------------------------------ helpers

func _portrait(race: String, size: int) -> Control:
	var frame := _panel(Color(0.2, 0.17, 0.32))
	var pic := TextureRect.new()
	pic.texture = HeroArt.portrait(race)
	pic.custom_minimum_size = Vector2(size, size)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.material = KilnFrames.team_material(Color(campaign.factions[0]["color"]))
	frame.add_child(pic)
	return frame


func _bar(value: float, max_value: float, color: Color, text: String) -> Control:
	var box := VBoxContainer.new()
	box.add_child(_label(text, 17, Color(0.88, 0.88, 0.95)))
	var bar := ProgressBar.new()
	bar.max_value = maxf(max_value, 1.0)
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(360, 18)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("fill", fill)
	box.add_child(bar)
	return box


func _cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k: String in cost:
		parts.append("%d %s" % [int(cost[k]), tr("RES_" + k.to_upper())])
	return ", ".join(parts)


func _panel(color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(8)
	s.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", s)
	return p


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
